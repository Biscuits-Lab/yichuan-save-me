"""Register the Windcombed Prairie paintings, worn trails and editable Godot scenery."""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from bake_tideward_scene_repaint import shadow_masks
from tideward_surface_materials import periodic_sample

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets/generated/tideward/map_kit/plain_pilot"
DOC = ROOT / "docs/tideward-plain-pilot"
MASTER = DOC / "masters"
RES = "res://" + ART.relative_to(ROOT).as_posix() + "/"
DESIGN = json.loads((DOC / "layout.json").read_text("utf-8-sig"))
WORLD = tuple(DESIGN["size"])
DENSITY = 1.5
SIZE = tuple(round(side * DENSITY) for side in WORLD)
LANCZOS = Image.Resampling.LANCZOS

# Bounds on the original alpha sheets, anchor within the trimmed sprite, and solid foot half-width in body heights.
CUTS = {
    "tower": ("landmarks", (65, 3, 475, 539), .53, .964, .22),
    "windbreak": ("landmarks", (523, 151, 985, 495), .50, .945, .58),
    "landing": ("landmarks", (1005, 95, 1520, 486), .25, .936, .16),
    "kite": ("landmarks", (20, 557, 447, 995), .72, .948, .08),
    "shelter": ("landmarks", (466, 538, 991, 984), .53, .943, .39),
    "fence": ("landmarks", (1011, 652, 1532, 980), .5, .931, .64),
    "hawthorn": ("ecology", (9, 38, 508, 484), .27, .955, .11),
    "ledge": ("ecology", (514, 135, 1012, 445), .5, .929, .68),
    "scrub": ("ecology", (1024, 58, 1524, 467), .48, .94, 0),
    "foxtail": ("ecology", (25, 569, 483, 949), .47, .937, 0),
    "rushes": ("ecology", (534, 552, 985, 940), .48, .943, 0),
    "flint": ("ecology", (1004, 569, 1513, 946), .5, .936, 0),
}


def curves(points):
    """A smooth centreline with an authored width at each surveyed bend."""
    values = np.array(points, dtype=float)
    result = []
    for i in range(len(values) - 1):
        a, b = values[i:i+2]
        length = np.linalg.norm(b[:2] - a[:2])
        prev = values[max(0, i-1)]
        following = values[min(len(values)-1, i+2)]
        start = (b - prev) * (.5 if i else 1)
        end = (following - a) * (.5 if i+2 < len(values) else 1)
        for t in np.linspace(0, 1, max(2, round(length / 3.5)), endpoint=False):
            result.append((2*t**3-3*t*t+1)*a + (t**3-2*t*t+t)*start
                          + (-2*t**3+3*t*t)*b + (t**3-t*t)*end)
    return np.vstack([*result, values[-1]])


def corridor(line):
    xy, radius = line[:, :2], line[:, 2:3] * .5 + 3
    tangent = np.gradient(xy, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1, keepdims=True)
    normal = np.column_stack((-tangent[:, 1], tangent[:, 0]))
    def cap(index, angles):
        return xy[index] + radius[index] * (np.cos(angles)[:, None] * normal[index]
                                             + np.sin(angles)[:, None] * tangent[index])
    return np.vstack([xy + radius * normal, cap(-1, np.linspace(0, np.pi, 9)[1:-1]),
                      (xy - radius * normal)[::-1], cap(0, np.linspace(np.pi, 2*np.pi, 9)[1:-1])])


def trail_distance(line):
    """Normalized distance to the nearest worn strip, including its changing width."""
    field = np.full(SIZE[::-1], 3., dtype=np.float32)
    for p, q in zip(line[:-1] * DENSITY, line[1:] * DENSITY):
        reach = max(p[2], q[2]) * 1.3 + 6
        x0, y0 = np.maximum(0, np.floor(np.minimum(p[:2], q[:2]) - reach)).astype(int)
        x1, y1 = np.minimum(SIZE, np.ceil(np.maximum(p[:2], q[:2]) + reach)).astype(int)
        yy, xx = np.ogrid[y0:y1, x0:x1]
        dx, dy, dw = q - p
        t = np.clip(((xx-p[0])*dx + (yy-p[1])*dy) / max(dx*dx + dy*dy, .001), 0, 1)
        distance = np.hypot(xx-p[0]-t*dx, yy-p[1]-t*dy) / ((p[2] + t*dw)*.5)
        patch = field[y0:y1, x0:x1]
        np.minimum(patch, distance, out=patch)
    return field


