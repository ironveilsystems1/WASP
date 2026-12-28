#!/usr/bin/env python3
"""landmask.py: the coastline in payload/bin/wasp-attack-map.sh, from public data.

    npm pack world-atlas@2.0.2 && tar xzf world-atlas-2.0.2.tgz
    python3 tools/landmask.py package/land-110m.json          print the rows
    python3 tools/landmask.py package/land-110m.json --write  put them in the tool

Natural Earth's 1:110m land, which is in the public domain. Each cell of the map is
two hex digits: the eight dots of one braille character.
"""
import json, pathlib, re, sys
from PIL import Image, ImageDraw
C, ROWS, S, N, B = 74, 20, 8, 78, -56      # keep in step with the tool's awk
t = json.load(open(sys.argv[1])); sc, tr = t["transform"]["scale"], t["transform"]["translate"]
arcs = []
for a in t["arcs"]:
    x = y = 0; o = []
    for dx, dy in a:
        x += dx; y += dy; o.append((x * sc[0] + tr[0], y * sc[1] + tr[1]))
    arcs.append(o)
W, H = C * 2 * S, ROWS * 4 * S
im = Image.new("L", (W, H)); d = ImageDraw.Draw(im)
def ring(r):
    o = []
    for i in r:
        a = arcs[i] if i >= 0 else arcs[~i][::-1]; o += a if not o else a[1:]
    return [((p[0] + 180) / 360 * W, (N - p[1]) / (N - B) * H) for p in o]
for g in t["objects"]["land"]["geometries"]:
    for poly in (g["arcs"] if g["type"] == "MultiPolygon" else [g["arcs"]]):
        d.polygon(ring(poly[0]), fill=255)
        for h in poly[1:]: d.polygon(ring(h), fill=0)
px = im.resize((C * 2, ROWS * 4), Image.BOX).load()
BITS = {(0, 0): 1, (0, 1): 2, (0, 2): 4, (1, 0): 8, (1, 1): 16, (1, 2): 32, (0, 3): 64, (1, 3): 128}
rows = ["".join("%02x" % sum(b for (x, y), b in BITS.items() if px[c * 2 + x, r * 4 + y] > 107) for c in range(C)) for r in range(ROWS)]
if "--write" in sys.argv:
    f = pathlib.Path(__file__).resolve().parent.parent / "payload/bin/wasp-attack-map.sh"
    s = f.read_text(); f.write_text(re.sub(r"(_LAND='\n).*?(')", lambda m: m[1] + "\n".join(rows) + "\n" + m[2], s, flags=re.S))
else:
    print("\n".join("".join(chr(0x2800 + int(r[i:i + 2], 16)) for i in range(0, len(r), 2)) for r in rows))
