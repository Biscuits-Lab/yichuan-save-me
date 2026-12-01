"""Pack a 4x4 transparent model sheet onto Tideward's shared foot anchor."""
from pathlib import Path
import argparse
import json

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "assets/generated/tideward/awakened"
CELL = (112, 88)
FOOT = (59, 75)


def divisions(profile):
    """Pick the quietest gutter near each intended quarter of the sheet."""
    length = len(profile)
    edges = [0]
    for i in (1, 2, 3):
        center = round(length * i / 4)
        radius = round(length / 14)
        candidates = range(center - radius, center + radius + 1)
        edges.append(min(candidates, key=lambda p: (sum(profile[p-1:p+2]), abs(p-center))))
    return [*edges, length]


def pack(source, path):
    with Image.open(source) as source_image:
        picture = source_image.convert("RGBA")
    alpha = np.asarray(picture.getchannel("A"))
    if alpha[0, 0] > 10 or (alpha < 10).mean() < .10:
        raise ValueError("sheet must have a transparent background")
    opaque = alpha >= 64
    y_edges = divisions(opaque.sum(axis=1).tolist())
    cells = []
    for top, bottom in zip(y_edges, y_edges[1:]):
        row = opaque[top:bottom]
        x_edges = divisions(row.sum(axis=0).tolist())
        for left, right in zip(x_edges, x_edges[1:]):
            cut = picture.crop((left, top, right, bottom))
            pixels = np.array(cut)
            channel = pixels[:, :, 3]
            # Ignore rim speckles. A real part of the pose spans more than one pixel line.
            selection = channel >= 55
            ys = np.flatnonzero(selection.sum(axis=1) >= 3)
            xs = np.flatnonzero(selection.sum(axis=0) >= 3)
            if not len(ys) or not len(xs) or selection.sum() < 240:
                raise ValueError(f"missing pose {len(cells) + 1}")
            channel[channel < 26] = 0
            bounds = (max(0,int(xs[0])-1), max(0,int(ys[0])-1),
                      min(cut.width,int(xs[-1])+2), min(cut.height,int(ys[-1])+2))
            cells.append(Image.fromarray(pixels).crop(bounds))
    scale = min(53 / cells[0].height, 92 / max(c.width for c in cells),
                68 / max(c.height for c in cells))
    if scale * cells[0].height < 34:
        raise ValueError(f"neutral pose too small relative to actions ({scale*cells[0].height:.1f})")
    sheet = Image.new("RGBA", (CELL[0]*4, CELL[1]*4))
    for i, crop in enumerate(cells):
        size = (max(1,round(crop.width*scale)), max(1,round(crop.height*scale)))
        sprite = crop.resize(size, Image.Resampling.LANCZOS)
        x = (i % 4) * CELL[0] + FOOT[0] - size[0] // 2
        y = (i // 4) * CELL[1] + FOOT[1] - size[1]
        sheet.alpha_composite(sprite, (x,y))
    if len(set(c.tobytes() for c in cells)) != 16:
        raise ValueError("repeated identical poses")
    sheet.save(path, optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("originals", type=Path)
    parser.add_argument("--only", nargs="+")
    args = parser.parse_args()
    form_ids = json.loads((ROOT/"assets/tideward/awakening.json").read_text(encoding="utf-8"))["forms"]
    DEST.mkdir(parents=True, exist_ok=True)
    count = 0
    errors = []
    for species in args.only or form_ids:
        try:
            pack(args.originals/f"raw-{species}.png", DEST/f"{species}.png")
            count += 1
        except (OSError,ValueError) as error:
            errors.append(f"{species}: {error}")
    print(f"Packed {count} evolution atlases ({count * 16} poses)")
    for error in errors:
        print(error)
    raise SystemExit(bool(errors))


if __name__ == "__main__":
    main()
