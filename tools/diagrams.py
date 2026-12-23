#!/usr/bin/env python3
"""diagrams.py: every architecture diagram, drawn from the descriptions below.

    python3 tools/diagrams.py            write docs/diagrams/*.svg and the text beside each
    python3 tools/diagrams.py --check    fail if a committed file differs (run by the test suite)

Each SVG stands alone: fonts inside, no script, nothing fetched. The movement is
CSS and SMIL, which browsers play even when the picture is an <img>, as on GitHub.
A viewer who asks for less motion gets the still diagram, and the steps are written
out in words wherever a diagram is used, between <!-- diagram:NAME --> marks.
"""
import base64, html, pathlib, re, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "diagrams"
W, H, STEP = 1280, 720, 3.2
C = dict(bg="#121211", panel="#1c1c1a", line="#3a3a36", edge="#5a5a54", text="#f1efe8", dim="#a5a298", mono="#d99a3c",
         amber="#d98324", green="#4fb584", red="#e0503f", blue="#7ea6c4", gold="#e3b341")
F = {("Chakra Petch", 600): "chakra-petch-600", ("Space Grotesk", 400): "space-grotesk-400", ("Space Grotesk", 600): "space-grotesk-600", ("IBM Plex Mono", 400): "ibm-plex-mono-400"}

class D:
    def __init__(s, name, title, sub):
        s.name, s.title, s.sub, s.g, s.n, s.e, s.st, s.lab = name, title, sub, [], {}, {}, [], []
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
        s.st.append((f"Ordinary: {a[0][0].lower() + a[0][1:]}. WASP: {b[0][0].lower() + b[0][1:]}", None, None, None, None, (a, b)))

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
        css += "@media (prefers-reduced-motion:reduce){.s{animation:none;opacity:0}}"
    words = " ".join(f"{i + 1}. {c[0]}." for i, c in enumerate(d.st))
    o.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" role="img" aria-labelledby="t e"><title id="t">{html.escape(d.title)}</title><desc id="e">{html.escape(words)}</desc><style>{css}</style>')
    o.append(f'<defs><pattern id="p" width="24" height="24" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r="1" fill="#1e1e1c"/></pattern></defs><rect width="{W}" height="{H}" rx="10" fill="{C["bg"]}"/><rect width="{W}" height="{H}" rx="10" fill="url(#p)"/>')
    o.append(T(36, 42, "b", "IRONVEIL SYSTEMS / WASP") + T(36, 78, "h", d.title) + T(W - 36, 42, "", d.sub, ' text-anchor="end"'))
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
                x, y, w, h = d.n[k][:4]; o.append(f'<rect x="{x - 3}" y="{y - 3}" width="{w + 6}" height="{h + 6}" rx="8" fill="none" stroke="{col}" stroke-opacity=".22" stroke-width="8"/><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="5" fill="{col}" fill-opacity=".07" stroke="{col}" stroke-width="2"/>')
            labels(es, col)
            for j, k in enumerate(es):
                a = (i * STEP + .25 + (STEP - .9) * j / len(es)) / total; b = (i * STEP + .25 + (STEP - .9) * (j + 1) / len(es)) / total; q = path(d.e[k][0])
                o.append(f'<circle r="5.5" fill="#fff" stroke="{col}" stroke-width="3" opacity="0"><animateMotion dur="{total:g}s" repeatCount="indefinite" calcMode="linear" keyPoints="0;0;1;1" keyTimes="0;{a:.4f};{b:.4f};1" path="{q}"/><animate attributeName="opacity" dur="{total:g}s" repeatCount="indefinite" calcMode="discrete" values="0;1;0" keyTimes="0;{a:.4f};{b:.4f}"/></circle>')
            if stop:
                pts = d.e[es[-1]][0]; x, y = along(pts, 1 - 20 / max(40, sum(abs(a[0] - b[0]) + abs(a[1] - b[1]) for a, b in zip(pts, pts[1:])))); o.append(f'<circle cx="{x:g}" cy="{y:g}" r="15" fill="{C["bg"]}" stroke="{col}" stroke-width="2.4"/><path d="M{x - 6:g} {y - 6:g}l12 12m0 -12l-12 12" stroke="{col}" stroke-width="3"/>')
            o.append(f'<rect x="{36 + i * (W - 72) / n:g}" y="{H - 14}" width="{(W - 72) / n - 6:g}" height="3" fill="{col}"/>' + T(cx, H - 32, cls, cap, ' text-anchor="middle"' + (f' style="fill:{col}"' if cls != "c" else "")) + "</g>")
        for i in range(n): o.append(f'<rect x="{36 + i * (W - 72) / n:g}" y="{H - 14}" width="{(W - 72) / n - 6:g}" height="3" fill="{C["line"]}" opacity=".6"/>')
    return "\n".join(o) + "</svg>\n"

