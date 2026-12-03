"""Cut the ImageGen office sheets at two texels per world unit. Run from any directory."""
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "docs/tideward-research-office"
ATLAS = ROOT / "assets/generated/tideward/map_kit/research_office/props.png"
CELL_W, CELL_H = 256, 192
FOOT_X, BODY_Y, SHADOW_Y = 120, 122, 151
# Sheet order is left to right, then top to bottom. Sizes are in world units.
SHEETS = {
    "workstations": [
        ("drafting", 66, 44), ("programming", 62, 43), ("flat_files", 53, 30),
        ("qa_console", 54, 37), ("electronics", 58, 39), ("render_control", 40, 34),
    ],
    "furnishings": [
        ("meeting_table", 69, 36), ("reception", 95, 54), ("tea_service", 63, 47),
        ("sofa", 73, 40), ("tool_chest", 27, 28), ("plan_trolley", 21, 31),
    ],
    "equipment": [
        ("server", 26, 51), ("patch_bay", 27, 51), ("backup", 38, 36),
        ("chair_back", 16, 21), ("chair_front", 16, 21), ("wall_board", 40, 24),
    ],
    "corridor": [
        ("dispatch", 36, 36), ("bench", 52, 23), ("village_sign", 23, 29), ("book_cart", 25, 24),
    ],
    "archive_furniture": [
        ("reading_desk", 70, 44), ("armchair", 30, 27), ("lamp_table", 24, 32),
        ("bookcase", 21, 32), ("plant", 24, 32), ("waypoint", 44, 56),
    ],
}


@dataclass
class Slice:
    region: tuple
    offset: tuple


def project(alpha, dx, dy):
    """Lay the painted silhouette on the floor with the feet fixed at the origin."""
    width, height = alpha.size
    left = FOOT_X - width / 2
    return alpha.transform(
        (CELL_W, 63), Image.Transform.AFFINE,
        (1, -dx / dy, -left + 23 * dx / dy, 0, -1 / dy, height + 23 / dy),
        Image.Resampling.BILINEAR,
    )


def extract(sheet, cols, index, name, width, height):
    cell_w, cell_h = sheet.width // cols, sheet.height // 2
    left, top = index % cols * cell_w, index // cols * cell_h
    # The generated waiting bench shares a cell with a tall glass panel. Use the slatted seat and legs.
    trim_top = 264 if name == "bench" else 0
    cell = sheet.crop((left, top + trim_top, left + cell_w, top + cell_h))
    alpha = cell.getchannel("A").point(lambda a: 0 if a <= 3 else a)
    solid = alpha.point(lambda a: 255 if a >= 155 else 0)
    box = solid.getbbox()
    if box is None:
        raise ValueError(f"Missing opaque pixels in {name}")
    # Keep antialiased edges and little hollows between the legs. Isolate translucent floor paint.
    body_alpha = ImageChops.multiply(alpha, solid.filter(ImageFilter.MaxFilter(5)))
    floor_alpha = ImageChops.subtract(alpha, body_alpha)
    cell.putalpha(body_alpha)
    body = cell.crop(box).resize((width * 2, height * 2), Image.Resampling.LANCZOS)
    # Register the source's painted contact to the same foot as its furniture.
    sx, sy = (box[2] - box[0]) / body.width, (box[3] - box[1]) / body.height
    painted = floor_alpha.transform(
        (CELL_W, 63), Image.Transform.AFFINE,
        (sx, 0, box[0] - sx * (FOOT_X - width), 0, sy, box[3] - sy * 23),
        Image.Resampling.BILINEAR,
    )
    return body, painted


def cast_shadow(body, painted):
    alpha = body.getchannel("A")
    cast = project(alpha, 0.22, 0.15)
    # The ankle-height part stays sharp while the raised part casts a softer, fainter shadow.
    ramp = Image.new("L", (1, 63))
    ramp.putdata([min(255, max(0, round((y - 23) * 255 / (body.height * 0.15)))) for y in range(63)])
    ramp = ramp.resize(cast.size, Image.Resampling.NEAREST)
    near = cast.filter(ImageFilter.GaussianBlur(0.75)).point(lambda a: round(a * 0.36))
    far = cast.filter(ImageFilter.GaussianBlur(2.8)).point(lambda a: round(a * 0.20))
    shade = Image.composite(far, near, ramp)
    contact = project(alpha, 0.025, 0.035).filter(ImageFilter.GaussianBlur(0.8))
    shade = ImageChops.lighter(shade, contact.point(lambda a: round(a * 0.5)))
    result = Image.new("RGBA", shade.size, (33, 26, 27, 0))
    result.putalpha(ImageChops.lighter(shade, painted).point(lambda a: 0 if a < 3 else a))
    return result


def bake():
    atlas = Image.new("RGBA", (6 * CELL_W, len(SHEETS) * CELL_H))
    slices = {}
    for row, (name, props) in enumerate(SHEETS.items()):
        with Image.open(SOURCES / f"{name}.png") as sheet:
            for index, (key, width, height) in enumerate(props):
                body, painted = extract(sheet, len(props) // 2, index, key, width, height)
                x, y = index * CELL_W, row * CELL_H
                bx, by = FOOT_X - width, BODY_Y - body.height
                atlas.paste(body, (x + bx, y + by))
                slices[key] = {"body": Slice((x + bx, y + by, *body.size), (-width, -body.height))}
                if key == "wall_board":
                    continue
                shadow = cast_shadow(body, painted)
                box = shadow.getchannel("A").getbbox()
                shadow = shadow.crop(box)
                px, py = box[0], SHADOW_Y - 23 + box[1]
                atlas.paste(shadow, (x + px, y + py))
                slices[key]["shadow"] = Slice((x + px, y + py, *shadow.size), (px - FOOT_X, py - SHADOW_Y))
    ATLAS.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(ATLAS, optimize=True)
    return slices


if __name__ == "__main__":
    bake()
