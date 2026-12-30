#!/bin/sh
# =============================================================================
# wp-plugins.sh — WordPress-level update visibility (plugins, themes, core)
# =============================================================================
# WHY THIS EXISTS
#
# Everything else in this project defends the CONTAINER: digest-pinned
# images, Trivy scanning, fail-closed production gates, `update.sh` for the
# image itself. That is all real protection -- and it covers almost none of
# the actual WordPress attack surface.
#
# `trivy image` scans the image's OS packages and PHP libraries. Plugins and
# themes do not live in the image; they live in the mounted wp-content
# volume, installed by the site owner after deployment. Nothing scanned them
# and nothing reported when they went out of date. Updating the WordPress
# container image updates CORE only.
#
# The proportions matter here. Of the 11,334 WordPress vulnerabilities
# disclosed in 2025 (Patchstack, "State of WordPress Security in 2026"),
# roughly 91% were in plugins and 9% in themes -- core accounted for about
# six. So the hardening that was already in place addressed the ~6, while
# the ~11,300 had no coverage at all. Roughly 43% of those need no
# authentication to exploit, and disclosure-to-exploitation is frequently
# measured in hours.
#
# WHY IT REPORTS BY DEFAULT AND UPDATES ONLY ON REQUEST
#
# Blindly auto-updating plugins is not the obvious win it looks like:
#   - Roughly 46% of disclosed vulnerabilities had no patch available at
#     disclosure, so "update everything" cannot close that window anyway.
#   - Plugin auto-update has itself been the compromise vector in real
#     supply-chain incidents, where legitimate plugins from the official
#     directory shipped malicious updates to sites that trusted them.
#   - An unattended plugin update on a live site can break it with nobody
#     watching.
# So the default is visibility: report what is out of date, let a human
# decide. This mirrors what this VM already does for container images --
# the cron job runs `podman auto-update --dry-run`, never an actual
# unattended update.
#
# HOW IT RUNS
#
# wp-cli is not bundled in the official WordPress image, and downloading
# wp-cli.phar at runtime would add exactly the kind of unverified
# supply-chain dependency this project already refuses elsewhere. Instead
# this uses the official `wordpress:cli` image, digest-pinned like every
# other image here, run as a --rm throwaway that shares the running
# WordPress container's network namespace (--network container:wordpress).
# Sharing the namespace rather than re-attaching networks by hand means it
# resolves `mariadb` and reaches api.wordpress.org exactly the way
# WordPress itself does, with no duplicated network wiring to drift.
# =============================================================================
set -e

if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or install doas and run as a wheel user)" >&2
  exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh
[ -r /etc/wp-install/pinned.env ] && . /etc/wp-install/pinned.env
# Only the WORDPRESS_* values. The root password stays out of containers that
# run site code. A VM built before 10.10 has just the one file.
WP_ENV_FILE=/etc/wordpress/wp.env
[ -r "$WP_ENV_FILE" ] || WP_ENV_FILE=/etc/wordpress/env

WP_HTML_DIR="${WP_HTML_DIR:-/home/wpuser/wp/html}"   # set by tests
# Pinned at install time (stage 08) into pinned.env alongside the other three
# image references; falls back to the floating tag only if that lookup never
# happened, which matches how the other images degrade.
WPCLI_IMAGE="${WPCLI_IMAGE:-docker.io/library/wordpress:cli}"

# www-data inside both the wordpress and wordpress:cli images is uid/gid 33.
# Running as that uid means anything wp-cli writes into the shared volume
# lands with the ownership WordPress itself expects, rather than root-owned
# files WordPress can then not modify.
WPCLI_UID=33


# Colour is emitted only when stdout is a terminal. These tools are read by
# humans AND piped to logger by cron; raw escape codes in syslog are unreadable
# and make grepping the log harder for no benefit.
if [ -t 1 ]; then
  C_RED=$(printf '\033[31m'); C_YEL=$(printf '\033[33m'); C_OFF=$(printf '\033[0m')
else
  C_RED=""; C_YEL=""; C_OFF=""
fi

# ── Vulnerability data sources ───────────────────────────────────────────────
# Config lives outside the script so keys are not in a world-readable file and
# survive an update of this script.
VULN_CONF="/etc/wp-install/vuln-sources.conf"
VULN_CACHE="/var/cache/wp-vulns"
# v3. The v2 feed was open with no authentication and has been retired --
# anything still pointing at v2 silently stops receiving data. v3 requires a
# token generated under Integrations in a (free) Wordfence account, sent as a
# bearer credential in the Authorization header.
#
# Scanner feed rather than Production, deliberately: Production carries the
# full analysed records and is well over 100 MB, which is a poor thing to
# hand to jq on a 4 GB VM also running WordPress and MariaDB. Scanner is the
# minimal detection format -- exactly the fields this matching needs -- and it
# additionally contains newly discovered vulnerabilities that have not yet
# been fully analysed, so it is both smaller AND earlier.
WF_BASE="https://www.wordfence.com/api/intelligence/v3/vulnerabilities"
# scanner | production | both. Default scanner -- see the note above: it is
# the one that carries vulnerabilities still under research, so choosing
# production alone trades detection breadth for record detail.
WORDFENCE_FEED="${WORDFENCE_FEED:-scanner}"

# Parsed, never sourced: this runs as root and the file holds operator input. An
# allowlist of keys, assigned by case, leaves no path from its contents to
# execution. Same shape as _load_conf in wasp-offsite-backup.sh.
_load_vuln_conf() {
  [ -r "$VULN_CONF" ] || return 0
  while IFS= read -r _vc_l || [ -n "$_vc_l" ]; do
    _vc_v=${_vc_l#*=}
    case "$_vc_v" in
      "'"*"'") _vc_v=${_vc_v#\'}; _vc_v=${_vc_v%\'} ;;
      '"'*'"') _vc_v=${_vc_v#\"}; _vc_v=${_vc_v%\"} ;;
    esac
    case "$_vc_l" in
      WORDFENCE_API_KEY=*) WORDFENCE_API_KEY=$_vc_v ;;
      WORDFENCE_API_KEY_2=*) WORDFENCE_API_KEY_2=$_vc_v ;;
      WORDFENCE_FEED=*)    WORDFENCE_FEED=$_vc_v ;;
      WPVULNERABILITY=*)   WPVULNERABILITY=$_vc_v ;;
      WPV_SKIP=*)          WPV_SKIP=$_vc_v ;;
      KEV=*)               KEV=$_vc_v ;;
    esac
  done < "$VULN_CONF"
  unset _vc_l _vc_v
}
_load_vuln_conf

# Compare two dotted version strings. Returns 0 if $1 <= $2.
# WordPress plugin versions are not strict semver (1.2, 1.2.3, 203.0.113.4 all
# occur), so this pads to four fields and compares numerically field by field
# rather than relying on sort -V, which BusyBox does not implement
# consistently.
_ver_le() {
  _a=$(printf '%s' "$1" | tr -cd '0-9.' ); _b=$(printf '%s' "$2" | tr -cd '0-9.')
  _i=1
  while [ "$_i" -le 4 ]; do
    _x=$(printf '%s' "$_a" | cut -d. -f"$_i"); _x=${_x:-0}
    _y=$(printf '%s' "$_b" | cut -d. -f"$_i"); _y=${_y:-0}
    _x=$(printf '%s' "$_x" | sed 's/^0*//'); _x=${_x:-0}
    _y=$(printf '%s' "$_y" | sed 's/^0*//'); _y=${_y:-0}
    [ "$_x" -lt "$_y" ] 2>/dev/null && return 0
    [ "$_x" -gt "$_y" ] 2>/dev/null && return 1
    _i=$((_i+1))
  done
  return 0
}

# Refresh the Wordfence feed. This is a BULK download queried locally rather
# than a per-plugin lookup, which matters for two reasons: one request instead
# of one per plugin, and -- more importantly -- the list of plugins this site
# runs is never sent to a third party. A per-plugin API tells the provider
# your exact attack surface.
# Fetch one named feed into the cache. Called once or twice depending on
# WORDFENCE_FEED; the matcher then reads every cached feed file present, so
# "both" needs no special case downstream.
# _wf_key / _wf_tok: the token this fetch uses and how to name it (10.46).
# Empty means the first token, WORDFENCE_API_KEY.
_wf_key=""; _wf_tok=""; _wf_authfail=0
_wf_fetch_one() {
  _which="$1"; _force="${2:-}"
  _f="$VULN_CACHE/wordfence-${_which}.json"
  _age=99999
  [ -f "$_f" ] && _age=$(( ( $(date +%s) - $(stat -c %Y "$_f" 2>/dev/null || echo 0) ) / 3600 ))
  WF_FEED="${WF_BASE}/${_which}"
  _wf_do_fetch "$_force"
}

_wf_refresh() {
  mkdir -p "$VULN_CACHE"
  case "$WORDFENCE_FEED" in
    both)
      # Succeed if EITHER feed is usable. The first version returned failure
      # when the second fetch failed, which threw away a perfectly good
      # scanner feed and aborted the whole scan -- observed in the field as
      # "Rate limited (429)" with no results at all, despite scanner having
      # downloaded seconds earlier.
      # Scanner first and unconditionally: it is the feed that carries
      # vulnerabilities still under research, so if only one can be had, it
      # should be that one.
      _ok=0; _sok=0
      _wf_key=""; _wf_tok=""
      _wf_fetch_one scanner "${1:-}" && { _ok=1; _sok=1; }
      if [ -n "${WORDFENCE_API_KEY_2:-}" ]; then
        # A second token for the production feed (10.46). Wordfence limits
        # how often the feeds may be pulled, and with one token the 100 MB
        # production request came straight after the scanner request and was
        # often refused (429), or waited 60s and still was. With a token of
        # its own it does not wait, and is tried even when the scanner request
        # was refused. Wordfence does not say whether its limit counts per
        # token or per account; where it is per account, the 429 handling
        # below still applies and nothing is lost.
        _wf_key="$WORDFENCE_API_KEY_2"; _wf_tok="second "
        if _wf_fetch_one production "${1:-}"; then
          _ok=1
        elif [ "$_wf_authfail" = 1 ] && [ "$_sok" = 1 ]; then
          # The second token was refused outright. The first still works,
          # so the production feed is fetched with it as before.
          echo "  Fetching the production feed with the first token instead, after 60s." >&2
          _wf_key=""; _wf_tok=""
          sleep 60
          _wf_fetch_one production "${1:-}" && _ok=1
        fi
        _wf_key=""; _wf_tok=""
      elif [ "$_ok" = 0 ]; then
        # Scanner was refused, so the budget is already spent. Asking for the
        # 100 MB production feed immediately afterwards cannot succeed and
        # only deepens the rate limit -- the field log showed exactly that,
        # two 429s and two pointless 20s waits back to back.
        echo "  Skipping the production feed this run: the scanner request was" >&2
        echo "  refused, so another request now would only be refused too." >&2
      else
        # 60s, not 5s. Five was chosen without evidence and was not enough;
        # the two feeds are a small request and a 100 MB one, and the limit
        # counts requests rather than bytes.
        sleep 60
        _wf_fetch_one production "${1:-}" && _ok=1
      fi
      [ "$_ok" = 1 ] && return 0
      return 1 ;;
    production) _wf_fetch_one production "${1:-}" || return 1 ;;
    *)          _wf_fetch_one scanner "${1:-}" || return 1 ;;
  esac
  return 0
}

# The header file goes whatever the outcome (10.54). This used a RETURN trap,
# which BusyBox's ash does not have: the "|| true" hid that, and every daily
# run on a VM left a .hdr.<pid> file in the cache (a month's worth on a real
# one). The wrapper removes it, and the old ones go too.
_wf_do_fetch() {
  _wf_do_fetch_body "$@"; _wfr=$?
  rm -f "$VULN_CACHE/.hdr.$$"
  find "$VULN_CACHE" -maxdepth 1 -type f -name '.hdr.*' -mtime +1 -exec rm -f {} + 2>/dev/null || true
  return $_wfr
}

_wf_do_fetch_body() {
  _wf_authfail=0
  _wfk="${_wf_key:-${WORDFENCE_API_KEY:-}}"
  if [ -z "$_wfk" ]; then
    if [ -f "$_f" ]; then
      echo "  ⚠ No Wordfence token set — using the cached feed (${_age}h old)."
      echo "    It will go stale. Add one: wp-plugins.sh set-key wordfence <token>"
      return 0
    fi
    echo "  ✗ No Wordfence API token configured, and no cached feed to fall back on." >&2
    echo "    The v3 feed requires a token. It is free (personal and commercial)." >&2
    echo "      1. Create a free account and generate a token under Integrations:" >&2
    echo "         https://www.wordfence.com/products/wordfence-intelligence/" >&2
    echo "      2. wp-plugins.sh set-key wordfence <token>" >&2
    return 1
  fi
  if [ "${1:-}" = "force" ] || [ "$_age" -gt 12 ]; then
    echo "  Fetching Wordfence Intelligence v3 ${_which:-scanner} feed${_wf_tok:+ (${_wf_tok}token)}…"
    _code=$(curl -sS --max-time 180 -w '%{http_code}' \
              -H "Authorization: Bearer ${_wfk}" \
              -D "$VULN_CACHE/.hdr.$$" \
              -o "${_f}.tmp" "$WF_FEED" 2>/dev/null || echo 000)
    case "$_code" in
      401|403)
        rm -f "${_f}.tmp"
        _wf_authfail=1
        echo "  ✗ Wordfence rejected the ${_wf_tok}token (HTTP ${_code})." >&2
        echo "    Check it under Integrations in your Wordfence account, then:" >&2
        if [ -n "$_wf_tok" ]; then
          echo "      wp-plugins.sh set-key wordfence2 <token>     (or: set-key wordfence2 none)" >&2
        else
          echo "      wp-plugins.sh set-key wordfence <token>" >&2
        fi
        [ -f "$_f" ] && echo "    Using the cached feed (${_age}h old) meanwhile." >&2 && return 0
        return 1 ;;
      429)
        rm -f "${_f}.tmp"
        # One retry after a pause. A 429 here is usually the burst of two
        # large feed downloads rather than a sustained quota, so waiting a
        # few seconds generally clears it -- and giving up immediately meant
        # `both` users effectively never got the production feed at all.
        # Honour Retry-After when the server sends one. Guessing a delay when
        # the server has stated it is how a client keeps getting refused.
        _wait=$(awk 'BEGIN{IGNORECASE=1} /^Retry-After:/{gsub(/[^0-9]/,"",$2); print $2}' \
                  "$VULN_CACHE/.hdr.$$" 2>/dev/null | head -1)
        case "$_wait" in ''|*[!0-9]*) _wait=45 ;; esac
        [ "$_wait" -gt 300 ] && _wait=300
        echo "  ⚠ Rate limited (HTTP 429) on the ${_which:-} feed — waiting ${_wait}s and retrying once…" >&2
        sleep "$_wait"
        _code=$(curl -sS --max-time 180 -w '%{http_code}' \
                  -H "Authorization: Bearer ${_wfk}" \
                  -o "${_f}.tmp" "$WF_FEED" 2>/dev/null || echo 000)
        if [ "$_code" = "200" ] && [ -s "${_f}.tmp" ] && head -c1 "${_f}.tmp" | grep -q '{'; then
          mv -f "${_f}.tmp" "$_f"; chmod 644 "$_f"
          echo "  ✔ Retry succeeded." >&2
          return 0
        fi
        rm -f "${_f}.tmp"
        echo "  ✗ Still rate limited. Wordfence limits how often the feeds can be" >&2
        echo "    pulled; the cache is reused for 12h precisely to stay under it." >&2
        if [ -f "$_f" ]; then
          echo "    Using the cached ${_which:-} feed (${_age}h old)." >&2; return 0
        fi
        echo "    Try again shortly, or use one feed instead of both:" >&2
        echo "      sed -i 's/^WORDFENCE_FEED=.*/WORDFENCE_FEED=scanner/' /etc/wp-install/vuln-sources.conf" >&2
        return 1 ;;
    esac
    if [ "$_code" = "200" ] && [ -s "${_f}.tmp" ] && head -c1 "${_f}.tmp" | grep -q '{'; then
      mv -f "${_f}.tmp" "$_f"; chmod 644 "$_f"
    else
      rm -f "${_f}.tmp"
      [ -f "$_f" ] && echo "  ⚠ Refresh failed; using cached feed (${_age}h old)" \
                   || { echo "  ✗ Could not fetch the feed and no cache exists." >&2; return 1; }
    fi
  fi
  return 0
}

