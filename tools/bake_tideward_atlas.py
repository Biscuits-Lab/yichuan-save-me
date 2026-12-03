"""Package hand-drawn plates and pre-cut the discovery masks for the Godot atlas."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
from shutil import copyfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets/ui/tideward-atlas"
NOTES = ROOT / "docs/tideward-atlas"
MASTERS = ROOT / "output/ui-prototypes/parchment-atlas-v3-20261202"
SIZE = (1536, 1024)
HIDES = {"hero", "moss"}


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def read_json(path):
    return json.loads(path.read_text(encoding="utf8"))


def register_plate(image, axes):
    """Register the drawn landmarks to their world coordinates, retaining all four paper edges."""
    if not axes:
        return image
    channels = []
    for axis, length in zip(("x", "y"), image.size):
        knots = [(0, 0), *axes.get(axis, []), (1, 1)]
        if any(a >= b or c >= d for (a, c), (b, d) in zip(knots, knots[1:])):
            raise ValueError(f"Invalid {axis} registration knots: {knots}")
        channels.append([(src * length, round(dst * length)) for src, dst in knots])
    xs, ys = channels
    mesh = []
    for (sx0, x0), (sx1, x1) in zip(xs, xs[1:]):
        for (sy0, y0), (sy1, y1) in zip(ys, ys[1:]):
            mesh.append(((x0, y0, x1, y1), (sx0, sy0, sx0, sy1, sx1, sy1, sx1, sy0)))
    return image.transform(image.size, Image.Transform.MESH, mesh, Image.Resampling.BICUBIC)


def expedition_portraits(map_id):
    scene = (ROOT / "scenes/tideward/maps" / f"{map_id}.tscn").read_text("utf8")
    textures = {id_: path for path, id_ in re.findall(
        r'\[ext_resource type="Texture2D" path="res://([^"]+)" id="([^"]+)"\]', scene
    )}
    for section in scene.split("\n[node ")[1:]:
        actor = re.match(r'name="NPC([^"]+)" type="Sprite2D"', section)
        graphic = re.search(r'texture = ExtResource\("([^"]+)"\)', section)
        if actor is None or graphic is None:
            continue
        with Image.open(ROOT / textures[graphic[1]]) as source:
            sprite = source.convert("RGBA")
            x0, y0, x1, y1 = sprite.getchannel("A").point(lambda pixel: 255 if pixel >= 56 else 0).getbbox()
            head = sprite.crop((x0, y0, x1, y0 + round((y1 - y0) * .47)))
        scale = 66 / max(head.size)
        head = head.resize(tuple(max(1, round(side * scale)) for side in head.size), Image.Resampling.LANCZOS)
        decal = Image.new("RGBA", (76, 76))
        decal.alpha_composite(head, ((76 - head.width) // 2, (76 - head.height) // 2))
        decal.save(ART / "heads" / f"expedition-{actor[1]}.png")


def png_part(image, mask, destination):
    bounds = mask.getbbox()
    plate = image.crop(bounds).convert("RGBA")
    plate.putalpha(mask.crop(bounds))
    plate.save(destination, format="WEBP", quality=84, method=5)
    return (
        bounds[0], bounds[1], bounds[2] - bounds[0], bounds[3] - bounds[1]
    )


def write_chart(image, layout):
    width, height = image.size
    tiles = {}
    sheet_mask = Image.new("L", SIZE, 255)
    x, y, w, h = layout["inset"]
    inset = (round(x * width), round(y * height), round((x + w) * width), round((y + h) * height))
    ImageDraw.Draw(sheet_mask).rectangle(inset, 0)
    full = image.convert("RGBA")
    full.putalpha(sheet_mask)
    full.save(ART / "plates/world.webp", quality=87, method=5)
    image.crop(inset).save(ART / "reveal/inner-inset.webp", quality=87, method=5)
    landscape = image.copy()
    paper = image.crop((width // 3, round(height * .85), width * 2 // 3, height))
    landscape.paste(paper.resize((inset[2] - inset[0], inset[3] - inset[1])), inset)

    for id_, (x, y, rx, ry) in layout["windows"].items():
        mask = Image.new("L", SIZE)
        ImageDraw.Draw(mask).ellipse(((x - rx) * width, (y - ry) * height,
                                        (x + rx) * width, (y + ry) * height), fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(8))
        # Fill an unknown landmark with nearby landscape sampled from this same painting.
        sample = [round(v * side) for v, side in zip(layout["terrain_samples"][id_], image.size * 2)]
        bounds = mask.getbbox()
        size = (bounds[2] - bounds[0], bounds[3] - bounds[1])
        landscape.paste(image.crop(sample).resize(size, Image.Resampling.LANCZOS), bounds, mask.crop(bounds))
        tiles[id_] = png_part(image, mask, ART / f"reveal/{id_}.webp")
    terrain = landscape.copy()
    for a, b, points in layout["roads"]:
        key = f"{a}-{b}"
        mask = Image.new("L", SIZE)
        pen = ImageDraw.Draw(mask)
        vertices = [(round(x * width), round(y * height)) for x, y in points]
        pen.line(vertices, 255, width=39, joint="curve")
        for x, y in (vertices[0], vertices[-1]):
            pen.ellipse((x - 19, y - 19, x + 19, y + 19), fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(5))
        dx = abs(vertices[-1][0] - vertices[0][0])
        dy = abs(vertices[-1][1] - vertices[0][1])
        verge = ImageChops.offset(terrain, 0, 40) if dx > dy else ImageChops.offset(terrain, 42, 0)
        landscape.paste(verge, (0, 0), mask)
        tiles[key] = png_part(image, mask, ART / f"reveal/{key}.webp")

    # Keep the paper and surrounding landscape between the registered landmarks.
    landscape.save(ART / "plates/world-landscape.webp", quality=87, method=5)

    file = ROOT / "scripts/tideward_atlas_chart.gd"
    body = '# Generated by tools/bake_tideward_atlas.py from the registered overview artwork.\nextends RefCounted\n\n'
    body += 'const SIZE := Vector2(%d, %d)\n' % SIZE
    body += 'const INSET := Rect2(%s)\n' % ', '.join(map(str, layout["inset"]))
    body += 'const LABELS := {\n'
    for id_, coords in layout["labels"].items():
        body += f'\t"{id_}": Vector2({coords[0]}, {coords[1]}),\n'
    body += '}\nconst LANDMARK_OVALS := {\n'
    for id_, (x, y, rx, ry) in layout["windows"].items():
        body += f'\t"{id_}": Vector4({x}, {y}, {rx}, {ry}),\n'
    body += '}\nconst PATCHES := {\n'
    for id_, (x, y, w, h) in tiles.items():
        body += f'\t"{id_}": Rect2({x}, {y}, {w}, {h}),\n'
    body += '}\nconst ROADS := {\n'
    for a, b, _ in layout["roads"]:
        body += f'\t"{a}-{b}": ["{a}", "{b}"],\n'
    file.write_text(body + '}\n', encoding="utf8", newline="\n")


def bake(source, capture, brush_source=None):
    registry = read_json(capture / "registry.json")
    plans = read_json(NOTES / "expedition-prompts.json")
    plans.update(read_json(NOTES / "regional-prompts.json"))
    art_log = {}
    for directory in ("plates", "reveal", "heads", "landmarks"):
        (ART / directory).mkdir(exist_ok=True, parents=True)
    for id_ in ["world", *registry["maps"], *(["C_high"] if "C_high" in plans else [])]:
        place = registry["maps"].get("C" if id_ == "C_high" else id_, {})
        original = source / "sources" / f"{id_}.png"
        if place.get("kind") == "expedition":
            if id_ != "C_high":
                expedition_portraits(id_)
            if id_ not in plans:
                continue
        if id_ in plans:
            original = NOTES / plans[id_]["master"]
        with Image.open(original) as image:
            if image.size != SIZE and id_ in plans:
                image = image.resize(SIZE, Image.Resampling.LANCZOS)
            if image.size != SIZE:
                raise ValueError(f"{id_}: expected 1536 × 1024, found {image.size}")
            if id_ == "world":
                write_chart(image.convert("RGB"), read_json(NOTES / "chart-layout.json"))
            else:
                plate = register_plate(image.convert("RGB"), plans.get(id_, {}).get("registration"))
                plate.save(ART / f"plates/{id_}.webp", quality=87, method=5)
        prompt = plans[id_]["prompt"] if id_ in plans else next((source / "sources").glob(id_ + "-prompt.*")).read_text("utf8")
        art_log[id_] = {"name": place.get("title", "世界行旅图") + (" · 涨潮" if id_ == "C_high" else ""),
                        "master_sha256": digest(original), "prompt": prompt}
        if id_ != "world":
            screenshot = capture / ("coop-wide.png" if id_ == "coop" else f"{id_}.png")
            art_log[id_]["layout_reference_sha256"] = plans[id_]["reference_sha256"] if id_ in plans else digest(screenshot)
            art_log[id_]["bounds"] = plans.get(id_, {}).get("bounds", place["box"])
    cast = {key for p in registry["maps"].values() if p.get("kind") != "expedition"
            for key, v in p["points"].items() if v["actor"]}
    faces = {p.stem: p for p in (source / "art/portraits").glob("*.png")}
    if not (cast | HIDES) <= faces.keys():
        raise ValueError("Missing portrait crops: " + str((cast | HIDES) - faces.keys()))
    for id_ in sorted(cast | HIDES):
        copyfile(faces[id_], ART / "heads" / (id_ + ".png"))
    for name in ("compass.webp", "fiber.webp", "atlas-hand.woff2", "OFL-LXGWWenKai.txt", "OFL-MaShanZheng.txt"):
        copyfile(source / "art" / name, ART / name)
    brush = ART / "atlas-brush.woff2"
    if brush_source is not None:
        from fontTools import subset
        options = subset.Options()
        font = subset.load_font(brush_source, options)
        font.flavor = "woff2"
        selected = subset.Subsetter(options=options)
        headings = "世界行旅图行旅外线怪物出没特殊地点当地人物"
        selected.populate(text=headings + "".join(place["title"] for place in registry["maps"].values()))
        selected.subset(font)
        font.save(brush)
    elif not brush.exists():
        copyfile(source / "art" / brush.name, brush)
    spring = NOTES / "masters/echo-spring.png"
    mask = Image.open(spring).convert("RGBA")
    alpha = mask.getchannel("A")
    if alpha.getextrema() != (0, 255):
        raise ValueError("The spring must have transparent pixels and a solid core")
    crop = mask.crop(alpha.getbbox())
    crop.thumbnail((260, 210), Image.Resampling.LANCZOS)
    crop.save(ART / "landmarks/echo-spring.webp", lossless=True, method=5)
    record = {"size": list(SIZE), "maps": art_log,
              "echo_spring": {"master": "masters/echo-spring.png", "source_sha256": digest(spring),
                              "site": "mine/echo_spring", "position": registry["maps"]["mine"]["points"]["echo_spring"]["xy"],
                              "prompt": (NOTES / "echo-spring-prompt.txt").read_text("utf8")}}
    (NOTES / "imagegen.json").write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print(f"Atlas: {len(art_log)} plates, {len(faces)} source heads, {record['echo_spring']['position']} mine marker")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--masters", type=Path, default=MASTERS)
    parser.add_argument("--capture", type=Path, required=True)
    parser.add_argument("--brush-source", type=Path, help="Optional Ma Shan Zheng TTF for updated map titles")
    args = parser.parse_args()
    bake(args.masters, args.capture, args.brush_source)

