#!/usr/bin/env bash
# shellcheck disable=SC2016
# test-firewall-reload.sh — a firewall reload replaces WASP's table only (10.42)
#
# /etc/nftables.nft began with 'flush ruleset', which removes every table in
# the kernel: Podman's (netavark) and the CrowdSec bouncer's as well as
# WASP's. Every reload (web-allow, smtp-repin, nft -f by hand) wiped them.
# This loads the ruleset lib/03 really generates, for a WordPress VM and for a
# Hive, into a private network namespace that already holds stand-ins for
# those tables, reloads it, and checks the stand-ins and the CrowdSec ban are
# still there and WASP's own rules are not doubled. It then runs the 10.42
# upgrade step on old files (host shell and BusyBox) and loads what it wrote.
#
# Needs root, nft and unshare -n: the rules go into a namespace of their own,
# never into this machine's (a drop policy there would cut the runner off).
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"

if [ -z "${WASP_FW_NS:-}" ]; then
  echo ""
  echo "Firewall reload: WASP's table only, other tables kept (10.42)"
  if [ "$(id -u)" != 0 ] || ! command -v nft >/dev/null 2>&1 || ! command -v unshare >/dev/null 2>&1; then
    echo "  SKIPPED: needs root, nft and unshare"; exit 0
  fi
  if ! unshare -n true 2>/dev/null; then
    echo "  SKIPPED: this kernel/container will not make a network namespace"; exit 0
  fi
  exec unshare -n env WASP_FW_NS=1 bash "$0" "$@"
fi

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }

# ── the rulesets lib/03 generates ──
_render() {   # role -> NFT_CONF on stdout
  bash -c 'msg_ok(){ :; }; msg_warn(){ :; }; msg_info(){ :; }; msg_error(){ :; }; _ssv(){ printf "%s" "$1"; }
    WASP_ROLE="$2" SSH_CIDR="192.0.2.0/24" WEB_CIDR="198.51.100.10" PROXY_IP="198.51.100.10" ADMIN_CIDR="192.0.2.0/24"
    ALLOWED_ADMIN_IP="" SMTP_HOST="" RESTRICT_EGRESS=1 EGRESS_PROXY=1 CS_ENFORCEMENT=local VM_DNS="192.0.2.1"
    DEPLOYMENT_PROFILE=production WP_ADMIN_SLUG="" HIVE_DASHBOARD_CIDR="192.0.2.0/24" HIVE_INGEST_CIDR="203.0.113.0/24"
    TMPDIR=/tmp REPO_DIR="$1" SCRIPT_DIR="$1"
    f(){ . "$1/lib/03-dynamic-configs.sh"; }; f "$1" >/dev/null 2>&1; printf "%s\n" "$NFT_CONF"' _ "$REPO" "$1"
}
_render wordpress > "$T/wp.nft"
grep -q '^table inet filter {' "$T/wp.nft" && _p "lib/03 renders the WordPress ruleset" || _f "WordPress ruleset" "$(head -5 "$T/wp.nft")"
for _n in wp; do
  if grep -qx 'flush ruleset' "$T/$_n.nft"; then _f "$_n: still flushes the whole ruleset" ""; else _p "$_n: no 'flush ruleset'"; fi
done
# The Hive's own ruleset and install-hive.sh are tested in WASP-Hive since 10.51.

# ── stand-ins for the tables other components keep ──
cat > "$T/others.nft" <<'EOF'
table inet netavark {
  chain NV_PRE {
    type nat hook prerouting priority dstnat; policy accept;
    ip daddr 192.0.2.5 tcp dport 80 dnat ip to 10.89.10.2:80
  }
  chain NV_FWD {
    type filter hook forward priority filter; policy accept;
    ip saddr 10.89.10.0/24 accept
  }
}
table ip nat {
  chain POSTROUTING {
    type nat hook postrouting priority srcnat; policy accept;
    ip saddr 10.89.10.0/24 masquerade
  }
}
table ip crowdsec {
  set crowdsec-blacklists {
    type ipv4_addr
    elements = { 198.51.100.7 }
  }
  chain crowdsec-chain {
    type filter hook input priority filter - 10; policy accept;
    ip saddr @crowdsec-blacklists drop
  }
}
EOF
_others_ok() {   # all three tables there, the ban still in the set
  nft list table inet netavark >/dev/null 2>&1 && nft list table ip nat >/dev/null 2>&1 \
    && nft list set ip crowdsec crowdsec-blacklists 2>/dev/null | grep -q '198.51.100.7'
}
_rules() { nft -a list table "inet $1" 2>/dev/null | grep -c 'handle'; }

