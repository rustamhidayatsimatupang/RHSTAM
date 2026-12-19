"""GitHub palsu untuk uji penerbitan: meniru bagian API Git Data yang dipakai (repo, blobs, trees, commits, refs).
HANYA untuk server uji. Menyimpan hasil di memori dan menyediakan /_state untuk diperiksa oleh tes. Token yang dianggap sah: TOKEN-UJI-BENAR."""
import base64
import hashlib
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = {"blobs": {}, "trees": {}, "commits": {}, "refs": {}, "calls": [], "tokens": set()}
GOOD = os.environ.get("TOKEN_BENAR", "TOKEN-UJI-BENAR")
REPO = os.environ.get("REPO_ADA", "uji/situs")


def sha(b: bytes) -> str:
    return hashlib.sha1(b).hexdigest()


class H(BaseHTTPRequestHandler):
    def _send(self, code, obj):
        raw = json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(raw))); self.end_headers(); self.wfile.write(raw)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def _auth(self):
        tok = (self.headers.get("Authorization") or "").replace("Bearer ", "")
        STATE["tokens"].add(tok)
        if tok == "TOKEN-KADALUWARSA":
            self._send(401, {"message": "Bad credentials"}); return False
        if tok == "TOKEN-TANPA-IZIN":
            return "noperm"
        if tok != GOOD:
            self._send(401, {"message": "Bad credentials"}); return False
        return True

    def handle_any(self):
        path = self.path.split("?")[0]
        if path == "/_state":
            return self._send(200, {"blobs": len(STATE["blobs"]), "calls": STATE["calls"], "refs": STATE["refs"], "tokens": sorted(STATE["tokens"]),
                                    "files": STATE.get("last_files", {}), "commits": list(STATE["commits"].values())})
        a = self._auth()
        if a is False:
            return
        body = self._body() if self.command in ("POST", "PATCH") else {}
        STATE["calls"].append(f"{self.command} {path}")
        parts = path.strip("/").split("/")
        if parts[:2] != ["repos", REPO.split("/")[0]] or len(parts) < 3 or parts[2] != REPO.split("/")[1]:
            return self._send(404, {"message": "Not Found"})
        rest = parts[3:]
        if not rest:
            return self._send(200, {"permissions": {"push": a is True}})
        if rest == ["git", "blobs"]:
            data = base64.b64decode(body["content"]); s = sha(data); STATE["blobs"][s] = data; return self._send(201, {"sha": s})
        if rest == ["git", "trees"]:
            if "base_tree" in body:
                return self._send(422, {"message": "base_tree no longer allowed in test"})
            s = sha(json.dumps(body["tree"], sort_keys=True).encode()); STATE["trees"][s] = body["tree"]
            STATE["last_files"] = {t["path"]: STATE["blobs"][t["sha"]].decode("utf-8", "replace") for t in body["tree"]}
            return self._send(201, {"sha": s})
        if rest == ["git", "commits"]:
            s = sha(json.dumps(body, sort_keys=True).encode()); STATE["commits"][s] = body; return self._send(201, {"sha": s})
        if rest[:3] == ["git", "ref", "heads"] and self.command == "GET":
            r = "/".join(rest[3:]); 
            return self._send(200, {"object": {"sha": STATE["refs"][r]}}) if r in STATE["refs"] else self._send(404, {"message": "Not Found"})
        if rest == ["git", "refs"] and self.command == "POST":
            STATE["refs"][body["ref"].replace("refs/heads/", "")] = body["sha"]; return self._send(201, {"ref": body["ref"]})
        if rest[:3] == ["git", "refs", "heads"] and self.command == "PATCH":
            STATE["refs"]["/".join(rest[3:])] = body["sha"]; return self._send(200, {})
        return self._send(404, {"message": "Not Found"})

    do_GET = do_POST = do_PATCH = handle_any

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8450"))), H).serve_forever()
