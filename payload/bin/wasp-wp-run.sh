#!/bin/sh
# =============================================================================
# wasp-wp-run.sh — the one definition of the WordPress container
# =============================================================================
#
#   wasp-wp-run.sh --image REF                create it (the name must be free)
#   wasp-wp-run.sh --image REF --no-ip        let netavark choose the addresses
#                                             (update.sh: the old container still
#                                             holds 10.89.10.3 and 10.89.20.3)
#   wasp-wp-run.sh --image REF --print-mounts the -v list it would use, one per line
#   wasp-wp-run.sh --image REF --print        the whole podman run line, for a person
#
#   --env-file FILE   the WordPress environment (default /etc/wordpress/wp.env)
#
# WHY THIS EXISTS (10.45)
# Until 10.45 the container was created in four places: stage 06, the
# wp-container OpenRC service, wp-geoip-setup.sh and update.sh, each with its
# own `podman run`. They drifted. On the first 10.44 install, rotating the
# database password removed the container and had the service create it again:
#   * the service's run line ended early -- a doubled backslash from the
#     remoteip mount (SVC_REMOTEIP_VOLS='\\<newline>...') -- so podman ran with
#     no image ("requires at least 1 arg") and the next line ran as a command
#     ("-v: not found"). Every VM with a trusted proxy had it; it only showed
#     when the container was rebuilt, and then the site was down.
#   * the output was sent to /dev/null and the service reported success, so
#     OpenRC believed WordPress was running.
#   * once fixed by hand, the rebuilt container had the GeoIP image but not
#     GeoIP's three mounts: mod_maxminddb was not loaded and country filtering
#     was silently off.
# So the list lives here, once, and every path that creates the container
# calls this. Its errors are shown and its exit status is podman's.
#
# What it mounts, and when:
#   always        the docroot, the logs, wp-security.conf, security.ini,
#                 headers.load, the 8G .htaccess
#   recorded      WP_EXTRA_VOLS and WP_CONFIG_EXTRA from
#                 /etc/wp-install/wp-run-extra.env (site address, SMTP
#                 credential, remoteip mask, AppSec forwarder)
#   if present    apache-mods/remoteip.conf (a trusted proxy was configured)
#   code lock     the docroot and .htaccess read-only, and the folders the site
#                 may write to (wasp-code-lock.sh, 10.78)
#   GeoIP image   geoip.conf, maxminddb.load and the GeoIP database -- only
#                 for a localhost/wordpress-geoip image: the stock image has no
#                 mod_maxminddb, and loading it there stops Apache.
# =============================================================================
set -u

IMAGE=""
NO_IP=0
MODE=run
ENV_FILE="${WP_ENV_FILE:-/etc/wordpress/wp.env}"
W="${WASP_WP_ROOT:-/home/wpuser/wp}"
EXTRA_ENV="${WASP_WP_RUN_EXTRA:-/etc/wp-install/wp-run-extra.env}"
LOCK="${WASP_CODE_LOCK:-/etc/wp-install/code-lock}"

