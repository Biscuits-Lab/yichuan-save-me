"""Bake individually painted material joins onto the expedition maps and the press proofing floor."""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import io
import json
from pathlib import Path
import random
import re
import tempfile

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/art/expedition21-terrain"
GROUND = ROOT / "assets/generated/tideward/expedition21"
CONTENT = ROOT / "scripts/tideward_expedition_content.gd"
BORDER = 28
GRID = 4


@dataclass(frozen=True)
class Join:
    cell: int
    span: float
    variation: float
    # Horizontal location of the artist's interface, sampled from top to bottom.
    edge: tuple[float, ...]
    module: tuple[int, int] | None = None


JOINS = {
    "plain": Join(0, 94, 9, (.61,.50,.59,.75,.63,.54,.42,.45,.27,.48,.34,.48,.53)),
    "oasis": Join(1, 91, 7, (.51,.54,.43,.37,.60,.45,.25,.71,.78,.64,.49,.55,.51)),
    "sea": Join(2, 85, 8, (.49,.62,.60,.44,.21,.28,.71,.58,.39,.39,.46,.43,.46)),
    "ship": Join(3, 94, 3, (.50,.54,.30,.40,.54,.50,.51,.40,.67,.67,.36,.40,.40), (24, 8)),
    "seabed": Join(4, 87, 8, (.52,.52,.49,.75,.80,.71,.48,.27,.40,.52,.38,.36,.41)),
    "under": Join(5, 90, 7, (.65,.58,.72,.67,.76,.41,.20,.65,.56,.49,.46,.50,.52)),
    "volcano": Join(0, 103, 8, (.48,.64,.54,.60,.70,.57,.52,.57,.45,.40,.33,.38,.46)),
    "snow": Join(1, 107, 10, (.58,.47,.31,.60,.46,.44,.32,.69,.48,.34,.44,.36,.42)),
    "sky": Join(2, 89, 5, (.50,.57,.48,.26,.22,.48,.57,.54,.40,.49,.55,.45,.43)),
    "G": Join(3, 99, 8, (.57,.52,.46,.46,.65,.57,.51,.48,.42,.58,.55,.54,.45)),
    "P": Join(4, 111, 10, (.43,.39,.52,.62,.55,.43,.53,.48,.63,.61,.39,.43,.37)),
    "N": Join(5, 92, 6, (.51,.48,.33,.56,.58,.55,.35,.48,.65,.56,.49,.63,.48)),
    "H": Join(0, 96, 3, (.50,.46,.52,.67,.67,.52,.29,.52,.67,.68,.67,.51,.41), (18, 15)),
    "L": Join(1, 94, 6, (.49,.42,.36,.52,.64,.39,.27,.27,.56,.51,.42,.48,.48)),
    "K": Join(2, 99, 8, (.47,.54,.61,.57,.56,.57,.37,.28,.50,.48,.36,.53,.50)),
    "C": Join(3, 92, 7, (.46,.45,.47,.52,.42,.76,.58,.39,.33,.54,.39,.28,.41)),
    "T": Join(4, 96, 3, (.51,.50,.56,.54,.26,.24,.51,.46,.48,.57,.44,.39,.52), (21, 12)),
}


def records(name):
    match = re.search(rf"^const {name} := (.*?)(?=^const |\Z)", CONTENT.read_text("utf-8"), re.M | re.S)
    if not match:
        raise ValueError(f"Missing expedition resource {name}")
    return json.loads(match[1])


def stable_seed(area, purpose):
    return int.from_bytes(hashlib.blake2s(f"{area}/{purpose}".encode(), digest_size=4).digest(), "little")


def smooth(lo, hi, values):
    fraction = np.clip((values - lo) / (hi - lo), 0, 1)
    return fraction * fraction * (3 - 2 * fraction)


def noise(size, spacing, rng):
    w, h = size
    samples = rng.uniform(-1, 1, (max(2, round(h / spacing)), max(2, round(w / spacing)))).astype("float32")
    return np.asarray(Image.fromarray(samples).resize(size, Image.Resampling.BICUBIC))


