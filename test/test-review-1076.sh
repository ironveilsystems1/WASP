#!/usr/bin/env bash
# shellcheck disable=SC2016
# test-review-1076.sh — what an outside reading of 10.76 found, with real packets (10.77)
#
# The firewall that lib/03 writes is loaded into network namespaces: a "container"
# sends through the VM to a "relay", another mail server and a hypervisor. Then the
# 10.77 step on the file older VMs have. Then the plugin gate, the restore drill's
# key and the egress test, with stand-ins for wp-cli, age and podman.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
echo ""; echo "Findings of an outside review (10.77)"
_render() { # smtp host, restrict egress
  bash -c 'msg_ok(){ :; }; msg_warn(){ :; }; msg_info(){ :; }; msg_error(){ :; }; _ssv(){ printf "%s" "$1"; }
    getent(){ [ "$2" = relay.example ] && echo "203.0.113.7 STREAM x"; }; sleep(){ :; }
    WASP_ROLE=wordpress SSH_CIDR="" WEB_CIDR="" PROXY_IP="" ADMIN_CIDR="" ALLOWED_ADMIN_IP="" SMTP_HOST="$2" RESTRICT_EGRESS="$3" EGRESS_PROXY=1
    CS_ENFORCEMENT=local VM_DNS="192.0.2.1" WP_ADMIN_SLUG="" TMPDIR=/tmp REPO_DIR="$1" SCRIPT_DIR="$1"
    f(){ . "$1/lib/03-dynamic-configs.sh"; }; f "$1" >/dev/null 2>&1; printf "%s\n" "$NFT_CONF"' _ "$REPO" "$1" "$2" | grep -v '^include'
}
_old() { # the file a VM built before 10.77 has
  awk '/8006, 8007, 3128, 5900-5999 \} limit rate/ { match($0, /^[ \t]*/); print substr($0, 1, RLENGTH) "ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } tcp dport { 8006, 8007, 3128, 5900-5999 } counter log prefix \"nft-drop-pve-mgmt \" level warn limit rate 5/minute drop"; next }
       /8006, 8007, 3128, 5900-5999 \} counter drop/ { next } { print }' "$1" | sed 's/ip daddr { 0.0.0.0 } tcp/tcp/'
}
_render "" 0 > "$T/none.nft"; _render nowhere.example 0 > "$T/dns.nft"; _render relay.example 0 > "$T/relay.nft"
_old "$T/none.nft" > "$T/old.nft"; _old "$T/relay.nft" > "$T/oldrelay.nft"

if [ "$(id -u)" = 0 ] && command -v nft >/dev/null && command -v ip >/dev/null && unshare -n true 2>/dev/null; then
  A="w77a$$"; C="w77c$$"; H="w77h$$"
  trap 'ip netns del $A 2>/dev/null; ip netns del $C 2>/dev/null; ip netns del $H 2>/dev/null; rm -rf "$T"' EXIT
  if ip netns add $A 2>/dev/null && ip netns add $C && ip netns add $H; then
    ip link add v1 netns $A type veth peer name eth0 netns $C; ip link add eth0 netns $A type veth peer name v2 netns $H
    ip -n $A addr add 10.89.10.1/24 dev v1; ip -n $C addr add 10.89.10.3/24 dev eth0
    ip -n $A addr add 10.0.0.2/24 dev eth0; ip -n $H addr add 10.0.0.1/24 dev v2
    for x in 203.0.113.7 203.0.113.66 10.89.20.9; do ip -n $H addr add $x/32 dev lo; done
    for n in $A $C $H; do ip -n $n link set lo up; done; ip -n $A link set v1 up; ip -n $A link set eth0 up; ip -n $C link set eth0 up; ip -n $H link set v2 up
    ip -n $C route add default via 10.89.10.1; ip -n $H route add 10.89.10.0/24 via 10.0.0.2; ip -n $A route add 203.0.113.0/24 via 10.0.0.1
    ip netns exec $A sysctl -qw net.ipv4.ip_forward=1
    ip netns exec $H python3 -c '
import socket,threading,time
for p in (587,8006):
    s=socket.socket(); s.setsockopt(1,2,1); s.bind(("0.0.0.0",p)); s.listen(99)
    threading.Thread(target=lambda s=s:[s.accept() for _ in iter(int,1)],daemon=True).start()
