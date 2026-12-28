#!/bin/sh
# =============================================================================
# wasp-seo.sh — search engines: the check, business details, redirects
# =============================================================================
#
#   wasp-seo.sh check [--quiet] [--notify]   is the site findable, and what to fix
#   wasp-seo.sh indexing on|off|status       WordPress's "discourage search engines"
#   wasp-seo.sh business show|clear
#   wasp-seo.sh business set [--name N] [--type T] [--phone P] [--email E]
#        [--street S] [--city C] [--region R] [--postcode Z] [--country CC]
#        [--hours "Mo-Fr 09:00-17:00"]... [--logo URL] [--profile URL]...
#   wasp-seo.sh share-image <https-url|/wp-content/...>|clear
#   wasp-seo.sh home [--title T] [--description D] | home clear
#   wasp-seo.sh separator dash|ndash|mdash|pipe|middot|bull|tilde|laquo|raquo|colon|clear
#   wasp-seo.sh attachment-pages redirect|keep
#   wasp-seo.sh redirect list|apply
#   wasp-seo.sh redirect add <old-path> <new-path-or-url> [--code 301|302|307|308]
#   wasp-seo.sh redirect gone <old-path>       410: the page is gone for good
#   wasp-seo.sh redirect remove <old-path>
#   wasp-seo.sh redirect import [--yes]        from Redirection, Rank Math, Yoast
#   wasp-seo.sh switch [--yes]                 redirects over, old SEO plugin off
#   wasp-seo.sh status
#
# Titles and descriptions per page are content: editors set them in wp-admin,
# in the "Search & sharing" box. What is here is site-wide and kept on the VM
# (/home/wpuser/wp/secrets/seo.ini, read-only to WordPress), plus redirects,
# which Apache answers before WordPress starts (a block of wp-security.conf
# this tool owns; the list itself is /etc/wp-install/seo-redirects).
#
# business set, home and redirect add ask for what is missing when run at a
# terminal (the menu runs them that way).
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh

