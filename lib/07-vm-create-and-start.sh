#!/usr/bin/env bash
# 07-vm-create-and-start.sh — part of install.sh (host-side, runs on the Proxmox VE host).
# Enables OpenRC runlevels, disables cloud-init, unmounts the disk, creates and starts the Proxmox VM, waits for an IP, and prints the summary.
# Sourced by install.sh in order -- do not run this file directly; it
# depends on variables and functions (msg_*, TMPDIR, REPO_DIR, MNT, etc.)
# that install.sh and earlier lib files set up.


# ─ OpenRC runlevel symlinks ───────────────────────────────────────────────────
mkdir -p "$MNT/etc/runlevels/default"
for svc in local sshd networking; do
  [[ -f "$MNT/etc/init.d/$svc" ]] \
    && ln -sf "/etc/init.d/$svc" "$MNT/etc/runlevels/default/$svc" 2>/dev/null || true
done

# ─ Disable cloud-init ─────────────────────────────────────────────────────────
touch "$MNT/etc/cloud/cloud-init.disabled" 2>/dev/null || true
for s in cloud-init-local cloud-init cloud-config cloud-final; do
  rm -f "$MNT/etc/runlevels/"{default,boot,sysinit}"/$s" 2>/dev/null || true
done

# ─ Root filesystem modes (10.45) ──────────────────────────────────────────────
# Everything above ran under install.sh's umask 027. The files lib/05 writes
# for the guest's own use are set to the modes a distribution ships, and the
# result is checked: on the first 10.44 install /etc was 0750 and /etc/passwd
# 0640, so no user but root could resolve a name ("scp: unknown user 1000").
for _f in etc/hostname etc/hosts etc/resolv.conf etc/network/interfaces; do
  [[ -f "$MNT/$_f" ]] && chmod 644 "$MNT/$_f"
done
if ! _modes=$(wasp_alpine_root_modes_ok "$MNT"); then
  msg_error "The VM's root filesystem has modes ordinary users cannot read; the VM would not work as built:
${_modes}"
fi
msg_ok "Root filesystem modes: /etc and the account files readable, as Alpine ships them"

# ─ Unmount ────────────────────────────────────────────────────────────────────
# /proc and /dev were bind-mounted much earlier (right after the root
# password block) for the combined admin-account/doas/QEMU-agent chroot —
# see the comment there for why the mounts were left in place since then
# instead of being torn down and remounted a second time.
umount "$MNT/dev"  2>/dev/null || true
umount "$MNT/proc" 2>/dev/null || true
umount "$MNT" && _MNT=""
qemu-nbd --disconnect "$NBD" && _NBD=""
msg_ok "Injection complete"

# ── Create VM ─────────────────────────────────────────────────────────────────
msg_info "Creating VM ${VMID} (${HN})…"
# ── VM Notes ─────────────────────────────────────────────────────────────────
# Proxmox renders this field as Markdown, so it is the first thing anyone sees
# on the VM summary page — the right place for what an operator needs in the
# first five minutes and would otherwise go hunting for.
#
# The login URL especially: a VM once served "/<slug>-login" while the
# operator was visiting "/<slug>", and nothing on screen said which build was
# installed. That cost hours.
_wasp_vm_notes() {
  # The text is in payload/bin/wasp-pve-notes.sh, which also writes it anew for a
  # VM that has been upgraded (10.82). One copy, so the two cannot drift apart.
  local _site="${WP_DOMAIN:-$HN}"
  N_SITE="$_site" N_URL="${WP_SCHEME:-https}://${_site}/" N_LOGIN="${WP_SCHEME:-https}://${_site}/${WP_ADMIN_SLUG:-wp-login.php}" \
    N_BUILD="${WASP_VERSION:-unknown}" N_ALPINE="${ALPINE_VER}" N_DATE="$(date '+%Y-%m-%d')" \
    N_ADMINIP="${ADMIN_CIDR:-any} ${ALLOWED_ADMIN_IP:-}" N_PROXY="${PROXY_IP:-none}" N_ADMIN="${ADMIN_USER:-admin}" \
    N_IP="${VM_IP:-vm-ip}" N_VMID="${VMID}" sh "${REPO_DIR}/payload/bin/wasp-pve-notes.sh" render
}

