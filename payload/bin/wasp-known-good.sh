#!/bin/sh
# =============================================================================
# wasp-known-good.sh — is this file the one its author published?
# =============================================================================
#   wasp-known-good.sh classify <site root> [--live]   one line per PHP or
#                              JavaScript file:  status<TAB>path<TAB>belongs to
#   wasp-known-good.sh status                 what each plugin and theme of this
#                                             site is compared with
#   wasp-known-good.sh vendor plugins/<dir>|themes/<dir> <file.zip>
#                              compare a paid plugin or theme with the zip its
#                              vendor gave you, from now on
#   wasp-known-good.sh record  plugins/<dir>|themes/<dir>
#                              take the files as they are now as the new record,
#                              after you have reviewed a change
#   wasp-known-good.sh paid    each paid or bespoke plugin and theme next to its
#                              vendor's zip, in words: files too many, files that
#                              differ, a zip of an older version, no zip at all
#   wasp-known-good.sh fingerprint [plugins/<dir>] [<file.zip>]   one short code
#                              for all its files: the same version is the same on
#                              every site, and in the vendor's zip
#   wasp-known-good.sh leftovers [--remove]   files of older WordPress versions
#                              that are still here; --remove moves them to
#                              /var/lib/wp-quarantine
#
# WHY. A signature finds malware somebody has seen before. Comparing with the
# published copy finds a file that does not belong, whatever is in it. The
# malware scan asks this first and keeps its looser rules for what is left
# (10.66).
#
# WHAT A FILE IS COMPARED WITH
#   WordPress core, its own themes   the pinned image
#   a wordpress.org plugin           wordpress.org's SHA-256 list for that version;
#                                    its zip when the list omits a file
#   a wordpress.org theme            its zip: there is no list for themes
#   WASP Starter                     the WASP release on this VM
#   a paid or bespoke one            the vendor's zip, if you gave it one. Else
#                                    the files as WASP first saw them: that
#                                    shows a later change, and says nothing about
#                                    what was there on the first day
#
# STATUS, one per file
#   verified   identical to the published copy
#   modified   published under this name, with other content
#   added      in a published plugin, theme or core folder, and not part of it
#   leftover   shipped by an older WordPress, named in its own list of files to
#              delete, and still here
#   orphan     in a folder under plugins/ that holds no plugin
#   changed    differs from the first record, and the version did not change
#   recorded   no published copy; unchanged since the first record (or new to it)
#   outside    belongs to nothing: beside the plugins, in languages, at the root
#   unknown    could not be compared now (no answer from wordpress.org)
# Lines that start with "component" are about a whole plugin or theme.
#
# The lists and records are in /var/lib/wp-malware-scan/known-good, which the
# WordPress container cannot see, so code running in the site cannot edit them.
# wordpress.org is told the name and version of each plugin and theme, as
# WordPress's own update check already does.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
WP_ROOT="${WASP_KG_ROOT:-/home/wpuser/wp/html}"
KG="${WASP_KG_STATE:-/var/lib/wp-malware-scan/known-good}"
ORG="${WASP_KG_ORG:-https://downloads.wordpress.org}"
TRANSFER="${WASP_TRANSFER_PLUGIN:-/usr/local/lib/wasp/wasp-transfer.zip}"
STAGED="${WASP_STAGED_PAYLOAD:-/etc/wp-install/payload}"
TAB="$(printf '\t')"
umask 077
mkdir -p "$KG/lists" "$KG/seen" "$KG/vendor" || exit 1
W=$(mktemp -d) || exit 1; trap 'rm -rf "$W"' EXIT

