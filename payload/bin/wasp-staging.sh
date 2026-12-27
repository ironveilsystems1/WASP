#!/bin/sh
# =============================================================================
# wasp-staging.sh — turn a clone of this VM into a staging copy
# =============================================================================
#   wasp-staging.sh make <hostname> <address/bits> <gateway> [--yes]
#                    on the CLONE, with its network cable still unplugged
#   wasp-staging.sh check      is this a staging copy, and is it a quiet one?
#
# A clone wakes up as production: the same address, the same scheduled mails and
# renewals, the same off-site folder, the same name in the SIEM. The first
# minutes with a network do the harm: customers get mail twice, and production's
# newest off-site backup is overwritten by the copy's.
#
# So `make` runs only while the network cable is unplugged (link_down=1 in
# Proxmox). That is also what keeps it off production by mistake: production has
# a cable. The whole recipe, from the clone on: docs/manual/14-many-sites.md.
#
# It leaves a marker, /etc/wp-install/staging. While it is there WASP's own jobs
# send nothing (mail, off-site, Hive, WordPress's scheduled jobs), and
# 12-wasp-staging.php stops WordPress from mailing, from calling anything but
# WordPress.org, and from being indexed. Nothing removes the marker: a staging
# copy is thrown away, not promoted.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
R="${WASP_ROOT:-}"; ETC="$R/etc/wp-install"; SEC="$R/home/wpuser/wp/secrets"
MARK="$ETC/staging"; B="${WASP_BIN:-/usr/local/bin}"
_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1" >&2; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_plugged() { for _c in "${WASP_SYS_NET:-/sys/class/net}"/eth*/carrier; do [ "$(cat "$_c" 2>/dev/null)" = 1 ] && return 0; done; return 1; }
_old_host() { sed -n 's/^WP_DOMAIN=//p' "$ETC/vars.sh" 2>/dev/null | tr -d "\"'" | tail -1; }
_ip4() { printf '%s' "$1" | awk -F . 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i > 255) exit 1 }'; }

