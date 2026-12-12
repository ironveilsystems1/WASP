#!/bin/sh
# =============================================================================
# wp-downloads.sh — files the site hands out through a form (WASP 10.37)
# =============================================================================
#
#   wp-downloads.sh list                  the files offered, and whether the
#                                         folder is closed to direct requests
#   wp-downloads.sh add <file> [--as N]   offer a file (copied in, renamed to N)
#   wp-downloads.sh form <name>           the HTML for a form that hands it out
#   wp-downloads.sh remove <name>         stop offering it
#   wp-downloads.sh check                 prove a file cannot be fetched
#                                         without the form
#
# The job a plugin like Gravity Forms is often installed for: a visitor leaves
# their name and email and gets a brochure in return. WASP's contact handler
# (05-wasp-contact.php) does it with one extra field in the form,
#
#   <input type="hidden" name="download" value="brochure.pdf">
#
# It emails the lead to the site's contact address, then gives the visitor a
# link that serves the file and stops working after an hour.
#
# The files live in wp-content/wasp-downloads/. Its .htaccess refuses every
# direct request, so a file there has no public address: it cannot be found,
# guessed or passed around, only had through the form. The handler refuses to
# hand anything out if that .htaccess is missing, and `check` proves Apache
# honours it by asking for a file directly and expecting 403.
#
# A file already in the Media Library (wp-content/uploads/...) is public at
# its old address until it is deleted there; `add` says so when it copies
# one from there.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh

HTML="${WASP_WP_HTML:-/home/wpuser/wp/html}"
DIR="${HTML}/wp-content/wasp-downloads"
MU="${HTML}/wp-content/mu-plugins/05-wasp-contact.php"
WWW_UID="${WASP_WWW_UID:-33}"
LOCAL_URL="${WASP_LOCAL_URL:-http://127.0.0.1}"
# The handler's own list (wasp_download_types in 05-wasp-contact.php).
TYPES="pdf zip docx doc xlsx xls pptx ppt odt ods odp epub txt csv rtf mp3 m4a mp4 png jpg jpeg gif webp"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }

_usage() { sed -n '6,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

# A plain file name of a type the handler hands out: the same rule it applies.
_name_ok() {
  printf '%s' "$1" | grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]{0,149}$' || return 1
  case "$1" in *..*) return 1 ;; esac
  _e=$(printf '%s' "${1##*.}" | tr 'A-Z' 'a-z')
  [ "$_e" != "$1" ] || return 1
  for _t in $TYPES; do [ "$_e" = "$_t" ] && return 0; done
  return 1
}

# The folder, closed: 0750, the web server's, and an .htaccess that refuses
# every request (and listing). No index.php: a PHP file the malware scan did
# not expect, for nothing the .htaccess does not already do.
_prepare() {
  [ -d "${HTML}/wp-content" ] || { _bad "No WordPress at ${HTML}"; exit 2; }
  mkdir -p "$DIR" || exit 2
  if ! grep -qi 'Require all denied' "$DIR/.htaccess" 2>/dev/null; then
    printf '%s\n' "# WASP: these files are handed out only through a form (05-wasp-contact.php," \
      "# wp-downloads.sh). Nothing here is served directly." \
      "Require all denied" "Options -Indexes" > "$DIR/.htaccess"
  fi
  chown "$WWW_UID:$WWW_UID" "$DIR" "$DIR/.htaccess" 2>/dev/null
  chmod 0750 "$DIR"; chmod 0644 "$DIR/.htaccess"
}

_files() { # the offered files, one per line
  [ -d "$DIR" ] || return 0
  for _f in "$DIR"/*; do
    [ -f "$_f" ] && [ ! -L "$_f" ] || continue
    _b=${_f##*/}
    printf '%s\n' "$_b"
  done
}

_form() {
  cat <<EOF
<form method="post" action="/wp-admin/admin-post.php">
  <input type="hidden" name="action" value="wasp_contact">
  <input type="hidden" name="download" value="$1">
  <!-- optional: where to come back to after a problem, a path on this site -->
  <input type="hidden" name="return" value="/">
  <!-- honeypot: bots fill it, people never see it -->
  <input type="text" name="website" tabindex="-1" autocomplete="off"
         style="position:absolute;left:-9999px" aria-hidden="true">
  <label>Name <input name="name" required></label>
  <label>Email <input name="email" type="email" required></label>
  <button type="submit">Download</button>
</form>
EOF
}

_mu_ok() { grep -q 'wasp_download_serve' "$MU" 2>/dev/null; }

case "${1:-list}" in
list)
  _n=0
  echo ""
  echo "Files handed out through a form"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  for _b in $(_files); do
    _n=$((_n + 1))
    _sz=$(wc -c < "$DIR/$_b" | tr -d ' ')
    if _name_ok "$_b"; then
      printf '  %-40s %10s bytes  %s\n' "$_b" "$_sz" "$(date -r "$DIR/$_b" '+%Y-%m-%d' 2>/dev/null)"
    else
      printf '  %-40s %10s bytes  \033[33mnot handed out\033[0m (name or type)\n' "$_b" "$_sz"
    fi
  done
  [ "$_n" = 0 ] && _note "none yet. Add one: doas wp-downloads.sh add /path/to/brochure.pdf"
  echo ""
  if [ ! -d "$DIR" ]; then :
  elif grep -qi 'Require all denied' "$DIR/.htaccess" 2>/dev/null; then _ok "the folder refuses direct requests (.htaccess)"
  else _bad "the folder has no .htaccess refusing direct requests: nothing is handed out until it does (doas wp-downloads.sh check)"; fi
  _mu_ok || _warn "the contact handler on this site does not do downloads yet (05-wasp-contact.php before 1.1): doas wasp-upgrade.sh apply"
  [ "$_n" = 0 ] || _note "The form for one of them: wp-downloads.sh form <name>"
  ;;
