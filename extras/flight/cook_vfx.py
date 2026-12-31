"""Export the four original CloudAerobatics RGBA maps and their radiance factors."""

import argparse
import json
from pathlib import Path
import shutil

import numpy as np
from PySide6.QtGui import QImage


def emitted_light(path: Path, grid: int, radiance: float) -> list:
    """Mean linear RGB times coverage, before per-view exposure compensation."""
    image = QImage(str(path)).convertToFormat(QImage.Format_RGBA8888)
    w, h = image.width(), image.height()
    if not w or not h or w % grid or h % grid:
        raise ValueError(f"Invalid {grid} by {grid} emission atlas: {path}")
    pixels = np.frombuffer(image.constBits(), np.uint8).reshape(h, w, 4)
    srgb = np.arange(256, dtype=np.float64) / 255
    linear = np.where(srgb <= .04045, srgb / 12.92, ((srgb + .055) / 1.055) ** 2.4)
    frames = []
    for row in np.vsplit(pixels, grid):
        for tile in np.hsplit(row, grid):
            # The atlas contains both sunlit smoke and hot material. Exclude
            # the cool, near-neutral smoke from the secondary light source.
            rgb = linear[tile[:, :, :3]]
            if grid > 1:
                hot = np.maximum(0., rgb[:, :, 0] - rgb[:, :, 2])
                rgb *= (hot / np.maximum(rgb[:, :, 0], 1.e-8))[:, :, None]
            energy = np.mean(rgb * tile[:, :, 3:], axis=(0, 1)) * (radiance / 255)
            frames.append(energy.round(7).tolist())
    return frames


def cook(content: Path, output: Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    materials = {}
    for role, name in (
        ("flame", "M_RaiderFire"), ("wake", "M_SmokeTrail"),
        ("jet", "M_MissileJet"), ("oil", "M_FlyBaby_OilSmoke"),
    ):
        graph = json.loads((content / "Materials" / (name + ".json")).read_bytes())["graph"]
        nodes = {node["id"]: node for node in graph["nodes"]}
        key, channel = graph["result"]["Opacity"]
        texture = nodes[key]["props"]["Texture"]
        if channel != 4 or Path(texture).name != texture:
            raise ValueError(f"Expected local RGBA texture for {name}")
        params = {"file": texture}
        if role != "oil":
            operation = nodes["Radiance"]
            expected = "Add" if role == "wake" else "Multiply"
            if (operation["class"] != "MaterialExpression" + expected
                    or operation["inputs"]["0"] != [key, 0]):
                raise ValueError(f"Unsupported radiance transfer in {name}")
            if (graph["result"]["EmissiveColor"] != ["EyeAdaptationInverse", 0]
                    or nodes["Compensation"]["props"]["R"] != 1):
                raise ValueError(f"Unsupported exposure compensation in {name}")
            params["value"] = operation["props"]["ConstB"]
            if role == "wake":
                params["base"] = graph["defaults"]["BaseColor"]
            else:
                params["light"] = emitted_light(content / "Textures" / texture,
                                                4 if role == "flame" else 1, params["value"])
        else:
            params["specular"] = graph["defaults"]["Specular"]
        shutil.copyfile(content / "Textures" / texture, output / texture)
        materials[role] = params
    (output / "materials.mjs").write_text(
        "export default " + json.dumps(materials, indent=2) + ";\n", encoding="utf-8"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Aurelis source directory")
    cook(parser.parse_args().engine / "Samples/Foundry/Content", Path(__file__).parent / "web/vfx")
