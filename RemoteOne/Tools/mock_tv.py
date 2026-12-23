#!/usr/bin/env python3
"""A stand-in for a 2016 Samsung TV, for the simulator and the UI tests.

It follows the publicly documented protocol. It is NOT a recording of a
UE55KU6000, so passing against it says nothing about the physical TV.

  8001  device information and the plain remote channel
  8002  the same over TLS with a self-signed certificate (secure mode only)
  8009  control for tests: /reset?secure=0|1, /log, /clear, /ime, /drop

Usage: python3 mock_tv.py [--secure] [--allow-after SECONDS]
Needs only Python 3.9+ and, for secure mode, the openssl command.
"""
import argparse
import asyncio
import base64
import hashlib
import json
import pathlib
import ssl
import struct
import subprocess
import tempfile
from urllib.parse import parse_qs, urlsplit

TOKEN = "24681357"
DEVICE_ID = "uuid:mock-0000-ue55ku6000"
APPS = [
    ("11101200001", "Netflix", 2), ("111299001912", "YouTube", 2), ("3201512006785", "Prime Video", 2),
    ("3201606009684", "Spotify", 2), ("org.tizen.browser", "Internet", 4),
]


class TV:
    def __init__(self, secure, allow_after):
        self.secure, self.allow_after = secure, allow_after
        self.log, self.sockets, self.visible, self.on = [], set(), None, True

    def reset(self, secure):
        self.drop()
        self.secure, self.log, self.visible, self.on = secure, [], None, True

    def drop(self):
        for writer in list(self.sockets):
            writer.close()
        self.sockets.clear()

    def note(self, line):
        self.log.append(line)
        print(line, flush=True)

    def info(self):
        device = {
            "FrameTVSupport": "false", "OS": "Tizen", "duid": DEVICE_ID, "firmwareVersion": "Unknown", "id": DEVICE_ID,
            "model": "16_JAZZM_UHD", "modelName": "UE55KU6000", "name": "[TV] Living Room", "networkType": "wireless",
            "resolution": "3840x2160", "type": "Samsung SmartTV", "wifiMac": "02:00:00:00:00:01",
        }
        if self.secure:
            device["TokenAuthSupport"] = "true"
        return {"device": device, "id": DEVICE_ID, "name": device["name"], "type": device["type"], "version": "2.0.25"}


def frame(text):
    data = text.encode()
    if len(data) < 126:
        return bytes([0x81, len(data)]) + data
    if len(data) < 65536:
        return b"\x81\x7e" + struct.pack("!H", len(data)) + data
    return b"\x81\x7f" + struct.pack("!Q", len(data)) + data


async def read_frame(reader):
    first, second = await reader.readexactly(2)
    length = second & 0x7F
    if length == 126:
        length = struct.unpack("!H", await reader.readexactly(2))[0]
    elif length == 127:
        length = struct.unpack("!Q", await reader.readexactly(8))[0]
    mask = await reader.readexactly(4) if second & 0x80 else b"\0\0\0\0"
    data = await reader.readexactly(length)
    return first & 0x0F, bytes(byte ^ mask[i % 4] for i, byte in enumerate(data))


def respond(writer, status, body, kind="application/json"):
    data = body if isinstance(body, bytes) else (body if isinstance(body, str) else json.dumps(body)).encode()
    writer.write(f"HTTP/1.1 {status}\r\nContent-Type: {kind}\r\nContent-Length: {len(data)}\r\nConnection: close\r\n\r\n".encode() + data)


async def read_request(reader):
    head = (await reader.readuntil(b"\r\n\r\n")).decode()
    lines = head.split("\r\n")
    headers = {k.strip().lower(): v.strip() for k, v in (line.split(":", 1) for line in lines[1:] if ":" in line)}
    return urlsplit(lines[0].split(" ")[1]), headers


def send(writer, event, data=None):
    message = {"event": event}
    if data is not None:
        message["data"] = data
    writer.write(frame(json.dumps(message)))


