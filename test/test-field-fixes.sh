#!/usr/bin/env bash
# =============================================================================
# test-field-fixes.sh — what the first 10.44 install (Alpine 3.25, Podman 6)
#                       found, checked so it stays fixed (10.45)
# =============================================================================
#
#   first boot      the installer runs in the background: the boot finishes
#                   and the consoles get a login prompt; a second start while
#                   it runs does nothing; a finished install does nothing
#   clock sync      chronyd -q is bounded, and an unset clock is said
#   stage 10        port 80 is asked of Podman, not netstat (Podman 6 holds no
#                   listener); no local bouncer is right under upstream
#                   enforcement
#   banner          no "<run: ip addr...>" placeholder (BusyBox hostname has no
#                   -I); the site's address when it has a domain; ENROLLED only
#                   when enrolment succeeded; no hand-padded right border
#   alerts          an address on the site's own domain (its sending mailbox)
#                   is never the operator default; the summary says who gets
#                   alerts before the build
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
SH=${WASP_TEST_SH:-sh}

echo ""
echo "First boot: the installer runs in the background"
sed -n "/^cat > \"\$MNT\/etc\/local.d\/01-wordpress.start\" << 'LAUNCH'$/,/^LAUNCH$/p" "$REPO/lib/06-vars-and-payload-inject.sh" \
  | sed '1d;$d' > "$T/launch"
[ -s "$T/launch" ] || _f "launcher" "could not extract it from lib/06"
mkdir -p "$T/var/log" "$T/run" "$T/root"
sed -i "s#/var/log#$T/var/log#g; s#/run/#$T/run/#g; s#/root/#$T/root/#g" "$T/launch"
printf 'echo started >> %s/ran; sleep 3; echo finished >> %s/ran\n' "$T" "$T" > "$T/root/install-wordpress.sh"
s=$(date +%s); $SH "$T/launch"; rc=$?; e=$(( $(date +%s) - s ))
[ "$rc" = 0 ] && [ "$e" -le 1 ] && _p "the launcher returns at once (${e}s) while a 3s install runs, so OpenRC finishes the boot" || _f "background" "rc=$rc ${e}s"
sleep 1
[ -d "$T/run/wp-install.lock" ] && _p "the install holds its lock in /run while it runs" || _f "lock" "$(ls "$T/run")"
$SH "$T/launch"; sleep 0.5
[ "$(grep -c started "$T/ran" 2>/dev/null)" = 1 ] && _p "a second start while it runs does nothing" || _f "second start" "$(cat "$T/ran" 2>/dev/null)"
for i in 1 2 3 4 5 6 7 8; do grep -q finished "$T/ran" 2>/dev/null && break; sleep 0.5; done
sleep 0.5
grep -q finished "$T/ran" && [ ! -d "$T/run/wp-install.lock" ] && _p "it runs to the end and releases the lock" || _f "finish" "$(cat "$T/ran" 2>/dev/null); $(ls "$T/run")"
touch "$T/var/log/wp-install.done"; : > "$T/ran"; $SH "$T/launch"; sleep 0.5
[ ! -s "$T/ran" ] && _p "a finished install is not started again" || _f "done" "$(cat "$T/ran")"
grep -q 'exec sh /root/install-wordpress.sh' "$REPO/lib/06-vars-and-payload-inject.sh" && _f "the foreground exec is still there" "" || _p "no foreground exec left"

echo ""
echo "Clock sync is bounded"
I="$REPO/payload/install-wordpress.sh"
grep -q 'timeout 30 chronyd -q -t 20 ' "$I" && _p "chronyd -q has a limit of its own (-t 20) and timeout(1) around it" || _f "chrony" "$(grep -n 'chronyd -q' "$I")"
grep -q 'Clock not synchronised at install' "$I" && _p "a clock left unset is said" || _f "chrony warn" ""

echo ""
echo "Stage 10 checks"
S10="$REPO/payload/stages/10-security-tooling-and-validation.sh"
grep -q 'netstat -tlnp' "$S10" && _f "port 80 still asked of netstat" "" || _p "port 80 is not asked of netstat (no listener under Podman 6)"
grep -q 'podman port wordpress 80/tcp' "$S10" && _p "it is asked of Podman: is port 80 published to WordPress" || _f "podman port" ""
sed -n '/^case "\${CS_ENFORCEMENT:-local}" in$/,/^esac$/p' "$S10" > "$T/bn"
[ -s "$T/bn" ] && grep -q 'upstream)' "$T/bn" && grep -q '"0"' "$T/bn" \
  && _p "under upstream enforcement, no local bouncer is the pass" || _f "bouncer" "$(cat "$T/bn")"