time.sleep(600)' & SRV=$!
    sleep 1
    _n() { # namespace, address, port, tries -> how many got through
      ip netns exec "$1" python3 -c '
import socket,sys
n=0
for i in range(int(sys.argv[3])):
    c=socket.socket(); c.settimeout(.25)
    try: c.connect((sys.argv[1],int(sys.argv[2]))); n+=1
    except OSError: pass
    c.close()
print(n)' "$2" "$3" "$4"; }
    _load() { ip netns exec $A nft flush ruleset; ip netns exec $A nft -f "$1" 2>"$T/err" || _f "does not load: $1" "$(head -3 "$T/err")"; }
    _load "$T/old.nft"; o=$(_n $A 10.0.0.1 8006 12); m=$(_n $C 203.0.113.66 587 2)
    [ "$o" -gt 0 ] && [ "$m" -gt 0 ] && _p "the old rules: $o of 12 connections reach the hypervisor, and mail goes to any host" || _f "the old fault is not reproduced here" "$o $m"
    _load "$T/none.nft"; o=$(_n $A 10.0.0.1 8006 12); m=$(_n $C 203.0.113.66 587 2)
    [ "$o" = 0 ] && _p "management ports: none of 12 gets through" || _f "management port" "$o of 12"
    [ "$m" = 0 ] && _p "no relay: no mail leaves" || _f "no relay" "$m"
    _load "$T/dns.nft"; [ "$(_n $C 203.0.113.66 587 2)" = 0 ] && _p "the relay's name does not resolve: closed, as the installer says" || _f "dns failure leaves mail open"
    _load "$T/relay.nft"; [ "$(_n $C 203.0.113.7 587 2)" = 2 ] && [ "$(_n $C 203.0.113.66 587 2)" = 0 ] && _p "a relay: mail reaches it, and no other server" || _f "relay pin" "$(_n $C 203.0.113.7 587 1) $(_n $C 203.0.113.66 587 1)"
    [ "$(_n $A 203.0.113.7 587 1)" = 1 ] && _p "...and the VM's own alerts still get out" || _f "host mail"
    ip netns exec $A nft list chain inet filter forward | grep -q 'ip daddr != { 10.89.10.0/24, 10.89.20.0/24 } tcp dport' && _p "Squid's port on the containers' own network is left out of the management rule" || _f "squid port"
    # the upgrade step, on a live ruleset
    printf 'SMTP_HOST=""\n' > "$T/vars"; for SHX in sh "${BB:+$BB sh}"; do [ -n "$SHX" ] || continue
      cp "$T/old.nft" "$T/f.nft"; rm -f "$T/f.nft.pre-10.77"; _load "$T/f.nft"
      out=$(ip netns exec $A env WASP_ROOT="$T/r" WASP_NFT_LIVE=1 WASP_NFT_FILE="$T/f.nft" WASP_VARS="$T/vars" $SHX "$REPO/payload/upgrade/hooks/10.77.sh" 2>&1)
      [ "$(_n $A 10.0.0.1 8006 12)$(_n $C 203.0.113.66 587 2)" = 00 ] && cmp -s "$T/f.nft.pre-10.77" "$T/old.nft" && _p "${SHX##*/}: the upgrade step closes both on a running VM and keeps the old file" || _f "hook" "$out"
      out=$(ip netns exec $A env WASP_ROOT="$T/r" WASP_NFT_LIVE=1 WASP_NFT_FILE="$T/f.nft" WASP_VARS="$T/vars" $SHX "$REPO/payload/upgrade/hooks/10.77.sh" 2>&1)
      printf '%s' "$out" | grep -q 'already right' && _p "${SHX##*/}: ...and does nothing the second time" || _f "twice" "$out"
    done
    cp "$T/old.nft" "$T/f.nft"; _load "$T/f.nft"; _n $C 203.0.113.66 587 1 >/dev/null
    out=$(ip netns exec $A env WASP_ROOT="$T/r" WASP_NFT_LIVE=1 WASP_NFT_FILE="$T/f.nft" WASP_VARS="$T/vars" sh "$REPO/payload/upgrade/hooks/10.77.sh" 2>&1)
    printf '%s' "$out" | grep -q 'something uses that' && [ "$(_n $C 203.0.113.66 587 1)" = 1 ] && _p "mail that is in use without a relay is not cut off, and said" || _f "used" "$out"
    cp "$T/oldrelay.nft" "$T/f.nft"; _load "$T/f.nft"
    out=$(ip netns exec $A env WASP_ROOT="$T/r" WASP_NFT_LIVE=1 WASP_NFT_FILE="$T/f.nft" WASP_VARS="$T/vars" sh "$REPO/payload/upgrade/hooks/10.77.sh" 2>&1)
    [ "$(_n $C 203.0.113.7 587 1)$(_n $C 203.0.113.66 587 1)$(_n $A 10.0.0.1 8006 12)" = 100 ] && _p "a VM with its relay pinned keeps it" || _f "pinned" "$out"
    kill $SRV 2>/dev/null; wait $SRV 2>/dev/null
  else echo "  SKIPPED: no named network namespaces here"; fi
else echo "  SKIPPED: the packet half needs root, nft, ip and namespaces"; trap 'rm -rf "$T"' EXIT; fi

# ── the plugin gate ──
_suite() { L=$1; SH=$2; PP=$3; D="$T/$L"; mkdir -p "$D/bin" "$D/plugins"
  cat > "$D/bin/podman" <<P
#!$SH
case "\$1" in ps) echo wordpress; exit 0 ;; esac
case "\$*" in
  *"exec wordpress cat"*) cat "$D/hello" ;;
  *"core version"*) echo 7.2 ;;
  *"is-installed two-factor"*) [ -d "$D/plugins/two-factor" ] ;;
  *"plugin install two-factor"*) mkdir -p "$D/plugins/two-factor"; echo "Success: Installed 1 of 1 plugins." ;;
  *"core verify"*) echo "Success: WordPress installation verifies against checksums." ;;
  *"verify-checksums"*) cat "$D/sum"; exit \$(cat "$D/sumrc") ;;
  *"plugin activate"*) [ -e "$D/noact" ] && { echo "Fatal error"; exit 1; }; touch "$D/active" ;;
  *"is-active"*) [ -e "$D/active" ] ;;
  *) exit 0 ;;
