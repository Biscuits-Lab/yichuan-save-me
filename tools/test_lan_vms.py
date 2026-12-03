"""Prepare a disposable Debian browser image and test the game on four local QEMU VMs.

Requires QEMU, pycdlib and Node with Playwright. Only image preparation uses the internet.
"""
from __future__ import annotations

import argparse
import asyncio
from collections import Counter
from contextlib import ExitStack
import io
import json
import os
from pathlib import Path
import re
import socket
import struct
import subprocess
import time
import traceback
from urllib.request import urlopen
from zipfile import ZipFile

import pycdlib

from serve_lan_web import LOBBY_URL

TOOLS = Path(__file__).resolve().parent
IPS = [f"10.73.21.{i}" for i in (11, 12, 13, 14)]
CONTROL_IP = "169.254.64.15"
GAME_URL = LOBBY_URL
HOST_URL = "http://127.0.0.1:24769/"
LIBRARY_URL = "http://127.0.0.1:8002/"


def iso_image(path: Path, label: str, files: dict[str, bytes | Path]) -> None:
    image = pycdlib.PyCdlib()
    image.new(interchange_level=3, rock_ridge="1.09", vol_ident=label)
    with ExitStack() as stack:
        stack.callback(image.close)
        for index, (name, value) in enumerate(files.items()):
            if isinstance(value, Path):
                source, size = stack.enter_context(value.open("rb")), value.stat().st_size
            else:
                source, size = io.BytesIO(value), len(value)
            image.add_fp(source, size, iso_path=f"/YC{index:03d}.DAT;1", rr_name=name)
        image.write(str(path))


def seed(path: Path, node: str, config: dict, network: dict | None = None) -> None:
    files = {"meta-data": json.dumps({"instance-id": node, "local-hostname": node}).encode(),
             "user-data": ("#cloud-config\n" + json.dumps(config)).encode()}
    if network:
        files["network-config"] = json.dumps(network).encode()
    iso_image(path, "cidata", files)


def qemu(args, disk: Path, config: Path, serial: Path, network: list[str], extra: list[str]) -> subprocess.Popen:
    params = [str(args.qemu), "-name", disk.stem, "-machine", "q35", "-accel", args.accel,
              "-cpu", "max" if args.accel.startswith("tcg") else "host", "-smp", "4", "-m", "4096",
              "-display", "none", "-monitor", "none", "-serial", "file:" + str(serial), "-no-reboot",
              "-drive", f"file={disk},if=virtio,format=qcow2", "-drive", f"file={config},if=virtio,format=raw,readonly=on",
              *network, *extra]
    with serial.with_suffix(".qemu.log").open("w") as log:
        return subprocess.Popen(params, stdout=log, stderr=subprocess.STDOUT,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))


def overlay(qemu_binary: Path, base: Path, target: Path) -> None:
    if target.exists():
        raise FileExistsError(target)
    tool = qemu_binary.with_name("qemu-img" + qemu_binary.suffix)
    subprocess.run([str(tool), "create", "-q", "-f", "qcow2", "-F", "qcow2", "-b", str(base), str(target)], check=True)


def stop(vm: subprocess.Popen) -> None:
    if vm.poll() is None:
        vm.terminate()
        try:
            vm.wait(timeout=8)
        except subprocess.TimeoutExpired:
            vm.kill()
            vm.wait()


def prepare(args) -> None:
    target = args.work / "browser.qcow2"
    overlay(args.qemu, args.cloud_image.resolve(), target)
    subprocess.run([str(args.qemu.with_name("qemu-img" + args.qemu.suffix)), "resize", str(target), "10G"], check=True)
    script = """set -eux
export DEBIAN_FRONTEND=noninteractive
sed -i 's|http://|https://|g' /etc/apt/sources.list /etc/apt/sources.list.d/*.sources 2>/dev/null || true
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y --no-install-recommends chromium
command -v chromium
sync
echo YC_BROWSER_READY > /dev/ttyS0
poweroff
"""
    config = args.work / "prepare.iso"
    seed(config, "yc-browser-template", {"runcmd": [["bash", "-c", script]]})
    log = args.work / "prepare.serial"
    vm = qemu(args, target, config, log, ["-nic", "user,model=virtio-net-pci"], [])
    try:
        vm.wait(timeout=2400)
    finally:
        stop(vm)
    if not log.exists() or "YC_BROWSER_READY" not in log.read_text(errors="replace"):
        raise RuntimeError(f"Browser image preparation failed. See {log}")
    print("Browser image ready:", target, flush=True)