_wp() {
  # --network container:wordpress requires the wordpress container to be
  # running. Checked explicitly so the failure is a clear sentence rather
  # than a raw podman error about a missing namespace.
  if ! podman ps --filter 'name=^wordpress$' --filter status=running --format '{{.Names}}' \
       | grep -qx wordpress; then
    echo "✗  The 'wordpress' container is not running — start it first:" >&2
    echo "     doas rc-service wp-container start" >&2
    exit 1
  fi
  # The official WordPress image's wp-config.php reads DB_NAME/DB_USER/
  # DB_PASSWORD from the ENVIRONMENT (it is wp-config-docker.php). A wp-cli
  # container that mounts the same html directory but without those variables
  # loads a wp-config resolving to nothing, and every command dies with
  # "Error establishing a database connection" -- which reads like a database
  # or (in wp-mail.sh) a mail-server fault when neither is wrong. Uses the
  # same env-file as the real container so the two cannot drift.
  # NOTE the explicit `wp` before "$@". The wordpress:cli image's entrypoint
  # execs its arguments directly unless the first one starts with a dash, so
  # `podman run … wordpress:cli plugin install x` tries to exec a program
  # called `plugin` and dies with "plugin: not found". Every _wp call was
  # silently failing this way, hidden because each call site suppresses stderr
  # and falls back to a friendly message.
  # EGRESS PROXY. The wp-cli container shares the WordPress network namespace,
  # so it is subject to the same nftables rules: when EGRESS_PROXY=1 the ONLY
  # reachable destination is Squid at 10.89.10.2:3128. WordPress itself knows
  # this via WP_PROXY_HOST in wp-config, but wp-cli is a separate process that
  # would otherwise try to connect DIRECTLY and be silently dropped -- which
  # surfaces as "An unexpected error occurred... plugin could not be found",
  # a message that blames WordPress.org for a local firewall decision.
  #
  # Read the setting rather than assume it: when egress filtering is off these
  # variables stay empty and wp-cli connects directly, which is correct then.
  _wpcli_proxy=""
  # Strip quotes with sed, not a nested-quote `tr -d` -- that construct has
  # broken dash parsing in this repo twice before.
  _egress_on=$(sed -n 's/^EGRESS_PROXY=//p' /etc/wp-install/vars.sh 2>/dev/null \
               | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
  if [ "${_egress_on}" = "1" ]; then
    _wpcli_proxy="-e HTTP_PROXY=http://10.89.10.2:3128 -e HTTPS_PROXY=http://10.89.10.2:3128 -e NO_PROXY=localhost,127.0.0.1,mariadb,10.89.10.0/24,10.89.20.0/24"
  fi
  # shellcheck disable=SC2086
  # The wp-cli container also mounts /var/www/private (read-only). Without it
  # the SMTP mu-plugin loads, finds no config, and returns early -- so
  # PHPMailer falls back to PHP mail() and tries a local sendmail that does not
  # exist: "sendmail: can't connect to remote host (127.0.0.1)". Every other
  # mail check passes, because the relay, DNS and firewall are fine; the
  # credential simply was not visible to the process being asked to send.
  # Locked code (10.78): only a command that installs, updates or deletes gets the
  # files writable, and it loads no plugin or theme then.
  _wr="${WASP_WP_RUN:-/usr/local/bin/wasp-wp-run.sh}"
  # shellcheck disable=SC2046,SC2086
  podman run --rm \
    --network "container:wordpress" \
    --user "${WPCLI_UID}:${WPCLI_UID}" \
    --env-file "$WP_ENV_FILE" \
    -e WORDPRESS_DB_HOST=mariadb:3306 \
    ${_wpcli_proxy} \
    ${WPCLI_MOUNT:-} \
    -v /home/wpuser/wp/secrets:/var/www/private:ro \
    $("$_wr" --cli-mounts -- "$@" 2>/dev/null || echo "-v ${WP_HTML_DIR}:/var/www/html") \
    "$WPCLI_IMAGE" wp --path=/var/www/html "$@" $("$_wr" --cli-flags -- "$@" 2>/dev/null)
}

# The wasp_integrity syslog line (SIEM CONTRACT, below) and, since 10.31, the
# same result as an event: integrity.check, its key=value pairs as fields.
# WP-CLI's words for a plugin file that is not WordPress.org's (2.12 and 3.0), and
# the ones it uses for WordPress itself.
_SUM_BAD="checksum does not match|file was added|is missing|doesn't verify|does not verify"
_integrity() {  # crit|notice|info "result=... component=... ..."
  logger -t wasp-integrity -p "auth.$1" "wasp_integrity $2" 2>/dev/null || true
  case "$1" in crit) _isv=high ;; notice) _isv=low ;; *) _isv=info ;; esac
  # shellcheck disable=SC2086
  _ev integrity.check "$_isv" "Integrity check: $2" $2
  return 0
}

# ── Update window (10.31) ─────────────────────────────────────────────────────
# An update rewrites plugin, theme or core files, which is exactly what a SIEM's
# file-integrity monitoring exists to report. update phase=start and phase=end
# bracket the change, and the end event names what changed from which version to
# which, so a file-change alert can be matched to the update that explains it
# instead of being dismissed by habit. See docs/SIEM.md.
_update_run() {  # plugin|theme|core [wp-cli update arguments]
  _uk="$1"; shift
  # Not running: let _wp say so and stop, before anything is recorded.
  podman ps --filter 'name=^wordpress$' --filter status=running --format '{{.Names}}' 2>/dev/null \
    | grep -qx wordpress || _wp cli version
  _ub=$(mktemp); _ua=$(mktemp)
  ( _update_versions "$_uk" ) > "$_ub"
  _ev update info "Update started: ${_uk}s ${*:-}" phase=start component="$_uk" targets="${*:-all}" window_secs=1800
  _urc=0
  if [ "$_uk" = core ]; then _wp core update || _urc=$?; else _wp "$_uk" update "$@" || _urc=$?; fi
  ( _update_versions "$_uk" ) > "$_ua"
  _uch=$(awk -F, 'FILENAME == ARGV[1] { b[$1] = $2; next }
                  !($1 in b) { printf "%s%s:new>%s", s, $1, $2; s = " "; next }
                  b[$1] != $2 { printf "%s%s:%s>%s", s, $1, b[$1], $2; s = " " }' "$_ub" "$_ua")
  rm -f "$_ub" "$_ua"
  if [ "$_urc" = 0 ]; then
    _ev update info "Update finished: ${_uk}s${_uch:+ — ${_uch}}" phase=end component="$_uk" result=ok changed="$_uch"
  else
    _ev update medium "Update FAILED (exit ${_urc}): ${_uk}s${_uch:+ — ${_uch}}" phase=end component="$_uk" result=fail rc="$_urc" changed="$_uch"
  fi
  return 0
}
_update_versions() {  # kind -> "slug,version" lines
  if [ "$1" = core ]; then
    printf 'wordpress,%s\n' "$(_wp core version 2>/dev/null | tr -d '\r' | head -1)"
  else
    _wp "$1" list --fields=name,version --format=csv 2>/dev/null | tr -d '\r' | sed 1d
  fi
  return 0
}

show_status() {
  echo ""
  echo "WordPress — core / plugin / theme update status"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo ""
  echo "Core:"
  _wp core check-update 2>/dev/null || echo "  (could not check core — see 'wp-plugins.sh doctor')"
  echo ""
  echo "Plugins with updates available:"
  _wp plugin list --update=available --fields=name,version,update_version,status 2>/dev/null \
    || echo "  (could not list plugins)"
  echo ""
  echo "Themes with updates available:"
  _wp theme list --update=available --fields=name,version,update_version,status 2>/dev/null \
    || echo "  (could not list themes)"
  echo ""
  echo "Inactive plugins (still a risk — code on disk is reachable even when"
  echo "not activated, and unmaintained inactive plugins are a common entry point):"
  _wp plugin list --status=inactive --fields=name,version 2>/dev/null || true
  echo ""
  echo "Update:  wp-plugins.sh update-plugins        (all)"
  echo "         wp-plugins.sh update-plugins <slug> (one)"
  echo "         wp-plugins.sh update-core"
  echo "Note:    take a backup first — wp-db-backup.sh runs one on demand."
}

# Cron entry point. Deliberately silent when everything is current, so a
# weekly job does not train the operator to ignore its output; logs through
# syslog (not stdout mail) when something is pending, matching how every
# other scheduled job on this VM reports.
check_quiet() {
  _n_plug=$(_wp plugin list --update=available --field=name 2>/dev/null | grep -c .) || _n_plug=0
  _n_theme=$(_wp theme list --update=available --field=name 2>/dev/null | grep -c .) || _n_theme=0
  _core=$(_wp core check-update --field=version --format=csv 2>/dev/null | grep -c .) || _core=0
  if [ "${_n_plug:-0}" -gt 0 ] || [ "${_n_theme:-0}" -gt 0 ] || [ "${_core:-0}" -gt 0 ]; then
    _msg="WordPress updates pending: ${_n_plug} plugin(s), ${_n_theme} theme(s)"
    [ "${_core:-0}" -gt 0 ] && _msg="${_msg}, core update available"
    _msg="${_msg} — review with: wp-plugins.sh status"
    echo "$_msg" | logger -t wp-plugins
    # Also surface the plugin names, so the log line is actionable without
    # having to go and run the status command to find out what is pending.
    _wp plugin list --update=available --field=name 2>/dev/null \
      | while IFS= read -r _p; do
          [ -n "$_p" ] && echo "  pending plugin update: ${_p}" | logger -t wp-plugins
        done
  fi
}

# ── Scan bookkeeping ─────────────────────────────────────────────────────────
# Unit Separator, not a tab. Tab is whitespace to `read`, so consecutive tabs
# collapse: a record with no CVE slid its CVSS score into the CVE field, left the
# score empty, and printed a 9.8 as LOW. A non-whitespace IFS keeps empty fields.
_VD=$(printf '\037')

# Hours an answer stays usable. The feed refreshes twice a day when it can, so
# three days old means refreshing has been failing, not that nothing changed.
VULN_MAX_AGE_H=72

_incomplete() { printf '%s\n' "$1" >> "$VULN_CACHE/.incomplete.$$"; }

# ── Exploited in the wild: CISA's Known Exploited Vulnerabilities list ───────
# 10.29. Neither feed above says whether anyone is exploiting a vulnerability,
# and that is the fact that decides what to update first: a MEDIUM that is
# being exploited today matters more than a CRITICAL nobody has a working
# exploit for. CISA publishes the vulnerabilities it has evidence of being
# exploited, free, as one file (about 1.5 MB, some 1,400 entries). It is
# downloaded whole, once a day, and matched here, so nothing about this VM is
# sent anywhere -- like the Wordfence feed. Few WordPress plugins are on it;
# the ones that are, are the ones attackers are using.
#
# Enrichment, not a source: a list that cannot be fetched is said, and the
# scan is not INCOMPLETE because of it. KEV=0 in vuln-sources.conf turns it off.
KEV_URL="${KEV_URL:-https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json}"
KEV_HOURS=24
_KEV_NOTE=""; _KEV_AGE=""
_kev_refresh() {
  [ "${KEV:-1}" = 1 ] || return 0
  _kf="$VULN_CACHE/kev.txt"
  _ka=""
  if [ -s "$_kf" ]; then
    _ka=$(( ( $(date +%s) - $(stat -c %Y "$_kf" 2>/dev/null || echo 0) ) / 3600 ))
    [ "$_ka" -lt "$KEV_HOURS" ] && { _KEV_AGE="$_ka"; return 0; }
  fi
  _kc=$(curl -sS --max-time 60 -w '%{http_code}' -o "$VULN_CACHE/kev.json.tmp" "$KEV_URL" 2>/dev/null) || _kc=000
  # Only an answer that is plainly the list replaces the copy: a portal page,
  # a truncated download or an empty list would mark nothing, silently.
  if [ "$_kc" = 200 ] \
     && jq -e '(.vulnerabilities | type) == "array" and (.vulnerabilities | length) > 100' "$VULN_CACHE/kev.json.tmp" >/dev/null 2>&1 \
     && jq -r '.vulnerabilities[]
               | select((.cveID // "") | test("^CVE-[0-9]{4}-[0-9]{4,7}$"))
               | "\(.cveID)|\(.dateAdded // "" | tostring | .[0:10])|\(.knownRansomwareCampaignUse // "" | tostring)"' \
          "$VULN_CACHE/kev.json.tmp" > "$_kf.tmp" 2>/dev/null \
     && [ -s "$_kf.tmp" ]; then
    mv -f "$_kf.tmp" "$_kf"; _KEV_AGE=0
  else
    rm -f "$_kf.tmp"
    if [ -s "$_kf" ]; then
      _KEV_AGE="$_ka"
      [ "$_ka" -gt 168 ] && _KEV_NOTE="CISA's list of exploited vulnerabilities could not be refreshed for ${_ka}h; marked against that copy"
    else
      _KEV_NOTE="CISA's list of exploited vulnerabilities could not be downloaded (HTTP ${_kc}); findings are not marked as exploited or not"
    fi
  fi
  rm -f "$VULN_CACHE/kev.json.tmp"
  return 0
}
# CVE text -> "date|ransomware" of the first listed CVE in it, or nothing.
_kev_match() {
  [ -s "$VULN_CACHE/kev.txt" ] || return 1
  for _kid in $(printf '%s' "$1" | grep -oE 'CVE-[0-9]{4}-[0-9]{4,7}'); do
    _kl=$(grep -F "${_kid}|" "$VULN_CACHE/kev.txt" | head -1)
    [ -n "$_kl" ] && { printf '%s\n' "${_kl#*|}"; return 0; }
  done
  return 1
}

# Severity unknown is not severity low: LOW is the one band the daily alert drops.
# 10.31: structured events for a SIEM (docs/SIEM.md). Only for a scan of this
# site: a staged inventory (wp-import.sh) is not what is running.
_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wp-plugins "$_e" "$@" >/dev/null 2>&1; return 0; }

_sev_label() {  # score letter
  case "${1%%.*}" in
    9|10) echo CRITICAL; return 0 ;;
    7|8)  echo HIGH;     return 0 ;;
    4|5|6) echo MEDIUM;  return 0 ;;
    0|1|2|3) echo LOW;   return 0 ;;
  esac
  case "$2" in
    c|C) echo CRITICAL ;;
    h|H) echo HIGH ;;
    l|L|n|N) echo LOW ;;
    *)   echo MEDIUM ;;
  esac
  return 0
}

_finding() {  # slug version title cve score letter unfixed fix
  if [ -n "$4" ]; then
    grep -qxF "${1}|${4}" "$VULN_CACHE/.seen.$$" 2>/dev/null && return 0
    printf '%s|%s\n' "$1" "$4" >> "$VULN_CACHE/.seen.$$"
  fi
  _lab=$(_sev_label "$5" "$6")
  case "$_lab" in
    CRITICAL|HIGH) _col="$C_RED" ;;
    MEDIUM)        _col="$C_YEL" ;;
    *)             _col="" ;;
  esac
  _kx=""; [ -n "$4" ] && _kx=$(_kev_match "$4") || _kx=""
  if [ -n "$_kx" ]; then
    # Same first line as every finding, so everything that reads findings
    # still does; the marker follows it.
    printf '  [%s%s%s] %s %s   %sACTIVELY EXPLOITED%s\n' "$_col" "$_lab" "$C_OFF" "$1" "$2" "$C_RED" "$C_OFF"
  else
    printf '  [%s%s%s] %s %s\n' "$_col" "$_lab" "$C_OFF" "$1" "$2"
  fi
  printf '        %s\n' "$3"
  [ -n "$4" ] && printf '        %s   cvss %s\n' "$4" "${5:-n/a}"
  if [ -n "$_kx" ]; then
    _kd=${_kx%%|*}; _kr=${_kx#*|}
    printf '        exploited in the wild: on CISA'"'"'s list since %s%s\n' "${_kd:-an unknown date}" \
      "$([ "$_kr" = Known ] && echo ', used in ransomware campaigns')"
    echo "$1" >> "$VULN_CACHE/.kev.$$"
  fi
  if [ "$7" = 1 ]; then
    printf '        NO FIX PUBLISHED: deactivate and delete it, or record the risk\n'
  else
    printf '        fix: %s\n' "$8"
  fi
  echo "$1" >> "$VULN_CACHE/.hits.$$"
  if [ -z "${_inv_file:-}" ] && { [ -n "$_kx" ] || [ "$_lab" = CRITICAL ] || [ "$_lab" = HIGH ]; }; then
    _evl=$(printf '%s' "$_lab" | tr 'A-Z' 'a-z'); [ -n "$_kx" ] && _evl=critical
    _ev vuln.finding "$_evl" "${1} ${2}: ${3}" component="$1" version="$2" cve="$4" cvss="$5" \
      exploited="$([ -n "$_kx" ] && echo yes || echo no)" kev_date="${_kx%%|*}" \
      fix="$([ "$7" = 1 ] && echo none || printf '%s' "$8")"
  fi
  return 0
}

