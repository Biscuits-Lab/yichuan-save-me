"""Cook the saved Foundry airfield and aircraft into public browser data.

Run from an Aurelis checkout with Build/Python/python.exe -I -B .../cook.py.
Only runtime attributes, images and object transforms enter the two archives.
"""
import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
import gzip
import json
import math
from pathlib import Path
import struct

import numpy as np
from PySide6.QtCore import QBuffer, QIODevice
from PySide6.QtGui import QImage


def read(path):
    return json.loads(path.read_bytes())


def encode(path):
    image = QImage(str(path))
    if image.isNull():
        raise ValueError(f"Cannot decode {path.name}")
    # Qt's WebP quality 100 selects VP8L. Any lower value subsamples chroma,
    # which destroys independent normal, occlusion, roughness and metal data.
    # VP8L can discard RGB where alpha is zero. Those texels still contribute
    # to filtered colours and some graphs use alpha as a separate mask.
    codec = "WEBP"
    if image.hasAlphaChannel():
        image = image.convertToFormat(QImage.Format_RGBA8888)
        rgba = np.frombuffer(image.constBits(), np.uint8).reshape(-1, 4)
        if np.any(rgba[rgba[:, 3] == 0, :3]):
            codec = "PNG"
    out = QBuffer()
    out.open(QIODevice.WriteOnly)
    if not image.save(out, codec, 100 if codec == "WEBP" else -1):
        raise ValueError(f"Cannot transcode {path.name}")
    return bytes(out.data())


