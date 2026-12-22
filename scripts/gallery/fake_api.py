"""A pretend Ironcue server for the picture tour only: sample people recorded from the server's own tests (nobody real).
Starts with an account without friends; GET /test/full switches to one with a crew, friends and duels."""
import json, os, re, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
D = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "people.json")))
mode = ["solo"]


def fresh(v):
    """Times move along, so "2 hours ago" stays 2 hours ago."""
    if isinstance(v, dict): return {k: fresh(x) for k, x in v.items()}
    if isinstance(v, list): return [fresh(x) for x in v]
    return v + int(time.time() * 1000) - D["at"] if isinstance(v, int) and v > 1_600_000_000_000 else v


class H(BaseHTTPRequestHandler):
    def reply(self, code, body):
        b = json.dumps(body).encode()
        self.send_response(code); self.send_header("content-type", "application/json"); self.send_header("content-length", str(len(b)))
        self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        if self.path in ("/test/full", "/test/solo"): mode[0] = self.path[6:]; return self.reply(200, {"mode": mode[0]})
        p, all_ = self.path, D[mode[0]]
        if p.startswith("/v1/social/search?kind=routines"): p = "/v1/social/search?kind=routines&q=push"
        elif p.startswith("/v1/social/search"): p = "/v1/social/search?q=ma"
        elif p.startswith("/v1/social/activity"): p = "/v1/social/activity"
        elif p.startswith("/v1/photos"): return self.reply(200, {"photos": {}})
        m = re.match(r"/v1/friends/live/([0-9a-f-]+)$", p)
        if m:
            for f in all_["/v1/friends"]["body"]["friends"]:
                if (f.get("live") or {}).get("id") == m[1]: return self.reply(200, fresh({**f["live"], "role": "guest", "requests": []}))
        r = all_.get(p) or all_.get(p.split("&before=")[0])
        self.reply(r["status"], fresh(r["body"])) if r else self.reply(404, {"error": "not_found"})

    def write(self):
        self.rfile.read(int(self.headers.get("content-length") or 0))
        if self.path.startswith("/v1/auth/"):
            return self.reply(200, {"token": D["token"], "user": {"id": D["userId"], "name": "Sam", "email": None, "termsVersion": None}})
        if self.path == "/v1/crew/invite": return self.reply(200, {"code": D["code"], "url": "https://ironcue.app/join/?c=" + D["code"], "expiresAt": int(time.time() * 1000) + 6 * 86_400_000, "maxMembers": 6})
        self.reply(200, {"ok": True})
    do_POST = do_PUT = do_DELETE = write

    def log_message(self, f, *a): print(self.command, self.path.split("?")[0], a[1] if len(a) > 1 else "", file=sys.stderr)


ThreadingHTTPServer(("0.0.0.0", 8787), H).serve_forever()