# ── WPVulnerability (on unless turned off) ─────────────────────────────────────────────────
# Needs no token, so a VM with no Wordfence account still gets scanned, and it is
# the only source here for core, PHP and MariaDB. The cost is stated at install
# and in vuln-sources: one request per component, so the provider sees this VM's
# address and the name of everything it runs, and for core, PHP and MariaDB the
# version too. Turning it off writes WPVULNERABILITY=0. WPV_SKIP in
# vuln-sources.conf holds slugs that must not leave the VM, such as a client's
# bespoke plugin.
#
# Runs on the VM, not through WordPress, like the Wordfence download, so it adds
# nothing to the Squid allowlist and a compromised site gains no new destination.
#
# THREE OUTCOMES, KEPT APART. Answered is data. Unknown (a 404 or an API error
# flag) is an honest "no record", normal for a commercial plugin and not a
# failure. Failed is no answer at all, and makes the scan INCOMPLETE. The vendor
# client folds all three into "no vulnerabilities"; that is the failure this
# file exists to avoid.
WPV_BASE="https://www.wpvulnerability.net"
WPV_CACHE_HOURS=12
# 10.28: at most this many cached answers are refreshed in one run; the rest
# are used as they are while they are inside VULN_MAX_AGE_H, and refreshed on
# a later run. Every answer was fetched in the same minute, so every answer
# expired in the same minute, and the daily run asked for all of them at once
# -- about forty requests in a few seconds, which is what a free API's rate
# limit exists to refuse. A component with no answer at all is always asked.
WPV_REFRESH_MAX="${WPV_REFRESH_MAX:-15}"

# Hours before a component's answer is refreshed: 12 plus 0-5 by its name, so
# answers fetched together do not all expire together.
_wpv_ttl() {
  _wj=$(printf '%s' "$1" | cksum | awk '{print $1 % 6}')
  echo $((WPV_CACHE_HOURS + _wj))
}

# No answer this run. 10.28: a cached answer, when there is one, is used
# instead and marked with its age (3); before, a refusal made the component
# failed even with yesterday's answer on disk, and the scan INCOMPLETE.
_wpv_fallback() {
  [ -n "${_wa:-}" ] && [ -s "$_wc" ] && { _WPV_AGE="$_wa"; return 3; }
  return 1
}

_wpv_get() {  # kind key -> 0 answered, 3 answered from an older copy, 2 unknown, 1 failed
  _wc="$VULN_CACHE/wpv/${1}-${2}.json"
  mkdir -p "$VULN_CACHE/wpv"
  _wa=""; _WPV_AGE=""
  if [ -f "$_wc" ]; then
    _wa=$(( ( $(date +%s) - $(stat -c %Y "$_wc" 2>/dev/null || echo 0) ) / 3600 ))
    [ "$_wa" -lt "$(_wpv_ttl "${1}-${2}")" ] && return 0
    _wn=$(grep -c . "$VULN_CACHE/.wpv-fetched.$$" 2>/dev/null) || _wn=0
    if [ "$_wn" -ge "$WPV_REFRESH_MAX" ] && [ "$_wa" -le "$VULN_MAX_AGE_H" ]; then
      echo "${1}-${2}" >> "$VULN_CACHE/.wpv-deferred.$$"
      return 0
    fi
  fi
  # Refused repeatedly this run: stop asking. The rest use what they have.
  [ -f "$VULN_CACHE/.wpv-stop.$$" ] && { _wpv_fallback; return $?; }
  echo "${1}-${2}" >> "$VULN_CACHE/.wpv-fetched.$$"
  # Three tries, with a pause between. This gave up after one refusal and
  # marked every remaining component failed, so on the unattended daily run a
  # momentary rate limit turned into an INCOMPLETE verdict for the whole site.
  # A 429 waits for Retry-After when the server states it (header names are
  # case-insensitive, and HTTP/2 sends them lower-case), otherwise 5 then 15
  # seconds, capped at 60. A timeout or a 5xx is retried the same way. Only a
  # 429 that survives every try stops the run asking -- politeness to a free
  # API -- and that is reported, never read as "no vulnerabilities".
  _try=1
  while :; do
    _code=$(curl -sS --max-time 20 -w '%{http_code}' -D "${_wc}.hdr" -o "${_wc}.tmp" \
              "${WPV_BASE}/${1}/${2}/" 2>/dev/null) || true
    case "$_code" in [0-9][0-9][0-9]) : ;; *) _code=000 ;; esac
    case "$_code" in
      200)
        rm -f "${_wc}.hdr"
        if jq -e 'type == "object"' "${_wc}.tmp" >/dev/null 2>&1; then
          mv "${_wc}.tmp" "$_wc"
          return 0
        fi
        rm -f "${_wc}.tmp"; _wpv_fallback; return $? ;;
      404) rm -f "${_wc}.tmp" "${_wc}.hdr"; return 2 ;;
      429|000|5[0-9][0-9])
        rm -f "${_wc}.tmp"
        if [ "$_try" -ge 3 ]; then
          rm -f "${_wc}.hdr"
          [ "$_code" = 429 ] && : > "$VULN_CACHE/.wpv-stop.$$"
          _wpv_fallback; return $?
        fi
        _wait=""
        [ "$_code" = 429 ] && _wait=$(tr -d '\r' 2>/dev/null < "${_wc}.hdr" \
            | awk -F: 'tolower($1)=="retry-after" {gsub(/[^0-9]/, "", $2); print $2; exit}')
        case "$_wait" in ''|*[!0-9]*) [ "$_try" = 1 ] && _wait=5 || _wait=15 ;; esac
        [ "$_wait" -gt 60 ] && _wait=60
        rm -f "${_wc}.hdr"
        sleep "$_wait"
        _try=$((_try + 1)) ;;
      *) rm -f "${_wc}.tmp" "${_wc}.hdr"; _wpv_fallback; return $? ;;
    esac
  done
}

_op_true() {  # have op want. An operator this does not know reports, not hides.
  case "$2" in
    ge|'>=')     _ver_le "$3" "$1" ;;
    gt|'>')      ! _ver_le "$1" "$3" ;;
    le|'<=')     _ver_le "$1" "$3" ;;
    lt|'<')      ! _ver_le "$3" "$1" ;;
    eq|'='|'==') _ver_le "$1" "$3" && _ver_le "$3" "$1" ;;
    ne|'!=')     ! { _ver_le "$1" "$3" && _ver_le "$3" "$1"; } ;;
    *)           return 0 ;;
  esac
}

_wpv_in_range() {  # kind version min_op min_ver max_op max_ver
  # The rules the provider's own client applies (wpvulnerability_is_vulnerability_applicable
  # and wpvulnerability_get_vulnerabilities): both bounds, then whichever one is
  # given; an entry with NO bounds does not apply. Core is the exception -- its
  # endpoint is per version, so everything it returns is for that version.
  # This used to treat "no bounds" as "every version", which reported plugin,
  # theme, PHP and MariaDB entries the provider itself would not.
  _k="$1"; shift
  if [ -z "$2$3$4$5" ]; then
    [ "$_k" = core ] && return 0
    return 1
  fi
  if [ -n "$2" ] && [ -n "$3" ]; then _op_true "$1" "$2" "$3" || return 1; fi
  if [ -n "$4" ] && [ -n "$5" ]; then _op_true "$1" "$4" "$5" || return 1; fi
  return 0
}

