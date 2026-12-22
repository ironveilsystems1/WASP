#!/usr/bin/env bash
# test-one-profile.sh — one set of guarantees (10.58): Squid whatever the old
# answer says, no profile that relaxes a check, and an enrolment key no other
# account on the VM can read. Runs the shipped code, cut out of its stage.
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ "$(id -u)" != 0 ]; then echo "  SKIPPED: needs root (namespaces)"; exit 0; fi
if [ "${WASP_OP_NS:-}" != 1 ]; then
  unshare --mount --pid --net --fork --mount-proc true 2>/dev/null || { echo "  SKIPPED: this kernel/container will not make namespaces"; exit 0; }
  exec unshare --mount --pid --net --fork --mount-proc env WASP_OP_NS=1 bash "$0" "$@"
fi
T=$(mktemp -d); chmod 755 "$T"; trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
ok() { [ "$1" = 1 ] && _p "$2" || _f "$2" "${3:-}"; }

echo "── no profile left to choose"
h=$(grep -rnE 'DEPLOYMENT_PROFILE' "$REPO/install.sh" "$REPO/lib" "$REPO/payload" | grep -v "/upgrade/hooks/10.58.sh:" | head -3)
ok "$([ -z "$h" ] && echo 1)" "nothing shipped reads a deployment profile" "$h"
h=$(grep -nE 'read -r?p.*(proxy\?|digest pinning)' "$REPO/lib/01-interactive-setup.sh")
ok "$([ -z "$h" ] && echo 1)" "the installer does not ask about Squid or image pinning" "$h"
grep -q '^EGRESS_PROXY=$(_vars_q "1")$' "$REPO/lib/06-vars-and-payload-inject.sh"; ok "$([ $? = 0 ] && echo 1)" "every new VM is recorded as having Squid"

cat > "$T/common.sh" <<'IN'
ts() { :; }; ok() { echo "ok: $*"; }; warn() { echo "warn: $*"; }; sleep() { :; }
block_production() { echo "BLOCKED: $*"; }
IN
awk '/^CS_ENROLLED=0$/{f=1} f&&/^# ════/{exit} f' "$REPO/payload/stages/10-security-tooling-and-validation.sh" \
  | sed "s|/etc/wp-install/|$T/|g" > "$T/enrol.sh"
awk '/^# ── Egress proxy ──/{f=1} f&&/acquis.yaml/{exit} f' "$REPO/payload/stages/09-crowdsec-and-backup.sh" \
  | sed -e "s|/opt/squid|$T/opt/squid|g" -e "s|/etc/init.d|$T/init.d|g" -e "s|/var/log/|$T/|g" > "$T/squid.sh"
[ -s "$T/enrol.sh" ] && [ -s "$T/squid.sh" ] || _f "the shipped code was not found" ""
mkdir -p "$T/init.d" "$T/opt" "$T/bin"; ln -s /bin/true "$T/bin/rc-update"; PATH="$T/bin:$PATH"

for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  echo "── Squid ($L)"
  _sq() { rm -rf "$T/opt/squid"; : > "$T/calls"
    EGRESS_PROXY="$1" DEAD="$2" T="$T" PAYLOAD_DIR="$REPO/payload" $SH -c '. "$T/common.sh"
      PRUN() { echo "$*" >> "$T/calls"; case "$1 $2" in "run -d") [ "$DEAD" = 0 ] ;; "run --rm") echo 13 ;; esac; }
      . "$T/squid.sh"' 2>&1; }
  o=$(_sq 0 0)
  ok "$(grep -q '^run -d --name squid' "$T/calls" && ! printf '%s' "$o" | grep -q BLOCKED && echo 1)" "$L: started even where EGRESS_PROXY=0 is recorded" "$o"
  o=$(_sq 1 1)
  ok "$(printf '%s' "$o" | grep -q 'BLOCKED: Squid did not start' && echo 1)" "$L: does not start: the VM is not certified" "$o"

  echo "── the enrolment key ($L)"
  cat > "$T/watch.sh" <<'IN'
# an account with no rights, reading every process it can see until told to stop
n=0; while [ ! -e "$1/stop" ]; do for p in /proc/[0-9]*; do
  tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -q '^cscli .*KEY-FOR-TEST' && n=$((n+1)); done; done
