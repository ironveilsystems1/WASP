#!/bin/sh
# =============================================================================
# pve-firewall-try.sh -- try Proxmox firewall rules without locking yourself out
# =============================================================================
# Runs on the Proxmox host, as root. DIR holds cluster.fw and host.fw.
#
#   sh pve-firewall-try.sh check DIR          changes nothing: what would they do?
#   sh pve-firewall-try.sh on DIR [MINUTES]   switch on; undone after 10 minutes unless kept
#   sh pve-firewall-try.sh keep               stop the undo: the rules stay
#   sh pve-firewall-try.sh undo               go back now
#
# WHY. Proxmox skips a rule it does not understand with one line in a log, and a
# rule that is missing can be the one that lets you in. "check" compiles the files
# with Proxmox's own tool in a private copy, and treats a skipped rule as an error.
# For the nftables firewall (nftables: 1 in host.fw). docs/PROXMOX-FIREWALL.md
# =============================================================================
set -u
PVE="${WASP_PVE_DIR:-/etc/pve}"; FW="${WASP_PVE_FW:-/usr/libexec/proxmox/proxmox-firewall}"
KEEP="${WASP_FW_STATE:-/root/.wasp-pve-firewall}"; NODE="${WASP_PVE_NODE:-$(hostname)}"; UNIT=wasp-fw-undo
_die() { echo "✗ $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || _die "Run as root on the Proxmox host"
_files() {
  D=$(cd "$1" 2>/dev/null && pwd) && [ -f "$D/cluster.fw" ] && [ -f "$D/host.fw" ] || _die "$1 needs cluster.fw and host.fw"
  grep -qE '^enable: *1' "$D/cluster.fw" || _die "cluster.fw does not say enable: 1, so nothing would be switched on"
  grep -qE '^nftables: *1' "$D/host.fw" || _die "host.fw does not say nftables: 1 (the older firewall ignores FORWARD rules)"
  [ -x "$FW" ] || _die "Proxmox's nftables firewall is not here:  apt install proxmox-firewall"
}
do_check() {
  _files "$1"; T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT; chmod 700 "$T"
  # A private copy of /etc/pve, seen by this one command only.
  cat > "$T/c.sh" <<'I'
set -e; cp -a "$PVE" "$T/pve"; mkdir -p "$T/pve/firewall" "$T/pve/nodes/$NODE"
cp "$D/cluster.fw" "$T/pve/firewall/"; cp "$D/host.fw" "$T/pve/nodes/$NODE/host.fw"
mount --bind "$T/pve" "$PVE"; "$FW" compile > "$T/out.json" 2> "$T/err"
I
  PVE=$PVE FW=$FW T=$T D=$D NODE=$NODE unshare -m --propagation private sh "$T/c.sh" || { cat "$T/err" 2>/dev/null; _die "Proxmox could not read the rules"; }
  if [ -s "$T/err" ]; then sed 's/^/  /' "$T/err"; _die "Proxmox would skip something (above). Correct it first"; fi
  "$FW" skeleton > "$T/s"
  unshare -n sh -c 'nft -f "$1/s" && nft -j -f "$1/out.json" && nft list table inet proxmox-firewall' _ "$T" > "$T/l" 2> "$T/e2" || { head -5 "$T/e2"; _die "The kernel refuses the rules"; }
  _c() { awk -v c="$1 {" 'index($0, c) { p = 1; next } p && /^\t}/ { exit } p' "$T/l" | sed 's/^[ \t]*/    /'; }
  echo ""; echo "  May always open SSH (22), the web page (8006) and consoles. This list is Proxmox's own:"
  _m=$(_c 'set v4-dc/management' | sed -n '/elements/,$p' | tr -d '\n' | sed 's/.*{//; s/}.*//; s/  */ /g'); echo "    ${_m:-nobody}"
  case "$_m" in */[0-9]|*/[12][0-9]|*/[0-9][!0-9]*|*/[12][0-9][!0-9]*) echo "    ⚠ A whole network. Set local_network in cluster.fw if you did not mean that" ;; esac
  echo "  Your rules, to the host:"; _c 'chain host-in'; _c 'chain cluster-in'
  echo "  Your rules, through the host:"; _c 'chain host-forward'; _c 'chain cluster-forward'; echo ""
  _c 'chain cluster-in' | grep -qx '    drop' || echo "  ⚠ policy_in is not DROP: what no rule names is let in"
  echo "✔ Proxmox accepts all of it. Nothing was changed"
}
do_on() {
  _min=${2:-10}; case "$_min" in ''|*[!0-9]*) _die "Minutes: a number" ;; esac; [ "$_min" -ge 2 ] || _min=2
  do_check "$1"; [ ! -e "$KEEP/undo.sh" ] || _die "An earlier try is still open: keep or undo first"
  mkdir -p "$KEEP" && chmod 700 "$KEEP" || exit 1; rm -f "$KEEP"/*.fw
  [ ! -f "$PVE/firewall/cluster.fw" ] || cp "$PVE/firewall/cluster.fw" "$KEEP/cluster.fw" || exit 1
  [ ! -f "$PVE/nodes/$NODE/host.fw" ] || cp "$PVE/nodes/$NODE/host.fw" "$KEEP/host.fw" || exit 1
  { echo '#!/bin/sh'; echo "K='$KEEP'; P='$PVE'; N='$NODE'"; cat <<'I'; } > "$KEEP/undo.sh"
if [ -f "$K/cluster.fw" ]; then cp "$K/cluster.fw" "$P/firewall/cluster.fw"; else rm -f "$P/firewall/cluster.fw"; fi
if [ -f "$K/host.fw" ]; then cp "$K/host.fw" "$P/nodes/$N/host.fw"; else rm -f "$P/nodes/$N/host.fw"; fi
if ! grep -qsE '^enable: *1' "$P/firewall/cluster.fw"; then
  sleep 12; nft delete table inet proxmox-firewall 2>/dev/null; nft delete table bridge proxmox-firewall-guests 2>/dev/null
fi
rm -f "$K/undo.sh"; logger -t wasp-fw "Proxmox firewall rules undone"
I
  systemctl reset-failed "$UNIT.service" 2>/dev/null
  systemd-run -q --unit="$UNIT" --on-active="${_min}min" /bin/sh "$KEEP/undo.sh" || { rm -f "$KEEP/undo.sh"; _die "The undo timer did not start, so nothing was switched on"; }
  # host.fw first: with cluster.fw alone, the older firewall would start.
  mkdir -p "$PVE/firewall"; cp "$D/host.fw" "$PVE/nodes/$NODE/host.fw" && cp "$D/cluster.fw" "$PVE/firewall/cluster.fw" || { systemctl stop "$UNIT.timer"; sh "$KEEP/undo.sh"; _die "Could not write the files; undone"; }
  echo ""; echo "  ON. It undoes itself in $_min minutes. Now, in a NEW window (this one stays open anyway):"
  echo "    1. open the web page   2. open SSH   3. open a site   4. everything your VPN reaches"
  echo "  All fine:  sh $0 keep"
}
case "${1:-}" in
  check) do_check "${2:-.}" ;;
  on)    do_on "${2:-.}" "${3:-}" ;;
  keep)  [ -e "$KEEP/undo.sh" ] || _die "Nothing to keep: no try is open, or it was undone already"
         systemctl stop "$UNIT.timer" && rm -f "$KEEP/undo.sh" && echo "✔ The rules stay. The files from before are in $KEEP" ;;
  undo)  [ -e "$KEEP/undo.sh" ] || _die "Nothing to undo"; systemctl stop "$UNIT.timer" 2>/dev/null; sh "$KEEP/undo.sh"; echo "✔ As before" ;;
  *) sed -n '5,10p' "$0" | sed 's/^# \{0,1\}//'; [ -n "${1:-}" ] && exit 2 || exit 0 ;;
esac