SECRETS_DIR="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}"
SEO_FILE="${SECRETS_DIR}/seo.ini"
HTML="${WASP_WP_HTML:-/home/wpuser/wp/html}"
MU="${HTML}/wp-content/mu-plugins/11-wasp-seo.php"
APACHE_CONF="${WASP_APACHE_CONF:-/home/wpuser/wp/apache-conf/wp-security.conf}"
REDIRECTS="${WASP_SEO_REDIRECTS:-/etc/wp-install/seo-redirects}"
STATE_DIR="${WASP_SEO_STATE:-/var/lib/wasp-seo}"
LOCAL_URL="${WASP_LOCAL_URL:-http://127.0.0.1}"
NOTIFY="${WASP_NOTIFY:-/usr/local/bin/wp-notify.sh}"
WWW_GID="${WASP_WWW_GID:-33}"
DOMAIN="${WP_DOMAIN:-}"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_info() { printf '  ·  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }
_die()  { _bad "$1"; exit 1; }
_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wasp-seo "$_e" "$@" >/dev/null 2>&1; return 0; }
_by() { printf '%s' "${DOAS_USER:-${SUDO_USER:-root}}"; }
_ask_ok() { [ "${WASP_SEO_ASK:-0}" = 1 ] || { [ -t 0 ] && [ -t 1 ]; }; }
_usage() { sed -n '6,25p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
_clean() { printf '%s' "$1" | tr -d '\000-\037\177' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }

# ── wp-cli, in its own container (WASP_WP_CMD replaces it in tests) ──────────
_wp() {
  if [ -n "${WASP_WP_CMD:-}" ]; then
    # shellcheck disable=SC2086
    $WASP_WP_CMD "$@"; return
  fi
  if ! podman ps --filter 'name=^wordpress$' --filter status=running --format '{{.Names}}' 2>/dev/null | grep -qx wordpress; then
    echo "✗ The wordpress container is not running: doas rc-service wp-container start" >&2
    return 1
  fi
  _env=/etc/wordpress/wp.env; [ -r "$_env" ] || _env=/etc/wordpress/env
  _img=$(sed -n 's/^WPCLI_IMAGE=//p' /etc/wp-install/pinned.env 2>/dev/null | tr -d '"' | head -1)
  # Read-only when the code is locked (10.78). Words on purpose.
  # shellcheck disable=SC2046
  podman run --rm --network "container:wordpress" --user 33:33 \
    --env-file "$_env" -e WORDPRESS_DB_HOST=mariadb:3306 \
    -v "${SECRETS_DIR}:/var/www/private:ro" \
    $(/usr/local/bin/wasp-wp-run.sh --cli-mounts -- "$@" 2>/dev/null || echo "-v /home/wpuser/wp/html:/var/www/html") \
    "${_img:-docker.io/library/wordpress:cli}" wp --path=/var/www/html "$@"
}
_mu_ok() { [ -f "$MU" ] && grep -q 'wasp_seo_audit_print' "$MU" 2>/dev/null; }
_mu_note() {
  _mu_ok && return 0
  _warn "This site does not have WASP's search-engines plugin yet (11-wasp-seo.php)."
  _note "Saved; it takes effect once it does:  doas wasp-upgrade.sh apply"
}

# ── seo.ini ──────────────────────────────────────────────────────────────────
_get() { [ -r "$SEO_FILE" ] && sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$SEO_FILE" | tail -1 | tr -d '\r'; }
_perms() { chmod 0440 "$SEO_FILE" 2>/dev/null; chown "root:${WWW_GID}" "$SEO_FILE" 2>/dev/null || true; }
_set() {
  if [ ! -f "$SEO_FILE" ]; then
    mkdir -p "$SECRETS_DIR" || _die "cannot create ${SECRETS_DIR}"
    printf '; WASP search-engine settings. Data, not code. Read by 11-wasp-seo.php\n; (read-only) and written by wasp-seo.sh: change them with that.\n' > "$SEO_FILE" \
      || _die "cannot write ${SEO_FILE}"
  fi
  _t=$(mktemp) || _die "mktemp failed"
  awk -v k="$1" '$0 !~ "^[[:space:]]*" k "[[:space:]]*=" { print }' "$SEO_FILE" > "$_t"
  [ -n "$2" ] && printf '%s = %s\n' "$1" "$2" >> "$_t"
  cat "$_t" > "$SEO_FILE"; rm -f "$_t"; _perms
}
_b64()   { printf '%s' "$1" | base64 | tr -d '\n'; }
_unb64() { [ -n "$1" ] && printf '%s' "$1" | base64 -d 2>/dev/null; }
_sett()  { if [ -n "$2" ]; then _set "$1_b64" "$(_b64 "$2")"; else _set "$1_b64" ""; fi; }   # free text
_gett()  { _unb64 "$(_get "$1_b64")"; }

_https_ok() { printf '%s' "$1" | grep -qE '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?(/[A-Za-z0-9._~/%?=&+,:@!-]*)?$'; }
_D='(Mo|Tu|We|Th|Fr|Sa|Su)'
_hours_ok() { printf '%s' "$1" | grep -qE "^${_D}(-${_D})?(,${_D}(-${_D})?)* ([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-4]):[0-5][0-9]$"; }
_text_ok() { [ "${#1}" -le "${2:-120}" ]; }

# ── business details ─────────────────────────────────────────────────────────
_business_show() {
  _n=$(_gett business_name)
  echo "Business details (what Google reads from the front page)"
  printf '  %-10s %s\n' "type" "$(_get business_type | grep . || echo 'Organization (not set)')"
  printf '  %-10s %s\n' "name" "${_n:-(the site title)}"
  for _k in phone email country logo; do printf '  %-10s %s\n' "$_k" "$(_get "business_$_k")"; done
  for _k in street city region postcode; do printf '  %-10s %s\n' "$_k" "$(_gett "business_$_k")"; done
  _gett business_hours | sed 's/^/  hours      /'
  _gett business_same_as | sed 's/^/  profile    /'
  return 0
}
_ask() { # label current -> REPLY ("" keep, "-" clear)
  if [ -n "$2" ]; then printf '  %s [%s] (Enter keeps, - clears): ' "$1" "$2"; else printf '  %s (Enter to skip): ' "$1"; fi
  IFS= read -r REPLY || REPLY=""
}
_business_set() {
  _any=0; _hrs=""; _prf=""; _hset=0; _pset=0
  _name=""; _type=""; _phone=""; _email=""; _street=""; _city=""; _region=""; _pc=""; _cc=""; _logo=""
  _sn=0; _st=0; _sp=0; _se=0; _ss=0; _sc=0; _sr=0; _spc=0; _scc=0; _sl=0
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || _die "$1 needs a value"
    case "$1" in
      --name) _name="$2"; _sn=1 ;;     --type) _type="$2"; _st=1 ;;
      --phone) _phone="$2"; _sp=1 ;;   --email) _email="$2"; _se=1 ;;
      --street) _street="$2"; _ss=1 ;; --city) _city="$2"; _sc=1 ;;
      --region) _region="$2"; _sr=1 ;; --postcode) _pc="$2"; _spc=1 ;;
      --country) _cc="$2"; _scc=1 ;;   --logo) _logo="$2"; _sl=1 ;;
      --hours) _hrs="${_hrs}${_hrs:+
}$2"; _hset=1 ;;
      --profile) _prf="${_prf}${_prf:+
}$2"; _pset=1 ;;
      *) _die "unknown option: $1" ;;
    esac
    _any=1; shift 2
  done
  if [ "$_any" = 0 ]; then
    _ask_ok || _die "Nothing to set. Example: wasp-seo.sh business set --name \"Corner Bakery\" --phone \"+1 555 0100\""
    echo ""
    echo "  Business details, as Google shows them. Enter keeps what is there; - clears it."
    _ask "Name" "$(_gett business_name)";           [ -n "$REPLY" ] && { _name="$REPLY"; _sn=1; }
    echo "  Type: Organization, LocalBusiness, or a kind of one: Restaurant, Dentist, LegalService,"
    echo "  AccountingService, MedicalClinic, Store, AutoRepair, Plumber, RealEstateAgent, Church, NGO..."
    _ask "Type" "$(_get business_type)";            [ -n "$REPLY" ] && { _type="$REPLY"; _st=1; }
    _ask "Phone (+1 555 010 0100)" "$(_get business_phone)"; [ -n "$REPLY" ] && { _phone="$REPLY"; _sp=1; }
    _ask "Public email" "$(_get business_email)";   [ -n "$REPLY" ] && { _email="$REPLY"; _se=1; }
    _ask "Street address" "$(_gett business_street)"; [ -n "$REPLY" ] && { _street="$REPLY"; _ss=1; }
    _ask "City" "$(_gett business_city)";           [ -n "$REPLY" ] && { _city="$REPLY"; _sc=1; }
    _ask "State or region" "$(_gett business_region)"; [ -n "$REPLY" ] && { _region="$REPLY"; _sr=1; }
    _ask "ZIP or postcode" "$(_gett business_postcode)"; [ -n "$REPLY" ] && { _pc="$REPLY"; _spc=1; }
    _ask "Country, two letters (US)" "$(_get business_country)"; [ -n "$REPLY" ] && { _cc="$REPLY"; _scc=1; }
    _ask "Opening hours, ';' between (Mo-Fr 09:00-17:00; Sa 10:00-14:00)" "$(_gett business_hours | tr '\n' ';' | sed 's/;$//; s/;/; /g')"
    [ -n "$REPLY" ] && { _hrs=$(printf '%s' "$REPLY" | tr ';' '\n' | sed 's/^ *//; s/ *$//' | grep .); _hset=1; [ "$REPLY" = - ] && _hrs=-; }
    _ask "Logo, https URL (Enter: the theme's logo)" "$(_get business_logo)"; [ -n "$REPLY" ] && { _logo="$REPLY"; _sl=1; }
    _ask "Profiles: Facebook, LinkedIn... URLs separated by spaces" "$(_gett business_same_as | tr '\n' ' ' | sed 's/ $//')"
    [ -n "$REPLY" ] && { _prf=$(printf '%s' "$REPLY" | tr ' ' '\n' | grep .); _pset=1; [ "$REPLY" = - ] && _prf=-; }
  fi
  # Check everything before writing anything.
  _cl() { if [ "$1" = - ]; then echo ""; else _clean "$1"; fi; }
  [ "$_sn" = 1 ] && { _name=$(_cl "$_name"); _text_ok "$_name" || _die "the name is longer than 120 characters"; }
  [ "$_st" = 1 ] && { _type=$(_cl "$_type"); [ -z "$_type" ] || printf '%s' "$_type" | grep -qE '^[A-Z][A-Za-z]{2,49}$' \
      || _die "'${_type}' is not a schema.org type (one word, capitalised: LocalBusiness, Restaurant, Dentist)"; }
  [ "$_sp" = 1 ] && { _phone=$(_cl "$_phone"); [ -z "$_phone" ] || printf '%s' "$_phone" | grep -qE '^[+0-9 ().-]{5,30}$' \
      || _die "'${_phone}' is not a phone number (digits, spaces, + ( ) . -)"; }
  [ "$_se" = 1 ] && { _email=$(_cl "$_email"); [ -z "$_email" ] || printf '%s' "$_email" | grep -qE '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$' \
      || _die "'${_email}' is not an email address"; }
  [ "$_ss" = 1 ] && { _street=$(_cl "$_street"); _text_ok "$_street" || _die "the street is longer than 120 characters"; }
  [ "$_sc" = 1 ] && { _city=$(_cl "$_city"); _text_ok "$_city" || _die "the city is longer than 120 characters"; }
  [ "$_sr" = 1 ] && { _region=$(_cl "$_region"); _text_ok "$_region" || _die "the region is longer than 120 characters"; }
  [ "$_spc" = 1 ] && { _pc=$(_cl "$_pc"); _text_ok "$_pc" 20 || _die "the postcode is longer than 20 characters"; }
  [ "$_scc" = 1 ] && { _cc=$(_cl "$_cc" | tr 'a-z' 'A-Z'); [ -z "$_cc" ] || printf '%s' "$_cc" | grep -qE '^[A-Z]{2}$' \
      || _die "'${_cc}' is not a two-letter country code (US, CA, GB)"; }
  [ "$_sl" = 1 ] && { _logo=$(_cl "$_logo"); [ -z "$_logo" ] || _https_ok "$_logo" || _die "'${_logo}' is not an https URL"; }
  if [ "$_hset" = 1 ] && [ "$_hrs" != - ]; then
    _bad_h=$(printf '%s\n' "$_hrs" | while IFS= read -r _h; do [ -z "$_h" ] || _hours_ok "$_h" || echo "$_h"; done)  # subshell-ok: only prints
    [ -z "$_bad_h" ] || _die "'$(printf '%s' "$_bad_h" | head -1)' is not opening hours: days Mo Tu We Th Fr Sa Su, then HH:MM-HH:MM (Mo-Fr 09:00-17:00)"
  fi
  if [ "$_pset" = 1 ] && [ "$_prf" != - ]; then
    _bad_p=$(printf '%s\n' "$_prf" | while IFS= read -r _u; do [ -z "$_u" ] || _https_ok "$_u" || echo "$_u"; done)  # subshell-ok: only prints
    [ -z "$_bad_p" ] || _die "'$(printf '%s' "$_bad_p" | head -1)' is not an https URL"
  fi
  [ "$_sn" = 1 ] && _sett business_name "$_name"
  [ "$_st" = 1 ] && _set business_type "$_type"
  [ "$_sp" = 1 ] && _set business_phone "$_phone"
  [ "$_se" = 1 ] && _set business_email "$_email"
  [ "$_ss" = 1 ] && _sett business_street "$_street"
  [ "$_sc" = 1 ] && _sett business_city "$_city"
  [ "$_sr" = 1 ] && _sett business_region "$_region"
  [ "$_spc" = 1 ] && _sett business_postcode "$_pc"
  [ "$_scc" = 1 ] && _set business_country "$_cc"
  [ "$_sl" = 1 ] && _set business_logo "$_logo"
  [ "$_hset" = 1 ] && { [ "$_hrs" = - ] && _sett business_hours "" || _sett business_hours "$_hrs"; }
  [ "$_pset" = 1 ] && { [ "$_prf" = - ] && _sett business_same_as "" || _sett business_same_as "$_prf"; }
  _ok "Business details saved. Google reads them from the front page; check them with"
  _note "https://search.google.com/test/rich-results  (the site's address)"
  _mu_note
}

