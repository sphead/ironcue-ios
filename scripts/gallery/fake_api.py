"""A pretend Ironcue server for the picture tour only: sample people recorded from the server's own tests (nobody real).
Starts with an account without friends; GET /test/full switches to one with a crew, friends and duels."""
import json, os, re, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
D = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "people.json")))
mode = ["solo"]
gift = [None]   # a founding member's 3 months: "ready", "on" or "end"

# The newer fields, added to the recorded answers: covers, muscles, stamps and training rings.
M = {"Push": [("chest", 6), ("shoulders", 4), ("triceps", 3)], "Legs": [("quads", 5), ("glutes", 4), ("hamstrings", 3), ("calves", 2)]}
def dress(posts):
    for i, p in enumerate(posts):
        w = p.get("workout")
        if not w: continue
        w["muscles"] = [{"key": k, "sets": n} for k, n in M.get(w["title"], [("chest", 3), ("back", 6), ("shoulders", 3), ("biceps", 3), ("triceps", 2)])]
        w["changePct"] = 16; w["cover"] = ["number", "record", "program", "plate"][i % 4]
        w["broken"] = {"name": "Barbell Bench Press", "from": 49.9, "to": 52.16, "reps": 10}; w["piece"] = {"kind": "db", "weeks": 10, "workouts": 54, "program": "push_pull_legs"}
for path, r in D["full"].items():
    b = r.get("body")
    if not isinstance(b, dict): continue
    if isinstance(b.get("posts"), list):
        # Four posts, one of each cover.
        if "feed" in path and b["posts"]: b["posts"] = [json.loads(json.dumps(b["posts"][i % len(b["posts"])])) for i in range(4)]; [p.update(id=p["id"][:-1] + str(i)) for i, p in enumerate(b["posts"])]
        dress(b["posts"])
    if "/users/" in path: b["weeks"] = [3, 4, 2, 0, 5, 3, 4, 4, 1, 0, 0, 3, 5, 4, 3, 2, 4, 5, 3, 4, 2, 5, 4, 3]
    if "/boards" in path:
        for i, e in enumerate(b["entries"]): e["value"] = max(1, 14 - 3 * i); e["rank"] = i + 1
    if path.endswith("/challenges") and "own" not in path: b["challenges"][0]["progress"] = 7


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
        if self.path.startswith("/test/gift-"): mode[0] = "full"; gift[0] = self.path[11:]; return self.reply(200, {"gift": gift[0]})
        if self.path in ("/test/full", "/test/solo"): mode[0] = self.path[6:]; gift[0] = None; return self.reply(200, {"mode": mode[0]})
        p, all_ = self.path, D[mode[0]]
        if p.startswith("/v1/social/search?kind=routines"): p = "/v1/social/search?kind=routines&q=push"
        elif p.startswith("/v1/social/search"): p = "/v1/social/search?q=ma"
        elif p.startswith("/v1/social/activity"): p = "/v1/social/activity"
        elif p.startswith("/v1/photos"): return self.reply(200, {"photos": {}})
        m = re.match(r"/v1/friends/live/([0-9a-f-]+)$", p)
        if m:
            for f in all_["/v1/friends"]["body"]["friends"]:
                if (f.get("live") or {}).get("id") == m[1]: return self.reply(200, fresh({**f["live"], "role": "guest", "requests": []}))
        if p.endswith("/comments"):
            t = int(time.time() * 1000)
            return self.reply(200, {"comments": [{"id": "1", "username": "maya_r", "displayName": "Maya", "text": "Nice press! That is heavy.", "at": t - 180_000, "mine": False, "canDelete": False}, {"id": "2", "username": "leo_m", "displayName": "Leo", "text": "How long was the rest?", "at": t - 120_000, "mine": False, "canDelete": False}],
                                    "stamps": [{"stamp": "huge", "count": 4, "mine": True, "names": ["Maya", "Leo"]}, {"stamp": "beast", "count": 2, "mine": False, "names": ["Alex"]}, {"stamp": "respect", "count": 1, "mine": False, "names": []}]})
        if gift[0]:
            ends = None if gift[0] == "ready" else int(time.time() * 1000) + (90 if gift[0] == "on" else 6) * 86_400_000
            if p == "/v1/pro" and ends: return self.reply(200, {"pro": True, "expiresAt": ends, "store": "gift", "autoRenew": False, "plan": "gift"})
            if p == "/v1/invite":
                b = fresh(all_[p]["body"]); b["rewards"] = [{"kind": "founder", "days": 90, "code": None, "platform": "gift" if ends else None, "until": ends}]
                b["founder"] = {**(b.get("founder") or {}), "number": 12, "total": 500, "left": 462, "progress": 2, "needed": 2}
                return self.reply(200, b)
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
