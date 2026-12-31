"""Rebuild the in-flight GameWidget data and the shared browser HUD."""
import json
from pathlib import Path
import shutil
import sys


def cook(engine):
    web = Path(__file__).parent / "web"
    source = engine / "Samples/Foundry/Content"
    widget = json.loads((source / "Widgets/WBP_FlightHUD.json").read_bytes())
    controls = widget["controls"]
    indices = {w["name"]: i for i, w in enumerate(controls)}
    for control in controls:
        y, x = control["anchor"]
        control["anchor"] = ["LCR".index(x) / 2, "TMB".index(y) / 2]
        control["parent"] = indices[control["parent"]] if control["parent"] else -1
    bp = json.loads((source / "Blueprints/BP_FlyBaby.json").read_bytes())
    dials = {k: v["default"] for k, v in bp["variables"].items()
             if k.startswith("Radar") or k == "CockpitMagnification"}
    registry = {}
    for node in bp["nodes"]:
        if node["op"] == "AirframeBind":
            registry.update(json.loads(node["defaults"]["Resources"]))
    pilots = [registry[f"WingPilot{i}"] for i in range(len(registry)) if f"WingPilot{i}" in registry]
    weather = json.loads((source / "Effects/Squall.json").read_bytes())
    lighting = json.loads((source / "Maps/CloudAerobatics/Lights.json").read_bytes())
    post = next(l["overrides"] for l in lighting if l["type"] == "PostProcessVolume")
    conditions = {l['id']: dict(l["overrides"], height=l['positionCm'][2]/100) for l in lighting
                  if l['type'] in ('ExponentialHeightFog','VolumetricCloud')}
    # This level animates one physical material across all three weather keys.
    names = {c["cloud.material"] for c in conditions.values() if "cloud.material" in c}
    if len(names) != 1:
        raise ValueError("Expected one shared volume material")
    graph = json.loads((source / "Materials" / (names.pop() + ".json")).read_bytes())["graph"]
    parent = json.loads((engine / "Content/Materials" / (graph["parent"] + ".json")).read_bytes())["graph"]
    transfer = {n["props"]["ParameterName"]: n["props"]["DefaultValue"] for n in parent["nodes"]
                if n["id"] in ("BaseAlbedo", "TopAlbedo", "Extinction", "SkyOcclusion", "Emission")}
    for values in graph["overrides"].values():
        transfer.update({key: values[key] for key in transfer if key in values})
    conditions["transfer"] = transfer
    sun = next(l for l in lighting if l["type"] == "DirectionalLight")
    conditions["sun"] = dict(sun["overrides"], rotation=sun["rotationDeg"])
    conditions["sky"] = next(l["overrides"] for l in lighting if l["type"] == "SkyLight")
    data = dict(reference=widget.get("reference", [2560, 1440]), controls=controls, dials=dials, pilots=pilots,
                interval=bp["variables"]["InstrumentInterval"]["default"],
                rain=weather["emitters"], post=post, conditions=conditions)
    (web / "instruments.json").write_text(
        json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    (web / "vendor").mkdir(exist_ok=True)
    shutil.copyfile(engine / "Source/WebRuntime/hud.mjs", web / "vendor/hud.mjs")
    intro = (engine / "Source/WebGame/intro.html").read_text(encoding="utf-8")
    emblem = (engine / "Source/Editor/AurelisLogo.svg").read_text(encoding="utf-8")
    logo = intro.replace("<!--emblem-->", emblem.split(">", 1)[1].rsplit("</svg>", 1)[0])
    entry = web / "index.html"
    head, rest = entry.read_text(encoding="utf-8").split("<!--intro-->", 1)
    tail = rest.split("<!--/intro-->", 1)[-1]
    entry.write_text(head + "<!--intro-->" + logo + "<!--/intro-->" + tail, encoding="utf-8")


if __name__ == "__main__":
    cook(Path(sys.argv[1]))
