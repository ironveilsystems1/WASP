#!/bin/sh
# =============================================================================
# wasp-library.sh -- install a theme or plugin your WASP Hive keeps (10.80)
# =============================================================================
#   doas wasp-library.sh list                 what the Hive has for this site
#   doas wasp-library.sh install NAME [--activate]
#                                             fetch, check, scan, install
#   doas wasp-library.sh install NAME --sha256 HASH
#                                             for a package without a signature:
#                                             the SHA-256 from YOUR computer
#   doas wasp-library.sh check NAME [--sha256 HASH]   all of it but installing
#   doas wasp-library.sh undo NAME            put back what the last install replaced
#   doas wasp-library.sh key [RW...]          show or set the key packages must be signed with
#
# For the ones WordPress.org does not have: a paid theme, a client's own plugin.
# Upload it once to the Hive, and every site can fetch it, without scp.
#
# THE HIVE IS NOT TRUSTED WITH THIS. Whoever controls the files every site
# installs controls every site, so a package is installed only if
#   - it is signed with your minisign key, and this VM has the public half. The
#     private half stays on your computer; the Hive never sees it; or
#   - you type its SHA-256, read on the computer you uploaded it from (not on
#     the Hive's page: a Hive that was broken into would show a matching one).
# There is no option that skips both. A signed OLDER version is refused as well:
# it is the one trick a signature does not stop.
#
# NOTHING IS PUSHED. The Hive cannot start this. A person on this VM does.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
ETC=${WASP_ETC:-/etc/wp-install}; BIN=${WASP_BIN:-/usr/local/bin}
CONF=$ETC/hive.conf; TOKEN_FILE=$ETC/hive.token; HIVE_EGRESS=${HIVE_EGRESS:-$ETC/hive-egress}
KEYF=$ETC/library.pub
KEEP=${WASP_LIBRARY_KEEP:-/var/lib/wasp-library}
W="${WASP_WP_ROOT:-/home/wpuser/wp}"; C="$W/html/wp-content"
_ok()   { echo "  ✔ $*"; }
_note() { echo "    $*"; }
_die()  { echo "  ✗ $1" >&2; [ -z "${2:-}" ] || echo "    $2" >&2; exit 1; }
_ev()   { [ -x "$BIN/wasp-event.sh" ] && WASP_EVENT_SOURCE=wasp-library "$BIN/wasp-event.sh" "$@" >/dev/null 2>&1; return 0; }
_plain() { LC_ALL=C tr -cd ' -~\n'; }

