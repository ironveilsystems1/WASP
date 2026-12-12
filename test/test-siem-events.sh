#!/usr/bin/env bash
# =============================================================================
# test-siem-events.sh — the security event log a SIEM reads (10.31)
# =============================================================================
#
# wasp-events.log is an interface: a Wazuh rule written against wasp.type and
# its fields must keep matching. So this checks the shape, not just that a
# line appeared:
#
#   - wasp-event.sh writes one valid JSON object per line, whatever the input:
#     quotes, backslashes, newlines, escape codes, long and multibyte values
#   - srcip is top-level and only ever an address; reserved names cannot be
#     overwritten by an extra field; bad keys are dropped
#   - it never fails its caller: no folder, WASP_EVENTS=0, a usage error
#   - wp-notify.sh copies every alert, before the relay check and the
#     de-duplication, with a severity from its tag
#   - wp-hardening.sh siem-allow opens 1514-1515 to ONE address, live and
#     persisted, refuses anything that is not one address, and siem-deny
#     removes it; every protection change is recorded with its result
#   - wp-plugins.sh update-plugins brackets the update with start and end
#     events naming what changed from which version, and records a failure
#
# Run under the host shell and BusyBox (BUSYBOX=/path/to/busybox).
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
command -v jq >/dev/null 2>&1 || { echo "  FAILED — jq is needed to read the events"; exit 1; }
echo ""
echo "Security events for a SIEM"

BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
SHELLS="sh"
[ -n "$BB" ] && "$BB" --list >/dev/null 2>&1 && SHELLS="sh bb"
EV="$REPO/payload/bin/wasp-event.sh"
ME="$(id -u):$(id -g)"

_run() {  # shell, then the command line
  _s="$1"; shift
  if [ "$_s" = bb ]; then "$BB" sh "$@"; else sh "$@"; fi
}
_valid() { jq -e . "$1" >/dev/null 2>&1 && [ "$(grep -c . "$1")" = "$(jq -c . "$1" | grep -c .)" ]; }

# The tool sections below run a second time under BusyBox (XSH), from the end
# of this script; wasp-event.sh itself is run under both shells here, once.
[ -n "${XSH:-}" ] && SHELLS=""
for SH in $SHELLS; do
  L="$T/$SH"; mkdir -p "$L/logs"
  export WASP_VARS="$L/none" WASP_EVENT_LOG="$L/logs/wasp-events.log" WASP_EVENT_OWNER="$ME"
  echo ""
  echo "── wasp-event.sh ($([ "$SH" = bb ] && echo BusyBox || echo host shell))"
  _run "$SH" "$EV" login.lockout high "Locked \"admin\" out
