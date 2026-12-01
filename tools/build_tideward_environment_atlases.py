"""Bake the approved Tideward environment art into horizontal looping PNG atlases.

Run with Python 3, Pillow and NumPy. Use --check to verify shipped PNGs without writing.
"""

import argparse
import hashlib
import io
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/generated/tideward/environment_animation"
SOURCES = OUTPUT / "sources"
PROPS = ROOT / "assets/generated/tideward/map_kit/props"
RECORD = ROOT / "docs/tideward-environment-animation-imagegen.json"

# Per-species timings and the maximum painted leaf-edge travel in source pixels.
TREES = {
    "trailtree12": (SOURCES, "broad", 8, 5, 4.0),
    "trailtree11": (SOURCES, "round", 8, 5, 3.8),
    "bankcypress": (SOURCES, "fan", 8, 4, 4.0),
    "maple": (PROPS, "broad", 8, 5, 4.2),
    "orange_tree": (PROPS, "round", 8, 5, 3.8),
    "cypress": (PROPS, "spire", 8, 4, 2.8),
    "palm": (PROPS, "frond", 10, 6, 6.2),
}


def smooth(values):
    clamped = np.clip(values, 0.0, 1.0)
    return clamped * clamped * (3.0 - 2.0 * clamped)


def sway_frames(image, form, count, amplitude):
    # Bounded inverse sampling of the signed illustration. Nearest sampling retains
    # its source palette and alpha. The lower 32% and the crop edges are locked.
    pixels = np.asarray(image)
    width, height = image.size
    y, x = np.mgrid[:height, :width].astype(float)
    u, v = x / (width - 1), y / (height - 1)
    crown = smooth((0.68 - v) / 0.60)
    side = 2.0 * np.abs(u - 0.50)
    edge_x = smooth(np.minimum(x, width - 1 - x) / 8.0)
    edge_y = smooth(np.minimum(y, height - 1 - y) / 5.0)
    phase_delay = 0.42 + 1.35 * u + 0.40 * np.sin(v * 7.0 + u * 3.0)
    if form == "round":
        phase_delay = 0.35 + 1.1 * v + 0.6 * np.cos(u * 5.0)
    elif form == "spire":
        crown = smooth((0.68 - v) / 0.66) ** 1.6
        phase_delay = 0.22 + 0.7 * v
    elif form == "fan":
        phase_delay = 0.30 + 0.9 * side + 0.62 * v
    elif form == "frond":
        crown = smooth((0.64 - v) / 0.27) * (0.28 + 0.72 * side)
        phase_delay = 0.25 + 1.48 * side + 0.44 * u
    frames = [image.copy()]
    for i in range(1, count):
        phase = math.tau * i / count
        gust = math.sin(phase) + 0.15 * math.sin(2.0 * phase)
        following = np.sin(phase - phase_delay) + np.sin(phase_delay)
        bend_x = amplitude * crown * (0.65 * gust + 0.35 * following)
        lift = (0.13 + 0.28 * side) * (np.cos(phase - phase_delay) - np.cos(phase_delay))
        if form == "frond":
            lift *= 1.65
        bend_y = amplitude * crown * lift
        source_x = np.clip(np.rint(x - bend_x * edge_x).astype(int), 0, width - 1)
        source_y = np.clip(np.rint(y - bend_y * edge_y).astype(int), 0, height - 1)
        frames.append(Image.fromarray(pixels[source_y, source_x]))
    return frames


def source_art(name):
    image = Image.open(SOURCES / (name + ".png")).convert("RGBA")
    # Transparent generation can leave very low matte noise in the outer margin.
    # Strip only almost-invisible alpha before fitting the actual artwork to pixels.
    image.putalpha(image.getchannel("A").point(lambda a: 0 if a < 20 else a))
    return image


def scaled(image, size, opacity=1.0):
    resized = image.resize(size, Image.Resampling.LANCZOS)
    resized.putalpha(resized.getchannel("A").point(lambda a: 0 if a < 16 else round(a * opacity)))
    return resized


def put_center(canvas, art, center):
    x, y = center
    w, h = art.size
    canvas.alpha_composite(art, (round(x - w / 2), round(y - h / 2)))


