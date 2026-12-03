"""Open the browser game, hosting its LAN lobby on this computer if needed."""
from __future__ import annotations

import argparse
from contextlib import closing
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import ThreadingHTTPServer
import os
from pathlib import Path
import socket
import sys
from threading import Thread
import time
import webbrowser


ROOT = Path(__file__).resolve().parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "lib/site-libs.zip"), str(ROOT / ".tools/site-libs.zip")]
from lan_providers import Providers
from serve_lan_web import Directory, Handler, LOBBY_HOST, LOBBY_PORT, LOBBY_URL, TAG, serve_game, share_addresses

LOCAL_LOBBY = f"http://127.0.0.1:{LOBBY_PORT}/"
SERVICE_TYPE = "_yichuan._tcp.local."
SERVICE_NAME = "Game Library." + SERVICE_TYPE


def site_is_running(ip: str) -> bool:
    try:
        with closing(HTTPConnection(ip, LOBBY_PORT, timeout=1.5)) as connection:
            connection.request("HEAD", "/lan-site")
            response = connection.getresponse()
            return response.status == 204 and response.getheader("Yichuan-Site") == TAG
    except (OSError, HTTPException):
        return False


def enter_existing(url: str, open_browser: bool) -> None:
    print(f"LAN lobby: {LOBBY_URL}", flush=True)
    if open_browser:
        webbrowser.open(url)


class GameServer(ThreadingHTTPServer):
    allow_reuse_address = sys.platform != "win32"

    def server_bind(self) -> None:
        if sys.platform == "win32":
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def main() -> None:
    # pythonw has no console. The HTTP handler writes request logs to stderr.
    if sys.stderr is None:
        sys.stderr = open(os.devnull, "w")
    if sys.stdout is None:
        sys.stdout = sys.stderr
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-browser", action="store_true", help="Start the game without opening a browser window.")
    args = parser.parse_args()
    web = ROOT / "web" if (ROOT / "web/index.pck").is_file() else ROOT / "build/web"
    if not (web / "index.pck").is_file():
        parser.error("Build the browser game first with python tools/build_web.py.")
    try:
        from zeroconf import IPVersion, ServiceInfo, Zeroconf
    except ImportError as error:
        parser.error(f"Missing bundled discovery library ({error}). Rebuild with tools/build_web.py.")

    if site_is_running("127.0.0.1"):
        enter_existing(LOCAL_LOBBY, not args.no_browser)
        return
    addresses = share_addresses("0.0.0.0")
    while args.no_browser and addresses == ["127.0.0.1"]:
        # Login can precede Wi-Fi association on a laptop.
        time.sleep(3)
        addresses = share_addresses("0.0.0.0")
    with closing(Zeroconf(interfaces=addresses, ip_version=IPVersion.V4Only)) as mdns:
        try:
            server = GameServer(("", LOBBY_PORT), partial(Handler, directory=str(web)))
        except OSError as error:
            if site_is_running("127.0.0.1"):
                enter_existing(LOCAL_LOBBY, not args.no_browser)
                return
            parser.exit(1, f"Cannot open the LAN lobby on TCP port {LOBBY_PORT}: {error}\n")
        directory = Directory()
        with server, Providers(addresses, directory.local_rooms) as providers:
            record = ServiceInfo(SERVICE_TYPE, SERVICE_NAME, server=LOBBY_HOST + ".", port=LOBBY_PORT,
                                 parsed_addresses=addresses, host_ttl=8, other_ttl=8)

            def publish_name():
                # Only the common entry name is elected. Every host keeps serving its own rooms.
                if providers.stop.wait(2):
                    return
                while not providers.stop.is_set():
                    wanted = providers.should_publish_name()
                    if wanted != providers.alias:
                        if wanted:
                            mdns.register_service(record, cooperating_responders=True)
                        else:
                            mdns.unregister_service(record)
                        providers.alias = wanted
                    providers.stop.wait(1)
                if providers.alias:
                    mdns.unregister_service(record)

            naming = Thread(target=publish_name, daemon=True)
            naming.start()
            try:
                print(f"LAN lobby: {LOBBY_URL}", flush=True)
                serve_game(server, addresses, "" if args.no_browser else LOCAL_LOBBY, directory, providers)
            finally:
                providers.stop.set()
                naming.join()


if __name__ == "__main__":
    main()
