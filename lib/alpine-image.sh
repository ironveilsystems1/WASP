#!/usr/bin/env bash
# alpine-image.sh — part of install.sh (host-side, runs on the Proxmox VE host).
# Builds the VM's disk image from Alpine's own signed packages (10.43), instead of downloading a prebuilt cloud image.
# Sourced by lib/00-preflight.sh. CI sources it too, to build and boot the
# same image install.sh would, so the options below live in one place.
#
# Why build rather than download: Alpine published no x86_64 BIOS cloud image
# after 3.24.1 (3.24.4 and 3.25 are Limine-only), so WASP could only start new
# VMs on 3.24, whose community repository (Podman, crun, skopeo, the firewall
# bouncer) lost support when 3.25 came out. Building also decides exactly
# what is in the image, and every package is checked against Alpine's signing
# keys as it is installed. lib/vendor/README.md says what is trusted and how.

# The release WASP builds, and the releases it has been tested on.
# WASP_ALPINE_BRANCH may choose another tested one for one install (v3.24 to
# build what 10.42 and earlier built); anything else is refused (10.44), so
# an override cannot reach an end-of-life branch the mirror still serves.
WASP_ALPINE_BRANCH_DEFAULT="v3.25"
WASP_ALPINE_BRANCHES_TESTED="v3.25 v3.24"
WASP_ALPINE_MIRROR="${WASP_ALPINE_MIRROR:-https://dl-cdn.alpinelinux.org/alpine}"

# The builder this release ships (lib/vendor/README.md), recorded in each VM.
WASP_AMVI_COMMIT="f6af120"
WASP_AMVI_VERSION="0.13.4"

# On top of alpine-base, the kernel and the boot loader, which the tool always
# installs. These are what Stage 1 would otherwise fetch on first boot (it
# still checks each one, so a missing one is installed there, not fatal):
#   openssh           sshd, enabled by lib/07
#   chrony            clock sync, before anything checks a certificate
#   qemu-guest-agent  Proxmox reads the VM's address and freezes its disk
#   doas              the admin account's way to root (lib/04)
#   e2fsprogs         resize2fs and fsck for the ext4 root
#   busybox-openrc    crond's service, for the nightly apk upgrade and WASP's jobs
#   ca-certificates   HTTPS to the mirror and the container registries
WASP_ALPINE_PACKAGES="openssh chrony qemu-guest-agent doas e2fsprogs busybox-openrc ca-certificates"

# A release branch name WASP has been tested on, and nothing that could
# become an option or a path.
wasp_alpine_branch_ok() {
  [[ "${1:-}" =~ ^v3\.[0-9]{1,2}$ ]] || return 1
  case " ${WASP_ALPINE_BRANCHES_TESTED} " in *" $1 "*) return 0 ;; esac
  return 1
}

# The mirror is HTTPS, and a plain URL. Packages are signature-checked either
# way; HTTPS also stops someone on the path from serving an older, still
# validly signed index in place of the current one (10.44).
wasp_alpine_mirror_ok() { [[ "${1:-}" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?$ ]]; }

# The branch exists on the mirror (its x86_64 main index answers).
wasp_alpine_branch_on_mirror() {
  curl -fsSI --max-time 15 "${WASP_ALPINE_MIRROR}/${1}/main/x86_64/APKINDEX.tar.gz" >/dev/null 2>&1
}