# One name for each file kind that can run: here, in the browser or on the server.
_files() { find "$@" -type f \( -name '*.php' -o -name '*.php[0-9]' -o -name '*.phtml' -o -name '*.phar' -o -name '*.inc' -o -name '*.js' \) -exec sha256sum {} + 2>/dev/null; }
_safe() { case "$1" in ''|.*|*[!A-Za-z0-9.+_-]*) return 1 ;; esac; }
# _get <url> <file>: 0 fetched, 4 not published, 1 no answer.
_get() {
  _c=$(curl -sSL --proto '=https' --proto-redir '=https' --max-time 90 --max-filesize 157286400 -w '%{http_code}' -o "$2" "$1" 2>/dev/null) || _c=000
  case "$_c" in 200) [ -s "$2" ] ;; 404) rm -f "$2"; return 4 ;; *) rm -f "$2"; return 1 ;; esac
}
# _ziplist <zip> <out>: "sha256<TAB>path inside the plugin or theme folder".
_ziplist() {
  rm -rf "$W/z"; mkdir -p "$W/z"
  unzip -q -o "$1" -d "$W/z" >/dev/null 2>&1 || { rm -rf "$W/z"; return 1; }
  # A vendor's bundle may hold the installable zip beside its manual: use the
  # folder that has a plugin or theme in it.
  _top=""
  for _d in "$W/z"/*/; do [ -d "$_d" ] || continue
    if [ -f "${_d}style.css" ] || [ -n "$(_main "${_d%/}")" ]; then _top="${_d%/}"; break; fi
  done
  [ -n "$_top" ] || { rm -rf "$W/z"; return 1; }
  (cd "$_top" && _files .) | sed 's/^\([0-9a-f]\{64\}\)  \.\//\1'"$TAB"'/' > "$2"
  rm -rf "$W/z"; [ -s "$2" ]
}
# _main <dir>: the file with the plugin's header.
_main() {
  _b=${1##*/}
  for _p in "$1/$_b.php" "$1"/*.php; do
    [ -f "$_p" ] && head -c 8192 "$_p" | grep -aqiE '^[[:space:]*/#@<?ph]*Plugin Name:' && { printf '%s' "$_p"; return; }
  done
}
_ver() { head -c 8192 "$1" 2>/dev/null | tr '\r' '\n' | sed -n 's/^[[:space:]*\/#@]*[Vv]ersion:[[:space:]]*//p' | head -1 | sed 's/[[:space:]]*\(\*\/.*\)\{0,1\}$//'; }

# _own <mu-plugin>: is it the release's, with this VM's own sign-in address and
# two-factor settings filled in? Only plain values count: anything else written
# there is a change like any other.
_own() {
  cp "$STAGED/mu-plugins/${1##*/}" "$W/mu" || return 1
  if grep -q '_PLACEHOLDER' "$W/mu"; then
    _sl=$(sed -n "s/^ *define( 'WPVM_LOGIN_SLUG', '\([a-z0-9-]*\)' );\$/\1/p" "$1" | head -1)
    _en=$(sed -n "s/^ *define( 'WPVM_MFA_ENFORCE', \([01]\) );\$/\1/p" "$1" | head -1)
    _gr=$(sed -n "s/^ *define( 'WPVM_MFA_GRACE_DAYS', \([0-9]*\) );\$/\1/p" "$1" | head -1)
    sed -i -e "s|WPVM_SLUG_PLACEHOLDER|${_sl}|g" -e "s|WPVM_MFA_ENFORCE_PLACEHOLDER|${_en}|g" -e "s|WPVM_MFA_GRACE_PLACEHOLDER|${_gr}|g" "$W/mu"
  fi
  cmp -s "$1" "$W/mu"
}

