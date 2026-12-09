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
    from PIL import Image, ImageChops, ImageStat

REC_STARTED_MS = 1_000_000
DEVICE_W, DEVICE_H, DEVICE_SECONDS = 294, 640, 20
PANEL_W = 720  # the renderer's minimum panel width


def command(kind, body, at_ms, duration_ms, status="COMPLETED"):
    return {
        "command": {kind: body},
        "metadata": {"timestamp": REC_STARTED_MS + at_ms, "duration": duration_ms, "status": status},
    }


@unittest.skipUnless(HAS_PILLOW and HAS_FFMPEG, "Pillow and ffmpeg are required to render annotated video")
class RenderVideoTests(unittest.TestCase):
    def screenshots_video(self, directory):
        # Like iOS device.mp4: a screenshot every 20/7 s (about 2.9 s), each
        # one after the first landing between panel ticks.
        device = directory / "device.mp4"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-f", "lavfi",
             "-i", f"testsrc=size={DEVICE_W}x{DEVICE_H}:rate=7/20:duration={DEVICE_SECONDS}",
             "-pix_fmt", "yuv420p", str(device)],
            check=True,
        )
        return device

    def screen_recording(self, directory):
        # Like Android device.mp4: a frame only when the screen changes. Blue,
        # then red for 10 ms from 1.005 s, then blue, then green from 2 s.
        device = directory / "device.mp4"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-f", "lavfi",
             "-i", f"color=blue:size={DEVICE_W}x{DEVICE_H}:rate=1000:duration=2.1",
             "-vf", "drawbox=c=red:t=fill:enable='between(t,1.005,1.0149)',"
                    "drawbox=c=green:t=fill:enable='gte(t,2)',"
                    "mpdecimate=hi=1:lo=1:frac=0",
             "-fps_mode", "vfr", "-pix_fmt", "yuv420p", str(device)],
            check=True,
        )
        return device

    def render(self, directory, device, *extra_args):
        commands = [
            command("tapOnElement", {"selector": {"textRegex": "Login"}}, 1_020, 100),
            command("inputTextCommand", {"text": "hello"}, 2_000, 4_000),
            command("tapOnElement", {"selector": {"textRegex": "Send"}}, 6_500, 500, status="FAILED"),
        ]
        (directory / "commands.json").write_text(json.dumps(commands))
        # Shown from 3s until it goes stale 12s later.
        (directory / "sink.jsonl").write_text(json.dumps({
            "kind": "assert_message", "result": "match", "attempts": 2, "elapsed_ms": 900,
            "message_id": "m1", "campaign_id": 7, "msg_template_id": 8, "metrics": {"sent": 1},
            "received_at_ms": REC_STARTED_MS + 3_000,
        }) + "\n")
        out = directory / "annotated.mp4"
        subprocess.run(
            [sys.executable, str(MODULE_PATH),
             "--commands", str(directory / "commands.json"),
             "--device", str(device),
             "--rec-started-ms", str(REC_STARTED_MS),
             "--sink", str(directory / "sink.jsonl"),
             "--out", str(out), *extra_args],
            check=True, capture_output=True,
        )
        steps = render_video.build_step_timeline(commands, REC_STARTED_MS)
        sink = render_video.load_sink(directory / "sink.jsonl", REC_STARTED_MS)
        return out, steps, sink

    def decoded_panels(self, video):
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(video),
             "-vf", f"crop={PANEL_W}:{DEVICE_H}:{DEVICE_W}:0",
             "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
            capture_output=True, check=True,
        ).stdout
        size = PANEL_W * DEVICE_H * 3
        return [Image.frombytes("RGB", (PANEL_W, DEVICE_H), raw[i:i + size])
                for i in range(0, len(raw), size)]

    def test_each_frame_shows_the_panel_for_its_tick(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            video, steps, sink = self.render(directory, self.screenshots_video(directory), "--output-fps", "10")
            frames = self.decoded_panels(video)

        ticks = DEVICE_SECONDS * render_video.FPS + 1
        self.assertEqual(len(frames), ticks)
        states = [render_video.panel_state(k / render_video.FPS, steps, sink) for k in range(ticks)]
        self.assertEqual([s.second for s in states], [k // render_video.FPS for k in range(ticks)])
        # (second, current step, running, backend result) at the fixture's
        # known times: the 100 ms tap inside one tick, the input step, the
        # failed tap, and the backend result arriving at 3 s and going stale
        # 12 s later.
        expected_states = {
            10: (1, -1, False, -1),
            11: (1, 0, True, -1),
            12: (1, 0, False, -1),
            20: (2, 1, True, -1),
            29: (2, 1, True, -1),
            30: (3, 1, True, 0),
            60: (6, 1, False, 0),
            65: (6, 2, True, 0),
            70: (7, 2, False, 0),
            150: (15, 2, False, 0),
            151: (15, 2, False, -1),
            200: (20, 2, False, -1),
        }
        self.assertEqual({k: tuple(states[k]) for k in expected_states}, expected_states)

        fonts = [render_video.pick_font(size) for size in (24, 18, 14, 16)]
        panels = {}

        def expected(state):
            if state not in panels:
                panels[state] = render_video.render_panel_frame(
                    state, steps, sink, "SDK flow", PANEL_W, DEVICE_H, *fonts)
            return panels[state]

        def error(frame, panel, box):
            diff = ImageChops.difference(frame.crop(box), panel.crop(box))
            return sum(v * v for v in ImageStat.Stat(diff).rms)

        # Each frame must look like its own tick's panel, not a neighbor's,
        # judged where the two panels differ (encoding blurs small text).
        for k, frame in enumerate(frames):
            for j in (k - 1, k + 1):
                if not 0 <= j < ticks or states[j] == states[k]:
                    continue
                own, other = expected(states[k]), expected(states[j])
                box = ImageChops.difference(own, other).getbbox()
                self.assertIsNotNone(box, f"ticks {k} and {j} draw the same panel")
                self.assertLess(
                    2 * error(frame, own, box), error(frame, other, box),
                    f"frame {k} looks like tick {j}",
                )

    def test_default_rate_is_30_fps_and_keeps_brief_screen_frames(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            video, _, _ = self.render(directory, self.screen_recording(directory))
            rate = subprocess.run(
                ["ffprobe", "-v", "error", "-select_streams", "v:0",
                 "-show_entries", "stream=avg_frame_rate", "-of", "csv=p=0", str(video)],
                capture_output=True, text=True, check=True,
            ).stdout.strip()
            # One pixel from the middle of the device side of each frame.
            pixels = subprocess.run(
                ["ffmpeg", "-v", "error", "-i", str(video),
                 "-vf", f"format=rgb24,crop=1:1:{DEVICE_W // 2}:{DEVICE_H // 2}",
                 "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                capture_output=True, check=True,
            ).stdout

        self.assertEqual(rate, "30/1")
        red = [r > 180 and g < 80 and b < 80 for r, g, b in zip(pixels[0::3], pixels[1::3], pixels[2::3])]
        self.assertIn(True, red, "the 10 ms red screen is missing")


if __name__ == "__main__":
    unittest.main()