ALL = []
def new(*a): d = D(*a); ALL.append(d); return d

# 1 ─ what exists, and what separates it
d = new("components", "Components and trust boundaries", "one VM, one site")
d.group(230, 104, 1014, 548, "ALPINE VM", "on your Proxmox host")
d.group(414, 160, 420, 330, "wp-front  10.89.10.0/24", "the only network with a way in or out"); d.group(906, 160, 314, 180, "wp-db  10.89.20.0/24", "--internal: no way out", "red")
d.node("net", 36, 200, 150, 250, "Internet", "untrusted"); d.node("nft", 250, 200, 124, 250, "nftables", "the firewall")
d.node("wp", 444, 216, 250, 88, "WordPress", "Apache, PHP 8.5", "`cap-drop ALL + 6`"); d.node("sq", 444, 382, 250, 88, "Squid", "always on, a list of", "allowed destinations")
d.node("db", 930, 222, 266, 92, "MariaDB", "no host port", "`cap-drop ALL + 5`"); d.node("cs", 444, 526, 250, 88, "CrowdSec", "reads the logs, decides", "who is banned")
d.node("bk", 930, 384, 266, 74, "Nightly backup", "checked before it is kept"); d.node("enc", 930, 494, 266, 74, "Encrypted copy", "the VM cannot read it back")
d.edge("in", "net.r", "nft.l", ta=.24, tb=.24); d.edge("in2", "nft.r", "wp.l", ":80", ta=.24, tb=.5); d.edge("sql", "wp.r", "db.l", "3306", at=.3); d.edge("up", "wp.b", "sq.t", ":3128", at=.5, dy=5)
d.edge("out", "sq.l", "nft.r", ":443", tb=.904); d.edge("out2", "nft.l", "net.r", ta=.904, tb=.904); d.edge("log", "wp.r", "cs.r", "logs", dash=True, ta=.85, mid=770, at=.6)
d.edge("ban", "cs.l", "nft.b", "bans", dash=True, at=.4); d.edge("dump", "db.b", "bk.t"); d.edge("bk2", "bk.b", "enc.t"); d.edge("no", "db.r", "db.r", ta=.5, tb=.5)
d.e["no"] = ([(1100, 222), (1100, 160)], "", True, .5, 0)
d.step("A visitor arrives through your reverse proxy and the firewall", "amber", "net nft wp", "in in2"); d.step("WordPress asks the database, over a network of their own", "green", "wp db", "sql")
d.step("The database has no way to the internet, whatever the firewall says", "red", "db", "no", True); d.step("WordPress may only leave through Squid, to addresses on its list", "green", "wp sq", "up out out2")
d.step("CrowdSec reads the logs, and the firewall drops who it bans", "gold", "cs nft", "log ban"); d.step("Each night a checked backup leaves, encrypted with a key the VM does not have", "blue", "db bk enc", "dump bk2")

