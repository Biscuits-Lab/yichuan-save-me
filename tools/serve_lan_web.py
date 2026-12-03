"""Serve the game, nearby native rooms and WebRTC signaling on the same LAN."""
from __future__ import annotations

import argparse
import errno
from functools import partial
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import hashlib
import ipaddress
import json
from pathlib import Path
import re
import socket
import struct
import sys
from threading import Event, Lock, Thread
import time
from urllib.parse import parse_qs, urlencode, urlsplit
import webbrowser


# Shared with scripts/lan/discovery.gd. Only the directory uses UDP.
DISCOVERY_PORTS = range(24760, 24768)
TAG = "yichuan/rooms/1"
STUN_COOKIE = 0x2112A442


def serve_binding(sock: socket.socket, stopped: Event) -> None:
    """Answer STUN Binding requests with the sender's LAN endpoint (RFC 8489)."""
    sock.settimeout(0.5)
    while not stopped.is_set():
        try:
            data, peer = sock.recvfrom(2048)
            if len(data) < 20:
                continue
            kind, length, cookie = struct.unpack_from("!HHI", data)
            if kind != 1 or cookie != STUN_COOKIE or length != len(data) - 20 or length % 4:
                continue
            ip = ipaddress.IPv4Address(peer[0])
            if not ip.is_private:
                continue
            attribute = struct.pack("!HHBBHI", 0x0020, 8, 0, 1, peer[1] ^ (cookie >> 16), int(ip) ^ cookie)
            header = struct.pack("!HHI", 0x0101, len(attribute), cookie) + data[8:20]
            sock.sendto(header + attribute, peer)
        except TimeoutError:
            continue
        except OSError:
            if stopped.is_set():
                return


def nearby_rooms() -> list[dict]:
    rooms: dict[str, dict] = {}
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("", 0))
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        for destination in ("255.255.255.255", "127.0.0.1"):
            for port in DISCOVERY_PORTS:
                try:
                    probe.sendto((TAG + "?").encode("ascii"), (destination, port))
                except OSError:
                    continue
        deadline = time.monotonic() + 0.45
        while time.monotonic() < deadline and len(rooms) < 64:
            probe.settimeout(max(0.001, deadline - time.monotonic()))
            try:
                packet, (ip, port) = probe.recvfrom(1025)
            except TimeoutError:
                break
            except ConnectionResetError:
                continue
            if port not in DISCOVERY_PORTS or len(packet) > 1024:
                continue
            try:
                room = json.loads(packet)
            except (ValueError, RecursionError):
                continue
            if not isinstance(room, dict) or room.get("tag") != TAG or room.get("scheme") not in ("ws", "wss"):
                continue
            room_id = room.get("id")
            if not isinstance(room_id, str) or not re.fullmatch("[a-f0-9]{16}", room_id):
                continue
            # A loopback reply identifies a host on the directory's own machine.
            if room_id not in rooms or ipaddress.ip_address(ip).is_loopback:
                rooms[room_id] = {**room, "address": ip}
    return list(rooms.values())