def register_painting():
    # Pairs are (survey x,y, painted x,y). Pin the new painting's ruts to the surveyed bends.
    controls = np.array(DESIGN["wear_registration"], dtype=float)
    source = Image.open(MASTER/"worn_trails.png").convert("RGB").resize(SIZE, LANCZOS)
    def sample(x, y):
        distance = np.sum((controls[:, :2] - (x/DENSITY, y/DENSITY))**2, axis=1)
        weights = np.exp(-distance/110**2) / (1 + distance/25)**1.25
        shift = np.average(controls[:, 2:] - controls[:, :2], axis=0, weights=weights)
        return tuple(np.array((x,y)) + DENSITY*shift)
    mesh = []
    for y in range(0, SIZE[1], 30):
        for x in range(0, SIZE[0], 30):
            right, bottom = min(x+30, SIZE[0]), min(y+30, SIZE[1])
            corners = (sample(x,y), sample(x,bottom), sample(right,bottom), sample(right,y))
            mesh.append(((x,y,right,bottom), sum(corners, ())))
    return source.transform(SIZE, Image.Transform.MESH, mesh, Image.Resampling.BICUBIC)


def write_floor(lines):
    sections = ['[gd_scene format=3]', '[node name="Walkable" type="Node2D"]']
    polys = {key: corridor(line) for key, line in lines.items()}
    theta = np.linspace(0, 2*np.pi, 21, endpoint=False)
    for i, (x, y, radius) in enumerate(DESIGN["site_pockets"]):
        polys[f"Arrival{i}"] = np.column_stack([x + radius*np.cos(theta), y + radius*np.sin(theta)])
    for key, polygon in polys.items():
        coords = ", ".join(f"{x:.2f}, {y:.2f}" for x, y in polygon)
        sections.append(f'[node name="{key}" type="Polygon2D" parent="."]\nvisible = false\npolygon = PackedVector2Array({coords})')
    (ART/"walkable.tscn").write_text("\n\n".join(sections) + "\n", encoding="utf-8")