class FlightCook:
    def __init__(self, content):
        self.content = content
        self.tex = {}
        self.palette = []
        self.meshes = []
        self.binary = bytearray()
        self.materials = [dict(palette=True)]

    def texture(self, node):
        texture = node.get("props", {}).get("Texture")
        if not texture:
            return None
        path = self.content / "Textures" / texture
        if path.resolve().parent != (self.content / "Textures").resolve():
            raise ValueError("Expected a local texture")
        return self.tex.setdefault(path, len(self.tex))

    @lru_cache(None)
    def material(self, key):
        graph = read(self.content / "Materials" / (key + ".json"))["graph"]
        defaults = graph["defaults"]
        settings = graph.get("settings", {})
        result = graph["result"]
        nodes = {n["id"]: n for n in graph["nodes"]}

        def source(pin):
            return nodes.get(result.get(pin, [""])[0], {})

        base = self.texture(source("BaseColor"))
        orm = self.texture(source("Roughness"))
        normal = self.texture(source("Normal"))
        metal_map = self.texture(source("Metallic"))
        ao_map = self.texture(source("AmbientOcclusion"))
        uv = {}
        for pin in ("BaseColor", "Roughness", "Metallic", "AmbientOcclusion", "Normal"):
            link = source(pin).get("inputs", {}).get("0")
            if link and nodes[link[0]]["class"] == "MaterialExpressionTextureCoordinate":
                scale = nodes[link[0]]["props"]
                uv[pin] = [scale.get("UTiling", 1), scale.get("VTiling", 1)]
        glow = source("EmissiveColor")
        if glow.get("class") == "MaterialExpressionEyeAdaptationInverse":
            glow = nodes.get(glow["inputs"]["0"][0], {})
        emissive = defaults.get("EmissiveColor", [0, 0, 0])
        emission = None
        masked_glow = None
        if glow.get("class") == "MaterialExpressionMultiply":
            first = nodes.get(glow["inputs"].get("0", [""])[0], {})
            emission = self.texture(first)
            if emission is not None:
                emissive = [glow["props"].get("ConstB", 1)] * 3
            elif first.get("class") == "MaterialExpressionConstant3Vector":
                # Instrument glass and rain film store the glint in the alpha
                # of their existing linear surface/normal texture.
                tex, channel = glow["inputs"]["1"]
                mask = self.texture(nodes[tex])
                if channel != 4 or mask is None or mask not in (orm, normal):
                    raise ValueError(f"Unexpected emission mask for {key}")
                masked_glow = "normal" if mask == normal else "roughness"
                emissive = first["props"]["Constant"][:3]
        mode = settings.get("BlendMode", "Opaque")
        rgb = defaults.get("BaseColor", [.5, .5, .5]) if base is None else [1, 1, 1]
        rough = defaults.get("Roughness", .5) if orm is None else 1
        metal = defaults.get("Metallic", 0) if "Metallic" not in result else 1
        specular = defaults.get("Specular", .5)
        occlusion = defaults.get("AmbientOcclusion", 1)
        if "AmbientOcclusion" in result and ao_map is None:
            raise ValueError(f"Unsupported occlusion graph for {key}")
        # Constant PBR materials share one draw via three nearest-sampled strips.
        dynamic = glow.get("class") == "MaterialExpressionVectorParameter"
        if not dynamic and all(t is None for t in (base, orm, normal, emission, ao_map, metal_map)) and mode == "Opaque":
            self.palette.append([*rgb, 1, occlusion, rough, metal, specular, *emissive, 1])
            return 0, len(self.palette) - 1
        mat = dict(color=rgb, rough=rough, metal=metal, emissive=emissive,
                   base=base, orm=orm, normal=normal, emission=emission,
                   spec=specular, occlusion=occlusion,
                   glint=masked_glow,
                   ao=ao_map, metallic=metal_map, uv=uv,
                   double=settings.get("TwoSided", False), transparent=mode == "Translucent",
                   opacity=1 if base is not None and "Opacity" in result else defaults.get("Opacity", 1),
                   clip=settings.get("OpacityMaskClipValue", .5) if mode == "Masked" else 0)
        if ao_map is not None:
            channel = result["AmbientOcclusion"][1]
            if channel not in range(1, 5):
                raise ValueError(f"Expected a scalar occlusion channel for {key}")
            if channel != 1:
                mat["aoChannel"] = channel - 1
        if mode == "Translucent" and settings.get("RefractionMethod", "IndexOfRefraction") != "None":
            # Refraction is independent of opacity. Clear air can have a
            # spatially varying index despite a zero coverage material.
            ior = defaults.get("Refraction", 1)
            link = source("Refraction")
            if link or ior != 1:
                optics = dict(thin=settings.get("ShadingModel") == "Thin Translucent", ior=ior)
                if link:
                    if (link["class"] != "MaterialExpressionLinearInterpolate"
                            or set(link["inputs"]) != {"2"}):
                        raise ValueError(f"Unsupported refraction graph for {key}")
                    mask, channel = link["inputs"]["2"]
                    texture = self.texture(nodes[mask])
                    if (texture is None or nodes[mask].get("inputs") or channel not in range(1, 5)
                            or nodes[mask]["props"]["SamplerType"] != "Masks"):
                        raise ValueError(f"Unsupported refraction mask for {key}")
                    optics.update(ior=link["props"]["ConstA"], high=link["props"]["ConstB"],
                                  mask=texture, channel="rgba"[channel - 1])
                mat["optics"] = optics
        if mat not in self.materials:
            self.materials.append(mat)
        return self.materials.index(mat), None

    def append(self, array):
        self.binary.extend(bytes(-len(self.binary) % 4))
        start = len(self.binary)
        self.binary.extend(array.tobytes())
        return start

    @lru_cache(None)
    def mesh(self, key, override):
        info = read(self.content / "Meshes" / (key + ".mesh.json"))
        slots = {s["sourceIndex"]: s for s in info["materialSlots"]}
        data = (self.content / "Meshes" / (key + ".glb")).read_bytes()
        magic, version, size, length, kind = struct.unpack_from("<4sIIII", data)
        if magic != b"glTF" or version != 2 or size != len(data) or kind != 0x4E4F534A:
            raise ValueError(f"Invalid GLB for {key}")
        doc = json.loads(data[20:20 + length])
        if len(doc["meshes"]) != 1 or doc["nodes"] != [{"mesh": 0}]:
            raise ValueError("Only single-mesh, identity-space flight assets are supported")

        def accessor(i, dtype, width):
            a = doc["accessors"][i]
            view = doc["bufferViews"][a["bufferView"]]
            if (a["componentType"] != (5125 if dtype == "<u4" else 5126)
                    or view.get("byteStride", width * 4) != width * 4 or "sparse" in a):
                raise ValueError("Unexpected vertex layout for " + key)
            offset = 28 + length + view.get("byteOffset", 0) + a.get("byteOffset", 0)
            return np.frombuffer(data, dtype, a["count"] * width, offset).reshape(-1, width)

        batches = defaultdict(list)
        for primitive in doc["meshes"][0]["primitives"]:
            slot = slots[primitive["material"]]
            material = override if slot["first"] == 0 else slot["material"]
            mat, palette = self.material(material or slot["material"])
            attr = primitive["attributes"]
            pos = accessor(attr["POSITION"], "<f4", 3)[:, [0, 2, 1]].copy()
            pos *= (100, -100, 100)
            norm = accessor(attr["NORMAL"], "<f4", 3)[:, [0, 2, 1]].copy()
            norm[:, 1] *= -1
            indices = accessor(primitive["indices"], "<u4", 1)
            if indices.size != slot["triangles"] * 3 or indices.max() >= len(pos):
                raise ValueError(f"Invalid triangles for {key} {slot['name']}")
            uv = np.zeros((len(pos), 2), dtype="<f4")
            if palette is not None:
                uv[:] = [palette + .5, .5]
            elif "TEXCOORD_0" in attr:
                uv[:] = accessor(attr["TEXCOORD_0"], "<f4", 2)
            batches[mat].append((pos, norm, uv, indices))

        mesh = []
        for mat, rows in batches.items():
            pos, normal, uv, indices = zip(*rows)
            count = sum(map(len, pos))
            offsets = np.cumsum([0] + list(map(len, pos[:-1])))
            index = np.concatenate([arr + off for arr, off in zip(indices, offsets)])
            ib = index.astype("<u2" if count < 65536 else "<u4")
            mesh.append(dict(mat=mat, vertices=count, indices=ib.size,
                             pos=self.append(np.concatenate(pos)),
                             normal=self.append(np.concatenate(normal)),
                             uv=self.append(np.concatenate(uv)),
                             index=self.append(ib)))
        self.meshes.append(mesh)
        return len(self.meshes) - 1

    def craft(self, name):
        doc = read(self.content / "Blueprints" / ("BP_" + name + ".json"))
        return [dict(name=c["name"], mesh=self.mesh(c["mesh"], c["material"]),
                     pose=c["relativeTransform"], parent=c.get("parent"))
                for c in doc["components"] if c.get("mesh")]

    def cook(self, output):
        folder = self.content / "Maps" / "CloudAerobatics"
        actors = {a["id"]: a for path in sorted(folder.glob("Page_Meshes_*.json")) for a in read(path)}
        world = defaultdict(list)
        wet = {}
        source_count = 0
        for actor in actors.values():
            if not set(actor.get("tags", ())).intersection(("Environment", "Coast", "Airfield")):
                continue
            if actor["id"] in ("RainVeil", "RainBand", "RainSquall"):
                continue  # Dynamic weather helpers, parked below the world at spawn.
            source_count += 1
            mesh = self.mesh(actor["mesh"], actor["material"])
            if actor["id"] in ("RunwaySurface", "Airfield45"):
                wet[actor["id"]] = mesh
            base_pose = [actor["positionCm"], actor["rotationDeg"], actor["scale"]]
            if "instances" in actor and base_pose != [[0]*3, [0]*3, [1]*3]:
                raise ValueError("Unexpected nested placement transform")
            for pos, rotation, scale in actor.get("instances", [base_pose]):
                # Group nearby instances for frustum culling. Mirrored batches
                # use a negative group transform and positive instance matrices.
                x, y, z = pos
                ring = math.hypot(x, y)
                if ring > 300000:
                    cell = ("outer", int(math.atan2(y, x) * 4 / math.pi))
                else:
                    cell = (x // 60000, 1 if y > 0 else -1)
                mirrored = math.prod(scale) < 0
                world[mesh, cell, mirrored].append(pos + rotation + scale)
        placement = [dict(mesh=mesh, mirrored=mirror, poses=poses)
                     for (mesh, _, mirror), poses in world.items()]
        craft = {key: self.craft(name) for key, name in
                 (("player", "FlyBaby"), ("wingman", "Wingman"), ("raider", "Raider"))}
        effects = {}
        for role, name in (("rocket", "air_rocket0"), ("trace", "air_trace0"),
                           ("hostileTrace", "air_trace5"), ("blast", "air_blast0")):
            actor = actors[name]
            effects[role] = self.mesh(actor["mesh"], actor["material"])
        bolt = read(self.content / "Materials" / (actors["CloudDischarge"]["material"] + ".json"))["graph"]
        mask = next(n for n in bolt["nodes"] if n["id"] == bolt["result"]["Opacity"][0])
        discharge = dict(mask=self.texture(mask), color=bolt["defaults"]["EmissiveColor"])
        output.mkdir(parents=True, exist_ok=True)
        with ThreadPoolExecutor(max_workers=4) as pool:
            images = list(pool.map(encode, self.tex))
        image_bank = bytearray()
        image_offsets = {}
        textures = []
        for image in images:
            if image not in image_offsets:
                image_offsets[image] = len(image_bank)
                image_bank.extend(image)
            textures.append([image_offsets[image], len(image)])
        aircraft = read(self.content / "Blueprints/BP_FlyBaby.json")
        variables = aircraft["variables"]
        light_keys = ("name", "parent", "visible", "relativeTransform", "color", "innerCone",
                      "outerCone", "radius", "intensityEV", "castShadows")
        spotlights = [{k: c[k] for k in light_keys} for c in aircraft["components"]
                      if c["class"] == "SpotLightComponent"]
        windscreen = {name: variables["Windscreen" + name]["default"]
                      for name in ("DropDensity", "RadiusScale", "TailRadii")}
        index = dict(format=1, world=placement, wet=wet, windscreen=windscreen,
                     discharge=discharge, spotlights=spotlights,
                     craft=craft, effects=effects, palette=self.palette,
                     materials=self.materials, meshes=self.meshes, textures=textures)
        header = json.dumps(index, separators=(",", ":"), allow_nan=False).encode()
        header += b" " * (-len(header) % 4)
        archive = gzip.compress(struct.pack("<I", len(header)) + header + self.binary, 6, mtime=0)
        (output / "coast.bin").write_bytes(archive)
        (output / "paint.bin").write_bytes(image_bank)
        print(f"{source_count} static actors, {sum(map(len, world.values()))} instances, "
              f"{len(placement)} batches, {len(self.meshes)} meshes, {len(image_offsets)} textures")
        print(f"geometry {len(archive):,} bytes, images {len(image_bank):,} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path("Samples/Foundry"))
    parser.add_argument("--out", type=Path, default=Path(__file__).parent / "web/assets")
    args = parser.parse_args()
    FlightCook(args.project / "Content").cook(args.out)