# ── redirects ────────────────────────────────────────────────────────────────
# One per line: code<TAB>from<TAB>to. From is a path on this site without a
# trailing slash; Apache matches it with or without one, in any case.
_R_BEGIN="# BEGIN WASP SEO redirects -- written by wasp-seo.sh; change them with it, not here"
_R_END="# END WASP SEO redirects"
TAB=$(printf '\t')
_dom_re() { printf '%s' "${DOMAIN#www.}" | sed 's/\./\\./g'; }
# A path on this site: its own address stripped, a trailing slash dropped.
_from_norm() {
  _p="$1"
  [ -n "$DOMAIN" ] && _p=$(printf '%s' "$_p" | sed -E "s#^https?://(www\.)?$(_dom_re)(:[0-9]+)?##I")
  case "$_p" in /*) : ;; *) _p="/$_p" ;; esac
  [ "$_p" != / ] && _p="${_p%/}"
  printf '%s' "$_p"
}
_from_why() { # empty when fine
  _p="$1"
  case "$_p" in *\?*) echo "has a query string (?...): Apache's redirects match the path only"; return ;; esac
  # A length test, not a {1,300} repeat: musl's regex refuses counts over 255.
  [ "${#_p}" -le 300 ] || { echo "is longer than 300 characters"; return; }
  printf '%s' "$_p" | grep -qE '^/[A-Za-z0-9._~/-]+$' || { echo "is not a plain path (letters, digits, . _ ~ / - only)"; return; }
  case "$_p" in
    /wp-admin*|/wp-login.php*|/wp-json*|/wp-content*|/wp-includes*|/xmlrpc.php*|/wp-cron.php*|/wp-sitemap*|/robots.txt)
      echo "is WordPress's own address"; return ;;
  esac
  [ -n "${WP_ADMIN_SLUG:-}" ] && case "$_p" in "/${WP_ADMIN_SLUG}"|"/${WP_ADMIN_SLUG}"/*) echo "is the login address"; return ;; esac
  return 0
}
_to_why() {
  [ "${#1}" -le 500 ] || { echo "is longer than 500 characters"; return; }
  printf '%s' "$1" | grep -qE '^(/|https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/|$))[A-Za-z0-9._~/%?=&#+,:;@!-]*$' \
    || echo "is not a path on this site or an http(s) address of plain characters"
}
# Where a target lands on this site, as a 'from' would be written; empty if elsewhere.
_to_path() {
  case "$1" in
    /*) _q="${1%%[?#]*}" ;;
    *) [ -n "$DOMAIN" ] || return 0
       _q=$(printf '%s' "$1" | sed -nE "s#^https?://(www\.)?$(_dom_re)(:[0-9]+)?(/[^?#]*)?.*#\3#Ip"); [ -n "$_q" ] || _q=/ ;;
  esac
  [ "$_q" != / ] && _q="${_q%/}"
  printf '%s' "$_q"
}
_r_list() { [ -r "$REDIRECTS" ] && grep -v '^#' "$REDIRECTS" | grep "$TAB"; return 0; }
_r_target_of() { _r_list | awk -F'\t' -v f="$1" 'tolower($2) == tolower(f) { print $3; exit }'; }
# 0 if adding from->to would send a visitor round in a circle.
_r_loops() {
  _f=$(printf '%s' "$1" | tr 'A-Z' 'a-z'); _n=$(_to_path "$2" | tr 'A-Z' 'a-z'); _hops=0
  while [ -n "$_n" ] && [ "$_hops" -lt 25 ]; do
    [ "$_n" = "$_f" ] && return 0
    _nx=$(_r_target_of "$_n"); [ -n "$_nx" ] || return 1
    _n=$(_to_path "$_nx" | tr 'A-Z' 'a-z'); _hops=$((_hops + 1))
  done
  [ "$_hops" -ge 25 ]
}
_r_put() { # code from to: validated already; replaces a rule for the same path
  mkdir -p "$(dirname "$REDIRECTS")"
  _t=$(mktemp) || _die "mktemp failed"
  { printf '# WASP redirects: code<TAB>old path<TAB>new address. Change with wasp-seo.sh redirect.\n'
    _r_list | awk -F'\t' -v f="$2" 'tolower($2) != tolower(f)'
    printf '%s\t%s\t%s\n' "$1" "$2" "$3"; } > "$_t"
  cat "$_t" > "$REDIRECTS"; rm -f "$_t"; chmod 0644 "$REDIRECTS" 2>/dev/null
}
_r_block() {
  echo "$_R_BEGIN"
  _r_list | while IFS="$TAB" read -r _c _f _t; do  # subshell-ok: only prints
    _re=$(printf '%s' "$_f" | sed 's/\./\\./g')
    if [ "$_c" = 410 ]; then
      printf 'RedirectMatch 410 "(?i)^%s/?$"\n' "$_re"
    else
      case "$_t" in /*) _t="https://${DOMAIN}${_t}" ;; esac
      printf 'RedirectMatch %s "(?i)^%s/?$" "%s"\n' "$_c" "$_re" "$_t"
    fi
  done
  echo "$_R_END"
}
_r_current_block() { [ -r "$APACHE_CONF" ] && awk -v b="$_R_BEGIN" -v e="$_R_END" '$0 == b { on = 1 } on { print } $0 == e { on = 0 }' "$APACHE_CONF"; }
_r_in_step() { [ "$(_r_current_block)" = "$(_r_block)" ] || { [ -z "$(_r_list)" ] && [ -z "$(_r_current_block)" ]; }; }
_apache_test()   { ${WASP_APACHE_TEST:-podman exec wordpress apache2ctl -t} >/dev/null 2>&1; }
_apache_reload() {
  ${WASP_APACHE_RELOAD:-podman exec wordpress apache2ctl -k graceful} >/dev/null 2>&1 && return 0
  podman restart wordpress >/dev/null 2>&1
}
_r_apply() {
  [ -n "$DOMAIN" ] || _die "WP_DOMAIN is not set (/etc/wp-install/vars.sh): redirects need the site's address"
  [ -f "$APACHE_CONF" ] || _die "${APACHE_CONF} not found"
  _nb=$(grep -cxF "$_R_BEGIN" "$APACHE_CONF") || _nb=0
  _ne=$(grep -cxF "$_R_END" "$APACHE_CONF") || _ne=0
  if [ "$_nb" != "$_ne" ] || [ "$_nb" -gt 1 ]; then
    _die "${APACHE_CONF} has a damaged redirects block (${_nb} begin, ${_ne} end lines); remove its lines by hand, then: wasp-seo.sh redirect apply"
  fi
  if _r_in_step; then _ok "Apache already serves these redirects"; return 0; fi
  _blk=$(mktemp); _new=$(mktemp)
  [ -n "$(_r_list)" ] && _r_block > "$_blk"
  awk -v b="$_R_BEGIN" -v e="$_R_END" -v blk="$_blk" '
    $0 == b { skip = 1; next } skip && $0 == e { skip = 0; next } skip { next } { print }
    END { while ((getline l < blk) > 0) print l }' "$APACHE_CONF" > "$_new"
  rm -f "$_blk"
  _bak="${APACHE_CONF}.bak-seo-$(date -u +%Y%m%d%H%M%S)"
  cp -p "$APACHE_CONF" "$_bak"
  cat "$_new" > "$APACHE_CONF"; rm -f "$_new"     # in place: the container has this file by inode
  if ! _apache_test; then
    cat "$_bak" > "$APACHE_CONF"
    _die "Apache refused the redirects; the previous file is back and nothing changed"
  fi
  ls -1t "${APACHE_CONF}".bak-seo-* 2>/dev/null | tail -n +6 | while IFS= read -r _o; do rm -f "$_o"; done  # subshell-ok: one line, no counter
  if _apache_reload; then _ok "Apache serves $(_r_list | grep -c .) redirect(s)"
  else _bad "Apache did not reload: doas podman restart wordpress"; return 1; fi
  _ev seo.redirects low "Redirects changed: $(_r_list | grep -c .)" count="$(_r_list | grep -c .)" by="$(_by)"
}
_http() { # path -> "code location"
  if command -v curl >/dev/null 2>&1; then
    curl -s -o /dev/null -m 15 -H "Host: ${DOMAIN:-localhost}" -H "X-Forwarded-Proto: https" \
      -w '%{http_code} %{redirect_url}' "${LOCAL_URL}$1" 2>/dev/null
  else
    wget -S -q -O /dev/null -T 15 --max-redirect=0 --header="Host: ${DOMAIN:-localhost}" "${LOCAL_URL}$1" 2>&1 \
      | awk '/^  HTTP\//{c=$2} /^  Location:/{l=$2} END{print c, l}'
  fi
}
_redirect() {
  _sub="${1:-list}"; [ $# -gt 0 ] && shift
  case "$_sub" in
    list)
      if [ -z "$(_r_list)" ]; then echo "No redirects."; return 0; fi
      _r_list | while IFS="$TAB" read -r _c _f _t; do  # subshell-ok: only prints
        if [ "$_c" = 410 ]; then printf '  %s  %s  (gone)\n' "$_c" "$_f"
        else
          printf '  %s  %s  ->  %s\n' "$_c" "$_f" "$_t"
          _tp=$(_to_path "$_t"); [ -n "$_tp" ] && [ -n "$(_r_target_of "$_tp")" ] && printf '       ⚠ a chain: %s is itself redirected\n' "$_tp"
        fi
      done
      _r_in_step || _warn "Apache is not serving this list yet:  doas wasp-seo.sh redirect apply" ;;
    add|gone)
      _code=301
      if [ "$_sub" = gone ]; then
        [ $# -ge 1 ] || _die "Usage: wasp-seo.sh redirect gone <old-path>"; _from="$1"; _to=""; _code=410; shift
      else
        if [ $# -lt 2 ]; then
          _ask_ok || _die "Usage: wasp-seo.sh redirect add <old-path> <new-path-or-url> [--code 301|302|307|308]"
          printf '  Old address, the path on this site (/old-page): '; IFS= read -r _from || _from=""
          printf '  Where it goes now (/new-page, or https://...): '; IFS= read -r _to || _to=""
        else
          _from="$1"; _to="$2"; shift 2
        fi
        while [ $# -gt 0 ]; do
          case "$1" in
            --code) [ $# -ge 2 ] || _die "--code needs 301, 302, 307 or 308"; _code="$2"; shift 2 ;;
            *) _die "unknown option: $1" ;;
          esac
        done
        case "$_code" in 301|302|307|308) : ;; *) _die "--code must be 301 (moved for good), 302, 307 or 308" ;; esac
      fi
      _from=$(_from_norm "$(_clean "$_from")")
      _why=$(_from_why "$_from"); [ -z "$_why" ] || _die "'${_from}' ${_why}"
      if [ "$_code" != 410 ]; then
        _to=$(_clean "$_to")
        _why=$(_to_why "$_to"); [ -z "$_why" ] || _die "'${_to}' ${_why}"
        _r_loops "$_from" "$_to" && _die "${_from} -> ${_to} would send visitors round in a circle"
      fi
      _r_put "$_code" "$_from" "$_to"
      if [ "$_code" = 410 ]; then _ok "${_from} answers 410: gone for good, search engines drop it"
      else _ok "${_from} -> ${_to} (${_code})"; fi
      _tp=$(_to_path "$_to"); [ -n "$_tp" ] && [ -n "$(_r_target_of "$_tp")" ] \
        && _warn "${_tp} is itself redirected: visitors take two hops. Point ${_from} at the final address."
      _r_apply ;;
    remove)
      [ $# -ge 1 ] || _die "Usage: wasp-seo.sh redirect remove <old-path>"
      _from=$(_from_norm "$(_clean "$1")")
      [ -n "$(_r_target_of "$_from")" ] || [ "$(_r_list | awk -F'\t' -v f="$_from" 'tolower($2) == tolower(f)' | grep -c .)" -gt 0 ] \
        || _die "No redirect for ${_from} (wasp-seo.sh redirect list)"
      _t=$(mktemp); { printf '# WASP redirects: code<TAB>old path<TAB>new address. Change with wasp-seo.sh redirect.\n'
        _r_list | awk -F'\t' -v f="$_from" 'tolower($2) != tolower(f)'; } > "$_t"
      cat "$_t" > "$REDIRECTS"; rm -f "$_t"
      _ok "Removed the redirect for ${_from}"
      _r_apply ;;
    apply) _r_apply ;;
    import) _import "$@" ;;
    *) _usage ;;
  esac
}
# Redirects the old plugins hold, through 11-wasp-seo.php.
_import() {
  _yes=0; [ "${1:-}" = --yes ] && _yes=1
  _mu_ok || _die "This site does not have 11-wasp-seo.php yet:  doas wasp-upgrade.sh apply"
  _raw=$(_wp eval 'wasp_seo_old_redirects_print();' 2>/dev/null | sed -n '/^WASP-SEO-REDIRECTS$/,$p' | sed 1d)
  if [ -z "$_raw" ]; then _info "No redirects in Redirection, Rank Math or Yoast."; return 0; fi
  _add=0; _same=0; _skip=0; _skipped=""
  _f=$(mktemp)
  printf '%s\n' "$_raw" > "$_f"
  if [ "$_yes" != 1 ] && _ask_ok; then
    echo "  Found $(grep -c '^redirect' "$_f") redirect(s) to bring over ($(grep -c '^skipped' "$_f") that cannot be)."
    printf '  Type IMPORT to add them to Apache: '; IFS= read -r _a || _a=""
    [ "$(printf '%s' "$_a" | tr -d ' ')" = IMPORT ] || { rm -f "$_f"; echo "  Nothing changed."; return 0; }
  fi
  while IFS="$TAB" read -r _k _a _b _c _s; do
    if [ "$_k" = skipped ]; then
      _skip=$((_skip + 1)); _skipped="${_skipped}     ${_a}: ${_b} (${_c})
"; continue
    fi
    _code="$_a"; _from=$(_from_norm "$_b"); _to="$_c"; [ "$_to" = - ] && _to=""
    case "$_code" in 301|302|307|308) : ;; 410) _to="" ;; *) _code=301 ;; esac
    _why=$(_from_why "$_from")
    [ -z "$_why" ] && [ "$_code" != 410 ] && _why=$(_to_why "$_to")
    if [ -z "$_why" ] && [ "$_code" != 410 ] && _r_loops "$_from" "$_to"; then _why="would loop"; fi
    if [ -n "$_why" ]; then
      _skip=$((_skip + 1)); _skipped="${_skipped}     ${_s}: ${_from} (${_why})
"; continue
    fi
    if [ -n "$(_r_list | awk -F'\t' -v f="$_from" 'tolower($2) == tolower(f)')" ]; then _same=$((_same + 1)); continue; fi
    _r_put "$_code" "$_from" "$_to"; _add=$((_add + 1))
  done < "$_f"
  rm -f "$_f"
  _ok "Brought over ${_add} redirect(s)$([ "$_same" -gt 0 ] && echo "; ${_same} already here, kept as they are")"
  if [ "$_skip" -gt 0 ]; then
    _warn "${_skip} could not come over; set them by hand if they still matter:"
    printf '%s' "$_skipped" | head -20
  fi
  [ "$_add" -gt 0 ] && _r_apply
  return 0
}

# ── the check ────────────────────────────────────────────────────────────────
_SEO_SLUGS="wordpress-seo wordpress-seo-premium seo-by-rank-math seo-by-rank-math-pro all-in-one-seo-pack all-in-one-seo-pack-pro wp-seopress wp-seopress-pro autodescription slim-seo redirection"
_audit() { _wp eval 'if (function_exists("wasp_seo_audit_print")) { wasp_seo_audit_print(); } else { echo "WASP-SEO-MISSING\n"; }' 2>/dev/null \
             | sed -n '/^WASP-SEO-\(AUDIT\|MISSING\)$/,$p'; }
_a() { printf '%s\n' "$_A" | sed -n "s/^$1 //p" | head -1; }
_check() {
  _quiet=0; _notify=0
  for _o in "$@"; do case "$_o" in --quiet) _quiet=1 ;; --notify) _notify=1 ;; --after-import) : ;; *) _die "unknown option: $_o" ;; esac; done
  _A=$(_audit)
  case "$_A" in
    WASP-SEO-AUDIT*) : ;;
    WASP-SEO-MISSING*) _die "This site does not have 11-wasp-seo.php yet:  doas wasp-upgrade.sh apply" ;;
    *) _die "Could not ask WordPress (is it running?  doas wp-health-check.sh)" ;;
  esac
  _rc=0; _out=$(mktemp)
  {
    echo ""
    echo "Search engines  (${DOMAIN:-this site})"
    echo "━━━━━━━━━━━━━━"
    if [ "$(_a indexing)" = discouraged ]; then
      _bad "WordPress is set to DISCOURAGE search engines (Settings > Reading): the site is hidden from Google."
      _note "Usual after a move from a staging copy. Fix:  doas wasp-seo.sh indexing on"
      _rc=2
    else
      _ok "Search engines may index the site"
    fi
    _pl=$(_a plugin)
    if [ -n "$_pl" ] && [ "$_pl" != none ]; then
      _warn "${_pl} is active and in charge; WASP adds nothing while it is."
      _note "To hand over (redirects come with it, it is only deactivated):  doas wasp-seo.sh switch"
      [ "$_rc" -lt 1 ] && _rc=1
    fi
    _sm=$(_http /wp-sitemap.xml | awk '{print $1}')
    if [ "$(_a sitemaps)" != on ]; then
      if [ -n "$_pl" ] && [ "$_pl" != none ]; then _info "WordPress's sitemap is off (${_pl} publishes its own)"
      else _bad "WordPress's sitemap is switched off, and nothing else publishes one"; _rc=2; fi
    elif [ "$_sm" = 200 ]; then _ok "Sitemap: /wp-sitemap.xml answers"
    else _warn "Sitemap: /wp-sitemap.xml answered '${_sm:-nothing}'"; [ "$_rc" -lt 1 ] && _rc=1; fi
    if [ "$_pl" = none ] || [ -z "$_pl" ]; then
      _old=$(_http /sitemap_index.xml)
      case "$_old" in 301*wp-sitemap.xml*) _ok "Old sitemap addresses (sitemap_index.xml...) lead to it" ;; esac
    fi
    _p=$(_a pages); _m=$(_a missing_desc); _d=$(_a dup_titles); _n=$(_a noindex)
    printf '%s\n' "$_A" | sed -n 's/^carried \([0-9]*\) \(.*\)$/\1 \2/p' | while read -r _cn _cs; do  # subshell-ok: only prints
      _info "Carried over from ${_cs}: ${_cn} page(s)' titles or descriptions"; done
    if [ "${_m:-0}" -gt 0 ]; then
      _warn "${_m} of ${_p} page(s) have no description (Google writes its own from the page):"
      printf '%s\n' "$_A" | sed -n 's/^missing [0-9]* /       /p' | head -5
      [ "$_m" -gt 5 ] && _note "  ... and $((_m - 5)) more. Each page's \"Search & sharing\" box, in the editor."
    else
      _ok "Every page has a description (${_p:-0} pages)"
    fi
    if [ "${_d:-0}" -gt 0 ]; then
      _warn "${_d} title(s) used by more than one page (Google may show only one):"
      printf '%s\n' "$_A" | sed -n 's/^dup \([0-9,]*\) \(.*\)$/       "\2"  (IDs \1)/p' | head -5
    fi
    [ "${_n:-0}" -gt 0 ] && _info "${_n} page(s) kept out of search results on purpose"
    [ "$(_a home_desc)" = no ] && _warn "The front page has no description:  doas wasp-seo.sh home --description \"...\""
    [ "$(_a business)" = set ] && _ok "Business details set" \
      || _warn "No business details (name, phone, address, hours) for Google:  doas wasp-seo.sh business set"
    _or=$(_a old_redirects | awk '{print $1}')
    if [ "${_or:-0}" -gt 0 ]; then
      _warn "${_or} redirect(s) in an old plugin's tables; they stop when it is removed:"
      _note "doas wasp-seo.sh switch   (or: redirect import)"
    fi
    _nr=$(_r_list | grep -c .)
    if [ "$_nr" -gt 0 ]; then
      if _r_in_step; then _ok "${_nr} redirect(s), answered by Apache"
      else _warn "${_nr} redirect(s) saved but not in Apache:  doas wasp-seo.sh redirect apply"; [ "$_rc" -lt 1 ] && _rc=1; fi
    fi
    echo ""
    echo "  Search Console: verify with a DNS TXT record; submit https://${DOMAIN:-<site>}/wp-sitemap.xml"
  } > "$_out"
  [ "$_quiet" = 1 ] || cat "$_out"
  mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR" 2>/dev/null
  { printf 'at=%s\nindexing=%s\nplugin=%s\npages=%s\nmissing_desc=%s\ndup_titles=%s\nnoindex=%s\nsitemap=%s\nbusiness=%s\nold_redirects=%s\nredirects=%s\n' \
      "$(date +%s)" "$(_a indexing)" "$(_a plugin)" "${_p:-0}" "${_m:-0}" "${_d:-0}" "${_n:-0}" "${_sm:-none}" "$(_a business)" "${_or:-0}" "$(_r_list | grep -c .)"
  } > "$STATE_DIR/last-check"
  if [ "$(_a indexing)" = discouraged ]; then
    _ev seo.indexing medium "Search engines are discouraged: the site is hidden from Google" indexing=discouraged
    [ "$_notify" = 1 ] && [ -x "$NOTIFY" ] && "$NOTIFY" wasp-seo "${DOMAIN:-This site} is hidden from search engines" "$_out" >/dev/null 2>&1
  fi
  rm -f "$_out"
  return "$_rc"
}

_indexing() {
  case "${1:-status}" in
    on)
      _wp option update blog_public 1 >/dev/null 2>&1 || _die "Could not change it (is WordPress running?)"
      [ "$(_wp option get blog_public 2>/dev/null)" = 1 ] || _die "WordPress did not take the change"
      _ok "Search engines may index the site (Settings > Reading)"
      _note "Then submit the sitemap in Search Console: https://${DOMAIN:-<site>}/wp-sitemap.xml"
      _ev seo.indexing low "Search engines allowed" indexing=public by="$(_by)" ;;
    off)
      if _ask_ok; then
        echo "  This hides the whole site from Google, Bing and the rest. Right for a staging copy only."
        printf '  Type HIDE to continue: '; IFS= read -r _a || _a=""
        [ "$(printf '%s' "$_a" | tr -d ' ')" = HIDE ] || { echo "  Nothing changed."; return 0; }
      fi
      _wp option update blog_public 0 >/dev/null 2>&1 || _die "Could not change it"
      _warn "Search engines are now DISCOURAGED: the site will drop out of search results"
      _ev seo.indexing medium "Search engines discouraged" indexing=discouraged by="$(_by)" ;;
    status)
      case "$(_wp option get blog_public 2>/dev/null)" in
        0) echo "indexing: DISCOURAGED (hidden from search engines)" ;;
        '') echo "indexing: unknown (could not ask WordPress)" ;;
        *) echo "indexing: allowed" ;;
      esac ;;
    *) _usage ;;
  esac
}

_switch() {
  _yes=0; [ "${1:-}" = --yes ] && _yes=1
  _mu_ok || _die "This site does not have 11-wasp-seo.php yet:  doas wasp-upgrade.sh apply"
  _act=$(_wp plugin list --status=active --field=name 2>/dev/null) || _die "Could not ask WordPress which plugins are active"
  _off=""
  for _s in $_SEO_SLUGS; do printf '%s\n' "$_act" | grep -qx "$_s" && _off="${_off} ${_s}"; done
  _off="${_off# }"
  if [ -z "$_off" ]; then
    _ok "No SEO or redirect plugin is active: WASP is already in charge."
    _import --yes
    return 0
  fi
  echo ""
  echo "  This will:"
  echo "    1. bring their redirects over to Apache"
  echo "    2. deactivate: ${_off}   (not deleted: their data stays, and so do their settings)"
  echo "    3. check the result"
  echo "  WASP then serves the titles and descriptions they had, from the same database."
  if [ "$_yes" != 1 ]; then
    _ask_ok || _die "Add --yes to run it without a terminal"
    printf '  Type SWITCH to go ahead: '; IFS= read -r _a || _a=""
    [ "$(printf '%s' "$_a" | tr -d ' ')" = SWITCH ] || { echo "  Nothing changed."; return 0; }
  fi
  _import --yes
  # shellcheck disable=SC2086
  if _wp plugin deactivate $_off >/dev/null 2>&1; then _ok "Deactivated: ${_off}"
  else _bad "Could not deactivate ${_off}: wp-admin > Plugins"; return 1; fi
  _ev seo.switch low "SEO plugins handed over to WASP: ${_off}" plugins="${_off}" by="$(_by)"
  _note "Reactivate one if anything is missing:  doas wp-plugins.sh __wp plugin activate <name>"
  _check || true
}

_status() {
  echo ""
  echo "Search engines  (${SEO_FILE})"
  echo "━━━━━━━━━━━━━━"
  _business_show | sed 's/^/  /'
  echo ""
  printf '    %-14s %s\n' "share image" "$(_get share_image | grep . || echo '(featured image, else the site icon)')"
  _hs=$(_gett home_title); _hd=$(_gett home_description)
  printf '    %-14s %s\n' "home title" "${_hs:-(the front page's own)}" "home desc" "${_hd:-(the front page's own)}"
  printf '    %-14s %s\n' "separator" "$(_get separator | grep . || echo '(WordPress, or the old plugin)')"
  printf '    %-14s %s\n' "attachments" "$(_get attachment_pages | grep . || echo redirect) (attachment pages)"
  printf '    %-14s %s\n' "redirects" "$(_r_list | grep -c .)"
  if [ -r "$STATE_DIR/last-check" ]; then
    _lc=$(sed -n 's/^at=//p' "$STATE_DIR/last-check")
    printf '    %-14s %s, indexing %s, %s page(s) without a description\n' "last check" \
      "$(date -d "@${_lc}" '+%Y-%m-%d %H:%M' 2>/dev/null || echo "$_lc")" \
      "$(sed -n 's/^indexing=//p' "$STATE_DIR/last-check")" "$(sed -n 's/^missing_desc=//p' "$STATE_DIR/last-check")"
  fi
  echo ""
  _mu_ok && _ok "WordPress applies these (11-wasp-seo.php)" || _mu_note
}

case "${1:-status}" in
  status) _status ;;
  check) shift; _check "$@" ;;
  indexing) shift; _indexing "$@" ;;
  business)
    shift
    case "${1:-show}" in
      show) _business_show ;;
      set) shift; _business_set "$@" ;;
      clear)
        for _k in business_type business_phone business_email business_country business_logo; do _set "$_k" ""; done
        for _k in name street city region postcode hours same_as; do _sett "business_$_k" ""; done
        _ok "Business details cleared: Google sees the site's name and logo only" ;;
      *) _usage ;;
    esac ;;
  share-image)
    shift; _v="${1:-}"
    case "$_v" in
      clear) _set share_image ""; _ok "Shared links without a featured image use the site icon" ;;
      /wp-content/uploads/*)
        printf '%s' "$_v" | grep -qE '^/wp-content/uploads/[A-Za-z0-9._~/-]+\.(jpe?g|png|webp|gif)$' || _die "'${_v}' is not an image in uploads"
        [ -f "${HTML}${_v}" ] || _warn "There is no ${_v} on this site yet"
        _set share_image "$_v"; _ok "Shared links without a featured image show ${_v}" ;;
      https://*) _https_ok "$_v" || _die "'${_v}' is not an https URL"; _set share_image "$_v"; _ok "Shared links without a featured image show ${_v}" ;;
      *) _die "Usage: wasp-seo.sh share-image <https-url|/wp-content/uploads/...>|clear  (1200x630 works everywhere)" ;;
    esac
    _mu_note ;;
  home)
    shift
    if [ "${1:-}" = clear ]; then _sett home_title ""; _sett home_description ""; _ok "Front page: its own title and description again"; exit 0; fi
    _ht=""; _hd=""; _hts=0; _hds=0
    while [ $# -gt 0 ]; do
      [ $# -ge 2 ] || _die "$1 needs some text"
      case "$1" in --title) _ht="$2"; _hts=1 ;; --description) _hd="$2"; _hds=1 ;; *) _die "unknown option: $1" ;; esac
      shift 2
    done
    if [ "$_hts" = 0 ] && [ "$_hds" = 0 ]; then
      _ask_ok || _die "Usage: wasp-seo.sh home [--title T] [--description D]"
      _ask "Front page title in search results" "$(_gett home_title)"; [ -n "$REPLY" ] && { _ht="$REPLY"; _hts=1; }
      _ask "Front page description (about 155 characters)" "$(_gett home_description)"; [ -n "$REPLY" ] && { _hd="$REPLY"; _hds=1; }
    fi
    [ "$_ht" = - ] && _ht=""; [ "$_hd" = - ] && _hd=""
    _ht=$(_clean "$_ht"); _hd=$(_clean "$_hd")
    _text_ok "$_ht" 200 || _die "the title is longer than 200 characters"
    _text_ok "$_hd" 500 || _die "the description is longer than 500 characters"
    [ "$_hts" = 1 ] && _sett home_title "$_ht"
    [ "$_hds" = 1 ] && _sett home_description "$_hd"
    _ok "Front page title and description saved"
    [ "${#_hd}" -gt 160 ] && _note "Google shows about 155 characters of the description; the rest is cut."
    _mu_note ;;
  separator)
    shift
    case "${1:-}" in
      dash|ndash|mdash|pipe|middot|bull|tilde|laquo|raquo|colon|star) _set separator "$1"; _ok "Title separator: $1" ;;
      clear) _set separator ""; _ok "Title separator: WordPress's (or the old plugin's)" ;;
      *) _die "Usage: wasp-seo.sh separator dash|ndash|mdash|pipe|middot|bull|tilde|laquo|raquo|colon|star|clear" ;;
    esac ;;
  attachment-pages)
    shift
    case "${1:-}" in
      redirect) _set attachment_pages ""; _ok "Attachment pages lead to the file itself" ;;
      keep) _set attachment_pages keep; _ok "Attachment pages kept (each image has its own page)" ;;
      *) _die "Usage: wasp-seo.sh attachment-pages redirect|keep" ;;
    esac ;;
  redirect) shift; _redirect "$@" ;;
  switch) shift; _switch "$@" ;;
  -h|--help|help) _usage ;;
  *) _usage ;;
esac