# _published <plugins|themes> <slug> <version>: prints the list to compare with,
# or none | unpublished | noanswer.
_published() {
  _l="$KG/lists/$1_$2_$3"
  [ -s "$_l.tsv" ] && { printf '%s' "$_l.tsv"; return; }
  [ -n "$(find "$_l.none" -mtime -7 2>/dev/null)" ] && { cat "$_l.none"; return; }
  if [ "$1" = plugins ]; then
    _get "$ORG/plugin-checksums/$2/$3.json" "$W/j"; _r=$?
    if [ "$_r" = 0 ]; then
      jq -r '.files | to_entries[] | .key as $k | (.value.sha256 // empty) | if type == "array" then .[] else . end | "\(.)\t\($k)"' "$W/j" > "$W/l" 2>/dev/null && [ -s "$W/l" ] \
        && mv "$W/l" "$_l.tsv" && { printf '%s' "$_l.tsv"; return; }
      printf noanswer; return
    fi
  else
    _get "$ORG/theme/$2.$3.zip" "$W/j"; _r=$?
    if [ "$_r" = 0 ]; then
      _ziplist "$W/j" "$W/l" && mv "$W/l" "$_l.tsv" && { printf '%s' "$_l.tsv"; return; }
      printf noanswer; return
    fi
  fi
  [ "$_r" = 4 ] || { printf noanswer; return; }
  # Not that version. Is there such a plugin at all? One that claims a version
  # its author never published is worth a line; a paid one is not.
  _k=none
  if [ "$1" = plugins ]; then
    _hc=$(curl -sSIL --proto '=https' --max-time 30 -o /dev/null -w '%{http_code}' "$ORG/plugin/$2.zip" 2>/dev/null) || _hc=000
    case "$_hc" in 200) _k=unpublished ;; 404) ;; *) printf noanswer; return ;; esac
  fi
  printf '%s' "$_k" > "$_l.none"; printf '%s' "$_k"
}

# The plugins and themes of a site: type, folder, version, what to compare with.
_components() {
  for _t in plugins themes; do
    for _d in "$1/wp-content/$_t"/*/; do
      [ -d "$_d" ] && [ ! -L "${_d%/}" ] || continue
      _d=${_d%/}; _s=${_d##*/}
      if [ "$_t" = plugins ]; then _m=$(_main "$_d"); else _m="$_d/style.css"; [ -f "$_m" ] || _m=""; fi
      if [ -z "$_m" ]; then printf '%s\t%s\t-\torphan\n' "$_t" "$_s"; continue; fi
      _v=$(_ver "$_m")
      if ! _safe "$_s" || ! _safe "$_v"; then printf '%s\t%s\t-\tnone\n' "$_t" "$_s"; continue; fi
      # WASP's own theme is compared with the signed release on this VM (10.86).
      if [ "$_t/$_s" = themes/wasp-starter ] && [ -d "$STAGED/themes/wasp-starter" ]; then
        (cd "$STAGED/themes/wasp-starter" && find . -type f -exec sha256sum {} +) | sed 's/^\([0-9a-f]*\) [ *]\.\//\1\t/' > "$W/starter.tsv"; _w="$W/starter.tsv"
      elif [ -s "$KG/vendor/${_t}_${_s}_${_v}.tsv" ]; then _w="$KG/vendor/${_t}_${_s}_${_v}.tsv"
      else _w=$(_published "$_t" "$_s" "$_v"); fi
      printf '%s\t%s\t%s\t%s\n' "$_t" "$_s" "$_v" "$_w"
    done
  done
}

