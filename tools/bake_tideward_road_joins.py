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


def main():
    sides = json.loads(INPUTS.read_text(encoding="utf8"))
    cores, roads = {}, {}
    for key, side in sides.items():
        if side["location"] not in cores:
            cores[side["location"]] = bands(read_image(side["core_asset"]), side["core_rect"])
        roads[key] = bands(read_image(side["road_asset"], side["region"]), side["bounds"])
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for key, side in sides.items():
        other = side["other"]
        art = bake_side(side, sides[other], cores[side["location"]], roads[key], roads[other])
        art.save(OUTPUT / (key + ".png"), optimize=True)


if __name__ == "__main__":
    main()

