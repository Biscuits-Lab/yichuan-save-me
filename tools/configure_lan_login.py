"""Configure the signed-in user's LAN lobby on the computer providing the room list."""
import argparse
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))  # Also support the portable Windows runtime.
from serve_lan_web import LOBBY_URL


ROOT = Path(__file__).resolve().parents[1]
LABEL = "org.yichuan.lan-lobby"


def write_config(target: Path, content: bytes) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as staged:
        staged.write(content)
    try:
        Path(staged.name).replace(target)
    finally:
        Path(staged.name).unlink(missing_ok=True)


def windows_login(enable: bool, command: list[str]) -> None:
    import winreg

    name = "YichuanLanLobby"
    key = r"Software\Microsoft\Windows\CurrentVersion\Run"
    if enable:
        interpreter = ROOT / "runtime/pythonw.exe"
        if not interpreter.is_file():
            interpreter = Path(sys.executable).with_name("pythonw.exe")
        if not interpreter.is_file():
            raise FileNotFoundError(interpreter)
        command[0] = str(interpreter)
        with winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, key, access=winreg.KEY_SET_VALUE) as run:
            winreg.SetValueEx(run, name, 0, winreg.REG_SZ, subprocess.list2cmdline(command))
        subprocess.Popen(command, cwd=ROOT, creationflags=subprocess.CREATE_NO_WINDOW,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key, access=winreg.KEY_SET_VALUE) as run:
                winreg.DeleteValue(run, name)
        except FileNotFoundError:
            pass


def mac_login(enable: bool, command: list[str]) -> None:
    target = Path.home() / "Library/LaunchAgents" / (LABEL + ".plist")
    domain = f"gui/{os.getuid()}"
    service = domain + "/" + LABEL
    loaded = subprocess.run(["launchctl", "print", service], stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL).returncode == 0
    if enable:
        write_config(target, plistlib.dumps({"Label": LABEL, "ProgramArguments": command, "RunAtLoad": True}))
        if not loaded:
            subprocess.run(["launchctl", "bootstrap", domain, str(target)], check=True)
    else:
        if loaded:
            subprocess.run(["launchctl", "bootout", service], check=True)
        target.unlink(missing_ok=True)


def linux_login(enable: bool, command: list[str]) -> None:
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    target = config / "systemd/user" / (LABEL + ".service")
    systemctl = ["systemctl", "--user"]
    if enable:
        # Escape systemd's argument, environment and specifier syntax.
        def quote(value: str) -> str:
            escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
            return '"' + escaped.replace("$", "$$").replace("%", "%%") + '"'

        exec_start = " ".join(map(quote, command))
        unit = ("[Unit]\nDescription=Yichuan LAN lobby\n[Service]\n"
                f"ExecStart={exec_start}\nRestart=on-failure\nRestartSec=5s\n"
                "[Install]\nWantedBy=default.target\n")
        write_config(target, unit.encode("utf-8"))
        subprocess.run([*systemctl, "daemon-reload"], check=True)
        subprocess.run([*systemctl, "enable", "--now", target.name], check=True)
    elif target.exists():
        subprocess.run([*systemctl, "disable", "--now", target.name], check=True)
        target.unlink()
        subprocess.run([*systemctl, "daemon-reload"], check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["enable", "disable"])
    enable = parser.parse_args().action == "enable"
    if enable and not any((ROOT / location / "index.pck").is_file() for location in ("web", "build/web")):
        parser.error("Extract the standard browser edition or build it with tools/build_web.py first.")
    command = [sys.executable, str(ROOT / "start_game.py"), "--no-browser"]
    if sys.platform == "win32":
        windows_login(enable, command)
    elif sys.platform == "darwin":
        mac_login(enable, command)
    elif sys.platform.startswith("linux"):
        linux_login(enable, command)
    else:
        parser.error("Login configuration supports Windows, macOS and Linux with systemd.")
    print(f"LAN lobby at login {'enabled' if enable else 'disabled'}: {LOBBY_URL}")


if __name__ == "__main__":
    main()
