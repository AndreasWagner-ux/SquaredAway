#!/usr/bin/env python3
"""Squared Away: build TrankFarben.lua (13 Dec 2026).

Fetches every potion, elixir and flask (consumable subclasses 1, 2, 3) from the
ForeverDB API, downloads their icons and works out the colour of the liquid in
each icon (the strongest hue, cork and gold fittings count less).
Key: tools/foreverdb_key.txt (not in the repository). Needs Pillow.
Data from ForeverDB.net (https://foreverdb.net).
"""
import colorsys, json, os, re, sys, time, urllib.request
from io import BytesIO
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
KEY = open(os.path.join(HERE, "foreverdb_key.txt")).read().strip()
UA = {"User-Agent": "SquaredAway-build/1.0"}

def get(url):
    req = urllib.request.Request(url, headers=dict(UA, **{"X-API-Key": KEY}))
    return json.load(urllib.request.urlopen(req, timeout=60))

def colour(im):
    im = im.convert("RGBA"); w, h = im.size
    bins = [0.0] * 36; acc = [[0, 0, 0] for _ in range(36)]
    for x in range(5, w - 5):
        for y in range(5, h - 5):
            r, g, b, a = im.getpixel((x, y))
            if a < 200: continue
            hh, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.45 or v < 0.3: continue
            wgt = s * s * v; k = int(hh * 36) % 36
            bins[k] += wgt; acc[k][0] += r * wgt; acc[k][1] += g * wgt; acc[k][2] += b * wgt
    win = lambda k: sum(bins[(k + d) % 36] for d in (-1, 0, 1))
    gold = set(range(2, 6))  # 20 to 60 degrees: cork, gold fittings
    best = max(range(36), key=win)
    alt = max((k for k in range(36) if k not in gold), key=win)
    pick = alt if best in gold and win(alt) >= 0.12 * win(best) else best
    W = win(pick)
    if W < 1: return None
    r, g, b = (sum(acc[(pick + d) % 36][i] for d in (-1, 0, 1)) / W for i in range(3))
    hh, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    r, g, b = colorsys.hsv_to_rgb(hh, min(1, s * 1.1), max(0.75, v))
    return round(r, 2), round(g, 2), round(b, 2)

items, off = [], 0
while True:
    d = get(f"https://foreverdb.net/api/v1/items?class=0&limit=100&offset={off}")
    items += d["data"]; time.sleep(2.1)
    if not d["meta"].get("next"): break
    off += 100
icons = sorted({re.search(r"/icons/(\d+)\.webp", x["icon"]).group(1)
                for x in items if x["subclassId"] in (1, 2, 3) and x.get("icon")}, key=int)
out = ["-- Squared Away - colours of potion, elixir and flask icons (13 Dec 2026, Andreas)",
       "-- icon file ID -> { r, g, b } of the liquid in the icon, worked out once from the icons of",
       "-- every potion, elixir and flask in WoW Forever (item list from ForeverDB.net, https://foreverdb.net).",
       "-- Used by Leiste.lua: action bar potions fill up in their own colour while the cooldown runs.",
       "-- License: GPL-3.0-or-later", "", "local _, ns = ...", "", "ns.TrankFarben = {"]
for i in icons:
    raw = urllib.request.urlopen(urllib.request.Request(f"https://foreverdb.net/icons/{i}.webp", headers=UA), timeout=30).read()
    c = colour(Image.open(BytesIO(raw)))
    if c: out.append(f"\t[{i}] = {{ {c[0]}, {c[1]}, {c[2]} }},")
    time.sleep(0.3)
out.append("}")
open(os.path.join(HERE, "..", "TrankFarben.lua"), "w", encoding="utf-8").write("\n".join(out) + "\n")
print(len(icons), "icons")