esac
P
  chmod +x "$D/bin/podman"
  _i() { rm -f "$D/active"; [ "${1:-}" = keep ] && shift || rm -rf "$D/plugins/two-factor"; out=$(env PATH="$D/bin:$PP" WP_PLUGIN_DIR="$D/plugins" WASP_QUARANTINE="$D/q" "$SH" "$REPO/payload/bin/wp-plugins.sh" install two-factor --activate "$@" 2>&1); rc=$?; }
  echo "Success: Verified 1 of 1 plugins." > "$D/sum"; echo 0 > "$D/sumrc"; _i
  [ $rc = 0 ] && [ -e "$D/active" ] && _p "$L: a verified plugin is activated" || _f "$L: verified" "$rc $out"
  printf 'plugin_name\tfile\tmessage\ntwo-factor\ttwo-factor.php\tChecksum does not match\nError: No plugins verified (1 failed).\n' > "$D/sum"; echo 1 > "$D/sumrc"; _i
  [ $rc = 1 ] && [ ! -e "$D/active" ] && [ ! -d "$D/plugins/two-factor" ] && ls "$D"/q/plugin-two-factor-*/two-factor >/dev/null 2>&1 && _p "$L: a changed download is not activated, and leaves the site's folder" || _f "$L: mismatch" "$rc $out"
  mkdir -p "$D/plugins/two-factor"; _i keep
  [ $rc = 1 ] && [ ! -e "$D/active" ] && [ -d "$D/plugins/two-factor" ] && printf '%s' "$out" | grep -q 'Not activated' && _p "$L: one that was already there is checked before it is switched on" || _f "$L: present" "$rc $out"
  printf 'Warning: Could not retrieve the checksums for version 9.9 of plugin two-factor, skipping.\nError: No plugins verified (1 skipped).\n' > "$D/sum"; _i
  [ $rc = 3 ] && printf '%s' "$out" | grep -q 'publishes no checksums' && _p "$L: no published list: said, and not activated" || _f "$L: none" "$rc $out"
  echo "Error: cURL error 28: timed out" > "$D/sum"; _i
  [ $rc = 3 ] && [ ! -e "$D/active" ] && ! printf '%s' "$out" | grep -q 'Checksums verified' && _p "$L: checksums that cannot be fetched are not called verified" || _f "$L: error" "$rc $out"
  _i --unverified; [ $rc = 0 ] && [ -e "$D/active" ] && _p "$L: ...and --unverified goes on knowingly" || _f "$L: unverified" "$rc $out"
  # the weekly check, on the three last lines WP-CLI really prints
  _w() { out=$(env WP_HTML_DIR="$D/html" PATH="$D/bin:$PP" WASP_QUARANTINE="$D/q" "$SH" "$REPO/payload/bin/wp-plugins.sh" verify 2>&1); rc=$?; }
  printf 'Success: Verified 15 of 16 plugins (1 skipped).\n' > "$D/sum"; echo 0 > "$D/sumrc"; _w
  [ $rc = 0 ] && printf '%s' "$out" | grep -q '15 of 16 plugin' && _p "$L: weekly check: 15 of 16, one skipped" || _f "$L: weekly ok" "$rc $out"
  printf 'plugin_name\tfile\tmessage\ncontact-form-7\twp-contact-form-7.php\tChecksum does not match\nError: Only verified 9 of 22 plugins (1 failed, 12 skipped).\n' > "$D/sum"; echo 1 > "$D/sumrc"; _w
  [ $rc = 1 ] && printf '%s' "$out" | grep -q 'contact-form-7.*does not match' && ! printf '%s' "$out" | grep -q 'PASS.*plugin' && _p "$L: weekly check: one changed plugin is a failure, by name (was '0 of 0, PASS')" || _f "$L: weekly changed" "$rc $out"
  mkdir -p "$D/html/wp-content/plugins"; printf 'http://a\n' > "$D/html/wp-content/plugins/hello.php"; printf 'https://a\n' > "$D/hello"
  printf 'plugin_name\tfile\tmessage\nhello\thello.php\tChecksum does not match\nError: Only verified 5 of 8 plugins (1 failed, 2 skipped).\n' > "$D/sum"; _w
  [ $rc = 0 ] && printf '%s' "$out" | grep -q 'only two links differ' && _p "$L: weekly check: an older Hello Dolly is a note, not an alarm" || _f "$L: hello" "$rc $out"
  echo 'evil();' >> "$D/html/wp-content/plugins/hello.php"; _w; [ $rc = 1 ] && _p "$L: ...and a changed one is an alarm" || _f "$L: hello changed" "$rc $out"
  printf 'Error: No plugins verified (1 failed).\n' > "$D/sum"; _w; [ $rc = 1 ] && _p "$L: weekly check: ...also when none is left that verifies" || _f "$L: weekly none" "$rc $out"
  echo "Error: cURL error 28: timed out" > "$D/sum"; _w; [ $rc = 1 ] && printf '%s' "$out" | grep -q 'could NOT be checked' && _p "$L: weekly check: WordPress.org not reached is not a pass" || _f "$L: weekly offline" "$rc $out"
  echo "Success: Verified 1 of 1 plugins." > "$D/sum"; echo 0 > "$D/sumrc"; touch "$D/noact"; _i
  [ $rc = 1 ] && printf '%s' "$out" | grep -q 'NOT active after' && _p "$L: a failed activation is a failure (two-factor was recorded as done)" || _f "$L: activation" "$rc $out"; rm -f "$D/noact"
}
_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
if [ -n "$BB" ]; then mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; _suite busybox "$T/bb/sh" "$T/bb"; fi

