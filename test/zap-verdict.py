#!/usr/bin/env python3
"""zap-verdict.py REPORT ACCEPTED -- what a ZAP passive scan means for a release.

Anything High, and any Medium that is not in ACCEPTED with its reason, fails.
Low and informational ones are listed. A report without a single alert fails too:
ZAP always finds something on a WordPress site, so it looked at nothing."""
import json
import re
import sys


def main(report, accepted):
    known = {}
    with open(accepted, encoding="utf-8") as fh:
        for line in fh:
            if line.strip() and not line.startswith("#"):
                rule = line.split(None, 1)[0]
                rule, _, only = rule.partition("=")
                known[rule] = set(only.split(",")) - {""}
    with open(report, encoding="utf-8") as fh:
        alerts = [a for s in json.load(fh)["site"] for a in s["alerts"]]
    if not alerts:
        print("no alert at all: ZAP did not see the site")
        return 1
    bad, used = 0, set()
    for a in sorted(alerts, key=lambda a: -int(a["riskcode"])):
        ref, risk, where = a.get("alertRef") or a["pluginid"], int(a["riskcode"]), (a.get("instances") or [{}])[0]
        about = set()
        for i in a.get("instances") or []:
            about |= set(re.findall(r"\b[a-z]+-(?:src|action|uri|ancestors)\b", i.get("otherinfo") or "")) - {"default-src"}
        ok = risk < 2 or (risk == 2 and ref in known and (not known[ref] or about <= known[ref]))
        used.add(ref)
        bad += not ok
        print("%-4s %-13s %-9s %s (%s, first %s)%s" % ("ok" if ok else "BAD", a["riskdesc"].split()[0], ref, a.get("alert") or a.get("name"),
              a.get("count", "?"), where.get("uri", "?"), "" if ok else "\n       %s\n       %s" % (", ".join(sorted(about)), (where.get("evidence") or where.get("param") or "")[:300])))
    for rule in known:
        if rule not in used:
            print("note %s is accepted but no longer found: take it out of the list" % rule)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