add)
  shift; _src=""; _as=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --as) _as=${2:-}; shift 2 ;;
      -*) _bad "Unknown option: $1"; exit 1 ;;
      *) _src=$1; shift ;;
    esac
  done
  [ -n "$_src" ] || _usage
  [ -f "$_src" ] && [ ! -L "$_src" ] || { _bad "Not a file: ${_src}"; exit 1; }
  _name=${_as:-${_src##*/}}
  if ! _name_ok "$_name"; then
    _bad "${_name} cannot be handed out."
    _note "A name of letters, digits, '.', '_' and '-' (no spaces), of one of these types:"
    _note "$TYPES"
    _note "Rename it on the way in: wp-downloads.sh add \"${_src}\" --as brochure-2026.pdf"
    exit 1
  fi
  _prepare
  if [ -e "$DIR/$_name" ] && cmp -s "$_src" "$DIR/$_name"; then
    _ok "${_name} is already offered, unchanged."
  else
    [ -e "$DIR/$_name" ] && _note "Replacing the ${_name} offered until now."
    # Copied beside it, then renamed over it: a visitor never gets half a file.
    if ! { cp "$_src" "$DIR/.$_name.new" && chmod 0640 "$DIR/.$_name.new" \
           && { chown "$WWW_UID:$WWW_UID" "$DIR/.$_name.new" 2>/dev/null || :; } \
           && mv -f "$DIR/.$_name.new" "$DIR/$_name"; }; then
      rm -f "$DIR/.$_name.new"; _bad "Could not copy ${_src}"; exit 2
    fi
    _ok "${_name} is offered through a form ($(wc -c < "$DIR/$_name" | tr -d ' ') bytes)."
  fi
  case "$_src" in *"/wp-content/uploads/"*)
    _warn "The original is still public at its Media Library address until you delete it there."
    _note "Delete it in wp-admin, Media, and change any link to it into the form." ;;
  esac
  _mu_ok || _warn "This site's contact handler does not do downloads yet: doas wasp-upgrade.sh apply"
  echo ""
  _note "Put this form on a page (an HTML or Code block), or add the download line to yours:"
  echo ""
  _form "$_name" | sed 's/^/    /'
  echo ""
  _note "Visitors land back on the page with ?sent=... only if something is wrong;"
  _note "otherwise the file downloads. A lead email goes to the contact address."
  ;;
form)
  [ -n "${2:-}" ] || _usage
  _name_ok "$2" || { _bad "$2 is not a name the handler hands out"; exit 1; }
  [ -f "$DIR/$2" ] || _warn "$2 is not offered yet: doas wp-downloads.sh add <file> --as $2"
  _form "$2"
  ;;
remove)
  [ -n "${2:-}" ] || _usage
  _name_ok "$2" || { _bad "$2 is not a name the handler hands out"; exit 1; }
  [ -f "$DIR/$2" ] || { _bad "$2 is not offered"; exit 1; }
  rm -f "$DIR/$2" && _ok "$2 is no longer offered. Links already given stop working at once."
  _note "A form that still names it sends visitors back with ?sent=invalid: take it off the page."
  ;;
check)
  _rc=0
  echo ""
  echo "Can a file be had without the form?"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  if [ ! -d "$DIR" ]; then
    _note "No files offered; nothing to check. (wp-downloads.sh add <file>)"
    exit 0
  fi
  if grep -qi 'Require all denied' "$DIR/.htaccess" 2>/dev/null; then
    _ok ".htaccess refuses direct requests"
  else
    _bad ".htaccess missing or not refusing: restoring it"; _prepare; _rc=1
  fi
  if _mu_ok; then _ok "the contact handler does downloads (05-wasp-contact.php 1.1+)"
  else _bad "the contact handler does not do downloads yet: doas wasp-upgrade.sh apply"; _rc=1; fi
  _first=$(_files | head -1)
  if [ -z "$_first" ]; then
    _note "No file to try a direct request on."
  else
    # Ask Apache for it directly, as a stranger would. 403 is the answer that
    # proves .htaccess is honoured; 200 means the file is public.
    _url="${LOCAL_URL}/wp-content/wasp-downloads/${_first}"
    _hdr="Host: ${WP_DOMAIN:-localhost}"
    if command -v curl >/dev/null 2>&1; then
      _code=$(curl -s -o /dev/null -m 10 -H "$_hdr" -w '%{http_code}' "$_url" 2>/dev/null)
    else
      _code=$(wget -S -q -O /dev/null -T 10 --header="$_hdr" "$_url" 2>&1 | awk '/^  HTTP\//{c=$2} END{print c}')
    fi
    case "$_code" in
      403) _ok "a direct request for ${_first} is refused (403)" ;;
      200) _bad "${_first} is served to anyone who asks for it directly (200): Apache is not honouring the .htaccess"
           _note "Check AllowOverride for /var/www/html in wp-security.conf"; _rc=1 ;;
      *)   _warn "a direct request for ${_first} answered '${_code:-nothing}', not 403: check by hand"
           _note "curl -sI -H '${_hdr}' ${_url}"; _rc=1 ;;
    esac
  fi
  exit "$_rc"
  ;;
-h|--help|help) _usage ;;
*) _usage ;;
esac
