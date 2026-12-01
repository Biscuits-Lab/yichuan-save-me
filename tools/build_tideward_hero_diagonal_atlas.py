"""Bake the player's four painted diagonal walk cycles onto the existing field grid."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "docs/tideward-hero-diagonal"
CELL = 313
FLOOR = 289
PHASE_HEIGHT = (0, 2, -3, 2)
CARDINAL_NEIGHBOURS = {
    "up-left": (1, 2), "down-left": (3, 2),
    "up-right": (1, 0), "down-right": (3, 0),
}
LANCZOS = Image.Resampling.LANCZOS


def solid_box(image):
    return image.getchannel("A").point(lambda a: 255 if a > 168 else 0).getbbox()


def cell(image, col, row, width, height):
    return image.crop((col * width, row * height, (col + 1) * width, (row + 1) * height))


def body_landmarks(image):
    """Use the skull and tunic, so loose scarf tips never shift the registration."""
    box = solid_box(image)
    cut = image.crop(box)
    red, green, blue, alpha = np.asarray(cut).astype(float).transpose(2, 0, 1)
    y, x = np.indices(red.shape)
    height = cut.height
    skull = ((alpha > 168) & (red > 125) & (red > 1.12 * green) & (green > 1.4 * blue)
             & (y > .16 * height) & (y < .42 * height))
    tunic = ((alpha > 168) & (red < 130) & (blue > 1.12 * red) & (green > 1.01 * red)
             & (y > .58 * height) & (y < .84 * height))
    center = .72 * np.median(x[skull]) + .28 * np.median(x[tunic])
    return float(center + box[0]), box[3], height


def register_pose(source, target_x, height):
    left, top, right, bottom = solid_box(source)
    fringe = (max(0, left - 4), max(0, top - 4),
              min(source.width, right + 4), min(source.height, bottom + 4))
    cut = source.crop(fringe)
    ratio = height / (bottom - top)
    cut = cut.resize((round(cut.width * ratio), round(cut.height * ratio)), LANCZOS)
    center, feet, _ = body_landmarks(cut)
    result = Image.new("RGBA", (CELL, CELL))
    result.alpha_composite(cut, (round(target_x - center), round(FLOOR - feet)))
    return result


def flood_component(binary, point):
    mask = Image.fromarray(binary.astype(np.uint8)).copy()
    ImageDraw.floodfill(mask, point, 2)
    return np.asarray(mask) == 2


def replace_front_head(pose, head):
    """Extract the old head along its ink outline, preserving the red scarf underneath."""
    _, top, _, bottom = solid_box(pose)
    pixels = np.array(pose)
    red, green, blue, alpha = pixels.astype(float).transpose(2, 0, 1)
    y, x = np.indices(red.shape)
    flesh = ((alpha > 115) & (red > 88) & (green > 59) & (green > .47 * red)
             & (green > .94 * blue) & (red > .98 * green) & (y < top + .61 * (bottom - top)))
    line = round(top + .27 * (bottom - top))
    seed_x = round(float(np.median(x[line][flesh[line]])))
    skin = flood_component(flesh, (seed_x, line))
    envelope = np.zeros_like(skin, dtype=np.uint8)
    for col in np.flatnonzero(skin.any(0)):
        rows = np.flatnonzero(skin[:, col])
        envelope[rows[0]:rows[-1] + 1, col] = 255
    matte = Image.fromarray(envelope)
    scarf = (red > 90) & (red > 2.05 * green) & (green < 1.65 * blue) & (alpha > 110)
    pixels[(np.asarray(matte.filter(ImageFilter.MaxFilter(19))) > 0) & ~scarf] = 0
    underlay = Image.fromarray(pixels)

    left, top, right, bottom = solid_box(head)
    painted = head.crop((left - 3, top - 3, right + 3, bottom + 3))
    left, top, right, bottom = matte.getbbox()
    width = round((right - left) * 1.025) + 9
    height = bottom - top + 11
    painted = painted.resize((width, height), LANCZOS)
    chin = (round((left + right - width) / 2), bottom + 5 - height)
    underlay.alpha_composite(painted, chin)
    return underlay


def trim_fringes(image):
    pixels = np.array(image)
    alpha = pixels[:, :, 3]
    _, top, _, bottom = solid_box(image)
    line = round(top + .35 * (bottom - top))
    body_row = np.flatnonzero(alpha[line] >= 170)
    component = flood_component(alpha >= 48, (int(body_row[len(body_row) // 2]), line))
    main = Image.fromarray((component * 255).astype(np.uint8))
    pixels[np.asarray(main.filter(ImageFilter.MaxFilter(7))) == 0] = 0
    pixels[pixels[:, :, 3] == 0] = 0
    return Image.fromarray(pixels)


def bake(record):
    original = Image.open(ROOT / record["model_reference"]["path"]).convert("RGBA")
    cardinal_poses = [[body_landmarks(cell(original, col, row, CELL, CELL))
                       for col in range(4)] for row in range(4)]
    atlas = Image.new("RGBA", (4 * CELL, 4 * CELL))
    for direction in record["directions"]:
        neighbours = CARDINAL_NEIGHBOURS[direction["direction"]]
        center, _, height = np.median(np.concatenate([cardinal_poses[i] for i in neighbours]), axis=0)
        art = {kind: Image.open(SOURCE_DIR / entry["file"]).convert("RGBA")
               for kind, entry in direction["paint"].items()}
        sheet = art["walk"]
        frames = [cell(sheet, i % 2, i // 2, sheet.width // 2, sheet.height // 2) for i in range(3)]
        frames.append(art["opposite-contact"])
        for col, source in enumerate(frames):
            pose = register_pose(source, round(center), round(height) + PHASE_HEIGHT[col])
            if "head" in art:
                pose = replace_front_head(pose, art["head"])
            atlas.paste(trim_fringes(pose), (col * CELL, direction["atlas_row"] * CELL))
    return atlas


if __name__ == "__main__":
    manifest = json.loads((SOURCE_DIR / "imagegen.json").read_text(encoding="utf-8"))
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / manifest["atlas"]["path"])
    destination = parser.parse_args().output
    bake(manifest).save(destination, optimize=True)