class Switch:
    """A learning Ethernet switch with no uplink. Each socket connects one QEMU LAN adapter."""
    def __init__(self) -> None:
        self.ports = set()
        self.macs = {}
        self.udp = Counter()
        self.mdns_queries = Counter()
        self.mdns_answers = 0
        self.provider_beacons = Counter()

    async def attach(self, reader, writer) -> None:
        self.ports.add(writer)
        try:
            while True:
                length = struct.unpack("!I", await reader.readexactly(4))[0]
                if not 14 <= length <= 65536:
                    break
                frame = await reader.readexactly(length)
                self.macs[frame[6:12]] = writer
                if len(frame) >= 42 and frame[12:14] == b"\x08\x00" and frame[23] == 17:
                    a, b = socket.inet_ntoa(frame[26:30]), socket.inet_ntoa(frame[30:34])
                    start = 14 + (frame[14] & 15) * 4 + 8
                    if frame[start:].startswith(b"yichuan/providers/1 "):
                        self.provider_beacons[a] += 1
                    if len(frame) > start + 12 and b"\x0cyichuan-game\x05local\x00" in frame[start+12:].lower():
                        if a in IPS and b == "224.0.0.251" and not frame[start+2] & 0x80:
                            self.mdns_queries[a] += 1
                        if a == IPS[0] and frame[start-8:start-6] == b"\x14\xe9" and frame[start+2] & 0x80:
                            if socket.inet_aton(IPS[0]) in frame[start+12:]:
                                self.mdns_answers += 1
                    # Exclude STUN (both Binding queries and peer checks). DTLS 1.3 also uses compact records.
                    if a in IPS and b in IPS and len(frame) > start + 8 and frame[start+4:start+8] != bytes.fromhex("2112a442"):
                        self.udp[(a, b)] += 1
                dest = self.macs.get(frame[:6])
                ports = {dest} if dest and not frame[0] & 1 else self.ports.copy()
                packet = struct.pack("!I", length) + frame
                for port in ports - {writer}:
                    if not port.is_closing():
                        port.write(packet)
                        if port.transport.get_write_buffer_size() >= 65536:
                            try:
                                await port.drain()
                            except ConnectionError:
                                pass
        except (asyncio.IncompleteReadError, ConnectionError):
            pass
        finally:
            self.ports.discard(writer)
            self.macs = {k: v for k, v in self.macs.items() if v is not writer}
            writer.close()


PROXY = """import asyncio
async def pipe(reader, writer):
    try:
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
    finally:
        writer.close()
async def attach(reader, writer):
    try:
        dst, src = await asyncio.open_connection('127.0.0.1', 9222)
        await asyncio.gather(pipe(reader, src), pipe(dst, writer), return_exceptions=True)
    except OSError:
        writer.close()
async def main():
    server = await asyncio.start_server(attach, '169.254.64.15', 9223)
    async with server:
        await server.serve_forever()
asyncio.run(main())
"""


