#!/bin/sh
# =============================================================================
# wasp-site.sh — comments, WebP, form submissions, maintenance page, analytics
# =============================================================================
#
#   wasp-site.sh status                         all of them, as they are now
#   wasp-site.sh comments off|on|status         comments and pingbacks
#   wasp-site.sh webp on|off|status             new images saved as WebP
#   wasp-site.sh forms keep DAYS|forever        delete stored form submissions after DAYS
#   wasp-site.sh maintenance on [--message TEXT] [--until WHEN]
#   wasp-site.sh maintenance off|status|preview
#   wasp-site.sh analytics umami <script-url> <website-id> [--host-url URL] [--track-editors]
#   wasp-site.sh analytics replay on|off                  recordings, of visitors who agree
#   wasp-site.sh analytics off|status
#   wasp-site.sh defaults [--comments on|off] [--webp on|off]
#                                               install and import: set what
#                                               is not set yet, change nothing else
#
# Things a WordPress site usually gets from a plugin each. Here they are
# one WASP mu-plugin (10-wasp-site.php) reading one settings file,
#
#   /home/wpuser/wp/secrets/site.ini   (WordPress: /var/www/private/site.ini)
#
# mounted read-only into WordPress and written only by this tool, so nobody
# with an administrator session can reopen comments to spam, take the site
# down for "maintenance", or point the analytics tag at their own script.
# A change takes effect on the next page load; nothing restarts, except that
# analytics changes the security header and so restarts WordPress once.
#
# WHEN      --until accepts a duration (90m, 2h, 1d) or a time on this VM's
#           clock ("2026-12-10 18:00"). It sets the "expected back" line and
#           the Retry-After header; maintenance stays on until you turn it off.
#
# FORMS     Contact Form 7 mails a submission and forgets it; with the Flamingo
#           plugin beside it, submissions are also stored on the site. Flamingo
#           keeps them for ever. `forms keep 30` deletes messages and address
#           book entries older than 30 days, once a day, for good (not to the
#           trash). Database backups keep what they held until they expire.
#
# ANALYTICS Umami counts visits without cookies or personal data. The visitor's
#           browser fetches the tracker from the Umami server and reports to it
#           directly, so this opens WASP's security header (script-src and
#           connect-src) for that server and nothing else; the VM's outbound
#           proxy is not involved. `analytics off` closes it again.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh

SECRETS_DIR="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}"
SITE_FILE="${SECRETS_DIR}/site.ini"
HTML="${WASP_WP_HTML:-/home/wpuser/wp/html}"
MU="${HTML}/wp-content/mu-plugins/10-wasp-site.php"
HARDEN="${WASP_HARDENING:-/usr/local/bin/wp-hardening.sh}"
LOCAL_URL="${WASP_LOCAL_URL:-http://127.0.0.1}"
WWW_GID="${WASP_WWW_GID:-33}"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }
_die()  { _bad "$1"; exit 1; }