# 2 ─ one request
d = new("request", "What a request passes through", "cheapest check first")
for i, (k, t, a, b) in enumerate([("nft", "Firewall", "allowed source, not banned", "costs nothing"), ("rip", "Real address", "from the trusted proxy only", "`mod_remoteip`"), ("g8", "8G rules, country", "scanners, bad patterns", "country filter optional"),
                                  ("adm", "wp-admin rule", "your networks, if you set one", "`Apache`")]): d.node(k, 60 + i * 300, 130, 250, 92, t, a, b)
d.node("app", 960, 290, 250, 92, "AppSec", "optional: inspects the request", "before WordPress runs"); d.node("php", 660, 290, 250, 92, "WordPress", "the first real cost"); d.node("lg", 360, 290, 250, 92, "Login guard", "locked out: refused before", "the password is checked")
d.node("mfa", 60, 290, 250, 92, "Two-factor", "required for administrators"); d.node("ok", 60, 470, 250, 74, "The page is served", tone="green")
d.node("cs", 360, 470, 250, 92, "CrowdSec", "sees every failure", "whatever the cause"); d.node("ban", 660, 470, 250, 92, "Banned", "at the firewall, or at", "your reverse proxy"); d.node("no", 960, 470, 250, 92, "Refused", "403, or silence", "WordPress never runs", tone="red")
for a, b in (("nft", "rip"), ("rip", "g8"), ("g8", "adm")): d.edge(a, a + ".r", b + ".l")
d.edge("adm", "adm.b", "app.t"); d.edge("app", "app.l", "php.r"); d.edge("php", "php.l", "lg.r"); d.edge("lg", "lg.l", "mfa.r"); d.edge("mfa", "mfa.b", "ok.t"); d.edge("rej", "app.b", "no.t", dash=True); d.edge("fail", "lg.b", "cs.t", dash=True); d.edge("cs", "cs.r", "ban.l", dash=True)
d.e["back"] = ([(785, 562), (785, 620), (30, 620), (30, 176), (60, 176)], "the next request stops here", True, .3, 5)
d.step("The firewall drops what it can before anything runs", "amber", "nft"); d.step("The visitor's real address is restored, and known attacks are refused", "amber", "rip g8 adm", "nft rip g8"); d.step("An attack inside a form is refused before WordPress starts", "red", "app no", "adm rej", True)
d.step("Only now does WordPress run", "amber", "app php", "app"); d.step("A sign-in meets the lockout, then two-factor", "green", "lg mfa ok", "php lg mfa"); d.step("Failures reach CrowdSec, and it bans the address", "gold", "lg cs ban", "fail cs"); d.step("From then on the attacker costs nothing", "green", "ban nft", "back")

# 3 ─ where trust comes from
d = new("release", "Where trust comes from", "every release is signed")
d.group(36, 112, 270, 516, "THE MAINTAINER"); d.group(346, 112, 270, 516, "PUBLISHED"); d.group(656, 112, 270, 516, "YOUR PROXMOX HOST"); d.group(966, 112, 278, 516, "EACH VM")
d.node("key", 56, 180, 230, 92, "Signing key", "one machine, never", "in the repository"); d.node("repo", 366, 180, 230, 92, "GitHub release", "files, their hashes,", "and the signature"); d.node("dns", 366, 480, 230, 92, "DNS record", "the public key again, held", "under other credentials")
d.node("ins", 676, 180, 230, 92, "install.sh", "carries the public key"); d.node("sig", 676, 320, 230, 74, "Signature valid?"); d.node("hash", 676, 440, 230, 74, "Every file matches?"); d.node("stop", 676, 552, 230, 60, "Stops", tone="red")
d.node("vm", 986, 180, 238, 92, "The VM", "keeps the hashes and", "the public key"); d.node("up", 986, 320, 238, 92, "wasp-upgrade.sh", "checks each new release", "with that same key"); d.node("int", 986, 480, 238, 92, "Weekly check", "the tools are still the", "ones that were signed")
d.edge("sign", "key.r", "repo.l", "signs"); d.edge("pub", "key.b", "dns.l", dash=True); d.edge("get", "repo.r", "ins.l"); d.edge("x", "dns.r", "ins.l", "cross-check", dash=True, tb=.8, at=.35, mid=636); d.edge("a", "ins.b", "sig.t"); d.edge("b", "sig.b", "hash.t"); d.edge("bad", "hash.b", "stop.t"); d.edge("go", "hash.r", "vm.l", "yes", mid=946, at=.5); d.edge("c", "vm.b", "up.t"); d.edge("e", "up.b", "int.t")
d.step("The maintainer signs a list of every file's hash", "amber", "key repo", "sign"); d.step("The same public key is in DNS, under other credentials", "blue", "key dns ins", "pub x"); d.step("The installer checks the signature, then every file", "green", "ins sig hash", "get a b"); d.step("Missing, wrong or cannot be checked: it stops", "red", "hash stop", "bad", True); d.step("The VM keeps the key, and accepts upgrades signed with no other", "green", "vm up", "go c"); d.step("Every week it checks its own tools against the signed list", "green", "int", "e")