# _join <components> <hashes>: status<TAB>path<TAB>belongs to
_join() {
  awk -F '\t' -v root="$ROOT/" -v kg="$KG/seen/" '
    FILENAME == ARGV[1] {
      k = $1 "/" $2; ver[k] = $3; basis[k] = $4
      if (substr($4, 1, 1) == "/") { while ((getline l < $4) > 0) { i = index(l, "\t"); p = substr(l, i + 1); ok[k "/" p, substr(l, 1, i - 1)] = 1; name[k "/" p] = 1 } close($4) }
      else if ($4 == "none" || $4 == "unpublished" || $4 == "other") {
        f = kg $1 "_" $2 "_" $3 ".tsv"
        while ((getline l < f) > 0) { i = index(l, "\t"); seen[k] = 1; was[k "/" substr(l, i + 1)] = substr(l, 1, i - 1) } close(f) }
      next }
    { s = substr($0, 1, 64); p = substr($0, 67); r = p; if (index(r, root) == 1) r = substr(r, length(root) + 1)
      if (r !~ /^wp-content\/(plugins|themes)\/[^\/]+\//) { print "outside\t" p "\t-\t" s; next }
      split(r, a, "/"); k = a[2] "/" a[3]; q = substr(r, 12); b = basis[k]; who = a[3] " " ver[k]
      if (substr(b, 1, 1) == "/") st = ((q, s) in ok) ? "verified" : ((q in name) ? "modified" : "added")
      else if (b == "orphan") st = "orphan"
      else if (b == "noanswer") st = "unknown"
      else if (k in seen) st = (was[q] == s) ? "recorded" : "changed"
      else st = "recorded"
      print st "\t" p "\t" who "\t" s }' "$1" "$2"
}

_classify() {
  ROOT=$(cd "$1" 2>/dev/null && pwd) || { echo "no such folder: $1" >&2; return 1; }
  _components "$ROOT" > "$W/c"
  _files "$ROOT" > "$W/h"
  _join "$W/c" "$W/h" > "$W/s"

  # wordpress.org's list sometimes omits files that are in its own download
  # (Elementor 4.4.2). Before calling one added, look in the zip, once.
  awk -F '\t' '$1 == "added" { print $3 }' "$W/s" | sort -u | while read -r _s _v; do
    _l="$KG/lists/plugins_${_s}_${_v}"
    [ -f "$_l.tsv" ] && [ ! -e "$_l.zip-read" ] || continue
    _get "$ORG/plugin/$_s.$_v.zip" "$W/j"; _r=$?
    if [ "$_r" = 0 ] && _ziplist "$W/j" "$W/l"; then cat "$W/l" >> "$_l.tsv"; : > "$_l.zip-read"
    elif [ "$_r" = 4 ]; then : > "$_l.zip-read"
    else echo "$_s $_v" >> "$W/nozip"; fi
  done
  _join "$W/c" "$W/h" > "$W/s"
  if [ -s "$W/nozip" ]; then
    awk -F '\t' -v OFS='\t' 'FILENAME == ARGV[1] { n[$0] = 1; next } $1 == "added" && ($3 in n) { $1 = "unknown" } { print }' "$W/nozip" "$W/s" > "$W/s2" && mv "$W/s2" "$W/s"
  fi

  # Another product under a published name (10.67): most of the PUBLISHED files
  # are missing or different. Counting what was added instead let eleven planted
  # files in a five-file plugin pass as "another product", one mild line. Such a
  # folder is then held against its first record, like a paid one.
  awk -F '\t' -v OFS='\t' '
    pass == 1 { if ($3 != "-") { n[$3]++; if ($1 == "verified") v[$3]++; if ($1 == "modified" || $1 == "added") d[$3]++ } next }
    { k = $2 " " $3; if (substr($4, 1, 1) == "/" && d[k] > 10) {
        p = 0; split("", seen)
        while ((getline l < $4) > 0) { f = substr(l, index(l, "\t") + 1); if (f ~ /\.(php[0-9]?|phtml|phar|inc|js)$/ && !(f in seen)) { seen[f] = 1; p++ } } close($4)
        if (v[k] * 2 < p) { print k, d[k] " of " n[k] > out; $4 = "other" } }
      print }' out="$W/other" pass=1 "$W/s" pass=2 "$W/c" > "$W/c2" && mv "$W/c2" "$W/c"
  if [ -s "$W/other" ]; then
    _join "$W/c" "$W/h" > "$W/s"
    awk -F '\t' -v OFS='\t' '{ print "component", $1, "other-product", $2 }' "$W/other" >> "$W/s"
  fi

  # Core, and what WordPress ships in wp-content, against the pinned image.
  # Its list is MD5 and names .php and .js files, so only those are judged by it.
  if [ -s "${WASP_KG_PRISTINE:-}" ]; then
    awk -F '\t' '$1 != "verified" && $2 ~ /\.(php|js)$/ { print $2 }' "$W/s" | tr '\n' '\0' | xargs -0 md5sum 2>/dev/null > "$W/m"
    # Another WordPress version than the image's has files the image lacks.
    _same=0; _vs=$(md5sum "$ROOT/wp-includes/version.php" 2>/dev/null | cut -d' ' -f1)
    [ -n "$_vs" ] && grep -q "^$_vs  \./wp-includes/version.php$" "$WASP_KG_PRISTINE" && _same=1
    # What WordPress's own updater deletes and a copied-over update leaves behind.
    _uc=wp-admin/includes/update-core.php; : > "$W/old"
    grep -q "^$(md5sum "$ROOT/$_uc" 2>/dev/null | cut -d' ' -f1)  \./$_uc$" "$WASP_KG_PRISTINE" \
      && grep -oE "'wp-(admin|includes)/[^']+'" "$ROOT/$_uc" | tr -d "'" > "$W/old"
    awk -v root="$ROOT/" -v same="$_same" -v old="$W/old" '
      BEGIN { FS = "\t"; while ((getline l < old) > 0) was[l] = 1 }
      function gone(f) { if (f in was) return 1; while (sub(/[^\/]+\/?$/, "", f) && f != "") if (f in was) return 1; return 0 }
      FILENAME == ARGV[1] { core[substr($0, 1, 32), substr($0, 37)] = 1; name[substr($0, 37)] = 1; next }
      FILENAME == ARGV[2] { md[substr($0, 35)] = substr($0, 1, 32); next }
      { r = $2; if (index(r, root) == 1) r = substr(r, length(root) + 1)
        if ($2 in md && ((md[$2], r) in core)) $1 = "verified"
        else if (same && $2 in md && r ~ /^wp-(admin|includes)\//) $1 = (r in name) ? "modified" : (gone(r) ? "leftover" : "added")
        else if (r ~ /^wp-(admin|includes)\//) $1 = "core"
        if (r ~ /^wp-(admin|includes)\// || (r in name)) $3 = "WordPress core"
        print $1 "\t" $2 "\t" $3 "\t" $4 }' "$WASP_KG_PRISTINE" "$W/m" "$W/s" > "$W/s2" && mv "$W/s2" "$W/s"
  fi
  # What WASP itself put in the site: its must-use plugins and the plugin a site
  # is pulled with. By content, against the signed release, never by name: a name
  # is the first thing malware would borrow (10.67).
  : > "$W/own"; : > "$W/fake"
  awk -F '\t' -v r="$ROOT/wp-content/mu-plugins/" '$1 == "outside" && index($2, r) == 1 { print $2 }' "$W/s" | while IFS= read -r _f; do
    [ -f "$STAGED/mu-plugins/${_f##*/}" ] && [ "${_f%/*}" = "$ROOT/wp-content/mu-plugins" ] || continue
    if _own "$_f"; then printf '%s\n' "$_f" >> "$W/own"; else printf '%s\n' "$_f" >> "$W/fake"; fi
  done
  _tp="$ROOT/wp-content/plugins/wasp-transfer/wasp-transfer.php"
  [ -f "$_tp" ] && unzip -p "$TRANSFER" wasp-transfer/wasp-transfer.php 2>/dev/null | cmp -s - "$_tp" && printf '%s\n' "$_tp" >> "$W/own"
  if [ -s "$W/fake" ]; then
    awk -F '\t' -v OFS='\t' 'FILENAME == ARGV[1] { o[$0] = 1; next } ($2 in o) { $1 = "modified"; $3 = "WASP" } { print }' "$W/fake" "$W/s" > "$W/s2" && mv "$W/s2" "$W/s"
  fi
  if [ -s "$W/own" ]; then
    awk -F '\t' -v OFS='\t' 'FILENAME == ARGV[1] { o[$0] = 1; next } ($2 in o) { $1 = "verified"; $3 = "WASP" } { print }' "$W/own" "$W/s" > "$W/s2" && mv "$W/s2" "$W/s"
  fi

  # The first record of what has no published copy. Only for this site itself:
  # an import being checked is not a state to remember.
  # A theme that ships with WordPress was just compared with the image: nothing
  # to record and nothing to say (10.68).
  awk -F '\t' -v r="$ROOT/wp-content/" '$1 != "component" && index($2, r) == 1 { split(substr($2, length(r) + 1), a, "/"); k = a[1] "/" a[2]; n[k]++; if ($1 == "verified") v[k]++ }
    END { for (k in n) if (v[k] == n[k]) print k }' "$W/s" > "$W/whole"
  while IFS="$TAB" read -r _t _s _v _w; do
    case "$_w" in /*) ;; *) grep -qxF "$_t/$_s" "$W/whole" && continue ;; esac
    case "$_w" in other) ;; none|unpublished|noanswer|orphan) printf 'component\t%s %s\t%s\t%s\n' "$_s" "$_v" "$_w" "$_t/$_s" ;; *) continue ;; esac
    [ "${2:-}" = --live ] && [ "$_v" != - ] || continue
    case "$_w" in none|unpublished|other) ;; *) continue ;; esac
    _o="$KG/seen/${_t}_${_s}_${_v}.tsv"; [ -e "$_o" ] && continue
    if ls "$KG/seen/${_t}_${_s}_"[0-9]*.tsv >/dev/null 2>&1; then printf 'component\t%s %s\tnew-version\t%s\n' "$_s" "$_v" "$_t/$_s"
    else printf 'component\t%s %s\tfirst-seen\t%s\n' "$_s" "$_v" "$_t/$_s"; fi
    _record "$_t" "$_s" "$_v"
  done < "$W/c" >> "$W/s"
  awk -F '\t' -v OFS='\t' '$1 == "component" { print; next } { print $1, $2, $3 }' "$W/s"
}
_record() {
  mkdir -p "$KG/${4:-seen}"
  awk -v d="$ROOT/wp-content/$1/$2/" 'substr($0, 67, length(d)) == d { print substr($0, 1, 64) "\t" substr($0, 67 + length(d)) }' "$W/h" > "$W/r" \
    && mv "$W/r" "$KG/${4:-seen}/$1_$2_$3.tsv"
}

_named() {   # plugins/<dir> -> T S V, or say why not
  T=${1%%/*}; S=${1#*/}
  case "$T" in plugins|themes) ;; *) return 1 ;; esac
  _safe "$S" && [ -d "$WP_ROOT/wp-content/$T/$S" ] || return 1
  if [ "$T" = plugins ]; then _m=$(_main "$WP_ROOT/wp-content/$T/$S"); else _m="$WP_ROOT/wp-content/$T/$S/style.css"; fi
  V=$(_ver "$_m"); _safe "$V"
}

case "${1:-}" in
classify) [ $# -ge 2 ] || { sed -n '5,7p' "$0"; exit 2; }
  _classify "$2" "${3:-}" ;;
status)
  ROOT="$WP_ROOT"; _components "$ROOT" | while IFS="$TAB" read -r _t _s _v _w; do
    case "$_w" in
      "$KG/vendor/"*) _x="the vendor's zip, or the files, you approved" ;;
      "$W/starter.tsv") _x="the copy in the WASP release on this VM" ;;
      /*) _x="wordpress.org's published copy" ;;
      none) _x="no published copy: the files as first seen$( [ -e "$KG/seen/${_t}_${_s}_${_v}.tsv" ] && printf ' on %s' "$(date -r "$KG/seen/${_t}_${_s}_${_v}.tsv" +%Y-%m-%d 2>/dev/null)")" ;;
      unpublished) _x="on wordpress.org, but not this version: the files as first seen" ;;
      orphan) _x="nothing: no plugin or theme in this folder" ;;
      *) _x="nothing just now: wordpress.org did not answer" ;;
    esac
    printf '  %-46s %s\n' "$_t/$_s $_v" "$_x"
  done ;;
paid)
  # What a paid plugin or theme looks like next to its vendor's zip, in words.
  # 0 nothing to do, 1 something is.
  ROOT="$WP_ROOT"; _classify "$ROOT" > "$W/all" 2>/dev/null; _any=0; _todo=0
  while IFS="$TAB" read -r _t _s _v _w; do
    case "$_w" in "$KG/vendor/"*) _how=zip ;; none|unpublished|other) _how=seen ;; *) continue ;; esac
    # A theme that ships with WordPress is compared with the image.
    [ "$_how" = seen ] && grep -qxF "$_t/$_s" "$W/whole" 2>/dev/null && continue
    _any=1; _wd=plugin; [ "$_t" = themes ] && _wd=theme
    _na=$(awk -F '\t' -v w="$_s $_v" '$3 == w && $1 == "added"' "$W/all" | wc -l | tr -d ' ')
    _nm=$(awk -F '\t' -v w="$_s $_v" '$3 == w && ($1 == "modified" || $1 == "changed")' "$W/all" | wc -l | tr -d ' ')
    _old=$(find "$KG/vendor" -name "${_t}_${_s}_[0-9]*.tsv" 2>/dev/null | sed "s/.*_\([^_]*\)\.tsv\$/\1/" | sort -V | tail -1)
    if [ "$_how" = zip ] && [ $((_na + _nm)) = 0 ]; then echo "  ✔  $_s $_v: every file is as in its vendor's zip"; continue; fi
    _todo=1
    if [ "$_how" = zip ]; then
      [ "$_na" = 0 ] || echo "  ✗  This paid $_wd has $_na file(s) that are not in its vendor's zip: $_s $_v"
      [ "$_nm" = 0 ] || echo "  ✗  This paid $_wd has $_nm file(s) that differ from its vendor's zip: $_s $_v"
      awk -F '\t' -v w="$_s $_v" -v r="$ROOT/" '$3 == w && ($1 == "modified" || $1 == "added") { if (++n <= 10) print "       " substr($2, length(r) + 1) } END { if (n > 10) print "       … and " n - 10 " more" }' "$W/all"
      echo "     Not written by the $_wd itself? Then:  wp-forensics.sh timeline --around <file>"
    elif [ -n "$_old" ]; then
      echo "  ⚠  $_s is now $_v, and the zip WASP has is of $_old. Get the zip of $_v from the vendor, then:"
      echo "     doas wasp-known-good.sh vendor $_t/$_s <file.zip>"
    else
      echo "  ⚠  $_s $_v has no vendor's zip: WASP knows only the files it found here$([ "$_nm" = 0 ] || echo "; $_nm changed since")."
      echo "     A file that was already bad then is not noticed. Get the zip of $_v from the vendor, then:"
      echo "     doas wasp-known-good.sh vendor $_t/$_s <file.zip>"
    fi
  done < "$W/c"
  [ "$_any" = 1 ] || echo "  ✔  No paid or bespoke plugins or themes: all are compared with WordPress.org"
  exit "$_todo" ;;
fingerprint)
  # One line for all the files of a plugin or theme that can run (10.74). The
  # same version from the same vendor has the same one on every site; two sites
  # that differ are one site that was changed. Or a zip, to compare with.
  _fp() { LC_ALL=C sort -t "$TAB" -k2 "$1" | sha256sum | cut -c1-16; }
  _fz="${3:-}"; [ -f "${2:-}" ] && { _fz=$2; set -- "$1"; }
  if [ -n "$_fz" ]; then _ziplist "$_fz" "$W/l" || { echo "✗  $_fz is not a zip with a plugin or theme in it" >&2; exit 1; }; printf '%s  %s\n' "$(_fp "$W/l")" "${_fz##*/}"; fi
  [ $# -ge 2 ] || { [ -n "$_fz" ] && exit 0; set -- "$1" $(cd "$WP_ROOT/wp-content" && find plugins themes -mindepth 1 -maxdepth 1 -type d ! -name '* *' | sort); }
  shift
  for _fc in "$@"; do
    [ -f "$_fc" ] && continue
    _named "$_fc" || continue
    (cd "$WP_ROOT/wp-content/$T/$S" && _files .) | sed 's/^\([0-9a-f]\{64\}\)  \.\//\1'"$TAB"'/' > "$W/f"
    [ -s "$W/f" ] && printf '%s  %s %s\n' "$(_fp "$W/f")" "$S" "$V"
  done
  exit 0 ;;
installed)
  # From wp-plugins.sh install-file: the zip just installed is what its files
  # should be, unless WordPress.org has a copy of its own.
  [ $# = 3 ] && _named "$2" && [ -f "$3" ] || exit 1
  case "$(_published "$T" "$S" "$V")" in none|unpublished) ;; *) exit 0 ;; esac
  _ziplist "$3" "$W/l" && mv "$W/l" "$KG/vendor/${T}_${S}_${V}.tsv" || exit 1
  echo "  ✔  $S $V: this zip is kept as the list its files are compared with"
  exit 0 ;;
