"""World-registered ImageGen ground samples for outdoor courts and room exteriors."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/tideward-surface-scale"
# Cell in the painted sheet, repeat length in world units, local contrast.
MATERIALS = {
    "village_cobble": (0, 112, .90), "moss_paving": (1, 111, .94),
    "workshop_stone": (2, 87, .87), "archive_stone": (3, 87, .93),
    "harbor_setts": (4, 105, .91), "trail_gravel": (5, 103, .89),
    "woodland_path": (6, 103, .83), "sand": (7, 101, .74),
    "meadow": (8, 83, .89),
}


def periodic_sample(cell, size):
    # Overlap the ends in both directions, keeping the original painted grain.
    values = np.asarray(cell, dtype=np.float32)
    for axis in (0, 1):
        v = np.moveaxis(values, axis, 0)
        overlap = len(v) // 12
        t = np.linspace(0, 1, overlap, dtype=np.float32)[:, None, None]
        t = t*t*(3-2*t)
        joined = v[-overlap:]*(1-t) + v[:overlap]*t
        values = np.moveaxis(np.concatenate((joined, v[overlap:-overlap])), 0, axis)
    return Image.fromarray(values.round().astype("uint8")).resize((size, size), Image.Resampling.LANCZOS)


class SurfaceMaterials:
    def __init__(self):
        self.zones = json.loads((DOC / "registration.json").read_text(encoding="utf-8"))
        with Image.open(DOC / "outdoor-materials.png") as master:
            self.samples = {}
            for name, (index, _, _) in MATERIALS.items():
                col, row = index % 3, index//3
                bounds = (col*master.width//3+4, row*master.height//3+4,
                          (col+1)*master.width//3-4, (row+1)*master.height//3-4)
                self.samples[name] = master.crop(bounds).convert("RGB")
        self.grain = {}

    def get_grain(self, material, density):
        key = (material, density)
        if key not in self.grain:
            _, period, amplitude = MATERIALS[material]
            sample = periodic_sample(self.samples[material], round(period*density))
            color = np.log(np.maximum(np.asarray(sample, dtype=np.float32), 8))
            color -= color.mean(axis=(0, 1), keepdims=True)
            gray = color @ np.array([.2126,.7152,.0722], dtype=np.float32)
            self.grain[key] = np.exp((.65*color+.35*gray[:,:,None])*amplitude)
        return self.grain[key]

    def paint(self, group, area, original, bounds, building=None):
        zones = self.zones[group].get(area)
        if not zones:
            return original
        ox, oy, width, height = bounds
        density = original.width / width
        if abs(original.height/height-density) > .0001:
            raise ValueError(f"Unequal world axes for {area}")
        base = original.convert("RGB")
        dest = base.copy()
        protected = None
        if building is not None:
            protected = building.resize(base.size, Image.Resampling.NEAREST)
            # Keep the shell, threshold and ground contact intact at the full
            # final resolution, including the first pixels outside the sill.
            guard = np.asarray(protected.filter(ImageFilter.GaussianBlur(3*density)), dtype=np.float32)
            protected = Image.fromarray(np.maximum(np.array(protected),np.clip(guard*2,0,255)).astype("uint8"))
            for polygon in self.zones["yard_details"].get(area, []):
                points = [(round((x-ox)*density),round((y-oy)*density)) for x,y in polygon]
                ImageDraw.Draw(protected).polygon(points, fill=255)
        # Preserve the registered illumination and material hue at scales
        # larger than the old mortar and gravel. New joints come from the art.
        light = base.filter(ImageFilter.GaussianBlur(9*density))
        for material, polygons in zones.items():
            matte = Image.new("L", base.size)
            for polygon in polygons:
                points = [(round((x-ox)*density),round((y-oy)*density)) for x,y in polygon]
                ImageDraw.Draw(matte).polygon(points, fill=255)
            matte = matte.filter(ImageFilter.GaussianBlur((4 if group == "yards" else 5)*density))
            box = matte.getbbox()
            if not box:
                continue
            x,y,right,bottom = box
            weight = np.array(matte.crop(box), dtype=np.float32)
            if protected is not None:
                weight *= 1-np.asarray(protected.crop(box),dtype=np.float32)/255
            cols = np.arange(x, right)
            rows = np.arange(y, bottom)
            if group == "fields":
                # Feather inward. The outer arris of the platform, its vertical
                # face and the neighboring meadow remain the registered art.
                weight = 255*np.clip((weight/255-.54)/.44,0,1)
                # The exterior road joins sample the existing boundary texels.
                margin = np.minimum(np.minimum(cols, base.width-1-cols)[None,:],
                                    np.minimum(rows, base.height-1-rows)[:,None])/density
                weight *= np.clip((margin-2)/12, 0, 1)
                if area in ("press", "inner_press"):
                    rgb = np.asarray(base.crop(box), dtype=np.int16)
                    wet = (rgb[:,:,1]-rgb[:,:,0]>10) & (rgb[:,:,2]-rgb[:,:,0]>5)
                    weight[wet] = 0
            grain = self.get_grain(material, density)
            pitch = grain.shape[0]
            # Use the same material pitch on either side of a door. Changing
            # the room bounds or the PNG resolution never scales the paving.
            xs = (cols+round(ox*density)) % pitch
            ys = (rows+round(oy*density)) % pitch
            paint = np.asarray(light.crop(box), dtype=np.float32)*grain[ys[:,None],xs]
            result = Image.fromarray(np.clip(paint, 0, 255).round().astype("uint8"))
            dest.paste(result, (x,y), Image.fromarray(weight.round().astype("uint8")))
        return dest.convert(original.mode)
