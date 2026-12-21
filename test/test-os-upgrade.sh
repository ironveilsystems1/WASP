#!/usr/bin/env bash
# test-os-upgrade.sh — wasp-os-upgrade.sh (Alpine 3.24 -> 3.25) against stand-ins
#
# Every command that would change a real VM (apk, podman, rc-service, rc-update,
# reboot, nft) is a stub on PATH that records its arguments and answers from
# files the case sets up. The VM's files live under WASP_ROOT. Runs under the
# host sh and, when present, BusyBox sh (Alpine's shell).
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TOOL="$REPO/payload/bin/wasp-os-upgrade.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
_f() { echo "  [FAIL] $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /' | head -30; FAIL=$((FAIL + 1)); }

REPOS_STD='https://dl-cdn.alpinelinux.org/alpine/v3.24/main
https://dl-cdn.alpinelinux.org/alpine/v3.24/community'

_setup() { # dir shell
  W=$1; SH=$2; rm -rf "$W"; mkdir -p "$W/root/etc/apk" "$W/root/etc/crontabs" "$W/root/etc/wp-install" \
    "$W/root/boot" "$W/root/usr/local/bin" "$W/root/etc/containers/containers.conf.d" "$W/bin"
  printf '%s\n' "$REPOS_STD" > "$W/root/etc/apk/repositories"
  printf 'alpine-base\nlinux-virt\nlinux-lts\npodman\ncrun\n' > "$W/root/etc/apk/world"
  echo 3.24.4 > "$W/root/etc/alpine-release"
  echo '0 3 * * * apk update -q' > "$W/root/etc/crontabs/root"
  printf "WASP_VERSION='10.49'\nPVE_VMID='500'\n" > "$W/root/etc/wp-install/vars.sh"
  printf '[network]\nfirewall_driver = "nftables"\n' > "$W/root/etc/containers/containers.conf.d/10-netavark-nftables.conf"
  echo old > "$W/root/boot/vmlinuz-lts"; echo old > "$W/root/boot/initramfs-lts"
  printf 'LABEL lts\n  KERNEL /boot/vmlinuz-lts\n  INITRD /boot/initramfs-lts\n' > "$W/root/boot/extlinux.conf"
  echo sqlite > "$W/db"
  printf 'crowdsec\nmariadb\nsquid\nwordpress\n' > "$W/all"
  cp "$W/all" "$W/running"
  printf '#!%s\nexit 0\n' "$SH" > "$W/root/usr/local/bin/wp-health-check.sh"
  cat > "$W/bin/apk" <<EOF
#!$SH
echo "apk \$*" >> "$W/calls"
case "\$*" in
  "--repositories-file "*" update") exit 0 ;;
  "--repositories-file "*" upgrade --available --simulate")
     [ -f "$W/simfail" ] && { echo "ERROR: unable to select packages: trivy (no such package)"; exit 1; }
     echo "(1/3) Upgrading podman (5.8.11-r0 -> 6.2.1-r0)"; echo "(2/3) Upgrading linux-lts (6.12.60-r0 -> 6.18.5-r0)"; echo "(3/3) Upgrading busybox (1.37.0-r30 -> 1.38.1-r0)"; exit 0 ;;
  update) [ -f "$W/updfail" ] && exit 1; exit 0 ;;
  "upgrade --available")
     [ -f "$W/upgfail" ] && { echo "ERROR: something broke"; exit 1; }
     echo 3.25.0 > "$W/root/etc/alpine-release"
     if [ -f "$W/noboot" ]; then rm -f "$W/root/boot/vmlinuz-lts"; else echo new > "$W/root/boot/vmlinuz-lts"; fi
     exit 0 ;;
  "info -v linux-lts") echo "linux-lts: Linux lts kernel" ;;   # apk-tools 3: the description
  "info -v") if grep -q '^3.25' "$W/root/etc/alpine-release"; then k=6.18.5-r0; else k=6.12.60-r0; fi
             printf 'busybox-1.37.0-r30\nlinux-firmware-none-20260519-r0\nlinux-lts-%s\nlinux-virt-%s\npodman-5.8.11-r0\n' "\$k" "\$k" ;;
esac
exit 0
EOF
  cat > "$W/bin/podman" <<EOF
#!$SH
echo "podman \$*" >> "$W/calls"
case "\$*" in
  "info --format {{.Host.DatabaseBackend}}") cat "$W/db" ;;
  "system migrate --migrate-db") [ -f "$W/migfail" ] && exit 1; echo sqlite > "$W/db" ;;
  "ps -a --format {{.Names}}") cat "$W/all" ;;
  "ps --format {{.Names}}") cat "$W/running" ;;
  --version) echo "podman version 6.2.1" ;;