# An exchange that is under way (10.81): "live folder<TAB>the one to put back". Stopped
# halfway, by an error or by Ctrl-C, the old one goes back before the work folder
# is cleared -- it used to be cleared with the only good copy in it.
T=""; SWAP=""
_unswap() {
  [ -n "$SWAP" ] || return 0
  _sl=${SWAP%%"$TAB"*}; _so=${SWAP#*"$TAB"}
  if [ -d "$_so" ]; then rm -rf "${_sl:?}"; mv "$_so" "$_sl" || { T=""; echo "  ✗ The version that was live is in $_so" >&2; }; fi
  SWAP=""
}
TAB="$(printf '\t')"
trap '_unswap; [ -z "$T" ] || rm -rf "${T:?}"' EXIT; trap 'exit 130' INT TERM HUP

_conf() {
  HIVE_URL=$(sed -n 's/^url=//p' "$CONF" 2>/dev/null | head -1)
  HIVE_NODE=$(sed -n 's/^node=//p' "$CONF" 2>/dev/null | head -1)
  HIVE_PIN=$(sed -n 's/^pin=//p' "$CONF" 2>/dev/null | head -1)
  { [ -n "$HIVE_URL" ] && [ -n "$HIVE_NODE" ] && [ -n "$HIVE_PIN" ] && [ -r "$TOKEN_FILE" ]; } \
    || _die "This VM has not joined a WASP Hive." "Menu: Security, Join a WASP Hive"
  # On the disk, not /tmp: /tmp is memory, and a theme can be 100 MB.
  mkdir -p "$KEEP" && chmod 700 "$KEEP" || exit 1
  T=$(mktemp -d "$KEEP/.work.XXXXXX") || exit 1
  ( umask 077; printf 'Authorization: Bearer %s\nX-Hive-Node: %s\n' "$(cat "$TOKEN_FILE")" "$HIVE_NODE" > "$T/hdr" )
}
# The same connection as the report's: this Hive's key or none, no proxy.
_get() { # path file seconds
  _res=""; _hh="${HIVE_URL#https://}"; _hh="${_hh%%/*}"
  case "$_hh" in *:*) _hp="${_hh##*:}"; _hh="${_hh%:*}" ;; *) _hp=443 ;; esac
  if [ -r "$HIVE_EGRESS" ] && [ "$(sed -n 's/^host=//p' "$HIVE_EGRESS")" = "$_hh" ]; then
    _hi=$(sed -n 's/^ip=//p' "$HIVE_EGRESS"); [ -n "$_hi" ] && [ "$_hi" != "$_hh" ] && _res="${_hh}:${_hp}:${_hi}"
  fi
  _code=$(curl -sS --max-time "$3" --max-filesize 1073741824 -k --noproxy '*' ${_res:+--resolve "$_res"} --pinnedpubkey "sha256//${HIVE_PIN}" \
            -H @"$T/hdr" -o "$2" -w '%{http_code}' "${HIVE_URL%/}/api/v1/$1" 2>"$T/err") || _code=000
  [ "$_code" = 200 ] && return 0
  grep -qi pinned "$T/err" && _die "The Hive's certificate is not the one this VM knows. Nothing was fetched." "A re-keyed Hive, or somebody in between. Find out which."
  case "$_code" in
    404) _why="the library is off there, or the Hive is older than 2.0" ;;
    401) _why="it does not know this VM any more: hive-admin rotate" ;;
    *) _why="HTTP ${_code} $(head -1 "$T/err" | _plain | cut -c1-120)" ;;
  esac
  return 1
}
_list() {
  _get packages "$T/list" 30 || _die "The Hive did not give its list: ${_why}"
  # What the Hive says is shown, never trusted, and only plain text of it.
  jq -r '.packages[]? | [ .sha256, .kind, .slug, .version, (.size | tostring), (.signed | tostring), .name ]
         | map(tostring | gsub("[^ -~]"; "")) | select(.[0] | test("^[0-9a-f]{64}$")) | select(.[2] | test("^[A-Za-z0-9][A-Za-z0-9._-]*$"))
         | select(.[4] | test("^[0-9]{1,10}$")) | join("\t")' \
    "$T/list" > "$T/rows" 2>/dev/null || _die "The Hive's answer could not be read."
}
# What a file says about itself: Version from a theme's style.css or a plugin's main file.
_ver_of() { head -c 8192 "$1" 2>/dev/null | tr '\r' '\n' | sed -n 's/^[ 	/*#@]*[Vv]ersion:[ 	]*//p' | head -1 | sed 's/[ 	*\/]*$//' | _plain | cut -c1-40; }
_main_of() { # a plugin's folder: its main file
  for _mf in "$1"/*.php; do
    [ -f "$_mf" ] && head -c 8192 "$_mf" | grep -qi 'Plugin Name:' && { printf '%s\n' "$_mf"; return 0; }
  done
  return 1
}
_here_ver() { # kind slug
  if [ "$1" = theme ]; then _ver_of "$C/themes/$2/style.css"; return 0; fi
  _hf=$(_main_of "$C/plugins/$2") && _ver_of "$_hf"
  return 0
}
# 1.9 is older than 1.10, and 2.0-beta is older than 2.0 (10.81): as PHP's
# version_compare orders them, dev < alpha < beta < RC < the release < -p1.
_older() { # a older than b?
  [ "$1" != "$2" ] || return 1
  printf '%s\n%s\n' "$1" "$2" | tr 'A-Z' 'a-z' | sed 's/^v//; s/[^a-z0-9]/./g; s/\([0-9]\)\([a-z]\)/\1.\2/g; s/\([a-z]\)\([0-9]\)/\1.\2/g; s/\.\.*/./g; s/\.$//' | awk '
    function rank(x) { if (x == "") return 0; if (x ~ /^[0-9]/) return 1; if (x ~ /^(rc|c)$/) return -1; if (x ~ /^(b|beta)$/) return -2
      if (x ~ /^(a|alpha)$/) return -3; if (x ~ /^(p|pl|patch)$/) return 2; return -4 }
    NR == 1 { n = split($0, a, "."); next } { m = split($0, b, ".")
      for (i = 1; i <= (n > m ? n : m); i++) {
        x = (i <= n) ? a[i] : ""; y = (i <= m) ? b[i] : ""
        # 2.0 and 2.0.0 are the same version.
        if ((x == "" && y ~ /^0+$/) || (y == "" && x ~ /^0+$/)) continue
        if (rank(x) != rank(y)) exit !(rank(x) < rank(y))
        if (rank(x) == 1 && x + 0 != y + 0) exit !(x + 0 < y + 0)
      } exit 1 }'
}
# The newest version this VM ever took of each package. A theme that is removed,
# and then "installed" again as an old signed version, is the same trick (10.81).
_seen()     { awk -F '\t' -v k="$1/$2" '$1 == k { v = $2 } END { print v }' "$KEEP/versions" 2>/dev/null; }
_remember() { # kind slug version
  { grep -v "^$1/$2$TAB" "$KEEP/versions" 2>/dev/null; printf '%s\t%s\n' "$1/$2" "$3"; } > "$KEEP/versions.new" && mv "$KEEP/versions.new" "$KEEP/versions"
}
_key() { grep -xE 'RW[A-Za-z0-9+/=]{54}' "$KEYF" 2>/dev/null | head -1; }