_wpv_check() {  # kind key label version fix
  _wr=0
  _wpv_get "$1" "$2" || _wr=$?
  case "$_wr" in
    0) : ;;
    3) # An older answer. Inside VULN_MAX_AGE_H it is used and said to be; past
       # it, it is still checked -- an old answer finds old bugs -- and the scan
       # is incomplete.
       if [ "${_WPV_AGE:-0}" -le "$VULN_MAX_AGE_H" ]; then
         echo "${_WPV_AGE}|$3" >> "$VULN_CACHE/.wpv-stale.$$"
       else
         echo "${_WPV_AGE}|$3" >> "$VULN_CACHE/.wpv-old.$$"
       fi ;;
    2) echo "$3" >> "$VULN_CACHE/.wpv-unknown.$$"; return 0 ;;
    *) echo "$3" >> "$VULN_CACHE/.wpv-failed.$$";  return 0 ;;
  esac
  _wj="$VULN_CACHE/wpv/${1}-${2}.json"
  if [ "$(jq -r '.error // 0' "$_wj" 2>/dev/null)" != 0 ]; then
    echo "$3" >> "$VULN_CACHE/.wpv-unknown.$$"; return 0
  fi
  if [ "$(jq -r '.data == null' "$_wj" 2>/dev/null)" = true ]; then
    echo "$3" >> "$VULN_CACHE/.wpv-unknown.$$"; return 0
  fi
  if [ "$(jq -r '.data.closed // 0' "$_wj" 2>/dev/null)" = 1 ]; then
    printf '  [NOTICE] %s: closed on WordPress.org, so no further fixes will come\n' "$3"
  fi
  # Captured, not piped. A response in an unexpected shape makes jq fail, and in a
  # pipeline that failure is an empty list, which reads as no vulnerabilities.
  # "impact" is read by its type (10.54). WPVulnerability sends "impact": []
  # for an entry with no score, and "impact": {"cvss": ...} for one with. The
  # old ".impact.cvss" failed on the empty array, and that failure marked the
  # whole component "did not answer": Akismet, Elementor, Yoast, UpdraftPlus,
  # Gravity Forms and 10 more on one real site -- every one of them unchecked
  # by this source, on every run, reported as INCOMPLETE. The score only
  # labels a finding. Everything that decides WHETHER an entry applies -- the
  # list itself, the entry, its operator -- stays strict: a shape this does not
  # know there is still a failure, never "no vulnerabilities".
  _wrows=$(jq -r '
    (.data.vulnerability // [])[]
    | ((.impact | if type == "object" then .cvss else null end)
       | if type == "object" then . else {} end) as $cv
    | [ (.operator.min_operator // ""), (.operator.min_version // ""),
        (.operator.max_operator // ""), (.operator.max_version // ""),
        (.operator.unfixed // 0),
        (.name // "untitled"),
        ([(.source // [])[] | (.id // "" | tostring) | select(startswith("CVE-"))][0] // ""),
        ($cv.score // ""), ($cv.severity // "") ]
    | map(tostring | gsub("[[:cntrl:]]"; " ")) | join("\u001f")
  ' "$_wj" 2>/dev/null) || { echo "$3" >> "$VULN_CACHE/.wpv-failed.$$"; return 0; }
  [ -n "$_wrows" ] || return 0
  _wup=$(_upd_for "$1" "$2")
  printf '%s\n' "$_wrows" | while IFS="$_VD" read -r _mo _mv _xo _xv _un _title _cve _score _lt; do
    _wpv_in_range "$1" "$4" "$_mo" "$_mv" "$_xo" "$_xv" || continue
    _wfix="$5"
    if [ -n "$_wup" ]; then
      if _wpv_in_range "$1" "$_wup" "$_mo" "$_mv" "$_xo" "$_xv"; then
        _wfix="$5 -- the update available now (${_wup}) does NOT fix this one"
      else
        _wfix="update available now: ${_wup} fixes this -- $5"; _un=0
        echo "$3" >> "$VULN_CACHE/.fixable.$$"
      fi
    fi
    _finding "$3" "$4" "$_title" "$_cve" "$_score" "$_lt" "${_un:-0}" "$_wfix"
  done
  return 0
}

# 10.28: the version an available update would install, or nothing. Read once
# per scan from WordPress (live site only), so a finding can say whether the
# update on offer fixes it -- "update" was the advice for every finding,
# including the ones the newest release still has.
_upd_for() {  # kind slug
  [ -s "$VULN_CACHE/.upd.$$" ] || return 0
  awk -F, -v k="$1" -v s="$2" '$1 == k && $2 == s { print $3; exit }' "$VULN_CACHE/.upd.$$"
}

# The feeds are read once, for every installed slug together (10.63). They were
# parsed again for each plugin: the scanner feed is over 90 MB, so a site with
# thirty plugins took minutes, and a parse that failed (memory) read as "no
# known flaw". A record both feeds hold is taken from the later one.
_wf_index() {  # inventory on stdin -> $VULN_CACHE/.wf.$$ : slug, then the range fields
  _want=$(awk -F, '($1 == "plugin" || $1 == "theme") && $2 ~ /^[A-Za-z0-9._-]+$/ {print $2}' | sort -u | jq -R . | jq -sc 'map({(.): 1}) | add // {}') || return 1
  _rev=""; for _f in $_feeds; do _rev="$_f $_rev"; done
  : > "$VULN_CACHE/.wfr.$$"; _fn=0
  for _f in $_rev; do
    _fn=$((_fn + 1))
    jq -r --argjson want "$_want" --arg n "$_fn" '
      to_entries[] | .key as $id | .value as $v
      | ($v.software // [])[] | select(.slug != null and $want[.slug] == 1) | .slug as $s
      | (.affected_versions // {}) | to_entries[] | .value as $r
      | [ $n, $id, $s,
          ($r.from_version // "*"), ($r.from_inclusive|tostring),
          ($r.to_version // "*"),   ($r.to_inclusive|tostring),
          ($v.title // "untitled"), ($v.cve // ""),
          (($v.cvss.score // "") | tostring) ]
      | map(tostring | gsub("[[:cntrl:]]"; " ")) | join("\u001f")
    ' "$_f" >> "$VULN_CACHE/.wfr.$$" 2>/dev/null || { rm -f "$VULN_CACHE/.wfr.$$"; return 1; }
  done
  awk -F "$_VD" -v OFS="$_VD" '!($2 in by) {by[$2] = $1} by[$2] == $1 {print $3, $4, $5, $6, $7, $8, $9, $10}' \
    "$VULN_CACHE/.wfr.$$" > "$VULN_CACHE/.wf.$$" || return 1
  rm -f "$VULN_CACHE/.wfr.$$"
}

_wf_match() {  # kind slug version
  _ranges=$(awk -F "$_VD" -v s="$2" '$1 == s {print substr($0, length(s) + 2)}' "$VULN_CACHE/.wf.$$" 2>/dev/null)
  [ -n "$_ranges" ] || return 0
  _xup=$(_upd_for "$1" "$2")

  printf '%s\n' "$_ranges" | while IFS="$_VD" read -r _fv _fi _tv _ti _title _cve _score; do  # subshell-ok: _ver_le only counts its own loop
    # Is the installed version inside this affected range?
    _in=1
    if [ "$_fv" != "*" ]; then
      if [ "$_fi" = "true" ]; then _ver_le "$_fv" "$3" || _in=0
      else _ver_le "$3" "$_fv" && _in=0; fi
    fi
    if [ "$_tv" != "*" ] && [ "$_in" = 1 ]; then
      if [ "$_ti" = "true" ]; then _ver_le "$3" "$_tv" || _in=0
      else _ver_le "$_tv" "$3" && _in=0; fi
    fi
    [ "$_in" = 1 ] || continue
    _xfix="wp-plugins.sh update-${1}s $2"
    if [ -n "$_xup" ]; then
      # The same range test, against the version an update would install.
      _uin=1
      if [ "$_fv" != "*" ]; then
        if [ "$_fi" = "true" ]; then _ver_le "$_fv" "$_xup" || _uin=0
        else _ver_le "$_xup" "$_fv" && _uin=0; fi
      fi
      if [ "$_tv" != "*" ] && [ "$_uin" = 1 ]; then
        if [ "$_ti" = "true" ]; then _ver_le "$_xup" "$_tv" || _uin=0
        else _ver_le "$_tv" "$_xup" && _uin=0; fi
      fi
      if [ "$_uin" = 1 ]; then
        _xfix="$_xfix -- the update available now (${_xup}) does NOT fix this one"
      else
        _xfix="update available now: ${_xup} fixes this -- $_xfix"
        echo "$2" >> "$VULN_CACHE/.fixable.$$"
      fi
    fi
    _finding "$2" "$3" "$_title" "$_cve" "$_score" "" 0 "$_xfix"
  done
  return 0
}

# Exit 0 means every source answered, with or without findings. Exit 3 means the
# scan could not say, and the output carries one `INCOMPLETE:` line per reason,
# which is what wp-vuln-cron.sh alerts on. "The scanner did not run" must never
# read as "the scanner found nothing".
#
# $1: an inventory file of kind,slug,version lines, for scanning something other
# than the live site (wp-import.sh, before a staged site is installed).
vuln_scan() {
  _inv_file="${1:-}"
  command -v jq >/dev/null 2>&1 || { echo "✗ jq is required: apk add jq" >&2; exit 1; }
  mkdir -p "$VULN_CACHE"
  rm -f "$VULN_CACHE/.incomplete.$$" "$VULN_CACHE/.seen.$$" "$VULN_CACHE/.hits.$$" \
        "$VULN_CACHE/.wpv-failed.$$" "$VULN_CACHE/.wpv-unknown.$$" "$VULN_CACHE/.wpv-stop.$$" \
        "$VULN_CACHE/.wpv-fetched.$$" "$VULN_CACHE/.wpv-deferred.$$" "$VULN_CACHE/.wpv-stale.$$" \
        "$VULN_CACHE/.wpv-old.$$" "$VULN_CACHE/.wf.$$" "$VULN_CACHE/.wfr.$$" "$VULN_CACHE/.upd.$$" "$VULN_CACHE/.fixable.$$" "$VULN_CACHE/.kev.$$"

  _wf_ok=1
  _wf_refresh || _wf_ok=0
  # Read every cached feed. With WORDFENCE_FEED=both a vulnerability can appear
  # in both files; _finding drops the repeat.
  _feeds=$(ls "$VULN_CACHE"/wordfence-*.json 2>/dev/null || true)
  _src_list=""
  if [ -n "$_feeds" ]; then
    _new=$(ls -t $_feeds | head -1)
    _fa=$(( ( $(date +%s) - $(stat -c %Y "$_new" 2>/dev/null || echo 0) ) / 3600 ))
    _src_list="Wordfence Intelligence ${WORDFENCE_FEED} feed (${_fa}h old)"
    [ "$_wf_ok" = 1 ] || _incomplete "the Wordfence feed could not be refreshed; using a ${_fa}h old copy"
    [ "$_fa" -le "$VULN_MAX_AGE_H" ] || _incomplete "the Wordfence feed is ${_fa}h old"
    # The matcher reads these with errors hidden, so a damaged file would match
    # nothing and look clean.
    jq -e 'type == "object"' "$_new" >/dev/null 2>&1 \
      || _incomplete "the Wordfence feed is unreadable; run wp-plugins.sh vuln-refresh"
  elif [ -n "${WORDFENCE_API_KEY:-}" ]; then
    _incomplete "the Wordfence feed could not be downloaded"
  elif [ "${WPVULNERABILITY:-1}" != 1 ]; then
    _incomplete "no vulnerability source: wp-plugins.sh set-key wordfence <token>"
  fi
  if [ "${WPVULNERABILITY:-1}" = 1 ]; then
    _src_list="${_src_list:+${_src_list}, }WPVulnerability (per-component lookups)"
  fi
  _kev_refresh
  [ -n "$_KEV_AGE" ] && _src_list="${_src_list:+${_src_list}, }CISA KEV, exploited in the wild (${_KEV_AGE}h old)"

  echo ""
  echo "Vulnerability scan — ${_inv_file:+staged }plugins and themes"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo "  Sources: ${_src_list:-none}"
  [ -n "$_KEV_NOTE" ] && echo "  Note: ${_KEV_NOTE}"
  echo ""

  if [ -n "$_inv_file" ]; then
    _inv=$(cat "$_inv_file")
  else
    _inv=$(_wp plugin list --fields=name,version,status --format=csv 2>/dev/null \
           | tail -n +2 | awk -F, 'NF{print "plugin," $1 "," $2}') || _inv=""
    _inv="${_inv}
$(_wp theme list --fields=name,version,status --format=csv 2>/dev/null \
  | tail -n +2 | awk -F, 'NF{print "theme," $1 "," $2}')" || true
    [ -n "$(printf '%s' "$_inv" | tr -d '[:space:]')" ] \
      || _incomplete "could not list the installed plugins and themes"
    { _wp plugin list --update=available --fields=name,update_version --format=csv 2>/dev/null \
        | tail -n +2 | awk -F, 'NF >= 2 && $2 != "" {print "plugin," $1 "," $2}'
      _wp theme list --update=available --fields=name,update_version --format=csv 2>/dev/null \
        | tail -n +2 | awk -F, 'NF >= 2 && $2 != "" {print "theme," $1 "," $2}'
    } | tr -d '\r' > "$VULN_CACHE/.upd.$$" || true
  fi

  if [ -n "$_feeds" ]; then
    : > "$VULN_CACHE/.wf.$$"
    printf '%s\n' "$_inv" | _wf_index \
      || _incomplete "the Wordfence data could not be read, so nothing was checked against it"
  fi
  if [ -n "$_src_list" ]; then
    printf '%s\n' "$_inv" | while IFS=, read -r _kind _slug _ver; do
      [ -n "$_slug" ] || continue
      # An inventory can come from an untrusted archive, and these reach a URL.
      case "$_slug" in *[!A-Za-z0-9._-]*) continue ;; esac
      case "$_ver"  in *[!A-Za-z0-9.+_-]*) continue ;; esac
      case "$_kind" in plugin|theme) : ;; *) continue ;; esac
      [ -z "$_feeds" ] || _wf_match "$_kind" "$_slug" "$_ver"
      if [ "${WPVULNERABILITY:-1}" = 1 ]; then
        case " ${WPV_SKIP:-} " in *" ${_slug} "*) continue ;; esac
        _wpv_check "$_kind" "$_slug" "$_slug" "$_ver" "wp-plugins.sh update-${_kind}s $_slug"
      fi
    done
  fi

  # Core and the runtime. Only this source can answer, and only for the live site.
  if [ "${WPVULNERABILITY:-1}" = 1 ] && [ -z "$_inv_file" ]; then
    _cv=$(_wp core version 2>/dev/null | tr -d '\r' | head -1) || _cv=""
    _pv=$(podman exec wordpress php -r 'echo PHP_VERSION;' 2>/dev/null | tr -d '\r') || _pv=""
    _mv=$(podman exec mariadb mariadb --version 2>/dev/null \
          | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) || _mv=""
    for _sw in "core|WordPress core|${_cv}|update.sh status" \
               "php|PHP|${_pv}|update.sh status" \
               "mariadb|MariaDB|${_mv}|update.sh status"; do
      _k=${_sw%%|*}; _r=${_sw#*|}; _l=${_r%%|*}; _r=${_r#*|}; _v=${_r%%|*}; _x=${_r#*|}
      case "$_v" in
        ''|*[!0-9.]*) _incomplete "could not read the ${_l} version" ;;
        *) _wpv_check "$_k" "$_v" "$_l" "$_v" "$_x" ;;
      esac
    done
  fi

  if [ -f "$VULN_CACHE/.wpv-failed.$$" ]; then
    _nf=$(grep -c . "$VULN_CACHE/.wpv-failed.$$") || _nf=0
    _incomplete "WPVulnerability did not answer for ${_nf} component(s)"
  fi
  if [ -f "$VULN_CACHE/.wpv-stale.$$" ]; then
    _ns=$(grep -c . "$VULN_CACHE/.wpv-stale.$$") || _ns=0
    _sa=$(cut -d'|' -f1 "$VULN_CACHE/.wpv-stale.$$" | sort -n | tail -1)
    echo "  ${_ns} component(s) were checked against WPVulnerability's answer from up"
    echo "  to ${_sa}h ago: the service did not answer this run (busy or rate-limited)."
    echo "  Answers up to ${VULN_MAX_AGE_H}h old are used and refreshed on a later run."
  fi
  if [ -f "$VULN_CACHE/.wpv-old.$$" ]; then
    _no=$(grep -c . "$VULN_CACHE/.wpv-old.$$") || _no=0
    _oa=$(cut -d'|' -f1 "$VULN_CACHE/.wpv-old.$$" | sort -n | tail -1)
    _incomplete "WPVulnerability has not answered for ${_no} component(s) for over ${VULN_MAX_AGE_H}h; they were checked against answers up to ${_oa}h old"
  fi
  if [ -f "$VULN_CACHE/.wpv-deferred.$$" ]; then
    _nd=$(grep -c . "$VULN_CACHE/.wpv-deferred.$$") || _nd=0
    echo "  ${_nd} older answer(s) kept for a later run (at most ${WPV_REFRESH_MAX} are refreshed per run)."
  fi
  if [ -f "$VULN_CACHE/.wpv-unknown.$$" ]; then
    _nu=$(grep -c . "$VULN_CACHE/.wpv-unknown.$$") || _nu=0
    echo "  ${_nu} component(s) have no WPVulnerability record, which is normal for"
    echo "  commercial and bespoke plugins. They were not checked by that source."
  fi

  # `grep -c` prints its count AND exits 1 when that count is zero, so
  # `$(grep -c ...) || echo 0` yields "0\n0" and the arithmetic test below
  # dies with "too many arguments". Assign on failure instead of appending.
  if [ -f "$VULN_CACHE/.hits.$$" ]; then
    _hits=$(sort -u "$VULN_CACHE/.hits.$$" | grep -c .) || _hits=0
  else
    _hits=0
  fi

  _end=0
  echo ""
  if [ "${_hits:-0}" -gt 0 ]; then
    echo "  ${_hits} component(s) match a known vulnerability."
    if [ -s "$VULN_CACHE/.kev.$$" ]; then
      _kv=$(sort -u "$VULN_CACHE/.kev.$$" | tr '\n' ' ' | sed 's/ *$//')
      echo "  ACTIVELY EXPLOITED, deal with these first: ${_kv}"
      echo "    CISA has evidence of attacks using them. Update now, or deactivate and"
      echo "    delete until a fix exists."
    fi
    if [ -s "$VULN_CACHE/.fixable.$$" ]; then
      _fx=$(sort -u "$VULN_CACHE/.fixable.$$" | tr '\n' ' ' | sed 's/ *$//')
      echo "  An update available now fixes at least one of them for: ${_fx}"
      echo "    wp-plugins.sh update-plugins <slug>   (a backup is taken first)"
    fi
    echo "  Update first, then re-run. If no fix exists yet, consider deactivating"
    echo "  and deleting the plugin — deactivated code is still on disk and still"
    echo "  reachable by direct request."
  elif [ ! -f "$VULN_CACHE/.incomplete.$$" ]; then
    echo "  No installed component matched a known vulnerability."
    echo "  That is a statement about DISCLOSED issues in these sources, not proof"
    echo "  the site is safe: ~46% of plugin vulnerabilities have no patch at the"
    echo "  time they are disclosed, and a plugin nobody has audited has no CVEs by"
    echo "  definition."
  fi
  _reason=""
  if [ -f "$VULN_CACHE/.incomplete.$$" ]; then
    _end=3
    echo ""
    while IFS= read -r _why; do
      printf '  INCOMPLETE: %s\n' "$_why"
      _reason="${_reason}${_reason:+; }${_why}"
    done < "$VULN_CACHE/.incomplete.$$"
    echo "  This scan is NOT a clean result. It could not check everything."
  fi
  if [ -z "$_inv_file" ]; then
    _nk=0; [ -s "$VULN_CACHE/.kev.$$" ] && { _nk=$(sort -u "$VULN_CACHE/.kev.$$" | grep -c .) || _nk=0; }
    if [ "$_nk" -gt 0 ]; then _evs=critical; elif [ "${_hits:-0}" -gt 0 ]; then _evs=medium
    elif [ "$_end" != 0 ]; then _evs=low; else _evs=info; fi
    _ev vuln.scan "$_evs" "Vulnerability scan: ${_hits:-0} vulnerable component(s), ${_nk} actively exploited$([ "$_end" = 0 ] || echo ', INCOMPLETE')" \
      vulnerable="${_hits:-0}" exploited="$_nk" result="$([ "$_end" = 0 ] && echo complete || echo incomplete)" reason="$_reason"
    {
      printf 'at=%s\n' "$(date +%s)"
      [ "$_end" = 0 ] && printf 'result=complete\n' || printf 'result=incomplete\n'
      printf 'reason=%s\n' "$_reason"
    } > "$VULN_CACHE/.last-scan"
  fi
  rm -f "$VULN_CACHE/.incomplete.$$" "$VULN_CACHE/.seen.$$" "$VULN_CACHE/.hits.$$" \
        "$VULN_CACHE/.wpv-failed.$$" "$VULN_CACHE/.wpv-unknown.$$" "$VULN_CACHE/.wpv-stop.$$" \
        "$VULN_CACHE/.wpv-fetched.$$" "$VULN_CACHE/.wpv-deferred.$$" "$VULN_CACHE/.wpv-stale.$$" \
        "$VULN_CACHE/.wpv-old.$$" "$VULN_CACHE/.wf.$$" "$VULN_CACHE/.wfr.$$" "$VULN_CACHE/.upd.$$" "$VULN_CACHE/.fixable.$$" "$VULN_CACHE/.kev.$$"

  # Licensing obligation of the Wordfence feed, not decoration: MITRE
  # copyright claims must be displayed for MITRE records shown to end users.
  echo ""
  if [ -n "$_feeds" ]; then
    echo "  Vulnerability data: Wordfence Intelligence (free API). Records"
    echo "  sourced from MITRE remain (c) MITRE Corporation."
  fi
  [ "${WPVULNERABILITY:-1}" = 1 ] && echo "  Vulnerability data from WPVulnerability."
  [ -n "$_KEV_AGE" ] && echo "  Exploitation data: CISA Known Exploited Vulnerabilities catalog."
  return "$_end"
}

# ── Verify core and plugin files against WordPress.org checksums ─────────────
# Detects a plugin or core file that has been MODIFIED since it was installed:
# the signature of a backdoor injected through a vulnerable plugin, which is how
# most WordPress compromises actually persist.
#
# WHY THE EXIT CODE IS NOT TRUSTED
#
# wp-cli's own exit status is not a safe pass/fail here, and this is documented
# behaviour rather than a bug. `wp plugin verify-checksums --all` reports e.g.
# "Verified 2 of 3 plugins (1 skipped)" and STILL EXITS 0 -- the skip happens
# because a plugin has no checksum published on WordPress.org, which is true of
# every commercial plugin and every bespoke one. A caller that trusts the exit
# code sees success while a plugin went unchecked.
#
# So this parses the counts, compares verified against total, and reports the
# three states separately, because they mean completely different things:
#
#   VERIFIED  the files match what WordPress.org published
#   MODIFIED  they do NOT match -- investigate, this is the finding
#   SKIPPED   no published checksum exists -- EXPECTED for Divi, Elementor Pro
#             and anything bespoke, and NOT a problem, but it does mean those
#             files are outside this control and need integrity cover elsewhere
#
# Exits nonzero only on MODIFIED. Skipped items are reported, never counted as
# failures, and never hidden.
# SIEM CONTRACT (Wazuh and friends)
# Every outcome is written to syslog with tag `wasp-integrity` in key=value
# form, so a rule can match on fields rather than parsing prose that will
# change. The shape is stable; treat it as an interface:
#
#   wasp_integrity result=PASS|FAIL|SKIP component=core|plugins|all reason=...
#
#   auth.crit    result=FAIL  -> alert. A modified core or plugin file.
#   auth.notice  result=SKIP  -> informational. Commercial/bespoke plugins have
#                                no published checksum; expected, but it means
#                                those files need FIM cover from the SIEM side.
#   auth.info    result=PASS  -> healthy run, useful for proving the check ran.
#
# A Wazuh decoder matching `wasp_integrity` and alerting on `result=FAIL` is
# the whole integration. Nothing here needs an agent-side script.
do_verify() {
  _strict=0; _json=0
  for _a in "$@"; do
    case "$_a" in
      --strict) _strict=1 ;;
      --json)   _json=1 ;;
    esac
  done

  _findings=0
  echo ""
  echo "File integrity — core and plugins vs WordPress.org checksums"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

  # ── Core ──────────────────────────────────────────────────────────────────
  _core_rc=0
  _core_out=$(_wp core verify-checksums 2>&1) || _core_rc=$?
  if printf '%s' "$_core_out" | grep -q "Success:"; then
    echo "  [PASS] WordPress core matches published checksums"
  else
    echo "  [FAIL] WordPress core does NOT match published checksums"
    printf '%s\n' "$_core_out" | grep -iE "doesn't verify|warning" | head -20 | sed 's/^/         /'
    echo "         A modified core file is either a bad update or a backdoor."
    echo "         Compare before assuming the worst:  doas wp-malware-scan.sh core"
    _findings=$((_findings+1))
    _integrity crit "result=FAIL component=core reason=checksum_mismatch"
  fi

  # ── Plugins ───────────────────────────────────────────────────────────────
  _pl_rc=0
  _pl_args="--all"
  [ "$_strict" = 1 ] && _pl_args="--all --strict"
  # shellcheck disable=SC2086
  _pl_out=$(_wp plugin verify-checksums $_pl_args 2>&1) || _pl_rc=$?

  # WP-CLI's last line has three shapes. Until 10.77 only the first was known, so
  # a site with one changed plugin was read as "0 of 0" and passed:
  #   Success: Verified 2 of 3 plugins (1 skipped).
  #   Error: Only verified 9 of 22 plugins (1 failed, 12 skipped).
  #   Error: No plugins verified (2 failed, 1 skipped).
  _sumup=$(printf '%s\n' "$_pl_out" | grep -iE '^(Success|Error): .*verified' | tail -1)
  _ver=$(printf '%s' "$_sumup" | sed -n 's/.*[Vv]erified \([0-9]*\) of \([0-9]*\) plugin.*/\1/p')
  _tot=$(printf '%s' "$_sumup" | sed -n 's/.*[Vv]erified \([0-9]*\) of \([0-9]*\) plugin.*/\2/p')
  _skip=$(printf '%s' "$_sumup" | sed -n 's/.*[( ]\([0-9][0-9]*\) skipped.*/\1/p')
  _failed=$(printf '%s' "$_sumup" | sed -n 's/.*(\([0-9][0-9]*\) failed.*/\1/p')
  : "${_ver:=0}" ; : "${_tot:=0}" ; : "${_skip:=0}" ; : "${_failed:=0}"
  [ "$_tot" -gt 0 ] || _tot=$((_ver + _skip + _failed))

  _mismatch=$(printf '%s' "$_pl_out" | grep -icE "$_SUM_BAD" || true)

  # Hello Dolly, the sample that comes with WordPress: WordPress.org changed two
  # links in it from http to https and kept the version, so every older copy "does
  # not match". If that is all that differs from the copy in the pinned image, it
  # is not a changed plugin.
  _hello=$(printf '%s\n' "$_pl_out" | grep -iE "$_SUM_BAD" | awk '$1 == "hello" && $2 == "hello.php"' | wc -l | tr -d ' ')
  if [ "$_hello" = 1 ] && [ -f "${WP_HTML_DIR}/wp-content/plugins/hello.php" ]; then
    _h1=$(sed 's|http://|https://|g' "${WP_HTML_DIR}/wp-content/plugins/hello.php" | sha256sum)
    _h2=$(podman exec wordpress cat /usr/src/wordpress/wp-content/plugins/hello.php 2>/dev/null | sed 's|http://|https://|g' | sha256sum)
    if [ "$_h1" = "$_h2" ]; then
      echo "  [INFO] hello.php (Hello Dolly) is an older copy: only two links differ. Not a finding."
      echo "         Not used? Delete it in wp-admin, Plugins."
      _mismatch=$((_mismatch - 1)); [ "$_failed" -gt 0 ] && _failed=$((_failed - 1)); _ver=$((_ver + 1))
      _pl_out=$(printf '%s\n' "$_pl_out" | awk '!($1 == "hello" && $2 == "hello.php")')
    fi
  fi

  # ARITHMETIC, not phrasing. total - verified - skipped is the number of
  # plugins that were checked and FAILED. This does not depend on wp-cli's
  # wording, which can change between releases and has; grepping for
  # "doesn't verify" is a good hint but a bad primary test. If the numbers say
  # something failed, treat it as failed even when no message matched.
  _unaccounted=0
  if [ "${_tot:-0}" -gt 0 ]; then
    _unaccounted=$(( _tot - _ver - _skip ))
    [ "$_unaccounted" -lt 0 ] && _unaccounted=0
  fi
  if [ "$_unaccounted" -gt 0 ] && [ "${_mismatch:-0}" -eq 0 ]; then
    echo "  [FAIL] ${_unaccounted} plugin(s) neither verified nor skipped."
    echo "         wp-cli printed no matching message, but the counts do not"
    echo "         add up: ${_ver} verified + ${_skip} skipped is less than"
    echo "         ${_tot} total. Treating that as a failure rather than"
    echo "         assuming the silence is benign."
    _findings=$((_findings+1))
    _integrity crit "result=FAIL component=plugins reason=unaccounted count=${_unaccounted} total=${_tot}"
  fi

  if [ "${_mismatch:-0}" -eq 0 ] && [ "$_pl_rc" != 0 ] && [ "$_ver" = 0 ] && [ "$_skip" = 0 ]; then
    # No numbers at all: WordPress.org was not reached. "0 of 0 match" is no pass.
    echo "  [????] The plugins could NOT be checked:"
    printf '%s\n' "$_pl_out" | tail -3 | sed 's/^/         /'
    _findings=$((_findings+1))
    _integrity notice "result=UNKNOWN component=plugins reason=not_checked"
  elif [ "${_mismatch:-0}" -gt 0 ]; then
    echo "  [FAIL] ${_mismatch} plugin file(s) do NOT match published checksums"
    printf '%s\n' "$_pl_out" | grep -iE "$_SUM_BAD" | head -20 | sed 's/^/         /'
    _findings=$((_findings+1))
    _integrity crit "result=FAIL component=plugins reason=checksum_mismatch files=${_mismatch}"
  else
    echo "  [PASS] ${_ver} of ${_tot} plugin(s) match published checksums"
  fi

  if [ "${_skip:-0}" -gt 0 ]; then
    echo "  [SKIP] ${_skip} plugin(s) have no published checksum to compare against."
    echo "         Expected for commercial or bespoke plugins -- WordPress.org"
    echo "         only publishes checksums for what it distributes. NOT a"
    echo "         failure, but those files are outside this control:"
    printf '%s\n' "$_pl_out" | grep -iE "skipp|no checksum|not found" | head -10 | sed 's/^/           /'
    _integrity notice "result=SKIP component=plugins reason=no_published_checksum count=${_skip}"
  fi

  # Recorded for wasp-hive-report.sh: when this last ran and what it found.
  mkdir -p "$VULN_CACHE" 2>/dev/null || true
  {
    printf 'at=%s\n' "$(date +%s)"
    [ "$_findings" -gt 0 ] && printf 'result=fail\n' || printf 'result=pass\n'
    printf 'modified=%s\nskipped=%s\nverified=%s\ntotal=%s\n' "${_mismatch:-0}" "${_skip:-0}" "${_ver:-0}" "${_tot:-0}"
  } > "$VULN_CACHE/.last-verify" 2>/dev/null || true
  echo ""
  if [ "$_findings" -gt 0 ]; then
    echo "  RESULT: ${_findings} integrity finding(s). This is worth acting on."
    echo "    doas wp-malware-scan.sh full"
    echo "    doas wp-forensics.sh timeline"
    return 1
  fi
  echo "  RESULT: no modified files detected."
  [ "${_skip:-0}" -gt 0 ] && echo "  (with ${_skip} plugin(s) unverifiable — see SKIP above)"
  _integrity info "result=PASS component=all core=ok plugins_verified=${_ver} plugins_total=${_tot} plugins_skipped=${_skip}"
  return 0
}

# ── Install a theme or plugin from a LOCAL zip ───────────────────────────────
# For commercial products -- Divi, Elementor Pro, a client's bespoke plugin --
# that are not in the WordPress.org directory and never will be.
#
# WHY THIS IS SEPARATE FROM `install`, AND WHY IT DOES NOT TAKE A URL
#
# `install <slug>` deliberately refuses URLs and ZIPs: its whole guarantee is
# that the code came from the official directory over TLS and nowhere else.
# Weakening that to accept an arbitrary URL would turn one auditable path into
# "download and run anything", which is the supply-chain shape this platform
# refuses everywhere else.
#
# So this takes a LOCAL FILE that the operator deliberately placed on the VM.
# The trust decision is made off-box, by a human, at scp time -- not by this
# script at runtime. It records a SHA-256 either way, so what was installed can
# be compared later against what the vendor shipped.
#
# WHY THE ZIP SHOULD NOT LIVE IN YOUR GIT REPOSITORY
#
# Tempting, and wrong for four reasons. It freezes the theme at one version
# while the vendor keeps shipping security fixes. It puts ~30 MB in git history
# forever. It does not save the licensing step, since each site still needs its
# own vendor API key to activate and receive updates. And the GPL covers the
# code, not the trademark -- redistributing a commercial product under your own
# name is a poor look for an MSP even where it is lawful. Keep the zip in your
# own asset store, scp it per install, and let the vendor's updater take over
# once the licence is activated.
do_install_file() {
  _zip=""; _activate=0; _want_sha=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --activate) _activate=1 ;;
      --sha256)   _want_sha="${2:-}"; shift ;;
      http*://*)
        echo "✗  Refusing a URL. Download it yourself, check it, copy it here:" >&2
        echo "     scp theme.zip admin@<vm>:/var/lib/wasp-import/incoming/" >&2
        echo "   Then:  doas wp-plugins.sh install-file /var/lib/wasp-import/incoming/theme.zip" >&2
        return 1 ;;
      -*) : ;;
      *) [ -z "$_zip" ] && _zip="$1" ;;
    esac
    shift
  done
  [ -n "$_zip" ] || { echo "Usage: wp-plugins.sh install-file <file.zip> [--activate] [--sha256 <hash>]" >&2; return 1; }
  # Case is the usual reason, and the plain error does not say so. An
  # operator transferred Divi.zip and then asked for divi.zip; both the
  # transfer and this command reported "No such file", which reads as the
  # transfer having failed rather than the name being wrong.
  #
  # BUG FIX: this hint block sat BELOW the existence check and read `$_f` --
  # a stale global left behind by the Wordfence feed cache function. Both
  # faults pointed the same way: it only ran when the file DID exist (when
  # there is nothing to hint at), and it listed the vulnerability cache
  # directory rather than the operator's. The hint could never once fire
  # where it was written to fire. It belongs inside the failing branch, and
  # it must read the path the operator actually gave.
  if [ ! -f "$_zip" ]; then
    echo "✗  No such file: ${_zip}" >&2
    _dir=$(dirname "$_zip"); _base=$(basename "$_zip")
    if [ -d "$_dir" ]; then
      _near=$(ls -1 "$_dir" 2>/dev/null | grep -iFx "$_base" | head -1)
      if [ -n "$_near" ]; then
        echo "   Did you mean:  ${_dir}/${_near}" >&2
        echo "   Filenames are case-sensitive." >&2
      else
        _any=$(ls -1 "$_dir" 2>/dev/null | head -5)
        if [ -n "$_any" ]; then
          echo "   That directory contains:" >&2
          printf '%s\n' "$_any" | sed 's/^/     /' >&2
        else
          echo "   ${_dir} is empty — did the transfer complete?" >&2
          echo "   Transfers need:  scp -O <file> admin@vm:.../incoming/" >&2
          echo "   (-O is required: no SFTP subsystem. rsync is NOT installed" >&2
          echo "    unless the off-site method is rsync — add it with apk if wanted.)" >&2
        fi
      fi
    else
      echo "   ${_dir} does not exist." >&2
    fi
    return 1
  fi
  case "$_zip" in *.zip) : ;; *) echo "✗  Not a .zip: ${_zip}" >&2; return 1 ;; esac
  # The path becomes part of a `-v host:container:ro` argument that is expanded
  # UNQUOTED (podman needs the flag and value as separate words). A filename
  # containing a space or a semicolon would therefore word-split into garbage
  # arguments -- not a shell injection, since nothing re-evaluates the value,
  # but a broken mount and a baffling error at the worst moment. Constrain the
  # charset instead of trying to quote around it.
  case "$_zip" in
    *[!A-Za-z0-9._/-]*)
      echo "✗  Refusing that path: it contains characters that would break the" >&2
      echo "   container mount argument (spaces, quotes, semicolons and the" >&2
      echo "   like). Rename it to letters, digits, dot, dash, underscore:" >&2
      echo "     mv \"${_zip}\" ./divi.zip" >&2
      return 1 ;;
  esac

  # Integrity. If the operator supplied a hash, it must match -- that is the
  # only point at which a corrupted or swapped download gets caught.
  _got_sha=$(sha256sum "$_zip" 2>/dev/null | awk '{print $1}')
  if [ -n "$_want_sha" ]; then
    if [ "$_got_sha" != "$_want_sha" ]; then
      echo "✗  SHA-256 MISMATCH — refusing to install." >&2
      echo "     expected: ${_want_sha}" >&2
      echo "     actual  : ${_got_sha}" >&2
      return 1
    fi
    echo "  ✔  SHA-256 verified"
  else
    echo "  ℹ  No --sha256 given. Recording what was installed:"
    echo "       ${_got_sha}"
    echo "     Pass it next time so a swapped file is caught."
  fi

  # wp-cli needs the file inside its container -- but NOT inside the web root.
  #
  # An earlier version copied it to wp-content/upgrade/, which is served by
  # Apache. Only wp-content/uploads is protected here, and the .zip extension
  # is blocked by the 8G ruleset -- which is a TOGGLE (`wp-hardening.sh disable
  # 8g`). So on a VM with 8G off, a commercial theme or a client's bespoke
  # plugin was downloadable by anyone who guessed the filename during the
  # install window. Small window, real disclosure, and the kind of thing a
  # security review finds immediately.
  #
  # Mounting the file read-only at /tmp inside the wp-cli container removes the
  # web root from the path entirely. Nothing is ever written under the docroot.
  _base=$(basename "$_zip")
  _abs=$(cd "$(dirname "$_zip")" 2>/dev/null && pwd)/"$_base"
  [ -f "$_abs" ] || { echo "✗  Could not resolve ${_zip}" >&2; return 1; }
  WPCLI_MOUNT="-v ${_abs}:/tmp/${_base}:ro"
  export WPCLI_MOUNT

  # BUG FIX: the wp-cli container runs as --user 33:33. A zip fetched with
  # curl or scp is commonly mode 600 and owned by root, so the mount
  # succeeded and uid 33 then could not read it. WordPress reported:
  #
  #   PCLZIP_ERR_READ_OPEN_FAIL (-2) : Unable to read archive
  #
  # which names neither permissions nor the container user, and sent an
  # operator looking at the download instead of the file mode. Make it
  # readable, and say so rather than doing it silently.
  if [ ! -r "$_zip" ] || [ "$(stat -c %a "$_zip" 2>/dev/null | tail -c 2)" = "0" ]; then
    chmod o+r "$_zip" 2>/dev/null \
      && echo "  ℹ  Made ${_base} world-readable — the wp-cli container runs as uid 33." \
      || { echo "✗  ${_zip} is not readable by uid 33 and chmod failed." >&2
           echo "   The container would report PCLZIP_ERR_READ_OPEN_FAIL." >&2
           echo "   Fix with:  chmod 644 ${_zip}" >&2
           unset WPCLI_MOUNT; return 1; }
  fi

  # Theme or plugin? A theme zip has style.css at the top of its directory.
  _kind=plugin
  if command -v unzip >/dev/null 2>&1; then
    unzip -l "$_zip" 2>/dev/null | grep -qE '^[^/]*[[:space:]]+[^ ]+/style\.css$' && _kind=theme
  fi
  echo "  → Installing as a ${_kind} from ${_base}…"

  # Snapshot what exists BEFORE, so the activation step can identify what
  # arrived rather than guessing a slug from the file name. See the long
  # note at the activation block for why guessing failed.
  _pre_list=$(_wp "$_kind" list --field=name 2>/dev/null)

  _rc=0
  _out=$(_wp "$_kind" install "/tmp/${_base}" --force 2>&1) || _rc=$?
  printf '%s\n' "$_out" | sed 's/^/  /'
  unset WPCLI_MOUNT

  _post_list=$(_wp "$_kind" list --field=name 2>/dev/null)

  if [ "$_rc" -ne 0 ]; then
    echo "✗  Install failed." >&2
    echo "   If wp-admin uploads are blocked this does NOT affect wp-cli, so the" >&2
    echo "   cause is elsewhere — check the output above." >&2
    return 1
  fi
  echo "  ✔  Installed ${_base} as a ${_kind}"
  # A paid one has no published copy. The zip it came from is the best there is,
  # and this is the moment it is at hand (10.74).
  # Not unzip -Z1: BusyBox has no -Z, and on a VM without Info-ZIP the list was
  # silently not kept (10.77).
  _zd=$(unzip -l "$_zip" 2>/dev/null | awk '$1 ~ /^[0-9]+$/ && $4 ~ /\// { split($4, p, "/"); if (p[1] != "__MACOSX") { print p[1]; exit } }')
  if [ -n "$_zd" ] && [ -x "${WASP_KNOWN_TOOL:-/usr/local/bin/wasp-known-good.sh}" ]; then
    "${WASP_KNOWN_TOOL:-/usr/local/bin/wasp-known-good.sh}" installed "${_kind}s/${_zd}" "$_zip" 2>/dev/null || true
  fi
  echo ""
  echo "  To UPDATE this later, run install-file again with the newer zip."
  echo "  DISALLOW_FILE_MODS removes the update UI as well as the install UI,"
  echo "  so wp-admin will show no update section even when the licence is"
  echo "  valid and the vendor is reachable. That is the control working, and"
  echo "  it is easily misread as an egress fault."

  # A locally-supplied zip gets the same post-install verification, and it will
  # almost always report "no published checksums" -- which is the correct and
  # useful answer. Commercial themes are not distributed by WordPress.org, so
  # nothing here can attest to them. Saying that explicitly at install time is
  # what stops an operator assuming this path carries the same guarantee as a
  # slug install. The SHA-256 recorded above is the only integrity evidence
  # these files have, which is why it is worth passing --sha256.
  if [ "$_kind" = "plugin" ]; then
    # By the folder in the zip: the file's own name is no plugin (10.77).
    case "$([ -n "$_zd" ] && _plugin_sum "$_zd" || echo none)" in
      mismatch)
        echo "  ✗  WordPress.org publishes a plugin called ${_zd}, and this is not the same." >&2
        echo "     Not activated. A paid plugin under the same name is possible: ask its" >&2
        echo "     vendor. A changed copy of the free one is, too: remove it, and install" >&2
        echo "       doas wp-plugins.sh install ${_zd}" >&2
        _integrity crit "result=FAIL component=plugin_install plugin=${_zd} reason=zip_differs_from_wordpress_org"
        return 1 ;;
      verified) echo "  ✔  The same files as WordPress.org publishes" ;;
      *) echo "  ℹ  No published checksums (expected for a commercial or bespoke"
         echo "     plugin). What there is: the SHA-256 above, and the zip's own list." ;;
    esac
  fi

  if [ "$_activate" = 1 ]; then
    # BUG FIX (three faults, stacked so a guaranteed failure reported
    # success — observed twice in a row on a live VM, 2026-10-18):
    #
    #  1. The slug came from the ZIP FILENAME. wp-cli prints no quoted slug,
    #     so the sed matched nothing and it fell back to "${_base%.zip}".
    #     A plugin's directory name has no reliable relationship to its file
    #     name: elementorpro432.zip installs as "elementor-pro", and
    #     hello-elementor.zip registers as "hello". Both activations ran
    #     against names that do not exist.
    #  2. `|| true` discarded the resulting error.
    #  3. The check asked whether ANYTHING was active, not whether THIS was.
    #     For a theme that is always true (one theme is always active); for
    #     a plugin it was true because another plugin already was.
    #
    # So "✔ Activated (verified)" could not come out false. Both plugins
    # were inactive while the tool reported them verified.
    #
    # Ask wp-cli what actually appeared instead of guessing. The pre/post
    # diff is authoritative regardless of naming convention.
    _slug=$(printf '%s\n' "$_post_list" | while IFS= read -r _n; do
              [ -n "$_n" ] || continue
              printf '%s\n' "$_pre_list" | grep -qxF "$_n" || { printf '%s' "$_n"; break; }
            done)
    # Re-installing something already present yields no new entry. Fall back
    # to the zip's own top-level directory, which IS the slug by WordPress
    # convention — still never the file name.
    if [ -z "$_slug" ] && command -v unzip >/dev/null 2>&1; then
      _slug=$(unzip -l "$_zip" 2>/dev/null \
              | awk '$NF ~ /\/$/ { n = split($NF, p, "/"); if (n == 2) { print p[1]; exit } }')
    fi
    if [ -z "$_slug" ]; then
      echo "  ⚠  Could not determine the ${_kind} slug — activate from wp-admin." >&2
    else
      _act_rc=0
      _act_out=$(_wp "$_kind" activate "$_slug" 2>&1) || _act_rc=$?
      # Verify THIS slug, not "anything".
      if _wp "$_kind" list --status=active --field=name 2>/dev/null | grep -qxF "$_slug"; then
        echo "  ✔  Activated and verified active: ${_slug}"
      else
        echo "  ✗  ${_slug} is NOT active after the attempt (rc=${_act_rc})." >&2
        printf '%s\n' "$_act_out" | sed 's/^/     /' >&2
        echo "     Activate it from wp-admin, or:  wp-plugins.sh list" >&2
      fi
    fi
  fi

  mkdir -p /etc/wp-install 2>/dev/null || true
  printf '%s\t%s\t%s\tsha256=%s\tactivate=%s\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$_kind" "$_base" "$_got_sha" "$_activate" \
    >> /etc/wp-install/installed-plugins.log 2>/dev/null || true

  echo ""
  echo "  Licence + updates: enter the vendor API key in wp-admin so the theme"
  echo "  receives security fixes. Without it, it is frozen at this version."
  echo "  Its licence domain must also be reachable through the egress proxy:"
  echo "    doas wasp-egress.sh allow .elegantthemes.com --permanent   # Divi, for example"
}

