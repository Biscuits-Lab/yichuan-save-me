"""Package the offline LAN game with its standard-library server and Windows runtime."""
from __future__ import annotations

import hashlib
from pathlib import Path
import tempfile
from urllib.request import urlopen
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
PYTHON_ZIP = "python-3.14.10-embed-amd64.zip"
PYTHON_URL = "https://www.python.org/ftp/python/3.14.10/" + PYTHON_ZIP
PYTHON_SHA256 = "90905e64a840557d8c1bc4f5b74db3d7ee85e3ffb217611cac1c7813acea4159"


def windows_runtime() -> Path:
    cached = ROOT / ".tools" / PYTHON_ZIP
    if cached.is_file() and hashlib.sha256(cached.read_bytes()).hexdigest() == PYTHON_SHA256:
        return cached
    cached.parent.mkdir(parents=True, exist_ok=True)
    with urlopen(PYTHON_URL, timeout=60) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != PYTHON_SHA256:
        raise ValueError("Python embeddable package did not match the official release digest")
    with tempfile.TemporaryDirectory(dir=cached.parent) as tmp:
        staged = Path(tmp) / PYTHON_ZIP
        staged.write_bytes(data)
        staged.replace(cached)
    return cached


def package_lan(web: Path) -> Path:
    output = web / "lan-game.zip"
    for name in ("index.html", "index.js", "index.wasm", "index.pck"):
        if not (web / name).is_file():
            raise FileNotFoundError(web / name)
    with ZipFile(windows_runtime()) as runtime, tempfile.TemporaryDirectory(dir=web.parent) as tmp:
        staged = Path(tmp) / output.name
        with ZipFile(staged, "w", ZIP_DEFLATED, compresslevel=3) as bundle:
            bundle.write(ROOT / "tools/serve_lan_web.py", "serve_lan_web.py")
            bundle.write(ROOT / "tools/start_lan.cmd", "启动局域网房间服务.cmd")
            for member in runtime.infolist():
                if not member.is_dir():
                    bundle.writestr("runtime/" + member.filename, runtime.read(member))
            for path in sorted([*web.glob("index.*"), *(web / "licenses").glob("*")]):
                if path.is_file() and path.suffix != ".import":
                    bundle.write(path, "web/" + path.relative_to(web).as_posix())
        staged.replace(output)
    return output


if __name__ == "__main__":
    print(package_lan(ROOT / "build/web"))