def free_port() -> int:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def vm_config(index: int, work: Path, qport: int, management: int, pack: Path) -> tuple:
    node = f"yc-player-{index + 1}"
    mac = f"52:54:00:73:21:{index+11:02x}"
    control_mac = f"52:54:01:73:21:{index+11:02x}"
    net = {"version": 2, "ethernets": {
        "lan": {"match": {"macaddress": mac}, "set-name": "lan0", "addresses": [IPS[index] + "/24"], "dhcp4": False, "accept-ra": False},
        "control": {"match": {"macaddress": control_mac}, "set-name": "control0", "addresses": [CONTROL_IP + "/24"], "dhcp4": False, "accept-ra": False}}}
    # The management adapter accepts loopback DevTools forwarding only, never game or internet traffic.
    devices = ["-netdev", f"socket,id=lan,connect=127.0.0.1:{qport}", "-device", f"virtio-net-pci,netdev=lan,mac={mac}",
               "-netdev", f"user,id=control,ipv6=off,net=169.254.64.0/24,restrict=on,hostfwd=tcp:127.0.0.1:{management}-{CONTROL_IP}:9223",
               "-device", f"virtio-net-pci,netdev=control,mac={control_mac}"]
    setup = """set -eu
echo YC_BOOT_ID=$(cat /proc/sys/kernel/random/boot_id) > /dev/ttyS0
ip -br address > /dev/ttyS0
ip route > /dev/ttyS0
test -z "$(ip route show default)"
test -z "$(ip -6 route show default)"
# The cloud image uses systemd-resolved. Enable its normal multicast hostname
# resolver on the game NIC; no static DNS/hosts record or browser mapping is used.
mkdir -p /etc/systemd/resolved.conf.d
printf '[Resolve]\\nMulticastDNS=resolve\\n' > /etc/systemd/resolved.conf.d/game-lan.conf
systemctl restart systemd-resolved
resolvectl mdns lan0 resolve
ln -sfn /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
resolvectl status lan0 > /dev/ttyS0
"""
    browser = """#!/bin/sh
set -eu
echo "YC_BROWSER_URL=$1" > /dev/ttyS0
systemd-run --unit=yc-browser -p StandardError=journal+console /usr/bin/chromium --headless --no-sandbox --disable-dev-shm-usage --no-first-run --disable-background-networking --enable-unsafe-swiftshader --use-gl=angle --use-angle=swiftshader --disable-renderer-backgrounding --disable-background-timer-throttling --disable-backgrounding-occluded-windows --no-proxy-server --remote-debugging-port=9222 --user-data-dir=/tmp/yc-browser "$1"
"""
    setup += "systemd-run --unit=yc-devtools -p StandardError=journal+console /usr/bin/python3 /opt/yc-proxy.py\n"
    extra = []
    if index in (0, 3):
        extra = ["-drive", f"file={pack},if=virtio,format=raw,readonly=on"]
        if index == 3:
            setup += """for i in $(seq 1 150); do
    python3 -c "import urllib.request; urllib.request.urlopen(urllib.request.Request('http://yichuan-game.local:24769/lan-site', method='HEAD'), timeout=2)" && break
    sleep 2
done
"""
        setup += """mkdir -p /mnt/yc /opt/yc
mount -o ro /dev/disk/by-label/YCLAN /mnt/yc
python3 -m zipfile -e /mnt/yc/game.zip /opt/yc
export XDG_RUNTIME_DIR=/run/user/0
systemctl start user@0.service
/usr/bin/python3 /opt/yc/tools/configure_lan_login.py enable
systemctl --user is-enabled org.yichuan.lan-lobby.service
# Start a fresh user session and verify the installed login unit brings the site back.
systemctl restart user@0.service
for i in $(seq 1 60); do
    systemctl --user is-active --quiet org.yichuan.lan-lobby.service && break
    sleep 1
done
systemctl --user is-active --quiet org.yichuan.lan-lobby.service
echo YC_LOGIN_LOBBY=active > /dev/ttyS0
if [ -f /mnt/yc/baseline.zip ]; then
    mkdir -p /opt/yc-baseline
    python3 -m zipfile -e /mnt/yc/baseline.zip /opt/yc-baseline
    systemd-run --unit=yc-baseline -p StandardError=journal+console /usr/bin/python3 -u /opt/yc-baseline/serve_lan_web.py --port 8001
fi
"""
    setup += "systemd-run --unit=yc-library /usr/bin/python3 -m http.server 8002 --bind 127.0.0.1 --directory /opt/yc-library\n/opt/yc-browser about:blank\n"
    setup += "echo YC_CLIENT_READY > /dev/ttyS0\n"
    config = work / (node + ".iso")
    fixtures = [{"path": "/opt/yc-library/" + dest, "content": (TOOLS.parent / "web" / src).read_text(
        encoding="utf-8").replace("$LAN_LOBBY_URL", LOBBY_URL)}
        for src, dest in (("library.html", "index.html"), ("lan-entry.html", "blast/index.html"))]
    seed(config, node, {"write_files": [{"path": "/opt/yc-proxy.py", "content": PROXY},
                                        {"path": "/opt/yc-browser", "content": browser, "permissions": "0755"}, *fixtures],
                        "runcmd": [["bash", "-c", setup]]}, net)
    return node, devices, extra, config


