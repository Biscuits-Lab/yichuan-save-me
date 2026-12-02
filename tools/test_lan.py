"""Verify a host and three real Godot clients over each LAN transport."""
from __future__ import annotations

import argparse
from functools import partial
from http.server import ThreadingHTTPServer
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
from threading import Thread
import time
from urllib.request import urlopen

from check_startup import ENGINE, ROOT, run_godot
from serve_lan_web import Directory, Handler


def verify_profile(engine: Path) -> None:
    directory = ROOT / ".tools/lan-tests/profile"
    directory.mkdir(parents=True, exist_ok=True)
    profile = directory / "local-account.json"
    profile.unlink(missing_ok=True)
    profile.with_suffix(".json.bak").unlink(missing_ok=True)
    for operation in ("write", "read"):
        log = directory / f"{operation}.log"
        lines = run_godot(
            engine, log, "--path", str(ROOT),
            "--script", "res://tools/test_lan_profile.gd", "--", operation, str(profile), timeout=20,
        )
        if f"LAN_PROFILE_PASS {operation}" not in lines:
            raise RuntimeError(f"Local account check did not complete. See {log}")
    print("Local account: save, fresh process restore, validation and backup recovery passed.", flush=True)


def wait_for_marker(process: subprocess.Popen, log: Path, marker: str, deadline: float) -> None:
    while True:
        if log.exists() and marker in log.read_text(encoding="utf-8", errors="replace"):
            return
        if time.monotonic() >= deadline or process.poll() is not None:
            raise RuntimeError(f"Host did not report {marker}. See {log}")
        time.sleep(0.1)


