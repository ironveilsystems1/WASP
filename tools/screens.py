#!/usr/bin/env python3
"""screens.py: the menu's screens as SVG, taken from the menu itself.

    python3 tools/screens.py            write docs/assets/screens/*.svg
    python3 tools/screens.py --check    fail if they differ from the menu

GitHub cannot colour text and a screenshot goes out of date. These are the real
payload/bin/wasp-menu.sh, run in a terminal with stand-in tools and an invented site.
"""
import html, os, pathlib, pty, re, select, shutil, struct, subprocess, sys, tempfile, termios, fcntl, time
R = pathlib.Path(__file__).resolve().parent.parent; OUT = R / "docs/assets/screens"
W, H = 78, 64
COL = {"31": "#ff7b72", "32": "#7ee787", "33": "#f2cc60", "36": "#79c0ff"}
# name: (what is wrong with the site, the keys pressed)
SHOTS = {
    "home": ("", []), "home-trouble": ("backup disk", []), "check": ("", ["1"]), "people": ("", ["2"]), "backups": ("", ["3"]),
    "update": ("", ["4"]), "wrong": ("", ["5"]), "safe": ("", ["6"]), "connections": ("", ["8"]),
    "find": ("", ["f", "password"]), "result": ("", ["1", "1"]), "asks": ("", ["4", "4"]), "map": ("", []),
}
STUB = {
    "validate-wordpress.sh": 'case "$1" in --check) echo "WASP OK: the site answers and its database is connected";; esac',
    "update.sh": "echo updated",
}
def shoot(name, trouble, keys, t):
    b = t / "bin"; b.mkdir(); p = t / "path"; p.mkdir()
    for f in (R / "payload/bin").glob("*.sh"):
        (b / f.name).write_text("#!/bin/sh\n" + STUB.get(f.name, ":") + "\n"); (b / f.name).chmod(0o755)
    def cmd(n, body): (p / n).write_text("#!/bin/sh\n" + body + "\n"); (p / n).chmod(0o755)
    cmd("curl", "printf 200"); cmd("nft", "exit 0"); cmd("podman", "exit 1"); cmd("timeout", 'shift; exec "$@"'); cmd("clear", r"printf '\033[2J\033[H'")
    cmd("df", f'printf "h\\nd 1 1 1 {91 if "disk" in trouble else 34}%% /\\n"')
    (t / "db").mkdir(); g = t / "db/a.gz"; g.write_text("x"); old = time.time() - (4 * 86400 if "backup" in trouble else 7 * 3600); os.utime(g, (old, old))
    (t / "vars").write_text("WP_DOMAIN='www.example.com'\nWASP_VERSION='" + re.search(r'^WASP_RELEASE="([^"]+)"', (R / "install.sh").read_text(), re.M)[1] + "'\n")
    (t / "smtp").write_text("host = mail\n"); (t / "alerts").write_text("to = a@example.com\n"); (t / "none").write_text("")
    s = (R / "payload/bin/wasp-menu.sh").read_text()
    s = re.sub(r'^if \[ "\$\(id -u\)" -ne 0 \]; then\n.*?^fi\n', "", s, count=1, flags=re.S | re.M).replace("BIN=/usr/local/bin", f"BIN={b}", 1)
    m = t / "wasp-menu.sh"; m.write_text(s)
    env = {"PATH": f"{p}:{os.environ['PATH']}", "TERM": "xterm", "LANG": "C.UTF-8", "WASP_VARS": str(t / "vars"), "WASP_DB_BACKUPS": str(t / "db"), "WASP_BLOCKERS": str(t / "none"),
           "WASP_CS_TOPOLOGY": str(t / "none"), "WASP_SMTP": str(t / "smtp"), "WASP_ALERTS": str(t / "alerts"), "WASP_VULN_CONF": str(t / "none"), "WASP_OFFSITE": str(t / "none"), "WASP_GUIDED_STATE": str(t / "guided")}
    pid, fd = pty.fork()
    if pid == 0: os.execvpe("sh", ["sh", str(m)], env)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", H, W, 0, 0)); out = b""
    def drain():
        nonlocal out; last = time.time(); end = last + 12
        while time.time() < end and time.time() - last < .7:
            if select.select([fd], [], [], .05)[0]:
                try: c = os.read(fd, 65536)
                except OSError: return
                out += c; last = time.time()
    drain()
    for k in keys: os.write(fd, (k + "\n").encode()); drain()
    os.kill(pid, 9); os.waitpid(pid, 0); os.close(fd)
    return out.decode("utf-8", "replace").replace("\r", "").replace(str(b) + "/", "").split("\033[2J\033[H")[-1]
