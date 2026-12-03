"""Open the browser game, hosting its LAN lobby on this computer if needed."""
from __future__ import annotations

import argparse
from contextlib import closing
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import ThreadingHTTPServer
from pathlib import Path
import socket
import sys
import webbrowser


ROOT = Path(__file__).resolve().parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "lib/site-libs.zip"), str(ROOT / ".tools/site-libs.zip")]
from serve_lan_web import Handler, TAG, serve_game, share_addresses

HOSTNAME = "yichuan-game.local"
PORT = 24769
LOBBY = f"http://{HOSTNAME}:{PORT}/"
LOCAL_LOBBY = f"http://127.0.0.1:{PORT}/"
SERVICE_TYPE = "_yichuan._tcp.local."
SERVICE_NAME = "Game Library." + SERVICE_TYPE


def site_is_running(ip: str) -> bool:
    try:
        with closing(HTTPConnection(ip, PORT, timeout=1.5)) as connection:
            connection.request("HEAD", "/lan-site")
            response = connection.getresponse()
            return response.status == 204 and response.getheader("Yichuan-Site") == TAG
    except (OSError, HTTPException):
        return False


def enter_existing(url: str, open_browser: bool) -> None:
    print(f"LAN lobby: {LOBBY}", flush=True)
    if open_browser:
        webbrowser.open(url)


class GameServer(ThreadingHTTPServer):
    allow_reuse_address = sys.platform != "win32"

    def server_bind(self) -> None:
        if sys.platform == "win32":
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-browser", action="store_true", help="Start the game without opening a browser window.")
    args = parser.parse_args()
    web = ROOT / "web" if (ROOT / "web/index.pck").is_file() else ROOT / "build/web"
    if not (web / "index.pck").is_file():
        parser.error("Build the browser game first with python tools/build_web.py.")
    try:
        from zeroconf import IPVersion, NonUniqueNameException, ServiceInfo, Zeroconf
    except ImportError as error:
        parser.error(f"Missing bundled discovery library ({error}). Rebuild with tools/build_web.py.")

    if site_is_running("127.0.0.1"):
        enter_existing(LOCAL_LOBBY, not args.no_browser)
        return
    addresses = share_addresses("0.0.0.0")
    with closing(Zeroconf(interfaces=addresses, ip_version=IPVersion.V4Only)) as mdns:
        existing = mdns.get_service_info(SERVICE_TYPE, SERVICE_NAME, timeout=1500)
        if existing and existing.port == PORT and any(site_is_running(ip) for ip in existing.parsed_addresses()):
            enter_existing(LOBBY, not args.no_browser)
            return
        try:
            server = GameServer(("", PORT), partial(Handler, directory=str(web)))
        except OSError as error:
            if site_is_running("127.0.0.1"):
                enter_existing(LOCAL_LOBBY, not args.no_browser)
                return
            parser.exit(1, f"Cannot open the LAN lobby on TCP port {PORT}: {error}\n")
        with server:
            record = ServiceInfo(SERVICE_TYPE, SERVICE_NAME, server=HOSTNAME + ".", port=PORT,
                                 parsed_addresses=addresses)
            try:
                mdns.register_service(record)
            except NonUniqueNameException:
                # Another launcher claimed the shared lobby while ours was starting.
                enter_existing(LOBBY, not args.no_browser)
                return
            try:
                print(f"LAN lobby: {LOBBY}", flush=True)
                # The local player can enter even if the OS cannot resolve its own mDNS announcement.
                serve_game(server, addresses, "" if args.no_browser else LOCAL_LOBBY)
            finally:
                mdns.unregister_service(record)


if __name__ == "__main__":
    main()