# ── Install a plugin from the WordPress.org directory ────────────────────────
# WASP does not bundle a plugin store, and for good reason: fetching arbitrary
# code at runtime is the thing this project spends most of its effort avoiding.
# But a small, named, well-known set of plugins (2FA above all) is worth
# supporting through one auditable path rather than having operators paste
# `wp plugin install` by hand with no verification.
#
# This installs by slug from WordPress.org over the already-allowlisted
# .wordpress.org egress path, records what it did, and REFUSES an arbitrary
# URL or ZIP -- only directory slugs, so the source is always the official
# WordPress.org directory and never a random download.
#
# CORRECTION (external evaluation, and it was right): an earlier version of
# this comment called that directory "signed". IT IS NOT. WordPress.org serves
# plugin packages over HTTPS, which authenticates the SERVER, but the packages
# themselves carry no cryptographic signature that this VM verifies. The
# guarantee here is "official source over TLS, never an arbitrary URL" -- which
# is worth having and is NOT the same as a signed artifact. Overstating a
# control is worse than not having it, because it stops anyone looking for the
# real one. See TODO for `wp plugin verify-checksums`, which is the closest
# available integrity check and is not yet wired in. Activation is the
# caller's choice, because a plugin that activates before its settings exist
# can lock a login.
# What WordPress.org says about a plugin's files: verified, mismatch, none (it
# publishes no list for this version) or error (it could not be asked). Until
# 10.77 an error counted as verified, and so did a mismatch: wp-cli's words are
# "Checksum does not match", and the code looked for "does not verify".
_plugin_sum() {
  _sr=0; _so=$(_wp plugin verify-checksums "$1" 2>&1) || _sr=$?
  if printf '%s' "$_so" | grep -qiE "$_SUM_BAD"; then
    printf '%s\n' "$_so" | head -8 | sed 's/^/       /' >&2; echo mismatch
  elif printf '%s' "$_so" | grep -qiE "no checksum|could not retrieve|skipp"; then echo none
  elif [ "$_sr" = 0 ]; then echo verified
  else printf '%s\n' "$_so" | tail -3 | sed 's/^/       /' >&2; echo error; fi
}

