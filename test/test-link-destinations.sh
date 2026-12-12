#!/usr/bin/env bash
# =============================================================================
# test-link-destinations.sh — wp-links.sh destinations (10.34)
# =============================================================================
#
# The case: a school site linked to a church; the church let its domain lapse
# and a casino bought it. Nothing on the site changed. This drives the real
# command with the content scanner, DNS and the Hive's verdicts stood in:
#
#   - the scanner runs in the container with --outbound, as for `spam`
#   - Cloudflare's family resolver: adult and malware told apart (1.1.1.2),
#     and ONLY trusted when it blocks its own test name -- a firewall that
#     answers DNS itself must give "not usable", never "clean"
#   - the public resolver: a domain that no longer resolves is flagged, but only
#     when the resolver answers a name that certainly exists
#   - nameservers (10.35): a parking or sale service's (GoDaddy's NameFind,
#     Afternic), or a registrar's "expired" service, is flagged -- the path a
#     registrar's own auction takes, where the registration date never changes
#   - the Hive's verdicts (registry, page) are merged; one it calls "look" is
#     shown and does not make the exit code 1
#   - each finding names the page, the words linked and the fix
#   - a SIEM event for each NEWLY flagged domain, not every day again
#   - --notify mails once a week for the same list (cooldown 168 h), at once
#     for a new domain; link_destinations = off in alerts.ini silences it
#   - `clean --links` vouches for a flagged domain (flagged=) and no other;
#     --flag lets an operator vouch for one they found themselves
#
# Host shell and BusyBox (BUSYBOX=/path/to/busybox). Needs jq.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
TOOL="$REPO/payload/bin/wp-links.sh"

echo ""
echo "wp-links.sh destinations: where links to other sites lead now"
[ "$(id -u)" -eq 0 ] || { _f "must run as root" "the tool re-executes through doas otherwise"; exit 1; }
command -v jq >/dev/null 2>&1 || { _f "jq is required" ""; exit 1; }
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"

_suite() { # label shell PATH
  L=$1; SH=$2; PP=$3
  W="$T/$L"; mkdir -p "$W/bin" "$W/state" "$W/secrets"
  ln -sf "$(command -v jq)" "$W/bin/jq"
  # The scanner's --outbound answer, as test-links.php checks it produces.
  cat > "$W/inventory.json" <<'EOF'
{"site":"school.example","at":1765000000,"domains":[
 {"domain":"stmarys-church.example","url":"https://www.stmarys-church.example/visit","text":"St Mary's Church","where":"page \"Our community\"","id":10,"linked_by":1505908800,"count":2},
 {"domain":"adult.example","url":"https://adult.example/","text":"Photo club","where":"post \"Clubs\"","id":11,"linked_by":0,"count":1},
 {"domain":"bad.example","url":"https://bad.example/x","text":"Download","where":"sidebar widget widget_text","id":0,"linked_by":0,"count":1},
 {"domain":"gone.example","url":"https://gone.example/","text":"Old PTA site","where":"menu item \"PTA\"","id":900,"linked_by":0,"count":1},
 {"domain":"fine.example","url":"https://fine.example/","text":"Library","where":"page \"Links\"","id":12,"linked_by":1700000000,"count":1},
 {"domain":"www.sold.example","url":"https://www.sold.example/","text":"Rotary club","where":"page \"Links\"","id":12,"linked_by":1700000000,"count":1},
 {"domain":"lapsing.example","url":"https://lapsing.example/","text":"Youth football","where":"page \"Links\"","id":12,"linked_by":1700000000,"count":1},
 {"domain":"moved.example","url":"https://moved.example/","text":"Scouts","where":"page \"Links\"","id":12,"linked_by":1700000000,"count":1}]}
EOF
  printf '#!%s\nprintf "%%s\\n" "$*" > "%s/podman.args"; cat > "%s/podman.stdin"; [ "$(cat "%s/prc")" = 0 ] || { echo "no container" >&2; exit 125; }; cat "%s/inventory.json"\n' \
    "$SH" "$W" "$W" "$W" "$W" > "$W/bin/podman"
  # nslookup as BusyBox prints it. dns.tab: "<server> <name> ok|blocked|nx|fail".
  cat > "$W/bin/nslookup" <<EOF
#!$SH
name=\$2; srv=\$3
if [ "\$1" = -type=ns ]; then
  # ns.tab: "<name> <nameserver>..." as BusyBox prints NS answers.
  printf 'Server:\t\t%s\nAddress:\t%s:53\n\nNon-authoritative answer:\n' "\$srv" "\$srv"
  awk -v n="\$name" '\$1 == n { for (i = 2; i <= NF; i++) printf "%s\\tnameserver = %s\\n", n, \$i }' "$W/ns.tab"
  exit 0
fi
[ "\$1" = -type=a ] || { echo "expected -type=a" >&2; exit 9; }
echo "\$srv \$name" >> "$W/dns.log"
r=\$(awk -v s="\$srv" -v n="\$name" '\$1 == s && \$2 == n { print \$3 }' "$W/dns.tab" | tail -1)
printf 'Server:\t\t%s\nAddress:\t%s:53\n\n' "\$srv" "\$srv"
case "\${r:-ok}" in
  ok)      printf 'Non-authoritative answer:\nName:\t%s\nAddress: 198.51.100.4\n\n' "\$name" ;;
  blocked) printf 'Non-authoritative answer:\nName:\t%s\nAddress: 0.0.0.0\n\n' "\$name" ;;
  nx)      printf '** server can'"'"'t find %s: NXDOMAIN\n\n' "\$name"; exit 1 ;;
  fail)    printf ';; connection timed out; no servers could be reached\n'; exit 1 ;;
