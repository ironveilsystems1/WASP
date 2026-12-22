#!/usr/bin/env python3
"""Every file and function AGENTS.md names exists (10.58).

An audit guide that points at files that have moved sends its reader to guess.
"""
import glob
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
text = open(os.path.join(ROOT, "AGENTS.md"), encoding="utf-8").read()
inline = re.sub(r"```.*?```", "", text, flags=re.S)
bad = []
seen = 0
for name in sorted(set(re.findall(r"`([^`\n]+)`", inline))):
    if re.fullmatch(r"[\w.*/-]+", name) and ("/" in name or re.search(r"\.(md|sh|php|py|yml|sha256)$", name)):
        if re.fullmatch(r"(lib|payload/\w[\w-]*)/\d\d", name):
            name += "-*"
        seen += 1
        if not glob.glob(os.path.join(ROOT, name)):
            bad.append(name)
upd = open(os.path.join(ROOT, "payload/bin/update.sh"), encoding="utf-8").read()
for fn in ("scan_image", "_cand_views", "do_wp_update"):
    seen += 1
    if f"`{fn}`" not in inline or not re.search(rf"^{fn}\(\) \{{", upd, re.M):
        bad.append(fn)
for b in bad:
    print(f"  FAIL AGENTS.md names {b}, which is not there")
print(f"  AGENTS.md: {seen} names checked, {len(bad)} missing")
sys.exit(1 if bad or seen < 20 else 0)
