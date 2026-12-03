"""Register the ground textures on both sides of each scrolling road, in map pixels."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
INPUTS = ROOT / "docs/tideward-scene-repaint/joins.json"
OUTPUT = ROOT / "assets/generated/tideward/map_kit/lighting_repaint/joins"


def read_image(resource, region=()):
    with Image.open(ROOT / resource.removeprefix("res://")) as source:
        image = source.convert("RGBA")
        if region:
            x, y, width, height = map(int, region)
            image = image.crop((x, y, x + width, y + height))
        return image


def coordinates(box, size):
    x, y, width, height = box
    yy, xx = np.indices((size[1], size[0]))
    return x + (xx + 0.5) * width / size[0], y + (yy + 0.5) * height / size[1]


def sample(image, box, x, y):
    ix = np.floor((x - box[0]) * image.shape[1] / box[2]).astype(int)
    iy = np.floor((y - box[1]) * image.shape[0] / box[3]).astype(int)
    return image[iy.clip(0, image.shape[0] - 1), ix.clip(0, image.shape[1] - 1)]


def bands(image, box):
    radius = 4 * image.width / box[2]
    return np.asarray(image, dtype=float), np.asarray(image.filter(ImageFilter.GaussianBlur(radius)), dtype=float)


def feather(depth, width):
    t = np.clip(depth / width, 0, 1)
    return 1 - t * t * (3 - 2 * t)


def bake_side(side, other, core, road, neighbor):
    bounds = side["bounds"]
    size = tuple(map(int, side["display_texture_size"]))
    x, y = coordinates(bounds, size)
    dx, dy = side["dir"]
    cx, cy = side["core_edge"]
    ex, ey = side["edge"]
    ox, oy = other["edge"]
    # Source texels remain in the map's coordinate system, including the lateral gate offset.
    near_core = (x - cx) * dx + (y - cy) * dy
    near_join = (ex - x) * dx + (ey - y) * dy
    along = (y - ey) * dx - (x - ex) * dy
    reach = 1 + 0.14 * np.sin(along / 21) + 0.07 * np.sin(along / 9)
    raw = sample(road[0], bounds, x, y)
    soft = sample(road[1], bounds, x, y)
    result = raw.copy()
    for neighbor_bands, neighbor_box, sx, sy, depth, gain in (
        (core, side["core_rect"], x - 2 * near_core * dx, y - 2 * near_core * dy, near_core, 1.0),
        (neighbor, other["bounds"], x - ex + ox + 2 * near_join * dx, y - ey + oy + 2 * near_join * dy, near_join, 0.5),
    ):
        near = (gain * feather(depth, 25 * reach))[:, :, None]
        far = (gain * feather(depth, 64 * reach))[:, :, None]
        fine_target = sample(neighbor_bands[0], neighbor_box, sx, sy)
        soft_target = sample(neighbor_bands[1], neighbor_box, sx, sy)
        result += near * (fine_target - raw) + (far - near) * (soft_target - soft)
    return Image.fromarray(np.rint(result).clip(0, 255).astype(np.uint8))


def place_transition(base, side, owner, master):
    patch = owner["transition"]
    overlap = patch["core_overlap"]
    dx, dy = side["dir"]
    sx, sy, sw, sh = side["bounds"]
    bounds = (sx - max(0, dx) * overlap, sy - max(0, dy) * overlap,
              sw + abs(dx) * overlap, sh + abs(dy) * overlap)
    size = (round(base.width * bounds[2] / sw), round(base.height * bounds[3] / sh))
    x, y = coordinates(bounds, size)
    cx, cy = side["core_edge"]
    depth = (x - cx) * dx + (y - cy) * dy
    core = depth < 0
    base_pixels = sample(np.asarray(base), side["bounds"], x, y)
    # Both halves sample one painting in the owner's map space.
    x += owner["edge"][0] - side["edge"][0]
    y += owner["edge"][1] - side["edge"][1]
    # The fade begins inside the map so its original edge can't turn into a band.
    ex, ey = owner["edge"]
    lateral = (y - ey) * dx - (x - ex) * dy
    reach = 1 + 0.11 * np.sin(lateral / 28) + 0.07 * np.sin(lateral / 11)
    coverage = 1 - feather(depth + overlap, overlap + patch["blend_depth"] * reach)
    weight = coverage[:, :, None]
    paint = sample(master, patch["bounds"], x, y)
    result = np.where(core[:, :, None], paint, base_pixels * (1 - weight) + paint * weight)
    result[:, :, 3] = np.where(core, coverage * 255, 255)
    return Image.fromarray(np.rint(result).astype(np.uint8))


def main():
    sides = json.loads(INPUTS.read_text(encoding="utf8"))
    cores, roads, transitions = {}, {}, {}
    for key, side in sides.items():
        if side["location"] not in cores:
            cores[side["location"]] = bands(read_image(side["core_asset"]), side["core_rect"])
        roads[key] = bands(read_image(side["road_asset"], side["region"]), side["bounds"])
        if "transition" in side:
            patch = side["transition"]
            size = tuple(map(int, patch["bounds"][2:]))
            master = read_image(patch["master"]).resize(size, Image.Resampling.LANCZOS)
            transitions[key] = np.asarray(master)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for key, side in sides.items():
        other_key = side["other"]
        art = bake_side(side, sides[other_key], cores[side["location"]], roads[key], roads[other_key])
        owner = key if key in transitions else other_key
        filename = key + ".png"
        if owner in transitions:
            art = place_transition(art, side, sides[owner], transitions[owner])
            filename = key + "-v2.png"
        art.save(OUTPUT / filename, optimize=True)


if __name__ == "__main__":
    main()

