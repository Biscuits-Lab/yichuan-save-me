"""Export the browser game and its standalone mobile Tideward entry."""

import argparse
import io
import os
from pathlib import Path
import re
import shutil
import tempfile
import urllib.request
import zipfile

from build_windows import RemoteZip, URL
from check_startup import ENGINE, ROOT, check_title, run_godot
from package_web_game import package_game


def fetch_template() -> None:
    target = ROOT / ".tools/export_templates/web_nothreads_release.zip"
    if zipfile.is_zipfile(target):
        return
    request = urllib.request.Request(URL, method="HEAD")
    with urllib.request.urlopen(request, timeout=30) as response:
        archive_size = int(response.headers["Content-Length"])
    print("Downloading the official single-threaded Web template…", flush=True)
    with zipfile.ZipFile(RemoteZip(URL, archive_size)) as archive:
        data = archive.read("templates/" + target.name)
    with zipfile.ZipFile(io.BytesIO(data)) as template:
        if template.testzip() is not None:
            raise RuntimeError("The Web template contains a corrupt file")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent, prefix="web-template-") as staging:
        staged = Path(staging) / target.name
        staged.write_bytes(data)
        staged.replace(target)


def copy_resources(project: Path, paths: tuple[str, ...]) -> None:
    for name in paths:
        source = ROOT / name
        target = project / name
        if source.is_dir():
            shutil.copytree(source, target, dirs_exist_ok=True)
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
            for suffix in (".import", ".uid"):
                sidecar = source.with_name(source.name + suffix)
                if sidecar.is_file():
                    shutil.copy2(sidecar, target.with_name(target.name + suffix))


def stage_tideward(project: Path) -> str:
    # Keep the Tideward resource tree, including maps and assets loaded by path at runtime.
    for name in (
        "assets/generated/tideward", "assets/tideward", "assets/ui/tideward-pet-book",
        "assets/ui/tideward-atlas", "assets/audio", "assets/fonts", "scenes/tideward", "web",
    ):
        shutil.copytree(ROOT / name, project / name)
    shared = (
        "assets/icon.svg",
        "assets/generated/dungeon/cast.png",
        "assets/generated/dungeon/hero.png",
        "assets/generated/dungeon/jiahao.png",
        "assets/ui/tideward-pet-stats.png",
        "scenes/tideward.tscn",
        "scripts/audio.gd",
        "scripts/gamepad.gd",
        "scripts/sprite_atlas.gd",
        "export_presets.cfg",
        ".tools/export_templates/web_nothreads_release.zip",
    )
    tideward_scripts = (
        path.relative_to(ROOT).as_posix()
        for path in (ROOT / "scripts").glob("tideward_*")
        if path.suffix in (".gd", ".gdshader", ".gdshaderinc")
    )
    for name in (*shared, *tideward_scripts):
        target = project / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / name, target)
        for suffix in (".import", ".uid"):
            sidecar = ROOT / (name + suffix)
            if sidecar.is_file():
                shutil.copy2(sidecar, target.with_name(target.name + suffix))

    config = (ROOT / "project.godot").read_text(encoding="utf-8")
    # The standalone export opens Tideward directly.
    config = re.sub(r'^LanSession="[^"]+"\n', "", config, count=1, flags=re.MULTILINE)
    version = re.search(r'^config/version="([a-zA-Z0-9.-]+)"$', config, re.MULTILINE)
    if version is None:
        raise RuntimeError("Missing project version for the standalone web export")
    for key, value in {
        "config/name": '"未刊之路"',
        "config/description": '"未刊之路 · 伙伴收集 RPG"',
        "run/main_scene": '"res://scenes/tideward.tscn"',
    }.items():
        config, count = re.subn(rf"^{re.escape(key)}=.*$", f"{key}={value}", config, flags=re.MULTILINE)
        if count != 1:
            raise RuntimeError(f"Expected one project setting for {key}")
    config = config.replace("[display]\n", "[display]\nwindow/dpi/allow_hidpi=false\n", 1)
    (project / "project.godot").write_text(config, encoding="utf-8")
    return version.group(1)


