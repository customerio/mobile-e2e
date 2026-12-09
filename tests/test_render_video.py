import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


MODULE_PATH = Path(__file__).parents[1] / "scripts" / "render_video.py"
HAS_PILLOW = importlib.util.find_spec("PIL") is not None
HAS_FFMPEG = shutil.which("ffmpeg") is not None and shutil.which("ffprobe") is not None

if HAS_PILLOW:
    SPEC = importlib.util.spec_from_file_location("render_video", MODULE_PATH)
    render_video = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(render_video)
    from PIL import ImageChops


def step(i, start_s, end_s, status="COMPLETED"):
    return {
        "i": i, "verb": "tapOn", "detail": f"step {i}", "status": status,
        "start_s": start_s, "end_s": end_s, "command_ts_ms": 0,
    }


def backend_result(t_s, result="match"):
    return {
        "kind": "assert_message", "result": result, "attempts": 2,
        "elapsed_ms": 1200, "message_id": "m", "campaign_id": 1,
        "msg_template_id": 2, "metrics": {"sent": 1}, "reason": "none yet",
        "_t": t_s,
    }


@unittest.skipUnless(HAS_PILLOW, "Pillow is required to render annotated video")
class PanelSegmentTests(unittest.TestCase):
    def setUp(self):
        # Short and long steps, a gap between steps, a failed step, and
        # backend results that appear, replace each other, and expire.
        self.steps = [
            step(0, 0.3, 0.35),
            step(1, 0.5, 2.25),
            step(2, 4.0, 4.1),
            step(3, 4.1, 9.0, status="FAILED"),
            step(4, 9.05, 30.0),
        ]
        self.sink = [backend_result(1.0), backend_result(3.3, "no_match"), {"kind": "setup", "_t": 2.0}]
        self.fonts = [render_video.pick_font(s) for s in (24, 18, 14, 16)]
        self.frame_count = 32 * render_video.FPS

    def render(self, tick):
        return render_video.render_panel_frame(
            tick / render_video.FPS, self.steps, self.sink, "flow", 720, 1280, *self.fonts,
        )

    def test_segments_cover_every_tick_once_in_order(self):
        segments = render_video.panel_segments(self.frame_count, self.steps, self.sink)

        next_tick = 0
        for first, ticks in segments:
            self.assertEqual(first, next_tick)
            self.assertGreater(ticks, 0)
            next_tick += ticks
        self.assertEqual(next_tick, self.frame_count)

    def test_each_segment_image_matches_every_tick_it_stands_for(self):
        segments = render_video.panel_segments(self.frame_count, self.steps, self.sink)

        for first, ticks in segments:
            shown = self.render(first)
            for tick in range(first, first + ticks):
                difference = ImageChops.difference(shown, self.render(tick)).getbbox()
                self.assertIsNone(difference, f"tick {tick} differs from segment starting at {first}")

    def test_holds_a_panel_until_something_on_it_changes(self):
        segments = render_video.panel_segments(self.frame_count, self.steps, self.sink)

        # Without the held runs this would be one image per tick.
        self.assertLess(len(segments), self.frame_count // 3)


@unittest.skipUnless(HAS_PILLOW, "Pillow is required to render annotated video")
class OutputFrameRateTests(unittest.TestCase):
    def test_simulator_screenshots_use_the_panel_rate(self):
        # r_frame_rate of iOS device.mp4 from CI (one screenshot per ~10.7s)
        # and from a fast local run.
        self.assertEqual(render_video.output_frame_rate("93351/1000000"), render_video.FPS)
        self.assertEqual(render_video.output_frame_rate("5/1"), render_video.FPS)

    def test_screen_recording_keeps_the_smooth_rate(self):
        # Android screenrecord files report the 90 kHz time base.
        self.assertEqual(render_video.output_frame_rate("90000/1"), render_video.SMOOTH_FPS)
        self.assertEqual(render_video.output_frame_rate("30/1"), render_video.SMOOTH_FPS)

    def test_unknown_rate_keeps_the_smooth_rate(self):
        for value in (None, "", "0/0", "n/a"):
            self.assertEqual(render_video.output_frame_rate(value), render_video.SMOOTH_FPS)


@unittest.skipUnless(HAS_PILLOW and HAS_FFMPEG, "Pillow and ffmpeg are required to render annotated video")
class RenderVideoEndToEndTests(unittest.TestCase):
    def probe(self, path):
        out = subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "v:0",
             "-show_entries", "stream=width,height,duration,avg_frame_rate",
             "-of", "json", str(path)],
            capture_output=True, text=True, check=True,
        ).stdout
        return json.loads(out)["streams"][0]

    def render(self, directory, device_args):
        device = directory / "device.mp4"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-f", "lavfi", *device_args,
             "-pix_fmt", "yuv420p", str(device)],
            check=True,
        )
        device_duration = float(self.probe(device)["duration"])
        rec_started_ms = 1_000_000
        commands = [
            {"command": {"tapOnElement": {"selector": {"textRegex": "Login"}}},
             "metadata": {"timestamp": rec_started_ms + 1_000, "duration": 1_500, "status": "COMPLETED"}},
            {"command": {"inputTextCommand": {"text": "hello"}},
             "metadata": {"timestamp": rec_started_ms + 5_000, "duration": 4_000, "status": "COMPLETED"}},
        ]
        (directory / "commands.json").write_text(json.dumps(commands))
        out = directory / "annotated.mp4"
        subprocess.run(
            [sys.executable, str(MODULE_PATH),
             "--commands", str(directory / "commands.json"),
             "--device", str(device),
             "--rec-started-ms", str(rec_started_ms),
             "--out", str(out)],
            check=True, capture_output=True,
        )
        return device_duration, self.probe(out)

    def test_screenshot_video_renders_full_length_at_the_panel_rate(self):
        # Like iOS device.mp4: one frame every two seconds at a fixed rate.
        with tempfile.TemporaryDirectory() as directory:
            device_duration, info = self.render(
                Path(directory), ["-i", "testsrc=size=294x640:rate=1/2:duration=12"],
            )

        self.assertEqual((int(info["width"]), int(info["height"])), (294 + 720, 640))
        self.assertEqual(info["avg_frame_rate"], f"{render_video.FPS}/1")
        self.assertAlmostEqual(float(info["duration"]), device_duration, delta=0.15)

    def test_bursty_screen_recording_keeps_the_smooth_rate(self):
        # Like Android screenrecord: frames only while the screen moves, so a
        # low average rate with bursts at full speed.
        with tempfile.TemporaryDirectory() as directory:
            device_duration, info = self.render(
                Path(directory),
                ["-i", "testsrc=size=294x640:rate=30:duration=12",
                 "-vf", "select='lt(mod(t,4),0.5)'", "-fps_mode", "vfr"],
            )

        self.assertEqual(info["avg_frame_rate"], f"{render_video.SMOOTH_FPS}/1")
        self.assertAlmostEqual(float(info["duration"]), device_duration, delta=0.15)


if __name__ == "__main__":
    unittest.main()
