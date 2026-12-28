#!/bin/sh
# =============================================================================
# wasp-code-lock.sh -- the running site cannot change its own code (10.78)
# =============================================================================
#   doas wasp-code-lock.sh status            locked or not, and what stays writable
#   doas wasp-code-lock.sh check             changes nothing: what would this site miss?
#   doas wasp-code-lock.sh on                lock; undone by itself if the site does not answer
#   doas wasp-code-lock.sh off               unlock
#   doas wasp-code-lock.sh test              tries to write, as a hacked plugin would
#   doas wasp-code-lock.sh allow wp-content/NAME     keep one folder writable (made if it is not there)
#   doas wasp-code-lock.sh deny  wp-content/NAME     no longer
#
# WHY. WordPress runs every plugin as the same user, and that user owns the
# site's files. One plugin with a hole in it can write into all the others, into
# the themes, WordPress itself and .htaccess, and the code it leaves there
# survives the plugin's removal. WASP finds that afterwards; this prevents it.
#
# HOW. The container that serves the site gets its files read-only, except the
# uploads and the folders named here, where Apache runs no PHP. Nothing is
# changed on the disk. wasp-wp-run.sh makes the container, and holds the list.
#
# UPDATES go on working: wp-plugins.sh uses a container of its own, which may
# write for as long as it installs, and loads no plugin or theme while it does.
#
# WHAT IT DOES NOT STOP. The hacked plugin still runs. It can read the database
# and write to it, make an administrator, send mail, and put files in uploads.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
STATE="${WASP_CODE_LOCK:-/etc/wp-install/code-lock}"
W="${WASP_WP_ROOT:-/home/wpuser/wp}"; C="$W/html/wp-content"
B="${WASP_BIN:-/usr/local/bin}"; RUN="$B/wasp-wp-run.sh"
_ok()   { echo "  ✔ $*"; }
_warn() { echo "  ⚠ $*"; }
_bad()  { echo "  ✗ $*"; }
_note() { echo "    $*"; }
_ev()   { [ -x "$B/wasp-event.sh" ] && "$B/wasp-event.sh" "$@" >/dev/null 2>&1; return 0; }
_locked() { grep -qx 'lock=on' "$STATE" 2>/dev/null; }
_dirs()   { sed -n 's/^write=//p' "$STATE" 2>/dev/null; }
# In force, not only written down: the mounts of the container that runs now.
_live()   { podman inspect wordpress --format '{{range .Mounts}}{{.Destination}} {{.RW}}{{"\n"}}{{end}}' 2>/dev/null | grep -qx '/var/www/html false'; }
_name() {
  case "$1" in
    *..*|*//*|*/|*[!A-Za-z0-9_./-]*) return 1 ;;
    wp-content/plugins*|wp-content/themes*|wp-content/mu-plugins*|wp-content/uploads*) return 1 ;;
    wp-content/?*) return 0 ;;
    *) return 1 ;;
  esac
}
_save() { # on|off, the folders on stdin
  _t="${STATE}.new"; umask 077
  { echo "# wasp-code-lock.sh: what the running site may write to. Change it with that tool."; echo "lock=$1"; sort -u | sed '/^$/d; s/^/write=/'; } > "$_t" && mv "$_t" "$STATE" || return 1
  # What the site can write to must not run as PHP when somebody asks for it.
  # (uploads has had this since the beginning, in wp-security.conf.)
  _re=$(_dirs | sed 's/[.]/\\./g; s#^wp-content/##' | tr '\n' '|' | sed 's/|$//')
  _cf="$W/apache-conf/wasp-code-lock.conf"
  { echo "# Written by wasp-code-lock.sh."
    [ -z "$_re" ] || printf '<DirectoryMatch "^/var/www/html/wp-content/(%s)(/|$)">\n    php_admin_flag engine off\n    <FilesMatch "\\.(ph(p[0-9]?|tml|ar)|htaccess)$">\n        Require all denied\n    </FilesMatch>\n</DirectoryMatch>\n' "$_re"
  } > "$_cf" && chmod 644 "$_cf"
}
# Folders that known plugins write to while the site runs. Only where present.
_known() {
  for _d in cache litespeed et-cache wflogs wp-rocket-config w3tc-config webp-express smush-webp ai1wm-backups updraft; do
    [ -d "$C/$_d" ] && [ ! -L "$C/$_d" ] && echo "wp-content/$_d"
  done
  return 0
}
_remake() {
  _img=$(podman inspect wordpress --format '{{.ImageName}}' 2>/dev/null) || _img=""
  [ -n "$_img" ] || { _bad "The WordPress container was not found, so nothing was restarted."; return 1; }
  podman rm -f wordpress >/dev/null 2>&1
  "$RUN" --image "$_img" || return 1
  _i=0
  while [ "$_i" -lt "${WASP_LOCK_TRIES:-20}" ]; do
    "$B/wp-health-check.sh" wordpress 80 >/dev/null 2>&1 && return 0
    _i=$((_i + 1)); sleep "${WASP_LOCK_WAIT:-3}"
  done
  return 1
}