# 4 ─ what may leave
d = new("egress", "What may leave", "Squid and the firewall, together")
d.node("wp", 50, 250, 220, 110, "WordPress", "or whoever has", "taken it over"); d.node("raw", 380, 120, 240, 74, "Straight out", "a raw connection, any port", tone="red"); d.node("sq", 380, 250, 240, 110, "Squid", "sees the name, never", "the content", "`10.89.10.2:3128`"); d.node("mail", 380, 420, 240, 74, "Your mail server", "that address, 30 an hour"); d.node("db", 50, 530, 220, 92, "MariaDB", "no route at all"); d.node("dead", 380, 540, 240, 74, "Anywhere", tone="red")
d.node("hard", 740, 120, 230, 74, "Never", "private networks, bare IPs"); d.node("thr", 740, 232, 230, 74, "Known bad", "threat feeds"); d.node("list", 740, 344, 230, 74, "On the list?", "yours and WASP's"); d.node("win", 740, 456, 230, 74, "Opened for an hour?", "closes by itself")
d.node("ok", 1050, 344, 190, 74, "Allowed", "WordPress.org, ...", tone="green"); d.node("deny", 1050, 540, 190, 92, "Refused", "and written down,", "so you can see it", tone="red")
d.edge("raw", "wp.t", "raw.l", "blocked by the firewall", dash=True, at=.5, dy=-12); d.edge("sq", "wp.r", "sq.l", "only way"); d.edge("mail", "wp.b", "mail.l", ta=.75); d.edge("db", "db.r", "dead.l", "no route", dash=True); d.edge("h", "sq.r", "hard.l", tb=.5); d.edge("t", "hard.b", "thr.t"); d.edge("l", "thr.b", "list.t"); d.edge("ok", "list.r", "ok.l", "yes"); d.edge("w", "list.b", "win.t", "no", dy=5); d.edge("w2", "win.r", "ok.b", "yes", at=.3); d.edge("dn", "win.b", "deny.l", "no")
d.step("Code that ignores the proxy is stopped by the firewall", "red", "wp raw", "raw", True); d.step("Everything else has to ask Squid", "amber", "wp sq", "sq"); d.step("What is never allowed is checked first, so no later rule can undo it", "gold", "hard thr", "h t"); d.step("On the list: it goes through", "green", "list ok", "l ok"); d.step("Not on it: refused, and written down for you to look at", "red", "win deny", "w dn", True); d.step("Mail goes to your mail server's address, and no other", "blue", "wp mail", "mail"); d.step("The database cannot reach anything", "red", "db dead", "db", True)