_usage() { sed -n '6,18p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

# ── the settings file ────────────────────────────────────────────────────────
_get() { [ -r "$SITE_FILE" ] && sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$SITE_FILE" | tail -1 | tr -d '\r'; }
_has() { [ -r "$SITE_FILE" ] && grep -qE "^[[:space:]]*$1[[:space:]]*=" "$SITE_FILE"; }
_perms() {
  chmod 0440 "$SITE_FILE" 2>/dev/null
  chown "root:${WWW_GID}" "$SITE_FILE" 2>/dev/null || true
}
_create() {
  [ -f "$SITE_FILE" ] && return 0
  mkdir -p "$SECRETS_DIR" || _die "cannot create ${SECRETS_DIR}"
  {
    printf '; WASP site options. Data, not code. Read by 10-wasp-site.php (mounted\n'
    printf '; read-only) and written by wasp-site.sh: change them with that, not here.\n'
  } > "$SITE_FILE" || _die "cannot write ${SITE_FILE}"
  _perms
}
# Rewrite one key in place (the directory is bind-mounted into WordPress, so
# the file keeps its inode). An empty value removes the key.
_set() {
  _create
  _k="$1"; _v="$2"; _t=$(mktemp) || _die "mktemp failed"
  awk -v k="$_k" '$0 !~ "^[[:space:]]*" k "[[:space:]]*=" { print }' "$SITE_FILE" > "$_t"
  [ -n "$_v" ] && printf '%s = %s\n' "$_k" "$_v" >> "$_t"
  cat "$_t" > "$SITE_FILE"; rm -f "$_t"
  _perms
}

_mu_ok() { [ -f "$MU" ] && grep -q 'wasp_site_opt' "$MU" 2>/dev/null; }
_mu_note() {
  _mu_ok && return 0
  _warn "This site does not have WASP's site-options plugin yet (10-wasp-site.php)."
  _note "The setting is saved and takes effect once it does:  doas wasp-upgrade.sh apply"
}

# The site's first answer, as a visitor's request gets it (no redirects).
_http_code() {
  _hdr="Host: ${WP_DOMAIN:-localhost}"
  if command -v curl >/dev/null 2>&1; then
    curl -s -o /dev/null -m 15 -H "$_hdr" -H "X-Forwarded-Proto: https" -w '%{http_code}' "${LOCAL_URL}/" 2>/dev/null
  else
    wget -S -q -O /dev/null -T 15 --header="$_hdr" "${LOCAL_URL}/" 2>&1 | awk '/^  HTTP\//{c=$2} END{print c}'
  fi
}
_site_url() { printf 'https://%s' "${WP_DOMAIN:-your-site}"; }

_onoff() { case "$1" in on|off) return 0 ;; esac; return 1; }

# ── comments ─────────────────────────────────────────────────────────────────
_comments_state() { [ "$(_get comments)" = off ] && echo off || echo on; }
_comments() {
  case "${1:-status}" in
    off)
      _set comments off
      _ok "Comments are OFF: closed on every page, pingbacks refused, existing comments hidden."
      _note "Nothing is deleted. Bring them back with:  wasp-site.sh comments on"
      _mu_note ;;
    on)
      _set comments on
      _ok "Comments are ON: each page's own Discussion setting applies again."
      _note "Spam arrives through comment forms; WordPress's own Settings > Discussion decides moderation."
      _mu_note ;;
    status)
      if [ "$(_comments_state)" = off ]; then
        echo "comments: off (closed everywhere, existing ones hidden)"
      else
        echo "comments: on (WordPress decides, page by page)"
      fi ;;
    *) _usage ;;
  esac
}

# ── WebP ─────────────────────────────────────────────────────────────────────
_webp_state() { [ "$(_get webp)" = on ] && echo on || echo off; }
# Can this site's PHP write WebP? Asked of the running container; advisory.
_webp_probe() {
  [ -n "${WASP_WEBP_PROBE:-}" ] && { printf '%s' "$WASP_WEBP_PROBE"; return; }
  command -v podman >/dev/null 2>&1 || { echo unknown; return; }
  podman exec --user www-data wordpress php -r 'echo (function_exists("imagewebp") || (class_exists("Imagick") && in_array("WEBP", Imagick::queryFormats("WEBP"), true))) ? "yes" : "no";' 2>/dev/null || echo unknown
}
_webp() {
  case "${1:-status}" in
    on)
      _set webp on
      _ok "WebP is ON: from the next upload, JPEG and PNG images are saved as WebP, with every resized copy."
      _note "The file as uploaded is kept beside them. Images already in the Media Library are not converted."
      case "$(_webp_probe)" in
        yes) _ok "This site's PHP can write WebP" ;;
        no)  _warn "This site's PHP cannot write WebP: uploads stay JPEG/PNG until it can (nothing breaks)" ;;
        *)   _note "(could not ask WordPress whether its PHP writes WebP; it falls back to JPEG/PNG if not)" ;;
      esac
      _mu_note ;;
    off)
      _set webp off
      _ok "WebP is OFF: new uploads keep their own format. WebP copies already made stay."
      _mu_note ;;
    status)
      if [ "$(_webp_state)" = on ]; then echo "webp: on (new JPEG and PNG uploads saved as WebP)"
      else echo "webp: off (uploads keep their own format)"; fi ;;
    *) _usage ;;
  esac
}

