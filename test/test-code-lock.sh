#!/usr/bin/env bash
# test-code-lock.sh — the running site cannot change its own code (10.78)
#
# The mounts wasp-wp-run.sh gives a locked site and the tools' containers; then, where
# namespaces are allowed, those very mounts are made and a "hacked plugin" tries to
# write through them; then the switch itself, with a stand-in for podman.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
echo ""; echo "Code lock (10.78)"
_site() { rm -rf "$1"; mkdir -p "$1"/html/wp-content/{plugins/a,themes/t,mu-plugins,uploads,litespeed} "$1"/html/{wp-includes,wp-admin} "$1/htaccess" "$1/apache-conf"
  for f in index.php wp-config.php .htaccess wp-includes/version.php wp-content/plugins/a/a.php; do echo x > "$1/html/$f"; done; echo x > "$1/htaccess/.htaccess"; }
_suite() { L=$1; SH=$2; PP=$3; D="$T/$L"; W="$D/wp"; mkdir -p "$D/bin"; _site "$W"
  _r() { env PATH="$PP" WASP_WP_ROOT="$W" WASP_CODE_LOCK="$D/lock" WASP_WP_RUN_EXTRA=/nonexistent "$SH" "$REPO/payload/bin/wasp-wp-run.sh" "$@" 2>"$D/err"; }
  _m() { _r --image x --print-mounts; }
  _m | grep -qx "$W/html:/var/www/html" && _m | grep -q 'htaccess:rw$' && [ "$(_r --cli-mounts -- option get home)" = "-v $W/html:/var/www/html" ] && _p "$L: unlocked: the mounts are what they were" || _f "$L: unlocked" "$(_m)"
  printf 'lock=on\nwrite=wp-content/litespeed\nwrite=wp-content/plugins/a\nwrite=wp-content/../../etc\nwrite=/etc\nwrite=wp-content/none\n' > "$D/lock"
  o=$(_m)
  printf '%s\n' "$o" | grep -qx "$W/html:/var/www/html:ro" && printf '%s\n' "$o" | grep -q '\.htaccess:ro$' && printf '%s\n' "$o" | grep -qx "$W/html/wp-content/uploads:/var/www/html/wp-content/uploads" && printf '%s\n' "$o" | grep -q 'litespeed$' && _p "$L: locked: the site and .htaccess read-only, uploads and one cache writable" || _f "$L: locked" "$o"
  printf '%s\n' "$o" | grep -qE 'plugins|\.\.|/etc:|none' && _f "$L: a bad name got through" "$o" || _p "$L: a plugin folder, a way out, or a folder that is not there is never mounted"
  [ "$(_r --cli-mounts -- option get home)" = "-v $W/html:/var/www/html:ro -v $W/html/wp-content/litespeed:/var/www/html/wp-content/litespeed -v $W/html/wp-content/uploads:/var/www/html/wp-content/uploads" ] && [ -z "$(_r --cli-flags -- eval 'x')" ] && _p "$L: the tools' wp-cli gets it read-only as well" || _f "$L: cli" "$(_r --cli-mounts -- option get home)"
  [ "$(_r --cli-mounts -- plugin install x --force)" = "-v $W/html:/var/www/html" ] && [ "$(_r --cli-flags -- plugin install x)" = "--skip-plugins --skip-themes" ] && [ -z "$(_r --cli-flags -- plugin activate x)" ] && _p "$L: an install may write, and runs no plugin's code while it does" || _f "$L: install"
  rm -rf "$W/html/wp-content/litespeed"; ln -s /etc "$W/html/wp-content/litespeed"
  o=$(_m); printf '%s\n' "$o" | grep -q litespeed && _f "$L: a link was mounted" "$o" || { grep -q 'is a link' "$D/err" && _p "$L: a folder a plugin replaced with a link is not mounted"; }
  mv "$W/html/wp-content" "$W/real"; ln -s /etc "$W/html/wp-content"; _m | grep -q 'uploads' && _f "$L: wp-content is a link" || _p "$L: ...nor anything when wp-content itself is one"
  _site "$W"; rm "$W/html/wp-includes/version.php"; _m | grep -qx "$W/html:/var/www/html" && grep -q UNLOCKED "$D/err" && _p "$L: a first start, before WordPress is there, is not locked, and says so" || _f "$L: first start" "$(cat "$D/err")"

  # the switch
  _site "$W"; rm -f "$D/lock"; : > "$D/calls"
  cat > "$D/bin/podman" <<P
#!$SH
echo "\$*" >> "$D/calls"
case "\$*" in
  *ImageName*) echo img ;;
  *Mounts*) cat "$D/mounts" 2>/dev/null ;;
  "exec --user"*) if grep -q 'html false' "$D/mounts" 2>/dev/null && [ ! -e "$D/leaky" ]; then printf 'UPLOADS=yes\nPROBED\n'; else printf 'UPLOADS=yes\nWRITABLE=wp-content/plugins/(new file)\nPROBED\n'; fi ;;