second line with \\ and $(printf '\033[31m')colour" srcip=203.0.113.9 user=admin attempts=5 \
    type=evil msg=dup 'Bad Key=x' 9lead=x source=wp-login-guard >/dev/null 2>&1
  _rc=$?
  _l=$(tail -1 "$WASP_EVENT_LOG" 2>/dev/null)
  { [ "$_rc" = 0 ] && _valid "$WASP_EVENT_LOG"; } && _p "one valid JSON object per line, from hostile input" || _f "json" "$_l"
  [ "$(printf '%s' "$_l" | jq -r '[.srcip, .wasp.v, .wasp.type, .wasp.severity, .wasp.source, .wasp.user, .wasp.attempts] | join(" ")')" \
    = "203.0.113.9 1 login.lockout high wp-login-guard admin 5" ] \
    && _p "srcip top-level; type, severity, source and fields under wasp" || _f "fields" "$_l"
  [ "$(printf '%s' "$_l" | jq -r '.wasp.type + " " + .wasp.x_type + " " + .wasp.x_msg')" = "login.lockout evil dup" ] \
    && _p "an extra field cannot overwrite type or msg (kept as x_type, x_msg)" || _f "reserved" "$_l"
  printf '%s' "$_l" | jq -e '.wasp | has("Bad Key") or has("9lead") | not' >/dev/null \
    && _p "keys that are not lowercase names are dropped" || _f "bad keys" "$_l"
  printf '%s' "$_l" | jq -r .wasp.msg | grep -q 'out second line with \\ and  *\[31mcolour' \
    && _p "newlines and escape codes become spaces; quotes and backslashes survive" || _f "escaping" "$(printf '%s' "$_l" | jq -r .wasp.msg)"
  _run "$SH" "$EV" x.y high msg srcip='192.0.2.4; rm -rf /' >/dev/null 2>&1
  tail -1 "$WASP_EVENT_LOG" | jq -e 'has("srcip") | not' >/dev/null && _p "an srcip that is not an address is left out" || _f "srcip" "$(tail -1 "$WASP_EVENT_LOG")"
  _run "$SH" "$EV" x.y bogus "a$(head -c 2000 /dev/zero | tr '\0' x | sed 's/x/é/g')" k="$(head -c 3000 /dev/zero | tr '\0' 'a')" >/dev/null 2>&1
  _l=$(tail -1 "$WASP_EVENT_LOG")
  { _valid "$WASP_EVENT_LOG" && python3 -c 'import sys; open(sys.argv[1],"rb").read().decode("utf-8")' "$WASP_EVENT_LOG" \
    && [ "$(printf '%s' "$_l" | jq -r '.wasp.msg | length')" -lt 300 ] && [ "$(printf '%s' "$_l" | jq -r '.wasp.k | length')" = 1000 ] \
    && [ "$(printf '%s' "$_l" | jq -r .wasp.severity)" = info ]; } \
    && _p "long values are cut, still valid UTF-8; an unknown severity is info" || _f "caps" "$(printf '%s' "$_l" | head -c 200)"
  [ "$(stat -c '%a' "$WASP_EVENT_LOG")" = 640 ] && _p "the file is created 0640" || _f "mode" "$(stat -c '%a' "$WASP_EVENT_LOG")"
  _n=$(grep -c . "$WASP_EVENT_LOG")
  WASP_EVENTS=0 _run "$SH" "$EV" x.y high off >/dev/null 2>&1; _rc=$?
  { [ "$_rc" = 0 ] && [ "$(grep -c . "$WASP_EVENT_LOG")" = "$_n" ]; } && _p "WASP_EVENTS=0 writes nothing, and exits 0" || _f "off" "rc=$_rc"
  WASP_EVENT_LOG="$L/missing/dir/e.log" _run "$SH" "$EV" x.y high nowhere >/dev/null 2>&1; _rc=$?
  { [ "$_rc" = 0 ] && [ ! -e "$L/missing" ]; } && _p "no log folder: nothing created, exit 0 (a backup never fails over this)" || _f "no dir" "rc=$_rc"
  _run "$SH" "$EV" x.y >/dev/null 2>&1; _rc=$?
  [ "$_rc" = 2 ] && _p "too few arguments is a usage error, not an event" || _f "usage" "rc=$_rc"
  if [ "$(id -u)" = 0 ]; then
    _o=$(_run "$SH" "$EV" test 2>&1); _rc=$?
    _id=$(printf '%s' "$_o" | sed -n 's/.*wasp.test_id=\([a-z0-9]*\).*/\1/p')
    { [ "$_rc" = 0 ] && [ -n "$_id" ] && tail -1 "$WASP_EVENT_LOG" | jq -e --arg i "$_id" '.wasp.type == "siem.test" and .wasp.test_id == $i' >/dev/null; } \
      && _p "wasp-event.sh test writes a siem.test event and prints its id" || _f "test" "$_o"
  fi
done
unset WASP_VARS WASP_EVENT_OWNER