# ── form submissions ─────────────────────────────────────────────────────────
_forms_days() { _fd=$(_get forms_keep_days); case "$_fd" in ''|*[!0-9]*|0*) return 0 ;; esac; printf '%s' "$_fd"; }
_forms() {
  case "${1:-status}" in
    keep)
      case "${2:-}" in
        forever)
          _set forms_keep_days ""
          _ok "Stored form submissions are kept until somebody deletes them." ;;
        ''|*[!0-9]*|0*|?????*) _die "forms keep DAYS (1 to 3650), or: forms keep forever" ;;
        *)
          [ "$2" -le 3650 ] || _die "forms keep DAYS (1 to 3650), or: forms keep forever"
          _set forms_keep_days "$2"
          _ok "Stored form submissions are deleted after ${2} day(s)."
          _note "Once a day, for good. This applies to what the Flamingo plugin stores: messages and its address book."
          _note "Database backups keep what they held until they expire."
          [ -d "${HTML}/wp-content/plugins/flamingo" ] \
            || _note "Flamingo is not installed here, so nothing is stored yet: Contact Form 7 only sends mail." ;;
      esac
      _mu_note ;;
    status)
      _fd=$(_forms_days)
      if [ -n "$_fd" ]; then echo "forms: stored submissions deleted after ${_fd} day(s)"
      else echo "forms: stored submissions kept until deleted by hand"; fi ;;
    *) _usage ;;
  esac
}