do_list() {
  _conf; _list
  [ -s "$T/rows" ] || { echo "  The Hive's library has nothing for this site."; return 0; }
  echo ""; echo "  What the Hive has for this site (${HIVE_NODE})"; echo ""
  printf '  %-7s %-30s %-12s %-12s %-9s %s\n' KIND NAME "ON THE HIVE" "HERE" SIZE SIGNED
  while IFS="$(printf '\t')" read -r _sh _k _sl _v _sz _sg _nm; do
    case "$_k" in theme|plugin) : ;; *) continue ;; esac
    _hv="-"; [ -d "$C/${_k}s/$_sl" ] && _hv=$(_here_ver "$_k" "$_sl")
    printf '  %-7s %-30s %-12s %-12s %-9s %s\n' "$_k" "$_sl" "${_v:-?}" "${_hv:-?}" "$((_sz / 1048576 + 1)) MB" "$([ "$_sg" = true ] && echo yes || echo no)"
  done < "$T/rows"
  echo ""
  _note "Install one:  doas wasp-library.sh install NAME"
  [ -n "$(_key)" ] || _note "No signing key is set here yet, so each needs --sha256:  doas wasp-library.sh key"
}

do_install() { # 1 = check without installing
  _only=$1; shift; _name=""; _sha=""; _act=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --sha256) _sha=$(printf '%s' "${2:-}" | tr 'A-F' 'a-f' | tr -d ' '); shift; [ $# -gt 0 ] && shift
                printf '%s\n' "$_sha" | grep -qxE '[0-9a-f]{64}' || _die "--sha256 takes the 64 characters that sha256sum prints on your computer" ;;
      --activate) _act=--activate; shift ;;
      -*) _die "Unknown option: $1" ;;
      *) [ -z "$_name" ] || _die "One at a time"; _name=$1; shift ;;
    esac
  done
  case "$_name" in ''|.*|*[!A-Za-z0-9._-]*) _die "Which one?  doas wasp-library.sh list" ;; esac
  _conf; _list
  # The newest the Hive has by that name, or with --sha256 exactly that file.
  awk -F '\t' -v n="$_name" '$3 == n' "$T/rows" > "$T/mine"
  if [ -n "$_sha" ]; then _row=$(awk -F '\t' -v s="$_sha" '$1 == s' "$T/mine" | head -1); else _row=$(head -1 "$T/mine"); fi
  if [ -z "$_row" ]; then
    [ -s "$T/mine" ] && _die "None of the Hive's files called ${_name} has that SHA-256. Nothing was fetched." \
      "Upload it again, or check you read the right file. If you did: do not trust that Hive until you know why."
    _die "The Hive has no ${_name} for this site." "doas wasp-library.sh list"
  fi
  _fsha=$(printf '%s' "$_row" | cut -f1); _signed=$(printf '%s' "$_row" | cut -f6); _pub=$(_key)
  if [ -z "$_sha" ]; then
    [ "$_signed" = true ] || _die "${_name} is not signed, and this VM will not take the Hive's word for it." \
      "On the computer you uploaded it from: sha256sum FILE.zip   then here: doas wasp-library.sh install ${_name} --sha256 ..."
    [ -n "$_pub" ] || _die "${_name} is signed, but this VM does not know your key." "doas wasp-library.sh key RW...   (the second line of the .pub file on your computer)"
    command -v minisign >/dev/null 2>&1 || apk add --no-cache minisign >/dev/null 2>&1 || _die "minisign is missing" "doas apk add minisign"
  fi
  _free=$(df -Pm "$KEEP" | awk 'NR == 2 { print $4 }'); _need=$(( $(printf '%s' "$_row" | cut -f5) / 1048576 * 6 + 300 ))
  [ "${_free:-0}" -ge "$_need" ] || _die "Not enough disk space: ${_free} MB free, ${_need} MB wanted."
  mkdir -p "$T/dl"; _z="$T/dl/${_name}.zip"
  _get "packages/${_fsha}.zip" "$_z" 900 || _die "The file did not arrive: ${_why}"
  _got=$(sha256sum "$_z" | cut -d' ' -f1)
  if [ -n "$_sha" ]; then
    [ "$_got" = "$_sha" ] || _die "The file is not the one whose SHA-256 you gave. Nothing was installed."
    _ok "The file is the one you named by its SHA-256"
  else
    _get "packages/${_fsha}.minisig" "$T/sig" 30 || _die "The signature did not arrive: ${_why}"
    if ! minisign -Vqm "$_z" -x "$T/sig" -P "$_pub" >/dev/null 2>&1; then
      _ev library.refused high "A package from the Hive has a signature that is not valid" name="$_name" sha256="$_got"
      _die "THE SIGNATURE IS NOT VALID for your key. Nothing was installed." "Either it was signed with another key, or the file was changed after you signed it."
    fi
    _ok "Signed with your key"
  fi

  # What it is, from the file itself: a good signature on plugin A offered as
  # plugin B must not go in as B.
  unzip -l "$_z" > "$T/names" 2>/dev/null || _die "It is not a zip that can be read."
  awk '$1 ~ /^[0-9]+$/ && NF >= 4 { sub(/^ *[0-9]+ +[^ ]+ +[^ ]+ +/, ""); print }' "$T/names" | grep -v '^__MACOSX/' > "$T/paths"
  grep -qE '(^|/)\.\.(/|$)|^/|\\' "$T/paths" && _die "A path in it leads outside its own folder. Nothing was installed."
  [ -z "$(tr 'A-Z' 'a-z' < "$T/paths" | sort | uniq -d | head -1)" ] || _die "It holds the same file twice. Nothing was installed." "Which of the two is used depends on the program that opens it."
  # Before anything is unpacked (10.81): a small zip can hold a very large file.
  _zmb=$(( $(stat -c %s "$_z") / 1048576 + 1 )); _znum=$(wc -l < "$T/paths")
  _umb=$(awk '$1 ~ /^[0-9]+$/ && NF >= 4 { n += $1 } END { printf "%d", n / 1048576 + 1 }' "$T/names")
  { [ "$_umb" -le "${WASP_LIBRARY_MAX_MB:-1024}" ] && [ "$_znum" -le 60000 ] && [ "$_umb" -le $((_zmb * 60 + 20)) ]; } \
    || _die "It would unpack to ${_umb} MB in ${_znum} files, from ${_zmb} MB. Nothing was unpacked."
  _free=$(df -Pm "$KEEP" | awk 'NR == 2 { print $4 }')
  [ "${_free:-0}" -ge $((_umb * 3 + 300)) ] || _die "Not enough disk space: ${_free} MB free, $((_umb * 3 + 300)) MB wanted."
  _tops=$(cut -d/ -f1 "$T/paths" | sort -u)
  [ "$_tops" = "$_name" ] || _die "The zip holds '$(printf '%s' "$_tops" | tr '\n' ' ' | _plain | cut -c1-60)', not ${_name}. Nothing was installed."
  mkdir "$T/x"; unzip -q -o "$_z" -d "$T/x" >/dev/null 2>&1 || _die "It does not unpack."
  [ -z "$(find "$T/x" ! -type f ! -type d | head -1)" ] || _die "It holds something that is neither a file nor a folder. Nothing was installed."
  _kind=""; _new=""
  if head -c 8192 "$T/x/$_name/style.css" 2>/dev/null | grep -qi 'Theme Name:'; then _kind=theme; _new=$(_ver_of "$T/x/$_name/style.css")
  elif _pf=$(_main_of "$T/x/$_name"); then _kind=plugin; _new=$(_ver_of "$_pf")
  else _die "It is neither a theme nor a plugin."; fi
  _dir="$C/${_kind}s/$_name"; _old=""; [ -d "$_dir" ] && _old=$(_here_ver "$_kind" "$_name")
  if [ -n "$_old" ] && [ -n "$_new" ] && _older "$_new" "$_old"; then
    _die "The Hive's ${_name} is ${_new}, older than ${_old} here. Nothing was installed." "An older version can bring back a hole that was closed. If you want it all the same: wp-plugins.sh install-file"
  fi
  _top=$(_seen "$_kind" "$_name")
  if [ -n "$_top" ] && [ -n "$_new" ] && _older "$_new" "$_top"; then
    _die "The Hive's ${_name} is ${_new}, and this VM has had ${_top}. Nothing was installed." "If you want the older one all the same: wp-plugins.sh install-file"
  fi
  _ok "A ${_kind}: ${_name} ${_new:-(it gives no version)}${_old:+   (here now: ${_old})}"

  # The rules that look for malware, over what is about to go in.
  : > "$T/found"
  WASP_FINDINGS_OUT="$T/found" "$BIN/wp-malware-scan.sh" --path "$T/x" yara > "$T/scan" 2>&1; _src=$?
  if grep -qE '^(CRITICAL|HIGH)' "$T/found"; then
    grep -E '^(CRITICAL|HIGH)' "$T/found" | head -8 | _plain | cut -c1-200 | sed 's/^/      /' >&2
    _ev library.refused high "The malware rules found something in a package from the Hive" name="$_name" sha256="$_got"
    _die "The malware rules found this in it. Nothing was installed." "If the vendor's own copy has it too, it may be a false alarm: wp-plugins.sh install-file installs without this check."
  fi
  # No findings from a scan that did not run are not a clean result.
  { [ "$_src" -le 1 ] && { [ -s "$T/found" ] || grep -q 'No signature matches' "$T/scan"; }; } || _die "The malware scan did not run, so nothing was installed." "$(tail -1 "$T/scan" | _plain | cut -c1-160)"
  _ok "The malware rules find nothing in it"
  [ "$_only" = 0 ] || { echo "  Nothing was installed: this was only the check."; return 0; }

  _saved="$KEEP/${_kind}s-${_name}.tar.gz"
  if [ -d "$_dir" ]; then
    { tar -czf "$_saved.new" -C "$C/${_kind}s" "$_name" && mv "$_saved.new" "$_saved"; } || _die "The version here could not be kept, so it was not replaced."
    _ok "The version here is kept (undo: doas wasp-library.sh undo ${_name})"
  fi
  chmod 755 "$KEEP" "$T" "$T/dl"; chmod 644 "$_z"          # wp-cli's container reads it as another user
  "$BIN/wp-plugins.sh" install-file "$_z" --sha256 "$_got" $_act > "$T/out" 2>&1; _irc=$?
  chmod 700 "$KEEP"
  grep -E '✗|⚠|Activated' "$T/out" | sed 's/^ */    /'
  # What failed must not stay (10.81): neither half a plugin after a full disk,
  # nor one that takes the site down.
  _why=""
  if [ "$_irc" != 0 ] || [ ! -d "$_dir" ]; then _why="It was not installed as it should be"; sed 's/^/    /' "$T/out" | tail -12 >&2
  elif [ "$(_here_ver "$_kind" "$_name")" != "$_new" ]; then _why="What is there now is not ${_new:-the version from the zip}"
  elif [ -n "$_act" ] && ! grep -q 'Activated and verified active' "$T/out"; then _why="It did not become active"
  elif ! "$BIN/wp-health-check.sh" wordpress 80 >/dev/null 2>&1; then _why="The site does not answer as it should since"; fi
  if [ -n "$_why" ]; then
    echo "  ✗ ${_why}." >&2
    _ev library.failed high "A package from the Hive was taken out again: ${_why}" name="$_name" kind="$_kind" version="$_new" sha256="$_got"
    if [ -n "$_old" ]; then _back "$_kind" "$_name"
    elif [ -d "$_dir" ]; then
      [ "$_kind" = plugin ] && "$BIN/wp-plugins.sh" deactivate "$_name" >/dev/null 2>&1
      rm -rf "${KEEP:?}/failed-${_name:?}"
      mv "$_dir" "$KEEP/failed-$_name" || _die "It could not be taken out: $_dir"
      _ok "Taken out of the site. It was not there before. To look at it: $KEEP/failed-$_name"
    fi
    "$BIN/wp-health-check.sh" wordpress 80 >/dev/null 2>&1 && _note "The site answers." || echo "  ✗ The site still does not answer: doas validate-wordpress.sh" >&2
    exit 1
  fi
  _remember "$_kind" "$_name" "$_new"
  _ev library.installed info "Installed from the WASP Hive's library" name="$_name" kind="$_kind" version="$_new" was="${_old:-none}" sha256="$_got"
  _ok "${_name} ${_new} is installed, and the site answers"
  [ -z "$_old" ] || _note "This keeps the files of the version before, not the database: an update can change that too."
}