esac
exit 0
EOF
  for c in rc-service rc-update reboot logger; do
    printf '#!%s\necho "%s $*" >> "%s/calls"\nexit 0\n' "$SH" "$c" "$W" > "$W/bin/$c"
  done
  printf '#!%s\nprintf "table inet filter\\ntable inet netavark\\n"\n' "$SH" > "$W/bin/nft"
  printf '#!%s\necho 6.18.5-0-lts\n' "$SH" > "$W/bin/uname"
  printf '#!%s\necho "notify $*" >> "%s/calls"; cat "$3" > "%s/mail"\n' "$SH" "$W" "$W" > "$W/bin/notify"
  chmod +x "$W/bin/"* "$W/root/usr/local/bin/"*
}

_tool() { # args...  (stdin closed: not a terminal)
  env -i PATH="$W/bin:$PP" HOME="$W" TMPDIR="$W" WASP_ROOT="$W/root" WASP_OS_NEED_MB=1 WASP_OS_NEED_BOOT_MB=1 \
    WASP_OS_WAIT=0 WASP_NOTIFY="$W/bin/notify" "$SH" "$TOOL" "$@" < /dev/null > "$W/out" 2>&1
  echo $?
}

_suite() { # label shell path
  L=$1; SH=$2; PP=$3; W="$T/$L"

  _setup "$W" "$SH"; cp "$W/root/etc/apk/repositories" "$W/before"
  rc=$(_tool check)
  [ "$rc" = 0 ] && cmp -s "$W/before" "$W/root/etc/apk/repositories" && grep -q 'would change 3 packages' "$W/out" \
    && grep -q 'podman (5.8.11-r0 -> 6.2.1-r0)' "$W/out" && ! grep -q 'upgrade --available$' "$W/calls" \
    && grep -q 'qm snapshot 500 pre-alpine-3.25' "$W/out" \
    && _p "$L: check reads 3.25's changes with a temporary file and changes nothing" || _f "$L: check" "rc=$rc $(cat "$W/out")"
  _rf=$(sed -n 's/^apk --repositories-file \([^ ]*\) update$/\1/p' "$W/calls" | head -1)
  [ -n "$_rf" ] && [ "$_rf" != "$W/root/etc/apk/repositories" ] && _p "$L: ...not /etc/apk/repositories" || _f "$L: temp repos" "$(cat "$W/calls")"

  _setup "$W" "$SH"; printf '%s\nhttps://example.net/my-local-repo\n' "$REPOS_STD" > "$W/root/etc/apk/repositories"
  rc=$(_tool check)
  [ "$rc" = 1 ] && grep -q 'line 3: https://example.net/my-local-repo' "$W/out" && ! grep -q 'upgrade' "$W/calls" 2>/dev/null \
    && _p "$L: an unknown repository line stops it, and is named" || _f "$L: unknown line" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; printf '# mirror\n%s\n\n@testing https://dl-cdn.alpinelinux.org/alpine/edge/testing\n' "$REPOS_STD" > "$W/root/etc/apk/repositories"
  rc=$(_tool apply --yes --no-reboot)
  _r=$(cat "$W/root/etc/apk/repositories")
  [ "$rc" = 0 ] && [ "$_r" = "# mirror
https://dl-cdn.alpinelinux.org/alpine/v3.25/main
https://dl-cdn.alpinelinux.org/alpine/v3.25/community

@testing https://dl-cdn.alpinelinux.org/alpine/edge/testing" ] && grep -q 'Edge repositories are kept' "$W/out" \
    && _p "$L: v3.24 lines move to v3.25; comments, blanks and a tagged edge line are kept" || _f "$L: rewrite" "rc=$rc [$_r] $(cat "$W/out")"

  _setup "$W" "$SH"; echo 3.25.0 > "$W/root/etc/alpine-release"
  rc=$(_tool apply --yes)
  [ "$rc" = 0 ] && grep -q 'already runs Alpine 3.25.0' "$W/out" && ! grep -q 'rc-service' "$W/calls" 2>/dev/null \
    && _p "$L: a VM already on 3.25: nothing to do, nothing stopped" || _f "$L: on 3.25" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"
  rc=$(_tool apply)
  [ "$rc" = 1 ] && grep -q 'Not a terminal' "$W/out" && ! grep -q 'rc-service' "$W/calls" 2>/dev/null \
    && _p "$L: apply without a terminal or --yes stops before changing anything" || _f "$L: confirm" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"
  rc=$(_tool apply --yes --no-reboot)
  _bk=$(ls -d "$W/root/var/lib/wasp-upgrade/os/2"* 2>/dev/null | head -1)
  _stop=$(grep -n 'rc-service wp-container stop' "$W/calls" | cut -d: -f1)
  _cron=$(grep -n 'rc-service crond stop' "$W/calls" | cut -d: -f1)
  _upg=$(grep -n '^apk upgrade --available$' "$W/calls" | cut -d: -f1)
  _db=$(grep -n 'rc-service mariadb-container stop' "$W/calls" | cut -d: -f1)
  [ "$rc" = 0 ] && [ -n "$_bk" ] && [ -f "$_bk/repositories" ] && [ -f "$_bk/world" ] && [ -f "$_bk/installed.txt" ] \
    && [ -f "$_bk/crontab" ] && grep -q 'v3.24/main' "$_bk/repositories" \
    && _p "$L: apply keeps repositories, world, package list and crontab first" || _f "$L: backup" "rc=$rc $(cat "$W/out")"
  [ -n "$_cron" ] && [ -n "$_stop" ] && [ -n "$_db" ] && [ -n "$_upg" ] && [ "$_cron" -lt "$_upg" ] && [ "$_stop" -lt "$_db" ] && [ "$_db" -lt "$_upg" ] \
    && _p "$L: crond and the site stop before apk (WordPress before MariaDB)" || _f "$L: order" "$(cat "$W/calls")"
  [ -f "$W/root/var/lib/wasp-upgrade/os/pending" ] && [ -x "$W/root/etc/local.d/90-wasp-os-upgrade.start" ] \
    && grep -q 'rc-update add local default' "$W/calls" && grep -q 'v3.25/main' "$W/root/etc/apk/repositories" \
    && _p "$L: the after-reboot check is arranged (pending, local.d, OpenRC local)" || _f "$L: pending" "$(cat "$W/out")"
  grep -q 'rc-service wp-container start' "$W/calls" && grep -q 'reboot soon' "$W/out" && ! grep -q '^reboot' "$W/calls" \
    && _p "$L: --no-reboot starts the site again and says to reboot" || _f "$L: no reboot" "$(cat "$W/out")"
  ! grep -q 'migrate' "$W/calls" && _p "$L: SQLite already: no migration" || _f "$L: needless migrate"

  _setup "$W" "$SH"
  rc=$(_tool apply --yes --reboot)
  [ "$rc" = 0 ] && grep -q '^reboot' "$W/calls" && ! grep -q 'rc-service wp-container start' "$W/calls" \
    && _p "$L: --reboot reboots without starting the site on the old kernel" || _f "$L: reboot" "rc=$rc $(cat "$W/calls")"

  _setup "$W" "$SH"; echo boltdb > "$W/db"
  rc=$(_tool apply --yes --no-reboot)
  _mig=$(grep -n 'system migrate --migrate-db' "$W/calls" | cut -d: -f1)
  _db=$(grep -n 'rc-service mariadb-container stop' "$W/calls" | cut -d: -f1)
  _upg=$(grep -n '^apk upgrade --available$' "$W/calls" | cut -d: -f1)
  [ "$rc" = 0 ] && [ -n "$_mig" ] && [ "$_db" -lt "$_mig" ] && [ "$_mig" -lt "$_upg" ] && grep -q 'every container is still there' "$W/out" \
    && _p "$L: BoltDB is migrated with everything stopped, before Podman 6 arrives" || _f "$L: boltdb" "rc=$rc $(cat "$W/out") $(cat "$W/calls")"

  _setup "$W" "$SH"; echo boltdb > "$W/db"; touch "$W/migfail"
  rc=$(_tool apply --yes --no-reboot)
  [ "$rc" = 1 ] && grep -q 'v3.24/main' "$W/root/etc/apk/repositories" && ! grep -q '^apk upgrade --available$' "$W/calls" \
    && grep -q 'rc-service wp-container start' "$W/calls" \
    && _p "$L: a failed migration changes nothing else and starts the site again" || _f "$L: migfail" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; rm -f "$W/root/etc/containers/containers.conf.d/"*
  rc=$(_tool apply --yes --no-reboot)
  grep -qs 'firewall_driver = "nftables"' "$W/root/etc/containers/containers.conf.d/10-netavark-nftables.conf" \
    && _p "$L: netavark is set to nftables where it was not" || _f "$L: driver" "$(cat "$W/out")"

  _setup "$W" "$SH"; touch "$W/simfail"
  rc=$(_tool apply --yes --no-reboot)
  [ "$rc" = 1 ] && grep -q 'no such package' "$W/out" && ! grep -q 'rc-service' "$W/calls" \
    && _p "$L: a conflict in the simulation stops it before anything is stopped" || _f "$L: simfail" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; touch "$W/updfail"
  rc=$(_tool apply --yes --no-reboot)
  [ "$rc" = 1 ] && grep -q 'v3.24/main' "$W/root/etc/apk/repositories" && grep -q 'rc-service wp-container start' "$W/calls" \
    && _p "$L: apk update failing puts the 3.24 repositories back and starts the site" || _f "$L: updfail" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; touch "$W/upgfail"
  rc=$(_tool apply --yes --reboot)
  [ "$rc" = 1 ] && grep -q 'restore the snapshot' "$W/out" && ! grep -q '^reboot' "$W/calls" \
    && [ ! -f "$W/root/var/lib/wasp-upgrade/os/pending" ] && grep -q 'FAILED in apk upgrade' "$W/root/var/lib/wasp-upgrade/history.log" \
    && _p "$L: apk upgrade failing: no reboot, nothing pending, recorded" || _f "$L: upgfail" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; touch "$W/noboot"
  rc=$(_tool apply --yes --reboot)
  [ "$rc" = 1 ] && grep -q 'do NOT reboot' "$W/out" && ! grep -q '^reboot' "$W/calls" \
    && _p "$L: no kernel in /boot afterwards: it refuses to reboot" || _f "$L: noboot" "rc=$rc $(cat "$W/out")"

  _setup "$W" "$SH"; rc=$(_tool apply --yes --no-reboot)
  rc=$(_tool after-boot)
  _bk=$(ls -d "$W/root/var/lib/wasp-upgrade/os/2"* | head -1)
  [ "$rc" = 0 ] && grep -q '^RESULT ok' "$_bk/after-boot.txt" && grep -q 'ok   kernel 6.18.5-0-lts' "$_bk/after-boot.txt" \
    && [ ! -f "$W/root/var/lib/wasp-upgrade/os/pending" ] && [ ! -f "$W/root/etc/local.d/90-wasp-os-upgrade.start" ] \
    && grep -q 'notify wasp-os-upgrade Alpine 3.25.0 upgrade finished' "$W/calls" && grep -q 'wasp-pve-notes.sh' "$W/mail" \
    && _p "$L: after the reboot: checked, emailed, and the check removes itself" || _f "$L: after-boot" "rc=$rc $(cat "$_bk/after-boot.txt" 2>/dev/null) $(cat "$W/calls")"

  _setup "$W" "$SH"; rc=$(_tool apply --yes --no-reboot)
  printf 'crowdsec\nmariadb\nsquid\n' > "$W/running"; printf '#!%s\necho 6.12.60-0-lts\n' "$SH" > "$W/bin/uname"
  rc=$(_tool after-boot)
  _bk=$(ls -d "$W/root/var/lib/wasp-upgrade/os/2"* | head -1)
  grep -q '^RESULT problems' "$_bk/after-boot.txt" && grep -q 'FAIL not running: wordpress' "$_bk/after-boot.txt" \
    && grep -q 'FAIL running kernel 6.12.60-0-lts' "$_bk/after-boot.txt" && grep -q 'PROBLEMS after the reboot' "$W/calls" \
    && _p "$L: ...a container down or the old kernel still running is reported as a problem" || _f "$L: after-boot problems" "$(cat "$_bk/after-boot.txt" 2>/dev/null)"
  rc=$(_tool status)
  grep -q 'FAIL not running: wordpress' "$W/out" && _p "$L: status shows the last after-reboot check" || _f "$L: status" "$(cat "$W/out")"

  _setup "$W" "$SH"; mkdir -p "$W/root/etc/local.d"; echo x > "$W/root/etc/local.d/90-wasp-os-upgrade.start"
  rc=$(_tool after-boot)
  [ "$rc" = 0 ] && [ ! -f "$W/root/etc/local.d/90-wasp-os-upgrade.start" ] \
    && _p "$L: after-boot with nothing pending only tidies up" || _f "$L: stray after-boot"

  _setup "$W" "$SH"; rc=$(_tool apply --yes --no-reboot); rc=$(_tool apply --yes --no-reboot)
  [ "$rc" = 0 ] && grep -q 'already runs Alpine 3.25.0' "$W/out" \
    && _p "$L: a second apply finds 3.25 and changes nothing" || _f "$L: twice" "rc=$rc $(cat "$W/out")"
}

_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bbin"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bbin/$a"; done
  rm -f "$T/bbin/uname" "$T/bbin/reboot" "$T/bbin/logger"
  _suite busybox "$T/bbin/sh" "$T/bbin"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi
echo ""
echo "  os upgrade: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
