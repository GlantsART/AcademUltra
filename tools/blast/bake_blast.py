"""Re-bake the ending blast cloud: game/assets/blast/ending_blast.webp (+ .json).

Run after changing the cloud in ending_blast.gdshader, the shot in ending_sequence.gd or the district map:
    python tools/blast/bake_blast.py --godot C:/path/to/Godot_console.exe [--frames DIR]

Needs Pillow and a GPU (Forward+). Each of the two passes opens a game window; --frames reuses
rendered PNGs from an earlier 60 fps run (and keeps new ones there). Then reimport the project in Godot.

Atlas: 2 x 2 pages of a Texture2DArray (see ending_blast.webp.import). Each page contains many
individually cropped frames, RGB = colour c / (1 + c) and A = opacity, both sRGB-encoded.
"""
import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
ATLAS = GAME / "assets" / "blast" / "ending_blast.webp"
SIZE = (1600, 900)      # EndingSequence.BAKE_SIZE
FPS = 60
RENDERED = int(7.5 * FPS) + 1  # EndingSequence.BAKE_FRAMES
COLS, ROWS = 2, 2
MARGIN = 6              # empty pixels around the cloud inside the crop


def render(godot: str, frames: Path, layer: int) -> None:
    cmd = [godot, "--path", str(GAME), "--fixed-fps", str(FPS), "--disable-vsync", "--quit-after", str(RENDERED + 150),
           "res://tools/bake_blast.tscn", "--", f"--pass={layer}", f"--out={frames.as_posix()}"]
    run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    done = [line for line in run.stdout.splitlines() if line.startswith(("BAKE_DONE", "BAKE_FAIL"))]
    print("\n".join(done) or run.stdout[-2000:])
    if run.returncode != 0 or not any(line.startswith("BAKE_DONE") for line in done):
        sys.exit(f"pass {layer} failed (exit {run.returncode})\n{run.stderr[-2000:]}")


def load(frames: Path, name: str, k: int) -> Image.Image:
    with Image.open(frames / f"{name}_{k:03d}.png") as img:
        if img.size != SIZE:
            sys.exit(f"{name}_{k:03d}.png is {img.size}, expected {SIZE}")
        return img.convert("RGB")


def crop_for(alpha: Image.Image, k: int) -> tuple[int, int, int, int]:
    bounds = alpha.getbbox()
    if not bounds:
        if k != 0:
            sys.exit(f"empty cloud at frame {k}")
        return 0, 0, 4, 4  # transparent frame at detonation
    # Leave a transparent border for bilinear filtering and align to BC7 blocks.
    x, y, right, bottom = bounds
    x = max(0, (x - MARGIN) // 4 * 4)
    y = max(0, (y - MARGIN) // 4 * 4)
    right = min(SIZE[0], (right + MARGIN + 3) // 4 * 4)
    bottom = min(SIZE[1], (bottom + MARGIN + 3) // 4 * 4)
    return x, y, right - x, bottom - y


def pack(crops: list, width: int) -> tuple[int, list]:
    """Fill rows tallest first. Start each new row on the shortest page."""
    heights = [0] * (COLS * ROWS)
    rows = []  # (used width, page, y); later crops always fit the row height
    positions = [None] * len(crops)
    for k in sorted(range(len(crops)), key=lambda k: crops[k][3], reverse=True):
        _, _, w, h = crops[k]
        for i, (x, page, y) in enumerate(rows):
            if x + w <= width:
                rows[i] = (x + w, page, y)
                break
        else:
            page = heights.index(min(heights))
            x, y = 0, heights[page]
            rows.append((w, page, y))
            heights[page] += h
        positions[k] = (page, x, y)
    return max(heights), positions


def layout(crops: list) -> tuple[int, int, list]:
    # Both WebP dimensions must fit in 16383 pixels. Try several row widths to limit padding.
    layouts = ((w, *pack(crops, w)) for w in range(5120, 8192, 64))
    best = min((p for p in layouts if p[1] < 8192), key=lambda p: p[0] * p[1], default=None)
    if best is None:
        sys.exit("Cloud frames exceed the 2x2 WebP atlas limit. Reduce the bake resolution or split the atlas.")
    width, height, positions = best
    pages = [[] for _ in range(COLS * ROWS)]
    for k, ((x, y, w, h), (page, u, v)) in enumerate(zip(crops, positions)):
        if any(n % 4 for n in (x, y, w, h, u, v)) or u + w > width or v + h > height:
            sys.exit(f"Frame {k} exceeds its page or is not BC7 aligned")
        for left, top, right, bottom in pages[page]:
            if u < right and u + w > left and v < bottom and v + h > top:
                sys.exit(f"Frame {k} overlaps another frame on page {page}")
        pages[page].append((u, v, u + w, v + h))
    return best


def assemble(frames: Path, quality: int) -> None:
    crops = [crop_for(load(frames, "opacity", k).getchannel("G"), k) for k in range(RENDERED)]
    width, height, positions = layout(crops)
    atlas = Image.new("RGBA", (COLS * width, ROWS * height))
    for k, ((x, y, w, h), (page, u, v)) in enumerate(zip(crops, positions)):
        box = (x, y, x + w, y + h)
        tile = load(frames, "color", k).crop(box)
        alpha = load(frames, "opacity", k).getchannel("G").crop(box)
        bounds = alpha.getbbox()
        if bounds and (bounds[0] == 0 or bounds[1] == 0 or bounds[2] == w or bounds[3] == h):
            sys.exit(f"Frame {k} has no transparent border. Check the camera framing.")
        tile.putalpha(alpha)
        atlas.paste(tile, ((page % COLS) * width + u, (page // COLS) * height + v))
    ATLAS.parent.mkdir(parents=True, exist_ok=True)
    # The combined image is large. Keep encoder effort modest and replace the old bake only on success.
    pending = ATLAS.with_suffix(".webp.tmp")
    atlas.save(pending, "WEBP", quality=quality, alpha_quality=100, method=2, exact=True)
    pending.replace(ATLAS)
    info = {"size": SIZE, "fps": FPS, "page_size": [width, height],
            "frames": [crop + pos for crop, pos in zip(crops, positions)]}
    ATLAS.with_suffix(".json").write_text(json.dumps(info, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"written {ATLAS.relative_to(ROOT)} ({ATLAS.stat().st_size / 1e6:.1f} MB), "
          f"{RENDERED} frames at {FPS} fps, {COLS * ROWS} pages of {width}x{height}, "
          f"~{width * height * COLS * ROWS / 1e6:.1f} MB in VRAM (BC7)")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", help="Godot 4.7 console executable (renders the frames)")
    ap.add_argument("--frames", help="folder with color_NNN.png / opacity_NNN.png; rendered if empty")
    ap.add_argument("--quality", type=int, default=92, help="WebP quality of the colour, 0..100")
    args = ap.parse_args()
    frames = Path(args.frames).resolve() if args.frames else Path(tempfile.mkdtemp(prefix="blast_bake_"))
    frames.mkdir(parents=True, exist_ok=True)
    try:
        if not all((frames / f"{n}_{k:03d}.png").is_file() for n in ("color", "opacity") for k in range(RENDERED)):
            if not args.godot:
                sys.exit("--godot is needed to render the frames")
            for layer in (1, 2):
                render(args.godot, frames, layer)
        assemble(frames, args.quality)
    finally:
        if not args.frames:
            shutil.rmtree(frames, ignore_errors=True)


if __name__ == "__main__":
    main()