# ── The code lock (10.78, wasp-code-lock.sh) ─────────────────────────────────
# Locked: the site's files read-only, and on top of them the folders it may write
# to. The names come from a file only root writes, and are checked again here. A
# link is never mounted: a plugin can make one while the site is unlocked, and
# podman would follow it to wherever it points on the VM.
_lock_on() {
  grep -qx 'lock=on' "$LOCK" 2>/dev/null || return 1
  # On a first start the image still has to copy WordPress in.
  for _lf in index.php wp-config.php .htaccess wp-includes/version.php; do
    [ -f "$W/html/$_lf" ] && [ ! -L "$W/html/$_lf" ] || { echo "⚠  Code lock: $_lf is missing in $W/html, so the site starts UNLOCKED." >&2; return 1; }
  done
}
_lock_dirs() {
  [ ! -L "$W/html" ] && [ ! -L "$W/html/wp-content" ] || return 0
  { echo wp-content/uploads; sed -n 's/^write=//p' "$LOCK" 2>/dev/null; } | sort -u | while IFS= read -r _ld; do
    case "$_ld" in *..*|*[!A-Za-z0-9_./-]*|wp-content/plugins*|wp-content/themes*|wp-content/mu-plugins*) continue ;; wp-content/?*) : ;; *) continue ;; esac
    if [ -L "$W/html/$_ld" ]; then echo "⚠  Code lock: $_ld is a link, so it is not mounted." >&2
    elif [ -d "$W/html/$_ld" ]; then echo "$W/html/$_ld:/var/www/html/$_ld"; fi
  done
}
# Which wp-cli commands have to write code. Anything else gets it read-only.
_cli_writes() {
  case "${1:-} ${2:-}" in
    "plugin install"|"plugin update"|"plugin delete"|"plugin uninstall"|"theme install"|"theme update"|"theme delete"|\
    "core update"|"core download"|"language core"|"language plugin"|"language theme") return 0 ;;
  esac
  return 1
}

while [ $# -gt 0 ]; do
  case "$1" in
    # For the tools that run wp-cli: the -v words for the site's files, and the
    # options that go with them. "--" and the wp-cli command follow.
    --cli-mounts|--cli-flags)
      _want=$1; shift; [ "${1:-}" = -- ] && shift
      if ! _lock_on 2>/dev/null; then [ "$_want" = --cli-flags ] || echo "-v $W/html:/var/www/html"; exit 0; fi
      if _cli_writes "$@"; then
        # It may write, so no code of the site runs meanwhile.
        [ "$_want" = --cli-flags ] && echo "--skip-plugins --skip-themes" || echo "-v $W/html:/var/www/html"
      elif [ "$_want" = --cli-mounts ]; then
        printf '%s' "-v $W/html:/var/www/html:ro"; _lock_dirs | sed 's/^/ -v /' | tr -d '\n'; echo
      fi
      exit 0 ;;
    --image)        IMAGE="${2:-}"; shift 2 ;;
    --image=*)      IMAGE="${1#--image=}"; shift ;;
    --no-ip)        NO_IP=1; shift ;;
    --env-file)     ENV_FILE="${2:-}"; shift 2 ;;
    --print-mounts) MODE=mounts; shift ;;
    --print)        MODE=print; shift ;;
    -h|--help)      sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "wasp-wp-run.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done
[ -n "$IMAGE" ] || { echo "wasp-wp-run.sh: --image is required" >&2; exit 2; }

# The base wp-config extras, as stage 06 and the service have always used.
WP_CONFIG_EXTRA='define("DISALLOW_FILE_EDIT",true);define("WP_POST_REVISIONS",10);define("WP_AUTO_UPDATE_CORE","minor");define("WP_MEMORY_LIMIT","256M");define("WP_MAX_MEMORY_LIMIT","512M");define("DISABLE_WP_CRON",true);'
WP_EXTRA_VOLS=""
if [ -r "$EXTRA_ENV" ]; then
  # shellcheck disable=SC1090
  . "$EXTRA_ENV"
elif [ "$MODE" = run ]; then
  echo "⚠  $EXTRA_ENV is missing: the site address, the SMTP credential and the" >&2
  echo "   remoteip mask recorded at install are NOT in this container." >&2
fi

# WordPress's own image defines WP_DEBUG from WORDPRESS_DEBUG, before these are
# read (10.68). A second define was a warning in the log for every page.
WP_CONFIG_EXTRA=$(printf '%s' "$WP_CONFIG_EXTRA" | sed 's/define("WP_DEBUG",false);//')

