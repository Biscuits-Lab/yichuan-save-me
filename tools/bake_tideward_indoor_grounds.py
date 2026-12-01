"""Register the nine location-based cutaways and their freely placed furniture."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

from bake_tideward_scene_repaint import panel_at, shadow_masks
from bake_tideward_indoor_texels import register_texels
from tideward_surface_materials import SurfaceMaterials

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/tideward-indoor-grounds"
KIT = ROOT / "assets/generated/tideward/map_kit"
OUT = KIT / "indoor_grounds"
LANCZOS = Image.Resampling.LANCZOS


def cutout(image):
    image = image.convert("RGBA")
    alpha = np.array(image.getchannel("A"))
    alpha[alpha < 14] = 0
    alpha[alpha > 244] = 255
    image.putalpha(Image.fromarray(alpha))
    columns = np.flatnonzero((alpha > 60).sum(axis=0) >= 3)
    rows = np.flatnonzero((alpha > 60).sum(axis=1) >= 3)
    return image.crop((columns[0], rows[0], columns[-1] + 1, rows[-1] + 1))


def place_building(yard, body, top_left):
    # Ground the imported silhouette with a short contact and a softer distant edge.
    silhouette = Image.new("L", yard.size)
    silhouette.paste(body.getchannel("A"), top_left)
    for offset, blur, strength in [((6, 9), 5.0, .32), ((1, 3), 1.7, .47)]:
        shade = Image.new("RGBA", yard.size, (38, 30, 33, 0))
        shade.putalpha(silhouette.filter(ImageFilter.GaussianBlur(blur)).point(lambda x: round(x * strength)))
        yard.alpha_composite(shade, offset)
    yard.alpha_composite(body, top_left)
    return silhouette


def original_cutaway(key, spec):
    floor = Image.open(KIT / f"lighting_repaint/registered/ground/{key}.png").convert("RGBA")
    alpha = Image.new("L", floor.size)
    alpha.paste(255, tuple(spec["slab"]))
    alpha.paste(255, tuple(spec["step"]))
    floor.putalpha(alpha)
    if "wing" not in spec:
        return floor, 0
    # Reflect a pair of matching material strips at the seam, keeping texel size,
    # the original window lighting, the old door and every furniture anchor intact.
    side, width, seam = spec["wing"]
    half = width // 2
    strip = (seam - half, 0, seam, floor.height) if side == "east" else (seam, 0, seam + half, floor.height)
    tile = floor.crop(strip)
    tiles = (ImageOps.mirror(tile), tile) if side == "east" else (tile, ImageOps.mirror(tile))
    extended = Image.new("RGBA", (floor.width + width, floor.height))
    extended.paste(floor.crop((0, 0, seam, floor.height)), (0, 0))
    extended.paste(tiles[0], (seam, 0))
    extended.paste(tiles[1], (seam + half, 0))
    extended.paste(floor.crop((seam, 0, floor.width, floor.height)), (seam + width, 0))
    return extended, -width if side == "west" else 0


# Contours trace the top of each painted front wall or lintel. Only those pixels
# may occlude an actor. The opening and the floor behind it stay visible.
FRONT_CONTOURS = {
    "desert_tent": [(0,.65),(.047,.64),(.15,.84),(.38,.85),(.427,.69),(.427,.635),(.57,.635),
                    (.57,.70),(.615,.85),(.85,.85),(.945,.64),(1,.64)],
    "lighthouse_room": [(0,.65),(.065,.62),(.18,.803),(.441,.803),(.443,.89),(.558,.89),
                        (.56,.803),(.83,.803),(.92,.62),(1,.65)],
    "mine_watch": [(0,.64),(.069,.65),(.078,.857),(.40,.857),(.408,.832),(.44,.832),
                   (.44,.875),(.556,.875),(.558,.834),(.60,.834),(.605,.856),(.928,.856),
                   (.931,.65),(1,.65)],
}


def front_overlay(key, body, top_left):
    width, height = body.size
    trace = [(round(x * width), round(y * height)) for x, y in FRONT_CONTOURS[key]]
    matte = Image.new("L", body.size)
    ImageDraw.Draw(matte).polygon(trace + [(width,height),(0,height)], fill=255)
    overlay = Image.new("RGBA", body.size)
    overlay.paste(body, mask=matte)
    box = overlay.getchannel("A").getbbox()
    overlay.crop(box).save(OUT / f"{key}-front.png")
    return [top_left[0] + box[0], top_left[1] + box[1], box[2]-box[0], box[3]-box[1]]


def register_rooms(rooms, buildings=None):
    overlays = {}
    for index, (key, spec) in enumerate(rooms.items()):
        sheet = Image.open(DOC / f"exterior-{index // 3 + 1}.png")
        row = index % 3
        trim = 3
        site = sheet.crop((0, sheet.height * row // 3 + trim, sheet.width, sheet.height * (row+1) // 3 - trim))
        x, y, width, height = spec["bounds"]
        middle = spec["door"] - x
        yard = Image.new("RGBA", (width, height))
        for src_box, dest_x, dest_w in [((0,0,site.width//2,site.height),0,middle),
                                        ((site.width//2,0,site.width,site.height),middle,width-middle)]:
            yard.paste(site.crop(src_box).resize((dest_w,height),LANCZOS), (dest_x,0))
        if "shell" in spec:
            master = Image.open(DOC / "shells.png")
            shell = cutout(panel_at(master, row, 1, 3, False))
            left, top, right, bottom = spec["shell"]
            body = shell.resize((right-left,bottom-top), LANCZOS)
            overlays[key] = front_overlay(key, body, (left,top))
        else:
            body, left = original_cutaway(key,spec)
            top = 0
        silhouette = place_building(yard, body, (left-x, top-y))
        if buildings is not None:
            buildings[key] = silhouette
        yard.convert("RGB").save(OUT / f"{key}.png",optimize=True)
    return overlays


def door_sprite(sprite):
    # Register each painted doorway's clear aperture before scaling its two jambs.
    alpha = np.asarray(sprite.getchannel("A"))
    line = alpha[round(sprite.height*.83)]
    center = sprite.width//2
    left = np.flatnonzero(line[:center] > 96)[-1] + 1
    right = center + np.flatnonzero(line[center:] > 96)[0]
    jamb = round(sprite.width*.20)
    door = Image.new("RGBA",(250,116))
    for lo,hi,x,width in [(max(0,left-jamb),left,0,49),(left,right,49,152),
                            (right,min(sprite.width,right+jamb),201,49)]:
        door.paste(sprite.crop((lo,0,hi,sprite.height)).resize((width,116),LANCZOS),(x,0))
    return door


def register_furniture(rows, sized_sprites):
    atlas = Image.open(DOC / "furniture.png")
    architecture = Image.open(DOC / "doorways.png")
    sheets = [(atlas, [s for row in rows for s in row], 4, 4),
              (architecture, ["shop_door","inn_door","archive_door","relay_door","guest_screen","book_island"],2,3)]
    sprites = []
    for master, keys, columns, nrows in sheets:
        for index, key in enumerate(keys):
            sprite = cutout(panel_at(master,index,columns,nrows,True))
            folder = "doorways" if key.endswith("_door") else "furniture"
            if folder == "doorways":
                sprite = door_sprite(sprite)
            else:
                sprite.thumbnail((192,192),LANCZOS)
            (OUT / folder).mkdir(exist_ok=True)
            path = OUT / folder / f"{key}.png"
            sprite.save(path,optimize=True)
            sprites.append((path, sprite))
    sprites.extend(sized_sprites)
    masks = Image.new("RGBA", (512, ((len(sprites)+3)//4)*152), (255,255,255,0))
    specs = {}
    for index, (file, sprite) in enumerate(sprites):
        # The new sprites fit their footprint without stretching. Ignore any
        # transparent side padding when projecting the new feet and silhouette.
        left, top, right, bottom = sprite.getchannel("A").getbbox()
        box = [left, top, right-left, bottom-top]
        cast, contact = shadow_masks(sprite, box)
        cx, cy = (index % 4)*128+2, (index//4)*152+1
        for a, offset in [(cast,cy),(contact,cy+126)]:
            tile = Image.new("RGBA",a.size,(255,255,255,0))
            tile.putalpha(a)
            masks.paste(tile,(cx,offset))
        path = "res://" + file.relative_to(ROOT).as_posix()
        specs[path] = [path, box, [cx,cy,124,124], [cx,cy+126,124,24], not file.stem.startswith("wall_")]
    masks.save(OUT / "furniture-shadows.png",optimize=True)
    entries = [f"\t{json.dumps(path)}: {json.dumps(spec)}" for path,spec in specs.items()]
    (OUT / "furniture_catalog.gd").write_text(
        "extends RefCounted\n\n# Registered sprite bounds, cast mask and contact mask.\nconst PROPS := {\n" +
        ",\n".join(entries)+"\n}\n",encoding="utf-8")


if __name__ == "__main__":
    recipe = json.loads((DOC / "registration.json").read_text(encoding="utf-8"))
    (OUT / "furniture").mkdir(parents=True,exist_ok=True)
    surfaces = SurfaceMaterials()
    buildings = {}
    overlays = register_rooms(recipe["rooms"], buildings)
    sprites = register_texels(ROOT, DOC / "texel-scale", OUT, recipe["rooms"], overlays, surfaces, buildings)
    register_furniture(recipe["furniture_rows"], sprites)
    print(f"Registered {len(recipe['rooms'])} interior grounds and {len(sprites)} world-scale furniture and wall variants.")