_back() { # kind slug
  _d="$C/${1}s"; _t="$KEEP/${1}s-${2}.tar.gz"
  [ -n "$T" ] || T=$(mktemp -d "$KEEP/.work.XXXXXX") || exit 1
  # Unpacked in full and compared before the live one is touched.
  rm -rf "$T/back"
  { mkdir "$T/back" && tar -xzf "$_t" -C "$T/back" && [ -d "$T/back/$2" ] \
    && [ "$(tar -tzf "$_t" | grep -vc '/$')" = "$(find "$T/back/$2" ! -type d | wc -l)" ]; } || _die "The kept copy cannot be unpacked: $_t" "The site's files were not touched."
  rm -rf "$T/replaced"
  SWAP="$_d/$2$TAB$T/replaced"
  if [ -d "$_d/$2" ]; then mv "$_d/$2" "$T/replaced" || { SWAP=""; _die "The version here could not be set aside. Nothing was changed."; }; fi
  # On one filesystem this is a rename: all of it or nothing.
  mv "$T/back/$2" "$_d/$2" || { _unswap; _die "Could not put it back. What was live is live again; the kept copy is $_t"; }
  SWAP=""
  _ok "The version from before is back: ${2} $(_here_ver "$1" "$2")"
  _ev library.undone info "The previous version was put back" name="$2" kind="$1"
}