# Mounts as "host:container[:opts]" words, one per line. None contains a space.
_mounts() {
  if _lock_on; then
    echo "$W/html:/var/www/html:ro"; _lock_dirs
    [ ! -f "$W/apache-conf/wasp-code-lock.conf" ] || echo "$W/apache-conf/wasp-code-lock.conf:/etc/apache2/conf-enabled/wasp-code-lock.conf:ro"
    _ht=ro
  else
    echo "$W/html:/var/www/html"; _ht=rw
  fi
  echo "$W/logs:/var/log/apache2"
  echo "$W/apache-conf/wp-security.conf:/etc/apache2/conf-enabled/wp-security.conf:ro"
  echo "$W/php-conf/security.ini:/usr/local/etc/php/conf.d/wp-security.ini:ro"
  echo "$W/apache-mods/headers.load:/etc/apache2/mods-enabled/headers.load:ro"
  echo "$W/htaccess/.htaccess:/var/www/html/.htaccess:$_ht"
  # WP_EXTRA_VOLS is "-v a:b -v c:d"; keep the mount words.
  for _w in $WP_EXTRA_VOLS; do
    [ "$_w" = "-v" ] || echo "$_w"
  done
  [ -f "$W/apache-mods/remoteip.conf" ] && \
    echo "$W/apache-mods/remoteip.conf:/etc/apache2/mods-enabled/remoteip.conf:ro"
  case "$IMAGE" in
    localhost/wordpress-geoip:*|localhost/wordpress-geoip)
      echo "$W/apache-conf/geoip.conf:/etc/apache2/conf-enabled/geoip.conf:ro"
      echo "$W/apache-mods/maxminddb.load:/etc/apache2/mods-enabled/maxminddb.load:ro"
      echo "$W/geoip-db:/usr/share/GeoIP:ro" ;;
  esac
}

if [ "$MODE" = mounts ]; then
  _mounts
  exit 0
fi

set --
for _m in $(_mounts); do set -- "$@" -v "$_m"; done
if [ "$NO_IP" = 1 ]; then _ip=""; else _ip="--ip 10.89.10.3"; fi

if [ "$MODE" = print ]; then
  printf 'podman run -d --name wordpress --network wp-front %s -p 80:80 ... --env-file %s' "$_ip" "$ENV_FILE"
  printf ' \\\n  -v %s' $(_mounts)
  printf ' \\\n  %s\n' "$IMAGE"
  exit 0
fi

# shellcheck disable=SC2086
podman run -d \
  --name wordpress --network wp-front $_ip -p 80:80 --restart always \
  --label io.containers.autoupdate=image \
  --cap-drop ALL --cap-add NET_BIND_SERVICE \
  --cap-add SETUID --cap-add SETGID --cap-add CHOWN \
  --cap-add DAC_OVERRIDE --cap-add FOWNER \
  --security-opt no-new-privileges:true \
  --pids-limit 200 --memory=768m --cpu-shares=512 \
  --tmpfs /tmp:size=64M,noexec,nosuid,nodev \
  --env-file "$ENV_FILE" \
  -e WORDPRESS_DB_HOST=mariadb:3306 \
  -e WORDPRESS_DEBUG="" \
  -e WORDPRESS_CONFIG_EXTRA="$WP_CONFIG_EXTRA" \
  "$@" \
  "$IMAGE" >/dev/null || {
    _rc=$?
    echo "✗  podman could not create the WordPress container (exit $_rc) — its error is above." >&2
    echo "   The line it ran:  wasp-wp-run.sh --image '$IMAGE' --print" >&2
    exit "$_rc"
  }

# wp-db (--internal) is attached second: `run` takes a static --ip for the
# primary network only in this Podman/Alpine combination.
if [ "$NO_IP" = 1 ]; then
  podman network connect wp-db wordpress || { echo "✗  could not attach wordpress to wp-db" >&2; exit 1; }
else
  podman network connect --ip 10.89.20.3 wp-db wordpress || { echo "✗  could not attach wordpress to wp-db" >&2; exit 1; }
fi
exit 0
