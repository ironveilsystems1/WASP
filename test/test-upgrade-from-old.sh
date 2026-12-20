#!/usr/bin/env bash
# =============================================================================
# test-upgrade-from-old.sh — a VM built on an old release, upgraded to this one
# by the upgrade tool THAT VM HAS
# =============================================================================
#
# 10.48. Field VMs run 10.26 (Melrose Park Fire). On such a VM the operator
# runs `doas wasp-upgrade.sh apply`, and the tool that runs is the one the VM
# was given at 10.26: it fetches this release, verifies it, installs it and
# runs every upgrade step from 10.27 to now, in order, once. test-upgrade.sh
# checks the current tool on a current-shaped VM; this checks the path a real
# old VM takes.
#
#   WASP_TEST_FROM=<an old release tree>   e.g. 10.26 from the repository's
#                                          history (CI: git archive e2b900f)
#   Without it: SKIPPED, and why.
#
# The VM is laid out as that release's installer left it: its staged payload
# and stages, its tools in /usr/local/bin, its mu-plugins (placeholders filled),
# its cron lines, its vars.sh, the wp-container service its stage 07 wrote
# (rendered from that stage, with and without the proxy mount), the v1
# registries.conf its stage 02 wrote, and wp-config.php.pre-inject left in the
# web root. Then the OLD tool applies THIS release, and:
#
#   the release      verified against the pinned key, applied, version moved
#   every step       each upgrade step newer than the old release ran once, in
#                    version order, and none failed
#   their effects    the service now creates WordPress through wasp-wp-run.sh
#                    and waits for WordPress's own database connection, and
#                    still parses; registries.conf is in Podman 6's format;
#                    wp-config.php.pre-inject left the web root; the event log
#                    exists
#   the tools        every tool this release ships is installed, executable,
#                    byte for byte; the mu-plugins are this release's with the
#                    VM's own settings kept
#   cron             this release's lines, the operator's own line kept
#   again            a second apply changes nothing and runs no step
#   then             the NEW tool, now installed, finds nothing left to do
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
FROM="${WASP_TEST_FROM:-}"
echo ""
echo "Upgrading a VM built on an old release, with that VM's own upgrade tool"
if [ -z "$FROM" ] || [ ! -f "$FROM/payload/bin/wasp-upgrade.sh" ]; then
  echo "  SKIPPED: set WASP_TEST_FROM=<an old release tree with payload/bin/wasp-upgrade.sh>"
  exit 0
fi
[ "$(id -u)" -eq 0 ] || { echo "  SKIPPED: needs root, as the tool does"; exit 0; }
command -v php >/dev/null 2>&1 || { echo "  SKIPPED: needs php (the tool lints mu-plugins)"; exit 0; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -25 | sed 's/^/         /'; return 0; }
OLDVER=$(sed -n 's/^WASP_VERSION="\([^"]*\)".*/\1/p' "$FROM/install.sh" | head -1)
NEWVER=$(sed -n 's/^WASP_VERSION="\([^"]*\)".*/\1/p' "$REPO/install.sh" | head -1)
KEY="RWStestkeyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
echo "  from ${OLDVER} to ${NEWVER}"

# --- this release, signed with a test key (a stand-in minisign checks it) ----------
REL="$T/rel/wasp-$NEWVER"; mkdir -p "$REL"
( cd "$REPO" && tar cf - --exclude='__pycache__' install.sh lib payload hive ) | tar xf - -C "$REL"
( cd "$REL" && { printf '%s\n' install.sh; find lib payload hive -type f | LC_ALL=C sort; } | xargs sha256sum > MANIFEST.sha256 )
printf 'testsig %s %s\n' "$KEY" "$(sha256sum "$REL/MANIFEST.sha256" | cut -d' ' -f1)" > "$REL/MANIFEST.sha256.minisig"
mkdir -p "$T/bin" "$T/hookbin"
cat > "$T/bin/minisign" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do case "$1" in -Vqm|-Vm) m=$2; shift ;; -P) k=$2; shift ;; esac; shift; done
[ "$(cat "$m.minisig" 2>/dev/null)" = "testsig $k $(sha256sum "$m" | cut -d' ' -f1)" ]
EOF
# podman, rc-service, nft: recorded, never run (WASP_ROOT is a directory, not a VM).
for c in podman rc-service nft; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls.log"\nexit 0\n' "$c" "$T" > "$T/bin/$c"; done
# The steps that call WASP's own tools get recording stand-ins, as in test-upgrade.sh.
for t in wp-hardening.sh wasp-alerts.sh; do printf '#!/bin/sh\necho "%s $*" >> "%s/hooks.log"\nexit 0\n' "$t" "$T" > "$T/hookbin/$t"; done
chmod +x "$T/bin/"* "$T/hookbin/"*

