#!/usr/bin/env bash
# test-pve-firewall-try.sh — trying Proxmox firewall rules with a way back (10.79)
#
# With stand-ins for Proxmox's tool and systemd: a skipped rule is an error, "on"
# starts the undo first, and undo gives back what was there, or nothing.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""; echo "Proxmox firewall, tried first (10.79)"
if [ "$(id -u)" != 0 ] || ! unshare -m true 2>/dev/null || ! unshare -n nft list tables >/dev/null 2>&1; then echo "  SKIPPED: needs root, namespaces and nft"; exit 0; fi
P="$T/pve"; mkdir -p "$P/nodes/n1" "$T/b" "$T/r"; cp "$REPO"/examples/proxmox-firewall/*.fw "$T/r/"
cat > "$T/fw" <<'I'
#!/bin/sh
if [ "$1" = skeleton ]; then
  net=10.0.0.0/24; [ ! -e "$TT/narrow" ] || net=127.0.0.1
  printf 'table inet proxmox-firewall {\n\tset v4-dc/management {\n\t\ttype ipv4_addr; flags interval; auto-merge\n\t\telements = { %s }\n\t}\n\tchain host-in {\n\t\ttcp dport 8006 accept\n\t}\n\tchain cluster-in {\n\t\tdrop\n\t}\n\tchain host-forward {\n\t}\n\tchain cluster-forward {\n\t\tdrop\n\t}\n}\n' "$net"
else
  # As Proxmox 9.3 words it.
  ! grep -q '^FORWARD.* -i ' "$WASP_PVE_DIR/nodes/n1/host.fw" || echo "WARN: skipping rule Rule {...}: cannot define interfaces for forward direction" >&2
  echo '{"nftables":[]}'
fi
I
cat > "$T/b/systemd-run" <<'I'
#!/bin/sh
echo "run $* cluster=$(ls "$WASP_PVE_DIR/firewall" 2>/dev/null)" >> "$TT/calls"; [ ! -e "$TT/notimer" ]
I
for c in systemctl logger sleep; do printf '#!/bin/sh\necho "%s $*" >> "$TT/calls"\n' $c > "$T/b/$c"; done
cat > "$T/b/nft" <<'I'
#!/bin/sh
case "$*" in "delete table"*) echo "nft $*" >> "$TT/calls" ;; *) exec "$NFT" "$@" ;; esac
I
chmod +x "$T/fw" "$T/b"/*; export TT="$T" NFT="$(command -v nft)"
t() { out=$(env PATH="$T/b:$PATH" WASP_PVE_DIR="$P" WASP_PVE_FW="$T/fw" WASP_FW_STATE="$T/st" WASP_PVE_NODE=n1 sh "$REPO/tools/pve-firewall-try.sh" "$@" 2>&1); rc=$?; }
t check "$T/r"; [ $rc = 0 ] && printf '%s' "$out" | grep -q 'A whole network' && printf '%s' "$out" | grep -q 'tcp dport 8006 accept' && [ ! -e "$P/firewall" ] && _p "check: shows the rules, warns about a whole network, changes nothing" || _f "check" "$out"
: > "$T/narrow"; t check "$T/r"; [ $rc = 0 ] && ! printf '%s' "$out" | grep -q 'A whole network' && _p "check: no warning when that list is one address" || _f "narrow" "$out"
cp -r "$T/r" "$T/bad"; sed -i 's/^FORWARD ACCEPT/& -i wt0/' "$T/bad/host.fw"; t on "$T/bad"; [ $rc != 0 ] && printf '%s' "$out" | grep -q 'would skip' && [ ! -e "$P/firewall/cluster.fw" ] && _p "a rule Proxmox would skip is an error, and nothing is switched on" || _f "skipped rule" "$out"
b=""; for e in 's/^enable: 1/enable: 0/ cluster' 's/^nftables: 1// host'; do set -- $e; cp "$T/r"/*.fw "$T/bad/"; sed -i "${e% *}" "$T/bad/${e##* }.fw"; t check "$T/bad"; [ $rc != 0 ] || b="$b $e"; done; [ -z "$b" ] && _p "rules that would do nothing, or for the older firewall, are refused" || _f "accepted" "$b"
: > "$T/notimer"; t on "$T/r"; [ $rc != 0 ] && [ ! -e "$P/firewall/cluster.fw" ] && [ ! -e "$T/st/undo.sh" ] && _p "no undo timer: not switched on" || _f "no timer" "$out"; rm "$T/notimer"
: > "$T/calls"; t on "$T/r" 5; [ $rc = 0 ] && grep -q 'on-active=5min.*cluster=$' "$T/calls" && cmp -s "$T/r/cluster.fw" "$P/firewall/cluster.fw" && cmp -s "$T/r/host.fw" "$P/nodes/n1/host.fw" && _p "on: the undo timer runs before the rules are there" || _f "on" "$out $(cat "$T/calls")"
t on "$T/r"; [ $rc != 0 ] && _p "a second try waits for the first" || _f "second try" "$out"
t undo; [ $rc = 0 ] && [ ! -e "$P/firewall/cluster.fw" ] && [ ! -e "$P/nodes/n1/host.fw" ] && grep -q 'nft delete table inet proxmox-firewall' "$T/calls" && _p "undo: no files before, none after, and the rules are unloaded" || _f "undo" "$out"
t on "$T/r"; t keep; [ $rc = 0 ] && [ ! -e "$T/st/undo.sh" ] && [ -e "$P/firewall/cluster.fw" ] && _p "keep: they stay" || _f "keep" "$out"
t keep; [ $rc != 0 ] && _p "keep, with nothing open, says so" || _f "keep twice" "$out"
cp -r "$T/r" "$T/r2"; echo '# new' >> "$T/r2/host.fw"; t on "$T/r2"; : > "$T/calls"; t undo; cmp -s "$T/r/host.fw" "$P/nodes/n1/host.fw" && ! grep -q 'nft delete' "$T/calls" && _p "undo of a change gives back the rules that were on, still on" || _f "undo change" "$(cat "$T/calls")"
echo ""; echo "  proxmox firewall: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
