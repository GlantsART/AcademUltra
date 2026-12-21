"""Re-bake the ending blast cloud: game/assets/blast/ending_blast.webp (+ .json).

Run after changing the cloud in ending_blast.gdshader, the shot in ending_sequence.gd or the district map:
    python tools/blast/bake_blast.py --godot C:/path/to/Godot_console.exe [--frames DIR]

Needs a GPU (Forward+). Each of the two passes opens a game window for about a minute; --frames reuses
rendered PNGs from an earlier run (and keeps new ones there). Then reimport the project in Godot.

Atlas: 12 x 8 layers of a Texture2DArray (see ending_blast.webp.import), each the shared crop of one rendered
frame, RGB = colour c / (1 + c) and A = opacity, both sRGB-encoded. Layers are dense while the fireball grows
and sparse once the mushroom only drifts; the shader blends neighbours.
"""
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
ATLAS = GAME / "assets" / "blast" / "ending_blast.webp"
SIZE = (1600, 900)      # EndingSequence.BAKE_SIZE
RENDERED = 229          # EndingSequence.BAKE_FRAMES, 30 fps
COLS, ROWS = 12, 8
LAYERS = COLS * ROWS
SPACING = 1.5           # > 1: layers closer together at the start
MARGIN = 6              # empty pixels around the cloud inside the crop


def render(godot: str, frames: Path, layer: int) -> None:
    cmd = [godot, "--path", str(GAME), "--fixed-fps", "30", "--disable-vsync",
           "res://tools/bake_blast.tscn", "--", f"--pass={layer}", f"--out={frames.as_posix()}"]
    run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    done = [line for line in run.stdout.splitlines() if line.startswith(("BAKE_DONE", "BAKE_FAIL"))]
    print("\n".join(done) or run.stdout[-2000:])
    if run.returncode != 0 or not any(line.startswith("BAKE_DONE") for line in done):
        sys.exit(f"pass {layer} failed (exit {run.returncode})\n{run.stderr[-2000:]}")


def schedule() -> list[int]:
    last = RENDERED - 1
    picks = []
    for k in range(LAYERS):
        f = round(last * (k / (LAYERS - 1)) ** SPACING)
        picks.append(max(f, picks[-1] + 1) if picks else f)
    if picks[-1] > last:
        sys.exit("too many layers for the rendered frames")
    picks[-1] = last
    return picks


def load(frames: Path, name: str, k: int) -> np.ndarray:
    img = Image.open(frames / f"{name}_{k:03d}.png").convert("RGB")
    if img.size != SIZE:
        sys.exit(f"{name}_{k:03d}.png is {img.size}, expected {SIZE}")
    return np.asarray(img)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", help="Godot 4.7 console executable (renders the frames)")
    ap.add_argument("--frames", help="folder with color_NNN.png / opacity_NNN.png; rendered if empty")
    ap.add_argument("--quality", type=int, default=92, help="WebP quality of the colour, 0..100")
    args = ap.parse_args()
    frames = Path(args.frames).resolve() if args.frames else Path(tempfile.mkdtemp(prefix="blast_bake_"))
    frames.mkdir(parents=True, exist_ok=True)
    try:
        if any(len(list(frames.glob(f"{n}_*.png"))) != RENDERED for n in ("color", "opacity")):
            if not args.godot:
                sys.exit("--godot is needed to render the frames")
            for layer in (1, 2):
                render(args.godot, frames, layer)
        picks = schedule()
        alphas = [load(frames, "opacity", k)[..., 1] for k in picks]
        ys, xs = np.nonzero(np.logical_or.reduce([a > 0 for a in alphas]))
        x0 = max(0, (xs.min() - MARGIN) // 4 * 4)
        y0 = max(0, (ys.min() - MARGIN) // 4 * 4)
        w = min(SIZE[0] - x0, -(-(xs.max() + 1 + MARGIN - x0) // 4) * 4)
        h = min(SIZE[1] - y0, -(-(ys.max() + 1 + MARGIN - y0) // 4) * 4)
        atlas = np.zeros((ROWS * h, COLS * w, 4), np.uint8)
        for i, (k, a) in enumerate(zip(picks, alphas)):
            r, c = divmod(i, COLS)
            tile = atlas[r * h:(r + 1) * h, c * w:(c + 1) * w]
            tile[..., :3] = load(frames, "color", k)[y0:y0 + h, x0:x0 + w]
            tile[..., 3] = a[y0:y0 + h, x0:x0 + w]
        ATLAS.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(atlas, "RGBA").save(ATLAS, "WEBP", quality=args.quality, alpha_quality=100, method=6, exact=True)
        info = {"size": list(SIZE), "fps": 30, "crop": [int(x0), int(y0), int(w), int(h)], "frames": picks}
        ATLAS.with_suffix(".json").write_text(json.dumps(info, separators=(",", ":")) + "\n", encoding="utf-8")
        mb = w * h * LAYERS / 1e6
        print(f"written {ATLAS.relative_to(ROOT)} ({ATLAS.stat().st_size / 1e6:.1f} MB), "
              f"crop {w}x{h} at ({x0}, {y0}), {LAYERS} layers, ~{mb:.0f} MB in VRAM (BPTC)")
    finally:
        if not args.frames:
            shutil.rmtree(frames, ignore_errors=True)


if __name__ == "__main__":
    main()