async def remote_channel(tv, reader, writer, url, headers, encrypted):
    accept = base64.b64encode(hashlib.sha1((headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
    writer.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                  f"Sec-WebSocket-Accept: {accept}\r\n\r\n").encode())
    token = parse_qs(url.query).get("token", [None])[0]
    if token != TOKEN:
        await asyncio.sleep(tv.allow_after)  # somebody walks to the TV and chooses Allow
    tv.sockets.add(writer)
    tv.note(f"Paired {'secure' if encrypted else 'plain'} token={token or 'none'}")
    send(writer, "ms.channel.connect", {"clients": [], "id": "mock", **({"token": TOKEN} if encrypted else {})})
    try:
        while True:
            opcode, data = await read_frame(reader)
            if opcode == 8:
                return
            if opcode == 9:
                writer.write(bytes([0x8A, len(data)]) + data)
            if opcode in (1, 2):
                handle(tv, writer, json.loads(data))
    finally:
        tv.sockets.discard(writer)


def handle(tv, writer, message):
    params = message["params"]
    if message["method"] == "ms.remote.control":
        kind = params["TypeOfRemote"]
        if kind == "SendRemoteKey":
            tv.note(f"{params['Cmd']} {params['DataOfCmd']}")
            if params["DataOfCmd"] == "KEY_POWER":
                tv.on = False
                tv.drop()
        elif kind == "SendInputString":
            tv.note("Text " + base64.b64decode(params["Cmd"]).decode())
        elif kind == "SendInputEnd":
            tv.note("EndText")
            send(writer, "ms.remote.imeEnd")
        else:
            tv.note(f"{kind} {params['Cmd']}")
    elif params["event"] == "ed.installedApp.get":
        send(writer, "ed.installedApp.get", {"data": [{"appId": i, "name": n, "app_type": t, "is_lock": 0} for i, n, t in APPS]})
    elif params["event"] == "ed.apps.launch":
        tv.visible = params["data"]["appId"]
        tv.note(f"Launch {tv.visible} {params['data']['action_type']}")


def service(tv, encrypted):
    async def serve(reader, writer):
        try:
            if not tv.on or (encrypted and not tv.secure):
                return
            url, headers = await read_request(reader)
            if headers.get("upgrade", "").lower() == "websocket":
                await remote_channel(tv, reader, writer, url, headers, encrypted)
            elif url.path.startswith("/api/v2/applications/"):
                app = next((a for a in APPS if a[0] == url.path.rsplit("/", 1)[1]), None)
                if app:
                    shown = tv.visible == app[0]
                    respond(writer, "200 OK", {"id": app[0], "name": app[1], "running": shown, "visible": shown, "version": "1"})
                else:
                    respond(writer, "404 Not Found", {"code": 404, "message": "Not found"})
            elif url.path == "/api/v2/":
                respond(writer, "200 OK", tv.info())
            else:
                respond(writer, "404 Not Found", {"code": 404})
            await writer.drain()
        except (asyncio.IncompleteReadError, ConnectionError, ssl.SSLError):
            pass
        finally:
            writer.close()
    return serve


def control(tv):
    async def serve(reader, writer):
        url, _ = await read_request(reader)
        if url.path == "/reset":
            tv.reset(parse_qs(url.query).get("secure") == ["1"])
        elif url.path == "/clear":
            tv.log.clear()
        elif url.path == "/drop":
            tv.drop()
        elif url.path == "/ime":
            for socket in tv.sockets:
                send(socket, "ms.remote.imeStart", "text")
        respond(writer, "200 OK", "\n".join(tv.log) + "\n", "text/plain")
        await writer.drain()
        writer.close()
    return serve


def certificate():
    folder = pathlib.Path(tempfile.mkdtemp())
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "30", "-subj", "/CN=MockTV",
                    "-keyout", folder / "key.pem", "-out", folder / "cert.pem"], check=True, capture_output=True)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(folder / "cert.pem", folder / "key.pem")
    return context


async def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--secure", action="store_true", help="offer the encrypted port and tokens")
    parser.add_argument("--allow-after", type=float, default=3, help="seconds until the imaginary user chooses Allow")
    options = parser.parse_args()
    tv = TV(options.secure, options.allow_after)
    await asyncio.start_server(service(tv, False), "0.0.0.0", 8001)
    await asyncio.start_server(service(tv, True), "0.0.0.0", 8002, ssl=certificate())
    await asyncio.start_server(control(tv), "0.0.0.0", 8009)
    print("Mock TV is on", flush=True)
    await asyncio.Event().wait()


if __name__ == "__main__":
    asyncio.run(main())