echo "$n"
IN
  _en() { rm -f "$T/stop"; printf 'CROWDSEC_ENROLL_KEY="KEY-FOR-TEST"\n' > "$T/vars.sh"; : > "$T/calls"
    su -s /bin/sh nobody -c "sh $T/watch.sh $T" > "$T/seen" 2>/dev/null &
    T="$T" NOHIDE="$1" CROWDSEC_ENROLL_KEY=KEY-FOR-TEST $SH -c '. "$T/common.sh"
      if [ "$NOHIDE" = 1 ]; then mount() { return 1; }; fi
      PRUN() { shift 2; echo "$*" >> "$T/calls"; bash -c "exec -a \"$*\" sleep 1.5"; }
      . "$T/enrol.sh"; echo "enrolled=$CS_ENROLLED"' 2>&1
    touch "$T/stop"; wait; }
  # the watcher works at all: it sees the same command when nothing is hidden
  rm -f "$T/stop"; su -s /bin/sh nobody -c "sh $T/watch.sh $T" > "$T/seen" 2>/dev/null & 
  bash -c 'exec -a "cscli console enroll KEY-FOR-TEST" sleep 1'; touch "$T/stop"; wait
  ok "$([ "$(cat "$T/seen")" -gt 0 ] && echo 1)" "$L: control: without hiding, another account reads the key" "$(cat "$T/seen")"
  o=$(_en 0)
  ok "$(printf '%s' "$o" | grep -q 'enrolled=1' && grep -q KEY-FOR-TEST "$T/calls" && echo 1)" "$L: enrolled with the key" "$o"
  ok "$([ "$(cat "$T/seen")" = 0 ] && echo 1)" "$L: no other account could read it meanwhile" "seen $(cat "$T/seen") times"
  ok "$(su -s /bin/sh nobody -c 'test -e /proc/1' && echo 1)" "$L: processes are visible again afterwards" "$(grep ' /proc ' /proc/mounts)"
  ok "$(grep -qx 'CROWDSEC_ENROLL_KEY=""' "$T/vars.sh" && echo 1)" "$L: and the key is gone from the disk" "$(cat "$T/vars.sh")"
  o=$(_en 1)
  ok "$(printf '%s' "$o" | grep -q 'enrolled=0' && [ ! -s "$T/calls" ] && printf '%s' "$o" | grep -q -- '--quick' && echo 1)" "$L: cannot be hidden: the key is not used, the keyless way is shown" "$o"
done

echo "── an update without a scanner"
sed -n '/^scan_image() {/,/^}/p' "$REPO/payload/bin/update.sh" > "$T/scan.sh"
mkdir -p "$T/none"; o=$(PATH="$T/none" DEPLOYMENT_PROFILE=standard /bin/bash -c ". $T/scan.sh; scan_image x" 2>&1); rc=$?
ok "$([ $rc != 0 ] && printf '%s' "$o" | grep -q 'Refusing to' && echo 1)" "refused, also on a VM that still says 'standard'" "rc=$rc $o"

echo "── validate-wordpress.sh"
awk '/^# Squid is not optional/{f=1} f; f&&/^fi$/{exit}' "$REPO/payload/bin/validate-wordpress.sh" > "$T/val.sh"
_v() { EGRESS_PROXY="$1" ST="$2" NFT="$3" bash -c 'pass(){ echo "PASS $1"; }; fail(){ echo "FAIL $1"; }; _running(){ echo "$ST"; }
  nft(){ [ "$NFT" = real ] && command nft "$@" || echo ""; }; . '"$T"'/val.sh'; }
ok "$(_v 0 running real | grep -q 'FAIL No egress proxy' && echo 1)" "a VM built without Squid fails, saying so"
ok "$(_v 1 exited real | grep -q 'FAIL The egress proxy' && echo 1)" "Squid stopped fails"
ok "$(_v 1 running none | grep -q 'FAIL The firewall does not hold' && echo 1)" "no firewall rule fails"
if command -v nft >/dev/null 2>&1; then
  bash -c 'msg_ok(){ :; }; msg_warn(){ :; }; msg_info(){ :; }; msg_error(){ :; }; _ssv(){ printf "%s" "$1"; }
    SSH_CIDR="" WEB_CIDR="" PROXY_IP="" ADMIN_CIDR="" ALLOWED_ADMIN_IP="" SMTP_HOST="" CS_ENFORCEMENT=local VM_DNS="192.0.2.1" WP_ADMIN_SLUG=""
    EGRESS_PROXY=0 TMPDIR=/tmp REPO_DIR="$1"; f(){ . "$1/lib/03-dynamic-configs.sh"; }; f "$1" >/dev/null 2>&1; printf "%s\n" "$NFT_CONF"' _ "$REPO" > "$T/r.nft"
  e=$(nft -f "$T/r.nft" 2>&1); o=$(_v 1 running real)
  ok "$(printf '%s' "$o" | grep -q '^PASS' && echo 1)" "the installer's own rules, loaded, pass: made without being asked for" "$e $o"
fi
echo "── the 10.58 upgrade step"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  R="$T/vm"; rm -rf "$R"; mkdir -p "$R/etc/wp-install" "$R/etc/init.d"
  printf "WP_DOMAIN='x.example'\nDEPLOYMENT_PROFILE='standard'\nEGRESS_PROXY='0'\n" > "$R/etc/wp-install/vars.sh"
  printf 'depend() {\n  need net\n  after nftables\n  use nftables\n}\n' > "$R/etc/init.d/mariadb-container"
  o=$(WASP_ROOT="$R" $SH "$REPO/payload/upgrade/hooks/10.58.sh" 2>&1)
  ok "$(! grep -q PROFILE "$R/etc/wp-install/vars.sh" && grep -q x.example "$R/etc/wp-install/vars.sh" && grep -qx '  need nftables' "$R/etc/init.d/mariadb-container" && ! grep -q 'use nftables' "$R/etc/init.d/mariadb-container" && echo 1)" "$L: a 'standard' VM: the setting goes, the database needs its firewall" "$o"
  ok "$(printf '%s' "$o" | grep -q 'no egress proxy' && grep -q "EGRESS_PROXY='0'" "$R/etc/wp-install/vars.sh" && echo 1)" "$L: no Squid: said, not switched on under a live site" "$o"
  sed -i "s/^EGRESS_PROXY=.*/EGRESS_PROXY='1'/" "$R/etc/wp-install/vars.sh"
  ok "$([ "$(WASP_ROOT="$R" $SH "$REPO/payload/upgrade/hooks/10.58.sh" 2>&1)" = "nothing to change" ] && echo 1)" "$L: a second run, with Squid, changes nothing"
done
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ]
