#!/usr/bin/env python3
"""A curl that follows redirects says that it stays on https (10.85).

`curl -L https://...` follows a redirect to http:// without a word. Whoever is on
the way then reads or swaps the file. Every curl in what WASP ships that follows
redirects needs --proto '=https' (curl applies it to redirects too) or --proto-redir.

Left out: wp-links.sh, which asks where a client's own links lead, http included,
and keeps nothing it receives.
"""
import glob, re, sys

EXEMPT = {"payload/bin/wp-links.sh"}
CURL = re.compile(r"(?<![\w./-])curl\s+(.*)")
FOLLOW = re.compile(r"(?:^|\s)(?:-[a-zA-Z]*L[a-zA-Z]*|--location)(?=\s|$)")


def problems(name, text):
    out, text = [], text.replace("\\\n", "  ")
    for n, line in enumerate(text.split("\n"), 1):
        if line.lstrip().startswith("#"):
            continue
        for m in CURL.finditer(line):
            if FOLLOW.search(m[1]) and "--proto-redir" not in m[1] and "--proto '=https'" not in m[1]:
                out.append("%s: %s" % (name, line.strip()[:110]))
    return out


# The check finds what it is for, and nothing else.
assert problems("x", "  curl -fsSL https://a -o b") and problems("x", "x=$(curl --location \\\n https://a)")
assert not problems("x", "curl -fsS https://a") and not problems("x", "# curl -L https://a")
assert not problems("x", "curl -fsSL --proto-redir '=https' https://a")

bad = []
for f in ["install.sh"] + sorted(glob.glob("lib/**/*.sh", recursive=True) + glob.glob("payload/**/*.sh", recursive=True)):
    if f not in EXEMPT:
        bad += problems(f, open(f, encoding="utf-8", errors="replace").read())
if bad:
    print("FOUND %d download(s) that a redirect can take to plain http (add --proto-redir '=https'):" % len(bad))
    print("\n".join("  " + b for b in bad)); sys.exit(1)
print("https redirects check: CLEAN")