# 5 ─ installing
d = new("install", "How a VM is built", "about fifteen minutes")
d.group(36, 112, 1208, 160, "ON THE PROXMOX HOST"); d.group(36, 300, 390, 150, "FIRST BOOT"); d.group(36, 478, 1208, 160, "SECOND BOOT")
for i, (k, t, *l) in enumerate([("q", "Your answers", "lib/01"), ("img", "Alpine image", "every package signed"), ("cfg", "Firewall, Apache", "written with your values"), ("inj", "Files put on disk", "before it ever starts"), ("run", "VM created", "and started")]): d.node(k, 60 + i * 236, 164, 212, 84, t, *l)
d.node("apk", 60, 352, 160, 78, "Updates", "whole system"); d.node("rb", 246, 352, 160, 78, "Restart", "on the new kernel")
for i, (k, t, *l) in enumerate([("pin", "Images fixed", "to an exact version"), ("fw", "Firewall first", "then the networks"), ("ct", "Containers", "database, then site"), ("sec", "CrowdSec, scans", "backups, alerts"), ("val", "Everything checked", "certified, or it says why")]): d.node(k, 60 + i * 236, 530, 212, 84, t, *l, tone="green" if k == "val" else None)
for a, b in (("q", "img"), ("img", "cfg"), ("cfg", "inj"), ("inj", "run"), ("apk", "rb"), ("pin", "fw"), ("fw", "ct"), ("ct", "sec"), ("sec", "val")): d.edge(a, a + ".r", b + ".l")
d.e["run"] = ([(1110, 248), (1110, 286), (190, 286), (190, 352)], "", False, .5, 0); d.e["rb"] = ([(326, 430), (326, 464), (226, 464), (226, 530)], "", False, .5, 0)
d.step("You answer the questions; nothing is created until you say yes", "amber", "q"); d.step("The disk is built and filled before the VM first starts", "amber", "img cfg inj", "q img cfg"); d.step("First boot: updated, then restarted on the new kernel", "blue", "run apk rb", "inj run apk"); d.step("The firewall is up before any container is", "green", "pin fw ct", "rb pin fw"); d.step("Bans, scans, backups and alerts", "green", "sec", "ct"); d.step("It tests itself, and says what is not right yet", "green", "val", "sec")

# 6 ─ updating
d = new("update", "How WordPress is updated", "the site keeps running")
d.node("cmd", 60, 130, 230, 84, "update.sh wp", "one command"); d.node("scan", 360, 130, 240, 84, "Scan the new image", "no result: no update"); d.node("cand", 670, 130, 260, 84, "Start it beside", "not reachable from outside"); d.node("test", 1000, 130, 230, 84, "Does it work?", "page, PHP, database")
d.node("live", 60, 330, 230, 110, "The live site", "keeps serving visitors", tone="green"); d.node("db", 670, 330, 260, 110, "The database", "read-only, without password", "hashes, orders or messages"); d.node("no", 1000, 330, 230, 84, "Removed", "the site was never touched", tone="red")
d.node("sw", 60, 530, 230, 84, "Switch", "the old one is kept"); d.node("chk", 360, 530, 240, 84, "Still healthy?"); d.node("done", 670, 530, 260, 84, "Updated", "the old one is removed", tone="green"); d.node("back", 1000, 530, 230, 84, "Put back", "the old one, unchanged", tone="gold")
d.edge("a", "cmd.r", "scan.l"); d.edge("b", "scan.r", "cand.l"); d.edge("ro", "cand.b", "db.t", "can only read", dy=5); d.edge("c", "cand.r", "test.l"); d.edge("no", "test.b", "no.t", "no", dy=5)
d.e["yes"] = ([(1230, 172), (1254, 172), (1254, 486), (175, 486), (175, 530)], "yes", False, .62, 5); d.edge("sw", "live.b", "sw.t"); d.edge("e", "sw.r", "chk.l"); d.edge("f", "chk.r", "done.l", "yes"); d.e["rb"] = ([(480, 614), (480, 640), (1115, 640), (1115, 614)], "no", False, .5, 5)
d.step("The new image is scanned; a scan that cannot finish stops the update", "gold", "cmd scan", "a"); d.step("It starts beside the live site, and visitors notice nothing", "blue", "cand live", "b"); d.step("It can read the site's content, change nothing, and see no passwords", "green", "cand db", "ro"); d.step("If it does not work, it is removed and the site was never touched", "red", "test no", "c no", True); d.step("If it does, they change places", "green", "test sw", "yes"); d.step("Something wrong after all? The old one goes back by itself", "gold", "chk back", "e rb"); d.step("Healthy: the old one is removed", "green", "chk done", "f")

