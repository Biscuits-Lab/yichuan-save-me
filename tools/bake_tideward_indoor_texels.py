"""Place the painted floor samples and furniture at their authored world scale."""
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from tideward_surface_materials import periodic_sample


# Sheet index, square repeat in world pixels, material contrast. Window light
# and the color of the original room are taken from the registered cutaway.
FLOORS = {
    "general_store": (0, 81, .85), "inn_room": (1, 80, .88),
    "archive_hall": (2, 64, .88), "chart_store": (3, 57, .85),
    "forest_hut": (4, 83, .88), "relay_room": (5, 83, .87),
    "desert_tent": (6, 105, .65), "lighthouse_room": (7, 65, .84),
    "mine_watch": (8, 61, .85),
}
SHEETS = {
    "workbenches": (["reading_desk", "book_desk", "counter", "boot_bench",
                     "relay_bench", "rope_bench"], [0, .34, .64, 1]),
    "storage": (["mining_bench", "produce", "bookshelf", "servers",
                 "water_jars", "breakfast"], [0, 1/3, 2/3, 1]),
    "locations": (["grocer_shelf", "scroll_shelf", "mining_shelf", "supply_counter"], [0, .51, 1]),
}
# World-space edges of the woven rug and localized light projected onto it
# or onto the tower flagstones. The registration follows the painted shell.
TENT_RUG = [(233, 310), (532, 310), (551, 417), (213, 417)]
PROJECTED_LIGHT = {
    "desert_tent": [[(203, 293), (248, 296), (381, 368), (380, 386), (284, 356), (208, 320)]],
    "lighthouse_room": [[(235, 166), (280, 166), (326, 248), (293, 263)],
                        [(461, 165), (506, 164), (563, 252), (521, 263)]],
}
LANCZOS = Image.Resampling.LANCZOS