# wasp_mirror_v4_line
#   Some hosts have an IPv6 address and no way out over IPv6. apk tries IPv6
#   first and then hangs, minutes for each connection. Prints "address name" of
#   the mirror when IPv6 does not answer and IPv4 does; nothing otherwise.
wasp_mirror_v4_line() {
  local host ip url="${WASP_ALPINE_MIRROR}/"
  ip -6 route show default 2>/dev/null | grep -q . || return 0
  host="${WASP_ALPINE_MIRROR#https://}"; host="${host%%/*}"; host="${host%%:*}"
  curl -6 -sI -o /dev/null --connect-timeout 5 --max-time 10 "$url" && return 0
  ip=$(curl -4 -sI -o /dev/null --connect-timeout 5 --max-time 10 -w '%{remote_ip}' "$url") || return 0
  [[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s %s\n' "$ip" "$host"
  return 0
}

# wasp_build_alpine_image <image> <size> <branch> <log>
#   Builds a qcow2 of <size> at <image>: Alpine <branch>, the linux-lts kernel
#   (Stage 1 would switch to it anyway, so one reboot fewer), extlinux for
#   BIOS boot (Proxmox's default SeaBIOS), a serial console on ttyS0 (WASP's
#   VMs use serial0 as their display), ext4 written straight to the disk with
#   no partition table. Everything the tool prints goes to <log>.
#   Returns the tool's exit status; 2 if the tool or keys are missing, or the
#   branch or mirror is refused, without running the tool.
wasp_build_alpine_image() {
  local img="$1" size="$2" branch="$3" log="$4"
  local tool="${WASP_AMVI:-${REPO_DIR}/lib/vendor/alpine-make-vm-image}"
  local keys="${REPO_DIR}/lib/vendor/alpine-keys"
  [[ -r "$tool" ]] || { echo "alpine-make-vm-image not found at ${tool}" > "$log"; return 2; }
  wasp_alpine_branch_ok "$branch" || { echo "not a tested release branch: ${branch} (tested: ${WASP_ALPINE_BRANCHES_TESTED})" > "$log"; return 2; }
  wasp_alpine_mirror_ok "$WASP_ALPINE_MIRROR" || { echo "not an https:// mirror URL: ${WASP_ALPINE_MIRROR}" > "$log"; return 2; }
  [[ -d "$keys" ]] || { echo "Alpine's signing keys not found at ${keys}" > "$log"; return 2; }
  rm -f "$img"
  # The mirror's IPv4 address, seen by the builder only: its own view of
  # /etc/hosts, gone when it ends. The host's file is not touched.
  local v4 hosts pre=()
  v4=$(wasp_mirror_v4_line)
  if [[ -n "$v4" ]] && command -v unshare >/dev/null 2>&1; then
    hosts=$(mktemp "${TMPDIR:-/tmp}/wasp-hosts.XXXXXX")
    { cat /etc/hosts; echo "$v4"; } > "$hosts"; chmod 0644 "$hosts"
    pre=(unshare -m sh -c 'mount --bind "$1" /etc/hosts && shift && exec sh "$@"' _ "$hosts")
  else pre=(sh); fi
  # --keys-dir: the packages are checked against the keys this release ships
  # (lib/vendor/alpine-keys, covered by the signed manifest), never against
  # whatever a host happens to have in /etc/apk/keys (10.44).
  #
  # umask 022, in a subshell (10.45): install.sh runs under umask 027, and the
  # builder inherited it, so every directory it made in the guest -- /etc
  # included -- was 0750 and /etc/passwd 0640. On the first 10.44 install
  # nobody but root could read /etc: scp said "unknown user 1000", id printed
  # numbers, and chrony could not read resolv.conf. A root filesystem is built
  # with the modes a distribution expects; the host's tighter umask still
  # covers everything else install.sh writes.
  ( umask 022
  "${pre[@]}" "$tool" \
    --keys-dir "$keys" \
    --image-format qcow2 \
    --image-size "$size" \
    --branch "$branch" \
    --mirror-uri "$WASP_ALPINE_MIRROR" \
    --kernel-flavor lts \
    --boot-mode BIOS \
    --serial-console \
    --packages "$WASP_ALPINE_PACKAGES" \
    "$img" > "$log" 2>&1 )
  local rc=$?
  [[ -n "${hosts:-}" ]] && rm -f "$hosts"
  return "$rc"
}

# wasp_alpine_root_modes_ok <root>
#   The guest's root filesystem has the modes ordinary users need: /etc, /etc/apk
#   and the other system directories world-readable and searchable, /etc/passwd,
#   /etc/group, /etc/hosts and /etc/resolv.conf world-readable. Prints each one
#   that is not; returns 1 if any. lib/04 refuses an image that fails (10.45).
wasp_alpine_root_modes_ok() {
  local root="$1" p m bad=0
  for p in etc etc/apk usr usr/bin usr/lib bin lib sbin; do
    [[ -d "${root}/${p}" ]] || continue
    m=$(stat -c %a "${root}/${p}") || continue
    (( (8#$m & 8#005) == 8#005 )) || { echo "/${p} is ${m} (others cannot read or enter it)"; bad=1; }
  done
  for p in etc/passwd etc/group etc/hosts etc/resolv.conf etc/apk/repositories; do
    [[ -f "${root}/${p}" ]] || continue
    m=$(stat -c %a "${root}/${p}") || continue
    (( (8#$m & 8#004) == 8#004 )) || { echo "/${p} is ${m} (others cannot read it)"; bad=1; }
  done
  return "$bad"
}

# wasp_alpine_build_record <root> <branch> <image-sha256> <wasp-version>
#   What a built image was made from, written to <root>/etc/wp-install/
#   base-image.txt (10.44). Package signatures prove each package is Alpine's;
#   they do not make a build repeatable: the same branch built a week later
#   has newer point releases, and every build has its own filesystem UUID and
#   timestamps, so no two images are byte-identical. This record is what
#   makes a VM traceable instead: the exact release, every package and
#   version, where they came from, the builder and its checksum, the options,
#   the keys, and the image's checksum as it left the builder.
wasp_alpine_build_record() {
  local root="$1" branch="$2" imgsum="$3" wver="$4" tool f n
  tool="${WASP_AMVI:-${REPO_DIR}/lib/vendor/alpine-make-vm-image}"
  mkdir -p "$root/etc/wp-install"
  {
    echo "# What this VM's disk was built from. Written once by install.sh; not updated"
    echo "# afterwards (first boot upgrades packages: apk info -v shows what runs now)."
    echo "built_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "wasp_version=${wver}"
    echo "alpine_branch=${branch}"
    echo "alpine_release=$(tr -cd '0-9.' < "$root/etc/alpine-release" 2>/dev/null)"
    echo "mirror=${WASP_ALPINE_MIRROR}"
    echo "builder=alpine-make-vm-image ${WASP_AMVI_VERSION} commit ${WASP_AMVI_COMMIT}"
    echo "builder_sha256=$(sha256sum "$tool" 2>/dev/null | awk '{print $1}')"
    echo "builder_options=--image-format qcow2 --kernel-flavor lts --boot-mode BIOS --serial-console --keys-dir lib/vendor/alpine-keys"
    echo "added_packages=${WASP_ALPINE_PACKAGES}"
    echo "image_sha256=${imgsum}"
    echo "# image_sha256 identifies the builder's output before WASP's files were"
    echo "# added. It is not reproducible: a rebuild gives a different checksum."
    for f in "${REPO_DIR}"/lib/vendor/alpine-keys/*.rsa.pub; do
      [[ -r "$f" ]] && echo "signing_key=$(basename "$f") sha256:$(sha256sum "$f" | awk '{print $1}')"
    done
    echo "# /etc/apk/repositories as built:"
    sed 's/^/repository=/' "$root/etc/apk/repositories" 2>/dev/null
    echo "# Every package in the image, name-version-release:"
    # The apk database: a record per package, P: its name, V: its version.
    awk -F: '$1=="P"{n=$2} $1=="V"{print "package=" n "-" $2}' "$root/lib/apk/db/installed" 2>/dev/null | sort
  } > "$root/etc/wp-install/base-image.txt"
  chmod 0644 "$root/etc/wp-install/base-image.txt"
  n=$(grep -c '^package=' "$root/etc/wp-install/base-image.txt")
  echo "$n"
}