# ── wp-notify.sh: every alert, before the relay and the de-duplication ──────
echo ""
echo "── wp-notify.sh copies each alert${XSH:+ (BusyBox)}"
N="$T/notify"; mkdir -p "$N/bin" "$N/state" "$N/secrets" "$N/logs"
printf '#!/bin/sh\nexit 0\n' > "$N/bin/logger"; chmod +x "$N/bin/logger"
: > "$N/vars.sh"
sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' -e "s#/etc/wp-install/vars.sh#$N/vars.sh#g" \
  "$REPO/payload/bin/wp-notify.sh" > "$N/notify.sh"
_nt() { env PATH="$N/bin:$PATH" SECRETS_DIR="$N/secrets" STATE="$N/state" WASP_EVENT="$EV" \
        WASP_EVENT_LOG="$N/logs/e.log" WASP_EVENT_OWNER="$ME" WASP_VARS="$N/none" ${XSH:-sh} "$N/notify.sh" "$@" >/dev/null 2>&1; }
_nt wp-malware "2 CRITICAL malware finding(s)"
_nt wasp-site "Site RECOVERED after 12 min"
_nt wp-vulns "ACTIVELY EXPLOITED: 1 -- 3 total vulnerability finding(s)"
_nt wp-vulns "Vulnerability scan incomplete"
_nt wasp-disk "Disk 91% full"
_nt something-new "Hello"
_got=$(jq -r '[.wasp.type, .wasp.tag, .wasp.severity] | join(" ")' "$N/logs/e.log" 2>/dev/null | tr '\n' '|')
[ "$_got" = "alert wp-malware critical|alert wasp-site info|alert wp-vulns critical|alert wp-vulns low|alert wasp-disk medium|alert something-new info|" ] \
  && _p "with no mail relay at all, each alert is still an event, severity by tag and subject" || _f "notify events" "$_got"
jq -r .wasp.source "$N/logs/e.log" | sort -u | grep -qx wp-notify && _p "source wp-notify" || _f "source" ""

# ── wp-hardening.sh siem-allow / siem-deny / siem-status ────────────────────
echo ""
echo "── wp-hardening.sh siem-allow: one manager, nothing else${XSH:+ (BusyBox)}"
H="$T/hard"; mkdir -p "$H/bin" "$H/etc" "$H/logs"
cat > "$H/bin/nft" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$H/nft.log"
case "\$1" in
  -c) exit 0 ;;
  -a) [ -f "$H/live" ] && printf '\tip daddr 192.0.2.20 tcp dport 1514-1515 accept comment "wasp:siem" # handle 7\n'; exit 0 ;;
  list) [ -f "$H/live" ] && printf '\tip daddr 192.0.2.20 tcp dport 1514-1515 accept comment "wasp:siem"\n'; exit 0 ;;
esac
exit 0
STUB
printf '#!/bin/sh\nexit 1\n' > "$H/bin/nc"
printf '#!/bin/sh\nexit 0\n' > "$H/bin/podman"
printf '#!/bin/sh\nexit 0\n' > "$H/bin/logger"
chmod +x "$H/bin/"*
printf 'flush ruleset\n' > "$H/etc/nftables.nft"
sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' "$REPO/payload/bin/wasp-fw-rule.sh" > "$H/fw.sh"
sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' -e "s#/etc/wp-install/vars.sh#$H/none#g" \
  "$REPO/payload/bin/wp-hardening.sh" > "$H/hard.sh"
chmod +x "$H/fw.sh"
_hd() { env PATH="$H/bin:$PATH" FW_RULE="$H/fw.sh" WASP_RULES_FILE="$H/etc/wasp-rules.nft" NFT_MAIN="$H/etc/nftables.nft" \
        WASP_SIEM_STATE="$H/etc/siem" RESTRICT_EGRESS=1 WASP_EVENT="$EV" WASP_EVENT_LOG="$H/logs/e.log" \
        WASP_EVENT_OWNER="$ME" WASP_VARS="$H/none" ${XSH:-sh} "$H/hard.sh" "$@" 2>&1; }