# --- the VM, as the old installer left it -------------------------------------------
_mkvm() {   # $1 root, $2 1 = behind a proxy (the remoteip mount in the service)
  local V="$1" S="$1/etc/wp-install/payload" OP="$FROM/payload"
  mkdir -p "$S" "$V/etc/wp-install/stages" "$V/usr/local/bin" "$V/etc/crontabs" "$V/etc/init.d" \
           "$V/etc/containers" "$V/etc/wp-install/malware" "$V/usr/local/lib/wasp" "$V/etc/logrotate.d" \
           "$V/home/wpuser/wp/html/wp-content/mu-plugins" "$V/home/wpuser/wp/secrets" \
           "$V/home/wpuser/wp/apache-mods" "$V/home/wpuser/wp/logs" "$V/opt/squid/config"
  for _p in "$OP"/*/; do _n=$(basename "$_p"); [ "$_n" = stages ] && continue; cp -a "$_p" "$S/$_n"; done
  cp -a "$OP/stages/." "$V/etc/wp-install/stages/"
  for f in "$OP"/bin/*.sh; do install -m 0755 "$f" "$V/usr/local/bin/"; done
  [ -d "$OP/malware" ] && cp "$OP/malware/"*.yar "$V/etc/wp-install/malware/" 2>/dev/null
  [ -f "$OP/lib/wasp-wpress-reader.php" ] && cp "$OP/lib/wasp-wpress-reader.php" "$V/usr/local/lib/wasp/"
  [ -f "$OP/etc/logrotate.d/wordpress-vm" ] && cp "$OP/etc/logrotate.d/wordpress-vm" "$V/etc/logrotate.d/"
  local M="$V/home/wpuser/wp/html/wp-content/mu-plugins"
  for f in "$OP"/mu-plugins/*.php; do cp "$f" "$M/"; done
  sed -i 's|WPVM_SLUG_PLACEHOLDER|firedept|g' "$M/00-wpvm-login-slug.php"
  sed -i -e 's|WPVM_MFA_ENFORCE_PLACEHOLDER|1|g' -e 's|WPVM_MFA_GRACE_PLACEHOLDER|7|g' "$M/03-wpvm-mfa-enforce.php"
  { echo '17 * * * * /usr/sbin/logrotate /etc/logrotate.conf 2>&1 | logger -t logrotate'
    grep -hv '^#' "$OP"/cron/*.cron | grep -v '^$'
    echo '0 1 * * * /root/my-own-job.sh'
    # Hand-pasted upgrade blocks before 10.18 sometimes appended a line again.
    echo '0 2 * * * /usr/local/bin/wp-db-backup.sh'; echo '0 2 * * * /usr/local/bin/wp-db-backup.sh'
  } > "$V/etc/crontabs/root"
  printf "WASP_VERSION='%s'\nWASP_RELEASE='%s'\nWASP_VERSION_NOTE='old'\nWP_ADMIN_SLUG='firedept'\nMFA_ENFORCE='1'\nMFA_GRACE_DAYS='7'\nADMIN_USER='firehoseadmin'\nDEPLOYMENT_PROFILE='production'\n" \
    "$OLDVER" "$OLDVER" > "$V/etc/wp-install/vars.sh"
  printf 'WP_IMAGE=docker.io/wordpress@sha256:%064d\nDB_IMAGE=docker.io/library/mariadb@sha256:%064d\n' 1 2 > "$V/etc/wp-install/pinned.env"
  printf '%s\n' "$KEY" > "$V/etc/wp-install/release.pub"
  printf '.wordpress.org\n.w.org\n' > "$V/opt/squid/config/allowlist-runtime.txt"
  printf '<?php // the installer copy\n$db = "secret";\n' > "$V/home/wpuser/wp/html/wp-config.php.pre-inject"
  # registries.conf as the old stage 02 wrote it (Podman 4/5's v1 format)
  awk "/cat > \/etc\/containers\/registries.conf << 'REGCONF'/{f=1;next} /^REGCONF\$/{f=0} f" \
    "$FROM/payload/stages/02-"*.sh > "$V/etc/containers/registries.conf"
  # the wp-container service, rendered from the old stage 07 with its own variables
  [ "$2" = 1 ] && : > "$V/home/wpuser/wp/apache-mods/remoteip.conf"
  local st="$FROM/payload/stages/07-openrc-services.sh"
  { echo 'set +e'
    sed -n '/^SVC_HEADERS_VOL=/,/^fi$/p' "$st" | sed "s|/home/wpuser|$V/home/wpuser|g"
    echo "WP_IMAGE='docker.io/wordpress:7.1-php8.4-apache'; WP_DIGEST='sha256:$(printf '%064d' 1)'"
    awk '/^cat > \/etc\/init.d\/wp-container << ORCSVC_WP$/{f=1} f{print} /^ORCSVC_WP$/{if(f) exit}' "$st" \
      | sed "s|^cat > /etc/init.d/wp-container|cat > '$V/etc/init.d/wp-container'|"
  } > "$T/render.sh"
  bash "$T/render.sh" 2>/dev/null
  sed -i "s|$V/home/wpuser|/home/wpuser|g" "$V/etc/init.d/wp-container"
  chmod 0755 "$V/etc/init.d/wp-container"
}

_u() {   # $1 tool, then its arguments
  local tool="$1"; shift
  env PATH="$T/bin:$PATH" WASP_ROOT="$V" WASP_HOOK_BIN="$T/hookbin" WASP_UPGRADE_LINT="php -l" \
    sh "$tool" "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
}

for PROXY in 1 0; do
  L=$([ "$PROXY" = 1 ] && echo "behind a proxy" || echo "direct")
  V="$T/vm-$PROXY"; _mkvm "$V" "$PROXY"; : > "$T/calls.log"; : > "$T/hooks.log"
  echo "── ${OLDVER} VM, ${L}"
  if sh -n "$V/etc/init.d/wp-container" && grep -q 'podman run -d --name wordpress' "$V/etc/init.d/wp-container"; then
    _p "$L: the ${OLDVER} service rendered from its stage 07"
  else
    _f "$L: could not render the ${OLDVER} service"; continue
  fi
  OLDTOOL="$V/usr/local/bin/wasp-upgrade.sh"

  out=$(_u "$OLDTOOL" apply "$REL" --yes); rc=$?
  printf '%s\n' "$out" > "$T/apply-$PROXY.out"
  # What the cron repair step said (an old tool's cron step can empty the crontab).
  printf '%s\n' "$out" | sed -n '/^  » 10.48:/,/^  [»✔✗]/p' | sed '$d' | head -6 | sed 's/^/       /'
  if [ "$rc" = 0 ] && grep -q "^WASP_VERSION='\?$NEWVER'\?" "$V/etc/wp-install/vars.sh"; then
    _p "$L: the ${OLDVER} tool verified and applied ${NEWVER}; the VM now reports ${NEWVER}"
  else
    _f "$L: apply (exit $rc)" "$(printf '%s\n' "$out" | tail -25)"
  fi

  # every step newer than the old release, once, in order, none failed
  want=$(cd "$REL/payload/upgrade/hooks" && ls *.sh | sed 's/\.sh$//' | while read -r v; do
           [ "$(printf '%s\n%s\n' "$OLDVER" "$v" | sort -V | tail -1)" = "$v" ] && [ "$v" != "$OLDVER" ] && echo "$v"; done | sort -V | tr '\n' ' ')
  ran=$(printf '%s\n' "$out" | sed -n 's/^  » \([0-9][0-9.]*\): .*/\1/p' | tr '\n' ' ')
  [ "$ran" = "$want" ] && _p "$L: every step after ${OLDVER} ran once, in order: ${want}" \
    || _f "$L: steps" "wanted: $want"$'\n'"ran:    $ran"
  printf '%s' "$out" | grep -q 'did not complete' && _f "$L: a step did not complete" "$(printf '%s\n' "$out" | grep -A3 'did not complete')" \
    || _p "$L: no step failed"

  SVC="$V/etc/init.d/wp-container"
  if sh -n "$SVC" && grep -q '/usr/local/bin/wasp-wp-run.sh --image' "$SVC" && ! grep -q 'podman run -d --name wordpress' "$SVC" \
     && grep -q 'mariadb-health-check.sh --wait' "$SVC"; then
    _p "$L: the service creates WordPress through wasp-wp-run.sh, waits for WordPress's own DB connection, and parses"
  else
    _f "$L: the service was not brought up to date" "$(grep -n 'podman run\|wasp-wp-run\|health-check\|eend' "$SVC" | head -12)"
  fi
  [ -f "$SVC.bak-10.45" ] && _p "$L: the ${OLDVER} service kept as wp-container.bak-10.45" || _f "$L: no backup of the old service"
  [ "$(cat "$V/etc/containers/registries.conf")" = 'unqualified-search-registries = ["docker.io"]' ] \
    && _p "$L: registries.conf in Podman 6's format" || _f "$L: registries.conf" "$(cat "$V/etc/containers/registries.conf")"
  [ ! -e "$V/home/wpuser/wp/html/wp-config.php.pre-inject" ] && [ -f "$V/etc/wp-install/wp-config.php.pre-inject" ] \
    && [ "$(stat -c %a "$V/etc/wp-install/wp-config.php.pre-inject")" = 600 ] \
    && _p "$L: wp-config.php.pre-inject moved out of the web root, 0600" || _f "$L: wp-config.php.pre-inject"
  [ -f "$V/home/wpuser/wp/logs/wasp-events.log" ] && _p "$L: the SIEM event log exists" || _f "$L: no wasp-events.log"

  # the tools: every one this release ships, executable, identical
  bad=""
  for f in "$REL"/payload/bin/*; do
    n=$(basename "$f"); i="$V/usr/local/bin/$n"
    { [ -x "$i" ] && cmp -s "$f" "$i"; } || bad="$bad $n"
  done
  [ -z "$bad" ] && _p "$L: all $(ls "$REL"/payload/bin | wc -l) tools of ${NEWVER} installed, executable, identical" || _f "$L: tools not as released:$bad"
  M="$V/home/wpuser/wp/html/wp-content/mu-plugins"
  bad=""
  for f in "$REL"/payload/mu-plugins/*.php; do [ -f "$M/$(basename "$f")" ] || bad="$bad $(basename "$f")"; done
  { [ -z "$bad" ] && grep -q "'firedept'\|\"firedept\"\|firedept" "$M/00-wpvm-login-slug.php" && ! grep -q PLACEHOLDER "$M"/*.php; } \
    && _p "$L: ${NEWVER}'s mu-plugins in place, the login slug and MFA settings kept" || _f "$L: mu-plugins:$bad"
  for f in "$REL"/payload/stages/*.sh; do cmp -s "$f" "$V/etc/wp-install/stages/$(basename "$f")" || bad="$bad $(basename "$f")"; done
  [ -z "$bad" ] && _p "$L: the staged stages are ${NEWVER}'s" || _f "$L: stages not updated:$bad"

  # cron: this release's lines and the operator's own
  missing=""
  while IFS= read -r l; do grep -qxF "$l" "$V/etc/crontabs/root" || missing="$missing"$'\n'"$l"; done <<EOF
$(grep -hv '^#' "$REL/payload/cron/wordpress-vm.cron" | grep -v '^$')
EOF
  { [ -z "$missing" ] && grep -q '/root/my-own-job.sh' "$V/etc/crontabs/root"; } \
    && _p "$L: cron has every ${NEWVER} line and kept the operator's own" || _f "$L: cron" "missing:$missing"
  _d=$(grep -v '^[[:space:]]*#' "$V/etc/crontabs/root" | grep -v '^[[:space:]]*$' | sort | uniq -d)
  { [ -z "$_d" ] && [ "$(grep -c '^0 2 \* \* \* /usr/local/bin/wp-db-backup.sh$' "$V/etc/crontabs/root")" = 1 ]; } \
    && _p "$L: each job once (the backup line that was there three times is there once)" || _f "$L: duplicate cron lines" "$_d"

  # again: nothing changes, no step runs
  ( cd "$V" && find . -path ./var/lib/wasp-upgrade -prune -o -type f -print | LC_ALL=C sort | xargs sha256sum ) > "$T/before"
  out=$(_u "$OLDTOOL" apply "$REL" --yes); rc=$?
  ( cd "$V" && find . -path ./var/lib/wasp-upgrade -prune -o -type f -print | LC_ALL=C sort | xargs sha256sum ) > "$T/after"
  { [ "$rc" = 0 ] && cmp -s "$T/before" "$T/after" && ! printf '%s' "$out" | grep -q '^  » '; } \
    && _p "$L: a second apply changes nothing and runs no step" || _f "$L: second apply" "$(diff "$T/before" "$T/after" | head; printf '%s\n' "$out" | tail -8)"
  # then: the tool this release installed agrees there is nothing left
  out=$(_u "$V/usr/local/bin/wasp-upgrade.sh" check "$REL"); rc=$?
  if printf '%s' "$out" | grep -q "already reports ${NEWVER}" && ! printf '%s' "$out" | grep -qE '^  [+~−-] (tool|mu-plugin|file|cron)'; then
    _p "$L: the ${NEWVER} tool, now installed, finds nothing left to do"
  else
    _f "$L: the ${NEWVER} tool still sees work" "$(printf '%s\n' "$out" | head -20)"
  fi
done

# --- the 10.48 step alone, on a crontab no tool emptied --------------------------
# The field case (Melrose Park Fire, 10.26): the whole cron file installed
# twice, comments and all, so every job ran twice.
echo "── The 10.48 step on a crontab holding the cron file twice"
V="$T/dup"; mkdir -p "$V/etc/crontabs" "$V/etc/wp-install/payload/cron" "$V/etc/wp-install/payload/upgrade"
cp "$REL/payload/cron/wordpress-vm.cron" "$V/etc/wp-install/payload/cron/"
cp "$REL/payload/upgrade/cron-retired.txt" "$V/etc/wp-install/payload/upgrade/"
{ cat "$REL/payload/cron/wordpress-vm.cron"; echo '0 1 * * * /root/my-own-job.sh'; cat "$REL/payload/cron/wordpress-vm.cron"; } > "$V/etc/crontabs/root"
cp "$V/etc/crontabs/root" "$T/dup.before"
out=$(WASP_ROOT="$V" sh "$REL/payload/upgrade/hooks/10.48.sh" 2>&1); rc=$?
_jobs() { grep -v '^[[:space:]]*#' "$1" | grep -v '^[[:space:]]*$'; }
n_ship=$(_jobs "$REL/payload/cron/wordpress-vm.cron" | wc -l)
if [ "$rc" = 0 ] && [ -z "$(_jobs "$V/etc/crontabs/root" | sort | uniq -d)" ] \
   && [ "$(_jobs "$V/etc/crontabs/root" | wc -l)" = $((n_ship + 1)) ] && grep -q my-own-job "$V/etc/crontabs/root"; then
  _p "every job once ($n_ship shipped and the operator's own), nothing else changed"
else
  _f "duplicates" "$out"
fi
[ "$(grep -c '^#' "$V/etc/crontabs/root")" = "$(grep -c '^#' "$T/dup.before")" ] && _p "comments kept as they were" || _f "comments changed"
cmp -s "$T/dup.before" "$V/etc/crontabs/root.bak-10.48" && _p "the crontab it replaced kept as root.bak-10.48" || _f "no backup"
printf '%s' "$out" | grep -q "listed more than once" && _p "it says which jobs were listed more than once" || _f "not said" "$out"
out=$(WASP_ROOT="$V" sh "$REL/payload/upgrade/hooks/10.48.sh" 2>&1)
printf '%s' "$out" | grep -q "nothing to do" && _p "run again: nothing to do" || _f "second run" "$out"

printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