leftovers)
  ROOT="$WP_ROOT"
  if [ ! -s "${WASP_KG_PRISTINE:-}" ]; then
    WASP_KG_PRISTINE="$W/core"
    podman run --rm --entrypoint sh "$(podman inspect wordpress --format '{{.ImageName}}' 2>/dev/null)" \
      -c 'cd /usr/src/wordpress && find . \( -name "*.php" -o -name "*.js" \) -type f -exec md5sum {} +' > "$W/core" 2>/dev/null
    [ -s "$W/core" ] || { echo "✗  The WordPress image's own files could not be read: is the container running?" >&2; exit 1; }
  fi
  _classify "$ROOT" | awk -F '\t' '$1 == "leftover" { print $2 }' > "$W/lo"
  _n=$(grep -c . "$W/lo") || _n=0
  if [ "$_n" = 0 ]; then echo "✔ No files of older WordPress versions"; exit 0; fi
  if [ "${2:-}" != --remove ]; then sed "s#^$ROOT/#  #" "$W/lo"; echo "  $_n file(s). WordPress no longer uses them. To move them away: wasp-known-good.sh leftovers --remove"; exit 0; fi
  _q="${WASP_KG_QUARANTINE:-/var/lib/wp-quarantine}/old-core-$(date +%Y%m%d-%H%M%S)"
  while IFS= read -r _f; do _d="$_q/${_f#"$ROOT"/}"; mkdir -p "${_d%/*}" && mv "$_f" "$_d"; done < "$W/lo"
  echo "✔ $_n file(s) of older WordPress versions moved to $_q"
  exit 0 ;;
