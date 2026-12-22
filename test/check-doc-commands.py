#!/usr/bin/env python3
"""Every WASP command in the documentation exists (10.59).

A manual whose commands do not work is worse than none: it is read by someone who
is already in trouble. For each `tool.sh subcommand` (or its short name) in the
guides, this checks that the tool ships and that its text accepts the subcommand,
and that each option named after it appears in the tool. CHANGELOG.md and
docs/history/ are history and are left alone.
"""
import glob
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
BIN = os.path.join(ROOT, "payload", "bin")
tools = {}
for p in glob.glob(BIN + "/*.sh"):
    name = os.path.basename(p)
    body = open(p, encoding="utf-8").read()
    tools[name] = body
    tools[name[:-3]] = body
PLACE = re.compile(r"^[<\[{$\"'(|/~.0-9A-Z…]|[<>=:@/\\…]|\.\.\.$")


def accepts(body, sub):
    if re.search(rf"(^|[\s|(\"']){re.escape(sub)}(\"?\)|\|[\w*|\" -]*\))", body, re.M):
        return True
    return bool(re.search(rf"=\s*\"?{re.escape(sub)}\"?\s*(\]|&&|;)", body))


def commands(text):
    for block in re.findall(r"```(?:sh|bash|console|text)?\n(.*?)```", text, re.S):
        for line in block.split("\n"):
            yield re.sub(r"\$\(.*", "", re.sub(r"\s+#.*", "", line))
    for span in re.findall(r"`([^`\n]+)`", re.sub(r"```.*?```", "", text, flags=re.S)):
        yield span


docs = [p for p in glob.glob(ROOT + "/*.md") + glob.glob(ROOT + "/docs/**/*.md", recursive=True)
        if not re.search(r"CHANGELOG|/history/|RELEASE-10|STACK-DESIGN|design-notes", p)]
bad = []
seen = 0
for p in sorted(docs):
    for cmd in commands(open(p, encoding="utf-8").read()):
        words = cmd.strip().split()
        while words and (words[0] in ("doas", "sudo", "$", "#", "sh", "env") or "=" in words[0]):
            words = words[1:]
        if not words:
            continue
        name = os.path.basename(words[0])
        looks = re.fullmatch(r"(wasp|wp|update|validate-wordpress|mariadb-health-check)[a-z-]*\.sh", name)
        if name not in tools:
            if looks and not re.search(r"topology|publish|sign-release", name) and not glob.glob(f"{ROOT}/**/{name}", recursive=True):
                bad.append((p, cmd, "no such tool"))
            continue
        if name in ("update",) or (not name.endswith(".sh") and len(words) == 1) or name.startswith("wasp-wp") and not name.startswith("wasp-wp-run"):
            continue
        seen += 1
        rest = []
        for w in words[1:]:
            if w in ("&&", "||", "|", ";", ">", "—", "-", "->", "→"):
                break
            rest.append(w.rstrip(",;"))
        for i, w in enumerate(rest):
            if w.startswith("--"):
                if w.split("=")[0] not in tools[name]:
                    bad.append((p, cmd, f"no option {w}"))
            elif i == 0 and not PLACE.search(w) and "health-check" not in name:
                for alt in w.split("|"):
                    if alt and not accepts(tools[name], alt):
                        bad.append((p, cmd, f"no subcommand {alt}"))
for p, cmd, why in bad:
    print(f"  FAIL {os.path.relpath(p, ROOT)}: {cmd[:110]}   ({why})")
print(f"  {len(docs)} documents, {seen} commands checked, {len(bad)} wrong")
sys.exit(1 if bad or seen < 100 else 0)
