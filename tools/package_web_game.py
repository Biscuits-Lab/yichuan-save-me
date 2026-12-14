"""Build the standard offline browser edition, including LAN discovery and the launcher."""
from __future__ import annotations

import hashlib
from pathlib import Path
import tarfile
import tempfile
from urllib.request import urlopen
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
PYTHON_ZIP = "python-3.14.10-embed-amd64.zip"
PYTHON_URL = "https://www.python.org/ftp/python/3.14.10/" + PYTHON_ZIP
PYTHON_SHA256 = "90905e64a840557d8c1bc4f5b74db3d7ee85e3ffb217611cac1c7813acea4159"
ZEROCONF_URL = ("https://files.pythonhosted.org/packages/e2/78/f681afade2a4e7a9ade696cf3d3dcd9905e28720d74c16cafb83b5dd5c0a/"
                "zeroconf-0.147.0.tar.gz")
IFADDR_URL = ("https://files.pythonhosted.org/packages/9c/1f/19ebc343cc71a7ffa78f17018535adc5cbdd87afb31d7c34874680148b32/"
              "ifaddr-0.2.0-py3-none-any.whl")


def verified_download(url: str, sha256: str) -> Path:
    cached = ROOT / ".tools" / url.rsplit("/", 1)[-1]
    if cached.is_file() and hashlib.sha256(cached.read_bytes()).hexdigest() == sha256:
        return cached
    cached.parent.mkdir(parents=True, exist_ok=True)
    with urlopen(url, timeout=60) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != sha256:
        raise ValueError(f"Release digest mismatch: {cached.name}")
    with tempfile.TemporaryDirectory(dir=cached.parent) as tmp:
        staged = Path(tmp) / cached.name
        staged.write_bytes(data)
        staged.replace(cached)
    return cached


def discovery_libraries() -> Path:
    zeroconf = verified_download(ZEROCONF_URL, "f517375de6bf2041df826130da41dc7a3e8772176d3076a5da58854c7d2e8d7a")
    ifaddr = verified_download(IFADDR_URL, "085e0305cfe6f16ab12d72e2024030f5d52674afad6911bb1eee207177b8a748")
    output = ROOT / ".tools/site-libs.zip"
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        staged = Path(tmp) / output.name
        with ZipFile(staged, "w", ZIP_DEFLATED) as libs, tarfile.open(zeroconf) as src, ZipFile(ifaddr) as wheel:
            for item in src:
                path = Path(item.name)
                if path.parts[1:3] == ("src", "zeroconf") and item.isfile() and path.suffix == ".py":
                    libs.writestr(Path(*path.parts[2:]).as_posix(), src.extractfile(item).read())
                elif path.parts[1:] == ("COPYING",):
                    libs.writestr("licenses/zeroconf-COPYING", src.extractfile(item).read())
            for member in wheel.namelist():
                if member.startswith("ifaddr/") and member.endswith(".py"):
                    libs.writestr(member, wheel.read(member))
                elif member.endswith(".dist-info/LICENSE.txt"):
                    libs.writestr("licenses/ifaddr-LICENSE.txt", wheel.read(member))
        staged.replace(output)
    return output


def package_game(web: Path) -> Path:
    output = web / "game-web.zip"
    for name in ("index.html", "index.js", "index.wasm", "index.pck", "index.lan.pck"):
        if not (web / name).is_file():
            raise FileNotFoundError(web / name)
    libs = discovery_libraries()
    with ZipFile(verified_download(PYTHON_URL, PYTHON_SHA256)) as runtime, tempfile.TemporaryDirectory(dir=web.parent) as tmp:
        staged = Path(tmp) / output.name
        with ZipFile(staged, "w", ZIP_DEFLATED, compresslevel=3) as bundle:
            for name in ("开始游戏.cmd", "start_game.py", "tools/serve_lan_web.py", "tools/lan_providers.py",
                         "tools/configure_lan_login.py", "tools/configure_lan_firewall.ps1"):
                bundle.write(ROOT / name, name)
            bundle.write(libs, "lib/site-libs.zip")
            for member in runtime.infolist():
                if not member.is_dir():
                    bundle.writestr("runtime/" + member.filename, runtime.read(member))
            # The library PCK already contains every mode, including Tideward.
            for path in sorted([*web.glob("index.*"), *(web / "licenses").glob("*.txt")]):
                if path.is_file() and path.suffix in (".html", ".js", ".png", ".wasm", ".pck", ".txt"):
                    bundle.write(path, "web/" + path.relative_to(web).as_posix())
        staged.replace(output)
    (web / "lan-game.zip").unlink(missing_ok=True)
    return output


if __name__ == "__main__":
    print(package_game(ROOT / "build/web"))
