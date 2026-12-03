"""Exercise the packaged LAN game on four isolated Linux network stacks (requires root and iproute2)."""
from __future__ import annotations

import argparse
from collections import Counter
from contextlib import ExitStack
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
from threading import Event, Thread
import time
import uuid


TOOLS = Path(__file__).resolve().parent
IPS = [f"10.73.21.{i}" for i in (11, 12, 13, 14)]


def run(*args: str) -> str:
    return subprocess.check_output(args, text=True).strip()


def stop_process(proc: subprocess.Popen) -> None:
    proc.terminate()
    try:
        proc.wait(timeout=4)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()


def count_game_datagrams(interface: str, counts: Counter, stop: Event, ready: Event) -> None:
    # Capture headers only on the room host's newly created veth port.
    with socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(3)) as sock:
        sock.bind((interface, 0))
        sock.settimeout(0.25)
        ready.set()
        while not stop.is_set():
            try:
                frame = sock.recv(96)
            except TimeoutError:
                continue
            if len(frame) < 42 or frame[12:14] != b"\x08\x00" or frame[23] != 17:
                continue
            source, dest = socket.inet_ntoa(frame[26:30]), socket.inet_ntoa(frame[30:34])
            if source in IPS and dest in IPS and IPS[0] in (source, dest):
                counts[(source, dest)] += 1


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kit", type=Path, help="Extracted lan-game.zip")
    parser.add_argument("output", type=Path, help="Directory for topology, packet counts and room screenshots")
    args = parser.parse_args()
    kit = args.kit.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if sys.platform != "linux" or os.geteuid() != 0:
        parser.error("Run on Linux with root privileges to create independent network devices")
    chrome = os.environ.get("CHROME_PATH") or shutil.which("google-chrome") or shutil.which("chromium")
    if not chrome or not (kit / "web/index.pck").is_file():
        parser.error("A Chromium binary and the unpacked LAN game are required")
    prefix = "yc" + uuid.uuid4().hex[:6]
    bridge = prefix + "br"
    spaces = [prefix + str(i) for i in range(4)]
    topology = {}
    counts = Counter()
    with ExitStack() as stack:
        temp = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="lan-qa-")))
        run("ip", "link", "add", bridge, "type", "bridge", "mcast_snooping", "0")
        stack.callback(subprocess.run, ["ip", "link", "del", bridge], check=False)
        run("ip", "link", "set", bridge, "up")
        for i, ns in enumerate(spaces):
            port, peer = ns + "p", ns + "v"
            run("ip", "netns", "add", ns)
            stack.callback(subprocess.run, ["ip", "netns", "del", ns], check=False)
            run("ip", "link", "add", port, "type", "veth", "peer", "name", peer)
            run("ip", "link", "set", peer, "netns", ns)
            run("ip", "link", "set", port, "master", bridge)
            run("ip", "link", "set", port, "up")
            run("ip", "-n", ns, "link", "set", "lo", "up")
            run("ip", "-n", ns, "link", "set", peer, "name", "eth0")
            run("ip", "-n", ns, "addr", "add", IPS[i] + "/24", "dev", "eth0")
            run("ip", "-n", ns, "link", "set", "eth0", "up")
            routes = json.loads(run("ip", "-n", ns, "-j", "route"))
            assert not any(r.get("dst") == "default" for r in routes)
            topology[ns] = {"ip": IPS[i], "kernel_namespace": run("ip", "netns", "exec", ns, "readlink", "/proc/self/ns/net"),
                            "mac": json.loads(run("ip", "-n", ns, "-j", "link", "show", "eth0"))[0]["address"], "routes": routes}
        assert len({v["kernel_namespace"] for v in topology.values()}) == 4
        (output / "topology.json").write_text(json.dumps(topology, indent=2))
        print("Four independent LAN devices:", ", ".join(IPS), flush=True)
        stop, ready = Event(), Event()
        capture = Thread(target=count_game_datagrams, args=(spaces[0] + "p", counts, stop, ready), daemon=True)
        capture.start()
        stack.callback(capture.join)
        stack.callback(stop.set)
        if not ready.wait(4):
            raise RuntimeError("Could not observe the virtual room host's network port")
        log = stack.enter_context((output / "service.log").open("w"))
        service = subprocess.Popen(["ip", "netns", "exec", spaces[0], sys.executable, "-u",
                                    str(kit / "serve_lan_web.py"), "--bind", "0.0.0.0", "--port", "8000"],
                                   stdout=log, stderr=subprocess.STDOUT)
        stack.callback(stop_process, service)
        for _ in range(100):
            if service.poll() is not None:
                raise RuntimeError("Packaged room service exited; see service.log")
            if "http://" in (output / "service.log").read_text():
                break
            time.sleep(0.05)
        wrapper = temp / "chrome-device"
        wrapper.write_text('#!/bin/sh\nexec ip netns exec "$LAN_DEVICE" "$CHROME_PATH" "$@"\n')
        wrapper.chmod(0o700)
        env = {**os.environ, "CHROME_PATH": chrome, "LAN_CHROME_WRAPPER": str(wrapper), "LAN_OUTPUT": str(output),
               "LAN_URL": f"http://{IPS[0]}:8000/", "LAN_LOOPBACK": "http://127.0.0.1:8000/",
               "LAN_NAMESPACES": ",".join(spaces)}
        try:
            subprocess.run(["node", str(TOOLS / "test_web_rooms.cjs")], env=env, check=True, timeout=780)
        finally:
            stop.set()
            capture.join()
            (output / "traffic.json").write_text(json.dumps({f"{a} -> {b}": n for (a, b), n in counts.items()}, indent=2))
        for guest in IPS[1:]:
            if min(counts[(IPS[0], guest)], counts[(guest, IPS[0])]) < 5:
                raise RuntimeError(f"Missing bidirectional game traffic for {guest}")
        print("PASS: direct UDP traffic crossed the virtual LAN between the host and each guest.", flush=True)


if __name__ == "__main__":
    main()