# Tries each place from inside, as the site's user. Prints what could be written.
# A file it does write is removed again.
_PROBE='$r = "/var/www/html/"; $bad = [];
$new = ["wp-content/plugins/", "wp-content/themes/", "wp-content/mu-plugins/", "wp-content/", "wp-includes/", "wp-admin/", ""];
foreach ($new as $d) { $f = $r . $d . "wasp-lock-probe-" . getmypid() . ".php"; if (@file_put_contents($f, "") !== false) { @unlink($f); $bad[] = $d . "(new file)"; } }
foreach (["wp-config.php", ".htaccess", "index.php", "wp-includes/version.php"] as $e) { if (file_exists($r . $e)) { $h = @fopen($r . $e, "a"); if ($h) { fclose($h); $bad[] = $e; } } }
foreach (glob($r . "wp-content/{plugins,mu-plugins,themes}/{*,*/*}.php", GLOB_BRACE) as $e) { $h = @fopen($e, "a"); if ($h) { fclose($h); $bad[] = substr($e, strlen($r)); break; } }
$u = $r . "wp-content/uploads/wasp-lock-probe-" . getmypid() . ".txt"; $up = @file_put_contents($u, "x") !== false; @unlink($u);
echo "UPLOADS=" . ($up ? "yes" : "no") . "\n"; foreach ($bad as $b) echo "WRITABLE=" . $b . "\n"; echo "PROBED\n";'
_probe() { podman exec --user "$1" wordpress php -r "$_PROBE" 2>/dev/null; }

do_test() {
  echo ""; echo "Can code running in this site change the site's code?"
  _bad_n=0
  for _u in 33:33 0:0; do
    _o=$(_probe "$_u")
    printf '%s\n' "$_o" | grep -qx PROBED || { _bad "The test could not run (user $_u). Is the site up?  podman ps"; return 2; }
    _who="a plugin"; [ "$_u" = 0:0 ] && _who="root in the container"
    _w=$(printf '%s\n' "$_o" | sed -n 's/^WRITABLE=//p')
    if [ -z "$_w" ]; then _ok "${_who}: no. Plugins, themes, WordPress itself, wp-config.php and .htaccess refuse"
    else _bad_n=1; _bad "${_who}: yes, it can write to:"; printf '%s\n' "$_w" | sed 's/^/      /'; fi
    if [ "$_u" = 33:33 ]; then
      if printf '%s\n' "$_o" | grep -qx 'UPLOADS=yes'; then _ok "Uploads still work"; else _bad_n=1; _bad "Uploads do NOT work: pictures cannot be added"; fi
    fi
  done
  return "$_bad_n"
}

do_check() {
  echo ""; echo "What would a lock take from this site?"; echo ""
  _n=0; _tf=$(mktemp) || return 1
  for _p in $(ls -A "$C" 2>/dev/null); do
    case "$_p" in
      plugins|themes|mu-plugins|index.php|languages|uploads) continue ;;
      upgrade|upgrade-temp-backup) continue ;;
    esac
    if [ -d "$C/$_p" ]; then
      if { _known; _dirs; } | grep -qx "wp-content/$_p"; then _ok "wp-content/$_p: stays writable"
      else _n=$((_n + 1)); _warn "wp-content/$_p: would be read-only. Needed?  wasp-code-lock.sh allow wp-content/$_p"; fi
    else
      _n=$((_n + 1)); _warn "wp-content/$_p: a plugin wrote this. It could no longer change it"
    fi
  done
  grep -E '^[[:space:]]*#[[:space:]]*BEGIN ' "$W/htaccess/.htaccess" 2>/dev/null | grep -v 'BEGIN WordPress' | sed 's/^[# ]*BEGIN //' > "$_tf"
  while IFS= read -r _l; do _n=$((_n + 1)); _warn ".htaccess has rules by: $_l. They stay, and it could no longer change them"; done < "$_tf"
  rm -f "$_tf"
  # Code changed in the last day that no update explains.
  _r=$(cd "$W/html" 2>/dev/null && find wp-content/plugins wp-content/themes -type f -mmin -1440 2>/dev/null | cut -d/ -f1-3 | sort | uniq -c | sort -rn | head -5)
  [ -z "$_r" ] || { echo ""; echo "  Written to in the last day (an update does this too):"; printf '%s\n' "$_r" | sed 's/^/  /'; }
  echo ""
  if [ "$_n" = 0 ]; then _ok "Nothing found that writes outside the uploads."
  else _note "Files that are already there keep working. What stops is changing them:"; _note "for that, unlock, save the plugin's settings, and lock again."; fi
  _note "Installing and updating in wp-admin is off already, with or without the lock."
  return 0
}