def materials(land, lines):
    yy, xx = np.indices(SIZE[::-1], dtype=np.float32) / DENSITY
    atlas = Image.open(MASTER / "trail_materials.png").convert("RGB")
    w, h = atlas.width//2, atlas.height//2
    material = []
    for i, period in enumerate([225, 207, 189, 254]):
        u, v = (i % 2)*w, (i // 2)*h
        cell = atlas.crop((u+7, v+7, u+w-7, v+h-7))
        tile = np.asarray(periodic_sample(cell, round(period*DENSITY)))
        col = ((xx + 7*np.sin(yy/53) + 2*np.sin((xx+yy)/24)) * DENSITY).astype(int) % tile.shape[1]
        row = ((yy + 8*np.sin(xx/78) + 3*np.sin((xx-yy)/33)) * DENSITY).astype(int) % tile.shape[0]
        material.append(tile[row, col].astype(np.float32))
    base = np.asarray(land).astype(np.float32)
    fine = np.asarray(land.convert("L"), dtype=np.float32)
    broad = np.asarray(land.convert("L").filter(ImageFilter.GaussianBlur(8)), dtype=np.float32)
    # Only the coverage changes along a shoulder. All visible colour and grain come from the paintings.
    edge_breakup = .16*np.clip((fine-broad)/30, -1.4, 1.4) + .07*np.sin(xx*.16+yy*.11)
    layer = Image.new("RGBA", SIZE)
    paint_mask = np.zeros(SIZE[::-1], dtype=np.float32)
    blend = np.clip(.44 + .29*np.sin(xx/77 + yy/49) + .14*np.cos(yy/28), .1, .86)[:, :, None]
    for style, top, alternate, opacity, widen in [
        ("flock",1,3,.65,.91), ("pasture",1,0,.85,.99), ("bank",1,2,.85,.96),
        ("wet",2,1,.83,.97), ("pack",0,3,.96,1.05)
    ]:
        paths = [t for t in DESIGN["trails"] if t["material"] == style]
        distance = np.minimum.reduce([trail_distance(lines[t["id"]]) for t in paths])
        cover = np.clip((widen-distance-edge_breakup)/(.45 if style=="flock" else .35), 0, 1)
        cover = cover*cover*(3-2*cover) * opacity
        if style == "flock":
            cover *= np.clip(.73 + .22*np.cos(xx/24+yy/41) + .11*np.sin(yy/11), .35, 1)
        if style == "wet":
            # Exposed river gravel is already in the ground painting. Keep the shallow water translucent.
            shore = np.minimum(np.clip((849-xx)/24,0,1) + np.clip((xx-933)/21,0,1),1)
            cover *= shore
        color = material[top]*(1-blend) + material[alternate]*blend
        light = np.clip(.9 + (broad-100)*.0024, .73, 1.13)[:, :, None]
        color = color*light + np.array([6., 5., 2.])
        shoulder = (np.clip(distance-.5,0,.5)*.24)[:, :, None]
        rgb = color*(1-shoulder) + base*shoulder
        overlay = Image.fromarray(np.dstack([np.clip(rgb,0,255),cover*255]).astype("uint8"))
        layer.alpha_composite(overlay)
        edge = np.clip((2.45-distance)/.91, 0, 1)
        strength = {"flock": .36, "bank": .44, "wet": .93, "pack": 1., "pasture": .97}[style]
        np.maximum(paint_mask, edge*edge*(3-2*edge)*strength, out=paint_mask)
    painting = register_painting().convert("RGBA")
    painting.putalpha(Image.fromarray(np.uint8(paint_mask*255)))
    layer.alpha_composite(painting)
    return layer


def bake_scenery():
    atlas = Image.new("RGBA", (256, len(CUTS)*128))
    output = ['[gd_scene load_steps=%d format=3]' % (3+len(CUTS)),
              '[ext_resource type="Script" path="res://scripts/tideward_map_element.gd" id="element"]',
              f'[ext_resource type="Texture2D" path="{RES}shadow-masks.png" id="shadow"]']
    objects = {}
    for row, (name, (sheet, bounds, ax, ay, solid)) in enumerate(CUTS.items()):
        sprite = Image.open(MASTER / (sheet+".png")).convert("RGBA").crop(bounds)
        rgba = np.array(sprite)
        channels = rgba.astype(int)
        rgba[:, :, 3][rgba[:, :, 3] < 9] = 0
        if sheet == "landmarks":
            # The matte includes gray-lavender painted shadow pixels. Use the shared silhouette masks for ground shadow.
            gray = ((channels[:,:,2] > channels[:,:,0]+2) & (channels[:,:,2] > channels[:,:,1]+3))
            gray[:int(.62*rgba.shape[0])] = False
            rgba[:,:,3][gray] = 0
        sprite = Image.fromarray(rgba)
        sprite = sprite.crop(sprite.getchannel("A").getbbox())
        highest = max(height for _, art, _, _, height in DESIGN["props"] if art == name)
        sprite.thumbnail((512, round(1.65 * highest)), LANCZOS)
        sprite.save(ART / (name + ".png"), optimize=True)
        w, h = sprite.size
        for mask, x in zip(shadow_masks(sprite, (0,0,w,h)), [0,128]):
            patch = Image.new("RGBA", mask.size, "white")
            patch.putalpha(mask)
            atlas.paste(patch, (x, row*128))
        objects[name] = (w, h, ax*w, ay*h, solid, row)
        output.append(f'[ext_resource type="Texture2D" path="{RES}{name}.png" id="art_{name}"]')
    atlas.save(ART / "shadow-masks.png", optimize=True)
    output += ['[node name="Elements" type="Node2D"]', '[node name="FloorShadows" type="Node2D" parent="."]']
    for name, art, x, y, height in DESIGN["props"]:
        w, h, ax, ay, solid, row = objects[art]
        scale = height/h
        width = w*scale
        left = x-ax*scale
        shadow_length = .26 if art == "landing" else .47
        vx, vy = shadow_length*height, -.25*height
        depth = max(2.7, min(13, height*.12))
        for kind, origin, axes, region, tint in [
            ("Cast",(left+vx,y+vy),(width/124,0,-vx/124,-vy/124),(0,row*128,124,124),(.13,.18,.19,.42)),
            ("Contact",(left,y-depth*.54),(width/124,0,0,depth/24),(128,row*128,124,24),(.10,.11,.13,.59)),
        ]:
            transform = ", ".join(f"{n:.6f}" for n in (*axes,*origin))
            section = [f'[node name="{name}{kind}" type="Sprite2D" parent="FloorShadows"]',
                       f'transform = Transform2D({transform})', 'texture = ExtResource("shadow")', 'centered = false',
                       'region_enabled = true', 'region_rect = Rect2(%d, %d, %d, %d)' % region,
                       'modulate = Color(%.3f, %.3f, %.3f, %.3f)' % tint, 'script = ExtResource("element")','draw_order = 0']
            output.append("\n".join(section))
        section = [f'[node name="{name}" type="Sprite2D" parent="."]', f'position = Vector2({x}, {y})',
                   f'scale = Vector2({scale:.7f}, {scale:.7f})', f'texture = ExtResource("art_{art}")',
                   'centered = false', f'offset = Vector2({-ax:.3f}, {-ay:.3f})', 'script = ExtResource("element")']
        if solid:
            radius = solid*h
            section.extend(['passage = 2',
                f'footprints = Array[PackedVector2Array]([PackedVector2Array({-radius:.2f}, {-h*.055:.2f}, 0, {-h*.085:.2f}, {radius:.2f}, {-h*.045:.2f}, {radius:.2f}, {h*.022:.2f}, {-radius:.2f}, {h*.022:.2f})])'])
        output.append("\n".join(section))
    (ART/"dressing.tscn").write_text("\n\n".join(output)+"\n", encoding="utf-8")


def main():
    ART.mkdir(parents=True, exist_ok=True)
    lines = {trail["id"]: curves(trail["points"]) for trail in DESIGN["trails"]}
    land = Image.open(MASTER / "valley.png").convert("RGB").resize(SIZE, LANCZOS)
    land.save(ART/"valley.webp", quality=95, method=6)
    materials(land, lines).save(ART/"trails.webp", quality=94, method=6, exact=True)
    write_floor(lines)
    bake_scenery()


if __name__ == "__main__":
    main()