esac
EOF
  printf '#!%s\nprintf "%%s\\n" "$*" >> "%s/events"\n' "$SH" "$W" > "$W/bin/event"
  printf '#!%s\n{ echo "TAG=$1"; echo "SUBJECT=$2"; echo "COOLDOWN=${NOTIFY_COOLDOWN_HOURS:-}"; echo "TO=${NOTIFY_EMAIL:-}"; cat "$3"; } > "%s/mail"\n' "$SH" "$W" > "$W/bin/notify"
  printf '#!%s\nexit 0\n' "$SH" > "$W/bin/logger"
  chmod +x "$W/bin/"*
  printf '<?php echo 1;\n' > "$W/scanner.php"
  printf 'to = ops@example.com\n' > "$W/secrets/alerts.ini"
  # The Hive's answer to the last report, as wasp-hive-report.sh saves it.
  cat > "$W/state/hive-verdicts.json" <<'EOF'
{"at":1765000500,"enabled":true,"checked":6,"pending":0,"family_filter":"usable",
 "bad":[{"domain":"stmarys-church.example","reasons":["the page looks like gambling: the page title or description says “Online Casino”","registered again on 2026-10-01, after the page linked to it: a new owner"],"title":"Best Online Casino 2026","final_url":"https://stmarys-church.example/"},
        {"domain":"not-linked.example","reasons":["a domain no longer on the site"]}],
 "look":[{"domain":"moved.example","reasons":["now leads to othersite.example; when first checked it led to moved.example"]}]}