async def play(args) -> None:
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    pack = output / "game.iso"
    with ZipFile(args.game) as bundle:
        assert {"start_game.py", "tools/configure_lan_login.py", "web/index.pck", "lib/site-libs.zip"} <= set(bundle.namelist())
    files = {"game.zip": args.game.resolve()}
    if args.baseline:
        files["baseline.zip"] = args.baseline.resolve()
    iso_image(pack, "YCLAN", files)
    switch = Switch()
    server = await asyncio.start_server(switch.attach, "127.0.0.1", 0)
    async with server:
        with ExitStack() as stack:
            endpoints, serials, vms = [], [], []
            for i in range(4):
                port = free_port()
                node, devices, extra, seed_iso = vm_config(i, output, server.sockets[0].getsockname()[1], port, pack)
                disk = output / (node + ".qcow2")
                overlay(args.qemu, args.work / "browser.qcow2", disk)
                serial = output / (node + ".serial")
                vm = qemu(args, disk, seed_iso, serial, devices, extra)
                stack.callback(stop, vm)
                vms.append(vm)
                serials.append(serial)
                endpoints.append(f"http://127.0.0.1:{port}")
            (output / "management.json").write_text(json.dumps(dict(zip(IPS, endpoints)), indent=2))
            end = time.monotonic() + 700
            pending = set(range(4))
            while pending and time.monotonic() < end:
                for i in list(pending):
                    if vms[i].poll() is not None:
                        raise RuntimeError(f"VM {i + 1} stopped; see its QEMU and serial logs")
                    try:
                        def check():
                            with urlopen(endpoints[i] + "/json/version", timeout=1) as f:
                                return json.load(f)["webSocketDebuggerUrl"]
                        if await asyncio.to_thread(check):
                            pending.remove(i)
                            print(f"VM {i+1} ready at {IPS[i]}", flush=True)
                    except (OSError, ValueError, KeyError):
                        pass
                if pending:
                    await asyncio.sleep(2)
            if pending:
                raise RuntimeError(f"Browsers did not start on VMs {pending}")
            boot_ids = []
            for serial in serials:
                match = re.search(r"YC_BOOT_ID=([0-9a-f-]{36})", serial.read_text(errors="replace"))
                if not match:
                    raise RuntimeError(f"Missing kernel boot ID in {serial}")
                boot_ids.append(match[1])
            assert len(set(boot_ids)) == 4
            if any("YC_LOGIN_LOBBY=active" not in serials[i].read_text(errors="replace") for i in (0, 3)):
                raise RuntimeError("Both providers must start independently after login")
            (output / "machines.json").write_text(json.dumps(dict(zip(IPS, boot_ids)), indent=2))
            env = {**os.environ, "LAN_CDP": ",".join(endpoints), "LAN_OUTPUT": str(output),
                   "LAN_URL": GAME_URL, "LAN_SITE_IP": IPS[0], "LAN_LOOPBACK": HOST_URL, "LAN_LIBRARY": LIBRARY_URL}
            if args.baseline:
                env["LAN_BASELINE"] = f"http://{IPS[0]}:8001/"
            try:
                with (output / "browser-test.log").open("w", encoding="utf-8") as driver_log:
                    driver = asyncio.create_task(asyncio.to_thread(
                        subprocess.run, ["node", str(TOOLS / "test_web_rooms.cjs")],
                        env=env, stdout=driver_log, stderr=subprocess.STDOUT, check=True, timeout=3000))
                    while not driver.done():
                        if (output / "power-off-a.request").exists() and vms[0].poll() is None:
                            await asyncio.to_thread(stop, vms[0])
                            (output / "power-off-a.done").touch()
                        await asyncio.sleep(1)
                    await driver
            finally:
                (output / "traffic.json").write_text(json.dumps({f"{a} -> {b}": n for (a, b), n in switch.udp.items()}, indent=2))
                (output / "mdns.json").write_text(json.dumps({"queries": switch.mdns_queries, "answers": switch.mdns_answers}, indent=2))
                (output / "provider-beacons.json").write_text(json.dumps(switch.provider_beacons, indent=2))
            # A guest can use the unsolicited announcement already cached by its system resolver.
            assert switch.mdns_answers, "The host did not publish its lobby name on the LAN"
            for guest in IPS[1:]:
                assert min(switch.udp[(IPS[0], guest)], switch.udp[(guest, IPS[0])]) >= 5, guest
            print("PASS: four local VMs, separate kernel boot IDs, and direct LAN traffic to each guest.", flush=True)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--qemu", type=Path, required=True, help="qemu-system-x86_64 executable")
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--accel", default="tcg,thread=multi,tb-size=256")
    sub = p.add_subparsers(dest="task", required=True)
    sub.add_parser("prepare").add_argument("cloud_image", type=Path)
    test = sub.add_parser("play")
    test.add_argument("game", type=Path)
    test.add_argument("output", type=Path)
    test.add_argument("--baseline", type=Path, help="Optional previous game and service ZIP for a room-list comparison")
    args = p.parse_args()
    args.work = args.work.resolve()
    args.qemu = args.qemu.resolve()
    args.work.mkdir(parents=True, exist_ok=True)
    if args.task == "prepare":
        prepare(args)
    else:
        try:
            asyncio.run(play(args))
        except Exception:
            if args.output.is_dir():
                (args.output / "failure.log").write_text(traceback.format_exc(), encoding="utf-8")
            raise


if __name__ == "__main__":
    main()