def attack_map(t):
    """The map, from invented attacks (documentation addresses, example names)."""
    import json, random
    r = random.Random(10); rows = []
    P = [("US", 39, -98, 300), ("NL", 52, 5, 260), ("CN", 34, 110, 200), ("SG", 1.3, 104, 130), ("BR", -20, -47, 110), ("DE", 51, 10, 90), ("IN", 21, 78, 60), ("RU", 56, 40, 50), ("ZA", -29, 25, 9), ("AU", -33, 149, 7), ("JP", 36, 138, 45), ("NG", 8, 6, 6)]
    W = ["http-probing"] * 5 + ["vpatch-env-access"] * 4 + ["vpatch-git-config"] * 3 + ["http-bad-user-agent"] * 2 + ["http-sensitive-files", "http-bf-wordpress_bf"]
    for cn, la, lo, n in P:
        w = 9 if n > 100 else 5
        for _ in range(n):
            m = r.randrange(1440)
            rows.append({"created_at": f"2026-01-01T{m // 60:02d}:{m % 60:02d}:{r.randrange(60):02d}Z", "scenario": "crowdsecurity/" + r.choice(W), "decisions": [{"origin": "crowdsec"}] if r.random() < .4 else [],
                         "source": {"scope": "Ip", "value": r.choice(("192.0.2.", "198.51.100.", "203.0.113.")) + str(r.randrange(1, 255)), "cn": cn, "latitude": la + r.uniform(-w, w) * .4, "longitude": lo + r.uniform(-w, w)},
                         "events": [{"meta": [{"key": "target_fqdn", "value": r.choice(("example.com", "example.com", "shop.example.net", "example.org"))}]}]})
    (t / "a.json").write_text(json.dumps(rows))
    o = subprocess.run(["sh", str(R / "payload/bin/wasp-attack-map.sh"), "--file", str(t / "a.json")], env={**os.environ, "WASP_MAP_COLOR": "1"}, capture_output=True, text=True, check=True).stdout
    return re.sub(r"\d\d:\d\d:\d\d UTC", "12:00:00 UTC", o, count=1)
def svg(txt):
    cw, lh, x0, y0 = 8.4, 19, 18, 50; rows = txt.rstrip().split("\n")
    while rows and not re.sub(r"\033\[[0-9;]*m", "", rows[0]).strip(): rows.pop(0)
    o = []; st = {"b": 0, "d": 0, "c": None}; wide = 60; dots = ""
    for r, line in enumerate(rows):
        c = 0
        for part in re.split(r"(\033\[[0-9;]*m)", line):
            if part.startswith("\033["):
                for a in part[2:-1].split(";"):
                    if a in ("0", ""): st = {"b": 0, "d": 0, "c": None}
                    elif a == "1": st["b"] = 1
                    elif a == "2": st["d"] = 1
                    elif a in COL: st["c"] = COL[a]
                continue
            # Braille is drawn as dots: not every font has it.
            for i, ch in enumerate(part):
                if "\u2800" <= ch <= "\u28ff":
                    for b, (dx, dy) in enumerate(((0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2), (0, 3), (1, 3))):
                        if (ord(ch) - 0x2800) >> b & 1: dots += f"M{x0 + (c + i) * cw + 2 + dx * 4.2:.1f} {y0 + r * lh - 12 + dy * 4.75:.1f}h0"
            for m in re.finditer(r"\S+(?: \S+)*", re.sub("[\u2800-\u28ff]", " ", part)):
                w = m[0]; f = st["c"] or ("#8b949e" if st["d"] else "#f0f3f6" if st["b"] else "#d5dae0")
                o.append(f'<text x="{x0 + (c + m.start()) * cw:.1f}" y="{y0 + r * lh}" textLength="{len(w) * cw:.1f}" fill="{f}"{" font-weight=" + chr(34) + "700" + chr(34) if st["b"] else ""}>{html.escape(w)}</text>')
            c += len(part)
        wide = max(wide, c)
    w = int(2 * x0 + wide * cw); h = y0 + len(rows) * lh + 4
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}" font-family="ui-monospace,SFMono-Regular,Menlo,Consolas,DejaVu Sans Mono,monospace" font-size="14">'
            f'<rect width="{w}" height="{h}" rx="9" fill="#14171b"/><path d="M0 9a9 9 0 0 1 9-9h{w - 18}a9 9 0 0 1 9 9v19H0z" fill="#23272d"/>'
            '<circle cx="18" cy="14" r="5" fill="#ff7b72"/><circle cx="35" cy="14" r="5" fill="#f2cc60"/><circle cx="52" cy="14" r="5" fill="#7ee787"/>' + "".join(o) + (f'<path d="{dots}" stroke="#5b6570" stroke-width="2.2" stroke-linecap="round"/>' if dots else "") + "</svg>\n")
if __name__ == "__main__":
    bad = []; OUT.mkdir(parents=True, exist_ok=True)
    for n, (tr, keys) in SHOTS.items():
        t = pathlib.Path(tempfile.mkdtemp())
        try: s = svg(attack_map(t) if n == "map" else shoot(n, tr, keys, t))
        finally: shutil.rmtree(t)
        f = OUT / f"{n}.svg"
        if "--check" in sys.argv:
            if not f.exists() or f.read_text() != s: bad.append(n)
        else: f.write_text(s)
    if bad: sys.exit("screens differ from the menu: " + ", ".join(bad) + "   (python3 tools/screens.py)")
    print(f"screens: {len(SHOTS)} " + ("match the menu" if "--check" in sys.argv else "written"))
