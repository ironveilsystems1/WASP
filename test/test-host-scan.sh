#!/usr/bin/env bash
# test-host-scan.sh — Alpine, the kernel, Podman and the running images (10.59)
# The shipped tool against stand-ins for apk, trivy, podman and mail, under the
# host's shell and BusyBox. The Trivy answers have the shape 0.77.0 writes.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
ok() { [ "$1" = 1 ] && _p "$2" || _f "$2" "${3:-}"; }
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: needs root"; exit 0; }
command -v jq >/dev/null || { echo "  SKIPPED: needs jq"; exit 0; }
mkdir -p "$T/bin" "$T/r/lib/modules" "$T/r/proc"
cat > "$T/bin/apk" <<'S'
#!/bin/sh
case "$1" in
  update) [ "${APK_DOWN:-0}" = 0 ] ;;
  upgrade) echo "(1/2) Upgrading openssl (3.5.1-r0 -> 3.5.2-r0)"; echo "(2/2) Upgrading podman (6.2.0-r0 -> 6.2.1-r0)" ;;
  version) [ -z "${PEND:-}" ] || printf '%s\n' $PEND ;;
esac
S
cat > "$T/bin/podman" <<'S'
#!/bin/sh
case "$1" in ps) printf 'wordpress\nmariadb\n'; [ -z "${CSP:-}" ] || echo crowdsec ;;
  exec) shift; c=$1; shift; case "$c $*" in
      *profiles_path*) [ "${CSP:-}" != moved ] ;;
      crowdsec*profiles.yaml*) case "${CSP:-}" in gone) exit 1 ;; empty) : ;; on) printf 'name: x\nfilters:\n - a\nnotifications:\n - slack_default\n' ;; *) printf 'name: x\nfilters:\n - a\n# notifications:\n#   - slack_default\n' ;; esac ;;
      *) [ "${SETUID:-0}" = 0 ] ;; esac ;; inspect) [ "$2" = wordpress ] && [ -n "${GEO:-}" ] && { echo localhost/wordpress-geoip:7.2; exit; }; echo "docker.io/library/$2@sha256:0" ;;
  image) echo "image $2" >> "$T/podman.log"; [ "$2" = mount ] && { [ "$GEO" = gone ] && exit 125; mkdir -p "$T/mnt/etc"; echo "$T/mnt"; } ;; esac
S
cat > "$T/bin/trivy" <<'S'
#!/bin/sh
echo "$*" >> "$T/trivy.log"; k=$1; l="$*"
while [ $# -gt 0 ]; do [ "$1" = --output ] && o=$2; shift; done
[ "${TV_FAIL:-}" = "$k" ] && { echo "FATAL db download failed" >&2; exit 1; }
v() { printf '{"VulnerabilityID":"%s","PkgName":"%s","InstalledVersion":"1","FixedVersion":"2","Severity":"%s"}' "$1" "$2" "$3"; }
if [ "$k" = rootfs ]; then
  [ "${UNKNOWN_OS:-0}" = 1 ] && { echo '{"Results":[]}' > "$o"; exit 0; }
  os=""; [ -n "${OSV:-}" ] && os=$(v CVE-2026-1 openssl CRITICAL)
  lib=""; [ -n "${LIBV:-}" ] && lib=$(v CVE-2026-9 golang.org/x/net HIGH)
  printf '{"Results":[{"Target":"alpine 3.25.1","Class":"os-pkgs","Vulnerabilities":[%s]},{"Target":"usr/bin/podman","Class":"lang-pkgs","Vulnerabilities":[%s]}]}' "$os" "$lib" > "$o"
else
  i=""; case "$l" in *mariadb*) [ -n "${IMGV:-}" ] && i=$(v "$IMGV" libssl HIGH) ;; esac
  g=""; case "$l" in *mariadb*) [ -n "${GOSU:-}" ] && g=",{\"Target\":\"usr/local/bin/gosu\",\"Class\":\"lang-pkgs\",\"Vulnerabilities\":[$(v CVE-2026-77 stdlib CRITICAL)]}" ;;
    *crowdsec*) g=",{\"Target\":\"usr/local/lib/crowdsec/plugins/notification-slack\",\"Class\":\"lang-pkgs\",\"Vulnerabilities\":[$(v CVE-2026-78 stdlib HIGH),$(v CVE-2026-79 stdlib HIGH)]},{\"Target\":\"usr/local/bin/crowdsec\",\"Class\":\"lang-pkgs\",\"Vulnerabilities\":[$(v CVE-2026-79 stdlib HIGH)]}" ;; esac
  printf '{"Results":[{"Target":"img","Class":"os-pkgs","Vulnerabilities":[%s]}%s]}' "$i" "$g" > "$o"