qm create "$VMID" \
  --name        "$HN" \
  --memory      "$RAM" \
  --cores       "$CORES" \
  --sockets     1 \
  --cpu         host \
  --net0        "virtio,bridge=${BRIDGE}${VLAN}" \
  --scsihw      virtio-scsi-single \
  --ostype      l26 \
  --onboot      1 \
  --startup     "order=3,up=30" \
  --tablet      0 \
  --vga         serial0 \
  --serial0     socket \
  --boot        order=scsi0 \
  --agent       "enabled=1,fstrim_cloned_disks=1" \
  --description "$(_wasp_vm_notes)"
msg_ok "VM skeleton created"

msg_info "Importing disk to ${STORAGE}…"
qm importdisk "$VMID" "$WORK_IMG" "$STORAGE" ${DISK_FMT} 1>/dev/null
rm -f "$WORK_IMG"
msg_ok "Disk imported"

qm set "$VMID" --scsi0 "$DISK_OPTS" --boot order=scsi0 --serial0 socket 1>/dev/null
msg_ok "Disk attached"

# ── Proxmox backup job (10.45) ────────────────────────────────────────────────
# The job chosen at the questions. The VM is in the job from its first night;
# the VM itself records each backup through the guest agent (vars.sh carries
# PVE_BACKUP_* to stage 10, which runs wasp-offsite-backup.sh proxmox).
if [[ -n "${PVE_BACKUP_JOB:-}" ]]; then
  _pvr=0; _pvo=$(wasp_pve_backup_add "$PVE_BACKUP_JOB" "$VMID") || _pvr=$?
  case "$_pvr" in
    0) msg_ok "Backup: ${_pvo}" ;;
    2) msg_warn "Backup: ${_pvo}" ;;
    *) msg_warn "Backup: ${_pvo}. Add VM ${VMID} to a job by hand: Datacenter > Backup." ;;
  esac
  unset _pvo _pvr
fi

# ── Start VM ──────────────────────────────────────────────────────────────────
qm start "$VMID"
msg_ok "VM ${VMID} started"
_DESTROY_VM=0

# ── Wait for IP ───────────────────────────────────────────────────────────────
VM_MAC=$(qm config "$VMID" 2>/dev/null \
  | grep -m1 '^net0:' \
  | grep -oP '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' \
  | tr '[:upper:]' '[:lower:]') || VM_MAC=""

echo ""
if [[ "$NET_MODE" == "static" ]]; then
  echo -e "  ${YW}Static IP configured — confirming the VM boots (up to 30s)…${CL}"
else
  echo -e "  ${YW}Waiting up to 2 minutes for an IP address… (Ctrl-C to skip)${CL}"
fi
echo ""

VM_IP="${VM_STATIC_IP}" ELAPSED=0 AGENT=0
WAIT_CAP=120
[[ "$NET_MODE" == "static" ]] && WAIT_CAP=30
SPIN=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏'); SI=0

