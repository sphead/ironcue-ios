#!/usr/bin/env python3
"""Revokes the development certificates that earlier CI runs created ("Created via API").

Each CI machine starts with an empty keychain, so Xcode's cloud signing makes a new development
certificate every run, and Apple caps how many an account can have. Certificates made by hand
(other names) are left alone. Needs ASC_KEY_ID, ASC_ISSUER_ID and the key file path as argv[1].
"""
import json
import os
import sys
import time
import urllib.request

import jwt  # PyJWT (with cryptography)

API = "https://api.appstoreconnect.apple.com/v1"


def token(key_path: str) -> str:
    with open(key_path) as f:
        key = f.read()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
        key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method: str, url: str, t: str):
    req = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {t}"})
    with urllib.request.urlopen(req, timeout=30) as r:
        body = r.read()
        return json.loads(body) if body else None


def main() -> int:
    t = token(sys.argv[1])
    url = f"{API}/certificates?filter[certificateType]=DEVELOPMENT,IOS_DEVELOPMENT&limit=200"
    certs = call("GET", url, t)["data"]
    ours = [c for c in certs if "Created via API" in (c["attributes"].get("name") or "") + (c["attributes"].get("displayName") or "")]
    for c in ours:
        call("DELETE", f"{API}/certificates/{c['id']}", t)
    print(f"Development certificates: {len(certs)}, revoked {len(ours)} made by earlier CI runs.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
