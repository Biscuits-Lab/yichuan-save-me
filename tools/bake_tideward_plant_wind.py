"""Bake the scene team's vegetation into foot-registered 16-frame wind loops.

Offline dependencies: Pillow, NumPy and opencv-python-headless.
The engine reads the finished atlases without these tools.
"""
from pathlib import Path
import hashlib
import json
import tempfile

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/tideward-plant-wind"
OUT = ROOT / "assets/generated/tideward/plant_wind"
COUNT = 16


def visible_bounds(image):
    box = image.getchannel("A").point(lambda a: 255 if a >= 24 else 0).getbbox()
    if not box:
        raise ValueError("An animation key is empty")
    return box


def foot(image):
    left, top, right, bottom = visible_bounds(image)
    pixels = np.array(image.getchannel("A"))
    start = max(top, bottom - max(3, (bottom-top)//13))
    _, x = np.nonzero(pixels[start:bottom, left:right] > 65)
    return left + float(np.median(x)), bottom


def premultiplied(image):
    a = np.asarray(image, dtype=np.float32) / 255
    a[:, :, :3] *= a[:, :, 3:4]
    return a


def rgba(a):
    alpha = np.clip(a[:, :, 3:4], 0, 1)
    rgb = np.clip(a[:, :, :3] / np.maximum(alpha, 1e-6), 0, 1)
    pixels = np.rint(np.concatenate((rgb, alpha), axis=2) * 255).astype(np.uint8)
    pixels[pixels[:, :, 3] < 5] = 0
    return Image.fromarray(pixels)


def registered_keys(sheet, original, neutral, leaf_end):
    keys = []
    for row in range(2):
        for col in range(2):
            cell = sheet.crop((col*sheet.width//2, row*sheet.height//2,
                               (col+1)*sheet.width//2, (row+1)*sheet.height//2))
            keys.append(cell.crop(visible_bounds(cell)))
    l, t, r, b = visible_bounds(original)
    sx = (r-l) / np.median([key.width for key in keys])
    sy = (b-t) / np.median([key.height for key in keys])
    nx, ny = foot(neutral)
    ref = np.asarray(neutral)[:leaf_end]
    reference_colour = np.median(ref[:, :, :3][ref[:, :, 3] > 180], axis=0)
    result = []
    for key in keys:
        resized = key.resize((max(1,round(key.width*sx)), max(1,round(key.height*sy))),
                             Image.Resampling.LANCZOS)
        kx, ky = foot(resized)
        plate = Image.new("RGBA", neutral.size)
        plate.alpha_composite(resized, (round(nx-kx), round(ny-ky)))
        a = np.array(plate)
        sample = a[:leaf_end]
        shift = reference_colour - np.median(sample[:, :, :3][sample[:, :, 3]>180], axis=0)
        a[:, :, :3] = np.clip(a[:, :, :3] + np.clip(shift,-24,24),0,255)
        result.append(premultiplied(Image.fromarray(a)))
    return result


def visual_key(a):
    rgb = a[:, :, :3] + (1-a[:, :, 3:4])*np.array([.16,.17,.125], np.float32)
    return np.uint8(np.clip(205*(rgb @ np.array([.28,.59,.13], np.float32)) + a[:, :, 3]*50,0,255))


def warp(image, x, y, interpolation=cv2.INTER_LINEAR):
    return cv2.remap(image, x.astype(np.float32), y.astype(np.float32), interpolation,
                     borderMode=cv2.BORDER_CONSTANT)


def branch_fields(spec, u, v):
    weight = np.zeros_like(u)
    offsets = np.zeros((*u.shape,2), np.float32)
    lag = np.zeros_like(u)
    for cx, cy, dx, dy, delay in spec["branches"]:
        influence = np.exp(-.5*(((u-cx)/.18)**2+((v-cy)/.18)**2))
        weight += influence
        offsets += influence[:, :, None]*np.array([dx,dy], np.float32)
        lag += influence*delay
    weight = np.maximum(weight, .12)
    activity = np.clip((spec["locked_below"]-v)/.18, 0, 1)
    activity *= activity*(3-2*activity)
    for cx, cy, rx, ry, stiffness in spec["stiff_regions"]:
        activity *= 1 - stiffness*np.exp(-.5*(((u-cx)/rx)**2+((v-cy)/ry)**2))
    return offsets/weight[:, :, None], lag/weight, activity


def painted_key(base, drawn, hand, strength, activity, u, v, x, y):
    flow = cv2.calcOpticalFlowFarneback(visual_key(base), visual_key(drawn), None,
                                       .5,4,17,5,7,1.5,0)
    flow = np.clip(cv2.GaussianBlur(flow,(0,0),1.3),-12,12)
    aligned = warp(drawn, x+flow[:, :, 0], y+flow[:, :, 1], cv2.INTER_NEAREST)
    delta = aligned-base
    # Preserve the native sharp small leaves when two independent drawings turn
    # the block of light. Areas revealed by a moving branch retain the new paint.
    interior = np.clip((np.minimum(base[:, :, 3], aligned[:, :, 3])-.68)/.22,0,1)
    broad = cv2.GaussianBlur(delta[:, :, :3], (0,0),1.25)
    delta[:, :, :3] += .87*interior[:, :, None]*(broad-delta[:, :, :3])
    distal = np.clip(.43+np.abs(u-.5)*.50+(.5-v)*.24, .34, .79)
    motion = (.43*flow + .88*hand*strength)*activity[:, :, None]
    return motion, delta*(distal*activity)[:, :, None]


def scaled(key, factor):
    return key[0]*factor, key[1]*factor


def make_loop(neutral, base, keys, times, lag, power, lock, x, y):
    images = [neutral.copy()]
    fixed = neutral.crop((0, lock, neutral.width, neutral.height))
    for idx in range(1, COUNT):
        phase = idx/COUNT
        local = np.clip(phase - lag*np.sin(np.pi*phase)**2,0,1)
        displacement = np.zeros((*x.shape,2), np.float32)
        colour = np.zeros_like(base)
        for k, (start,end) in enumerate(zip(times,times[1:])):
            active = (local>=start) & (local<end)
            blend = np.clip((local-start)/(end-start),0,1)
            blend = blend*blend*(3-2*blend)
            first = ((1-blend)*active)[:, :, None]
            last = (blend*active)[:, :, None]
            displacement += keys[k][0]*first+keys[k+1][0]*last
            colour += keys[k][1]*first+keys[k+1][1]*last
        displacement *= power
        inv = warp(displacement, x-displacement[:, :, 0], y-displacement[:, :, 1])
        frame = rgba(warp(base+power*colour, x-inv[:, :, 0], y-inv[:, :, 1], cv2.INTER_NEAREST))
        frame.paste(fixed, (0,lock))
        images.append(frame)
    return images


def audit(frames, neutral, lock):
    distinct = set()
    edges = []
    pale_pixels = []
    samples = []
    if not np.any(np.asarray(neutral)[lock:, :, 3]>128):
        raise ValueError("The registered foot lies entirely in transparent padding")
    for f in frames:
        a = np.array(f)
        visible = np.rint(a[:, :, :3]*(a[:, :, 3:4]/255)).astype(np.uint8)
        distinct.add(hashlib.sha256(visible.tobytes()).digest())
        samples.append(np.dstack((visible,a[:,:,3])).astype(np.int16))
        rgb = a[:, :, :3]
        pale_pixels.append(int(((rgb.min(2)>150) & (np.ptp(rgb,axis=2)<18) & (a[:,:,3]>25)).sum()))
        edges.append(max(int(a[0,:,3].max()),int(a[-1,:,3].max()),
                         int(a[:,0,3].max()),int(a[:,-1,3].max())))
        if not np.array_equal(a[lock:], np.asarray(neutral)[lock:]):
            raise ValueError("Wind has moved the registered foot")
    if max(edges)>24 or len(distinct)<12:
        raise ValueError(f"Clipped or inactive wind loop: border={max(edges)}, poses={len(distinct)}")
    visible_area = np.count_nonzero(np.asarray(neutral)[:, :, 3]>25)
    if max(pale_pixels)-pale_pixels[0] > max(70, visible_area*.025):
        raise ValueError("Neutral-colour halo in vegetation drawing")
    steps = [float(np.abs(samples[(i+1)%COUNT]-samples[i]).mean()) for i in range(COUNT)]
    seam_ratio = steps[-1] / max(max(steps),1e-6)
    if seam_ratio > .8:
        raise ValueError("The wrap to the neutral drawing is visibly abrupt")
    return {"distinct_visible_frames":len(distinct), "maximum_edge_alpha":max(edges),
            "extra_pale_pixels":max(pale_pixels)-pale_pixels[0], "wrap_to_peak_step":round(seam_ratio,3)}


def bake(name, spec, padding, output):
    native_path = ROOT/spec["native"]
    if hashlib.sha256(native_path.read_bytes()).hexdigest()!=spec["static_sha256"]:
        raise ValueError("The scene-team original has changed: "+name)
    original = Image.open(native_path).convert("RGBA")
    key_path = DOC/spec["painted_keys"]
    if hashlib.sha256(key_path.read_bytes()).hexdigest()!=spec["keys_sha256"]:
        raise ValueError("Unexpected key sheet: "+name)
    sheet = Image.open(key_path).convert("RGBA")
    left, top, right, below = padding
    w,h = original.size
    neutral = Image.new("RGBA",(w+left+right,h+top+below))
    neutral.paste(original, (left,top))
    body_left, body_top, body_right, body_bottom = visible_bounds(original)
    body_width, body_height = body_right-body_left, body_bottom-body_top
    lock = top+body_top+round(body_height*spec["locked_below"])
    base = premultiplied(neutral)
    drawings = registered_keys(sheet,original,neutral,lock)
    y,x = np.indices(base.shape[:2],dtype=np.float32)
    u,v = (x-left-body_left)/body_width, (y-top-body_top)/body_height
    hand,lag,activity = branch_fields(spec,u,v)
    def key(i,s):
        return painted_key(base,drawings[i],hand,s,activity,u,v,x,y)
    idle = (np.zeros_like(hand),np.zeros_like(base))
    early, east, west = key(1,.39), key(2,1), key(3,-1)
    # The left-facing sheet uses its own drawn opposing key. A flipped placement
    # can receive the same world-space gust as its unflipped neighbour.
    anchors = [0,*spec["key_times"],1]
    result = {}
    for direction, ordered, delay in (
        ("east", [idle,early,east,scaled(west,.49),idle], lag),
        ("west", [idle,scaled(west,.39),west,scaled(east,.47),idle], -lag),
    ):
        atlas = Image.new("RGBA",(COUNT*neutral.width, 2*neutral.height))
        for row, (wind,power) in enumerate((("breeze",spec["breeze_strength"]),("gust",1))):
            frames = make_loop(neutral,base,ordered,anchors,delay,power,lock,x,y)
            result[direction+"-"+wind] = audit(frames,neutral,lock)
            for i,f in enumerate(frames):
                atlas.paste(f,(i*neutral.width,row*neutral.height))
        atlas.save(output/f"{name}-{direction}.png", optimize=True)
    return result


def write_catalog(manifest, path):
    padding = ", ".join(str(p) for p in manifest["padding"])
    catalog = ["extends RefCounted", "",
               "# Generated from the scene team's registered originals by bake_tideward_plant_wind.py.",
               f"const FRAMES := {COUNT}", f"const PADDING := Vector4i({padding})",
               "const TIMINGS := {"]
    for name,spec in manifest["plants"].items():
        catalog.append(f'\t"{name}": Vector2({spec["breeze_period"]}, {spec["gust_duration"]}),')
    path.write_text("\n".join(catalog+["}",""]), encoding="utf8")


def main():
    source = DOC/"sources.json"
    original_manifest = source.read_bytes()
    manifest = json.loads(original_manifest)
    OUT.mkdir(parents=True,exist_ok=True)
    # Keep the active atlases intact until every registered specimen has passed.
    # Stage on the same filesystem for atomic per-file publication.
    with tempfile.TemporaryDirectory(dir=DOC/"keys") as temp:
        staged = Path(temp)
        results = {}
        for name,spec in manifest["plants"].items():
            results[name] = bake(name,spec,manifest["padding"],staged)
            print(name, "verified", flush=True)
        write_catalog(manifest,staged/"catalog.gd")
        (staged/"frame-checks.json").write_text(json.dumps(results,indent=2)+"\n",encoding="utf8")
        if source.read_bytes() != original_manifest:
            raise RuntimeError("The input manifest changed during the bake")
        for p in staged.iterdir():
            dst = (DOC if p.name=="frame-checks.json" else OUT)/p.name
            if not dst.exists() or dst.read_bytes()!=p.read_bytes():
                p.replace(dst)


if __name__ == "__main__":
    main()