_make() {
  _h="${1:-}" _a="${2:-}" _g="${3:-}" _y="${4:-}"
  case "$_h" in ''|-*|.*|*[!a-z0-9.-]*|*..*) echo "Usage: wasp-staging.sh make <hostname> <address/bits> <gateway> [--yes]" >&2; return 2 ;; esac
  case "$_a" in */[1-9]|*/[12][0-9]|*/3[0-2]) : ;; *) _bad "Give the address with its bits, such as 10.20.20.99/24"; return 2 ;; esac
  _ip4 "${_a%/*}" && _ip4 "$_g" || { _bad "That is not an IPv4 address and a gateway."; return 2; }
  [ -r "$ETC/vars.sh" ] || { _bad "This is not a WASP VM."; return 1; }
  if [ -e "$MARK" ]; then _bad "This is a staging copy already ($(cat "$MARK")). Throw it away and clone again."; return 1; fi
  if _plugged; then
    _bad "The network cable is plugged in, so this may be production. Nothing was changed."
    echo "     On the CLONE only, on the Proxmox host:  qm set <clone> --net0 <its net0 line>,link_down=1" >&2
    return 1
  fi
  _o=$(_old_host); [ -n "$_o" ] || { _bad "This VM's site address is not recorded (WP_DOMAIN)."; return 1; }
  _o=${_o#www.}
  [ "$_h" != "$_o" ] && [ "$_h" != "www.$_o" ] || { _bad "$_h is production's own name. Give the copy another."; return 1; }
  _if="$R/etc/network/interfaces"
  grep -qE '^[[:space:]]*address ' "$_if" 2>/dev/null || { _bad "No fixed address in /etc/network/interfaces: set the copy's address by hand first."; return 1; }
  [ "$(awk '$1 == "address" { sub(/\/.*/, "", $2); print $2; exit }' "$_if")" != "${_a%/*}" ] || { _bad "${_a%/*} is production's address."; return 1; }
  echo "  This copy of $_o becomes $_h at $_a."
  echo "  It forgets where backups, mail and reports go. Production is not touched."
  if [ "$_y" != --yes ]; then printf '  Type STAGING to go on: '; read -r _c || _c=""; [ "$_c" = STAGING ] || { echo "  Nothing was changed."; return 1; }; fi

  # First what stops it from acting for production. Everything after may fail.
  mkdir -p "$SEC"; printf '%s of %s, made %s\n' "$_h" "$_o" "$(date -u +%Y-%m-%d)" > "$MARK" && cp "$MARK" "$SEC/staging" && chmod 644 "$MARK" "$SEC/staging" || { _bad "The marker could not be written. Leave the cable unplugged."; return 1; }
  rm -f "$ETC/offsite.conf" "$ETC/offsite-key" "$ETC/offsite-key.pub" "$ETC/rclone.conf" "$ETC/hive.conf" "$ETC/hive.token" "$ETC/heartbeat.conf" "$SEC/smtp.ini" "$SEC/smtp.php"
  [ ! -e "$ETC/offsite.conf" ] && [ ! -e "$ETC/hive.token" ] && [ ! -e "$SEC/smtp.ini" ] && _ok "Off-site backups, Hive, heartbeat and mail: their addresses and passwords are gone from this copy" || { _bad "Something of production's could not be removed. Leave the cable unplugged."; return 1; }
  podman rm -f wazuh-agent >/dev/null 2>&1; rc-update del wazuh-agent default >/dev/null 2>&1
  for _v in "$R"/var/ossec/etc/client.keys "$R"/etc/ossec/client.keys; do [ -e "$_v" ] && rm -f "$_v"; done
  _ok "No SIEM agent: it would report under production's name"

  _bad_n=0
  printf '%s\n' "${_h%%.*}" > "$R/etc/hostname"; [ -n "$R" ] || hostname "${_h%%.*}" 2>/dev/null
  cp "$_if" "$_if.production"
  awk -v a="$_a" -v g="$_g" '
    $1 == "address" && !d { sub(/address.*/, "address " a); d = 1 }
    $1 == "netmask" { next }
    $1 == "gateway" && !e { sub(/gateway.*/, "gateway " g); e = 1 }
    { print }' "$_if.production" > "$_if" && _ok "Address: $_a" || _bad_n=1
  rm -f "$R"/etc/ssh/ssh_host_*; ssh-keygen -A ${R:+-f "$R"} >/dev/null 2>&1 && _ok "New SSH host keys" || { _warn "New SSH host keys could not be made:  doas ssh-keygen -A"; _bad_n=1; }
  _oe=$(printf '%s' "$_o" | sed 's/[.]/\\./g')
  for _f in "$ETC/vars.sh" "$ETC/wp-run-extra.env"; do [ -f "$_f" ] && sed -i "s#\(^\|[^A-Za-z0-9.-]\)\(www\.\)\{0,1\}${_oe}\(\$\|[^A-Za-z0-9.-]\)#\1${_h}\3#g" "$_f"; done
  _img=$(podman inspect wordpress --format '{{.ImageName}}' 2>/dev/null) || _img=""
  if [ -n "$_img" ] && podman rm -f wordpress >/dev/null 2>&1 && "$B/wasp-wp-run.sh" --image "$_img" >/dev/null 2>&1; then _ok "WordPress runs as $_h"
  else _warn "The WordPress container was not made again; the next start of the VM does it."; _bad_n=1; fi
  _n=0
  for _s in "https://www.$_o" "http://www.$_o" "https://$_o" "http://$_o"; do
    "$B/wasp-wp.sh" search-replace "$_s" "https://$_h" --all-tables-with-prefix --skip-columns=guid --quiet >/dev/null 2>&1 || _n=1
  done
  [ "$_n" = 0 ] && _ok "Links in the content point to $_h" || { _warn "Links in the content still point to $_o:  doas wasp-wp search-replace 'https://$_o' 'https://$_h' --all-tables-with-prefix --skip-columns=guid"; _bad_n=1; }
  "$B/wp-rotate-secrets.sh" salts >/dev/null 2>&1 && _ok "New login keys: a session on production is none here" || { _warn "Login keys not changed:  doas wp-rotate-secrets.sh salts"; _bad_n=1; }
  _ev="$B/wasp-event.sh"; [ -x "$_ev" ] && "$_ev" vm.staging medium "This VM is now a staging copy: $_h" >/dev/null 2>&1
  echo ""
  [ "$_bad_n" = 0 ] || _warn "Not all of it worked: do the lines marked ⚠ first."
  echo "  Now:  1. doas poweroff    2. on the Proxmox host, plug the cable in    3. start it"
  echo "        4. doas wasp-staging.sh check    5. in the proxy, let only your own addresses reach $_h"
  echo "  Payment, booking and newsletter plugins still hold production's keys. WordPress cannot"
  echo "  call them from here, but put them in test mode before you try a purchase in a browser."
  return "$_bad_n"
}

_check() {
  if [ ! -e "$MARK" ]; then echo "  This is not a staging copy."; return 0; fi
  echo "  A staging copy: $(cat "$MARK")"; _r=0
  for _f in offsite.conf offsite-key rclone.conf hive.conf hive.token heartbeat.conf; do [ -e "$ETC/$_f" ] && { _bad "/etc/wp-install/$_f is back: this copy can write where production writes"; _r=1; }; done
  [ -e "$SEC/smtp.ini" ] && { _bad "Mail is set up: this copy can write to customers"; _r=1; }
  [ "$_r" = 0 ] && _ok "No way to production's off-site backups, Hive or mail"
  if [ -e "$SEC/staging" ] && [ -f "$R/home/wpuser/wp/html/wp-content/mu-plugins/12-wasp-staging.php" ]; then _ok "WordPress sends no mail, calls only WordPress.org and is hidden from search engines"
  else _bad "WordPress does not know that this is a staging copy"; _r=1; fi
  podman ps --format '{{.Names}}' 2>/dev/null | grep -qx wazuh-agent && { _bad "A SIEM agent is running"; _r=1; }
  return "$_r"
}

case "${1:-check}" in
  make)  shift; _make "$@" ;;
  check|status) _check ;;
  *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