nft flush ruleset 2>/dev/null   # this namespace only
_load_case() {   # label file table
  nft flush ruleset; nft -f "$T/others.nft" || { _f "$1: stand-in tables would not load" ""; return; }
  if ! nft -f "$2" 2>"$T/err"; then _f "$1: nft -f of the ruleset failed" "$(head -3 "$T/err")"; return; fi
  _others_ok && _p "$1: loading it keeps Podman's, iptables-nft's and CrowdSec's tables and the ban" \
             || _f "$1: another component's table or the ban is gone" "$(nft list tables)"
  local n1 n2; n1=$(_rules "$3")
  nft -f "$2" 2>"$T/err" || { _f "$1: the reload failed" "$(head -3 "$T/err")"; return; }
  n2=$(_rules "$3")
  _others_ok && _p "$1: a reload keeps them too" || _f "$1: a reload removed another table" "$(nft list tables)"
  [ "$n1" -gt 0 ] && [ "$n1" = "$n2" ] && _p "$1: a reload replaces table inet $3 rather than adding to it (${n1} handles both times)" \
    || _f "$1: rules doubled or missing after a reload" "first ${n1}, then ${n2}"
}
_load_case "WordPress" "$T/wp.nft" filter

# The defect itself, so this test is known to be able to see it.
{ echo 'flush ruleset'; grep -vx 'delete table inet filter' "$T/wp.nft" | grep -vx 'table inet filter'; } > "$T/old.nft"
nft flush ruleset; nft -f "$T/others.nft"; nft -f "$T/old.nft" 2>/dev/null
_others_ok && _f "the old 'flush ruleset' file kept the other tables (this test cannot see the defect)" "" \
           || _p "the old 'flush ruleset' file does remove them (the defect this replaces)"

# ── the 10.42 upgrade step, on files built before it ──
HOOK="$REPO/payload/upgrade/hooks/10.42.sh"
head -3 "$HOOK" | grep -q '^# step: ' && _p "the 10.42 step says what it does" || _f "10.42 step header" ""
# A Hive's file as install-hive.sh wrote it before 10.42 (the step still
# rewrites one; the Hive's own code is in WASP-Hive since 10.51).
printf '#!/usr/sbin/nft -f\nflush ruleset\ntable inet hive {\n  chain input { type filter hook input priority filter; policy drop; iif lo accept; tcp dport 22 accept; }\n  chain forward { type filter hook forward priority filter; policy drop; }\n}\n' > "$T/old-hive.nft"

_hook_suite() {   # label shell PATH
  local L="$1" SH="$2" P="$3" R o
  R="$T/root-$L"; rm -rf "$R"; mkdir -p "$R/etc"
  cp "$T/old.nft" "$R/etc/nftables.nft"; chmod 600 "$R/etc/nftables.nft"
  o=$(env PATH="$P" WASP_ROOT="$R" "$SH" "$HOOK" 2>&1); local rc=$?
  { [ "$rc" = 0 ] && ! grep -qx 'flush ruleset' "$R/etc/nftables.nft" \
    && grep -qx 'table inet filter' "$R/etc/nftables.nft" && grep -qx 'delete table inet filter' "$R/etc/nftables.nft"; } \
    && _p "$L: an old WordPress file is rewritten to replace table inet filter only" || _f "$L: rewrite" "rc=$rc $o"
  cmp -s "$T/old.nft" "$R/etc/nftables.nft.pre-10.42" && _p "$L: the previous file is kept as nftables.nft.pre-10.42" || _f "$L: backup" ""
  [ "$(stat -c %a "$R/etc/nftables.nft")" = 600 ] && _p "$L: the file stays 0600" || _f "$L: mode" "$(stat -c %a "$R/etc/nftables.nft")"
  nft flush ruleset; nft -f "$T/others.nft"
  if nft -f "$R/etc/nftables.nft" 2>"$T/err" && nft -f "$R/etc/nftables.nft" 2>>"$T/err" && _others_ok; then
    _p "$L: the rewritten file loads, twice, and keeps the other tables"
  else _f "$L: rewritten file" "$(head -3 "$T/err") $(nft list tables)"; fi
  cp "$R/etc/nftables.nft" "$T/once"
  o=$(env PATH="$P" WASP_ROOT="$R" "$SH" "$HOOK" 2>&1)
  cmp -s "$T/once" "$R/etc/nftables.nft" && printf '%s' "$o" | grep -q unchanged \
    && _p "$L: run again, it changes nothing" || _f "$L: second run" "$o"

  cp "$T/old-hive.nft" "$R/etc/nftables.nft"; rm -f "$R/etc/nftables.nft.pre-10.42"
  o=$(env PATH="$P" WASP_ROOT="$R" "$SH" "$HOOK" 2>&1)
  grep -qx 'delete table inet hive' "$R/etc/nftables.nft" && ! grep -qx 'flush ruleset' "$R/etc/nftables.nft" \
    && _p "$L: a Hive's file gets table inet hive" || _f "$L: Hive rewrite" "$o"

  printf 'flush ruleset\n# nothing WASP built\n' > "$R/etc/nftables.nft"; cp "$R/etc/nftables.nft" "$T/foreign"
  o=$(env PATH="$P" WASP_ROOT="$R" "$SH" "$HOOK" 2>&1)
  cmp -s "$T/foreign" "$R/etc/nftables.nft" && _p "$L: a file with no WASP table is left as it is" || _f "$L: foreign file" "$o"

  rm -f "$R/etc/nftables.nft"
  o=$(env PATH="$P" WASP_ROOT="$R" "$SH" "$HOOK" 2>&1); rc=$?
  [ "$rc" = 0 ] && _p "$L: no firewall file: nothing to do, exit 0" || _f "$L: missing file" "rc=$rc $o"

  # On the VM itself (no WASP_ROOT) the result is checked with nft -c, and a
  # result nft refuses puts the previous file back.
  cp "$T/old.nft" "$T/live.nft"; rm -f "$T/live.nft.pre-10.42"
  o=$(env PATH="$P" WASP_NFT_FILE="$T/live.nft" "$SH" "$HOOK" 2>&1)
  grep -qx 'delete table inet filter' "$T/live.nft" && _p "$L: on the VM: checked with nft -c and kept" || _f "$L: live check" "$o"
  { echo 'flush ruleset'; echo 'table inet filter {'; echo '  chain input { type filter hook input priority filter; policy drop; ip saddr 999.1.1.1 accept }'; echo '}'; } > "$T/bad.nft"
  cp "$T/bad.nft" "$T/live.nft"; rm -f "$T/live.nft.pre-10.42"
  o=$(env PATH="$P" WASP_NFT_FILE="$T/live.nft" "$SH" "$HOOK" 2>&1); rc=$?
  { [ "$rc" = 0 ] && cmp -s "$T/bad.nft" "$T/live.nft" && printf '%s' "$o" | grep -q 'previous one is back'; } \
    && _p "$L: a result nft refuses is put back, and said" || _f "$L: refused result" "rc=$rc $o"
}
_hook_suite host /bin/sh "/usr/bin:/bin:/usr/sbin:/sbin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  rm -f "$T/bb/nft"
  _hook_suite busybox "$T/bb/sh" "$T/bb:/usr/bin:/bin:/usr/sbin:/sbin"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi

