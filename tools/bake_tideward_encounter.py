"""Pack the encounter's painted ink impression and dry-brush matte into a Godot flipbook."""

from pathlib import Path

import numpy as np
from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parents[1]
MASTERS = ROOT / "docs/tideward-encounter/masters"
OUTPUT = ROOT / "assets/generated/tideward/encounter/ink-wipe.png"
CELL = (480, 270)
COLUMNS, ROWS = 6, 4


def main():
    width, height = CELL
    plate = ImageOps.fit(Image.open(MASTERS / "field-seal.png").convert("RGB"), CELL)
    brush = np.asarray(Image.open(MASTERS / "brush-front.png").convert("L").resize(CELL, Image.Resampling.LANCZOS))
    pigment = np.clip((248.0 - brush.astype(float)) * (255.0 / 236.0), 0, 255).astype(np.uint8)
    # Remove isolated scanner specks ahead of the bristles, and fill the ink behind them.
    pigment[:, : width // 4] = 255
    pigment[:, 3 * width // 4 :] = 0
    x = np.arange(width)
    atlas = Image.new("RGBA", (width * COLUMNS, height * ROWS))
    last = np.zeros((height, width), dtype=np.uint8)
    for index in range(COLUMNS * ROWS):
        progress = index / (COLUMNS * ROWS - 1)
        front = (-0.10 + 0.629 * progress) * width
        sample = np.clip(np.rint((x - front) / 0.66 + width / 2).astype(int), 0, width - 1)
        left = pigment[:, sample]
        right = pigment[::-1, sample[::-1]]
        alpha = np.maximum(last, np.maximum(left, right))
        if index == 0:
            alpha.fill(0)
        elif index == COLUMNS * ROWS - 1:
            alpha.fill(255)
        frame = plate.copy()
        frame.putalpha(Image.fromarray(alpha))
        atlas.paste(frame, (index % COLUMNS * width, index // COLUMNS * height))
        last = alpha
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUTPUT, optimize=True)


if __name__ == "__main__":
    main()
