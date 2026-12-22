#!/usr/bin/env python3
"""A file's opening comment is 60 lines or fewer (10.58).

Openings had grown to 125 lines of story before the first line of code. The
story goes to docs/design-notes.md; the file keeps what someone changing it
needs. Vendored code is left as its authors wrote it.
"""
import os
import re
import sys

LIMIT = 60
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
bad = 0
seen = 0
for top in ("install.sh", "lib", "payload", "test"):
    p = os.path.join(ROOT, top)
    files = [p] if os.path.isfile(p) else [os.path.join(d, f) for d, _, fs in os.walk(p) for f in fs]
    for f in sorted(files):
        if "/vendor/" in f or "__pycache__" in f or not f.endswith((".sh", ".php", ".py")):
            continue
        n = 0
        with open(f, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().split("\n")
        doc = False
        for i, line in enumerate(lines):
            if f.endswith(".py"):
                q = line.count('"""')
                if not (doc or q or line.startswith("#") or not line.strip()):
                    break
                n = i + 1
                if q == 1:
                    doc = not doc
                    if not doc:
                        break
            elif re.match(r"^(#|/\*| \*|//|<\?php|$)", line):
                n = i + 1
            else:
                break
        seen += 1
        if n > LIMIT:
            bad += 1
            print(f"  FAIL {os.path.relpath(f, ROOT)}: {n} lines before the first line of code (limit {LIMIT})")
print(f"  {seen} files, {bad} with an opening comment over {LIMIT} lines")
sys.exit(1 if bad else 0)