# ── web-allow / web-deny change both web rules (10.52) ──
# The input rule holds WEB_CIDR and the proxy; web-allow matched only
# "{ WEB_CIDR }", so on every VM with a proxy it changed the forward rule and
# left the input rule as it was.
W="$T/wa"; mkdir -p "$W"
cp "$T/wp.nft" "$W/nftables.nft"
printf "WEB_CIDR='198.51.100.10'\nPROXY_IP='198.51.100.10'\n" > "$W/vars.sh"
sed -e "s#_nft=/etc/nftables.nft#_nft=$W/nftables.nft#" -e "s#/etc/wp-install/vars.sh#$W/vars.sh#g" \
    "$REPO/payload/bin/wp-hardening.sh" > "$W/h.sh"
nft flush ruleset; nft -f "$T/others.nft"; nft -f "$W/nftables.nft"
o=$(sh "$W/h.sh" web-allow 192.0.2.77 2>&1)
_in=$(nft list chain inet filter input 2>/dev/null | grep 'dport { 80, 443 } accept' | grep -v 10.89.10.2)
_fw=$(nft list chain inet filter forward 2>/dev/null | grep 'dport { 80, 443 }' | head -1)
printf '%s' "$_in" | grep -q '192.0.2.77' && printf '%s' "$_in" | grep -q '198.51.100.10' \
  && _p "web-allow adds the address to the input rule as well, the proxy kept" || _f "input rule unchanged" "$o | $_in"
printf '%s' "$_fw" | grep -q '192.0.2.77' && _p "...and to the forward rule" || _f "forward rule" "$_fw"
[ "$(grep -o '198.51.100.10' "$W/nftables.nft" | wc -l)" = "$(grep -c '198.51.100.10' "$T/wp.nft")" ] \
  && _p "...without listing the proxy twice more" || _f "proxy repeated" "$(grep -n 198.51.100.10 "$W/nftables.nft")"
o=$(sh "$W/h.sh" web-deny 192.0.2.77 2>&1)
_in=$(nft list chain inet filter input 2>/dev/null | grep 'dport { 80, 443 } accept' | grep -v 10.89.10.2)
_fw=$(nft list chain inet filter forward 2>/dev/null | grep 'dport { 80, 443 }' | head -1)
! printf '%s %s' "$_in" "$_fw" | grep -q '192.0.2.77' && printf '%s' "$_in" | grep -q '198.51.100.10' \
  && _p "web-deny takes it out of both again" || _f "web-deny" "$o | $_in | $_fw"
_others_ok && _p "...and neither touches the other components' tables" || _f "web-allow removed a table" "$(nft list tables)"

# ── nothing else tells an operator to restart the service ──
# Stopping Alpine's nftables service flushes the whole ruleset, so the advice
# is to load the file, which now touches WASP's table only.
r=$(grep -rn "rc-service nftables restart" "$REPO/payload/bin" | grep -v "not rc-service nftables restart")
[ -z "$r" ] && _p "no tool advises 'rc-service nftables restart' as a fix" || _f "restart advice" "$r"

echo ""
echo "  firewall reload: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