# ── the installer: unlisted files, and the mark on the VM ──
_x=$(sed -n '/^  extra=\$( cd/,/MANIFEST.sha256 - )$/p' "$REPO/install.sh")
mkdir -p "$T/rel/lib" "$T/rel/payload"; echo a > "$T/rel/lib/a"; (cd "$T/rel" && sha256sum lib/a > MANIFEST.sha256)
_e() { ( dir="$T/rel"; eval "$_x"; printf '%s' "$extra" ); }
[ -n "$_x" ] && [ -z "$(_e)" ] && _p "a release with only listed files passes" || _f "clean release" "$(_e)"
echo b > "$T/rel/payload/planted"; ln -s /etc/passwd "$T/rel/lib/link"
[ "$(_e | sort | tr '\n' ' ')" = "lib/link payload/planted " ] && _p "a file or link the manifest does not list is found" || _f "extra" "$(_e)"
grep -q 'Continue anyway' "$REPO/install.sh" && _f "a key mismatch is still a question" || _p "a key that differs from DNS stops the install"
mkdir -p "$T/mnt/etc/wp-install"
( MNT="$T/mnt"; WASP_UNVERIFIED_REASON='a "b"'; msg_warn(){ :; }; msg_error(){ exit 1; }; eval "$(sed -n '/^if \[\[ -n "\${WASP_UNVERIFIED_REASON/,/^fi$/p' "$REPO/lib/06-vars-and-payload-inject.sh")" )
( . "$T/mnt/etc/wp-install/UNVERIFIED" && [ "$UNVERIFIED_REASON" = 'a b' ] ) && _p "an install without a checked signature marks the VM, not only the host" || _f "mark"

# ── the drill's key ──
grep -q '_dw/.k' "$REPO/payload/bin/wasp-offsite-backup.sh" && _f "the pasted key still goes to a file" || _p "a pasted backup key is not written to a file"
if command -v age-keygen >/dev/null; then
  age-keygen -o "$T/k" 2>/dev/null; echo hello | age -r "$(age-keygen -y "$T/k")" > "$T/x.age"
  _l=$(grep -o 'age -d -i - -o' "$REPO/payload/bin/wasp-offsite-backup.sh"); [ -n "$_l" ] && $_l "$T/out" "$T/x.age" < "$T/k" && [ "$(cat "$T/out")" = hello ] && _p "...and age takes it through a pipe" || _f "age pipe"
fi

# ── the egress test: no answer is not a refusal ──
_t_src=$(sed -n '/^  _say() { # expected/,/^  _ip4() /p' "$REPO/payload/bin/wasp-egress.sh")
_eg() { # exit, what curl prints, reachable from the VM -> "passed failed nottested" for: proxy deny, proxy allow, direct
  ( _pass=0; _fail=0; _skip=0; _PX=x; eval "$_t_src"; _rc=$1; _out=$2; _vm=$3
    podman() { printf '%s' "$_out"; return "$_rc"; }; _reach() { [ "$_vm" = 1 ]; }
    case "$4" in tpd) _tp deny a https://x/ ;; tph) _tp deny a http://x/ ;; tpa) _tp allow a https://x/ ;; td) _td a 192.0.2.1 443 podman exec x ;; esac >/dev/null
    echo "$_pass$_fail$_skip" ); }
_want() { _r=$(_eg "$2" "$3" "$4" "$5"); [ "$_r" = "$1" ] && _p "the egress test: $6" || _f "egress: $6" "$_r"; }
_want 100 56 "403 000" 1 tpd "the proxy's own 403 is a refusal"
_want 100 0 "000 403" 1 tph "...for a plain http address too"
_want 010 22 "200 403" 1 tpd "a site that answers 403 was reached: no refusal"
_want 010 60 "200 000" 1 tpd "a bad certificate means it got through"
_want 001 28 "000 000" 1 tpd "no answer from the proxy proves nothing"
_want 001 56 "503 000" 1 tpd "...nor does a proxy that cannot connect"
_want 001 127 "" 1 tpd "...nor a program that is not there"
_want 100 0 "200 200" 1 tpa "what is allowed passes"
_want 010 28 "200 000" 1 tpa "...and is a failure when it does not work"
_want 100 28 "" 1 td "past the proxy: silence, while the VM itself gets there, is the firewall"
_want 001 28 "" 0 td "...silence while the VM cannot get there either proves nothing"
_want 010 0 "" 1 td "...an answer is a hole"
_want 010 52 "" 1 td "...and so is an error that came from the other side"
_want 001 126 "" 1 td "...a probe that could not run is not tested"

echo ""; echo "  review 10.76: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
