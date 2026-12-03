"""Register the two ImageGen fire loops and the moving membrane to the original waypoint."""
from pathlib import Path
from math import tau

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
MASTERS = ROOT / "docs/tideward-waypoint-animation"
ART = ROOT / "assets/generated/tideward"
CELL = (74, 92)
PAD = (12, 28)
COLUMNS = 8
FRAMES = 48
# Centre of the opening in the original 50 x 64 sprite, measured in texels.
RING = (25, 20.5)


def sample(image, x, y):
    """Bilinear lookup; callers supply premultiplied colors for translucent art."""
    x = np.clip(x, 0, image.shape[1] - 1.001)
    y = np.clip(y, 0, image.shape[0] - 1.001)
    left, top = x.astype(int), y.astype(int)
    fx, fy = (x - left)[..., None], (y - top)[..., None]
    upper = image[top, left] * (1 - fx) + image[top, left + 1] * fx
    lower = image[top + 1, left] * (1 - fx) + image[top + 1, left + 1] * fx
    return upper * (1 - fy) + lower * fy


def hardware(original, active):
    pixels = np.array(original)
    y, x = np.indices(pixels.shape[:2])
    red, green, blue = pixels[:, :, :3].astype(float).transpose(2, 0, 1)
    # Keep all relief, bronze and stone from the approved prop. Re-light its inlay and two lamp caps.
    inlay = (y <= 41) & (green > red + 6) & (blue > red + 2)
    caps = (abs(x - 11) <= 2) | (abs(x - 39) <= 2)
    caps &= (y >= 30) & (y <= 35) & (red > 125) & (red > blue * 1.3)
    mask = caps if active else caps | inlay
    shades = [(17, 57, 74), (21, 108, 134), (49, 208, 215), (199, 255, 244)] if active else [
        (68, 32, 24), (152, 65, 24), (246, 144, 45), (255, 224, 146)]
    value = np.maximum.reduce([red, green, blue])[mask]
    for channel, ramp in enumerate(zip(*shades)):
        pixels[:, :, channel][mask] = np.interp(value, (0, 88, 179, 255), ramp)
    result = Image.new("RGBA", CELL)
    result.paste(Image.fromarray(pixels), PAD)
    return result


def opening_mask(original):
    # The interior is an actual enclosed transparent component; the stone defines its silhouette.
    walls = original.getchannel("A").point(lambda a: 255 if a >= 90 else 0)
    ImageDraw.floodfill(walls, (25, 20), 128)
    inside = walls.point(lambda a: 246 if a == 128 else 0).filter(ImageFilter.MaxFilter(3))
    assert 650 < np.count_nonzero(np.asarray(inside)) < 1000
    mask = Image.new("L", CELL)
    mask.paste(inside, PAD)
    return mask


def flame_keys(sheet, row):
    keys = []
    # A long blue wisp rises across the nominal middle line into the empty gutter.
    gutter = round(sheet.height * .45)
    top, bottom = (gutter, sheet.height) if row else (0, gutter)
    for column in range(4):
        box = (round(column * sheet.width / 4), top, round((column + 1) * sheet.width / 4), bottom)
        size = (112, round((bottom - top) * 112 / (sheet.width / 4)))
        tile = sheet.crop(box).resize(size, Image.Resampling.LANCZOS).convert("RGBa")
        keys.append(np.asarray(tile, dtype=float) / 255)
    return keys