case "${1:-}" in
  list) do_list ;;
  install) shift; do_install 0 "$@" ;;
  check) shift; do_install 1 "$@" ;;
  undo)
    case "${2:-}" in ''|.*|*[!A-Za-z0-9._-]*) _die "Which one?" ;; esac
    for _k in theme plugin; do
      [ -f "$KEEP/${_k}s-$2.tar.gz" ] && [ -d "$C/${_k}s/$2" ] && { _back "$_k" "$2"; exit 0; }
    done
    _die "Nothing is kept of $2." ;;
  key)
    if [ -z "${2:-}" ]; then
      _k=$(_key)
      [ -n "$_k" ] && { echo "  Packages must be signed with:  $_k"; exit 0; }
      echo "  No key is set, so a package needs --sha256."
      _note "Make one, once, on your own computer:   minisign -G -p library.pub -s library.key"
      _note "Tell each VM the public half:           doas wasp-library.sh key RW..."
      _note "Sign before you upload:                 minisign -Sm theme.zip -s library.key"
      exit 0
    fi
    printf '%s\n' "$2" | grep -qxE 'RW[A-Za-z0-9+/=]{54}' || _die "That is not a minisign public key: 56 characters that begin with RW"
    { printf 'untrusted comment: packages from the WASP Hive must be signed with this key\n%s\n' "$2" > "$KEYF.new" && chmod 644 "$KEYF.new" && mv "$KEYF.new" "$KEYF"; } || exit 1
    _ev library.key high "The key for packages from the Hive was set" key="$2"
    _ok "Set. Packages signed with it need no --sha256." ;;
  *) sed -n '5,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
