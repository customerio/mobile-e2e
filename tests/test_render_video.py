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
    def render(self, directory, *extra_args):
        # Like iOS device.mp4: a screenshot every two seconds.
        device = directory / "device.mp4"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-f", "lavfi",
             "-i", f"testsrc=size={DEVICE_W}x{DEVICE_H}:rate=1/2:duration={DEVICE_SECONDS}",
             "-pix_fmt", "yuv420p", str(device)],
            check=True,
        )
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
            video, steps, sink = self.render(Path(directory), "--output-fps", "10")
            frames = self.decoded_panels(video)

        ticks = DEVICE_SECONDS * render_video.FPS + 1
        self.assertEqual(len(frames), ticks)
        states = [render_video.panel_state(k / render_video.FPS, steps, sink) for k in range(ticks)]
        # The fixture covers a step inside a single tick, a backend result
        # appearing and going stale, and the clock's second turning.
        self.assertEqual([s.second for s in states], [k // render_video.FPS for k in range(ticks)])
        self.assertIn(0, [s.current_idx for s in states])
        self.assertEqual([s.sink_idx for s in states].count(0), 12 * render_video.FPS + 1)
        self.assertEqual(states[-1].sink_idx, -1)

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
                self.assertLess(
                    2 * error(frame, own, box), error(frame, other, box),
                    f"frame {k} looks like tick {j}",
                )

    def test_output_defaults_to_30_fps(self):
        with tempfile.TemporaryDirectory() as directory:
            video, _, _ = self.render(Path(directory))
            rate = subprocess.run(
                ["ffprobe", "-v", "error", "-select_streams", "v:0",
                 "-show_entries", "stream=avg_frame_rate", "-of", "csv=p=0", str(video)],
                capture_output=True, text=True, check=True,
            ).stdout.strip()

        self.assertEqual(rate, "30/1")


if __name__ == "__main__":
    unittest.main()