set +e
while (( ELAPSED < WAIT_CAP )); do
  if (( AGENT == 0 )) && qm agent "$VMID" ping &>/dev/null 2>&1; then
    AGENT=1; printf "\r  ${GN}✔${CL}  Guest agent online (%ds)\n" "$ELAPSED"
    if [[ "$NET_MODE" == "static" ]]; then
      printf "  ${GN}✔${CL}  Using configured static IP: ${BLD}%s${CL}\n" "$VM_IP"
      break
    fi
  fi
  if (( AGENT == 1 )) && [[ "$NET_MODE" != "static" ]]; then
    VM_IP=$(qm agent "$VMID" network-get-interfaces 2>/dev/null \
      | grep -oP '"ip-address":\s*"\K[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
      | grep -v '^127\.' | head -1) || VM_IP=""
    [[ -n "$VM_IP" ]] && { printf "\r  ${GN}✔${CL}  IP (agent): ${BLD}%s${CL}\n" "$VM_IP"; break; }
  fi
  if [[ -n "$VM_MAC" && "$NET_MODE" != "static" ]]; then
    VM_IP=$(ip -4 neigh show 2>/dev/null \
      | awk -v m="$VM_MAC" 'tolower($5)==m{print $1;exit}') || VM_IP=""
    [[ -n "$VM_IP" ]] && { printf "\r  ${GN}✔${CL}  IP (ARP):   ${BLD}%s${CL}\n" "$VM_IP"; break; }
  fi
  printf "\r  ${SPIN[$SI]}  Booting… %ds " "$ELAPSED"
  SI=$(( (SI+1) % ${#SPIN[@]} ))
  sleep 5; ELAPSED=$(( ELAPSED+5 ))
done
set -e

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
# A plain list, not a box (10.61): the box had a right-hand edge that every long
# value broke, and versions typed in by hand that went out of date.
_row() { printf '  %-14s %s\n' "$1" "$2"; }
_image_tag() { sed -n "s/^$1=[\"']*\([^\"' ]*\).*/\1/p" "${_WP_MAIN:-/dev/null}" 2>/dev/null | tail -1 | sed 's/@.*//;s/.*://'; }
_WP_MAIN="${TMPDIR:-}/install-wordpress.sh"
echo -e "  ${GN}${BLD}VM ${VMID} is created and started.${CL} It is still installing itself."
echo ""
_row "Name"       "${HN}  (${CORES} CPU, ${RAM} MB, ${DISK}, Alpine ${ALPINE_VER})"
_row "Address"    "${VM_IP:-not known yet: qm guest cmd ${VMID} network-get-interfaces}${VM_PREFIX:+/${VM_PREFIX}}${VM_MAC:+  (${VM_MAC})}"
if [[ "${ADMIN_USER_CREATED:-0}" -eq 1 ]]; then
  _row "SSH"      "${ADMIN_USER}@${VM_IP:-<address>}  ($([[ $DISABLE_PW_AUTH -eq 1 ]] && echo 'key only' || echo 'password'), from ${SSH_CIDR:-anywhere})"
else
  echo -e "  ${RD}⚠  The admin account was NOT created. Use: qm terminal ${VMID}${CL}"
fi
_row "Visitors"   "from ${WEB_CIDR:-anywhere}${PROXY_IP:+, through the proxy at ${PROXY_IP}}"
_row "wp-admin"   "from ${ADMIN_CIDR:-anywhere}${ALLOWED_ADMIN_IP:+ and ${ALLOWED_ADMIN_IP}}"
_row "Countries"  "$([[ "${GEOIP_ENABLED:-0}" == 1 ]] && echo "${GEOIP_MODE} (${GEOIP_WHITELIST:-$GEOIP_BLOCKLIST})" || echo 'all')"
_row "Inside"     "WordPress $(_image_tag WP_IMAGE), MariaDB $(_image_tag DB_IMAGE), CrowdSec $(_image_tag CROWDSEC_IMAGE), Squid"
echo ""
echo -e "  ${BLD}Next${CL}"
echo   "  1. Wait about 10 to 15 minutes. To watch:  qm terminal ${VMID}"
echo   "     sign in as root, then:  tail -f /var/log/wp-install.log"
if [[ -n "${WP_DOMAIN:-}" ]]; then
  echo "  2. Point ${WP_DOMAIN} at ${PROXY_IP:+the proxy, and the proxy at }${VM_IP:-this VM}"
  echo "  3. Finish WordPress at  ${WP_SCHEME}://${WP_DOMAIN}/wp-admin/install.php"
else
  echo "  2. Finish WordPress at  http://${VM_IP:-<address>}/wp-admin/install.php"
fi
[[ -n "${WP_ADMIN_SLUG}" ]] && echo "     After that the sign-in page is  /${WP_ADMIN_SLUG}"
printf "${CL}"
echo ""
wasp_support_links
echo ""