# 7 ─ bringing a site in
d = new("import", "How a site is brought in", "hostile until looked at")
d.node("src", 40, 130, 220, 92, "The old site", "a backup, or pulled", "from the live site"); d.node("idx", 330, 130, 240, 92, "Read the list only", "nothing is unpacked", "until its paths are safe"); d.node("st", 640, 130, 250, 92, "Unpack aside", "not on the website,", "and nothing can run"); d.node("sf", 960, 130, 270, 92, "Scan the files", "malware, disguised files,", "changed WordPress files")
d.node("ref", 330, 300, 240, 74, "Refused", "paths that climb out", tone="red"); d.node("sd", 960, 290, 270, 92, "Scan the database", "before it is loaded: code,", "spam, planted accounts"); d.node("you", 640, 290, 250, 92, "The verdict", "in plain words. You type", "IMPORT, or you stop", tone="gold")
d.node("ev", 960, 450, 270, 74, "Kept as evidence", "CRITICAL is never brought in", tone="red"); d.node("bk", 640, 450, 250, 74, "Back up what is here", "no backup, no import"); d.node("im", 330, 450, 240, 74, "Bring it in", "addresses rewritten"); d.node("rh", 40, 450, 220, 92, "Lock it again", "new keys: everyone", "signs in again"); d.node("v", 40, 590, 220, 60, "Checked again", tone="green")
d.edge("a", "src.r", "idx.l"); d.edge("r", "idx.b", "ref.t", dash=True); d.edge("b", "idx.r", "st.l"); d.edge("c", "st.r", "sf.l"); d.edge("e", "sf.b", "sd.t"); d.edge("f", "sd.l", "you.r"); d.edge("q", "sd.b", "ev.t", dash=True); d.edge("g", "you.b", "bk.t"); d.edge("h", "bk.l", "im.r"); d.edge("i", "im.l", "rh.r", tb=.4); d.edge("j", "rh.b", "v.t")
d.step("Its list of files is read first; a dangerous path ends it there", "red", "src idx ref", "a r", True); d.step("It is unpacked away from the website, where nothing can run", "amber", "idx st", "b"); d.step("Files and database are both scanned before either is used", "amber", "sf sd", "c e"); d.step("What is certainly malware is kept out, and kept as evidence", "red", "sd ev", "q", True); d.step("You read the verdict and decide", "gold", "you", "f"); d.step("What is there now is backed up, then the site comes in", "green", "bk im", "g h"); d.step("Every protection goes back on, and it is all checked again", "green", "rh v", "i j")

# 8 ─ what is checked, and how often
d = new("watching", "What is watched, and how often", "quiet when all is well")
d.group(36, 112, 850, 516, "THE VM")
for k, x, y, t, *l in [("site", 60, 160, "The site answers", "every 5 minutes"), ("adm", 340, 160, "New administrators", "every hour"), ("mal", 620, 160, "Malware, changed files", "daily; signatures weekly"), ("vul", 60, 280, "Plugins, WordPress, PHP", "known flaws, daily"), ("host", 340, 280, "Alpine and its kernel", "updated and checked nightly"), ("pod", 620, 280, "Podman, the images", "known flaws, daily"),
                       ("lnk", 60, 400, "Links, search engines", "daily; spam weekly"), ("bk", 340, 400, "A backup restores", "really restored, weekly"), ("int", 620, 400, "WASP's own tools", "against the signed list")]: d.node(k, x, y, 246, 84, t, *l)
d.node("ntf", 340, 530, 246, 74, "One mailer", "works with the site down"); d.node("you", 980, 300, 250, 92, "Your inbox", "what is new, once.", "And every Monday, regardless", tone="green"); d.node("hb", 980, 500, 250, 92, "Someone else's server", "notices when the VM", "goes quiet"); d.node("hive", 980, 130, 250, 84, "WASP Hive", "optional: all sites, one page")
for k, s_, t_ in (("site", .2, .1), ("lnk", .5, .2), ("bk", .5, .5), ("int", .5, .8)):
    if k != "site": d.edge(k, k + ".b", "ntf.t", tb=t_)
