#!/bin/sh
# =============================================================================
# wasp-wp.sh — wp-cli against this VM's site, in one command
# =============================================================================
#
#   wasp-wp <wp-cli command ...>          e.g.  wasp-wp plugin list
#                                               wasp-wp user list --role=administrator
#                                               wasp-wp option get blogname
#                                               wasp-wp db query "SELECT COUNT(*) FROM wp_posts"
#
# WHY (10.45)
# wp-cli is not in the WordPress image ("wp: not found"); it runs in its own
# container sharing the site's network and environment. Until 10.45 the only
# way to run it by hand was a podman line copied out of SUPPORT-RUNBOOK.md and
# pasted into a root shell, where it was lost again at every exit -- on the
# first 10.44 install that cost a dozen round trips. This is that line, as a
# command: as root (doas), as the web server's user, with the image pinned in
# pinned.env, the site's database login from wp.env, and WASP's private
# settings mounted read-only so its must-use plugins behave as they do for the
# site itself.
#
# Recorded: each run is a config.change event in wasp-events.log with the
# wp-cli command and subcommand only (never the arguments: `user create`
# carries a password, `db query` carries data).
#
# Not a way around WASP's own tools: updates go through wp-plugins.sh (it
# checks and records them), administrators through wasp-users.sh.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
case "${1:-}" in
  ""|-h|--help|help)
    sed -n '4,9p' "$0" | sed 's/^# \{0,1\}//'
    [ -z "${1:-}" ] && exit 2 || exit 0 ;;
esac

ENV_FILE="${WP_ENV_FILE:-/etc/wordpress/wp.env}"
[ -r "$ENV_FILE" ] || ENV_FILE=/etc/wordpress/env
SECRETS="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}"
IMG=$(sed -n 's/^WPCLI_IMAGE=//p' /etc/wp-install/pinned.env 2>/dev/null | tr -d '"' | head -1)
[ -n "$IMG" ] || IMG="docker.io/library/wordpress:cli"

podman container exists wordpress 2>/dev/null \
  || { echo "✗  The 'wordpress' container is not running — start it first:  doas rc-service wp-container start" >&2; exit 1; }

# The command and subcommand, for the record: words up to the first option.
_what=""; _n=0
for _w in "$@"; do
  case "$_w" in -*) break ;; esac
  _what="${_what:+$_what }$_w"; _n=$((_n + 1)); [ "$_n" -ge 2 ] && break
done
[ -x /usr/local/bin/wasp-event.sh ] && /usr/local/bin/wasp-event.sh config.change low "wp-cli run by hand" \
  command=wp-cli args="$_what" by="${DOAS_USER:-${SUDO_USER:-root}}" >/dev/null 2>&1

if [ -t 0 ] && [ -t 1 ]; then _tty="-it"; else _tty="-i"; fi
# shellcheck disable=SC2086
# The way out is Squid, and wp-cli has to be told (10.77): plugin
# verify-checksums timed out here, and called every plugin "skipped".
_px=""
grep -qE "^EGRESS_PROXY=[\"']?1[\"']?\$" /etc/wp-install/vars.sh 2>/dev/null \
  && _px="-e HTTP_PROXY=http://10.89.10.2:3128 -e HTTPS_PROXY=http://10.89.10.2:3128 -e NO_PROXY=localhost,127.0.0.1,mariadb,10.89.10.0/24,10.89.20.0/24"
# With the code locked (10.78) the files are read-only here too, except for
# plugin and theme install, update and delete.
_wr=/usr/local/bin/wasp-wp-run.sh
# shellcheck disable=SC2046,SC2086
exec podman run --rm $_tty --network container:wordpress --user 33:33 $_px \
  --env-file "$ENV_FILE" -e WORDPRESS_DB_HOST=mariadb:3306 \
  -v "${SECRETS}:/var/www/private:ro" \
  $("$_wr" --cli-mounts -- "$@" 2>/dev/null || echo "-v /home/wpuser/wp/html:/var/www/html") \
  "$IMG" wp --path=/var/www/html "$@" $("$_wr" --cli-flags -- "$@" 2>/dev/null)
