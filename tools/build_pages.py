"""Build the Pages library, single-player games and entry to the LAN lobby."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from build_web import copy_resources, export_web, fetch_template, stage_tideward
from check_startup import ENGINE, ROOT, run_godot
from serve_lan_web import LOBBY_URL


DUNGEON_ART = "assets/generated/dungeon"
FIGHTER = ROOT / "extras/port09"
FLIGHT = ROOT / "extras/flight"
SINGLE_PLAYER_SCRIPTS = ("scripts/audio.gd", "scripts/gamepad.gd", "scripts/sprite_atlas.gd")
MODES = {
    "dungeon": (
        "公主抢救计划", "scenes/main.tscn", "dungeon_*",
        (
            DUNGEON_ART, "assets/generated/mode_library", "assets/audio",
            "scripts/mode_library.gd", "scripts/lan", *SINGLE_PLAYER_SCRIPTS,
        ),
    ),
    "sandbox": (
        "像素旷野", "scenes/sandbox.tscn", "sandbox_*",
        (
            "assets/generated/sandbox", "assets/audio", f"{DUNGEON_ART}/icons",
            f"{DUNGEON_ART}/cast.png", f"{DUNGEON_ART}/heide-animations.png",
            f"{DUNGEON_ART}/items.png", f"{DUNGEON_ART}/jiahao.png", *SINGLE_PLAYER_SCRIPTS,
        ),
    ),
}


def stage_mode(project: Path, mode: str) -> None:
    _, scene, script_pattern, resources = MODES[mode]
    scripts = tuple(
        path.relative_to(ROOT).as_posix() for path in (ROOT / "scripts").glob(script_pattern)
        if path.suffix in (".gd", ".gdshader", ".gdshaderinc")
    )
    copy_resources(project, (
        "assets/icon.svg", "assets/fonts", "scripts/web_library.gd", "web/shell.html",
        "export_presets.cfg", ".tools/export_templates/web_nothreads_release.zip",
        scene, *scripts, *resources,
    ))
    config = (ROOT / "project.godot").read_text(encoding="utf-8")
    config = re.sub(r'^run/main_scene=.*$', f'run/main_scene="res://{scene}"', config, flags=re.MULTILINE)
    if mode == "sandbox":
        config = re.sub(r'^LanSession="[^"]+"\n', "", config, flags=re.MULTILINE)
    (project / "project.godot").write_text(config, encoding="utf-8")


def build_mode(engine: Path, output: Path, mode: str, revision: str) -> None:
    with tempfile.TemporaryDirectory(dir=ROOT / ".tools", prefix=f"pages-{mode}-") as staging:
        project = Path(staging)
        if mode == "tideward":
            stage_tideward(project)
        else:
            stage_mode(project, mode)
        preset = project / "export_presets.cfg"
        config = preset.read_text(encoding="utf-8")
        config = re.sub(
            r'^custom_features="([^"]*)"$',
            lambda match: 'custom_features="' + ",".join(filter(None, (match[1], "pages_library"))) + '"',
            config,
            flags=re.MULTILINE,
        )
        preset.write_text(config, encoding="utf-8")
        basename = f"{mode}-{revision}" if revision else mode
        try:
            export_web(engine, project, output, f"pages-{mode}-web", basename)
        except RuntimeError as error:
            crash = error.__cause__
            if not isinstance(crash, subprocess.CalledProcessError) or crash.returncode not in (0xC0000005, 0xC0000374):
                raise
            print(f"Godot exited during the {mode} export. Retrying with the staged import cache.", flush=True)
            export_web(engine, project, output, f"pages-{mode}-web", basename)
        if mode == "dungeon":
            run_godot(
                engine, ROOT / ".tools/pages-library-web-covers.log",
                "--path", str(project), "--script", str(ROOT / "tools/export_web_library_covers.gd"),
                "--", str(output.parent / "covers"), str(FIGHTER / "cover.png"),
            )
    page = output / "index.html"
    html = page.read_text(encoding="utf-8")
    if mode in MODES:
        # Keep the original project name inside the pack for existing browser saves.
        name = MODES[mode][0]
        html = html.replace("<title>毅川救我</title>", f"<title>{name}</title>", 1)
        html = html.replace("<h1>毅川救我</h1>", f"<h1>{name}</h1>", 1)
        html = html.replace('<body data-game="毅川救我">', f'<body data-game="{name}">', 1)
    html = html.replace("<body data-game=", f'<body data-pages-mode="{mode}" data-game=', 1)
    page.write_text(html, encoding="utf-8")
    pack = output / f"{basename}.pck"
    print(f"{mode}: {pack.stat().st_size / 1_000_000:.1f} MB PCK", flush=True)


def stage_fighter(output: Path) -> None:
    """Use the separate Godot 4.7.2 export without importing it into the 4.5.2 games."""
    source = FIGHTER / "web"
    for name in (
        "index.html", "index.js", "index.wasm", "index.pck",
        "index.audio.worklet.js", "index.audio.position.worklet.js",
    ):
        asset = source / name
        if not asset.is_file() or not asset.stat().st_size:
            raise RuntimeError(f"Missing fighter Web export: {asset}")
    shutil.copytree(source, output / "fighter", dirs_exist_ok=True)


def version_assets(text: str, root: Path) -> str:
    """Invalidate cached art and startup modules only when their contents change."""
    def versioned(match: re.Match) -> str:
        url = match[0]
        path = root / url
        if url.endswith("/"):
            path /= "index.html"
        digest = hashlib.sha256(path.read_bytes()).hexdigest()[:12]
        return f"{url}?v={digest}"

    return re.sub(r"""(?<=["'])\./(?:covers/[\w-]+\.webp|[\w-]+\.mjs|flight/)(?=["'])""", versioned, text)


def stage_flight(output: Path) -> None:
    """Publish the standalone flight runtime without bundling it into any Godot pack."""
    source = FLIGHT / "web"
    for name in (
        "index.html", "flight.wasm", "sim.mjs", "main.mjs", "instruments.json",
        "assets/coast.bin", "assets/paint.bin", "audio/index.json", "vfx/materials.mjs",
        "vendor/hud.mjs", "vendor/three.module.min.js", "vendor/three.core.min.js",
    ):
        asset = source / name
        if not asset.is_file() or not asset.stat().st_size:
            raise RuntimeError(f"Missing flight Web export: {asset}")
    covers = output / "covers"
    covers.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(FLIGHT / "cover.webp", covers / "flight.webp")
    shutil.copyfile(FLIGHT / "portrait.webp", covers / "flight-portrait.webp")
    flight = output / "flight"
    shutil.copytree(source, flight, dirs_exist_ok=True)
    # Update imports first so their versions also reach the library launch link.
    for name in ("main.mjs", "index.html"):
        path = flight / name
        path.write_text(version_assets(path.read_text(encoding="utf-8"), flight), encoding="utf-8")


def stage_library(output: Path) -> None:
    project_config = (ROOT / "project.godot").read_text(encoding="utf-8")
    version = re.search(r'^config/version="([a-zA-Z0-9.-]+)"$', project_config, re.MULTILINE)
    if version is None:
        raise RuntimeError("Missing project version for the Pages library")
    library = (ROOT / "web/library.html").read_text(encoding="utf-8")
    library = version_assets(library.replace("$GAME_VERSION", version[1]), output)
    (output / "index.html").write_text(library, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=ENGINE)
    args = parser.parse_args()
    engine = args.godot.resolve()
    if not engine.is_file():
        parser.error(f"Godot executable not found: {engine}")
    fetch_template()
    revision = os.environ.get("GITHUB_SHA", "")[:12]
    if not re.fullmatch(r"[a-f0-9]{12}", revision):
        revision = ""
    output = ROOT / "build/pages"
    for mode in (*MODES, "tideward"):
        build_mode(engine, output / mode, mode, revision)
    stage_fighter(output)
    stage_flight(output)
    stage_library(output)
    # Bookmarks and existing invitations can still point at the old Pages game.
    entry = output / "blast"
    entry.mkdir(exist_ok=True)
    landing = (ROOT / "web/lan-entry.html").read_text(encoding="utf-8")
    (entry / "index.html").write_text(landing.replace("$LAN_LOBBY_URL", LOBBY_URL), encoding="utf-8")
    shutil.copyfile(ROOT / "assets/icon.svg", output / "icon.svg")


if __name__ == "__main__":
    main()