d.e["top"] = ([(183, 244), (183, 262), (606, 262), (606, 567), (586, 567)], "", False, .5, 0); d.e["mid"] = ([(463, 364), (463, 382), (606, 382), (606, 567), (586, 567)], "", False, .5, 0); d.e["mal"] = ([(743, 244), (743, 262), (606, 262), (606, 567), (586, 567)], "", False, .5, 0)
d.e["mail"] = ([(586, 590), (930, 590), (930, 346), (980, 346)], "", False, .5, 0); d.e["beat"] = ([(586, 590), (930, 590), (930, 546), (980, 546)], "", False, .5, 0); d.e["hv"] = ([(866, 202), (980, 202)], "", True, .5, 0)
d.step("Is it up? Did somebody become an administrator?", "amber", "site adm ntf", "top"); d.step("Planted files, changed files, malware", "red", "mal ntf", "mal"); d.step("Known flaws, from the plugins down to the kernel and Podman", "gold", "vul host pod ntf", "mid"); d.step("The backup is restored, not assumed", "green", "bk ntf", "bk"); d.step("You hear what is new, once, and a report every Monday", "green", "ntf you", "mail"); d.step("If the VM itself dies, someone outside notices", "blue", "ntf hb", "beat")

# 9 ─ many sites
d = new("hive", "Many sites on one page", "WASP Hive looks and cannot touch")
for i in range(3): d.node(f"v{i}", 50, 140 + i * 156, 270, 112, f"Site {i + 1}", "sends what its own checks", "already found", "`every 15 minutes`")
d.group(520, 120, 420, 490, "THE HIVE", "its own small VM"); d.node("web", 550, 190, 360, 92, "Receives and shows", "a report can only replace", "that one site's report"); d.node("db", 550, 330, 360, 92, "Reports, users, history", "tokens kept as hashes"); d.node("cmp", 550, 470, 360, 92, "Compared with", "what every site should have")
d.node("you", 1010, 190, 220, 92, "Your team", "password and", "two-factor"); d.node("st", 1010, 450, 220, 92, "Silent for 45 min", "shown as stale,", "whatever it last said", tone="gold")
for i in range(3): d.edge(f"r{i}", f"v{i}.r", "web.l", "" if i != 1 else "reports, one way", tb=.25 + i * .25, mid=480 - i * 26, at=.2 if i == 1 else .5, dy=-8)
d.edge("s", "web.b", "db.t"); d.edge("c", "cmp.t", "db.b"); d.edge("u", "you.l", "web.r"); d.edge("z", "db.r", "st.l", dash=True); d.e["no"] = ([(550, 262), (500, 262), (500, 630), (185, 630), (185, 564)], "no way back", True, .6, 5)
d.step("Each site sends its own report, over a connection it opens", "amber", "v0 v1 v2 web", "r0 r1 r2"); d.step("The Hive keeps them, and compares each with what it should be", "blue", "web db cmp", "s c"); d.step("Your team sees every site on one page", "green", "you web", "u"); d.step("A site that goes quiet is shown as stale, not as healthy", "gold", "db st", "z"); d.step("It holds no key to any site: break in, and you have only a list", "red", "web", "no", True)

