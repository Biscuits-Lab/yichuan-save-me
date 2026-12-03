"""Register drawn knockout keys to the battle sprite's foot and pack the two battle atlases."""

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/tideward-knockout"
OUTPUT = ROOT / "assets/generated/tideward/knockout"
CELL = (112, 88)
FRAMES = 7
SLOTS_PER_ROW = 3


def gutters(profile, count):
    """Find empty cut lines near the intended grid; the brushwork need not be perfectly centred."""
    size = len(profile)
    cuts = [0]
    for index in range(1, count):
        center = round(size * index / count)
        radius = round(size / count * 0.25)
        choices = range(center - radius, center + radius + 1)
        cut = min(choices, key=lambda x: (int(profile[x - 2:x + 3].sum()), abs(x - center)))
        cuts.append(cut)
    return [*cuts, size]


def visible_part(cell):
    alpha = cell.getchannel("A")
    bounds = alpha.point(lambda a: 255 if a >= 64 else 0).getbbox()
    if bounds is None:
        raise ValueError("missing body in a sprite cell")
    part = cell.crop(bounds)
    part.putalpha(part.getchannel("A").point(lambda a: a if a >= 12 else 0))
    return part, bounds


def keys_from(sheet, rows):
    src = Image.open(sheet).convert("RGBA")
    alpha = np.asarray(src.getchannel("A"))
    if (alpha < 10).mean() < 0.30:
        raise ValueError(f"transparent background missing in {sheet.name}")
    bodies = alpha >= 64
    y_edges = gutters(bodies.sum(axis=1), rows)
    for top, bottom in zip(y_edges, y_edges[1:]):
        x_edges = gutters(bodies[top:bottom].sum(axis=0), 4)
        for left, right in zip(x_edges, x_edges[1:]):
            part, _ = visible_part(src.crop((left, top, right, bottom)))
            if min(part.size) < 24:
                raise ValueError(f"missing drawn pose in {sheet.name} at {(left, top)}")
            yield part


def resize(sprite, width, height):
    return sprite.resize((max(1, round(width)), max(1, round(height))), Image.Resampling.LANCZOS)


def mass(sprite):
    return float(np.asarray(sprite.getchannel("A")).sum()) / 255


def registered(sprite, target_area):
    scale = math.sqrt(target_area / mass(sprite))
    scale = min(scale, 95 / sprite.width, 68 / sprite.height)
    return resize(sprite, sprite.width * scale, sprite.height * scale)


def place(sprite, center, baseline, dx=0, lift=0):
    frame = Image.new("RGBA", CELL)
    x = max(2, min(CELL[0] - sprite.width - 2, round(center + dx - sprite.width / 2)))
    y = round(baseline - lift - sprite.height)
    if y < 1:
        raise ValueError("knockout pose extends above the battle cell")
    frame.alpha_composite(sprite, (x, y))
    return frame


def make_clip(source, buckle_art, rest_art):
    idle = Image.open(source).convert("RGBA").crop((0, 0, *CELL))
    body, (left, _, right, baseline) = visible_part(idle)
    center = (left + right) / 2
    area = mass(body)
    buckle = registered(buckle_art, area)
    rest = registered(rest_art, area * 0.93)
    recoil = body.rotate(-7, Image.Resampling.BICUBIC, expand=True)
    recoil, _ = visible_part(recoil)
    fall = buckle.rotate(16, Image.Resampling.BICUBIC, expand=True)
    fall, _ = visible_part(fall)
    fall = resize(fall, (buckle.width + rest.width) * 0.5, (buckle.height + rest.height) * 0.50)
    contact = resize(rest, min(99, rest.width * 1.06), rest.height * 0.90)
    settle = resize(rest, rest.width * 0.98, rest.height * 1.04)
    frames = [
        idle,
        place(recoil, center, baseline, dx=2, lift=2),
        place(buckle, center, baseline, dx=3, lift=3),
        place(fall, center, baseline, dx=3, lift=1),
        place(contact, center, baseline, dx=3),
        place(settle, center, baseline, dx=2),
        place(rest, center, baseline, dx=2),
    ]
    if len({f.tobytes() for f in frames}) != FRAMES:
        raise ValueError(f"repeated knockout poses for {source}")
    return frames


def main():
    manifest = json.loads((SOURCE / "sources.json").read_text(encoding="utf-8"))
    species = dict.fromkeys(role["id"] for sheet in manifest["sheets"] for role in sheet["roles"])
    indexes = {name: index for index, name in enumerate(species)}
    size = (CELL[0] * FRAMES * SLOTS_PER_ROW, CELL[1] * math.ceil(len(indexes) / SLOTS_PER_ROW))
    atlases = {kind: Image.new("RGBA", size) for kind in ("base", "awakened")}
    registered_roles = set()
    for sheet in manifest["sheets"]:
        roles = sheet["roles"]
        keys = iter(keys_from(SOURCE / "masters" / (sheet["sheet"] + ".png"), math.ceil(len(roles) / 2)))
        for role in roles:
            key = (role["id"], role["form"])
            if key in registered_roles:
                raise ValueError(f"duplicate creature/form pair {key}")
            registered_roles.add(key)
            frame_images = make_clip(ROOT / role["source"], next(keys), next(keys))
            row, slot = divmod(indexes[role["id"]], SLOTS_PER_ROW)
            for frame, image in enumerate(frame_images):
                xy = ((slot * FRAMES + frame) * CELL[0], row * CELL[1])
                atlases[role["form"]].paste(image, xy)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for kind, atlas in atlases.items():
        atlas.save(OUTPUT / (kind + ".png"), optimize=True)
    (OUTPUT / "catalog.json").write_text(json.dumps(indexes, indent=2) + "\n", encoding="utf-8")
    print(f"{len(indexes)} battle species, {len(registered_roles)} forms, {len(registered_roles) * FRAMES} poses")


if __name__ == "__main__":
    main()
