"""Synthetic HTTPS webhook receiver for the internal rehearsal network."""

from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import hmac
import json
import os
import ssl
import time

FIXTURES = Path("/rehearsal-secrets")


class Receiver(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        if length < 1 or length > 270_000:
            self.send_error(413)
            return

        config = json.loads((FIXTURES / "benchmark.json").read_text(encoding="utf-8"))
        secret = config["signing_secrets"].get(self.path)
        stamp = self.headers.get("X-HookRelay-Timestamp", "")
        signature = self.headers.get("X-HookRelay-Signature", "")
        version = self.headers.get("X-HookRelay-Signature-Version", "")
        body = self.rfile.read(length)

        verified = bool(secret and stamp.isdecimal() and version == "v1"
                        and abs(int(time.time()) - int(stamp)) <= 300
                        and hmac.compare_digest(signature, hmac.new(
                            secret.encode(), stamp.encode() + b"." + body, sha256
                        ).hexdigest()))
        print(json.dumps({
            "delivery_id": self.headers.get("X-HookRelay-Delivery-Id"),
            "verified": verified,
            "received_at": time.time(),
        }), flush=True)
        status_fixture = os.environ.get("HOOKRELAY_RECEIVER_STATUS", "200")
        self.send_response(int(status_fixture) if verified else 401)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, _message, *_args):
        return


server = ThreadingHTTPServer(("0.0.0.0", 443), Receiver)
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.minimum_version = ssl.TLSVersion.TLSv1_2
tls.load_cert_chain(FIXTURES / "receiver.crt", FIXTURES / "receiver.key")
server.socket = tls.wrap_socket(server.socket, server_side=True)
server.serve_forever()