do_status() {
  echo ""
  if _locked && _live; then _ok "LOCKED: the running site cannot change its code"
  elif _locked; then _bad "Set to locked, but the container that runs now is NOT.  doas wasp-code-lock.sh on"; return 1
  elif _live; then _warn "Set to unlocked, but the running container is still locked.  doas wasp-code-lock.sh off"; return 1
  else _warn "Not locked: a hacked plugin could change other plugins, themes and WordPress"; _note "See first what it would change:  doas wasp-code-lock.sh check"; return 0; fi
  _note "Writable: wp-content/uploads"; _dirs | sed 's/^/              /'
}

do_on() {
  for _f in index.php wp-config.php .htaccess wp-includes/version.php wp-content/uploads; do
    [ -e "$W/html/$_f" ] && [ ! -L "$W/html/$_f" ] || { _bad "$_f is missing in the site's folder, or a link. Not locked."; return 1; }
  done
  "$B/wp-health-check.sh" wordpress 80 >/dev/null 2>&1 || { _bad "The site does not answer properly now. Repair that first; not locked."; return 1; }
  cp -p "$STATE" "${STATE}.before" 2>/dev/null || : > "${STATE}.before"
  { _dirs; _known; } | _save on || { _bad "Could not write $STATE"; return 1; }
  echo "  Restarting the site with its code read-only (a few seconds)…"
  if _remake && do_test; then
    rm -f "${STATE}.before"; _ev config.change low "Code lock on" setting=code-lock value=on
    echo ""; _ok "Locked."; _dirs | sed 's/^/    also writable: /'
    _note "Look at the site and send a form. Undo:  doas wasp-code-lock.sh off"
    return 0
  fi
  _bad "That did not work, so it is undone."
  [ -s "${STATE}.before" ] && mv "${STATE}.before" "$STATE" || rm -f "$STATE" "${STATE}.before"
  if _remake; then _ok "The site runs as before."; else _bad "The site does NOT answer.  doas rc-service wp-container restart"; fi
  _ev config.change medium "Code lock failed and was undone" setting=code-lock value=failed
  return 1
}

do_off() {
  _dirs | _save off || { _bad "Could not write $STATE"; return 1; }
  if ! _live; then _ok "Not locked."; return 0; fi
  if _remake; then _ev config.change medium "Code lock off" setting=code-lock value=off; _ok "Unlocked. Lock it again when you are done:  doas wasp-code-lock.sh on"
  else _bad "The site does not answer.  doas rc-service wp-container restart"; return 1; fi
}

do_dir() { # allow|deny folder
  _name "$2" || { _bad "Only a folder in wp-content, not plugins, themes, mu-plugins or uploads:  wp-content/NAME"; return 2; }
  if [ "$1" = allow ]; then
    # A plugin that was added to a locked site could not make its folder itself.
    if [ ! -e "$W/html/$2" ] && [ ! -L "$W/html/$2" ] && [ ! -L "$C" ] && [ -d "$W/html/${2%/*}" ]; then
      mkdir -m 755 "$W/html/$2" && chown "$(stat -c %u:%g "$C/uploads")" "$W/html/$2" && _ok "$2 was not there and is made" || { _bad "Could not make $2"; return 1; }
    fi
    [ -d "$W/html/$2" ] && [ ! -L "$W/html/$2" ] || { _bad "$2 is not a folder here."; return 1; }
    { _dirs; echo "$2"; } > "${STATE}.d"
  else _dirs | grep -vxF "$2" > "${STATE}.d"; fi
  _was=off; _locked && _was=on
  _save "$_was" < "${STATE}.d"; rm -f "${STATE}.d"
  _ok "$2: $([ "$1" = allow ] && echo "stays writable. Apache runs no PHP there" || echo "read-only when locked")"
  [ "$_was" = off ] || { echo "  Restarting the site…"; _remake || { _bad "The site does not answer.  doas wasp-code-lock.sh off"; return 1; }; }
}

case "${1:-status}" in
  status) do_status ;;
  check)  do_check ;;
  on)     do_on ;;
  off)    do_off ;;
  test)   do_test ;;
  allow|deny) do_dir "$1" "${2:-}" ;;
  -h|--help|help) sed -n '5,12p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) echo "Usage: wasp-code-lock.sh status|check|on|off|test|allow <folder>|deny <folder>" >&2; exit 2 ;;
esac
