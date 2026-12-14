"""Discover room providers and their locally hosted rooms on the LAN."""
from __future__ import annotations

import json
import re
import secrets
import socket
from threading import Event, Lock, Thread
import time


PORT = 24768
GROUP = "239.255.74.68"
TAG = b"yichuan/providers/1 "
TTL = 5
ID = re.compile(r"[0-9a-f]{16}")


class Providers:
    def __init__(self, addresses, local_rooms):
        self.addresses = addresses
        self.local_rooms = local_rooms
        self.id = secrets.token_hex(8)
        self.alias = False
        self.peers = {}
        self.lock = Lock()
        self.stop = Event()
        self.thread = None

    def __enter__(self):
        self.socket = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            self.socket.bind(("", PORT))
            self.socket.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
            self.interfaces = []
            for address in self.addresses:
                interface = socket.inet_aton(address)
                try:
                    self.socket.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton(GROUP) + interface)
                    self.interfaces.append(interface)
                except OSError:
                    continue
            if not self.interfaces:
                raise OSError("No LAN interface is available for room discovery")
            self.socket.settimeout(0.3)
        except OSError:
            self.socket.close()
            raise
        self.thread = Thread(target=self._run, daemon=True)
        self.thread.start()
        return self

    def __exit__(self, *_):
        self.stop.set()
        self.thread.join()
        self.socket.close()

    def _run(self):
        next_beacon = 0
        while not self.stop.is_set():
            now = time.monotonic()
            if now >= next_beacon:
                next_beacon = now + 1
                rooms = self.local_rooms()
                for item in [[room["id"] for room in rooms], *rooms]:
                    packet = TAG + json.dumps([self.id, self.alias, item], ensure_ascii=False).encode()
                    for interface in self.interfaces:
                        try:
                            self.socket.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, interface)
                            self.socket.sendto(packet, (GROUP, PORT))
                        except OSError:
                            continue
                with self.lock:
                    self.peers = {k: v for k, v in self.peers.items() if now - v["seen"] < TTL}
            try:
                data, (ip, _) = self.socket.recvfrom(4096)
            except OSError:
                continue
            if data.startswith(TAG) and ip not in self.addresses:
                self._receive(data[len(TAG):], ip, time.monotonic())

    def _receive(self, data, ip, now):
        try:
            node, alias, item = json.loads(data)
        except (ValueError, TypeError, RecursionError):
            return
        if not isinstance(node, str) or node == self.id or not ID.fullmatch(node) or not isinstance(alias, bool):
            return
        if isinstance(item, list):
            if len(item) > 64 or any(not isinstance(i, str) or not ID.fullmatch(i) for i in item):
                return
        elif not (isinstance(item, dict) and isinstance(item.get("id"), str) and ID.fullmatch(item["id"])
                  and item.get("scheme") == "rtc" and isinstance(item.get("route"), str) and ID.fullmatch(item["route"])):
            return
        with self.lock:
            if node not in self.peers and len(self.peers) >= 64:
                return
            peer = self.peers.setdefault(node, {"rooms": {}})
            peer.update(ip=ip, alias=alias, seen=now)
            if isinstance(item, list):
                peer["rooms"] = {k: v for k, v in peer["rooms"].items() if k in item}
            elif item["id"] in peer["rooms"] or len(peer["rooms"]) < 64:
                peer["rooms"][item["id"]] = item

    def should_publish_name(self):
        hosting = bool(self.local_rooms())
        with self.lock:
            # Prefer actual room hosts. Among equals keep the current owner to
            # avoid changing the LAN name while guests are loading the game.
            candidates = [(not hosting, not self.alias, self.id)]
            candidates.extend((not p["rooms"], not p["alias"], key) for key, p in self.peers.items())
            return min(candidates)[2] == self.id

    def rooms(self):
        with self.lock:
            return [room for p in self.peers.values() for room in p["rooms"].values()][:64]

    def room_owner(self, room):
        with self.lock:
            return next((p["ip"] for p in self.peers.values() if room in p["rooms"]), None)

    def has_address(self, ip):
        with self.lock:
            return any(p["ip"] == ip for p in self.peers.values())
