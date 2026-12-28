#!/usr/bin/env bash
# test-attack-map.sh — the attack map in the terminal (10.78)
#
# What an attacker wrote never reaches the terminal as anything but text; wrong
# options are refused; an empty, a broken and no answer are each told as they are.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
echo ""; echo "Attack map (10.78)"
command -v jq >/dev/null 2>&1 || { echo "  [SKIP] jq is not here"; exit 0; }
python3 - "$T/a.json" <<'P'
import json, sys
def a(t, ip, cn, lat, lon, what, site, ban=True, scope="Ip", name="Example Net", origin="crowdsec"):
    return {"created_at": t, "scenario": what, "decisions": [{"origin": origin}] if ban else None,
            "source": {"scope": scope, "value": ip, "cn": cn, "latitude": lat, "longitude": lon, "as_name": name},
            "events": [{"meta": [{"key": "target_fqdn", "value": site}]}] if site else []}
r = [a("2026-01-02T03:%02d:00Z" % i, "203.0.113.%d" % i, "NL", 52.4, 4.9, "crowdsecurity/http-probing", "www.example.com") for i in range(12)]
r.append(a("2026-01-02T04:00:00Z", "198.51.100.7", "BR\x1b[2J", -23.5, -46.6, "evil/\x1b]0;owned\x07name", "shop.example.net\x1b[31m\nX", ban=False))
r.append(a("2026-01-02T04:01:00Z", "2001:db8:85a3::8a2e:370:7334", None, None, None, "crowdsecurity/ssh-bf", "", ban=False))
r.append(a("2026-01-02T04:02:00Z", "", "", 1, 1, "update : +15000/-0 IPs", "", scope="crowdsecurity/community-blocklist", origin="CAPI"))
json.dump(r, open(sys.argv[1], "w"))
P
echo null > "$T/null.json"; echo '{"message":"no"}' > "$T/obj.json"; echo 'level=fatal msg="x"' > "$T/bad.json"
_suite() { L=$1; SH=$2; PP=$3
  m() { env PATH="$PP" "$SH" "$REPO/payload/bin/wasp-attack-map.sh" "$@" 2>&1 < /dev/null; }
  o=$(m --file "$T/a.json"); rc=$?
  [ $rc = 0 ] && printf '%s\n' "$o" | grep -q '14 attacks from 14 addresses, 12 led to a ban  (1 without a place on the map)' && _p "$L: counts attacks, addresses and bans; a blocklist update is not an attack" || _f "$L: counts" "$o"
  printf '%s\n' "$o" | grep -qE '^  NL +12 +http-probing +12 +12  example.com$' && _p "$L: countries, kinds and sites, the most first; www is the same site" || _f "$L: lists" "$o"
  printf '%s\n' "$o" | LC_ALL=C grep -q "$(printf '[\001-\010\013-\037]')" && _f "$L: a control character got through" || _p "$L: escape codes in what an attacker wrote are taken out"
  # Amsterdam: row 4 or 5 of 20, column 38 of 74; the braille takes 3 bytes, so count characters.
  printf '%s\n' "$o" | python3 -c '
import sys
r=[l.rstrip("\n")[2:] for l in sys.stdin][3:23]
f=[(i+1,l.index("O")+1) for i,l in enumerate(r) if "O" in l]
s=[(i+1,l.index("o")+1) for i,l in enumerate(r) if "o" in l]
sys.exit(0 if len(f)==1 and f[0][0] in (4,5) and f[0][1]==39 and len(s)==1 and s[0][0]>14 and s[0][1]<30 else str((f,s)))' && _p "$L: the marks are where the addresses are" || _f "$L: marks" "$o"
  printf '%s\n' "$o" | grep -qE '2001:db8:85a3::8a2e:370:7334  ssh-bf +-$' && _p "$L: a long address is shown whole" || _f "$L: long address" "$o"
  m --file "$T/a.json" --ascii | LC_ALL=C grep -q '[^ -~]' && _f "$L: --ascii printed something else" || _p "$L: --ascii is plain text"
  o=$(m --file "$T/a.json" --site WWW.Example.com); printf '%s\n' "$o" | grep -q '^  12 attacks' && printf '%s\n' "$o" | grep -q 'Attacks on WWW.Example.com' && _p "$L: --site shows one site" || _f "$L: --site" "$o"
  m --file "$T/null.json" | grep -q 'No attacks in this time' && _p "$L: none is told as none" || _f "$L: none"
  o=$(m --file "$T/bad.json"); rc=$?; [ $rc != 0 ] && printf '%s' "$o" | grep -q 'not JSON' && _p "$L: an answer that is no answer is an error, not 'no attacks'" || _f "$L: bad answer" "$rc $o"
  o=$(m --file "$T/obj.json"); rc=$?; [ $rc != 0 ] && _p "$L: ...and so is a message instead of a list" || _f "$L: a message instead of a list" "$rc $o"
  _n=0; for b in "--since 5" "--since 1x" "--since 1;id" "--since 1h2d" "--since d" "--live x" "--site" "--file" "--nope" "--live --file -"; do
    # shellcheck disable=SC2086
    m $b >/dev/null; [ $? = 2 ] || { _n=1; _f "$L: accepted: $b"; }; done; [ $_n = 0 ] && _p "$L: ten wrong options are refused"
  o=$(WASP_MAP_ONCE=1 m --live 10 --file "$T/a.json"); printf '%s\n' "$o" | grep -q 'live, every 10 s' && _p "$L: --live draws" || _f "$L: --live" "$o"
  o=$(WASP_MAP_ONCE=1 m --live 10 --file "$T/bad.json"); printf '%s\n' "$o" | grep -q 'did not answer' && _p "$L: --live says when CrowdSec does not answer, and goes on" || _f "$L: --live, no answer" "$o"
  o=$(WASP_MAP_COLOR=1 m --file "$T/a.json"); printf '%s\n' "$o" | grep -q "$(printf '\033')\\[1;33mO" && ! printf '%s\n' "$o" | grep -q "$(printf '\033')\\[2J" && _p "$L: colours are the tool's own" || _f "$L: colours"
}
_suite host sh "$PATH"
if [ -n "$BB" ]; then mkdir "$T/bb"; for a in $("$BB" --list); do ln -s "$BB" "$T/bb/$a"; done; ln -s "$(command -v jq)" "$T/bb/jq"; _suite BusyBox "$T/bb/sh" "$T/bb"; else echo "  [SKIP] BusyBox is not here"; fi
echo ""; echo "  $PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