do_install() {
  _slug=""; _activate=0; _unverified=0; _checked=""
  for _a in "$@"; do
    case "$_a" in
      --activate) _activate=1 ;;
      --unverified) _unverified=1 ;;
      http*://*|*.zip)
        echo "✗  Refusing a URL or ZIP. Only WordPress.org directory slugs are" >&2
        echo "   allowed, so the source is always the official directory:" >&2
        echo "     wp-plugins.sh install two-factor" >&2
        exit 1 ;;
      -*) : ;;
      *) [ -z "$_slug" ] && _slug="$_a" ;;
    esac
  done
  [ -n "$_slug" ] || { echo "Usage: wp-plugins.sh install <slug> [--activate]" >&2; exit 1; }
  # Slug hygiene: WordPress.org slugs are lowercase, digits and hyphens only.
  case "$_slug" in
    *[!a-z0-9-]*) echo "✗  '${_slug}' is not a valid plugin slug" >&2; exit 1 ;;
  esac

  echo "── Installing ${_slug} from WordPress.org ──"
  # A REACHABILITY probe first. `plugin is-installed` returning non-zero means
  # "not installed" -- but it means exactly the same thing when wp-cli cannot
  # see WordPress at all, and on a real install that ambiguity produced a
  # cheerful "installed and activated" against a site wp-cli had never found.
  # Prove the tool works before trusting anything it says about a plugin.
  # Distinguish the two failure modes that look identical from here. "Site not
  # installed" means finish the setup wizard; "cannot reach" means a container
  # or network problem. Telling an operator to check egress when the real
  # answer is "you have not run the setup wizard yet" wastes an afternoon.
  _probe=""
  if ! _probe=$(_wp core version 2>&1) || [ -z "$_probe" ]; then
    case "$_probe" in
      *"not installed"*|*"core install"*)
        echo "ℹ  WordPress core setup has not been completed yet." >&2
        echo "   Finish the setup wizard in a browser first, then re-run:" >&2
        echo "     wp-plugins.sh install ${_slug} --activate" >&2
        return 1 ;;
    esac
    echo "✗  wp-cli cannot reach the WordPress install." >&2
    printf '%s\n' "$_probe" | sed 's/^/     /' >&2
    echo "   Nothing was installed. Check the container is running and healthy:" >&2
    echo "     doas podman ps --filter name=wordpress ; wp-plugins.sh doctor" >&2
    return 1
  fi
  if _wp plugin is-installed "$_slug" >/dev/null 2>&1; then
    echo "  ℹ  Already installed."
  else
    # Capture, then judge, then print. `if _wp … | sed` would test SED's exit
    # status -- always 0 -- so a failed install reported success. That is
    # exactly what happened on a real VM: wp-cli died with "plugin: not found"
    # and the line above it still said "✔ Installed two-factor".
    # `|| _inst_rc=$?` -- an unguarded `_x=$(cmd); _rc=$?` dies at the
    # assignment under set -e before the rc is ever read.
    _inst_rc=0
    _inst_out=$(_wp plugin install "$_slug" 2>&1) || _inst_rc=$?
    printf '%s\n' "$_inst_out" | sed 's/^/  /'
    if [ "$_inst_rc" -eq 0 ]; then
      echo "  ✔  Installed ${_slug}"

      # ── Verify what actually landed, now, not next Monday ────────────────
      # `wp-plugins.sh verify` already existed and ran weekly. Between an
      # install and that run there was a window in which a tampered download
      # sat unchecked -- and an install is precisely the moment something
      # arrived over the network from outside this VM.
      #
      # Raised by an external evaluation. Checking here costs one wp-cli call
      # and closes the window entirely.
      #
      # 10.77: a mismatch is moved out of the site. PHP in a plugin's folder can
      # be asked for by its address whether the plugin is active or not, so
      # "installed, do not activate it" was no protection.
      _checked=$(_plugin_sum "$_slug")
      if [ "$_checked" = mismatch ]; then
        _q="${WASP_QUARANTINE:-/var/lib/wp-quarantine}/plugin-${_slug}-$(date -u +%Y%m%dT%H%M%SZ)"
        echo "✗  ${_slug} does NOT match the checksums WordPress.org publishes for it." >&2
        if mkdir -p "$_q" && chmod 700 "$_q" && mv "${WP_PLUGIN_DIR:-/home/wpuser/wp/html/wp-content/plugins}/${_slug}" "$_q/"; then
          echo "   A damaged download, or a changed one. It is out of the site, in:" >&2
          echo "     ${_q}" >&2
          echo "   Try again; if it happens twice, do not install it." >&2
        else
          echo "   It could NOT be moved out of the site. Remove it now:" >&2
          echo "     doas rm -rf /home/wpuser/wp/html/wp-content/plugins/${_slug}" >&2
        fi
        _integrity crit "result=FAIL component=plugin_install plugin=${_slug} reason=checksum_mismatch_on_install"
        return 1
      fi
    else
      echo "✗  Install failed. If egress filtering is on, confirm .wordpress.org" >&2
      echo "   is reachable: wasp-egress status" >&2
      exit 1
    fi
  fi

  # A plugin that was already there is checked too, before it is switched on.
  [ -n "${_checked:-}" ] || _checked=$(_plugin_sum "$_slug")
  case "$_checked" in
    verified)
      echo "  ✔  Checksums verified against WordPress.org"
      _integrity info "result=PASS component=plugin_install plugin=${_slug}" ;;
    mismatch)
      echo "✗  ${_slug} does NOT match what WordPress.org publishes. Not activated." >&2
      echo "     doas wp-plugins.sh verify" >&2
      _integrity crit "result=FAIL component=plugin_install plugin=${_slug} reason=checksum_mismatch"
      return 1 ;;
    *)
      [ "$_checked" = none ] && echo "  ⚠  WordPress.org publishes no checksums for this version of ${_slug}." \
                             || echo "  ⚠  The checksums of ${_slug} could not be fetched, so it is NOT verified."
      _integrity notice "result=UNKNOWN component=plugin_install plugin=${_slug} reason=${_checked}"
      if [ "$_activate" = 1 ] && [ "$_unverified" = 0 ]; then
        echo "     Not activated. Run this again later, or if you accept it as it is:" >&2
        echo "       doas wp-plugins.sh install ${_slug} --activate --unverified" >&2
        return 3
      fi ;;
  esac

  if [ "$_activate" = 1 ]; then
    # The verification below is a reading of state, not a trust of exit
    # status -- "Installed and activated" was once printed on a VM where
    # neither had happened. Keep wp-cli's output too: discarding it meant an
    # operator whose activation failed got the verdict with none of the
    # reason, and had to re-run the call by hand to see it.
    _act_rc=0
    _act_out=$(_wp plugin activate "$_slug" 2>&1) || _act_rc=$?
    if _wp plugin is-active "$_slug" >/dev/null 2>&1; then
      echo "  ✔  Activated and verified active: ${_slug}"
    else
      echo "  ⚠  ${_slug} is NOT active after the activate call (rc=${_act_rc})." >&2
      printf '%s\n' "$_act_out" | sed 's/^/     /' >&2
      echo "     Activate from wp-admin, or retry:" >&2
      echo "       wp-plugins.sh install ${_slug} --activate" >&2
      return 1   # was 0: the two-factor setup then recorded it as done (10.77)
    fi
  else
    echo "  ℹ  Not activated. Activate when ready:  wp-plugins.sh ... (or in wp-admin)"
  fi

  # Record it so status/reporting can see what was added out of band.
  mkdir -p /etc/wp-install 2>/dev/null || true
  printf '%s\t%s\tactivate=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$_slug" "$_activate" \
    >> /etc/wp-install/installed-plugins.log 2>/dev/null || true
}

# ── Automated remediation: modified plugins and planted accounts ─────────────
# Called by `wp-malware-scan.sh remediate` (the live site) and by
# `wp-import.sh apply` (straight after an import). Kept here because this is
# the tool that owns the wp-cli container and its egress settings.
QUARANTINE="${QUARANTINE:-/var/lib/wp-quarantine}"

# Every plugin whose files do not match what wordpress.org published for its
# installed version: a changed file, or one that was added. One slug per line.
# Commercial and bespoke plugins have no published checksums and never appear
# here; they are skipped by wp-cli, not passed.
# Plugins found identical to wordpress.org's own download although its
# checksum list disagrees (10.55): slug, version and a hash of every file.
# Read by _modified_plugins, so the same plugin is not "modified" every day.
KNOWN_GOOD="${KNOWN_GOOD:-/var/lib/wp-malware-scan/plugins-known-good.tsv}"

_tree_hash() {   # dir -> one hash over every file's path and content
  ( cd "$1" 2>/dev/null && find . -type f -exec sha256sum {} + 2>/dev/null | LC_ALL=C sort | sha256sum | cut -c1-64 )
}

