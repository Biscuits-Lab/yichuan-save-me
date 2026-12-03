"""Bake numerical flow coordinates and wet coverage for the environment flipbooks."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT / "assets/generated/tideward/map_kit"
OUTPUT = ROOT / "assets/generated/tideward/environment_flow"
CELLS = {"forest": (48, 16), "press": (64, 16), "inner_press": (64, 16),
         "desert": (40, 20), "coast": (64, 24)}


def pigment_coverage(art, name, x, y, variant=""):
    red, green, blue = np.moveaxis(art.astype(float), 2, 0)
    wet = np.clip((blue - red - 18) / 22, 0, 1) * np.clip((green - red - 10) / 15, 0, 1)
    if name == "desert":
        wet *= (x >= 85) & (x <= 250) & (y >= 315) & (y < 465)
    elif name == "forest":
        wet *= y >= 280
    elif name == "inner_press" and variant == "remaster":
        # Only the tidal inlet at the southwest edge of the new print works feeds the moving channel.
        wet *= (x < art.shape[1] * 0.40) & (y > art.shape[0] * 0.58)
    elif name in ("press", "inner_press"):
        wet *= y >= 360
    return wet


def stream_coordinates(wet, x, y):
    """Arc length and cross-channel height along the mapped bed, in map pixels."""
    widths = wet.sum(axis=0)
    columns = np.flatnonzero(widths >= 3)
    center = (wet * y).sum(axis=0) / np.maximum(widths, 1)
    center = np.interp(np.arange(wet.shape[1]), columns, center[columns])
    center = np.convolve(np.pad(center, 13, mode="edge"), np.ones(27) / 27, mode="valid")
    arc = np.cumsum(np.hypot(1, np.gradient(center)))
    return arc[None, :] + 0.10 * (y - center), y - center


def coastal_edges(wet, x, y):
    """Pack the nearest bank normal and distance at two short foam sites."""
    result = np.full(wet.shape, 255, np.uint8)
    solid = Image.fromarray(np.uint8(wet > 0.45) * 255).filter(ImageFilter.MedianFilter(7))
    solid = np.asarray(solid) > 0
    pick = (((x >= 96) & (x <= 159) & (y >= 392) & (y <= 436)) |
            ((x >= 509) & (x <= 582) & (y >= 162) & (y <= 190)))
    eligible = solid & (wet > 0.45) & pick
    for distance in range(1, 15):
        for direction in range(8):
            angle = direction * np.pi / 4
            dx, dy = np.rint(distance * np.array([np.cos(angle), np.sin(angle)])).astype(int)
            hit = eligible & ~np.roll(solid, (-dy, -dx), axis=(0, 1))
            result[hit] = 16 + 16 * direction + distance - 1
            eligible[hit] = False
    return result


def bake(name, art, explicit=None, variant=""):
    h, w = art.shape[:2]
    y, x = np.indices((h, w))
    if variant == "r05":
        # The desert has a 2x painting in the same 768 by 512 world coordinates.
        x, y = x * (768 / w), y * (512 / h)
    wet = pigment_coverage(art, name, x, y, variant) if explicit is None else explicit
    if name in ("forest", "press", "inner_press"):
        along, across = stream_coordinates(wet, x, y)
    else:
        along, across = x + y * 0.16, y
    if explicit is not None:
        # The source and the dark outlet retain the signed local water treatment.
        wet = wet * (x >= 142) * (x <= 615)
    width, height = CELLS[name]
    guide = np.empty((h, w, 4), dtype=np.uint8)
    guide[:, :, 0] = np.floor(along) % width
    guide[:, :, 1] = np.floor(across) % height
    guide[:, :, 2] = np.rint(wet * 255)
    # B01 places animated shore crests at its two authored banks.
    guide[:, :, 3] = coastal_edges(wet, x, y) if name == "coast" and variant != "b01" else 255
    guide[guide[:, :, 2] == 0] = (0, 0, 0, 255)
    suffix = "_v04" if explicit is not None else ("_" + variant if variant else "")
    target = OUTPUT / (name + suffix + ".png")
    Image.fromarray(guide).save(target, optimize=True)
    print(f"{target.name}: {np.count_nonzero(guide[:, :, 2])} wet pixels, "
          f"{np.count_nonzero(guide[:, :, 3] < 255)} shore pixels")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--forest-coverage", type=Path)
    parser.add_argument("--registered-only", action="store_true")
    args = parser.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, variant, path in [
        ("desert", "r05", "outdoor_concept_r05/desert-ground.png"),
        ("coast", "b01", "coast_b01_p22/ground.png"),
        ("inner_press", "remaster", "field_remaster/inner_press-terrain.webp"),
    ]:
        art = np.asarray(Image.open(KIT / path).convert("RGB"))
        bake(name, art, variant=variant)
    if args.registered_only:
        return
    for name in CELLS:
        art = np.asarray(Image.open(KIT / "painted/ground" / (name + ".png")).convert("RGB"))
        bake(name, art)
        if name == "forest" and args.forest_coverage:
            mask = np.asarray(Image.open(args.forest_coverage).convert("RGB"))[:, :, 0] / 255.0
            if mask.shape != art.shape[:2]:
                raise ValueError("Forest coverage and the field camera use different dimensions")
            bake(name, art, mask)


if __name__ == "__main__":
    main()
