#!/bin/sh
# =============================================================================
# test-downloads-tool.sh — wp-downloads.sh (WASP 10.37)
# =============================================================================
# The operator's side of downloads behind a form: add, list, form, remove and
# check, against a stand-in web root, with curl stood in for Apache's answer.
#   - add copies the file in (0640, the web server's), creates the folder
#     closed (.htaccess refusing every request, index.php), and prints the form
#   - the same name rule as the handler: no spaces, no .php, no extensionless
#   - --as renames on the way in; a Media Library original is warned about
#   - check: 403 for a direct request passes; 200 fails; a missing .htaccess
#     is restored and still fails the run; an old handler is named
# Host shell and BusyBox. Runs as root (the tool re-executes through doas).
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
TOOL="$REPO/payload/bin/wp-downloads.sh"
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: runs as root"; exit 0; }

_suite() { # label shell PATH
  L=$1; SH=$2; PP=$3
  H="$T/$L/html"; B="$T/$L/bin"; rm -rf "$T/$L"; mkdir -p "$H/wp-content/mu-plugins" "$H/wp-content/uploads/2026/05" "$B"
  cp "$REPO/payload/mu-plugins/05-wasp-contact.php" "$H/wp-content/mu-plugins/"
  printf '#!%s\necho "$*" > "%s/curl.args"; cat "%s/code"\n' "$SH" "$T/$L" "$T/$L" > "$B/curl"; chmod +x "$B/curl"
  echo 403 > "$T/$L/code"
  _d() { env PATH="$B:$PP" WASP_WP_HTML="$H" WP_DOMAIN=school.example "$SH" "$TOOL" "$@" > "$T/$L/out" 2>&1; _drc=$?
         sed 's/\x1b\[[0-9;]*m//g' "$T/$L/out"; return "$_drc"; }
  D="$H/wp-content/wasp-downloads"
  printf 'PDF-1.7 brochure\n' > "$T/$L/Brochure 2026.pdf"; printf 'PDF-1.7 guide\n' > "$T/$L/guide.pdf"
  printf 'x' > "$T/$L/x.php"; printf 'x' > "$T/$L/README"
  cp "$T/$L/guide.pdf" "$H/wp-content/uploads/2026/05/guide.pdf"

  o=$(_d add "$T/$L/guide.pdf")
  { [ -f "$D/guide.pdf" ] && cmp -s "$D/guide.pdf" "$T/$L/guide.pdf" && [ "$(stat -c '%a %u' "$D/guide.pdf")" = "640 33" ] \
    && grep -qx 'Require all denied' "$D/.htaccess" && grep -qx 'Options -Indexes' "$D/.htaccess" && [ ! -e "$D/index.php" ] \
    && [ "$(stat -c '%a %u' "$D")" = "750 33" ] && printf '%s' "$o" | grep -q 'name="download" value="guide.pdf"' \
    && printf '%s' "$o" | grep -q 'value="wasp_contact"' && printf '%s' "$o" | grep -q 'name="website"'; } \
    && _p "$L: add copies it in (0640, www-data), closes the folder (.htaccess, no PHP file), prints the form" || _f "$L: add" "$o"
  o=$(_d add "$T/$L/Brochure 2026.pdf"); rc=$?
  { [ ! -e "$D/Brochure 2026.pdf" ] && printf '%s' "$o" | grep -q 'cannot be handed out' && printf '%s' "$o" | grep -q -- '--as brochure-2026.pdf'; } \
    && _p "$L: a name with a space is refused, with the --as line to use" || _f "$L: space" "$o"
  o=$(_d add "$T/$L/Brochure 2026.pdf" --as brochure-2026.pdf)
  [ -f "$D/brochure-2026.pdf" ] && _p "$L: --as renames it on the way in" || _f "$L: --as" "$o"
  o1=$(_d add "$T/$L/x.php"); o2=$(_d add "$T/$L/README"); o3=$(_d add "$T/$L/guide.pdf" --as ../escape.pdf)
  { [ ! -e "$D/x.php" ] && [ ! -e "$D/README" ] && [ ! -e "$H/wp-content/escape.pdf" ] \
    && printf '%s' "$o1$o2$o3" | grep -c 'cannot be handed out' | grep -qx 3; } \
    && _p "$L: .php, no type and a path are refused, as the handler would" || _f "$L: rules" "$o1 / $o2 / $o3"
  o=$(_d add "$H/wp-content/uploads/2026/05/guide.pdf")
  { printf '%s' "$o" | grep -q 'already offered, unchanged' && printf '%s' "$o" | grep -q 'still public at its Media Library address'; } \
    && _p "$L: a Media Library original: unchanged copy noticed, and warned it is still public" || _f "$L: uploads" "$o"
  o=$(_d list)
  { printf '%s' "$o" | grep -q 'guide.pdf' && printf '%s' "$o" | grep -q 'brochure-2026.pdf' && printf '%s' "$o" | grep -q 'refuses direct requests'; } && _p "$L: list shows the files and the folder's state" || _f "$L: list" "$o"

  o=$(_d check); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'is refused (403)' && grep -q 'Host: school.example' "$T/$L/curl.args" \
    && grep -q '/wp-content/wasp-downloads/' "$T/$L/curl.args"; } \
    && _p "$L: check asks Apache for a file directly and passes on 403" || _f "$L: check 403" "rc=$rc $o"
  echo 200 > "$T/$L/code"; o=$(_d check); rc=$?
  [ "$rc" = 1 ] && printf '%s' "$o" | grep -q 'served to anyone' && _p "$L: ...and fails on 200" || _f "$L: check 200" "$o"
  echo 403 > "$T/$L/code"; rm "$D/.htaccess"; o=$(_d check); rc=$?
  { [ "$rc" = 1 ] && grep -qx 'Require all denied' "$D/.htaccess" && printf '%s' "$o" | grep -q 'restoring it'; } \
    && _p "$L: a missing .htaccess is restored, and the run still fails" || _f "$L: check htaccess" "rc=$rc $o"
  sed -i 's/wasp_download_serve/x/g' "$H/wp-content/mu-plugins/05-wasp-contact.php"; o=$(_d check); rc=$?
  [ "$rc" = 1 ] && printf '%s' "$o" | grep -q 'does not do downloads yet' && _p "$L: an old contact handler is named" || _f "$L: old mu" "$o"
  cp "$REPO/payload/mu-plugins/05-wasp-contact.php" "$H/wp-content/mu-plugins/"

  o=$(_d form guide.pdf); [ "$(printf '%s' "$o" | grep -c 'value="guide.pdf"')" = 1 ] && _p "$L: form prints the snippet" || _f "$L: form" "$o"
  o=$(_d remove guide.pdf); [ ! -e "$D/guide.pdf" ] && printf '%s' "$o" | grep -q 'no longer offered' && _p "$L: remove" || _f "$L: remove" "$o"
  o=$(_d remove ../wp-config.php); rc=$?
  [ "$rc" = 1 ] && _p "$L: remove takes only a handed-out name" || _f "$L: remove path" "$o"
}

_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  rm -f "$T/bb/wget"
  _suite busybox "$T/bb/sh" "$T/bb"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi
echo ""
echo "  downloads tool: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