def verify_directory(engine: Path) -> None:
    with tempfile.TemporaryDirectory(dir=ROOT / ".tools", prefix="room-directory-") as tmp:
        directory = Path(tmp)
        hosts = {}
        with ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=tmp)) as web:
            web.rooms = Directory()
            thread = Thread(target=web.serve_forever, daemon=True)
            thread.start()
            url = f"http://127.0.0.1:{web.server_port}/lan-rooms.json"
            try:
                invites = {}
                for name in ("RoomOne", "RoomTwo"):
                    log = directory / f"{name}.log"
                    hosts[name] = subprocess.Popen([
                        str(engine), "--headless", "--path", str(ROOT), "--log-file", str(log),
                        "--script", "res://tools/test_lan_room_host.gd", "--", tmp, name,
                    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    wait_for_marker(hosts[name], log, "LAN_ROOM_OPEN ", time.monotonic() + 10)
                    invite = log.read_text(encoding="utf-8").split("LAN_ROOM_OPEN ")[1].splitlines()[0]
                    room_id, scheme, port, addresses = invite.removeprefix("ycroom://").split("/")
                    if scheme != "ws" or not addresses:
                        raise RuntimeError("The default room invitation omitted its route")
                    invites[room_id] = int(port)
                with urlopen(url, timeout=5) as reply:
                    found = {room["id"]: room["port"] for room in json.load(reply)}
                if len(set(invites.values())) != 2 or not invites.items() <= found.items():
                    raise RuntimeError(f"Two automatically assigned rooms were not distinguishable: {found}")
                (directory / "RoomOne.stop").touch()
                hosts["RoomOne"].wait(timeout=5)
                first, second = invites
                deadline = time.monotonic() + 5
                while True:
                    with urlopen(url, timeout=5) as reply:
                        ids = {room["id"] for room in json.load(reply)}
                    if first not in ids and second in ids:
                        break
                    if time.monotonic() >= deadline:
                        raise RuntimeError("Closing one room left an incorrect Web directory")
                    time.sleep(0.15)
            finally:
                for name, host in hosts.items():
                    (directory / f"{name}.stop").touch()
                    if host.poll() is None:
                        try:
                            host.wait(timeout=3)
                        except subprocess.TimeoutExpired:
                            host.kill()
                            host.wait()
                web.shutdown()
                thread.join()
    print("Web directory: two one-click rooms, automatic ports and independent closure passed.", flush=True)


def verify(backend: str, capture: Path | None, engine: Path) -> None:
    port_type = socket.SOCK_DGRAM if backend == "enet" else socket.SOCK_STREAM
    with socket.socket(socket.AF_INET, port_type) as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    directory = ROOT / ".tools/lan-tests" / backend
    directory.mkdir(parents=True, exist_ok=True)
    processes: dict[str, subprocess.Popen] = {}
    names = ("Host", "Watcher", "Duplicate", "Expired", "Keeper", "Rival", "Dropper", "Full", "InGame")
    host_log = directory / "Host.log"
    full_check = directory / "full-checked"
    full_check.unlink(missing_ok=True)
    deadline = time.monotonic() + 45
    try:
        for name in names:
            if name == "Full":
                wait_for_marker(processes["Host"], host_log, "LAN_ROOM_AT_CAPACITY", deadline)
            elif name == "InGame":
                wait_for_marker(processes["Host"], host_log, "LAN_ROUND_STARTED", deadline)
            render = capture if name in ("Host", "Keeper") else None
            log = directory / f"{name}.log"
            log.unlink(missing_ok=True)
            headless = [] if render else ["--headless"]
            command = [
                str(engine), *headless, "--path", str(ROOT),
                "--audio-driver", "Dummy", "--log-file", str(log),
                "--script", "res://tools/test_lan_peer.gd",
                "--", backend, str(port), name, str(directory / f"{name}.json"),
            ]
            if name == "Host":
                command += ["--check-room-limits"]
            if render:
                render.mkdir(parents=True, exist_ok=True)
                command += [str(render)]
                command = [
                    sys.executable, str(ROOT / "tools/run_godot_offscreen.py"),
                    "--timeout", "40", "--", *command,
                ]
            with (directory / f"{name}-console.log").open("wb") as output:
                processes[name] = subprocess.Popen(
                    command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT,
                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                )
            if name == "Host":
                wait_for_marker(processes[name], log, "LAN_HOST_LISTENING", deadline)
            elif name in ("Duplicate", "Expired", "Full"):
                if processes[name].wait(timeout=max(1, deadline - time.monotonic())) != 0:
                    raise RuntimeError(f"{name} rejection failed. See {log}")
                if name == "Full":
                    full_check.touch()
        pickup_reports = []
        for name, process in processes.items():
            code = process.wait(timeout=max(1, deadline - time.monotonic()))
            log = directory / f"{name}.log"
            lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
            if code != 0 or any(line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in lines):
                raise RuntimeError(f"{name} failed ({code}). See {log}")
            if f"LAN_TEST_PASS {backend} {name}" not in lines:
                raise RuntimeError(f"{name} exited before finishing. See {log}")
            if name in ("Host", "Keeper", "Rival", "Dropper"):
                pickup_reports.extend(line for line in lines if line.startswith("LAN_PART_SYNC "))
        if len(pickup_reports) != 4 or len(set(pickup_reports)) != 1:
            raise RuntimeError(f"Peers disagreed on the pickup: {pickup_reports}")
    finally:
        for process in processes.values():
            if process.poll() is None:
                process.kill()
                process.wait()
    print(f"{backend}: rooms, invitations, cancellation, four matching pickup reports, two rounds and disconnect passed.", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--transport", choices=("enet", "websocket"))
    parser.add_argument("--godot", type=Path, default=ENGINE)
    parser.add_argument("--capture", type=Path, help="Capture the host on an isolated Windows desktop.")
    args = parser.parse_args()
    engine = args.godot.resolve()
    if not engine.is_file():
        parser.error("Specify the Godot executable with --godot.")
    if args.capture and sys.platform != "win32":
        parser.error("--capture uses the Windows isolated-desktop launcher.")
    rules_log = ROOT / ".tools/blast-parts-test.log"
    lines = run_godot(engine, rules_log, "--path", str(ROOT), "--script", "res://tools/test_blast_items.gd")
    print(next(line for line in lines if line.startswith("BLAST PARTS:")), flush=True)
    verify_profile(engine)
    verify_directory(engine)
    backends = (args.transport,) if args.transport else ("enet", "websocket")
    for backend in backends:
        capture = args.capture.resolve() if args.capture and backend == backends[0] else None
        verify(backend, capture, engine)


if __name__ == "__main__":
    main()