def export_web(engine: Path, project: Path, output: Path, log_name: str, basename: str = "index") -> None:
    output.mkdir(parents=True, exist_ok=True)
    run_godot(engine, ROOT / f".tools/{log_name}-import.log", "--path", str(project), "--import")
    if project != ROOT:
        check_title(engine, ROOT / f".tools/{log_name}-startup.log", "--path", str(project))
    run_godot(
        engine, ROOT / f".tools/{log_name}-export.log",
        "--path", str(project), "--export-release", "Web", str(output / f"{basename}.html"),
    )
    for suffix in ("html", "js", "wasm", "pck"):
        exported = output / f"{basename}.{suffix}"
        if not exported.is_file() or not exported.stat().st_size:
            raise RuntimeError(f"Missing Web export file: {exported}")
    licenses = output / "licenses"
    licenses.mkdir(exist_ok=True)
    shutil.copyfile(ROOT / "docs/licenses/Godot-MIT.txt", licenses / "Godot-MIT.txt")
    for font_license in (ROOT / "assets/fonts").glob("*-OFL.txt"):
        shutil.copyfile(font_license, licenses / font_license.name)
    for atlas_license in (ROOT / "assets/ui/tideward-atlas").glob("OFL-*.txt"):
        shutil.copyfile(atlas_license, licenses / atlas_license.name)
    icon_license = ROOT / "assets/ui/tideward-pet-stats.LICENSE.txt"
    shutil.copyfile(icon_license, licenses / icon_license.name)
    if basename != "index":
        (output / f"{basename}.html").replace(output / "index.html")
    print(f"Built: {output}", flush=True)


def export_lobby(engine: Path, output: Path) -> None:
    """Use the same Web runtime and profile, without sending single-player art to each guest."""
    with tempfile.TemporaryDirectory(dir=ROOT / ".tools", prefix="lan-export-") as tmp:
        project = Path(tmp)
        artwork = tuple(path.relative_to(ROOT).as_posix() for path in (ROOT / "assets/generated").glob("lan_*"))
        copy_resources(project, (
            "scenes/lan", "scenes/modes", "scripts/lan", "scripts/modes", "scripts/web_library.gd",
            "assets/icon.svg", "assets/fonts", "assets/generated/tideward/starters", *artwork,
            "export_presets.cfg", "web/shell.html", ".tools/export_templates/web_nothreads_release.zip",
        ))
        config = (ROOT / "project.godot").read_text(encoding="utf-8")
        config = re.sub(r'^run/main_scene=.*$', 'run/main_scene="res://scenes/lan/lobby.tscn"', config, flags=re.MULTILINE)
        (project / "project.godot").write_text(config, encoding="utf-8")
        run_godot(engine, ROOT / ".tools/lan-import.log", "--path", str(project), "--import")
        check_title(engine, ROOT / ".tools/lan-startup.log", "--path", str(project))
        pack = output / "index.lan.pck"
        run_godot(engine, ROOT / ".tools/lan-export.log", "--path", str(project), "--export-pack", "Web", str(pack))
        size = pack.stat().st_size
        if not size:
            raise RuntimeError("Empty multiplayer pack")
        html = output / "index.html"
        page = html.read_text(encoding="utf-8")
        if page.count('"index.pck":') != 1:
            raise RuntimeError("Web export is missing the main pack size")
        html.write_text(page.replace('"index.pck":', f'"index.lan.pck":{size},"index.pck":'), encoding="utf-8")
        print(f"Multiplayer: {size / 1_000_000:.1f} MB PCK", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=ENGINE)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--tideward-only", action="store_true", help="Build the standalone Tideward page only.")
    modes.add_argument("--full-only", action="store_true", help="Build and package the complete browser edition only.")
    args = parser.parse_args()
    engine = args.godot.resolve()
    if not engine.is_file():
        parser.error(f"Godot executable not found: {engine}")
    fetch_template()
    output = ROOT / "build/web"
    if not args.tideward_only:
        export_web(engine, ROOT, output, "web")
        export_lobby(engine, output)
    if not args.full_only:
        with tempfile.TemporaryDirectory(prefix="tideward-web-") as staging:
            project = Path(staging)
            version = stage_tideward(project)
            # Keep the page URL stable and give each release its own browser cache keys.
            revision = os.environ.get("GITHUB_SHA", "")[:12]
            release = f"{version}-{revision}" if re.fullmatch(r"[a-f0-9]{12}", revision) else version
            export_web(engine, project, output / "tideward", "tideward-web", f"tideward-{release}")
    if not args.tideward_only:
        print(f"Packaged browser edition: {package_game(output)}", flush=True)


if __name__ == "__main__":
    main()