# ── maintenance ──────────────────────────────────────────────────────────────
_maint_state() { [ "$(_get maintenance)" = on ] && echo on || echo off; }
_b64()   { printf '%s' "$1" | base64 | tr -d '\n'; }
_unb64() { printf '%s' "$1" | base64 -d 2>/dev/null; }
_when() { # text -> unix time, or nothing
  _w="$1"; _now=$(date +%s); _n="${_w%?}"
  case "$_n" in
    ''|*[!0-9]*) : ;;
    *) case "$_w" in
         *m) printf '%s' $((_now + _n * 60)); return ;;
         *h) printf '%s' $((_now + _n * 3600)); return ;;
         *d) printf '%s' $((_now + _n * 86400)); return ;;
       esac ;;
  esac
  date -d "$_w" +%s 2>/dev/null
}
_fmt_time() { date -d "@$1" '+%Y-%m-%d %H:%M %Z' 2>/dev/null || echo "$1"; }
_maint_show() {
  if [ "$(_maint_state)" = on ]; then
    echo "maintenance: ON (visitors get the maintenance page; editors who are signed in see the site)"
  else
    echo "maintenance: off"
  fi
  _m=$(_unb64 "$(_get maintenance_message_b64)")
  [ -n "$_m" ] && echo "  message: ${_m}"
  _u=$(_get maintenance_until)
  [ -n "$_u" ] && echo "  expected back: $(_fmt_time "$_u")"
  return 0
}
_maintenance() {
  _sub="${1:-status}"; [ $# -gt 0 ] && shift
  case "$_sub" in
    on)
      _msg=""; _until=""; _msg_set=0
      while [ $# -gt 0 ]; do
        case "$1" in
          --message) [ $# -ge 2 ] || _die "--message needs some text"; _msg="$2"; _msg_set=1; shift 2 ;;
          --until)   [ $# -ge 2 ] || _die "--until needs a time (2h, 90m, \"2026-12-10 18:00\")"; _until="$2"; shift 2 ;;
          *) _die "unknown option: $1" ;;
        esac
      done
      _ts=""
      if [ -n "$_until" ]; then
        _ts=$(_when "$_until")
        case "$_ts" in ''|*[!0-9]*) _die "'${_until}' is not a time: use 90m, 2h, 1d or \"YYYY-MM-DD HH:MM\"" ;; esac
        [ "$_ts" -gt "$(date +%s)" ] || _die "'${_until}' is in the past"
      fi
      if [ "$_msg_set" = 1 ]; then
        # One line of plain text: control characters out, at most 300 characters.
        _msg=$(printf '%s' "$_msg" | tr -d '\000-\037\177' | cut -c1-300)
        [ -n "$_msg" ] || _die "the message is empty"
      fi
      _set maintenance_message_b64 "$([ -n "$_msg" ] && _b64 "$_msg")"
      _set maintenance_until "$_ts"
      _set maintenance on
      _ok "Maintenance is ON: visitors get the maintenance page (503, \"back soon\")."
      _note "Signed-in editors still see the real site. Off again:  wasp-site.sh maintenance off"
      [ -n "$_ts" ] && _note "Expected back: $(_fmt_time "$_ts") (the page says so; it does not switch itself off)"
      _mu_note
      if _mu_ok && [ "${WASP_SITE_NO_CHECK:-0}" != 1 ]; then
        _c=$(_http_code)
        case "$_c" in
          503) _ok "The site answers 503 with the maintenance page" ;;
          *)   _warn "The site answered '${_c:-nothing}' rather than 503: check $(_site_url)/ in a private window" ;;
        esac
      fi ;;
    off)
      _set maintenance off
      _ok "Maintenance is OFF: the site is open again."
      _mu_note
      if _mu_ok && [ "${WASP_SITE_NO_CHECK:-0}" != 1 ]; then
        _c=$(_http_code)
        case "$_c" in
          503) _warn "The site still answers 503: something else is serving it (a cache, or WordPress is down)" ;;
          ''|000) _warn "No answer from the site: doas wp-health-check.sh" ;;
          *)   _ok "The site answers ${_c}" ;;
        esac
      fi ;;
    status) _maint_show ;;
    preview)
      echo "Sign in to WordPress, then open:"
      echo ""
      echo "  $(_site_url)/?wasp-maintenance=preview"
      echo ""
      echo "It shows the page visitors get, whether or not maintenance is on. Nobody"
      echo "who is not signed in as an editor can see it this way."
      _mu_note ;;
    *) _usage ;;
  esac
}

