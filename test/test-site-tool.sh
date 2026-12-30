#!/bin/sh
# =============================================================================
# test-site-tool.sh — wasp-site.sh (WASP 10.38)
# =============================================================================
# The operator's side of the site options, against a stand-in secrets folder,
# with wp-hardening.sh and curl stood in.
#   - defaults: comments off and WebP on for a new site; a key already set is
#     the operator's and is left alone
#   - comments, webp: on/off write the one key, the file stays 0440
#   - maintenance: --message stored base64 (quotes, semicolons and all) and
#     control characters dropped; --until as a duration or a clock time, a
#     past time and nonsense refused; the 503 check; off clears nothing else
#   - analytics: https script URL and UUID required; anything that could break
#     out of the tag refused; the header opened for the script's server and
#     the data host, Umami Cloud's api-gateway allowed with it; moving server
#     closes the old one; off closes it all; one restart per change
#   - an old site without 10-wasp-site.php is told to upgrade
# Host shell and BusyBox. Runs as root (the tool re-executes through doas).
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
TOOL="$REPO/payload/bin/wasp-site.sh"
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: runs as root"; exit 0; }
UUID=94db1cb1-74f4-4a40-ad6c-962362670409

_suite() { # label shell PATH
  L=$1; SH=$2; PP=$3
  W="$T/$L"; rm -rf "$W"; mkdir -p "$W/secrets" "$W/html/wp-content/mu-plugins" "$W/bin"
  S="$W/secrets/site.ini"
  cp "$REPO/payload/mu-plugins/10-wasp-site.php" "$W/html/wp-content/mu-plugins/"
  printf '#!%s\necho "$*" > "%s/curl.args"; cat "%s/code"\n' "$SH" "$W" "$W" > "$W/bin/curl"; chmod +x "$W/bin/curl"
  printf '#!%s\necho "$*" >> "%s/harden.log"\n' "$SH" "$W" > "$W/bin/wp-hardening.sh"; chmod +x "$W/bin/wp-hardening.sh"
  echo 503 > "$W/code"
  _s() { env PATH="$W/bin:$PP" WASP_SECRETS_DIR="$W/secrets" WASP_WP_HTML="$W/html" WASP_HARDENING="$W/bin/wp-hardening.sh" \
           WASP_WEBP_PROBE=yes WP_DOMAIN=shop.example "$SH" "$TOOL" "$@" > "$W/out" 2>&1; _src=$?
         sed 's/\x1b\[[0-9;]*m//g' "$W/out"; return "$_src"; }
  _k() { sed -n "s/^$1 = //p" "$S" | tail -1; }

  # ── defaults ──────────────────────────────────────────────────────────────
  o=$(_s defaults)
  { [ "$(_k comments)" = off ] && [ "$(_k webp)" = on ] && [ "$(stat -c '%a' "$S")" = 440 ]; } \
    && _p "$L: defaults on a new site: comments off, WebP on, file 0440" || _f "$L: defaults" "$o"
  _s comments on >/dev/null; o=$(_s defaults)
  { [ "$(_k comments)" = on ] && printf '%s' "$o" | grep -q 'already on, left as it is'; } \
    && _p "$L: defaults leaves a setting the operator made" || _f "$L: defaults keeps" "$o"
  o=$(_s defaults --comments maybe); rc=$?
  [ "$rc" = 1 ] && _p "$L: defaults refuses a value that is not on/off" || _f "$L: defaults value" "$o"

  # ── comments, webp ────────────────────────────────────────────────────────
  o=$(_s comments off)
  { [ "$(_k comments)" = off ] && [ "$(grep -c '^comments' "$S")" = 1 ] && printf '%s' "$o" | grep -q 'Nothing is deleted'; } \
    && _p "$L: comments off: one key, and says nothing is deleted" || _f "$L: comments off" "$o"
  o=$(_s comments status); printf '%s' "$o" | grep -q 'comments: off' && _p "$L: comments status" || _f "$L: comments status" "$o"
  o=$(_s webp off); o2=$(_s webp on)
  { [ "$(_k webp)" = on ] && printf '%s' "$o2" | grep -q "PHP can write WebP" && printf '%s' "$o2" | grep -q 'not converted'; } \
    && _p "$L: webp on/off, with the PHP check and the note about old images" || _f "$L: webp" "$o2"

  # ── forms ─────────────────────────────────────────────────────────────────
  o=$(_s forms keep 30); o2=$(_s forms status)
  { [ "$(_k forms_keep_days)" = 30 ] && printf '%s' "$o" | grep -q 'after 30 day' && printf '%s' "$o2" | grep -q 'after 30 day'; } \
    && _p "$L: forms keep 30 is saved and shown" || _f "$L: forms keep" "$o $o2"
  bad=0; for v in "" 0 07 -1 3651 99999 "3 0" abc '1;id'; do _s forms keep "$v" >/dev/null && bad=1; done
  { [ "$bad" = 0 ] && [ "$(_k forms_keep_days)" = 30 ]; } && _p "$L: forms keep refuses anything but 1 to 3650" || _f "$L: forms values" "$(_k forms_keep_days)"
  _s forms keep forever >/dev/null; o=$(_s forms status)
  { [ -z "$(_k forms_keep_days)" ] && printf '%s' "$o" | grep -q 'kept until'; } && _p "$L: forms keep forever removes the limit" || _f "$L: forms forever" "$o"

  # ── maintenance ───────────────────────────────────────────────────────────
  o=$(_s maintenance on --message "Back at 5; \"new\" menu & prices <b>soon</b>" --until 2h); rc=$?
  m=$(_k maintenance_message_b64 | base64 -d); u=$(_k maintenance_until); now=$(date +%s)
  { [ "$rc" = 0 ] && [ "$(_k maintenance)" = on ] && [ "$m" = 'Back at 5; "new" menu & prices <b>soon</b>' ] \
    && [ "$u" -gt $((now + 7000)) ] && [ "$u" -lt $((now + 7300)) ] \
    && printf '%s' "$o" | grep -q 'answers 503' && grep -q 'Host: shop.example' "$W/curl.args"; } \
    && _p "$L: maintenance on: message kept exactly (base64), --until 2h, the site answers 503" || _f "$L: maint on" "rc=$rc m=$m u=$u $o"
  o=$(_s maintenance status)
  { printf '%s' "$o" | grep -q 'maintenance: ON' && printf '%s' "$o" | grep -q 'message: Back at 5;' && printf '%s' "$o" | grep -q 'expected back: 2'; } \
    && _p "$L: maintenance status shows the message and the time" || _f "$L: maint status" "$o"
  o=$(_s maintenance on --message "$(printf 'line one\nline two\033[31m')" --until "2099-01-02 03:04")
  m=$(_k maintenance_message_b64 | base64 -d); u=$(_k maintenance_until)
  { [ "$m" = 'line oneline two[31m' ] && [ "$u" = "$(date -d '2099-01-02 03:04' +%s)" ]; } \
    && _p "$L: control characters dropped; --until as a clock time" || _f "$L: maint clean" "m=$m u=$u"
  o=$(_s maintenance on); { [ -z "$(_k maintenance_message_b64)" ] && [ -z "$(_k maintenance_until)" ]; } \
    && _p "$L: on with nothing else: the standard message, no time" || _f "$L: maint plain" "$(cat "$S")"
  o1=$(_s maintenance on --until "2001-01-01 00:00"); r1=$?; o2=$(_s maintenance on --until soonish); r2=$?
  o3=$(_s maintenance on --until 1h2m); r3=$?
  { [ "$r1" = 1 ] && printf '%s' "$o1" | grep -q 'in the past' && [ "$r2" = 1 ] && [ "$r3" = 1 ]; } \
    && _p "$L: a past time, nonsense and a mixed duration are refused" || _f "$L: maint until" "$o1 / $o2 / $o3"
  echo 200 > "$W/code"; o=$(_s maintenance on)
  printf '%s' "$o" | grep -q "answered '200' rather than 503" && _p "$L: maintenance on warns when the site does not answer 503" || _f "$L: maint 200" "$o"
  o=$(_s maintenance off)
  { [ "$(_k maintenance)" = off ] && printf '%s' "$o" | grep -q 'answers 200' && [ "$(_k comments)" = off ]; } \
    && _p "$L: maintenance off, checked, other settings untouched" || _f "$L: maint off" "$o"
  o=$(_s maintenance preview); printf '%s' "$o" | grep -q 'https://shop.example/?wasp-maintenance=preview' \
    && _p "$L: preview gives the address to open" || _f "$L: preview" "$o"

  # ── analytics ─────────────────────────────────────────────────────────────
  : > "$W/harden.log"
  o=$(_s analytics umami https://stats.shop.example/script.js "$(echo $UUID | tr a-f A-F)"); rc=$?
  { [ "$rc" = 0 ] && [ "$(_k umami_script)" = https://stats.shop.example/script.js ] && [ "$(_k umami_website_id)" = "$UUID" ] \
    && grep -qx 'embeds add script-src https://stats.shop.example --no-restart' "$W/harden.log" \
    && grep -qx 'embeds add connect-src https://stats.shop.example' "$W/harden.log" \
    && [ "$(grep -c -- '--no-restart' "$W/harden.log")" = 1 ] && [ "$(wc -l < "$W/harden.log")" = 2 ]; } \
    && _p "$L: umami: saved (ID lower-cased), header opened for its server, one restart" || _f "$L: umami" "rc=$rc $o $(cat "$W/harden.log")"
  : > "$W/harden.log"
  o=$(_s analytics umami https://cloud.umami.is/script.js "$UUID" --track-editors)
  { grep -qx 'embeds remove script-src https://stats.shop.example --no-restart' "$W/harden.log" \
    && grep -qx 'embeds remove connect-src https://stats.shop.example' "$W/harden.log" \
    && grep -q 'embeds add connect-src https://api-gateway.umami.dev' "$W/harden.log" \
    && grep -q 'embeds add script-src https://cloud.umami.is' "$W/harden.log" && [ "$(_k umami_track_editors)" = on ]; } \
    && _p "$L: moving to Umami Cloud closes the old server and allows the cloud's data host" || _f "$L: umami move" "$(cat "$W/harden.log")"
  : > "$W/harden.log"
  o=$(_s analytics umami https://cdn.shop.example/u.js "$UUID" --host-url https://stats.shop.example/)
  { [ "$(_k umami_host_url)" = https://stats.shop.example ] && [ -z "$(_k umami_track_editors)" ] \
    && grep -q 'embeds add script-src https://cdn.shop.example' "$W/harden.log" \
    && grep -q 'embeds add connect-src https://stats.shop.example' "$W/harden.log" \
    && grep -q 'embeds remove connect-src https://api-gateway.umami.dev' "$W/harden.log"; } \
    && _p "$L: --host-url: data host allowed separately from the script's" || _f "$L: umami host" "$(cat "$W/harden.log")"
  n=0
  for bad in 'http://stats.shop.example/script.js' 'https://stats.shop.example/s.js" onload="x' "https://stats.shop.example/s.js?x=<b>" \
             'https://stats.shop.example/s.js#' 'javascript:alert(1)' 'https://-bad-.example/s.js'; do
    _s analytics umami "$bad" "$UUID" >/dev/null; [ $? = 1 ] && n=$((n+1))
  done
  _s analytics umami https://stats.shop.example/s.js not-a-uuid >/dev/null; [ $? = 1 ] && n=$((n+1))
  _s analytics umami https://stats.shop.example/s.js "$UUID" --host-url 'https://x.example/"' >/dev/null; [ $? = 1 ] && n=$((n+1))
  { [ "$n" = 8 ] && [ "$(_k umami_script)" = https://cdn.shop.example/u.js ]; } \
    && _p "$L: http, quotes, query strings, javascript:, a bad ID or host: refused, setting unchanged" || _f "$L: umami refuse" "n=$n"
  _s analytics replay maybe >/dev/null; r1=$?; _s analytics replay on >/dev/null; r2=$?
  { [ "$r1" = 1 ] && [ "$r2" = 0 ] && [ "$(_k umami_replay)" = on ]; } && _p "$L: replay on" || _f "$L: replay" "$r1 $r2"
  o=$(_s analytics status); printf '%s' "$o" | grep -q 'data to:    https://stats.shop.example' && _p "$L: analytics status" || _f "$L: analytics status" "$o"
  : > "$W/harden.log"; o=$(_s analytics off)
  { [ -z "$(_k umami_script)" ] && [ -z "$(_k umami_replay)" ] && [ -z "$(_k umami_csp)" ] && grep -q 'embeds remove script-src https://cdn.shop.example' "$W/harden.log" \
    && grep -qx 'embeds remove connect-src https://stats.shop.example' "$W/harden.log" && [ "$(wc -l < "$W/harden.log")" = 2 ]; } \
    && _p "$L: analytics off removes the tag settings and closes the header" || _f "$L: analytics off" "$o $(cat "$W/harden.log")"

  # ── status, and a site that has not been upgraded ─────────────────────────
  o=$(_s status)
  { printf '%s' "$o" | grep -q 'comments: off' && printf '%s' "$o" | grep -q 'webp: on' && printf '%s' "$o" | grep -q 'analytics: off' \
    && printf '%s' "$o" | grep -q 'WordPress applies these'; } && _p "$L: status shows all four" || _f "$L: status" "$o"
  rm "$W/html/wp-content/mu-plugins/10-wasp-site.php"; o=$(_s webp on)
  { [ "$(_k webp)" = on ] && printf '%s' "$o" | grep -q 'wasp-upgrade.sh apply'; } \
    && _p "$L: an old site: saved, and told to upgrade" || _f "$L: old site" "$o"
}

_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  rm -f "$T/bb/wget" "$T/bb/curl"
  _suite busybox "$T/bb/sh" "$T/bb"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi
echo ""
echo "  site tool: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
