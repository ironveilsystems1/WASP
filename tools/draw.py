"""draw.py: what draws the diagrams and the banners. The same file in WASP and in WASP-Hive.

tools/diagrams.py says what is in them. Each SVG stands alone: fonts inside, no script,
nothing fetched. The movement is CSS and SMIL, which browsers play even when the picture
is an <img>, as on GitHub. A viewer who asks for less motion gets a still picture, and
the steps are written out in words beside every diagram.
"""
import base64, html, math, pathlib, re, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "diagrams"
BRAND = "IRONVEIL SYSTEMS / " + ("WASP" if (ROOT / "payload").exists() else "WASP HIVE")
W, H, STEP = 1280, 720, 3.2
C = dict(bg="#121211", panel="#1c1c1a", line="#3a3a36", edge="#5a5a54", text="#f1efe8", dim="#a5a298", mono="#d99a3c",
         amber="#d98324", green="#4fb584", red="#e0503f", blue="#7ea6c4", gold="#e3b341")
F = {("Chakra Petch", 600): "chakra-petch-600", ("Space Grotesk", 400): "space-grotesk-400", ("Space Grotesk", 600): "space-grotesk-600", ("IBM Plex Mono", 400): "ibm-plex-mono-400"}

class D:
    def __init__(s, name, title, sub):
        s.name, s.title, s.sub, s.g, s.n, s.e, s.st, s.lab = name, title, sub, [], {}, {}, [], []
    sides = ("Ordinary", "WASP")       # what the two halves are called, in words
    def group(s, x, y, w, h, t, m="", tone=None): s.g.append((x, y, w, h, t, m, tone))
    def node(s, k, x, y, w, h, t, *lines, tone=None): s.n[k] = (x, y, w, h, t, lines, tone)
    def edge(s, k, a, b, label="", dash=False, ta=.5, tb=.5, at=.5, mid=None, dy=-8):
        """a and b are 'node.side'; mid moves the bend (a coordinate)."""
        def pt(q, t):
            n, side = q.split("."); x, y, w, h = s.n[n][:4]
            return dict(l=(x, y + h * t), r=(x + w, y + h * t), t=(x + w * t, y), b=(x + w * t, y + h))[side], side in "lr"
        (p, ph), (q, qh) = pt(a, ta), pt(b, tb)
        if ph and qh: m = mid if mid is not None else (p[0] + q[0]) / 2; pts = [p, (m, p[1]), (m, q[1]), q]
        elif not ph and not qh: m = mid if mid is not None else (p[1] + q[1]) / 2; pts = [p, (p[0], m), (q[0], m), q]
        elif ph: pts = [p, (q[0], p[1]), q]
        else: pts = [p, (p[0], q[1]), q]
        o = [pts[0]]
        for v in pts[1:]:
            if abs(v[0] - o[-1][0]) + abs(v[1] - o[-1][1]) > .5: o.append(v)
        s.e[k] = (o, label, dash, at, dy)
    def step(s, cap, tone, nodes="", edges="", stop=False): s.st.append((cap, tone, nodes.split(), edges.split(), stop, None))
    def both(s, left, right):
        """Two things at once, one in each half: (caption, tone, nodes, edges, stop) twice."""
        a, b = [(c, t, n.split(), e.split(), x) for c, t, n, e, x in (left, right)]
        s.st.append((f"{s.sides[0]}: {a[0][0].lower() + a[0][1:]}. {s.sides[1]}: {b[0][0].lower() + b[0][1:]}", None, None, None, None, (a, b)))

def path(pts, r=9):
    d = f"M{pts[0][0]:g} {pts[0][1]:g}"
    for i in range(1, len(pts) - 1):
        (a, b), (x, y), (c, e) = pts[i - 1], pts[i], pts[i + 1]
        def to(u, v):
            L = ((u - x) ** 2 + (v - y) ** 2) ** .5; k = min(r, L / 2) / L; return x + (u - x) * k, y + (v - y) * k
        p, q = to(a, b), to(c, e); d += f"L{p[0]:g} {p[1]:g}Q{x:g} {y:g} {q[0]:g} {q[1]:g}"
    return d + f"L{pts[-1][0]:g} {pts[-1][1]:g}"