esac
exit 0
P
  printf '#!%s\ngrep -qx lock=on "%s" 2>/dev/null && echo "/var/www/html false" > "%s" || echo "/var/www/html true" > "%s"\n' "$SH" "$D/lock" "$D/mounts" "$D/mounts" > "$D/bin/wasp-wp-run.sh"
  printf '#!%s\n[ ! -e "%s" ] || ! grep -q "html false" "%s" 2>/dev/null\n' "$SH" "$D/breaks" "$D/mounts" > "$D/bin/wp-health-check.sh"; chmod +x "$D"/bin/*
  _l() { out=$(env PATH="$D/bin:$PP" WASP_BIN="$D/bin" WASP_WP_ROOT="$W" WASP_CODE_LOCK="$D/lock" WASP_LOCK_TRIES=2 WASP_LOCK_WAIT=0 "$SH" "$REPO/payload/bin/wasp-code-lock.sh" "$@" 2>&1); rc=$?; }
  _l test; [ $rc = 1 ] && printf '%s' "$out" | grep -q 'plugins/(new file)' && _p "$L: test: an unlocked site is said to be writable, and where" || _f "$L: test" "$rc $out"
  _l on; [ $rc = 0 ] && grep -qx 'write=wp-content/litespeed' "$D/lock" && grep -q 'litespeed)(/|\$)' "$W/apache-conf/wasp-code-lock.conf" && _p "$L: on: locked, a known cache folder stays writable, and runs no PHP" || _f "$L: on" "$rc $out"
  _l status; [ $rc = 0 ] && printf '%s' "$out" | grep -q LOCKED && _p "$L: status" || _f "$L: status" "$out"
  echo "/var/www/html true" > "$D/mounts"; _l status; [ $rc = 1 ] && _p "$L: locked on paper but not in the container is a failure" || _f "$L: paper" "$out"
  _l off; _l status; printf '%s' "$out" | grep -q 'Not locked' && _p "$L: off" || _f "$L: off" "$out"
  _l on; _l allow wp-content/mine; [ $rc = 0 ] && [ -d "$W/html/wp-content/mine" ] && [ "$(stat -c %u "$W/html/wp-content/mine")" = "$(stat -c %u "$W/html/wp-content/uploads")" ] && _p "$L: allow makes a folder that is not there, for the site's user" || _f "$L: allow makes" "$out"
  ln -s /etc "$W/html/wp-content/lnk"; ln -s /nowhere "$W/html/wp-content/lnk2"; b=0; for x in lnk lnk2 none/deep; do _l allow "wp-content/$x"; [ $rc = 1 ] || b=$x; done; [ "$b" = 0 ] && [ ! -e /nowhere ] && _p "$L: allow: a link, or a folder in none, is refused" || _f "$L: allow link" "$b"
  _l allow wp-content/mine; [ $rc = 0 ] && grep -qx write=wp-content/mine "$D/lock" && _l deny wp-content/mine && ! grep -q mine "$D/lock" && grep -qx lock=on "$D/lock" && _p "$L: allow and deny one folder" || _f "$L: allow" "$out"
  b=0; for x in wp-content/plugins/a wp-content/themes wp-content/../x wp-content '' 'wp-content/a b' /etc; do _l allow "$x"; [ $rc = 2 ] || b="$x"; done; [ "$b" = 0 ] && _p "$L: plugins, themes, or anywhere else cannot be allowed" || _f "$L: allowed" "$b"
  _l off; touch "$D/breaks"; _l on; [ $rc = 1 ] && ! grep -qx lock=on "$D/lock" && printf '%s' "$out" | grep -q 'runs as before' && _p "$L: a site that does not answer when locked is unlocked again" || _f "$L: undo" "$rc $out"; rm -f "$D/breaks"
  touch "$D/leaky"; _l on; [ $rc = 1 ] && ! grep -qx lock=on "$D/lock" && _p "$L: a lock that does not hold is not called one" || _f "$L: leaky" "$rc $out"; rm -f "$D/leaky"
  printf '# BEGIN WordPress\n# BEGIN LSCACHE\n' > "$W/htaccess/.htaccess"; touch "$W/html/wp-content/object-cache.php"; mkdir -p "$W/html/wp-content/odd"; : > "$D/calls"; _l check
  [ $rc = 0 ] && printf '%s' "$out" | grep -q 'rules by: LSCACHE' && printf '%s' "$out" | grep -q 'object-cache.php' && printf '%s' "$out" | grep -q 'allow wp-content/odd' && ! grep -q 'rm -f' "$D/calls" && _p "$L: check: names what writes outside the uploads, and changes nothing" || _f "$L: check" "$out"
}
_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
if [ -n "$BB" ]; then mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; _suite busybox "$T/bb/sh" "$T/bb"; fi

# the real mounts, and a "hacked plugin"
if command -v php >/dev/null && unshare -rm true 2>/dev/null; then
  W="$T/real"; _site "$W"; printf 'lock=on\nwrite=wp-content/litespeed\n' > "$T/rl"
  sed -n "/^_PROBE='/,/PROBED/p" "$REPO/payload/bin/wasp-code-lock.sh" | sed "s/^_PROBE='//; s/;'\$/;/" > "$T/probe.php"
  cat > "$T/ns.sh" <<'N'
set -e; mkdir -p "$1/root"; while IFS=: read -r a b o; do case "$b" in /var/www/html*) t="$1/root${b#/var/www/html}"; mount --bind "$a" "$t"; [ "$o" != ro ] || mount -o remount,bind,ro "$t" ;; esac; done < "$1/m"
sed -i "s#/var/www/html/#$1/root/#" "$1/probe.php"; php -r "$(cat "$1/probe.php")"
echo c > "$1/root/wp-content/litespeed/ok" && echo CACHE=yes
N
  env WASP_WP_ROOT="$W" WASP_CODE_LOCK="$T/rl" WASP_WP_RUN_EXTRA=/none sh "$REPO/payload/bin/wasp-wp-run.sh" --image x --print-mounts > "$T/m"
  o=$(unshare -rm bash "$T/ns.sh" "$T" 2>&1)
  printf '%s\n' "$o" | grep -qx PROBED && ! printf '%s\n' "$o" | grep -q WRITABLE && printf '%s\n' "$o" | grep -qx UPLOADS=yes && printf '%s\n' "$o" | grep -qx CACHE=yes && _p "real mounts: as root, no plugin, theme, core file or .htaccess can be written; uploads and cache can" || _f "real mounts" "$o"
  echo lock=off > "$T/rl"; _site "$W"; env WASP_WP_ROOT="$W" WASP_CODE_LOCK="$T/rl" WASP_WP_RUN_EXTRA=/none sh "$REPO/payload/bin/wasp-wp-run.sh" --image x --print-mounts > "$T/m"
  o=$(unshare -rm bash "$T/ns.sh" "$T" 2>&1); [ "$(printf '%s\n' "$o" | grep -c WRITABLE)" -ge 9 ] && _p "...and the same attempt gets through everywhere without the lock" || _f "control" "$o"
else echo "  SKIPPED: the real mounts need php and namespaces"; fi

# update.sh copies WordPress's new files: not through the locked container
mkdir -p "$T/us"; cat > "$T/us/podman" <<'P'
#!/bin/sh
printf '%s\n' "$*" >> "$LOGF"
case "$*" in *Mounts*) echo "/var/log/apache2 true"; echo "/var/www/html $RW" ;; *ImageName*) echo img@sha256:1 ;; esac
P
chmod +x "$T/us/podman"; sed -n '/^_site_sh() {/,/^}/p' "$REPO/payload/bin/update.sh" > "$T/us/f.sh"; echo '_site_sh "copy it"' >> "$T/us/f.sh"
_u() { : > "$T/us/log"; env PATH="$T/us:$PATH" LOGF="$T/us/log" RW="$1" sh "$T/us/f.sh"; grep -v '^inspect' "$T/us/log"; }
[ "$(_u true)" = "exec wordpress sh -c copy it" ] && _p "update.sh: unlocked, WordPress's files are copied as before" || _f "update.sh unlocked" "$(_u true)"
[ "$(_u false)" = "run --rm --network none --entrypoint sh -v /home/wpuser/wp/html:/var/www/html img@sha256:1 -c copy it" ] && _p "update.sh: locked, by a container of the new image, without network" || _f "update.sh locked" "$(_u false)"
grep -A2 "if _site_sh '" "$REPO/payload/bin/update.sh" | grep -q /usr/src/wordpress && _p "update.sh: and it uses that" || _f "update.sh does not use it"
{ echo 'WASP_CODE_LOCK=$1'; sed -n '/^_code_locked() {/,/^}/p; /^disable_feature() {/,/^}/p' "$REPO/payload/bin/wp-hardening.sh"; echo 'PRUN() { echo TOUCHED; }; disable_feature "$2"'; } > "$T/us/h.sh"
echo lock=on > "$T/us/lk"; o=$(sh "$T/us/h.sh" "$T/us/lk" file-mods 2>&1); rc=$?; echo lock=off > "$T/us/lk"; o2=$(sh "$T/us/h.sh" "$T/us/lk" file-mods 2>&1)
[ $rc != 0 ] && printf '%s' "$o" | grep -q 'nothing is changed' && ! printf '%s' "$o" | grep -qE 'TOUCHED|ALLOWED' && printf '%s' "$o2" | grep -q TOUCHED && _p "wp-hardening.sh: a switch that needs wp-config.php says no when locked, not 'done'" || _f "hardening" "$rc $o / $o2"

# nobody runs wp-cli past the lock
b=""; for f in "$REPO"/payload/bin/*.sh; do case "$f" in */wp-import.sh|*/update.sh|*/wasp-wp-run.sh) continue ;; esac; grep -v '^ *#' "$f" | grep -E '^ *-v [^|]*wp/html:/var/www/html( |$)' >/dev/null && b="$b ${f##*/}"; done
[ -z "$b" ] && _p "no tool mounts the site writable by itself" || _f "mounted writable in" "$b"
echo ""; echo "  code lock: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