_plugin_known_good() {   # slug: 0 if its files are exactly the ones recorded as wordpress.org's
  [ -r "$KNOWN_GOOD" ] && [ -d "${WP_HTML_DIR}/wp-content/plugins/$1" ] || return 1
  _kh=$(awk -F '\t' -v s="$1" '$1==s {h=$3} END {print h}' "$KNOWN_GOOD")
  [ -n "$_kh" ] && [ "$_kh" = "$(_tree_hash "${WP_HTML_DIR}/wp-content/plugins/$1")" ]
}

_plugin_record_good() {   # slug version
  mkdir -p "$(dirname "$KNOWN_GOOD")" 2>/dev/null || true
  { grep -v "^$1	" "$KNOWN_GOOD" 2>/dev/null
    printf '%s\t%s\t%s\n' "$1" "$2" "$(_tree_hash "${WP_HTML_DIR}/wp-content/plugins/$1")"
  } > "${KNOWN_GOOD}.new" && mv -f "${KNOWN_GOOD}.new" "$KNOWN_GOOD"
}

# Hello Dolly is a single file that WordPress itself ships, and the copy in
# WordPress differs from the one on wordpress.org's plugin directory (the
# header lines), so wordpress.org's checksum never matches a site that kept
# WordPress's. It is checked against the copy in the pinned WordPress image
# instead, with comments and whitespace removed (php -w): the same code is the
# same plugin (10.55; flagged on a real import).
_hello_is_core() {
  podman exec wordpress sh -c '
    a=$(php -w /usr/src/wordpress/wp-content/plugins/hello.php 2>/dev/null) || exit 1
    b=$(php -w /var/www/html/wp-content/plugins/hello.php 2>/dev/null) || exit 1
    [ -n "$a" ] && [ "$a" = "$b" ]' >/dev/null 2>&1
}

_modified_plugins() {
  _wp plugin verify-checksums --all --format=csv --skip-plugins --skip-themes 2>/dev/null \
    | awk -F, 'NR>1 && $1!="" && $1!="plugin_name" {print $1}' | tr -d '"\r' | sort -u \
    | while IFS= read -r _ms; do
        case "$_ms" in ''|*[!A-Za-z0-9._-]*) printf '%s\n' "$_ms"; continue ;; esac
        [ "$_ms" = hello ] && [ ! -d "${WP_HTML_DIR}/wp-content/plugins/hello" ] && _hello_is_core && continue
        _plugin_known_good "$_ms" && continue
        printf '%s\n' "$_ms"
      done
}

# Reinstall each modified wordpress.org plugin at the version it claims to be,
# from wordpress.org. The modified copy is MOVED to quarantine first -- not
# overwritten -- so an added backdoor file cannot survive the reinstall, and so
# the evidence is kept. If the clean copy cannot be fetched, the original goes
# back: a broken site is not a cleaner one, and the finding still stands.
#   repair-modified --plan          list what would be repaired, change nothing
#   repair-modified --yes [slug…]   repair (all modified, or the slugs given)
do_repair_modified() {
  _plan=0; _yes=0; _only=""
  for _a in "$@"; do
    case "$_a" in
      --plan) _plan=1 ;;
      --yes)  _yes=1 ;;
      -*)     echo "Usage: wp-plugins.sh repair-modified --plan | --yes [slug…]" >&2; return 2 ;;
      *)      _only="${_only} ${_a}" ;;
    esac
  done
  [ "$_plan" = 1 ] || [ "$_yes" = 1 ] || {
    echo "Usage: wp-plugins.sh repair-modified --plan | --yes [slug…]" >&2; return 2; }

  _mods=$(_modified_plugins)
  if [ -n "$_only" ]; then
    _sel=""
    for _s in $_only; do printf '%s\n' "$_mods" | grep -qxF "$_s" && _sel="${_sel}${_s}
"; done
    _mods=$(printf '%s' "$_sel" | grep . || true)
  fi
  if [ -z "$_mods" ]; then
    echo "  ✔ No wordpress.org plugin differs from its published copy."
    return 0
  fi
  _vers=$(_wp plugin list --fields=name,version --format=csv --skip-plugins --skip-themes 2>/dev/null)
  if [ "$_plan" = 1 ]; then
    printf '%s\n' "$_mods" | while IFS= read -r _s; do
      _v=$(printf '%s\n' "$_vers" | awk -F, -v s="$_s" '$1==s {print $2}' | tr -d '"')
      printf '  REINSTALL  %s %s   (files differ from wordpress.org)\n' "$_s" "${_v:-?}"
    done
    return 0
  fi

  _stamp=$(date -u +%Y%m%d-%H%M%S)
  _qd="${QUARANTINE}/plugins-${_stamp}"
  mkdir -p "$_qd"; chmod 700 "$QUARANTINE" "$_qd" 2>/dev/null || true
  _fail=0
  for _s in $_mods; do
    case "$_s" in ''|*[!A-Za-z0-9._-]*|.*) echo "  ✗ Skipping unexpected slug '${_s}'"; continue ;; esac
    _v=$(printf '%s\n' "$_vers" | awk -F, -v s="$_s" '$1==s {print $2}' | tr -d '"')
    _dir="${WP_HTML_DIR}/wp-content/plugins/${_s}"
    if [ ! -d "$_dir" ]; then
      # Hello Dolly: WordPress's own copy, from the pinned image (10.55).
      if [ "$_s" = hello ] && [ -f "${WP_HTML_DIR}/wp-content/plugins/hello.php" ]; then
        mv "${WP_HTML_DIR}/wp-content/plugins/hello.php" "${_qd}/hello.php" \
          && printf '%s\t%s\tplugin hello (single file)\n' "${_qd}/hello.php" "${WP_HTML_DIR}/wp-content/plugins/hello.php" >> "${QUARANTINE}/manifest.tsv" \
          && podman exec wordpress cat /usr/src/wordpress/wp-content/plugins/hello.php > "${WP_HTML_DIR}/wp-content/plugins/hello.php" 2>/dev/null \
          && [ -s "${WP_HTML_DIR}/wp-content/plugins/hello.php" ] \
          && { echo "  ✔ hello: replaced with WordPress's own copy; the modified one is in ${_qd}/hello.php"; continue; }
        [ -f "${_qd}/hello.php" ] && mv -f "${_qd}/hello.php" "${WP_HTML_DIR}/wp-content/plugins/hello.php"
        echo "  ✗ hello: WordPress's own copy could not be read from the image — the ORIGINAL is back in place"; _fail=$((_fail+1)); continue
      fi
      echo "  ✗ ${_s}: not a plugin directory (single-file plugin) — repair by hand"; _fail=$((_fail+1)); continue
    fi
    case "$_v" in ''|*[!A-Za-z0-9.+_-]*) echo "  ✗ ${_s}: version '${_v}' is not usable — repair by hand"; _fail=$((_fail+1)); continue ;; esac
    mv "$_dir" "${_qd}/${_s}" || { echo "  ✗ ${_s}: could not move it aside"; _fail=$((_fail+1)); continue; }
    printf '%s\t%s\tplugin %s %s\n' "${_qd}/${_s}" "$_dir" "$_s" "$_v" >> "${QUARANTINE}/manifest.tsv"
    # The fresh copy is checked too. wordpress.org's checksum list sometimes
    # omits files that are in its own download (Elementor 4.4.2 on a real
    # import), so "File was added" alone does not reject it (10.55): it came
    # from wordpress.org over HTTPS a moment ago. A file whose checksum does
    # NOT match does. And if the fresh copy is identical to the one that was
    # flagged, the flag was the list's fault: that is said, and remembered.
    _fresh=0; _vfy=""
    if _wp plugin install "$_s" --version="$_v" --skip-plugins --skip-themes >/dev/null 2>&1 && [ -d "$_dir" ]; then
      _vfy=$(_wp plugin verify-checksums "$_s" --format=csv --skip-plugins --skip-themes 2>/dev/null | tr -d '"\r')
      if ! printf '%s\n' "$_vfy" | awk -F, 'NR>1 && $1!="" && $3!="File was added"' | grep -q .; then _fresh=1; fi
    fi
    if [ "$_fresh" = 1 ]; then
      _added=$(printf '%s\n' "$_vfy" | awk -F, 'NR>1 && $3=="File was added"' | grep -c .) || _added=0
      if diff -r "$_dir" "${_qd}/${_s}" >/dev/null 2>&1; then
        echo "  ✔ ${_s} ${_v}: identical to wordpress.org's own download — its checksum list omits ${_added} file(s). Nothing was wrong; remembered."
        rm -rf "${_qd:?}/${_s}"
        sed -i "\#^${_qd}/${_s}	#d" "${QUARANTINE}/manifest.tsv" 2>/dev/null || true
      else
        echo "  ✔ ${_s} ${_v}: reinstalled from wordpress.org; the modified copy is in ${_qd}/${_s}"
        logger -t wasp-remediate "plugin ${_s} ${_v} reinstalled clean; modified copy ${_qd}/${_s}" 2>/dev/null || true
      fi
      [ "$_added" -gt 0 ] && _plugin_record_good "$_s" "$_v"
    else
      rm -rf "$_dir" 2>/dev/null
      mv "${_qd}/${_s}" "$_dir"
      echo "  ✗ ${_s} ${_v}: no clean copy could be installed — the ORIGINAL is back in place."
      echo "      Is ${_v} still on wordpress.org, and is .wordpress.org reachable? (wasp-egress test)"
      _fail=$((_fail+1))
    fi
  done
  chown -R 33:33 "${WP_HTML_DIR}/wp-content/plugins" 2>/dev/null || true
  [ "$_fail" -eq 0 ]
}

# Lock an account without deleting it. Deleting loses the evidence and, unless
# its posts are reassigned, the content; locking keeps both and makes the
# account useless: every role removed, the password replaced with one nobody
# knows, every session ended, and the e-mail address changed to one that cannot
# receive a reset link -- the attacker controls the real one. What it was is
# recorded on the account itself (wasp_locked) and in the quarantine manifest.
#   lock-user <id> [reason]
#   unlock-user <id> <role> <email>
do_lock_user() {
  _id="${1:-}"; _why="${2:-planted-account signals}"
  case "$_id" in ''|*[!0-9]*) echo "Usage: wp-plugins.sh lock-user <user-id> [reason]" >&2; return 2 ;; esac
  _login=$(_wp user get "$_id" --field=user_login --skip-plugins --skip-themes 2>/dev/null) \
    || { echo "  ✗ No user ${_id}" >&2; return 1; }
  _mail=$(_wp user get "$_id" --field=user_email --skip-plugins --skip-themes 2>/dev/null)
  _roles=$(_wp user get "$_id" --field=roles --skip-plugins --skip-themes 2>/dev/null)
  _pw=$(head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 40)
  _rec="$(date -u +%Y-%m-%dT%H:%M:%SZ) roles=${_roles:-none} email=${_mail} reason=${_why}"
  _lok=1
  _wp user meta update "$_id" wasp_locked "$_rec" --skip-plugins --skip-themes >/dev/null 2>&1 || _lok=0
  _wp user remove-role "$_id" --skip-plugins --skip-themes >/dev/null 2>&1 || _lok=0
  _wp user update "$_id" --user_pass="$_pw" --user_email="locked-${_id}@wasp.invalid" \
      --skip-email --skip-plugins --skip-themes >/dev/null 2>&1 || _lok=0
  _wp user session destroy "$_id" --all --skip-plugins --skip-themes >/dev/null 2>&1 || true
  mkdir -p "$QUARANTINE"; chmod 700 "$QUARANTINE" 2>/dev/null || true
  printf 'user:%s\t%s\tlocked %s\n' "$_id" "$_login" "$_rec" >> "${QUARANTINE}/manifest.tsv"
  if [ "$_lok" = 1 ]; then
    echo "  ✔ Locked ${_login} (id ${_id}): no role, unknown password, sessions ended, reset mail goes nowhere"
    echo "      Was: roles=${_roles:-none} email=${_mail}"
    echo "      Delete once reviewed:  wp user delete ${_id} --reassign=<your id>   (via the wp-cli container)"
    echo "      Undo if it is genuine: wp-plugins.sh unlock-user ${_id} <role> <email>"
    logger -t wasp-remediate "locked user ${_id} ${_login}: ${_why}" 2>/dev/null || true
  else
    echo "  ✗ Could not fully lock ${_login} (id ${_id}). Check it by hand: wp-forensics.sh admins"
    return 1
  fi
}

do_unlock_user() {
  _id="${1:-}"; _role="${2:-}"; _mail="${3:-}"
  case "$_id" in ''|*[!0-9]*) echo "Usage: wp-plugins.sh unlock-user <user-id> <role> <email>" >&2; return 2 ;; esac
  [ -n "$_role" ] && [ -n "$_mail" ] || { echo "Usage: wp-plugins.sh unlock-user <user-id> <role> <email>" >&2; return 2; }
  _wp user set-role "$_id" "$_role" --skip-plugins --skip-themes >/dev/null \
    && _wp user update "$_id" --user_email="$_mail" --skip-email --skip-plugins --skip-themes >/dev/null \
    && _wp user meta delete "$_id" wasp_locked --skip-plugins --skip-themes >/dev/null 2>&1
  echo "  ✔ User ${_id} restored as ${_role} <${_mail}>. The password is still unknown:"
  echo "      they reset it from the login page, which now mails ${_mail}."
}