def sheet_poses(name):
    sheet = source_art(name)
    w, h = sheet.size
    poses = []
    for row in range(3):
        for column in range(4):
            cell = sheet.crop((column*w//4, row*h//3, (column+1)*w//4, (row+1)*h//3))
            poses.append(cell.crop(cell.getchannel("A").getbbox()))
    return poses


def leaf_frames(poses, variant=False):
    travel = [(9,5),(10,8),(13,12),(19,16),(23,21),(21,26),(24,32),
              (30,39),(37,47),(40,52),(45,54),(47,54)]
    if variant:
        travel = [(9,5),(11,7),(17,10),(22,14),(27,17),(30,20),(32,26),
                  (29,34),(33,43),(38,51),(42,53),(45,53)]
    alpha = [0,0.65,0.94,1,1,1,1,1,0.98,0.88,0.46,0]
    frames = []
    for i, (pose, xy) in enumerate(zip(poses, travel)):
        width, height = pose.size
        particle = scaled(pose, (max(2, round(width*0.059)), max(2, round(height*0.059))), alpha[i])
        canvas = Image.new("RGBA", (56, 64))
        put_center(canvas, particle, xy)
        frames.append(canvas)
    return frames


def dust_frames(poses):
    # The three generated rows offer separate low and high density stages.
    order = [8,8,0,4,1,5,2,6,3,7,10,11]
    alpha = [0,0.37,0.59,0.74,0.82,0.89,0.91,0.83,0.69,0.50,0.28,0]
    centers = [(8,23),(16,23),(21,22),(26,20),(34,19),(40,18),
               (46,18),(53,17),(58,17),(65,17),(72,18),(75,18)]
    frames = []
    for i, index in enumerate(order):
        pose = poses[index]
        w, h = pose.size
        factor = 0.115 + min(i, 6)*0.008
        art = scaled(pose, (round(w*factor), max(2,round(h*factor))), alpha[i])
        canvas = Image.new("RGBA", (96,32))
        put_center(canvas, art, centers[i])
        frames.append(canvas)
    return frames


# Each glint is cut out of the ImageGen water source. Their native slopes differ.
GLINT_CROPS = [(155,199,686,283),(1320,201,1935,291),(532,259,1092,349),
               (746,319,1444,410),(504,449,884,506),(1639,293,2125,355),
               (1705,416,2126,496)]


def current_frames(glints, kind):
    # Per lane: art, width, height, y, stride, phase offset, opacity.
    # Integer periods divide the atlas width. Adjacent world tiles share a phase
    # and advance right by exactly one additional step across the last/first join.
    if kind == "stream":
        size, count = (48,16), 12
        lanes = [(1,12,3,2,24,3,0.73),(4,7,2,5,12,6,0.48),
                 (3,16,3,8,24,14,0.83),(6,8,2,13,12,2,0.49)]
    elif kind == "channel":
        size, count = (64,16), 8
        lanes = [(0,15,2,2,32,2,0.69),(5,10,2,6,16,9,0.51),
                 (2,21,3,10,32,13,0.79),(4,7,2,13,16,3,0.46)]
    else:
        size, count = (64,24), 8
        lanes = [(0,27,3,2,64,12,0.63),(5,11,2,6,32,2,0.46),
                 (3,33,4,12,64,35,0.74),(6,16,2,19,32,20,0.48)]
    width = size[0]
    frames = []
    for i in range(count):
        canvas = Image.new("RGBA", size)
        for index, w, h, y, period, offset, intensity in lanes:
            phase = math.tau * i/count
            strength = intensity * (0.90 + 0.10*math.sin(phase + offset))
            mark = scaled(glints[index], (w,h), strength)
            x = (offset + round(period * i / count)) % period
            top = y + round(0.60*math.sin(phase + index))
            for left in range(x-period, width, period):
                canvas.alpha_composite(mark, (left,top))
        frames.append(canvas)
    return frames


def pool_frames(rings):
    frames = []
    for i in range(8):
        canvas = Image.new("RGBA", (40,20))
        for offset, cx, cy, max_width in [(0.0,17,10,33),(0.48,23,8,29)]:
            age = (i/8 + offset) % 1
            size = (round(max_width*(0.35+0.65*age)), round(4 + 8*age))
            pulse = scaled(rings,size)
            # The master uses fine broken lines. Restore stroke coverage at game
            # resolution before fading the expanding ring.
            opacity = 0.86 * math.sin(math.pi * age)
            pulse.putalpha(pulse.getchannel("A").point(
                lambda coverage: round(min(255, coverage * 2.5) * opacity)
            ))
            put_center(canvas,pulse,(cx,cy))
        frames.append(canvas)
    return frames


def shore_frames(foam):
    frames = []
    # Advancing, pausing on wet sand, then draining back toward deeper water.
    for y, w, opacity in zip([12,11,10,9,7,6,5,4,4,6,8,10],
                             [30,39,47,52,56,58,60,62,60,55,47,35],
                             [0,0.16,0.35,0.54,0.73,0.82,0.79,0.64,0.48,0.28,0.12,0]):
        canvas = Image.new("RGBA",(64,16))
        wave = scaled(foam,(w,round(3 + opacity*4)),opacity)
        put_center(canvas,wave,(32,y))
        frames.append(canvas)
    return frames


def all_atlases():
    for name, (folder, form, count, fps, amplitude) in TREES.items():
        image = Image.open(folder / (name+".png")).convert("RGBA")
        yield name, fps, sway_frames(image, form, count, amplitude)
    leaves = sheet_poses("leaf")
    yield "leaf", 8, leaf_frames(leaves)
    yield "leaf-drift", 8, leaf_frames(leaves, variant=True)
    yield "dust", 8, dust_frames(sheet_poses("dust"))
    water = source_art("water")
    glints = []
    for box in GLINT_CROPS:
        cropped = water.crop(box)
        glints.append(cropped.crop(cropped.getchannel("A").getbbox()))
    for kind, fps in [("stream",8),("channel",8),("sea",6)]:
        yield kind, fps, current_frames(glints,kind)
    rings = source_art("pool")
    yield "pool", 4, pool_frames(rings.crop(rings.getchannel("A").getbbox()))
    foam = source_art("shore")
    yield "shore", 6, shore_frames(foam.crop(foam.getchannel("A").getbbox()))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def pack(name, fps, frames):
    width, height = frames[0].size
    atlas = Image.new("RGBA",(width*len(frames), height))
    keys = []
    empty = []
    for i, frame in enumerate(frames):
        assert frame.size == (width,height)
        assert frame.getchannel("A").getextrema()[0] == 0
        if not frame.getchannel("A").getbbox():
            empty.append(i)
        if i not in empty:
            keys.append(digest(frame.tobytes()))
        if name in TREES:
            foot = (0,math.ceil(height*0.68),width,height)
            assert frame.crop(foot).tobytes() == frames[0].crop(foot).tobytes(), name
        atlas.paste(frame,(i*width,0))
    assert len(set(keys)) == len(keys), (name, "duplicate visible frames")
    assert empty == ([0,len(frames)-1] if name in ("leaf","leaf-drift","dust","shore") else []), (name,empty)
    png = io.BytesIO()
    atlas.save(png,format="PNG",optimize=True)
    payload = png.getvalue()
    return payload, {"frame_size": [width,height], "frames": len(frames), "fps": fps,
                     "layout": "horizontal", "transparent_frames": empty, "sha256": digest(payload)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check",action="store_true",help="compare regenerated pixels to shipped atlases without writing")
    check = parser.parse_args().check
    record = json.loads(RECORD.read_text(encoding="utf-8"))
    for entry in record["sources"].values():
        assert digest((ROOT/entry["file"]).read_bytes()) == entry["sha256"], entry["file"]
    info = {}
    for name, fps, frames in all_atlases():
        png, info[name] = pack(name,fps,frames)
        path = OUTPUT/(name+".png")
        if check:
            assert path.read_bytes() == png, path
        elif not path.is_file() or path.read_bytes() != png:
            transient = path.with_suffix(".png.baking")
            transient.write_bytes(png)
            transient.replace(path)
        print(name, len(frames), "frames", frames[0].size, fps, "fps")
    if check:
        assert info == record["atlases"], "Manifest and atlases disagree."
    else:
        record["atlases"] = info
        RECORD.write_text(json.dumps(record,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")


if __name__ == "__main__":
    main()