# ── analytics (Umami) ────────────────────────────────────────────────────────
_url_ok() {  # https://host[:port]/path with nothing that could break out of an attribute
  printf '%s' "$1" | grep -qE '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$'
}
_uuid_ok() { printf '%s' "$1" | grep -qiE '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'; }
_origin() { printf '%s' "$1" | sed -E 's#^(https://[^/]+).*#\1#' | tr 'A-Z' 'a-z'; }
# What the header needs for this Umami: the script's server, and wherever the
# data goes. Umami Cloud's tracker has reported to api-gateway.umami.dev rather
# than to cloud.umami.is, so that is allowed alongside it.
_umami_pairs() { # script host-url
  _so=$(_origin "$1"); _co="$_so"; [ -n "$2" ] && _co=$(_origin "$2")
  printf 'script-src %s\nconnect-src %s\n' "$_so" "$_co"
  [ "$_so" = "https://cloud.umami.is" ] && [ -z "$2" ] && printf 'connect-src https://api-gateway.umami.dev\n'
  return 0
}
_csp() { # add|remove "pairs" (newline-separated); restarts WordPress once, at the end
  _act="$1"; _pairs="$2"
  [ -x "$HARDEN" ] || { _warn "wp-hardening.sh is not installed: the security header was not changed"; return 1; }
  _n=$(printf '%s\n' "$_pairs" | grep -c .)
  _i=0; _rc=0
  _list=$(printf '%s\n' "$_pairs" | grep .)
  # A here-document, not a pipe: the loop must run in this shell so _rc counts.
  while read -r _d _o; do
    _i=$((_i + 1))
    if [ "$_i" -lt "$_n" ]; then
      "$HARDEN" embeds "$_act" "$_d" "$_o" --no-restart >/dev/null 2>&1 || _rc=1
    else
      "$HARDEN" embeds "$_act" "$_d" "$_o" >/dev/null 2>&1 || _rc=1
    fi
  done <<EOF
${_list}
EOF
  return $_rc
}
_analytics_show() {
  _s=$(_get umami_script); _id=$(_get umami_website_id); _h=$(_get umami_host_url)
  if [ -n "$_s" ] && [ -n "$_id" ]; then
    echo "analytics: Umami"
    echo "  script:     ${_s}"
    echo "  website id: ${_id}"
    [ -n "$_h" ] && echo "  data to:    ${_h}"
    if [ "$(_get umami_track_editors)" = on ]; then echo "  editors:    counted"
    else echo "  editors:    not counted when signed in"; fi
    if [ "$(_get umami_replay)" = on ]; then echo "  replay:     visitors are asked, those who agree are recorded"
    else echo "  replay:     off"; fi
  else
    echo "analytics: off"
  fi
}
_analytics() {
  _sub="${1:-status}"; [ $# -gt 0 ] && shift
  case "$_sub" in
    umami)
      [ $# -ge 2 ] || _die "Usage: wasp-site.sh analytics umami <script-url> <website-id> [--host-url URL] [--track-editors]"
      _src="$1"; _id="$2"; shift 2; _host=""; _ed=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --host-url) [ $# -ge 2 ] || _die "--host-url needs a URL"; _host="$2"; shift 2 ;;
          --track-editors) _ed=on; shift ;;
          *) _die "unknown option: $1" ;;
        esac
      done
      _url_ok "$_src" || _die "'${_src}' is not an https URL of a script (e.g. https://stats.example.com/script.js)"
      _uuid_ok "$_id" || _die "'${_id}' is not an Umami website ID (a UUID like 94db1cb1-74f4-4a40-ad6c-962362670409)"
      if [ -n "$_host" ]; then
        _url_ok "$_host" || _die "'${_host}' is not an https URL"
        _host="${_host%/}"
      fi
      _id=$(printf '%s' "$_id" | tr 'A-F' 'a-f')
      # What the previous setting opened, closed first: a move between Umami
      # servers must not leave the old one allowed.
      _old=$(_get umami_csp | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep . | sed 's/:/ /')
      _new=$(_umami_pairs "$_src" "$_host")
      _gone=$(printf '%s\n' "$_old" | grep . | grep -vxF "$_new")
      [ -n "$_gone" ] && { _csp remove "$_gone" || _warn "could not remove the old Umami server from the security header"; }
      _set umami_script "$_src"
      _set umami_website_id "$_id"
      _set umami_host_url "$_host"
      _set umami_track_editors "$_ed"
      _set umami_csp "$(printf '%s\n' "$_new" | sed 's/ /:/' | tr '\n' ',' | sed 's/,$//')"
      _ok "Umami analytics is ON: every public page loads the tracker from $(_origin "$_src")."
      [ "$_ed" = on ] || _note "Signed-in editors are not counted (--track-editors to count them)."
      if _csp add "$_new"; then
        _ok "Security header opened for: $(printf '%s\n' "$_new" | awk '{print $2}' | sort -u | tr '\n' ' ' | sed 's/ $//')"
      else
        _bad "The security header was not changed: browsers will block the tracker."
        _note "Check:  doas wp-hardening.sh embeds status"
      fi
      _note "Pages will appear in Umami within a minute of the first visit."
      _note "If they do not:  doas wp-hardening.sh embeds report   (what browsers blocked)"
      _mu_note ;;
    off)
      _old=$(_get umami_csp | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep . | sed 's/:/ /')
      for _k in umami_script umami_website_id umami_host_url umami_track_editors umami_replay umami_csp; do _set "$_k" ""; done
      _ok "Analytics is OFF: pages no longer load the Umami tracker."
      if [ -n "$_old" ]; then
        if _csp remove "$_old"; then _ok "Security header closed again for the Umami server"
        else _warn "Could not close the security header: doas wp-hardening.sh embeds status"; fi
      fi ;;
    replay)
      case "${1:-}" in
        on)
          { [ -n "$(_get umami_script)" ] && [ -n "$(_get umami_website_id)" ]; } || _die "Umami is not set up here yet: wasp-site.sh analytics umami <script-url> <website-id>"
          case "$(_get umami_script)" in https://cloud.umami.is/*) _die "Umami Cloud sells replay with its Business plan; this switch is for an Umami of your own" ;; esac
          _set umami_replay on
          _ok "Replay is ON: visitors are asked, and only those who say yes are recorded."
          _note "Also switch it on where Umami runs:  doas stats-admin replay <domain> on"
          _note "Say so on the privacy page: what is recorded, why, that it is deleted after 30 days."
          _note "A link to #wasp-replay on that page lets people change their answer."
          _note "Not for pages where people write about their health, their money or a legal matter."
          _mu_note ;;
        off) _set umami_replay ""; _ok "Replay is OFF: nobody is asked, and the recorder is not loaded." ;;
        *) _die "Usage: wasp-site.sh analytics replay on|off" ;;
      esac ;;
    status) _analytics_show ;;
    *) _usage ;;
  esac
}