for _bad in 192.0.2.0/24 siem.example 192.0.2 192.0.2.300 127.0.0.1 10.89.10.2 0.0.0.0 ''; do
  _o=$(_hd siem-allow "$_bad"); _rc=$?
  [ "$_rc" != 0 ] || { _f "siem-allow accepted '${_bad}'" "$_o"; continue; }
done
[ ! -s "$H/etc/wasp-rules.nft" ] || ! grep -q 'wasp:siem' "$H/etc/wasp-rules.nft" \
  && _p "a network, a name, a short or out-of-range address, loopback, the container net: all refused" || _f "refusals" "$(cat "$H/etc/wasp-rules.nft")"
_o=$(_hd siem-allow 192.0.2.20 1514-1515-1516); _rc=$?
[ "$_rc" != 0 ] && _p "a malformed port range is refused" || _f "ports" "$_o"
_o=$(_hd siem-allow 192.0.2.20); _rc=$?
{ [ "$_rc" = 0 ] && grep -qx 'insert rule inet filter output ip daddr 192.0.2.20 tcp dport 1514-1515 accept comment "wasp:siem"' "$H/etc/wasp-rules.nft" \
  && grep -q '^insert rule inet filter output ip daddr 192.0.2.20 tcp dport 1514-1515 accept comment' "$H/nft.log"; } \
  && _p "siem-allow: an output rule to that address only, inserted live and persisted" || _f "allow" "rc=$_rc $_o $(cat "$H/etc/wasp-rules.nft" 2>/dev/null)"
grep -qx 'MANAGER=192.0.2.20' "$H/etc/siem" && grep -qx 'PORTS=1514-1515' "$H/etc/siem" && _p "and the manager is recorded" || _f "state" "$(cat "$H/etc/siem")"
_hd siem-allow 192.0.2.20 >/dev/null
[ "$(grep -c 'wasp:siem' "$H/etc/wasp-rules.nft")" = 1 ] && _p "running it again replaces the rule, never adds a second" || _f "dup" "$(cat "$H/etc/wasp-rules.nft")"
: > "$H/live"
_o=$(_hd siem-status)
printf '%s' "$_o" | grep -q 'Manager   : 192.0.2.20' && printf '%s' "$_o" | grep -q 'rule wasp:siem is live' \
  && printf '%s' "$_o" | grep -q '192.0.2.20:1514 does not answer' && _p "siem-status: the manager, the live rule, and a port that does not answer" || _f "status" "$_o"
_o=$(_hd siem-deny); rm -f "$H/live"
{ ! grep -q 'wasp:siem' "$H/etc/wasp-rules.nft" && [ ! -e "$H/etc/siem" ] && grep -q 'delete rule inet filter output handle 7' "$H/nft.log"; } \
  && _p "siem-deny removes it, live (by handle) and on disk" || _f "deny" "$_o $(cat "$H/nft.log")"
_got=$(jq -r 'select(.wasp.type == "config.change") | [.wasp.args, .wasp.result, .wasp.severity] | join(" ")' "$H/logs/e.log" | tr '\n' '|')
printf '%s' "$_got" | grep -q 'siem-allow 192.0.2.0/24 fail low|' && printf '%s' "$_got" | grep -q 'siem-allow 192.0.2.20 ok medium|' \
  && printf '%s' "$_got" | grep -q 'siem-deny ok low|' && _p "each change is a config.change event with its real result" || _f "config events" "$_got"
_o=$(_hd siem-status >/dev/null; _hd egress-list >/dev/null)
[ "$(jq -r 'select(.wasp.args == "siem-status")' "$H/logs/e.log" | wc -l)" = 0 ] && _p "commands that only look are not recorded" || _f "read-only" ""
_hd cti-key SECRETKEY123 >/dev/null 2>&1
! grep -q SECRETKEY123 "$H/logs/e.log" && _p "a command carrying a key is recorded by name only" || _f "secret" "$(grep cti-key "$H/logs/e.log")"