# ── Themes WordPress ships and nobody uses (10.86) ───────────────────────────
# Lists them; with --remove deletes them, after a yes. Kept: the active theme,
# the parent of any theme that is here, and everything WordPress did not ship.
# Refuses while WASP Starter is not on the site: it is what WordPress falls back
# to when the active theme goes missing.
do_shipped_themes() {
  _st_rm=0; _st_yes=0
  for _a in "$@"; do case "$_a" in --remove) _st_rm=1 ;; --yes) _st_yes=1 ;; *) echo "Usage: wp-plugins.sh shipped-themes [--remove [--yes]]" >&2; return 2 ;; esac; done
  _td="${WP_HTML_DIR}/wp-content/themes"
  _act=$(_wp option get stylesheet --skip-plugins --skip-themes 2>/dev/null | tr -d '\r' | tail -1)
  _par=$(_wp option get template --skip-plugins --skip-themes 2>/dev/null | tr -d '\r' | tail -1)
  [ -n "$_act" ] && [ -d "$_td/$_act" ] || { echo "✗  Could not tell which theme this site uses. Nothing was changed." >&2; return 1; }
  _img=$(podman exec wordpress ls -1 /usr/src/wordpress/wp-content/themes 2>/dev/null | tr -d '\r')
  _go=""
  echo "Theme in use: ${_act}$( [ "$_par" != "$_act" ] && [ -n "$_par" ] && echo " (a child of ${_par})")"
  for _d in "$_td"/*/; do
    _s=${_d%/}; _s=${_s##*/}
    case "$_s" in wasp-starter|'*'|*[!a-z0-9-]*) continue ;; esac
    # Shipped with this WordPress, or with an earlier one.
    printf '%s\n' "$_img" | grep -qxF "$_s" || case "$_s" in twentyten|twenty[e-t]*) : ;; *) continue ;; esac
    if [ "$_s" = "$_act" ]; then echo "  keep    ${_s}   in use"; continue; fi
    _kid=$(grep -lE "^[[:space:]*]*Template:[[:space:]]*${_s}[[:space:]]*\$" "$_td"/*/style.css 2>/dev/null | head -1)
    if [ "$_s" = "$_par" ] || [ -n "$_kid" ]; then echo "  keep    ${_s}   another theme here is built on it"; continue; fi
    echo "  unused  ${_s}   $(du -sh "$_td/$_s" 2>/dev/null | cut -f1)"; _go="${_go} ${_s}"
  done
  [ -n "$_go" ] || { echo "✔  No unused WordPress theme here."; return 0; }
  if [ ! -s "$_td/wasp-starter/style.css" ]; then
    echo "✗  WASP Starter is not on this site, so WordPress would have nothing to fall back to."
    echo "   Bring it first:  wasp-upgrade.sh apply"; return 1
  fi
  if [ "$_st_rm" = 0 ]; then echo ""; echo "   Remove the unused ones:  wp-plugins.sh shipped-themes --remove"; return 0; fi
  if [ "$_st_yes" = 0 ]; then
    printf '\n   Delete%s for good? Type yes: ' "$_go"; read -r _ans || _ans=""
    [ "$_ans" = yes ] || { echo "   Nothing was deleted."; return 0; }
  fi
  # shellcheck disable=SC2086
  _wp theme delete $_go >/dev/null 2>&1 || true
  _left=""; for _s in $_go; do [ -d "$_td/$_s" ] && _left="${_left} ${_s}"; done
  [ -z "$_left" ] || { echo "✗  Still there:${_left}"; return 1; }
  _ev update info "Unused WordPress themes removed:${_go}" phase=end component=theme result=ok changed="removed:${_go# }"
  echo "✔  Removed:${_go}. If the active theme ever goes missing, WordPress uses WASP Starter."
}

case "${1:-status}" in
  status) show_status ;;
  # ── MFA state, as a question that can actually be answered ─────────────────
  #
  # BUG FIX: stage 10's blocker text and wasp-menu.sh item 14 ("MFA / Two
  # Factor status") both pointed the operator at `wp-plugins.sh status` to
  # confirm MFA. That command lists plugins with updates AVAILABLE and
  # plugins that are INACTIVE. A successfully installed, activated, current
  # Two Factor appears in neither list -- so the documented verification
  # produced identical silence whether MFA was working or entirely absent.
  #
  # The operator has no way to tell those apart from the output, which is
  # the worst property a verification command can have. This answers the
  # question directly instead, and `validate-wordpress.sh` remains the
  # fuller check.
  mfa|mfa-status)
    _MU=/home/wpuser/wp/html/wp-content/mu-plugins/03-wpvm-mfa-enforce.php
    echo ""
    echo "MFA — enforcement and plugin state"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    if [ ! -f "$_MU" ]; then
      echo "  Enforcement mu-plugin : NOT INSTALLED"
    elif grep -q "define( 'WPVM_MFA_ENFORCE', 1 )" "$_MU" 2>/dev/null; then
      echo "  Enforcement mu-plugin : INSTALLED, enforcement ON"
    else
      echo "  Enforcement mu-plugin : INSTALLED, enforcement OFF"
    fi
    if _wp plugin is-active two-factor >/dev/null 2>&1; then
      echo "  Two Factor plugin     : ACTIVE"
      _mfa_rc=0
    elif _wp plugin is-installed two-factor >/dev/null 2>&1; then
      echo "  Two Factor plugin     : INSTALLED BUT NOT ACTIVE"
      echo ""
      echo "  Activate it:  wp-plugins.sh install two-factor --activate"
      _mfa_rc=1
    else
      echo "  Two Factor plugin     : NOT INSTALLED"
      echo ""
      echo "  Install it:   wp-plugins.sh install two-factor --activate"
      _mfa_rc=1
    fi
    # The dangerous combination is enforcement ON with no active plugin:
    # admins past their grace window cannot enrol and cannot log in.
    if [ -f "$_MU" ] && grep -q "define( 'WPVM_MFA_ENFORCE', 1 )" "$_MU" 2>/dev/null \
       && [ "${_mfa_rc:-1}" -ne 0 ]; then
      echo ""
      echo "  ✗  LOCKOUT RISK: enforcement is on and the plugin is not active."
      echo "     Admins past the grace window cannot enrol."
    fi
    echo ""
    exit "${_mfa_rc:-1}" ;;
  install|add) shift; do_install "$@" ;;
  install-file|add-file) shift; do_install_file "$@" ;;
  verify|verify-checksums|checksums) shift; do_verify "$@" ;;
  repair-modified) shift; do_repair_modified "$@" ;;
  shipped-themes) shift; do_shipped_themes "$@"; exit $? ;;
  lock-user)       shift; do_lock_user "$@" ;;
  unlock-user)     shift; do_unlock_user "$@" ;;
  # Cheap yes/no used by the deferred MFA installer: has the WordPress setup
  # wizard actually been completed? Silent by design -- it is called from cron
  # every 10 minutes and must not fill a log with noise while waiting.
  is-site-installed) _wp core is-installed >/dev/null 2>&1 && exit 0 || exit 1 ;;
  # WP-CLI as the other WASP tools run it (the wp-cli container, this site's
  # database, the egress proxy), for a WASP tool that needs WordPress loaded:
  # wp-links.sh clean saves through Elementor. WPCLI_MOUNT adds a read-only
  # mount. Not for operators -- one definition of how WP-CLI is run, not two.
  __wp) shift; _wp "$@" ;;
  # Applies any schema migrations a core file update requires. Called by
  # update.sh after it syncs core out of a new image.
  core-update-db) _wp core update-db ;;
  # The version ACTUALLY BEING SERVED, read from the files on disk rather than
  # from the image tag. Those two disagree whenever core files have not been
  # synced, which was a real and silent failure mode -- the image said 7.0.3
  # while the site served 7.0.2. Never trust the tag for this question.
  core-version)
    _iv=$(podman exec wordpress sh -c 'sed -n "s/^[[:space:]]*\\\$wp_version[[:space:]]*=[[:space:]]*[\x27\"]\\([^\x27\"]*\\)[\x27\"].*/\\1/p" /var/www/html/wp-includes/version.php 2>/dev/null | head -1' 2>/dev/null)
    _tag=$(sed -n 's/^WP_TAG=//p' /etc/wp-install/pinned.env 2>/dev/null | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
    echo "  Core files serving : ${_iv:-unknown}"
    echo "  Image tag pinned   : ${_tag:-unknown}"
    case "${_tag}" in
      "${_iv}"*) echo "  ✔  They agree." ;;
      "") : ;;
      *) echo "  ⚠  MISMATCH — the image was updated but core files were not."
         echo "     The site is serving ${_iv:-?}, not ${_tag%%-*}."
         echo "     Fix: update.sh wp ${_tag}"
         exit 1 ;;
    esac ;;
  vulns|vuln|cve)
    case "${2:-}" in
      --inventory)
        [ -r "${3:-}" ] || { echo "Usage: wp-plugins.sh vulns --inventory <file>" >&2; exit 1; }
        vuln_scan "$3" ;;
      --nvd)
        echo "  --nvd was removed: it never queried NVD. It only printed a note." >&2
        vuln_scan "" ;;
      *) vuln_scan "" ;;
    esac ;;
  vuln-sources)
    echo ""
    echo "Vulnerability data sources"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━"
    printf '  Wordfence Intelligence : %s\n' "$([ -n "${WORDFENCE_API_KEY:-}" ] && echo "ENABLED (free token, bulk feed v3: ${WORDFENCE_FEED})" || echo 'NO TOKEN — vulnerability scanning unavailable')"
    if [ -n "${WORDFENCE_API_KEY_2:-}" ]; then
      printf '  Second Wordfence token : %s\n' "$([ "$WORDFENCE_FEED" = both ] && echo 'set — fetches the production feed' || echo "set, but unused: it is for the production feed when the feed is 'both'")"
    fi
    printf '  WPVulnerability        : %s\n' "$([ "${WPVULNERABILITY:-1}" = 1 ] && echo 'ENABLED (per-component lookups)' || echo 'off')"
    printf '  CISA KEV (exploited)   : %s\n' "$([ "${KEV:-1}" = 1 ] && echo 'ENABLED (one list a day, matched here)' || echo 'off')"
    echo ""
    echo "  Wordfence is the primary source: free for personal and commercial"
    echo "  use, and fetched as ONE bulk feed queried locally — so your plugin"
    echo "  inventory is not sent to Wordfence. The v3 feed does require a free"
    echo "  account token (v2 was open and has been retired)."
    echo ""
    echo "  WPVulnerability needs no token and adds core, PHP and MariaDB. It is"
    echo "  queried per component, so the provider sees this VM's address and"
    echo "  everything it runs, which is a client's inventory. On by default:"
    echo "    wp-plugins.sh vuln-source wpvulnerability on|off"
    echo "  Keep a slug on the VM:  WPV_SKIP=\"slug-one slug-two\" in ${VULN_CONF}"
    echo ""
    echo "  CISA's Known Exploited Vulnerabilities list marks a finding that is being"
    echo "  exploited in the wild. Downloaded whole once a day, so nothing about this"
    echo "  VM is sent. Off:  wp-plugins.sh vuln-source kev off" ;;
  vuln-source)
    case "${2:-}" in
      wpvulnerability) : ;;
      kev)
        mkdir -p "$(dirname "$VULN_CONF")"; touch "$VULN_CONF"; chmod 600 "$VULN_CONF"
        case "${3:-}" in
          on)  sed -i '/^KEV=/d' "$VULN_CONF"; printf 'KEV=1\n' >> "$VULN_CONF"
               echo "✔ Findings are marked when CISA lists them as exploited in the wild." ;;
          off) sed -i '/^KEV=/d' "$VULN_CONF"; printf 'KEV=0\n' >> "$VULN_CONF"
               rm -f "$VULN_CACHE/kev.txt"
               echo "✔ CISA's exploited list off: findings are no longer marked." ;;
          *)   echo "Usage: wp-plugins.sh vuln-source kev on|off" >&2; exit 1 ;;
        esac
        exit 0 ;;
      *) echo "Usage: wp-plugins.sh vuln-source wpvulnerability|kev on|off" >&2; exit 1 ;;
    esac
    mkdir -p "$(dirname "$VULN_CONF")"
    touch "$VULN_CONF"; chmod 600 "$VULN_CONF"
    case "${3:-}" in
      on)  sed -i '/^WPVULNERABILITY=/d' "$VULN_CONF"
           printf 'WPVULNERABILITY=1\n' >> "$VULN_CONF"
           echo "✔ WPVulnerability on. The provider now sees this VM's address and"
           echo "  the name of every plugin and theme it runs."
           echo "  Keep a slug on the VM:  WPV_SKIP=\"slug-one slug-two\" in ${VULN_CONF}" ;;
      off) sed -i '/^WPVULNERABILITY=/d' "$VULN_CONF"
           printf 'WPVULNERABILITY=0\n' >> "$VULN_CONF"
           echo "✔ WPVulnerability off. Nothing about this VM is sent to it now." ;;
      *)   echo "Usage: wp-plugins.sh vuln-source wpvulnerability on|off" >&2; exit 1 ;;
    esac ;;
  set-key)
    _src="${2:-}"; _key="${3:-}"
    [ -n "$_src" ] && [ -n "$_key" ] || { echo "Usage: wp-plugins.sh set-key wordfence|wordfence2 <token>   (wordfence2 none: remove it)" >&2; exit 1; }
    mkdir -p "$(dirname "$VULN_CONF")"
    touch "$VULN_CONF"; chmod 600 "$VULN_CONF"
    case "$_src" in
      wordfence)  case "$_key" in
                    *[!A-Za-z0-9._-]*)
                      echo "That does not look like a token: it has spaces or punctuation." >&2
                      exit 1 ;;
                  esac
                  sed -i '/^WORDFENCE_API_KEY=/d' "$VULN_CONF"
                  printf 'WORDFENCE_API_KEY=%s\n' "$_key" >> "$VULN_CONF"
                  echo "  Note: the feed is fetched whole and matched locally, so your"
                  echo "  plugin list is not sent to Wordfence." ;;
      wordfence2)
        # The optional second token (10.46): it fetches the production feed
        # when WORDFENCE_FEED=both, so the two feeds do not share one token's
        # request limit.
        if [ "$_key" = none ]; then
          sed -i '/^WORDFENCE_API_KEY_2=/d' "$VULN_CONF"
          echo "✔ Second Wordfence token removed: both feeds use the first token."
          exit 0
        fi
        case "$_key" in
          *[!A-Za-z0-9._-]*)
            echo "That does not look like a token: it has spaces or punctuation." >&2
            exit 1 ;;
        esac
        [ "$_key" = "${WORDFENCE_API_KEY:-}" ] && { echo "That is the first token. The second must be a different token, or it shares the same limit." >&2; exit 1; }
        sed -i '/^WORDFENCE_API_KEY_2=/d' "$VULN_CONF"
        printf 'WORDFENCE_API_KEY_2=%s\n' "$_key" >> "$VULN_CONF"
        [ "${WORDFENCE_FEED:-scanner}" = both ] \
          || echo "  Note: the feed is '${WORDFENCE_FEED:-scanner}'. The second token is used only with 'both'."
        _src="second Wordfence" ;;
      patchstack|wpscan)
        echo "  ${_src} was listed here but never queried: no code ever used the key." >&2
        echo "  WPVulnerability draws on both: wp-plugins.sh vuln-source wpvulnerability on" >&2
        exit 1 ;;
      *) echo "Unknown source '${_src}'. Use wordfence or wordfence2." >&2; exit 1 ;;
    esac
    echo "✔ ${_src} key stored in ${VULN_CONF} (0600, root-only)" ;;
  vuln-refresh) _wf_refresh force && echo "✔ Feed refreshed" ;;
  check)  check_quiet ;;
  update-plugins)
    shift
    if [ $# -gt 0 ]; then
      echo "Updating plugin(s): $*"
      _update_run plugin "$@"
    else
      echo "Updating ALL plugins with available updates."
      echo "⚠  A backup is strongly advised first: wp-db-backup.sh"
      _update_run plugin --all
    fi
    [ "$_urc" = 0 ] || exit "$_urc"
    echo "✔ Done. Verify the site still works: validate-wordpress.sh" ;;
  update-themes)
    shift
    if [ $# -gt 0 ]; then _update_run theme "$@"; else _update_run theme --all; fi
    [ "$_urc" = 0 ] || exit "$_urc"
    echo "✔ Done. Verify the site still works: validate-wordpress.sh" ;;
  update-core)
    # Deliberately NOT the same thing as `update.sh wp`. That replaces the
    # container image (the supported path here, since it keeps the running
    # code identical to a pinned, Trivy-scanned digest). This updates core
    # files inside the mounted volume instead, which then diverge from the
    # image -- useful in a pinch, but it means the next image update may
    # overwrite or conflict with it.
    echo "⚠  'update.sh wp' is the preferred way to update WordPress core on this VM:"
    echo "   it swaps to a new pinned, Trivy-scanned container image, with the"
    echo "   candidate/cutover and rollback path this VM is built around."
    echo "   This command instead writes core files into the mounted volume,"
    echo "   which will then differ from the container image."
    printf "   Continue anyway? [y/N] : "
    read -r _ans
    case "$_ans" in
      y|Y) _update_run core
           [ "$_urc" = 0 ] || exit "$_urc"
           echo "✔ Core updated in-volume. Run: validate-wordpress.sh" ;;
      *)   echo "Cancelled — use: update.sh wp" ;;
    esac ;;
  list)   _wp plugin list --fields=name,status,version,update ;;
  doctor)
    echo "wp-cli image : ${WPCLI_IMAGE}"
    echo "html volume  : ${WP_HTML_DIR}"
    printf "wordpress ctr: "
    podman ps --filter 'name=^wordpress$' --format '{{.Status}}' 2>/dev/null || echo "not found"
    echo "--- wp-cli self-check ---"
    _wp cli version || echo "wp-cli could not run (is the image pulled? doas podman images | grep wordpress)"
    echo "--- database reachability as wp-cli sees it ---"
    _wp db check || echo "wp-cli could not reach the database" ;;
  *)
    echo "Usage: wp-plugins.sh [status|check|list|doctor]"
    echo "       wp-plugins.sh update-plugins [slug ...]"
    echo "       wp-plugins.sh update-themes  [slug ...]"
    echo "       wp-plugins.sh update-core"
    echo "       wp-plugins.sh shipped-themes [--remove]  WordPress's own themes that nobody uses"
    echo ""
    echo "  Vulnerability scanning:"
    echo "       wp-plugins.sh vulns                 scan against known-vulnerable versions"
    echo "       wp-plugins.sh vuln-sources          which data sources are enabled"
    echo "       wp-plugins.sh vuln-refresh          force a feed re-download"
    echo "       wp-plugins.sh set-key wordfence <token>"
    echo "       wp-plugins.sh vuln-source wpvulnerability on|off"
    echo ""
    echo "  Clean-up (wp-malware-scan.sh remediate runs these for you):"
    echo "       wp-plugins.sh repair-modified --plan | --yes [slug ...]"
    echo "                                           reinstall plugins whose files differ from wordpress.org"
    echo "       wp-plugins.sh lock-user <id> [reason]   no role, unknown password, sessions ended"
    echo "       wp-plugins.sh unlock-user <id> <role> <email>"
    echo ""
    echo "Why this exists: ~91% of WordPress vulnerabilities are in plugins and"
    echo "themes, which live in the mounted volume — not in the container image"
    echo "that update.sh and Trivy cover. This is the visibility for that layer." ;;
esac