def register_floor(room, spec, master, original, front, floors):
    index, period, contrast = FLOORS[room]
    ox, oy, width, height = spec["bounds"]
    left, top = index % 3 * master.width//3, index//3 * master.height//3
    cell = master.crop((left+4, top+4, left+master.width//3-4, top+master.height//3-4))
    tile = periodic_sample(cell, period*2)
    # Work on the floor only. The exterior, structural trim and front
    # occluder retain the exact source pixels and registration.
    matte = Image.new("L", original.size)
    boundaries = [TENT_RUG] if room == "desert_tent" else floors[room]
    for boundary in boundaries:
        polygon = [(round(x-ox), round(y-oy)) for x, y in boundary]
        ImageDraw.Draw(matte).polygon(polygon, fill=255)
    matte = matte.filter(ImageFilter.GaussianBlur(2 if room == "desert_tent" else 5))
    if front is not None:
        x, y, w, h, sprite = front
        matte.paste(0, (x-ox, y-oy, x-ox+w, y-oy+h), sprite.getchannel("A"))
    box = matte.getbbox()
    dest = original.resize((width*2, height*2), Image.Resampling.NEAREST)
    x, y, right, bottom = box
    area = (2*(right-x), 2*(bottom-y))
    light = original.filter(ImageFilter.GaussianBlur(7)).crop(box).resize(area, Image.Resampling.BILINEAR)
    # Center the sample's log color. Multiplication keeps the original light
    # falloff and hue under each window instead of baking a new light source.
    grain = np.log(np.maximum(np.asarray(tile, dtype=np.float32), 8))
    grain -= grain.mean(axis=(0, 1), keepdims=True)
    # Reduce independent color speckle while retaining the painted materials.
    gray = grain @ np.array([.2126, .7152, .0722], dtype=np.float32)
    grain = .25*grain + .75*gray[:, :, None]
    xs = (np.arange(area[0])+2*(x+ox)) % tile.width
    ys = (np.arange(area[1])+2*(y+oy)) % tile.height
    texture = np.exp(grain[ys[:, None], xs]*contrast)
    rgb = np.asarray(light, dtype=np.float32)*texture
    if room in PROJECTED_LIGHT:
        # The shell contains narrow shafts and caustics as well as ambient
        # light. Recover their edges locally so a finer ground can still catch them.
        rays = Image.new("L", original.size)
        for ray in PROJECTED_LIGHT[room]:
            ImageDraw.Draw(rays).polygon([(a-ox, b-oy) for a,b in ray], fill=255)
        weight = np.asarray(rays.filter(ImageFilter.GaussianBlur(5)).crop(box).resize(area), dtype=np.float32)/255
        detail = original.filter(ImageFilter.GaussianBlur(.75)).crop(box).resize(area, Image.Resampling.BILINEAR)
        rgb += (np.asarray(detail, dtype=np.float32)-np.asarray(light, dtype=np.float32))*weight[:,:,None]
    rgb = np.clip(rgb, 0, 255)
    dest.paste(Image.fromarray(rgb.round().astype("uint8")), (2*x, 2*y),
               matte.crop(box).resize(area, Image.Resampling.BILINEAR))
    return dest


def painted_cutouts(art):
    result = {}
    for sheet, (names, edges) in SHEETS.items():
        image = Image.open(art / f"{sheet}.png").convert("RGBA")
        for i, name in enumerate(names):
            col, row = i % 2, i//2
            split = round(image.width*.43) if sheet == "locations" and row == 1 else image.width//2
            left, right = (0, split) if col == 0 else (split, image.width)
            sprite = image.crop((left, round(image.height*edges[row]), right, round(image.height*edges[row+1])))
            alpha = np.array(sprite.getchannel("A"))
            alpha[alpha < 16] = 0
            alpha[alpha > 239] = 255
            sprite.putalpha(Image.fromarray(alpha))
            result[name] = sprite.crop(sprite.getchannel("A").getbbox())
    return result


def tall_wall(original):
    # Keep the cap, plinth and grain at native pitch. Insert another course
    # of the same registered, horizontally repeating 64-pixel painted face.
    wall = Image.new("RGBA", (64, 45))
    wall.paste(original.crop((0, 0, 64, 22)), (0, 0))
    wall.paste(original.crop((0, 3, 64, 26)), (0, 22))
    return wall


def register_texels(root, art, out, rooms, overlays, surfaces, buildings):
    master = Image.open(art / "materials.png").convert("RGB")
    painted = painted_cutouts(art)
    sizes = set()
    folder = out / "texel-scale"
    folder.mkdir(exist_ok=True)
    for room, spec in rooms.items():
        scene = (root / f"scenes/tideward/maps/{room}.tscn").read_text(encoding="utf-8")
        sizes.update(re.findall(r'/texel-scale/(\w+)_(\d+)x(\d+)\.png"', scene))
        path = out / f"{room}.png"
        with Image.open(path) as im:
            original = im.convert("RGB")
        assert list(original.size) == spec["bounds"][2:], "Register the original cutaways first"
        front = None
        if room in overlays:
            front = (*overlays[room], Image.open(out / f"{room}-front.png").convert("RGBA"))
        ground = register_floor(room, spec, master, original, front, surfaces.zones["floors"])
        ground = surfaces.paint("yards", room, ground, spec["bounds"], buildings[room])
        ground.save(path, optimize=True)

    sprites = []
    for name, w, h in sorted(sizes):
        path = folder / f"{name}_{w}x{h}.png"
        size = (int(w), int(h))
        if name.startswith("wall_"):
            sprite = tall_wall(Image.open(out.parent / f"lighting_repaint/objects/{name}.png").convert("RGBA"))
            assert sprite.size == size
        else:
            cut = painted[name].copy()
            cut.thumbnail(size, LANCZOS)
            sprite = Image.new("RGBA", size)
            sprite.paste(cut, ((size[0]-cut.width)//2, size[1]-cut.height))
        sprite.save(path, optimize=True)
        sprites.append((path, sprite))
    return sprites