fi
S
printf '#!/bin/sh\n[ "$1" = -r ] && echo "${KREL:-7.3.9-0-lts}"\n' > "$T/bin/uname"
printf '#!/bin/sh\n[ "${NO_RULE:-0}" = 1 ] || echo "wasp-cve-2026-98432"\n' > "$T/bin/nft"; printf '#!/bin/sh\necho "passwordauthentication ${PWAUTH:-no}"\n' > "$T/bin/sshd"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"; printf '#!/bin/sh\necho "$2" >> "$T/mail"; cat "$3" >> "$T/mailbody"\n' > "$T/bin/notify"; chmod +x "$T/bin/"*
echo "Alpine, the kernel, Podman and the running images"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  H() { env T="$T" PATH="$T/bin:$PATH" WASP_ROOT="$T/r" WASP_NOTIFY="$T/bin/notify" "$@" $SH "$REPO/payload/bin/wasp-host-scan.sh" $A 2>&1; }
  rm -rf "$T/r/var" "$T/mail" "$T/mailbody" "$T/r/lib/modules"/* "$T/r/proc"/*; mkdir -p "$T/r/lib/modules/7.3.9-0-lts"; : > "$T/trivy.log"
  A=patch; o=$(H X=1); rc=$?
  ok "$([ $rc = 0 ] && printf '%s' "$o" | grep -q '2 package' && echo 1)" "$L: the nightly update says how many packages it installed" "$o"
  A=""; o=$(H X=1); rc=$?
  ok "$([ $rc = 0 ] && printf '%s' "$o" | grep -q 'nothing to do' && echo 1)" "$L: patched and clean: nothing to do, exit 0" "rc=$rc $o"
  ok "$(grep -q 'rootfs .*--skip-dirs /var/lib/containers.*--skip-dirs /home' "$T/trivy.log" && [ "$(grep -c '^image ' "$T/trivy.log")" = 2 ] && echo 1)" "$L: Trivy is given the VM without the containers' storage, and each running image" "$(cat "$T/trivy.log")"
  o=$(H OSV=1 LIBV=1 IMGV=CVE-2026-5 PEND="openssl-3.5.1-r0 crun-1.20-r0"); rc=$?
  ok "$([ $rc = 1 ] && printf '%s' "$o" | grep -q '2 package(s) have an update waiting' && printf '%s' "$o" | grep -q 'Alpine packages: 1 critical' && printf '%s' "$o" | grep -q 'mariadb: 0 critical, 1 high' && printf '%s' "$o" | grep -q 'update.sh db' && echo 1)" "$L: waiting updates, a flaw in Alpine and one in an image are named, each with its command" "rc=$rc $o"
  ok "$(printf '%s' "$o" | grep -q 'usr/bin/podman: 0 critical, 1 high' && printf '%s' "$o" | grep -q '3 thing(s) to do' && echo 1)" "$L: a flaw in a library inside Podman is named, not counted as yours to fix" "$o"
  : > "$T/podman.log"; : > "$T/trivy.log"; o=$(H GEO=1 OSV=1)
  ok "$(grep -q "^rootfs $T/mnt " "$T/trivy.log" && printf '%s' "$o" | grep -q 'wordpress: 1 critical' && ! printf '%s' "$o" | grep -q 'NOT CHECKED' && grep -q 'image unmount' "$T/podman.log" && echo 1)" "$L: an image built on the VM is scanned from its files, and released" "$o"
  o=$(H GEO=1 UNKNOWN_OS=1); ok "$(printf '%s' "$o" | grep -q 'NOT CHECKED.*wordpress: Trivy did not recognise' && echo 1)" "$L: ...a folder Trivy does not know is not clean" "$o"
  o=$(H GEO=gone TV_FAIL=image); ok "$(printf '%s' "$o" | grep -q 'NOT CHECKED.*wordpress: FATAL' && echo 1)" "$L: ...nor one that cannot be opened" "$o"
  # Not affected (10.82): only with a reason that holds on this VM, now.
  F="$T/r/var/lib/wasp-host-scan/findings.json"; na() { jq -r --arg c "$1" '[.[] | select(.cve == $c) | if .na == "" then "affected" else "not" end] | join(",")' "$F"; }
  o=$(H GOSU=1); rc=$?
  ok "$([ $rc = 0 ] && printf '%s' "$o" | grep -q 'mariadb: no HIGH or CRITICAL flaw with a fix that anybody could use' && printf '%s' "$o" | grep -q 'Not affected by 1 more: gosu runs once' && [ "$(na CVE-2026-77)" = not ] && grep -q '^critical=0' "${F%/*}/last" && grep -q '^not_affected=1' "${F%/*}/last" && echo 1)" "$L: a flaw in a start-up helper nobody can reach is shown with the reason, and is nothing to do" "rc=$rc $o"
  o=$(H GOSU=1 IMGV=CVE-2026-5); ok "$(printf '%s' "$o" | grep -q 'mariadb: 0 critical, 1 high' && [ "$(na CVE-2026-5) $(na CVE-2026-77)" = "affected not" ] && echo 1)" "$L: ...a real one beside it still counts" "$o"
  o=$(H GOSU=1 SETUID=1); ok "$([ "$(na CVE-2026-77)" = affected ] && printf '%s' "$o" | grep -q 'mariadb: 1 critical' && echo 1)" "$L: ...no label when the program could give somebody more rights" "$o"
  mkdir -p "$T/r/proc/21"; echo gosu > "$T/r/proc/21/comm"; H GOSU=1 >/dev/null; ok "$([ "$(na CVE-2026-77)" = affected ] && echo 1)" "$L: ...nor while it is running" "$(cat "$F")"; rm -rf "$T/r/proc/21"
  H CSP=off >/dev/null; ok "$([ "$(na CVE-2026-78) $(na CVE-2026-79)" = "not affected" ] && echo 1)" "$L: a CrowdSec add-on that is off is labelled; the same flaw in CrowdSec itself is not" "$(cat "$F")"
  for x in on gone empty moved; do H CSP=$x >/dev/null; [ "$(na CVE-2026-78)" = affected ] || { echo "label with profiles: $x"; x=bad; break; }; done
  ok "$([ "$x" != bad ] && echo 1)" "$L: no label when an add-on is in use, or the profiles cannot be read, are empty or are elsewhere" "$(cat "$F")"
  rm -rf "$T/r/lib/modules"/*; mkdir -p "$T/r/lib/modules/9.9.9-0-lts"; A=--quick; o=$(H X=1); rc=$?
  ok "$([ $rc = 1 ] && printf '%s' "$o" | grep -q 'A newer kernel is installed but not running' && printf '%s' "$o" | grep -q '9.9.9-0-lts' && echo 1)" "$L: a kernel waiting for a restart" "$o"
  mkdir -p "$T/r/proc/11" "$T/r/proc/12"; ln -s '/usr/sbin/sshd (deleted)' "$T/r/proc/11/exe"; echo sshd > "$T/r/proc/11/comm"; echo 0::/ > "$T/r/proc/11/cgroup"
  ln -s '/usr/sbin/apache2 (deleted)' "$T/r/proc/12/exe"; echo apache2 > "$T/r/proc/12/comm"; echo 0::/machine.slice/libpod-abc > "$T/r/proc/12/cgroup"
  o=$(H X=1); ok "$(printf '%s' "$o" | grep -q 'before an update: sshd *$' && echo 1)" "$L: sshd still running its old copy is named; a container's program is not" "$o"
  mkdir -p "$T/r/lib/modules/6.18.55-0-lts"; echo 'tls 155648 0 - Live 0x0' > "$T/r/proc/modules"
  o=$(H KREL=6.18.55-0-lts NO_RULE=1 PWAUTH=yes); rc=$?
  ok "$([ $rc = 1 ] && printf '%s' "$o" | grep -q '6.18.55-0-lts) is open to CVE-2026-98432 CVE-2026-139281 CVE-2026-145930' && printf '%s' "$o" | grep -q 'does not drop the packets' && printf '%s' "$o" | grep -q 'TLS module is loaded' && printf '%s' "$o" | grep -q 'SSH accepts passwords' && echo 1)" "$L: an old kernel, a missing firewall rule, kernel TLS and SSH passwords are each named" "$o"
  rm -rf "$T/r/proc"/* "$T/r/lib/modules"/*; mkdir -p "$T/r/lib/modules/7.3.9-0-lts"; A=""
  o=$(H TV_FAIL=rootfs); rc=$?; ok "$([ $rc = 2 ] && printf '%s' "$o" | grep -q 'NOT CHECKED.*Alpine and Podman: FATAL' && printf '%s' "$o" | grep -q INCOMPLETE && echo 1)" "$L: Trivy failing is INCOMPLETE, never clean" "rc=$rc $o"
  o=$(H UNKNOWN_OS=1); rc=$?; ok "$([ $rc = 2 ] && printf '%s' "$o" | grep -q 'did not recognise' && echo 1)" "$L: a system Trivy does not know is not a clean result" "rc=$rc $o"
  o=$(H APK_DOWN=1); rc=$?; ok "$([ $rc = 2 ] && printf '%s' "$o" | grep -q 'could not be reached' && echo 1)" "$L: nor is a mirror that does not answer" "rc=$rc"
  A=--notify; rm -f "$T/mail"; o=$(H OSV=1); H OSV=1 >/dev/null
  ok "$([ -z "$o" ] && [ "$(wc -l < "$T/mail")" = 1 ] && echo 1)" "$L: the daily job is silent, and mails the same list once" "$o $(cat "$T/mail")"
  H OSV=1 IMGV=CVE-2026-5 >/dev/null; ok "$([ "$(wc -l < "$T/mail")" = 2 ] && echo 1)" "$L: ...again when something is new"
  H X=1 >/dev/null; ok "$([ "$(wc -l < "$T/mail")" = 2 ] && echo 1)" "$L: ...and not when all is well"
  A=patch; H APK_DOWN=1 >/dev/null; n1=$(wc -l < "$T/mail"); echo $(( $(date +%s) - 90000 )) > "$T/r/var/lib/wasp-host-scan/patch.failed"; H APK_DOWN=1 >/dev/null
  ok "$([ "$n1" = 2 ] && [ "$(wc -l < "$T/mail")" = 3 ] && tail -1 "$T/mail" | grep -q 'not installing' && echo 1)" "$L: one failed night is noted, the second is mailed" "$(cat "$T/mail")"
  H X=1 >/dev/null; ok "$([ ! -e "$T/r/var/lib/wasp-host-scan/patch.failed" ] && echo 1)" "$L: and a good night clears it"
done
grep -q '^0 3 \* \* \* /usr/local/bin/wasp-host-scan.sh patch' "$REPO/payload/cron/wordpress-vm.cron" && grep -qxF '0 3 * * * apk update -q && apk upgrade --no-cache -q && logger -t alpine-autoupdate done' "$REPO/payload/upgrade/cron-retired.txt" \
  && _p "the nightly line is replaced on new and upgraded VMs" || _f "cron"
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