class Directory:
    def __init__(self) -> None:
        self.lock = Lock()
        self.rooms: list[dict] = []
        self.expires = 0.0
        self.rtc_lock = Lock()
        self.browsers: dict[str, dict] = {}

    def exchange(self, request: dict) -> dict:
        token = request.get("token")
        messages = request.get("messages")
        advert = request.get("advert")
        if not isinstance(token, str) or not re.fullmatch("[0-9a-f]{32}", token):
            raise ValueError("Invalid mailbox")
        if not isinstance(messages, list) or len(messages) > 8 or not isinstance(advert, dict):
            raise ValueError("Invalid signaling request")
        route = hashlib.sha256(token.encode("ascii")).hexdigest()[:16]
        if advert and (advert.get("route") != route or advert.get("scheme") != "rtc"
                       or not isinstance(advert.get("id"), str) or not re.fullmatch("[0-9a-f]{16}", advert["id"])
                       or len(json.dumps(advert)) > 1500):
            raise ValueError("Invalid room")
        now = time.monotonic()
        with self.rtc_lock:
            for key in [k for k, client in self.browsers.items() if now - client["seen"] > 25]:
                del self.browsers[key]
            if route not in self.browsers and len(self.browsers) >= 64:
                raise OverflowError("Room directory is full")
            client = self.browsers.setdefault(route, {"inbox": []})
            client.update(seen=now, advert=advert)
            for message in messages:
                if not isinstance(message, dict) or not isinstance(message.get("to"), str):
                    continue
                recipient = self.browsers.get(message["to"])
                data = message.get("data")
                serial = message.get("serial")
                if not isinstance(data, dict) or not re.fullmatch("[0-9a-f]{16}", message["to"]):
                    continue
                if not isinstance(serial, str) or not re.fullmatch("[0-9a-f]{16}", serial):
                    continue
                if data.get("kind") not in ("join", "offer", "answer", "busy") or len(json.dumps(data)) > 30000:
                    continue
                if data["kind"] == "join" and (recipient is None or recipient.get("advert", {}).get("id") != data.get("room")):
                    if len(client["inbox"]) < 24:
                        client["inbox"].append({"from": message["to"], "to": route, "serial": serial,
                                                "data": {"kind": "gone", "room": data.get("room"), "seat": data.get("seat")}})
                    continue
                if recipient is None or len(recipient["inbox"]) >= 24:
                    continue
                recipient["inbox"].append({"from": route, "to": message["to"], "serial": serial, "data": data})
            inbox = client["inbox"][:8]
            del client["inbox"][:len(inbox)]
            return {"rooms": [v["advert"] for k, v in self.browsers.items() if k != route and v["advert"]],
                    "messages": inbox}

    def for_client(self, client_ip: str, local_ip: str) -> list[dict]:
        with self.lock:
            if time.monotonic() >= self.expires:
                self.rooms = nearby_rooms()
                self.expires = time.monotonic() + 0.5
            rooms = self.rooms
        result = []
        for room in rooms:
            if ipaddress.ip_address(room["address"]).is_loopback:
                if room.get("loopback_only") and not ipaddress.ip_address(client_ip).is_loopback:
                    continue
                room = {**room, "address": local_ip}
            result.append(room)
        return result


class Handler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}

    def do_HEAD(self) -> None:
        if urlsplit(self.path).path == "/lan-site":
            self.send_response(HTTPStatus.NO_CONTENT)
            self.send_header("Yichuan-Site", TAG)
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            return
        super().do_HEAD()

    def do_POST(self) -> None:
        if urlsplit(self.path).path != "/lan-rtc":
            self.send_error(HTTPStatus.NOT_FOUND)
            return
        origin = self.headers.get("Origin")
        if origin and urlsplit(origin).netloc != self.headers.get("Host"):
            self.send_error(HTTPStatus.FORBIDDEN)
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if self.headers.get_content_type() != "application/json" or not 0 < length <= 250000:
                raise ValueError("Invalid request body")
            request = json.loads(self.rfile.read(length))
            if not isinstance(request, dict):
                raise ValueError("Invalid request")
            response = self.server.rooms.exchange(request)
            local_ip = self.connection.getsockname()[0]
            response["share_ip"] = self.server.share_ip if ipaddress.ip_address(local_ip).is_loopback else local_ip
            response["stun_port"] = self.server.stun_port
        except (ValueError, RecursionError):
            self.send_error(HTTPStatus.BAD_REQUEST)
            return
        except OverflowError:
            self.send_error(HTTPStatus.SERVICE_UNAVAILABLE)
            return
        body = json.dumps(response, ensure_ascii=False).encode("utf-8")
        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        url = urlsplit(self.path)
        if url.path == "/lan-rooms.json":
            try:
                rooms = self.server.rooms.for_client(self.client_address[0], self.connection.getsockname()[0])
            except OSError:
                self.send_error(HTTPStatus.SERVICE_UNAVAILABLE)
                return
            body = json.dumps(rooms, ensure_ascii=False).encode("utf-8")
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if url.path in ("/", "/index.html"):
            query = parse_qs(url.query, keep_blank_values=True)
            if query.get("lan") != ["1"] or query.get("directory") != ["1"]:
                query.update(lan=["1"], directory=["1"])
                self.send_response(HTTPStatus.FOUND)
                self.send_header("Location", url.path + "?" + urlencode(query, doseq=True))
                self.end_headers()
                return
        super().do_GET()

    def list_directory(self, path):
        self.send_error(HTTPStatus.NOT_FOUND)
        return None