EOF
  _good_dns() {
    printf '%s\n' "1.1.1.3 nudity.testcategory.com blocked" "1.1.1.1 cloudflare.com ok" \
      "1.1.1.3 adult.example blocked" "1.1.1.2 adult.example ok" \
      "1.1.1.3 bad.example blocked" "1.1.1.2 bad.example blocked" \
      "1.1.1.1 gone.example nx" "1.1.1.3 gone.example nx" > "$W/dns.tab"
    printf '%s\n' "fine.example NS1.DOMAINCONTROL.EXAMPLE. ns2.domaincontrol.example" "sold.example ns1.namefind.com ns2.namefind.com" \
      "lapsing.example ns1.pendingrenewaldeletion.com" > "$W/ns.tab"; }
  _d() { env PATH="$W/bin:$PP" WASP_CONTENT_SCANNER="$W/scanner.php" WASP_NOTIFY="$W/bin/notify" WASP_EVENT="$W/bin/event" \
           WASP_SECRETS_DIR="$W/secrets" WASP_LINKS_STATE="$W/state" "$SH" "$TOOL" destinations "$@" > "$W/out" 2>&1; _drc=$?
         sed 's/\x1b\[[0-9;]*m//g' "$W/out"; return "$_drc"; }
  echo 0 > "$W/prc"; _good_dns; rm -f "$W/events" "$W/dns.log"

  out=$(_d); rc=$?
  { [ "$rc" = 1 ] && grep -q -- '-- --outbound' "$W/podman.args" && grep -q 'exec -i --user www-data wordpress php' "$W/podman.args" \
    && cmp -s "$W/scanner.php" "$W/podman.stdin"; } \
    && _p "$L: runs the scanner in the container with --outbound; a finding is exit 1" || _f "$L: plumbing" "rc=$rc $(cat "$W/podman.args")"
  printf '%s' "$out" | grep -q 'stmarys-church.example' && printf '%s' "$out" | grep -q 'looks like gambling' \
    && printf '%s' "$out" | grep -q 'registered again on 2026-10-01' \
    && printf '%s' "$out" | grep -q 'linked as “St Mary.s Church” on page "Our community" (ID 10) (on the page since 2017-09-20 or earlier)' \
    && printf '%s' "$out" | grep -q 'the page there now: “Best Online Casino 2026”' \
    && printf '%s' "$out" | grep -q 'fix: doas wp-links.sh clean --links stmarys-church.example' \
    && _p "$L: the church now a casino: the page, the words, since when, why, what is there now, the fix" || _f "$L: church" "$out"
  printf '%s' "$out" | grep -A3 '✗  adult.example' | grep -q 'blocks it as adult content' \
    && printf '%s' "$out" | grep -A4 '✗  bad.example' | grep -q 'malware' \
    && _p "$L: family filter: adult and malware told apart by asking 1.1.1.2" || _f "$L: family" "$out"
  printf '%s' "$out" | grep -A4 '✗  gone.example' | grep -q 'no longer resolves' \
    && _p "$L: a domain that no longer resolves is flagged (whoever gets it next gets the link)" || _f "$L: nx" "$out"
  printf '%s' "$out" | grep -A4 '✗  www.sold.example' | grep -q 'parking or sale service (ns1.namefind.com)' \
    && printf '%s' "$out" | grep -A4 '✗  lapsing.example' | grep -q "expired-domain service (ns1.pendingrenewaldeletion.com)" \
    && ! printf '%s' "$out" | grep -q 'fine.example' \
    && _p "$L: nameservers: a sale service's (asked of the parent for www.) and a registrar's expired service; ordinary DNS is fine" \
    || _f "$L: nameservers" "$out"
  printf '%s' "$out" | grep -q '⚠  moved.example — look at it' && ! printf '%s' "$out" | grep -q 'fine.example' \
    && ! printf '%s' "$out" | grep -q 'not-linked.example' \
    && _p "$L: the Hive's \"look\" is shown; a clean domain, and one no longer linked, are not" || _f "$L: look" "$out"
  [ "$(sort "$W/state/flagged" | tr '\n' ' ')" = "adult.example bad.example gone.example lapsing.example stmarys-church.example www.sold.example " ] \
    && [ "$(stat -c %a "$W/state")" = 700 ] \
    && _p "$L: the flagged list is kept (0700) for clean --links" || _f "$L: flagged file" "$(cat "$W/state/flagged") $(stat -c %a "$W/state")"
  [ "$(grep -c '^links.destination medium' "$W/events")" = 6 ] && grep -q 'domain=stmarys-church.example' "$W/events" \
    && grep 'domain=stmarys-church.example' "$W/events" | grep -q 'where=page "Our community"' \
    && _p "$L: one SIEM event per newly flagged domain, with where it is linked" || _f "$L: events" "$(cat "$W/events" 2>/dev/null)"
  rm -f "$W/events"; _d >/dev/null
  [ ! -s "$W/events" ] && _p "$L: ...and not again the next day for the same domains" || _f "$L: repeat events" "$(cat "$W/events")"

  out=$(_d --json); rc=$?
  { [ "$rc" = 1 ] && printf '%s' "$out" | jq -e '.flagged | length == 7' >/dev/null \
    && printf '%s' "$out" | jq -e '.filter == {"family":"usable","public":"usable"} and .hive.checked == 6 and .domains == 8' >/dev/null \
    && printf '%s' "$out" | jq -e '[.flagged[] | select(.domain == "stmarys-church.example")][0] | .level == "bad" and .id == 10 and .linked_by == 1505908800' >/dev/null; } \
    && _p "$L: --json: the same findings, the filters' state and the Hive's progress" || _f "$L: json" "$out"

  # A firewall answering DNS itself: the canary is not blocked.
  printf '%s\n' "1.1.1.3 nudity.testcategory.com ok" "1.1.1.1 cloudflare.com ok" "1.1.1.3 adult.example blocked" > "$W/dns.tab"
  rm -f "$W/dns.log"; out=$(_d); rc=$?
  printf '%s' "$out" | grep -q 'Family filter not usable' && ! printf '%s' "$out" | grep -q '✗  adult.example' \
    && ! grep -q '^1.1.1.[23] adult.example' "$W/dns.log" \
    && _p "$L: intercepted DNS: the family filter is \"not usable\", not asked, and nothing is called clean by it" || _f "$L: intercept" "$out"
  printf '%s' "$out" | grep -q '✗  stmarys-church.example' && [ "$rc" = 1 ] \
    && _p "$L: ...while the Hive's verdicts still count" || _f "$L: hive without dns" "$out"
  printf '%s\n' "1.1.1.3 nudity.testcategory.com blocked" "1.1.1.1 cloudflare.com nx" "1.1.1.1 gone.example nx" > "$W/dns.tab"
  out=$(_d)
  printf '%s' "$out" | grep -q 'Public DNS (1.1.1.1) not usable' && ! printf '%s' "$out" | grep -q '✗  gone.example' \
    && ! printf '%s' "$out" | grep -q '✗  www.sold.example' \
    && _p "$L: a public resolver that cannot find a real name is not believed about a missing one" || _f "$L: public intercept" "$out"
  printf '%s\n' "1.1.1.3 nudity.testcategory.com fail" "1.1.1.1 cloudflare.com fail" > "$W/dns.tab"
  rm -f "$W/state/hive-verdicts.json"
  out=$(_d); rc=$?
  [ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'not usable' && printf '%s' "$out" | grep -q 'no Hive verdicts' \
    && printf '%s' "$out" | grep -q 'destinations --export' \
    && _p "$L: no DNS and no Hive: says so and how to check from a workstation" || _f "$L: nothing usable" "rc=$rc $out"

  # --notify
  _good_dns; rm -f "$W/mail"
  out=$(_d --notify); rc=$?
  { [ "$rc" = 1 ] && grep -q 'TAG=wp-link-destinations' "$W/mail" && grep -q 'COOLDOWN=168' "$W/mail" && grep -q 'TO=ops@example.com' "$W/mail" \
    && grep -q '^  gone.example' "$W/mail" && grep -q 'no longer resolves' "$W/mail" && grep -q '^  www.sold.example' "$W/mail"; } \
    && _p "$L: --notify mails the list (weekly at most for the same list)" || _f "$L: notify" "$(cat "$W/mail" 2>/dev/null)"
  printf 'to = ops@example.com\nlink_destinations = off\n' > "$W/secrets/alerts.ini"; rm -f "$W/mail"; _d --notify >/dev/null
  [ ! -f "$W/mail" ] && _p "$L: ...not when link_destinations is off" || _f "$L: off" ""
  printf 'to = ops@example.com\n' > "$W/secrets/alerts.ini"
  printf '%s\n' "1.1.1.3 nudity.testcategory.com blocked" "1.1.1.1 cloudflare.com ok" > "$W/dns.tab"; : > "$W/ns.tab"; rm -f "$W/mail"; _d --notify >/dev/null
  [ ! -f "$W/mail" ] && _p "$L: ...nor when nothing is flagged" || _f "$L: mailed clean" "$(cat "$W/mail")"

  # --export, and a scan that cannot run
  out=$(_d --export); rc=$?
  [ "$rc" = 0 ] && printf '%s' "$out" | jq -e '.domains | length == 8' >/dev/null \
    && _p "$L: --export prints the list for linkcheck.py" || _f "$L: export" "$out"
  echo 1 > "$W/prc"; out=$(_d); rc=$?
  [ "$rc" = 2 ] && printf '%s' "$out" | grep -q 'did not run' && _p "$L: a scan that cannot run says so (exit 2), not \"clean\"" || _f "$L: scan fail" "rc=$rc $out"
  echo 0 > "$W/prc"

  # --flag, and clean vouching for flagged domains only
  out=$(_d --flag 'x;rm'); rc=$?
  [ "$rc" = 1 ] && _p "$L: --flag refuses what is not a domain" || _f "$L: bad flag" "$out"
  out=$(_d --flag Supplier.Example); rc=$?
  [ "$rc" = 0 ] && grep -q '^supplier.example	' "$W/state/flagged-by-hand" && grep -q '^links.flagged info' "$W/events" \
    && _p "$L: --flag records an operator's own finding (with a SIEM event)" || _f "$L: flag" "$out"
  cat > "$W/bin/wp-plugins" <<EOF
#!$SH
[ "\$1" = __wp ] || exit 9; shift
if [ "\$1 \$2" = "user list" ]; then echo 1; exit 0; fi
printf '%s\n' "\$@" > "$W/clean.args"; echo PLAN
EOF
  chmod +x "$W/bin/wp-plugins"; mkdir -p "$W/tools"; : > "$W/tools/wasp-content-clean.php"
  printf 'gone.example\nstmarys-church.example\n' > "$W/state/flagged"
  env PATH="$W/bin:$PP" WASP_WP_PLUGINS="$W/bin/wp-plugins" WASP_PHP_TOOLS="$W/tools" WASP_LINKS_STATE="$W/state" \
    "$SH" "$TOOL" clean --links stmarys-church.example,supplier.example,other.example < /dev/null > /dev/null 2>&1
  { grep -qx 'links=stmarys-church.example,supplier.example,other.example' "$W/clean.args" \
    && grep -qx 'flagged=stmarys-church.example,supplier.example' "$W/clean.args"; } \
    && _p "$L: clean --links vouches (flagged=) for flagged and hand-flagged domains, not others" || _f "$L: clean flagged" "$(cat "$W/clean.args" 2>/dev/null)"
  _d --unflag supplier.example >/dev/null
  ! grep -q supplier "$W/state/flagged-by-hand" && _p "$L: --unflag takes it back" || _f "$L: unflag" "$(cat "$W/state/flagged-by-hand")"
}

_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for _a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$_a"; done
  rm -f "$T/bb/nslookup"                       # the stand-in answers
  _suite busybox "$T/bb/sh" "$T/bb"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi

echo ""
echo "  link destinations: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