def tiled_core(patch, size, seed, scale):
    """Reconstruct the two uninterrupted native texture layers beneath the old join."""
    rng = random.Random(seed)
    tile = patch.resize(scale, Image.Resampling.LANCZOS)
    w, h = scale
    step_x, step_y = round(w * .67), round(h * .68)
    y, x = np.mgrid[:h, :w]
    blend = np.clip(np.minimum(x / (w-step_x), y / (h-step_y)) * 255, 0, 255).astype("uint8")
    matte = Image.fromarray(blend)
    flipped = ImageOps.mirror(tile)
    canvas = Image.new("RGB", size)
    for top in range(-h, size[1] + h, step_y):
        shift = rng.randint(-w//2, 0)
        for left in range(-w + shift, size[0] + w, step_x):
            canvas.paste(flipped if rng.random() < .45 else tile, (left, top), matte)
    return np.asarray(canvas, dtype="float32")


def road_mask(layout, sites, *, tidal_only=False):
    radius = 27 if layout["index"] >= 9 else 38
    surface = Image.new("L", tuple(layout["size"]))
    draw = ImageDraw.Draw(surface)
    for key, point in sites.items():
        if tidal_only and key not in ("C5", "C6"):
            continue
        x, y = point["xy"]
        r = radius + 6
        draw.ellipse((x-r, y-r, x+r, y+r), 255)
    for start, end, bends, gate in layout["edges"]:
        if tidal_only and gate != "W4":
            continue
        points = [sites[start]["xy"], *bends, sites[end]["xy"]]
        draw.line([tuple(p) for p in points], 255, width=2*radius+2, joint="curve")
    return surface


def outlines(mask):
    """Trace oriented, closed contours, including holes inside forked paths."""
    w, h = mask.size
    cells = np.asarray(mask.resize((w//GRID, h//GRID), Image.Resampling.BOX)) >= 128
    padded = np.pad(cells, 1)
    links = {}
    for adjacent, start, end in [
        (padded[:-2,1:-1], (0,0),(1,0)), (padded[1:-1,2:], (1,0),(1,1)),
        (padded[2:,1:-1], (1,1),(0,1)), (padded[1:-1,:-2], (0,1),(0,0)),
    ]:
        for y, x in zip(*np.nonzero(cells & ~adjacent)):
            a = (int(x)+start[0], int(y)+start[1])
            b = (int(x)+end[0], int(y)+end[1])
            links.setdefault(a, []).append(b)
    while links:
        start = next(iter(links))
        at, ring = start, []
        while True:
            ring.append(at)
            onward = links[at].pop()
            if not links[at]:
                del links[at]
            at = onward
            if at == start:
                break
        points = np.asarray(ring, dtype="float32") * GRID
        # Smooth the sampling direction only. The mask is still the authored route.
        for _ in range(2):
            points = (np.roll(points, 1, axis=0) + 2*points + np.roll(points,-1,axis=0)) * .25
        if len(points) > 3:
            yield points


def contour_coordinates(mask, seed):
    """Get signed cross-edge distance and a continuous, repeatable brush sample along each bank."""
    w, h = mask.size
    nearest = np.full((h,w), float(BORDER+4)**2, dtype="float32")
    row = np.zeros((h,w), dtype="float32")
    rng = np.random.default_rng(seed)
    for points in outlines(mask):
        after = np.roll(points,-1,axis=0)
        lengths = np.hypot(*(after-points).T)
        perimeter = lengths.sum()
        periods = max(1, round(perimeter / 300))
        # Vary how far and how fast each stretch travels through the painted sample.
        lows = rng.uniform(.025,.33,periods)
        highs = rng.uniform(.67,.975,periods)
        phases = np.column_stack((lows,highs)).ravel()
        if rng.random()<.5:
            phases = 1-phases
        phases = np.append(phases,phases[0])
        knots = rng.uniform(.7,1.3,len(phases)-1).cumsum()
        knots = np.r_[0,knots/knots[-1]*perimeter]
        travelled = 0.0
        for a, b, length in zip(points, after, lengths):
            if length < .01:
                continue
            left, top = np.maximum(0, np.floor(np.minimum(a,b)-BORDER-2)).astype(int)
            right, bottom = np.minimum([w,h], np.ceil(np.maximum(a,b)+BORDER+3)).astype(int)
            yy, xx = np.mgrid[top:bottom,left:right]
            dx, dy = b-a
            t = np.clip(((xx-a[0])*dx + (yy-a[1])*dy) / (length*length), 0, 1)
            dist2 = (xx-a[0]-t*dx)**2 + (yy-a[1]-t*dy)**2
            near = nearest[top:bottom,left:right]
            take = dist2 < near
            near[take] = dist2[take]
            row[top:bottom,left:right][take] = np.interp(travelled + t[take]*length, knots, phases)
            travelled += length
    sign = np.where(np.asarray(mask)>127, 1, -1)
    return np.sqrt(nearest)*sign, row


def material_features(rgb):
    light = Image.fromarray(np.uint8(rgb)).convert("L")
    values = np.asarray(light,dtype="float32")
    grain = np.abs(values-np.asarray(light.filter(ImageFilter.GaussianBlur(3))))
    return np.dstack((rgb,grain*1.6))


def swatch_distance(pixels, side):
    """A few local colour/roughness swatches distinguish moss from stone, or cinder from lava."""
    training = side.reshape(-1,4)[::5]
    order = np.argsort(training[:,:3].mean(axis=1))
    centers = training[order[np.linspace(0,len(order)-1,6).astype(int)]].copy()
    for _ in range(5):
        assignment = np.stack([np.sum((training-c)**2,axis=1) for c in centers]).argmin(axis=0)
        for i in range(len(centers)):
            if np.any(assignment==i):
                centers[i] = training[assignment==i].mean(axis=0)
    distance = np.full(pixels.shape[:2],np.inf,dtype="float32")
    for c in centers:
        distance = np.minimum(distance,np.sum((pixels-c)**2,axis=2))
    return distance


def sample(texture, u, v):
    h, w = texture.shape[:2]
    x, y = np.clip(u,0,1)*(w-1), np.clip(v,0,1)*(h-1)
    x0, y0 = x.astype(int), y.astype(int)
    x1, y1 = np.minimum(x0+1,w-1), np.minimum(y0+1,h-1)
    fx, fy = (x-x0)[:,None], (y-y0)[:,None]
    return (texture[y0,x0]*(1-fx)+texture[y0,x1]*fx)*(1-fy) + (texture[y1,x0]*(1-fx)+texture[y1,x1]*fx)*fy


def fitted_modules(distance, fringe, local, module, area):
    """Join whole board ends and plates. Their corners stay square even on a bend."""
    height, width = distance.shape
    module_width, module_height = module
    rng = np.random.default_rng(stable_seed(area, "modules"))
    # A repair can span one plank or two neighbouring courses. Breaks in
    # successive rows have their own offset, as on the painted join.
    lengths = rng.choice([1, 1, 1, 2, 2, 3], size=height // module_height + 1) * module_height
    ends = lengths.cumsum()
    row = np.searchsorted(ends, np.arange(height), side="right")[:, None]
    center_y = (ends - lengths // 2)[row]
    widths = rng.integers(max(5, module_width * 3 // 4), module_width * 5 // 4 + 1, len(ends))[row]
    stagger = rng.integers(0, module_width, len(ends))[row]
    center_x = (np.arange(width) + stagger) // widths * widths - stagger + widths // 2
    surface = distance > 0
    surface[fringe] = local >= 0
    parts = surface[center_y.clip(0, height - 1), center_x.clip(0, width - 1)]
    antialiased = Image.fromarray(np.uint8(parts) * 255).filter(ImageFilter.GaussianBlur(.65))
    return np.asarray(antialiased, dtype="float32")[fringe, None] / 255


def bake(area, layout, sites, sheet, *, mask=None, base_key=None):
    join = JOINS[area]
    size = tuple(layout["size"])
    prior = Image.open(SOURCE/"bases"/f"{base_key or area}.webp").convert("RGB")
    if prior.size != size:
        raise ValueError(f"{area} ground and level have different dimensions")
    result = np.asarray(prior).copy()
    if mask is None:
        mask = road_mask(layout, sites)
    d, phase = contour_coordinates(mask, stable_seed(area, "contours"))
    fringe = np.abs(d)<BORDER
    rng = np.random.default_rng(stable_seed(area,"shoulders"))
    shift = join.variation*(noise(size,71,rng)*.72 + noise(size,19,rng)*.37) + noise(size,5,rng)*1.4
    width = join.span*(1+noise(size,59,rng)*.13)
    u = .5+(d[fringe]-shift[fringe])/width[fringe]
    v = np.clip(phase[fringe]+noise(size,43,rng)[fringe]*.029,0,1)

    cw, ch = sheet.width//3, sheet.height//2
    x, y = join.cell%3*cw, join.cell//3*ch
    cell = sheet.crop((x,y,x+cw,y+ch))
    idx = layout["index"]
    margin = cell.crop((6, 12, int(cw * .42), ch - 14))
    if area == "C":
        # The flooded city uses open sea beyond the cobbles. Keep ruins at the shore.
        with Image.open(SOURCE / "surfaces_a.webp") as sea:
            margin = sea.crop((1029, 13, 1208, 482)).convert("RGB")
    outer = tiled_core(margin, size, idx + 402, (202, 215))[fringe]
    inner = tiled_core(cell.crop((int(cw*.69),9,cw-8,ch-14)),size,idx+77,(180,229))[fringe]
    pair = Image.open(SOURCE/"pairs"/f"{area}.png").convert("RGB").resize((448,448),Image.Resampling.LANCZOS)
    rgb = np.asarray(pair,dtype="float32")
    features = material_features(rgb)
    left = swatch_distance(features,features[:, :68])
    right = swatch_distance(features,features[:, -68:])
    affinity = (left-right)/(left+right+65)
    # Individual flecks should keep their colour without cutting a separate hole in the bank.
    affinity_image = Image.fromarray(np.uint8(np.clip((affinity + 1) * 127.5, 0, 255)))
    affinity = np.asarray(affinity_image.filter(ImageFilter.GaussianBlur(4)), dtype="float32") / 127.5 - 1
    colour = sample(rgb,u,v)
    evidence = sample(affinity[:,:,None],u,v)[:,0]
    edge = np.interp(v,np.linspace(0,1,len(join.edge)),join.edge)
    # Real ligaments, drift lips and rubble islands can disagree with the broad traced boundary.
    shore_relief = {"oasis": .82, "sea": .72, "under": .76, "C": .67, "L": .84}
    if area in shore_relief:
        # A rounded inlet follows a run of the painted shore; avoid a series of
        # pointed notches where a sparse set of traced samples changes direction.
        stops = np.asarray(join.edge)
        at = v * (len(stops) - 1)
        step = np.minimum(at.astype(int), len(stops) - 2)
        mix = smooth(0, 1, at - step)
        edge = .5 + ((1 - mix) * stops[step] + mix * stops[step + 1] - .5) * shore_relief[area]
    local = (u-edge)*9.0 + evidence*(.55 if area in shore_relief else .80)
    softness = .42 if area in ("snow", "P", "plain", "seabed") else .28
    inside = smooth(-softness,softness,local)[:,None]
    if join.module:
        inside = fitted_modules(d, fringe, local, join.module, area)
    materials = outer*(1-inside) + inner*inside
    # Along the actual interface retain the painted contacts, cracks, vines and shallow reflections.
    pigment = (1-smooth(.045,.18,np.abs(u-edge))) * (.24 + .36*(1-smooth(.20,1.05,np.abs(local))))
    if join.module:
        pigment *= .26
    mixed = materials*(1-pigment[:,None]) + colour*pigment[:,None]
    # Keep native, world-oriented brick courses and all original terrain outside the shoulder.
    blend = (1-smooth(BORDER-10,BORDER,np.abs(d[fringe])))[:,None]
    result[fringe] = np.clip(np.rint(mixed*blend + result[fringe]*(1-blend)),0,255).astype("uint8")
    return Image.fromarray(result)


def bake_high_water(layout, sites, sheet, low):
    flood = road_mask(layout, sites, tidal_only=True)
    exposed = ImageChops.subtract(road_mask(layout, sites), flood)
    high = bake("C", layout, sites, sheet, mask=exposed, base_key="C_high")
    # Fixed quays share the identical repair in both states. Only the gated branch
    # changes shoreline when the sluice opens, and its submerged centre stays water.
    prior_low = np.asarray(Image.open(SOURCE / "bases/C.webp").convert("RGB"), dtype="int16")
    prior_high = np.asarray(Image.open(SOURCE / "bases/C_high.webp").convert("RGB"), dtype="int16")
    common = np.clip(prior_high + np.asarray(low, dtype="int16") - prior_low, 0, 255)
    distance, _ = contour_coordinates(flood, stable_seed("C", "tide"))
    weight = smooth(-BORDER, -9, distance)[:, :, None]
    return Image.fromarray(np.uint8(np.rint(common * (1 - weight) + np.asarray(high) * weight)))


def proof_floor():
    """Prepare the artist's irregular proof-sheet cutout for the existing press floor."""
    with Image.open(SOURCE / "pairs/paper_floor.png") as source:
        paper = source.convert("RGBA")
    alpha = paper.getchannel("A").point(lambda value: max(0, min(255, (value - 12) * 255 / 236)))
    bounds = alpha.getbbox()
    if bounds is None:
        raise ValueError("Empty proof-sheet art")
    paper.putalpha(alpha)
    paper = paper.crop(bounds)
    paper = paper.resize((226, round(226 * paper.height / paper.width)), Image.Resampling.LANCZOS)
    pixels = np.array(paper)
    # Match the existing warm workshop illumination while preserving the cool paper stock.
    pixels[:, :, :3] = np.rint(pixels[:, :, :3] * [.86, .83, .80]).astype("uint8")
    paper = Image.fromarray(pixels)
    result = Image.new("RGBA", (paper.width + 8, paper.height + 8))
    contact = Image.new("L", result.size)
    contact.paste(paper.getchannel("A"), (4, 4))
    result.putalpha(contact.filter(ImageFilter.GaussianBlur(.7)).point(lambda value: value * .26))
    result.alpha_composite(paper, (2, 2))
    return result


def write_texture(path, image):
    encoded = io.BytesIO()
    image.save(encoded, "WEBP", lossless=True, method=4)
    contents = encoded.getvalue()
    if path.exists() and path.read_bytes() == contents:
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as staged:
        staged_path = Path(staged.name)
    try:
        staged_path.write_bytes(contents)
        staged_path.replace(path)
    finally:
        staged_path.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("areas", nargs="*", help="Map IDs or paper. C produces both tide states.")
    parser.add_argument("--output", type=Path, default=GROUND)
    args = parser.parse_args()
    maps, sites = records("MAPS"), records("SITES")
    areas = args.areas or [*JOINS, "paper"]
    unknown = set(areas) - set(JOINS) - {"paper"}
    if unknown:
        parser.error(f"Unknown material pair: {', '.join(sorted(unknown))}")
    args.output.mkdir(parents=True, exist_ok=True)
    for area in areas:
        if area == "paper":
            write_texture(args.output / "paper_proofs.webp", proof_floor())
        else:
            layout = maps[area]
            letter = "abc"[layout["index"] // 6]
            with Image.open(SOURCE / f"surfaces_{letter}.webp") as sheet:
                low = bake(area, layout, sites[area], sheet)
                write_texture(args.output / f"{area}_ground.webp", low)
                if area == "C":
                    high = bake_high_water(layout, sites[area], sheet, low)
                    write_texture(args.output / "C_high.webp", high)
        print(area, flush=True)


if __name__ == "__main__":
    main()