def share_addresses(bind: str) -> list[str]:
    if bind != "0.0.0.0":
        return [bind]
    addresses = []
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as route:
        try:
            route.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
            route.connect(("255.255.255.255", DISCOVERY_PORTS.start))
            addresses.append(route.getsockname()[0])
        except OSError:
            pass
        if sys.platform.startswith("linux"):
            # A LAN with no default route or DNS can still have usable interface addresses.
            import fcntl
            import struct
            for _, name in socket.if_nameindex():
                try:
                    record = fcntl.ioctl(route.fileno(), 0x8915, struct.pack("256s", name.encode()[:15]))
                    addresses.append(socket.inet_ntoa(record[20:24]))
                except OSError:
                    continue
    try:
        addresses.extend(item[4][0] for item in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET))
    except OSError:
        pass
    available = [ip for ip in dict.fromkeys(addresses) if not ipaddress.ip_address(ip).is_loopback and ip != "0.0.0.0"]
    return [ip for ip in available if not ipaddress.ip_address(ip).is_link_local] or available or ["127.0.0.1"]


def announce_service(bind: str, port: int, ip: str, stopped: Event) -> None:
    if ipaddress.ip_address(ip).is_loopback:
        return
    packet = f"yichuan/web/1|{port}|{ip}".encode("ascii")
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        sock.bind((bind, 0))
        while not stopped.is_set():
            for target in ("255.255.255.255", "127.0.0.1"):
                for discovery_port in DISCOVERY_PORTS:
                    try:
                        sock.sendto(packet, (target, discovery_port))
                    except OSError:
                        continue
            stopped.wait(2)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    nearby = Path(__file__).resolve().parent / "web"
    parser.add_argument("--directory", type=Path, default=nearby if nearby.is_dir() else nearby.parent.parent / "build/web")
    parser.add_argument("--port", type=int, help="Default: 8000, or a free port if already in use.")
    parser.add_argument("--bind", default="0.0.0.0")
    parser.add_argument("--open", action="store_true", help="Open the LAN lobby in the default browser.")
    args = parser.parse_args()
    if not (args.directory / "index.pck").is_file():
        parser.error(f"No full Web export in {args.directory}")
    handler = partial(Handler, directory=str(args.directory))
    try:
        server = ThreadingHTTPServer((args.bind, 8000 if args.port is None else args.port), handler)
    except OSError as error:
        if args.port is not None or error.errno not in (errno.EADDRINUSE, 10048):
            raise
        server = ThreadingHTTPServer((args.bind, 0), handler)
    addresses = share_addresses(server.server_address[0])
    with server:
        serve_game(server, addresses, f"http://{addresses[0]}:{server.server_port}/" if args.open else "")


def serve_game(server: ThreadingHTTPServer, addresses: list[str], browser_url: str) -> None:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as binding:
        server.rooms = Directory()
        server.share_ip = addresses[0]
        stopped = Event()
        try:
            binding.bind((server.server_address[0], server.server_port))
        except OSError as error:
            if error.errno not in (errno.EADDRINUSE, 10048):
                raise
            binding.bind((server.server_address[0], 0))
        server.stun_port = binding.getsockname()[1]
        resolver = Thread(target=serve_binding, args=(binding, stopped), daemon=True)
        resolver.start()
        announcer = Thread(target=announce_service, args=(server.server_address[0], server.server_port, server.share_ip, stopped), daemon=True)
        announcer.start()
        for ip in addresses:
            print(f"http://{ip}:{server.server_port}/?lan=1&directory=1", flush=True)
        if browser_url:
            Thread(target=webbrowser.open, args=(browser_url,), daemon=True).start()
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
        finally:
            stopped.set()
            announcer.join()
            resolver.join()


if __name__ == "__main__":
    main()