# ── everything at once ───────────────────────────────────────────────────────
_status() {
  echo ""
  echo "Site options  (${SITE_FILE})"
  echo "━━━━━━━━━━━━"
  _comments status | sed 's/^/  /'
  _webp status | sed 's/^/  /'
  _forms status | sed 's/^/  /'
  _maint_show | sed 's/^/  /'
  _analytics_show | sed 's/^/  /'
  echo ""
  if _mu_ok; then _ok "WordPress applies these (10-wasp-site.php)"
  else _mu_note; fi
  echo ""
  echo "  Change:  wasp-site.sh comments off|on   webp on|off   maintenance on|off"
  echo "           wasp-site.sh forms keep DAYS|forever"
  echo "           wasp-site.sh analytics umami <script-url> <website-id>   (or: wasp-menu, Site options)"
}

case "${1:-status}" in
  status) _status ;;
  comments)    shift; _comments "$@" ;;
  webp)        shift; _webp "$@" ;;
  forms)       shift; _forms "$@" ;;
  maintenance) shift; _maintenance "$@" ;;
  analytics)   shift; _analytics "$@" ;;
  defaults)
    # The installer and wp-import.sh: what a new site starts with. A key that
    # is already set is the operator's choice and is left alone.
    shift; _dc=off; _dw=on
    while [ $# -gt 0 ]; do
      case "$1" in
        --comments) _onoff "${2:-}" || _die "--comments on|off"; _dc="$2"; shift 2 ;;
        --webp)     _onoff "${2:-}" || _die "--webp on|off"; _dw="$2"; shift 2 ;;
        *) _die "unknown option: $1" ;;
      esac
    done
    _create
    if _has comments; then _note "comments: already $(_comments_state), left as it is"
    else _set comments "$_dc"; _ok "comments: ${_dc}"; fi
    if _has webp; then _note "webp: already $(_webp_state), left as it is"
    else _set webp "$_dw"; _ok "webp: ${_dw}"; fi ;;
  -h|--help|help) _usage ;;
  *) _usage ;;
esac