# 10 ─ an ordinary server beside WASP
d = new("compare", "The same attack, twice", "an ordinary server, and WASP")
d.group(36, 100, 594, 556, "AN ORDINARY WORDPRESS SERVER", "web server, PHP and database on default settings", "red"); d.group(650, 100, 594, 556, "WASP", "one VM for one site", "green")
for p, x, t in (("a", 36, (("The sign-in page", "open, no limit on guesses"), ("WordPress, plugins", "can write to its own code"), ("Anywhere", "nothing in the way"), ("Updates", "onto the live site"), ("Other sites", "same server"), ("Backups", "often the same disk, and never tried"))),
                ("b", 650, (("The sign-in page", "lockouts, bans, two-factor"), ("WordPress, plugins", "nothing installed from wp-admin"), ("Only its list", "through Squid"), ("Updates", "tried beside it"), ("Other sites", "their own VMs"), ("Backups", "restored each week to prove it")))):
    d.node(p + "net", x + 20, 164, 176, 74, "Internet", "visitors, robots"); d.node(p + "in", x + 256, 164, 318, 74, *t[0]); d.node(p + "wp", x + 256, 296, 318, 84, *t[1])
    d.node(p + "out", x + 20, 296, 176, 74, *t[2], tone="red" if p == "a" else None); d.node(p + "up", x + 20, 438, 176, 74, *t[3]); d.node(p + "db", x + 256, 438, 146, 74, "Database", "this site's data"); d.node(p + "oth", x + 422, 438, 152, 74, *t[4]); d.node(p + "bk", x + 256, 562, 318, 74, *t[5])
    d.edge(p + "1", p + "net.r", p + "in.l"); d.edge(p + "2", p + "in.b", p + "wp.t"); d.edge(p + "3", p + "wp.l", p + "out.r", ta=.44); d.edge(p + "4", p + "up.r", p + "wp.l", tb=.82, mid=x + 226, ta=.4); d.edge(p + "5", p + "wp.b", p + "db.t", ta=73 / 318); d.edge(p + "6", p + "wp.b", p + "oth.t", ta=242 / 318, dash=p == "b"); d.edge(p + "7", p + "db.b", p + "bk.t", tb=73 / 318)
d.both(("Passwords can be guessed all day", "red", "anet ain", "a1", False), ("Guessing is cut off, and admins need a second factor", "green", "bnet bin", "b1", False))
d.both(("A bad plugin can rewrite the site", "red", "awp", "a2", False), ("It can do harm here, and cannot install more from wp-admin", "gold", "bwp", "b2", False))
d.both(("It sends your data wherever it likes", "red", "awp aout", "a3", False), ("It reaches only the addresses on the list", "green", "bwp bout", "b3", False))
d.both(("Then it tries the other sites on the server", "red", "awp aoth", "a5 a6", False), ("It has this site's data. The others are out of reach", "gold", "bwp bdb", "b5 b6", True))
d.both(("An update meets your visitors first", "red", "aup awp", "a4", False), ("An update has to work beside the site first", "green", "bup bwp", "b4", False))
d.both(("Nobody knows if the backup works until it is needed", "red", "adb abk", "a7", False), ("The backup is restored every week, to be sure", "green", "bdb bbk", "b7", False))

def block(dg, md):
    rel = "../" * (len(md.relative_to(ROOT).parts) - 1) + f"docs/diagrams/{dg.name}.svg"
    if md.parent == ROOT / "docs": rel = f"diagrams/{dg.name}.svg"
    alt = html.escape(dg.title + ". " + " ".join(c[0] + "." for c in dg.st), quote=True)
    steps = "\n".join(f"{i + 1}. {c[0]}." for i, c in enumerate(dg.st))
    return f'<!-- diagram:{dg.name} -->\n<img src="{rel}" alt="{alt}" width="100%">\n\n<details><summary>The same in words</summary>\n\n{steps}\n\n</details>\n<!-- /diagram -->'

def main():
    check = "--check" in sys.argv; bad = []; OUT.mkdir(exist_ok=True); names = {x.name: x for x in ALL}
    def put(p, s):
        if not p.exists() or p.read_text() != s:
            bad.append(str(p.relative_to(ROOT)))
            if not check: p.write_text(s)
    for x in ALL: put(OUT / f"{x.name}.svg", draw(x))
    for old in OUT.glob("*.svg"):
        if old.stem not in names: bad.append(f"{old.name}: no diagram of that name")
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
if __name__ == "__main__": sys.exit(main())