echo ""
echo "The install banner"
sed -n '/^IP="\${VM_STATIC_IP:-}"$/,/^if \[ -n "\${WP_DOMAIN:-}" \]; then SITE=/p' "$S10" > "$T/ip"
mkdir -p "$T/b"; printf '#!/bin/sh\necho "2: eth0    inet 10.20.106.10/24 scope global eth0"\n' > "$T/b/ip"; chmod +x "$T/b/ip"
o=$(env PATH="$T/b:$PATH" VM_STATIC_IP= WP_DOMAIN=site.example $SH -c ". '$T/ip'; echo \"\$IP \$SITE\"")
[ "$o" = "10.20.106.10 https://site.example" ] && _p "the VM's address from ip(8), and the site's own address when it has a domain" || _f "ip" "$o"
o=$(env PATH="$T/b:$PATH" VM_STATIC_IP=10.0.0.5 WP_DOMAIN= $SH -c ". '$T/ip'; echo \"\$IP \$SITE\"")
[ "$o" = "10.0.0.5 http://10.0.0.5" ] && _p "the static address entered at install, when there is one" || _f "static" "$o"
grep -v '^[[:space:]]*#' "$S10" | grep -q '<run: ip addr' && _f "the placeholder is still there" "" || _p "no '<run: ip addr ...>' placeholder"
grep -v '^[[:space:]]*#' "$S10" | grep -q 'hostname -I' && _f "hostname -I (not in BusyBox) is still used" "" || _p "no hostname -I"
grep -q 'if \[ "\${CS_ENROLLED:-0}" = 1 \]; then' "$S10" && grep -q '^    CS_ENROLLED=1$' "$S10" \
  && _p "ENROLLED only when enrolment succeeded; a failed one says so" || _f "enrolled" ""
_ragged=$(sed -n '/echo "╔════/,/echo "╚════/p' "$S10" | grep -c '^echo "║.*║"$')
[ "$_ragged" = 0 ] && _p "no content line carries a hand-padded right border" || _f "border" "$_ragged lines"

echo ""
echo "Alerts default"
mkdir -p "$T/sec" "$T/state" "$T/ab"
printf '#!/bin/sh\nexit 0\n' > "$T/ab/logger"; chmod +x "$T/ab/logger"
_al() { env PATH="$T/ab:$PATH" WASP_SECRETS_DIR="$T/sec" WASP_ALERTS_STATE="$T/state" "$@" $SH "$REPO/payload/bin/wasp-alerts.sh" setup --quiet >/dev/null 2>&1; sed -n 's/^to = //p' "$T/sec/alerts.ini" 2>/dev/null; }
if [ "$(id -u)" = 0 ]; then
  printf 'user = alerts@site.example\n' > "$T/sec/smtp.ini"; rm -f "$T/sec/alerts.ini"
  o=$(_al WP_DOMAIN=www.site.example NOTIFY_EMAIL= WP_ADMIN_EMAIL=)
  [ -z "$o" ] && _p "the relay login on the site's own domain is not taken as the operator" || _f "own domain" "$o"
  printf 'user = ops@msp.example\n' > "$T/sec/smtp.ini"; rm -f "$T/sec/alerts.ini"
  o=$(_al WP_DOMAIN=site.example NOTIFY_EMAIL= WP_ADMIN_EMAIL=)
  [ "$o" = ops@msp.example ] && _p "a relay login elsewhere still is, as before" || _f "elsewhere" "$o"
  rm -f "$T/sec/alerts.ini"
  o=$(_al WP_DOMAIN=site.example NOTIFY_EMAIL= WP_ADMIN_EMAIL=me@msp.example)
  [ "$o" = me@msp.example ] && _p "the operator address given at install comes first" || _f "given" "$o"
else
  _p "(not root: the alerts default is checked statically)"
fi
grep -q 'case "\$_u" in \*"@\${_d}"' "$REPO/payload/bin/wasp-alerts.sh" && _p "wasp-alerts.sh refuses the site's own domain as a default" || _f "static alerts" ""
grep -q '"Alerts to:"' "$REPO/lib/01-interactive-setup.sh" && _p "the install summary says who gets alerts, or that nobody does" || _f "summary" ""

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