vendor|record)
  [ $# -ge 2 ] && _named "$2" || { echo "✗  Name a plugin or theme folder of this site, such as plugins/elementor-pro" >&2; exit 1; }
  ROOT="$WP_ROOT"
  if [ "$1" = record ]; then
    _files "$ROOT/wp-content/$T/$S" > "$W/h"
    # One that has a published copy is compared with that first, so what you
    # reviewed takes its place, as a vendor's zip does.
    case "$(_published "$T" "$S" "$V")" in /*) _record "$T" "$S" "$V" vendor ;; *) _record "$T" "$S" "$V" ;; esac
    echo "✔ $S $V: compared with its files as they are now, from now on"
  else
    [ -f "${3:-}" ] && _ziplist "$3" "$W/l" || { echo "✗  ${3:-(no zip named)} is not a zip with a plugin or theme in it" >&2; exit 1; }
    mv "$W/l" "$KG/vendor/${T}_${S}_${V}.tsv"
    echo "✔ $S $V: compared with the vendor's zip, from now on"
    _classify "$ROOT" | awk -F '\t' -v w="$S $V" '$3 == w && ($1 == "modified" || $1 == "added") { print "   " $1 "  " $2; n++ } END { if (n) print "  " n " file(s) differ. Is the zip for " w "?"; else print "  Every file matches it." }'
  fi
  [ -x /usr/local/bin/wasp-event.sh ] && WASP_EVENT_SOURCE=wasp-known-good /usr/local/bin/wasp-event.sh malware.baseline medium "Known-good record set: $T/$S $V ($1)" component="$T/$S" version="$V" by="${DOAS_USER:-root}" >/dev/null 2>&1
  exit 0 ;;
*) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//' ; exit 2 ;;
esac