def along(pts, t):
    L = [((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** .5 for a, b in zip(pts, pts[1:])]; g = t * sum(L)
    for (a, b), l in zip(zip(pts, pts[1:]), L):
        if g <= l and l: return a[0] + (b[0] - a[0]) * g / l, a[1] + (b[1] - a[1]) * g / l
        g -= l
    return pts[-1]
full = lambda c: c if c[-1:] in ".?!" else c + "."      # a caption as a sentence
T = lambda x, y, c, t, a="", f="": f'<text x="{x:g}" y="{y:g}" class="{c}"{f" fill={chr(34)}{f}{chr(34)}" if f else ""}{a}>{html.escape(t)}</text>'

def draw(d, still=False):
    n = len(d.st); total = n * STEP; o = []
    face = "".join(f'@font-face{{font-family:"{k[0]}";font-weight:{k[1]};src:url(data:font/woff2;base64,{base64.b64encode((ROOT / "docs/assets/fonts" / (v + ".woff2")).read_bytes()).decode()}) format("woff2")}}' for k, v in F.items())
    css = face + f'''text{{font-family:"Space Grotesk",system-ui,sans-serif;fill:{C["dim"]};font-size:15px}}
.b{{font:600 14px "Chakra Petch",sans-serif;letter-spacing:.24em;fill:{C["amber"]}}}.h{{font:600 30px "Chakra Petch",sans-serif;fill:{C["text"]}}}
.g{{font:600 15px "Chakra Petch",sans-serif;letter-spacing:.1em;fill:{C["text"]}}}.n{{font:600 19px "Chakra Petch",sans-serif;fill:{C["text"]}}}
.m{{font-family:"IBM Plex Mono",ui-monospace,monospace;font-size:13px;fill:{C["mono"]}}}.l{{font-family:"IBM Plex Mono",ui-monospace,monospace;font-size:13px}}
.c{{font-weight:600;font-size:22px;fill:{C["text"]}}}.s{{opacity:0}}'''
    if any(x[5] for x in d.st): css += ".c2{font-size:18px}"
    if not still:
        for i in range(n):
            a, b, f = 100 * i / n, 100 * (i + 1) / n, 100 * .28 / total
            css += f"@keyframes k{i}{{0%,{a:.2f}%{{opacity:0}}{a + f:.2f}%,{b - f:.2f}%{{opacity:1}}{b:.2f}%,100%{{opacity:0}}}}.k{i}{{animation:k{i} {total:g}s linear infinite}}"
        css += "@keyframes br{0%,100%{stroke-opacity:.16}50%{stroke-opacity:.42}}.br{animation:br 1.6s ease-in-out infinite}@media (prefers-reduced-motion:reduce){.s{animation:none;opacity:0}}"
    words = " ".join(f"{i + 1}. {full(c[0])}" for i, c in enumerate(d.st))
    o.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" role="img" aria-labelledby="t e"><title id="t">{html.escape(d.title)}</title><desc id="e">{html.escape(words)}</desc><style>{css}</style>')
    o.append(f'<defs><pattern id="p" width="24" height="24" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r="1" fill="#1e1e1c"/></pattern></defs><rect width="{W}" height="{H}" rx="10" fill="{C["bg"]}"/><rect width="{W}" height="{H}" rx="10" fill="url(#p)"/>')
    o.append(T(36, 42, "b", BRAND) + T(36, 78, "h", d.title) + T(W - 36, 42, "", d.sub, ' text-anchor="end"'))
    for x, y, w, h, t, m, tone in d.g:
        o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="#ffffff" fill-opacity=".018" stroke="{C.get(tone, C["line"])}" stroke-dasharray="6 5"/>' + T(x + 14, y + 24, "g", t) + (T(x + 14, y + 43, "l", m) if m else ""))
    for pts, lab, dash, at, dy in d.e.values():
        o.append(f'<path d="{path(pts)}" fill="none" stroke="{C["edge"]}" stroke-width="1.5"{" stroke-dasharray=" + chr(34) + "4 5" + chr(34) if dash else ""}/>')
    for x, y, w, h, t, lines, tone in d.n.values():
        o.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="5" fill="{C["panel"]}" stroke="{C.get(tone, C["line"])}"/>')
        hh = 19 + 19 * len(lines); yy = y + (h - hh) / 2 + 15; o.append(T(x + 14, yy, "n", t))
        for i, l in enumerate(lines): o.append(T(x + 14, yy + 20 + 19 * i, "m" if l.startswith("`") else "", l.strip("`")))
    def labels(only=None, col=None):
        for k, (pts, lab, dash, at, dy) in d.e.items():
            if lab and (only is None or k in only):
                x, y = along(pts, at); w = 7.85 * len(lab) + 12
                o.append(f'<rect x="{x - w / 2:g}" y="{y + dy - 14:g}" width="{w:g}" height="20" rx="3" fill="{C["bg"]}"/>' + T(x, y + dy, "l", lab, ' text-anchor="middle"', col or ""))
    labels()
    if not still:
        parts = [(i, x, W / 2, "c") for i, x in enumerate(d.st) if not x[5]] + [(i, y, W * (.26 + .48 * j), "c c2") for i, x in enumerate(d.st) if x[5] for j, y in enumerate(x[5])]
        for i, st, cx, cls in parts:
            cap, tone, ns, es, stop = st[:5]; col = C[tone]; o.append(f'<g class="s k{i}">')
            for k in es:
                q = path(d.e[k][0]); o.append(f'<path d="{q}" fill="none" stroke="{col}" stroke-opacity=".22" stroke-width="8"/><path d="{q}" fill="none" stroke="{col}" stroke-width="2.4"/>')
            for k in ns:
                x, y, w, h = d.n[k][:4]; o.append(f'<rect x="{x - 3}" y="{y - 3}" width="{w + 6}" height="{h + 6}" rx="8" class="br" fill="none" stroke="{col}" stroke-opacity=".22" stroke-width="8"/><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="5" fill="{col}" fill-opacity=".07" stroke="{col}" stroke-width="2"/>')
            labels(es, col)
            for j, k in enumerate(es):
                a = (i * STEP + .25 + (STEP - .9) * j / len(es)) / total; b = (i * STEP + .25 + (STEP - .9) * (j + 1) / len(es)) / total; q = path(d.e[k][0])
                for size, late, dim in ((3, .11, .3), (4, .055, .55), (5.5, 0, 1)):      # a tail, then the dot
                    e0, e1 = min(a + late / STEP / n * 1.2, b), b
                    o.append(f'<circle r="{size}" fill="{"#fff" if dim == 1 else col}"' + (f' stroke="{col}" stroke-width="3"' if dim == 1 else "") + f' opacity="0"><animateMotion dur="{total:g}s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;{e0:.4f};{e1:.4f};1" path="{q}"/><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" calcMode="discrete" values="0;{dim};0" keyTimes="0;{e0:.4f};{e1:.4f}"/></circle>')
            if stop:
                pts = d.e[es[-1]][0]; x, y = along(pts, 1 - 20 / max(40, sum(abs(a[0] - b[0]) + abs(a[1] - b[1]) for a, b in zip(pts, pts[1:])))); o.append(f'<circle cx="{x:g}" cy="{y:g}" r="15" fill="{C["bg"]}" stroke="{col}" stroke-width="2.4"/><path d="M{x - 6:g} {y - 6:g}l12 12m0 -12l-12 12" stroke="{col}" stroke-width="3"/>')
            o.append(f'<rect x="{36 + i * (W - 72) / n:g}" y="{H - 14}" width="{(W - 72) / n - 6:g}" height="3" fill="{col}"><animate attributeName="width" dur="{total:g}s" repeatCount="indefinite" values="0;0;{(W - 72) / n - 6:g};{(W - 72) / n - 6:g}" keyTimes="0;{i / n:.4f};{(i + 1) / n:.4f};1"/></rect>' + T(cx, H - 32, cls, cap, ' text-anchor="middle"' + (f' style="fill:{col}"' if cls != "c" else "")) + "</g>")
        for i in range(n): o.append(f'<rect x="{36 + i * (W - 72) / n:g}" y="{H - 14}" width="{(W - 72) / n - 6:g}" height="3" fill="{C["line"]}" opacity=".6"/>')
    return "\n".join(o) + "</svg>\n"

# ── The moving headers ───────────────────────────────────────────────────────
def hexa(x, y, r): return "M" + "L".join(f"{x + r * math.sin(math.radians(60 * i)):.1f} {y - r * math.cos(math.radians(60 * i)):.1f}" for i in range(6)) + "Z"
BANNER = {
    "banner-wasp": ("WASP", "WordPress that stays yours.", "one site · one VM · one signed release",
        ("A visitor comes in", "An attacker is stopped at the wall", "A hacked plugin cannot phone home", "The database has no way out at all")),
    "banner-hive": ("WASP Hive", "Every site on one page.", "looks, and cannot touch",
        ("Each site sends its own report", "Attacks follow every two minutes", "Quiet for 45 minutes: stale, not healthy", "Break in, and there is no key to any site")),
}
def banner(name):
    word, tag, small, caps = BANNER[name]; BH, S, n = 400, 3.4, len(caps); total = S * n; o = []; cx, cy = 940, 184
    seal = (ROOT / "docs/assets/seal-light.svg").read_text(); seal = re.sub(r"^.*?<svg[^>]*>|</svg>\s*$", "", seal, flags=re.S)
    dots = re.findall(r'<circle [^>]*r="3"[^>]*/>', seal); seal = re.sub(r'\s*<circle [^>]*r="3"[^>]*/>', "", seal)
    face = "".join(f'@font-face{{font-family:"{k[0]}";font-weight:{k[1]};src:url(data:font/woff2;base64,{base64.b64encode((ROOT / "docs/assets/fonts" / (v + ".woff2")).read_bytes()).decode()}) format("woff2")}}' for k, v in F.items())
    css = face + f'''.b{{font:600 15px "Chakra Petch",sans-serif;letter-spacing:.3em;fill:{C["amber"]}}}.w{{font:600 {88 if len(word) < 6 else 66}px "Chakra Petch",sans-serif;fill:{C["text"]}}}
.t{{font:400 25px "Space Grotesk",sans-serif;fill:{C["text"]}}}.m{{font:400 14px "IBM Plex Mono",monospace;fill:{C["dim"]}}}.i{{font:400 11px "IBM Plex Mono",monospace;fill:{C["dim"]}}}.c{{font:600 17px "Space Grotesk",sans-serif;fill:{C["text"]};opacity:0}}
@keyframes gl{{0%,100%{{opacity:0}}50%{{opacity:.5}}}}.gl{{animation:gl 7s ease-in-out infinite;opacity:0}}@keyframes wall{{0%,100%{{stroke-opacity:.55}}50%{{stroke-opacity:1}}}}.wall{{animation:wall 3.4s ease-in-out infinite}}'''
    for i in range(n):
        a, b, f = 100 * i / n, 100 * (i + 1) / n, 2.2
        css += f"@keyframes c{i}{{0%,{a:.2f}%{{opacity:0}}{a + f:.2f}%,{b - f:.2f}%{{opacity:1}}{b:.2f}%,100%{{opacity:0}}}}.c{i}{{animation:c{i} {total:g}s linear infinite}}"
    css += "@media (prefers-reduced-motion:reduce){.mv{display:none}.gl,.wall,.c{animation:none}.c0{opacity:1}}"
    o.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {BH}" role="img" aria-labelledby="t e"><title id="t">{word}. {tag}</title><desc id="e">{" ".join(full(c) for c in caps)}</desc><style>{css}</style>')
    hx = 30; o.append(f'<defs><pattern id="h" width="{hx * 3 ** .5:.3f}" height="{hx * 3}" patternUnits="userSpaceOnUse"><path d="{hexa(hx * 3 ** .5 / 2, hx, hx)}M{hx * 3 ** .5 / 2:.2f} {hx * 2}V{hx * 3}" fill="none" stroke="#24231f" stroke-width="1"/></pattern><linearGradient id="g"><stop offset="0" stop-color="{C["bg"]}"/><stop offset=".45" stop-color="{C["bg"]}" stop-opacity=".9"/><stop offset="1" stop-color="{C["bg"]}" stop-opacity="0"/></linearGradient><clipPath id="r"><rect width="{W}" height="{BH}" rx="12"/></clipPath></defs>')
    o.append(f'<g clip-path="url(#r)"><rect width="{W}" height="{BH}" fill="{C["bg"]}"/><rect width="{W}" height="{BH}" fill="url(#h)"/>')
    w = hx * 3 ** .5
    for j, (c, q) in enumerate(((13, 1), (22, 5), (15, 7), (23, 2), (12, 5), (21, 7), (24, 8), (14, 3))):     # cells of the comb that glimmer
        o.append(f'<path class="gl" style="animation-delay:{j * .9:.1f}s" d="{hexa(w * (c + .5 * (q % 2 == 0)), hx * (1 + 1.5 * (q - 1)), hx)}" fill="{C["amber"]}" fill-opacity=".16"/>')
    o.append(f'<rect width="{W}" height="{BH}" fill="url(#g)"/><rect y="{BH - 4}" width="{W}" height="4" fill="#ba7517"/>')
    o.append(f'<svg x="52" y="92" width="206" height="206" viewBox="165 35 350 350">{seal}<g>{"".join(dots)}<animateTransform attributeName="transform" type="rotate" from="0 340 210" to="360 340 210" dur="90s" repeatCount="indefinite"/></g></svg>')
    o.append(T(300, 132, "b", "IRONVEIL SYSTEMS"))
    o.append(f'<text x="296" y="{216 if len(word) < 6 else 204}" class="w">' + (f'W<tspan fill="{C["amber"]}">A</tspan>SP' + word[4:]) + "</text>")
    o.append(T(300, 256, "t", tag) + T(300, 288, "m", small))
    def go(pts, col, t0, t1, r=5, stop=False):
        """A dot along pts between two times of the loop. stop: it ends in a flash and a cross."""
        a, b = t0 / total, t1 / total; q = path(pts, 12)
        for size, late, dim in ((r * .5, .16, .3), (r * .75, .08, .55), (r, 0, 1)):
            e = a + late / total
            o.append(f'<circle class="mv" r="{size:g}" fill="{"#fff" if dim == 1 else col}"' + (f' stroke="{col}" stroke-width="3"' if dim == 1 else "") + f' opacity="0"><animateMotion dur="{total:g}s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;{e:.4f};{b:.4f};1" path="{q}"/><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" calcMode="discrete" values="0;{dim};0" keyTimes="0;{e:.4f};{b:.4f}"/></circle>')
        if stop:
            x, y = pts[-1]; c = min(b + .55 / total, .9999)
            o.append(f'<circle class="mv" cx="{x:g}" cy="{y:g}" r="4" fill="none" stroke="{col}" stroke-width="3" opacity="0"><animate attributeName="r" dur="{total:g}s" repeatCount="indefinite" values="4;4;26;26" keyTimes="0;{b:.4f};{c:.4f};1"/><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" values="0;0;.9;0;0" keyTimes="0;{b - .0001:.4f};{b:.4f};{c:.4f};1"/></circle>')
            o.append(f'<path class="mv" d="M{x - 6:g} {y - 6:g}l12 12m0 -12l-12 12" stroke="{col}" stroke-width="3.4" opacity="0"><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" calcMode="discrete" values="0;1;0" keyTimes="0;{b:.4f};{min(b + .9 / total, .9999):.4f}"/></path>')
    def lit(d, col, t0, t1, fill=.16):
        o.append(f'<path class="mv" d="{d}" fill="{col}" fill-opacity="{fill}" stroke="{col}" stroke-width="2.4" opacity="0"><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" values="0;0;1;1;0;0" keyTimes="0;{t0 / total:.4f};{min(t0 + .2, t1) / total:.4f};{max(t1 - .3, t0) / total:.4f};{t1 / total:.4f};1"/></path>')
    cell = lambda x, y, r, t, col=C["edge"]: o.append(f'<path d="{hexa(x, y, r)}" fill="{C["panel"]}" stroke="{col}" stroke-width="1.5"/>' + T(x, y + 4, "i", t, ' text-anchor="middle"'))
    if name == "banner-wasp":
        R_ = 150; o.append(f'<path d="{hexa(cx, cy, R_)}" fill="{C["bg"]}" fill-opacity=".9" stroke="none"/><path class="wall" d="{hexa(cx, cy, R_)}" fill="none" stroke="#ba7517" stroke-width="5"/><path d="{hexa(cx, cy, R_ - 9)}" fill="none" stroke="{C["line"]}"/>')
        P = {"cs": (cx, cy - 76, "CrowdSec"), "wp": (cx - 44, cy, "WordPress"), "db": (cx + 44, cy, "MariaDB"), "sq": (cx, cy + 76, "Squid")}
        for x, y, t in P.values(): cell(x, y, 47, t)
        side = R_ * 3 ** .5 / 2
        go([(735, 84), (cx - side, 128), P["wp"][:2]], C["green"], .1, 1.6); lit(hexa(*P["wp"][:2], 47), C["green"], 1.6, S)
        go([(1000, -10), (cx + 6, cy - R_ + 60), P["cs"][:2]], C["green"], .9, 2.2); lit(hexa(*P["cs"][:2], 47), C["green"], 2.2, S, .08)
        for (x, y), (u, v), t in (((1300, 70), (cx + side + 6, 128), 0), ((1300, 250), (cx + side + 6, 226), .55), ((1160, -20), (cx + side * .62 + 6, cy - R_ * .69 - 6), 1.1), ((1300, 170), (cx + side + 6, 178), 1.5)):
            go([(x, y), (u, v)], C["red"], S + .1 + t, S + 1.1 + t, stop=True)
        lit(hexa(*P["cs"][:2], 47), C["gold"], S + .9, 2 * S)
        lit(hexa(*P["wp"][:2], 47), C["red"], 2 * S, 3 * S); go([P["wp"][:2], (cx - side - 4, cy + 34)], C["red"], 2 * S + .5, 2 * S + 1.3, stop=True); go([P["wp"][:2], P["sq"][:2]], C["red"], 2 * S + 1.5, 2 * S + 2.2, stop=True)
        lit(hexa(*P["db"][:2], 47), C["blue"], 3 * S, 4 * S - .01); go([P["db"][:2], (cx + side + 2, cy + 30)], C["red"], 3 * S + .5, 3 * S + 1.4, stop=True); go([P["wp"][:2], P["db"][:2]], C["green"], 3 * S + 1.7, 3 * S + 2.5)
    else:
        names = ("shop", "clinic", "school", "museum", "studio", "bakery"); d_ = 119; Q = [(cx + d_ * math.cos(math.radians(60 * i)), cy + d_ * math.sin(math.radians(60 * i))) for i in range(6)]
        for (x, y), t in zip(Q, names): o.append(f'<path d="M{x:.1f} {y:.1f}L{cx} {cy}" stroke="{C["line"]}" stroke-dasharray="3 5"/>')
        for (x, y), t in zip(Q, names): cell(x, y, 57, t)
        o.append(f'<path class="wall" d="{hexa(cx, cy, 57)}" fill="#221a10" stroke="#ba7517" stroke-width="4"/>' + T(cx, cy + 5, "b", "HIVE", ' text-anchor="middle" style="letter-spacing:.16em"'))
        for i, q in enumerate(Q): go([q, (cx, cy)], C["green"], .1 + i * .38, .95 + i * .38); lit(hexa(*q, 57), C["green"], .1 + i * .38, S + .1, .07)
        for i, t in ((1, 0), (4, .3), (0, .7), (5, 1.1), (2, 1.5), (1, 1.9)): go([Q[i], (cx, cy)], C["red"], S + .15 + t, S + .8 + t, 4)
        lit(hexa(cx, cy, 57), C["gold"], S + .8, 2 * S); lit(hexa(*Q[3], 57), "#b877d9", 2 * S + .1, 3 * S, .22)
        for i in (0, 1, 2, 4, 5): go([Q[i], (cx, cy)], C["green"], 2 * S + .3 + i * .3, 2 * S + 1.1 + i * .3, 4)
        lit(hexa(cx, cy, 57), C["red"], 3 * S, 4 * S - .01)
        for i in range(6): x, y = Q[i]; go([(cx, cy), (cx + (x - cx) * .53, cy + (y - cy) * .53)], C["red"], 3 * S + .5 + i * .12, 3 * S + 1.1 + i * .12, 4, stop=True)
    for i, c in enumerate(caps): o.append(T(cx, BH - 24, f"c c{i}", c, ' text-anchor="middle"'))
    return "\n".join(o) + "</g></svg>\n"

def block(dg, md):
    rel = "../" * (len(md.relative_to(ROOT).parts) - 1) + f"docs/diagrams/{dg.name}.svg"
    if md.parent == ROOT / "docs": rel = f"diagrams/{dg.name}.svg"
    alt = html.escape(dg.title + ". " + " ".join(full(c[0]) for c in dg.st), quote=True)
    steps = "\n".join(f"{i + 1}. {full(c[0])}" for i, c in enumerate(dg.st))
    return f'<!-- diagram:{dg.name} -->\n<img src="{rel}" alt="{alt}" width="100%">\n\n<details><summary>The same in words</summary>\n\n{steps}\n\n</details>\n<!-- /diagram -->'

def run(ALL, banners=()):
    """banners: the names of the moving headers, drawn by banner() below."""
    check = "--check" in sys.argv; bad = []; OUT.mkdir(exist_ok=True); names = {x.name: x for x in ALL}
    def put(p, s):
        if not p.exists() or p.read_text() != s:
            bad.append(str(p.relative_to(ROOT)))
            if not check: p.write_text(s)
    for x in ALL: put(OUT / f"{x.name}.svg", draw(x))
    for k in banners: put(OUT / f"{k}.svg", banner(k))
    for old in OUT.glob("*.svg"):
        if old.stem not in names and old.stem not in banners: bad.append(f"{old.name}: no diagram of that name")
    used = set()
    for md in sorted([*ROOT.glob("*.md"), *(ROOT / "docs").rglob("*.md")]):
        s = md.read_text()
        def r(m):
            if m[1] not in names: sys.exit(f"{md}: no diagram called {m[1]}")
            used.add(m[1]); return block(names[m[1]], md)
        t = re.sub(r"<!-- diagram:([a-z]+) -->(?:.*?<!-- /diagram -->)?", r, s, flags=re.S)
        if t != s: put(md, t)
    for k in names.keys() - used: bad.append(f"{k}: drawn, and shown nowhere")
    if check and bad: print("diagrams: out of date, run python3 tools/diagrams.py\n  " + "\n  ".join(bad)); return 1
    print(f"diagrams: {len(ALL)} " + ("up to date" if check else "written") + ("" if check else (", changed: " + ", ".join(bad) if bad else ", nothing changed"))); return 0