# ── wp-plugins.sh update window ─────────────────────────────────────────────
echo ""
echo "── wp-plugins.sh update-plugins: an update window${XSH:+ (BusyBox)}"
U="$T/upd"; mkdir -p "$U/bin" "$U/etc" "$U/logs"
printf 'name,version\nakismet,5.3\nelementor,3.20.0\n' > "$U/before.csv"
printf 'name,version\nakismet,5.3\nelementor,3.21.1\nnewone,1.0\n' > "$U/after.csv"
cp "$U/before.csv" "$U/now.csv"
cat > "$U/bin/podman" <<STUB
#!/bin/sh
case "\$*" in
  ps\ *) echo wordpress ;;
  *'plugin list --fields=name,version --format=csv'*) cat "$U/now.csv" ;;
  *'plugin update'*) [ -f "$U/fail" ] && exit 1; cp "$U/after.csv" "$U/now.csv"; echo "Success: updated" ;;
esac
exit 0
STUB
printf '#!/bin/sh\nexit 0\n' > "$U/bin/logger"
chmod +x "$U/bin/"*
sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' -e "s#/etc/wp-install/vars.sh#$U/none#g" \
    -e "s#/etc/wp-install/pinned.env#$U/none#g" "$REPO/payload/bin/wp-plugins.sh" > "$U/wp-plugins.sh"
_wpp() { env PATH="$U/bin:$PATH" WASP_EVENT="$EV" WASP_EVENT_LOG="$U/logs/e.log" WASP_EVENT_OWNER="$ME" WASP_VARS="$U/none" \
         ${XSH:-sh} "$U/wp-plugins.sh" "$@" 2>&1; }
_o=$(_wpp update-plugins --all); _rc=$?
_got=$(jq -r 'select(.wasp.type == "update") | [.wasp.phase, .wasp.component, (.wasp.result // "-"), (.wasp.changed // "-")] | join(" ")' "$U/logs/e.log" | tr '\n' '|')
{ [ "$_rc" = 0 ] && [ "$_got" = "start plugin - -|end plugin ok elementor:3.20.0>3.21.1 newone:new>1.0|" ]; } \
  && _p "start, then end naming each change: elementor 3.20.0>3.21.1, newone new" || _f "window" "rc=$_rc $_got $_o"
jq -e 'select(.wasp.phase == "start") | .wasp.window_secs == "1800"' "$U/logs/e.log" >/dev/null && _p "the start says how long the window may last" || _f "window_secs" ""
: > "$U/logs/e.log"; cp "$U/before.csv" "$U/now.csv"; : > "$U/fail"
_o=$(_wpp update-plugins elementor); _rc=$?
_got=$(jq -r 'select(.wasp.phase == "end") | [.wasp.result, .wasp.rc, .wasp.severity] | join(" ")' "$U/logs/e.log")
{ [ "$_rc" = 1 ] && [ "$_got" = "fail 1 medium" ]; } && _p "a failed update still closes the window, as a failure, and exits nonzero" || _f "fail" "rc=$_rc $_got"

if [ -z "${XSH:-}" ] && [ "$SHELLS" = "sh bb" ]; then
  _o=$(XSH="$BB sh" bash "$0"); _rc=$?
  printf '%s\n' "$_o" | grep -v 'passed .* failed' | sed -n '/^── /,$p'
  _bp=$(printf '%s' "$_o" | grep -c '\[PASS\]'); _bf=$(printf '%s' "$_o" | grep -c '\[FAIL\]')
  PASS=$((PASS + _bp)); FAIL=$((FAIL + _bf))
  [ "$_rc" = 0 ] || [ "$_bf" -gt 0 ] || { FAIL=$((FAIL + 1)); echo "  [FAIL] the BusyBox run exited ${_rc}"; }
fi

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
