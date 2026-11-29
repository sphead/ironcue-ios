#!/usr/bin/env python3
"""Downloads the exercise pictures (RepDB, start + peak position) into an app's bundle folder at build time.

The images are licensed for in-app use only (RepDB Free Tier License, attribution required), so they are
fetched during the build and never committed. Files are named like the app's clip names:
"Barbell Bench Press" -> ex_barbell_bench_press_start.webp / ex_barbell_bench_press_peak.webp

usage: fetch_exercise_images.py <mapping json> <output dir>
"""
import json
import os
import re
import sys
import urllib.request


def clip_name(english: str) -> str:
    return "ex_" + re.sub(r"[^a-z0-9]+", "_", english.lower()).strip("_")


def main() -> int:
    mapping = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    base = f"https://raw.githubusercontent.com/{mapping['repo']}/{mapping['commit']}/images/flat/"
    n = 0
    for name, rid in sorted(mapping["images"].items()):
        for pose in ("start", "peak"):
            dest = os.path.join(out, f"{clip_name(name)}_{pose}.webp")
            if os.path.exists(dest) and os.path.getsize(dest) > 0:
                n += 1
                continue
            with urllib.request.urlopen(base + f"{rid}-{pose}.webp", timeout=30) as r:
                data = r.read()
            if not data.startswith(b"RIFF"):
                raise SystemExit(f"{rid}-{pose}: not a WebP image")
            with open(dest, "wb") as f:
                f.write(data)
            n += 1
    print(f"Exercise pictures ready: {n} files in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