def ember_keys(sheet):
    # The four painted flame roots do not sit on the same baseline in the master.
    roots = [(317, 524), (306, 524), (318, 482), (306, 481)]
    keys = []
    for frame, (root_x, root_y) in enumerate(roots):
        x = frame % 2 * (sheet.width // 2) + root_x
        y = frame // 2 * (sheet.height // 2) + root_y
        tile = sheet.crop((x - 192, y - 360, x + 192, y + 40))
        tile = tile.resize((48, 50), Image.Resampling.LANCZOS).convert("RGBa")
        keys.append(np.asarray(tile, dtype=float) / 255)
    return keys


def flame_pose(keys, u, v, pose):
    key = int(pose)
    blend = pose - key
    blend = blend * blend * (3 - 2 * blend)
    return (1 - blend) * sample(keys[key % 4], u, v) + blend * sample(keys[(key + 1) % 4], u, v)


def ember(keys, dx, dy, time, opening):
    phase = time * tau
    height = dy - 9.5 - .6 * np.sin(phase * 2)
    tip = np.clip(-height / 22, 0, 1)
    sway = tip * (1.7 * np.sin(phase * 2 + height * .12) + .6 * np.sin(phase * 3))
    layer = flame_pose(keys, 23.5 + (dx - sway) * 1.61, 44.5 + height * 1.72, time * 8)
    coverage = layer[:, :, 3:4]
    color = layer[:, :, :3] / np.maximum(coverage, .001)
    # Carry the master's golden inner stroke through the downsample, even on sunlit cobbles.
    heat = np.clip((color[:, :, 1:2] - .52) / .30, 0, 1)
    amber = np.array([1.0, .45, .13]) + heat * np.array([0.0, .49, .55])
    color = color * .32 + amber * .68
    alpha = np.clip((coverage - .018) / .982, 0, 1) ** .85
    alpha *= opening * (.42 + .31 * heat) * (.97 + .03 * np.sin(phase))
    return Image.fromarray(np.uint8(np.clip(np.concatenate([color, alpha], axis=2), 0, 1) * 255))


def flames(keys, dx, dy, time, active):
    radius = np.hypot(dx, dy)
    tips = np.clip((radius - 15) / 14, 0, 1)
    phase = time * tau
    # Advect the tips between the four painted poses. The root stays attached to the rim.
    sway = tips * (1.3 * np.sin(2 * phase + dy * .19) + .7 * np.sin(3 * phase + dx * .23))
    lift = tips * 1.1 * np.cos(2 * phase + np.arctan2(dy, dx) * 3)
    stretch = 1 if active else 1 + .27 * np.maximum(0, radius - 18) / np.maximum(radius, 1)
    u = 55.6 + (dx + sway) * (1.52 if active else 1.37) * stretch
    v = (71.1 if active else 59.9) + (dy + lift) * (1.52 if active else 1.48) * stretch
    layer = flame_pose(keys, u, v, time * (8 if active else 4))
    opacity = layer[:, :, 3:4]
    color = layer[:, :, :3] / np.maximum(opacity, .001)
    if not active:
        color = color * .55 + np.array([1.0, .80, .42]) * .45
    alpha = np.maximum(0, (opacity - .018) / .982) ** (.73 if active else .52)
    alpha *= ((u > 0) & (u < keys[0].shape[1] - 1) & (v > 0) & (v < keys[0].shape[0] - 1))[..., None]
    # Orange fire stays close and translucent. The lit spirit flame can be read against a bright floor.
    alpha *= .97 if active else .85 + .04 * np.sin(phase * 2)
    return Image.fromarray(np.uint8(np.clip(np.concatenate([color, alpha], axis=2), 0, 1) * 255))


def membrane(art, dx, dy, time, mask):
    # Two counter-moving currents fold the painted material inside the opening.
    phase = time * tau
    x, y = dx / 17, dy / 17
    x = x + .15 * np.sin(2.7 * y + 2 * phase)
    y = y + .14 * np.sin(3.1 * x - phase + .7)
    twist = phase + .58 * np.sin(2.8 * np.hypot(x, y) + phase) + .28 * y
    u = .5 + .40 * (x * np.cos(twist) - y * np.sin(twist))
    v = .5 + .40 * (x * np.sin(twist) + y * np.cos(twist))
    size = art.shape[0] - 1
    body = sample(art, u * size, v * size)
    counter = -phase + 1.2 + .42 * np.sin(x * 2.6 - phase)
    u = .51 + .37 * (x * np.cos(counter) - y * np.sin(counter))
    v = .49 + .37 * (x * np.sin(counter) + y * np.cos(counter))
    eddies = sample(art, u * size, v * size)
    mixing = (.17 + .12 * np.sin(2.4 * x - 1.8 * y + phase))[..., None]
    light = np.clip((body * (1 - mixing) + eddies * mixing) / 255, 0, 1)
    rgb = np.clip(270 * light ** .85, 0, 255)
    layer = Image.fromarray(rgb.astype(np.uint8))
    layer.putalpha(mask)
    return layer


def main():
    original = Image.open(ART / "waypoint.png").convert("RGBA")
    sheet = Image.open(MASTERS / "flame-keys.png").convert("RGBA")
    embers = ember_keys(Image.open(MASTERS / "ember-keys.png").convert("RGBA"))
    paint = Image.open(MASTERS / "aether.png").convert("RGB").resize((128, 128), Image.Resampling.LANCZOS)
    mask = opening_mask(original)
    opening = np.asarray(mask, dtype=float)[:, :, None] / 255
    paint = np.asarray(paint, dtype=float)
    y, x = np.indices((CELL[1], CELL[0]), dtype=float)
    dx, dy = x + .5 - PAD[0] - RING[0], y + .5 - PAD[1] - RING[1]
    atlas = Image.new("RGBA", (COLUMNS * CELL[0], 2 * (FRAMES // COLUMNS) * CELL[1]))
    for state in range(2):
        active = bool(state)
        frame_art = hardware(original, active)
        keys = flame_keys(sheet, state)
        for frame in range(FRAMES):
            time = frame / FRAMES
            fire = flames(keys, dx, dy, time, active)
            center = membrane(paint, dx, dy, time, mask) if active else ember(embers, dx, dy, time, opening)
            fire = Image.alpha_composite(center, fire)
            fire.alpha_composite(frame_art)
            index = state * FRAMES + frame
            atlas.paste(fire, (index % COLUMNS * CELL[0], index // COLUMNS * CELL[1]))
    atlas.save(ART / "waypoint-flames.png", optimize=True)


if __name__ == "__main__":
    main()
