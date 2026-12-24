#!/usr/bin/env bash
# =============================================================================
# test-vuln-scan.sh — does a vulnerability scan say when it could not scan?
# =============================================================================
#
# The dangerous output of a scanner is "nothing found" from a run that looked at
# nothing. So most of this feeds failure in and asserts the scan says so, and
# that the daily job raises it. The real wp-plugins.sh and wp-vuln-cron.sh run
# with curl and podman stubbed.
#
# The WPVulnerability fixtures follow the maintainer's client code and test
# fixture. The applicability rules were re-checked in 10.11 against that client
# (wpvulnerability_is_vulnerability_applicable and _get_vulnerabilities): no
# live response was reachable from the build environment, so the response shape
# is still a reading of that code, and `wp-plugins.sh vulns` on a VM confirms it.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
command -v jq >/dev/null 2>&1 || { echo "  SKIPPED — jq not installed"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
_has()  { case "$2" in *"$3"*) _p "$1" ;; *) _f "$1" "missing: $3 :: $(printf '%s' "$2" | tail -4)" ;; esac; }
_hasnt(){ case "$2" in *"$3"*) _f "$1" "found: $3" ;; *) _p "$1" ;; esac; }

mkdir -p "$T/bin" "$T/cache" "$T/etc" "$T/api" "$T/usr"
: > "$T/etc/vars.sh"; : > "$T/etc/pinned.env"; : > "$T/requests"; : > "$T/notify"

cat > "$T/bin/curl" <<STUB
#!/usr/bin/env bash
url=""; out=/dev/null; hdr=/dev/null; auth=""
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift ;; -D) hdr="\$2"; shift ;; -H) auth="\$2"; shift ;; -w|--max-time) shift ;; http*) url="\$1" ;; esac
  shift
done
echo "\$url" >> "$T/requests"
# A real curl writes the -D file whenever the server answers.
[ "\$hdr" != /dev/null ] && printf 'HTTP/2 200\r\n' > "\$hdr"
case "\$url" in
  *wordfence.com*)
    # Which token asked for which feed (10.46), and a token-specific answer.
    tok=\${auth#Authorization: Bearer }
    echo "\${url##*/} \$tok" >> "$T/auth"
    [ -f "$T/wf-code-\$tok" ] && { printf '%s' "\$(cat "$T/wf-code-\$tok")"; exit 0; }
    [ -f "$T/wf.json" ] || { printf 000; exit 7; }
    cp "$T/wf.json" "\$out"; printf 200; exit 0 ;;
  *cisa.gov*)
    [ -f "$T/kev.json" ] || { printf 404; exit 0; }
    cp "$T/kev.json" "\$out"; printf 200; exit 0 ;;
esac
key=\$(printf '%s' "\$url" | sed 's|.*wpvulnerability.net/||; s|/\$||; s|/|-|')
# A sequence of answers, one per attempt: lets a test say "429, then 200".
if [ -s "$T/api/\$key.seq" ]; then
  c=\$(head -1 "$T/api/\$key.seq"); sed -i '1d' "$T/api/\$key.seq"
  [ -f "$T/api/\$key.hdr" ] && cp "$T/api/\$key.hdr" "\$hdr"
  if [ "\$c" = 200 ]; then cp "$T/api/\$key.json" "\$out"; fi
  printf '%s' "\$c"; exit 0
fi
if [ -f "$T/api/\$key.code" ]; then printf '%s' "\$(cat "$T/api/\$key.code")"; exit 0; fi
if [ -f "$T/api/\$key.json" ]; then cp "$T/api/\$key.json" "\$out"; printf 200; exit 0; fi
printf 404
STUB
cat > "$T/bin/podman" <<STUB
#!/usr/bin/env bash
case "\$*" in
  ps\ *) echo wordpress ;;
  *'plugin list --update=available'*) cat "$T/plugin-updates.csv" 2>/dev/null ;;
  *'theme list --update=available'*)  cat "$T/theme-updates.csv" 2>/dev/null ;;
  *'plugin list'*) cat "$T/plugins.csv" ;;
  *'theme list'*)  printf 'name,version,status\nastra,4.0.0,active\n' ;;
  *'core version'*) echo 7.1.4 ;;
  *PHP_VERSION*)    printf 8.4.27 ;;
  *'mariadb --version'*) echo 'mariadb from 11.4.8-MariaDB' ;;
esac
exit 0
STUB
cat > "$T/bin/sleep" <<STUB
#!/usr/bin/env bash
echo "\$1" >> "$T/sleeps"
STUB
cat > "$T/bin/logger" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "$T/syslog"
STUB
chmod +x "$T/bin/"*
printf 'name,version,status\nelementor,3.0.0,active\ncontact-form,2.5,active\nmy-bespoke,1.0,active\n' > "$T/plugins.csv"

sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' \
    -e "s#/etc/wp-install/vars.sh#$T/etc/vars.sh#g" \
    -e "s#/etc/wp-install/pinned.env#$T/etc/pinned.env#g" \
    -e "s#^VULN_CONF=.*#VULN_CONF=\"$T/etc/vuln-sources.conf\"#" \
    -e "s#^VULN_CACHE=.*#VULN_CACHE=\"$T/cache\"#" \
    -e "s#^\([[:space:]]*\)sleep #\1$T/bin/sleep #" \
    "$REPO/payload/bin/wp-plugins.sh" > "$T/wp-plugins.sh"
# ^ By path, not through PATH: BusyBox ash (1.36 here) runs sleep as a builtin,
#   so a stand-in on PATH is never called -- the backoff assertions saw nothing
#   and the run really slept.
sed -e "s#/usr/local/bin/wp-plugins.sh#$T/wp-plugins.sh#g" \
    -e "s#/usr/local/bin/wp-notify.sh#$T/notify.sh#g" \
    "$REPO/payload/bin/wp-vuln-cron.sh" > "$T/cron.sh"
printf '#!/bin/sh\necho "$2" >> %s/notify\ncat "$3" >> %s/notify\n' "$T" "$T" > "$T/notify.sh"
chmod +x "$T/notify.sh" "$T/wp-plugins.sh"

_scan() { PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" WASP_EVENT="$REPO/payload/bin/wasp-event.sh" \
          WASP_EVENT_LOG="$T/events.log" WASP_EVENT_OWNER="$(id -u):$(id -g)" WASP_VARS="$T/none" \
          ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" vulns "$@" 2>&1; }
_cron() { PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/cron.sh" 2>&1; }
_reset() { rm -rf "$T/cache"/* "$T/cache"/.[a-z]* "$T/wf.json" "$T/kev.json" "$T/api"/* "$T/plugin-updates.csv" "$T/theme-updates.csv" "$T"/wf-code-*; : > "$T/requests"; : > "$T/notify"; : > "$T/sleeps"; : > "$T/auth"; rm -f "$T/syslog" "$T/etc/vuln-sources.conf"; }
_conf() { printf '%s\n' "$@" > "$T/etc/vuln-sources.conf"; }
wf() { printf '%s' "$1" > "$T/wf.json"; }

WF_NOCVE='{"a":{"title":"RCE with no CVE yet","cve":null,"cvss":{"score":9.8},"software":[{"slug":"elementor","affected_versions":{"x":{"from_version":"*","from_inclusive":true,"to_version":"3.5.0","to_inclusive":true}}}]}}'
vuln() { printf '{"name":"%s","operator":{"min_operator":"%s","min_version":"%s","max_operator":"%s","max_version":"%s","unfixed":%s,"closed":0},"source":[{"id":"%s","name":"x"}],"impact":{"cvss":{"score":"%s","severity":"%s"}}}' "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9"; }
api() { printf '{"error":0,"message":null,"data":{"name":"x","closed":%s,"vulnerability":[%s]}}' "$2" "$3" > "$T/api/$1.json"; }

echo ""
echo "Vulnerability scan"
echo ""
echo "── A scan that cannot run says so"
_reset; _conf 'WPVULNERABILITY=0'
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "no source at all exits 3, not 0" || _f "no source" "exit $rc"
_has "and says INCOMPLETE" "$o" "INCOMPLETE:"
_hasnt "and does not call the site clean" "$o" "No installed component matched"

_cron >/dev/null
grep -q 'did not complete' "$T/syslog" 2>/dev/null && _p "the daily job logs it" || _f "cron log" ""
grep -q 'incomplete' "$T/notify" && _p "the daily job emails it" || _f "cron notify" ""

_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "a failed feed download with no cache is incomplete" || _f "failed feed" "exit $rc"

_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; wf '{}'; _scan >/dev/null
touch -d "@$(( $(date +%s) - 5 * 86400 ))" "$T/cache/wordfence-scanner.json"; rm -f "$T/wf.json"
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "a stale feed that cannot refresh is incomplete" || _f "stale" "exit $rc"

_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; printf 'not json' > "$T/cache/wordfence-scanner.json"
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "an unreadable feed is incomplete" || _f "bad feed" "exit $rc: $o"

# 10.63: the feed was parsed again for every plugin (90 MB, 12 s each).
grep -q '_wf_index' "$REPO/payload/bin/wp-plugins.sh" && [ "$(sed -n '/^_wf_match()/,/^}/p' "$REPO/payload/bin/wp-plugins.sh" | grep -c 'jq')" = 0 ] \
  && _p "the feed is read once, not once per plugin" || _f "feed read per plugin" ""

_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; wf '{}'
o=$(_scan); rc=$?
[ "$rc" = 0 ] && _p "a working source exits 0" || _f "clean" "exit $rc: $o"
_has "and says nothing matched" "$o" "No installed component matched"
_cron >/dev/null; [ -s "$T/notify" ] && _f "clean run" "emailed" || _p "a clean day stays silent"
grep -q 'result=complete' "$T/cache/.last-scan" && _p "the outcome is recorded for the validator" || _f "state" ""

echo ""
echo "── Sources are only what was queried"
_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0' 'PATCHSTACK_API_KEY=k' 'WPSCAN_API_TOKEN=k'; wf '{}'
o=$(_scan)
_hasnt "a stored Patchstack key does not claim coverage" "$o" "Patchstack"
_hasnt "a stored WPScan key does not claim coverage" "$o" "WPScan"
o=$(PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" set-key patchstack k 2>&1); rc=$?
[ "$rc" = 1 ] && _p "set-key refuses a source that does nothing" || _f "set-key" "exit $rc"

echo ""
echo "── Wordfence severity"
_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; wf "$WF_NOCVE"
o=$(_scan)
_has "a 9.8 with no CVE is CRITICAL (empty fields hold their place)" "$o" "[CRITICAL] elementor 3.0.0"

echo ""
echo "── WPVulnerability, on by default"
_reset
o=$(_scan); rc=$?
grep -q wpvulnerability "$T/requests" && _p "on when nothing is configured" || _f "default" "not queried"
[ "$rc" = 0 ] && _p "so a VM with no Wordfence token is still scanned" || _f "no token" "exit $rc: $o"
_has "and Sources names it" "$o" "WPVulnerability"

_reset; _conf 'WORDFENCE_API_KEY=t'; wf '{}'
_scan >/dev/null
grep -q wpvulnerability "$T/requests" && _p "and alongside a Wordfence token" || _f "with token" "not queried"

_reset; PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" vuln-source wpvulnerability off >/dev/null 2>&1
grep -qx 'WPVULNERABILITY=0' "$T/etc/vuln-sources.conf" && _p "off is written down" || _f "off" "not stored"
: > "$T/requests"; wf '{}'; _scan >/dev/null
grep -q wpvulnerability "$T/requests" && _f "off" "still queried" || _p "and off sends nothing"
PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" vuln-source wpvulnerability on >/dev/null 2>&1
[ "$(grep -c '^WPVULNERABILITY=' "$T/etc/vuln-sources.conf")" = 1 ] && _p "switching does not stack lines" || _f "stack" ""

_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Stored XSS' ge 1.0.0 lt 3.5.0 0 CVE-2026-1111 7.5 h)"
api plugin-contact-form 0 "$(vuln 'Past bug' '>=' 1.0 '<=' 2.4 0 CVE-2026-2222 9.8 c)"
api theme-astra 1 "$(vuln 'No fix' '' '' le 4.0.0 1 CVE-2026-3333 6.1 m)"
api core-7.1.4 0 ""; api php-8.4.27 0 "$(vuln 'PHP bug' ge 8.4.0 lt 8.4.99 0 CVE-2026-4444 9.1 c)"; api mariadb-11.4.8 0 ""
o=$(_scan); rc=$?
_has   "a version inside the range matches"            "$o" "[HIGH] elementor 3.0.0"
_hasnt "a version past the range does not"             "$o" "contact-form 2.5"
_has   "an unfixed issue says no fix exists"           "$o" "NO FIX PUBLISHED"
_has   "a closed plugin is noticed"                    "$o" "[NOTICE] astra"
_has   "PHP is checked"                                "$o" "[CRITICAL] PHP 8.4.27"
grep -q 'core/7.1.4/' "$T/requests" && _p "core is checked" || _f "core" ""
grep -q 'mariadb/11.4.8/' "$T/requests" && _p "MariaDB is checked" || _f "mariadb" ""
_has   "a bespoke plugin with no record is not a failure" "$o" "no WPVulnerability record"
_hasnt "and does not make the scan incomplete"         "$o" "INCOMPLETE:"
[ "$rc" = 0 ] && _p "this source alone is a complete scan" || _f "wpv alone" "exit $rc: $o"

: > "$T/requests"; _scan >/dev/null
grep -q 'plugin/elementor' "$T/requests" && _f "cache" "re-queried inside 12 hours" || _p "answers are cached, one request a day per component"

_reset; _conf 'WPVULNERABILITY=1' 'WPV_SKIP="my-bespoke"'
_scan >/dev/null
grep -q 'my-bespoke' "$T/requests" && _f "WPV_SKIP" "slug left the VM" || _p "WPV_SKIP keeps a slug on the VM"

_reset; _conf 'WPVULNERABILITY=1'; printf 500 > "$T/api/plugin-elementor.code"
o=$(_scan); rc=$?
{ [ "$rc" = 3 ] && case "$o" in *'did not answer for 1 component'*) true ;; *) false ;; esac; } \
  && _p "a server error is incomplete, not clean" || _f "500" "exit $rc: $o"

_reset; _conf 'WPVULNERABILITY=1'; printf 'nonsense' > "$T/api/plugin-elementor.json"
o=$(_scan); [ $? = 3 ] && _p "a non-JSON reply is incomplete" || _f "bad json" "$o"

_reset; _conf 'WPVULNERABILITY=1'; printf '{"error":0,"data":{"vulnerability":"surprise"}}' > "$T/api/plugin-elementor.json"
o=$(_scan); [ $? = 3 ] && _p "an unexpected response shape is incomplete" || _f "shape" "$o"

_reset; _conf 'WPVULNERABILITY=1'; printf 429 > "$T/api/plugin-elementor.code"
o=$(_scan); rc=$?
[ "$(grep -c 'plugin/elementor' "$T/requests")" = 3 ] && _p "a 429 is retried, three tries in all" || _f "429 tries" "$(cat "$T/requests")"
[ "$(grep -c wpvulnerability "$T/requests")" = 3 ] && _p "and a 429 that survives them stops further requests" || _f "429 stop" "$(cat "$T/requests")"
[ "$rc" = 3 ] && _p "which is reported INCOMPLETE, not clean" || _f "429 rc" "exit $rc"
[ "$(tr '\n' ' ' < "$T/sleeps")" = "5 15 " ] && _p "backing off 5s, then 15s" || _f "backoff" "$(cat "$T/sleeps")"

# The field-test fault: one refusal on an unattended run made the whole scan
# INCOMPLETE. A momentary limit now clears on retry.
_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'After a retry' ge 1.0.0 lt 3.5.0 0 CVE-2026-7777 8.1 h)"
printf '429\n200\n' > "$T/api/plugin-elementor.seq"
printf 'HTTP/2 429\r\nretry-after: 7\r\n\r\n' > "$T/api/plugin-elementor.hdr"
o=$(_scan); rc=$?
_has "a 429 then a 200 is an answer" "$o" "CVE-2026-7777"
[ "$rc" = 0 ] && _p "and the scan is complete" || _f "retry rc" "exit $rc: $o"
[ "$(head -1 "$T/sleeps")" = 7 ] && _p "a lower-case retry-after header is honoured" || _f "retry-after" "$(cat "$T/sleeps")"
grep -q 'plugin/contact-form' "$T/requests" && _p "and later components are still asked" || _f "after retry" "$(cat "$T/requests")"

_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 ""
printf '503\n200\n' > "$T/api/plugin-elementor.seq"
o=$(_scan); [ $? = 0 ] && _p "a 503 then a 200 is an answer too" || _f "503 retry" "$o"
_reset; _conf 'WPVULNERABILITY=1'
printf '429\n' > "$T/api/plugin-elementor.seq"
printf 'HTTP/2 429\r\nretry-after: 3600\r\n\r\n' > "$T/api/plugin-elementor.hdr"
_scan >/dev/null
[ "$(head -1 "$T/sleeps")" = 60 ] && _p "a Retry-After of an hour is capped at 60s" || _f "cap" "$(cat "$T/sleeps")"

echo ""
echo "── 10.54: an entry with no score sends \"impact\": []"
# As WPVulnerability answers for Akismet, Elementor and most popular plugins:
# some entries carry "impact": {"cvss": ...}, some "impact": []. Reading
# .impact.cvss failed on the empty array, and the whole component was then
# reported as "did not answer" -- never checked by this source, on any run.
_reset; _conf 'WPVULNERABILITY=1'
_noscore='{"name":"Old bug, no score","operator":{"min_operator":"","min_version":"","max_operator":"lt","max_version":"3.5.0","unfixed":0,"closed":0},"source":[{"id":"CVE-2026-5555","name":"x"}],"impact":[]}'
_odd='{"name":"Odd impact","operator":{"min_operator":"","min_version":"","max_operator":"lt","max_version":"3.5.0","unfixed":0},"source":[],"impact":"n/a"}'
api plugin-elementor 0 "$(vuln 'Scored bug' ge 1.0.0 lt 3.5.0 0 CVE-2026-1111 7.5 h),${_noscore},${_odd}"
api plugin-contact-form 0 "${_noscore}"
api theme-astra 0 ""; api core-7.1.4 0 ""; api php-8.4.27 0 ""; api mariadb-11.4.8 0 ""
o=$(_scan); rc=$?
_hasnt "a component with an unscored entry is not 'did not answer'" "$o" "did not answer"
_has   "its scored entry is reported"                  "$o" "CVE-2026-1111"
_has   "...and so is the unscored one"                 "$o" "Old bug, no score"
_hasnt "and the scan is complete"                      "$o" "INCOMPLETE:"
[ "$rc" = 0 ] && _p "exit 0 whatever shape the score comes in" || _f "shapes" "exit $rc: $o"
rm -rf "$T/cache/wpv"; api plugin-elementor 0 '{"name":"Bad operator","operator":[],"source":[],"impact":[]}'
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "...but an operator of a shape it does not know is still a failure, not a pass" || _f "operator leniency" "exit $rc: $o"

echo ""
echo "── 10.54: the feed download leaves no header file behind"
_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; wf '{}'
printf 'old' > "$T/cache/.hdr.12345"; touch -d "@$(( $(date +%s) - 3 * 86400 ))" "$T/cache/.hdr.12345"
_scan >/dev/null
[ -z "$(ls -A "$T/cache" | grep '^\.hdr\.')" ] && _p "no .hdr.<pid> file is left in the cache, and old ones are removed" \
  || _f "header files left" "$(ls -A "$T/cache" | grep '^\.hdr\.' | tr '\n' ' ')"

echo ""
echo "── Version ranges, as the provider's client reads them"
_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'No range given' '' '' '' '' 0 CVE-2026-8001 9.0 c)"
api plugin-contact-form 0 "$(vuln 'Only a minimum' ge 2.0 '' '' 0 CVE-2026-8002 7.0 h)"
api core-7.1.4 0 "$(vuln 'Core, per version' '' '' '' '' 0 CVE-2026-8003 7.2 h)"
api php-8.4.27 0 "$(vuln 'PHP, no range' '' '' '' '' 0 CVE-2026-8004 9.0 c)"
o=$(_scan)
_hasnt "a plugin entry with no range does not apply (not every version)" "$o" "CVE-2026-8001"
_has   "a minimum alone is honoured"                                    "$o" "CVE-2026-8002"
_has   "every entry on core's per-version endpoint applies"             "$o" "CVE-2026-8003"
_hasnt "a PHP entry with no range does not apply"                       "$o" "CVE-2026-8004"

_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=1'
wf '{"a":{"title":"Same bug","cve":"CVE-2026-1111","cvss":{"score":7.5},"software":[{"slug":"elementor","affected_versions":{"x":{"from_version":"*","from_inclusive":true,"to_version":"3.5.0","to_inclusive":true}}}]}}'
api plugin-elementor 0 "$(vuln 'Same bug' '' '' lt 3.5.0 0 CVE-2026-1111 7.5 h)"
o=$(_scan)
[ "$(printf '%s' "$o" | grep -c 'CVE-2026-1111')" = 1 ] && _p "one CVE from both sources prints once" || _f "dedupe" "$o"

echo ""
echo "── Staged inventory"
_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Staged bug' '' '' lt 3.5.0 0 CVE-2026-5555 8.8 h)"
printf 'plugin,elementor,3.0.0\nplugin,../../etc,1\nplugin,bad;slug,1\n' > "$T/inv.csv"
o=$(_scan --inventory "$T/inv.csv")
_has "a staged plugin is matched" "$o" "[HIGH] elementor 3.0.0"
grep -qE '\.\./|bad;' "$T/requests" && _f "hostile slug" "reached a URL" || _p "a hostile slug never reaches a URL"
grep -q 'core/' "$T/requests" && _f "staged core" "live versions queried" || _p "staged scans do not query the live site's versions"
[ -f "$T/cache/.last-scan" ] && _f "state" "staged scan recorded as the daily scan" || _p "a staged scan is not recorded as the daily scan"

echo ""
echo "── The weekly report is sent whatever it says"
_dig() { VULN_STATE="$T/cache/.last-scan" MALWARE_STATE="$T/mal" \
         PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/cron.sh" --digest "$@" 2>&1; }
mkdir -p "$T/mal"
_reset; _conf 'WPVULNERABILITY=1'
api core-7.1.4 0 ""; api php-8.4.27 0 ""; api mariadb-11.4.8 0 ""
date -u +%Y-%m-%dT%H:%M:%SZ > "$T/mal/last-scan-time"; : > "$T/mal/last-scan.tsv"
_scan >/dev/null; : > "$T/notify"
o=$(_dig)
head -1 "$T/notify" | grep -q '^Weekly security report: all scans ran, nothing found$' \
  && _p "a clean week is still reported, and says so" || _f "clean digest" "$(head -3 "$T/notify")"
grep -q 'WPVulnerability' "$T/notify" && grep -q 'Last run : .*complete' "$T/notify" \
  && _p "it names the sources and when the daily scan last completed" || _f "digest body" "$(cat "$T/notify")"
grep -q 'MALWARE AND INTEGRITY' "$T/notify" && grep -q '0 critical, 0 high' "$T/notify" \
  && _p "and the malware scan's last result" || _f "malware section" "$(cat "$T/notify")"
: > "$T/notify"; _dig --print >/dev/null
[ ! -s "$T/notify" ] && _p "--print sends nothing" || _f "--print" "sent"

printf 'at=%s\nresult=complete\nreason=\n' "$(( $(date +%s) - 72*3600 ))" > "$T/cache/.last-scan"
: > "$T/notify"; _dig >/dev/null
head -1 "$T/notify" | grep -q 'ATTENTION.*vulnerability scan has not run for 7[0-9]h' \
  && _p "a daily scan that stopped running is called out in the subject" || _f "stale" "$(head -1 "$T/notify")"

_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Weekly bug' ge 1.0.0 lt 3.5.0 0 CVE-2026-9001 9.8 c)"
api core-7.1.4 0 ""; api php-8.4.27 0 ""; api mariadb-11.4.8 0 ""
printf 'CRITICAL\tObfuscated PHP: /x/y.php\tdetail\n' > "$T/mal/last-scan.tsv"
_scan >/dev/null; : > "$T/notify"
_dig >/dev/null
grep -q 'CVE-2026-9001' "$T/notify" && _p "findings are listed in the report" || _f "findings" "$(cat "$T/notify")"
head -1 "$T/notify" | grep -q 'ATTENTION.*1 CRITICAL malware finding' && _p "a CRITICAL malware finding puts it in the subject" || _f "malware subject" "$(head -1 "$T/notify")"
grep -q 'Obfuscated PHP: /x/y.php' "$T/notify" && _p "and the finding is in the body" || _f "malware body" ""
rm -f "$T/cache/.last-scan"; : > "$T/notify"; _dig >/dev/null
head -1 "$T/notify" | grep -q 'no daily vulnerability scan has been recorded' \
  && _p "the report's own scan does not stand in for a daily run that never happened" || _f "own scan" "$(head -1 "$T/notify")"
rm -rf "$T/mal"; : > "$T/notify"; _dig >/dev/null
head -1 "$T/notify" | grep -q 'no malware scan has been recorded' && _p "no malware scan ever recorded is called out" || _f "no malware" "$(head -1 "$T/notify")"

grep -q '^15 7 \* \* 1 /usr/local/bin/wp-vuln-cron.sh --digest' "$REPO/payload/cron/wordpress-vm.cron" \
  && _p "the report is scheduled weekly (Monday 07:15 UTC)" || _f "digest cron" ""
grep -q '^30 6 \* \* \* /usr/local/bin/wp-vuln-cron.sh$' "$REPO/payload/cron/wordpress-vm.cron" \
  && _p "the vulnerability scan is scheduled daily (06:30 UTC)" || _f "daily cron" ""
grep -q '^30 3 \* \* \* /usr/local/bin/wp-malware-scan.sh quick' "$REPO/payload/cron/wordpress-vm.cron" \
  && grep -q '^45 3 \* \* 0 /usr/local/bin/wp-malware-scan.sh yara' "$REPO/payload/cron/wordpress-vm.cron" \
  && _p "the malware scans are scheduled daily and weekly" || _f "malware cron" ""

echo ""
echo "── 10.28: a busy service is not a gap; answers do not all expire at once"
_age_all() { for _c in "$T/cache/wpv"/*.json; do touch -d "@$(( $(date +%s) - $1 * 3600 - 60 ))" "$_c"; done; }
_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Cached bug' ge 1.0.0 lt 3.5.0 0 CVE-2026-6100 8.1 h)"
api plugin-contact-form 0 ""; api plugin-my-bespoke 0 ""; api theme-astra 0 ""; api core-7.1.4 0 ""; api php-8.4.27 0 ""; api mariadb-11.4.8 0 ""
_scan >/dev/null
_age_all 20; printf 429 > "$T/api/plugin-elementor.code"; : > "$T/requests"; : > "$T/sleeps"
o=$(_scan); rc=$?
_has "a refused refresh uses yesterday's answer: the finding is still reported" "$o" "CVE-2026-6100"
[ "$rc" = 0 ] && _p "and the scan is complete, not INCOMPLETE" || _f "stale rc" "exit $rc: $o"
_has "saying which answer, and how old" "$o" "answer from up"
_has "...20h" "$o" "to 20h ago"
_age_all 100; : > "$T/requests"
o=$(_scan); rc=$?
[ "$rc" = 3 ] && _p "an answer over 72h old: INCOMPLETE" || _f "old rc" "exit $rc"
_has "saying for how long" "$o" "for over 72h"
_has "but still checked against it" "$o" "CVE-2026-6100"
rm -f "$T/api/plugin-elementor.code"; rm -rf "$T/cache/wpv"; printf 429 > "$T/api/plugin-elementor.code"
o=$(_scan); [ $? = 3 ] && _p "no answer at all is still INCOMPLETE" || _f "none" "$o"
rm -f "$T/api/plugin-elementor.code"
_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'; wf '{}'; _scan >/dev/null
touch -d "@$(( $(date +%s) - 20 * 3600 ))" "$T/cache/wordfence-scanner.json"; rm -f "$T/wf.json"
o=$(_scan); rc=$?
[ "$rc" = 0 ] && _p "a Wordfence feed that cannot refresh, 20h old: used, not INCOMPLETE" || _f "wf 20h" "exit $rc: $o"
_has "and said" "$o" "Refresh failed; using cached feed (20h old)"

_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 ""; api plugin-contact-form 0 ""; api plugin-my-bespoke 0 ""; api theme-astra 0 ""
api core-7.1.4 0 ""; api php-8.4.27 0 ""; api mariadb-11.4.8 0 ""
_scan >/dev/null; _age_all 12; : > "$T/requests"
_scan >/dev/null
_jok=1; _seen=""
for _k in plugin-elementor plugin-contact-form plugin-my-bespoke theme-astra core-7.1.4 php-8.4.27 mariadb-11.4.8; do
  _j=$(printf '%s' "$_k" | cksum | awk '{print $1 % 6}'); _seen="$_seen $_j"
  _u=$(printf '%s' "$_k" | sed 's|-|/|')
  if [ "$_j" = 0 ]; then grep -q "/${_u}/" "$T/requests" || _jok=0
  else grep -q "/${_u}/" "$T/requests" && _jok=0; fi
done
[ "$_jok" = 1 ] && _p "at 12h only the components whose refresh time is 12h are asked again" || _f "ttl" "$_seen :: $(cat "$T/requests")"
[ "$(printf '%s\n' $_seen | sort -u | wc -l)" -ge 3 ] && _p "and refresh times differ by component (12-17h)" || _f "spread" "$_seen"

_age_all 30; : > "$T/requests"
o=$(WPV_REFRESH_MAX=2 _scan); rc=$?
[ "$(grep -c wpvulnerability "$T/requests")" = 2 ] && _p "at most WPV_REFRESH_MAX expired answers are refreshed in one run" || _f "cap" "$(cat "$T/requests")"
[ "$rc" = 0 ] && _has "the rest are used and kept for a later run" "$o" "5 older answer(s) kept for a later run" || _f "cap rc" "exit $rc: $o"
rm -rf "$T/cache/wpv/plugin-contact-form.json"; : > "$T/requests"
WPV_REFRESH_MAX=0 _scan >/dev/null
grep -q 'plugin/contact-form' "$T/requests" && _p "a component with no answer is always asked, whatever the cap" || _f "cap new" "$(cat "$T/requests")"

echo ""
echo "── 10.28: does the update on offer fix it?"
_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Fixed in 3.5' ge 1.0.0 lt 3.5.0 0 CVE-2026-6201 8.1 h),$(vuln 'Still in 3.6' ge 1.0.0 lt 4.0.0 0 CVE-2026-6202 7.5 h)"
api plugin-contact-form 0 "$(vuln 'No update' ge 1.0 lt 3.0 0 CVE-2026-6203 6.1 m)"
printf 'name,update_version\nelementor,3.6.0\n' > "$T/plugin-updates.csv"
o=$(_scan)
printf '%s\n' "$o" | grep -A4 'Fixed in 3.5' | grep -q 'update available now: 3.6.0 fixes this' \
  && _p "an update that leaves the range: 'update available now: 3.6.0 fixes this'" || _f "fixes" "$o"
printf '%s\n' "$o" | grep -A4 'Still in 3.6' | grep -q 'the update available now (3.6.0) does NOT fix this one' \
  && _p "an update still inside the range says it does NOT fix it" || _f "not fixed" "$o"
printf '%s\n' "$o" | grep -A4 'No update' | grep -q 'fix: wp-plugins.sh update-plugins contact-form$' \
  && _p "no update on offer: the advice is unchanged" || _f "no update" "$o"
_has "the summary names what an update fixes now" "$o" "An update available now fixes at least one of them for: elementor"
_reset; _conf 'WORDFENCE_API_KEY=t' 'WPVULNERABILITY=0'
wf '{"a":{"title":"WF fixed","cve":"CVE-2026-6301","cvss":{"score":8.0},"software":[{"slug":"elementor","affected_versions":{"x":{"from_version":"*","from_inclusive":true,"to_version":"3.5.0","to_inclusive":true}}}]},"b":{"title":"WF not fixed","cve":"CVE-2026-6302","cvss":{"score":8.0},"software":[{"slug":"elementor","affected_versions":{"x":{"from_version":"*","from_inclusive":true,"to_version":"3.6.0","to_inclusive":true}}}]}}'
printf 'name,update_version\nelementor,3.6.0\n' > "$T/plugin-updates.csv"
o=$(_scan)
printf '%s\n' "$o" | grep -A4 'WF fixed' | grep -q 'update available now: 3.6.0 fixes this' \
  && _p "the same for a Wordfence record" || _f "wf fixes" "$o"
printf '%s\n' "$o" | grep -A4 'WF not fixed' | grep -q 'does NOT fix this one' \
  && _p "...including an inclusive upper bound equal to the update" || _f "wf inclusive" "$o"
o=$(_scan --inventory "$T/inv.csv" 2>/dev/null)
_hasnt "a staged inventory does not ask the live site for updates" "$o" "update available now"

echo ""
echo "── 10.29: exploited in the wild (CISA KEV)"
# A list of 150 entries, two of them the CVEs below.
_kev() {  # extra entries as JSON objects
  {
    printf '{"title":"CISA Catalog of Known Exploited Vulnerabilities","count":150,"vulnerabilities":['
    _i=1; while [ "$_i" -le 148 ]; do printf '{"cveID":"CVE-2020-%05d","dateAdded":"2021-11-03","knownRansomwareCampaignUse":"Unknown"},' "$_i"; _i=$((_i+1)); done
    printf '%s]}' "$1"
  } > "$T/kev.json"
}
_reset; _conf 'WPVULNERABILITY=1'
_kev '{"cveID":"CVE-2026-7100","dateAdded":"2026-10-01","knownRansomwareCampaignUse":"Known"},{"cveID":"CVE-2026-7300","dateAdded":"2026-09-12","knownRansomwareCampaignUse":"Unknown"}'
api plugin-elementor 0 "$(vuln 'Exploited RCE' ge 1.0.0 lt 3.5.0 0 CVE-2026-7100 6.4 m),$(vuln 'Not exploited' ge 1.0.0 lt 3.5.0 0 CVE-2026-7200 9.8 c)"
api plugin-contact-form 0 "$(vuln 'Exploited low' ge 1.0 lt 3.0 0 CVE-2026-7300 3.1 l)"
: > "$T/events.log"
o=$(_scan); rc=$?
if command -v jq >/dev/null 2>&1; then
  _e=$(jq -r 'select(.wasp.type == "vuln.finding") | [.wasp.component, .wasp.cve, .wasp.severity, .wasp.exploited, .wasp.kev_date] | join(" ")' "$T/events.log" | sort | tr '\n' '|')
  [ "$_e" = "contact-form CVE-2026-7300 critical yes 2026-09-12|elementor CVE-2026-7100 critical yes 2026-10-01|elementor CVE-2026-7200 critical no |" ] \
    && _p "SIEM: vuln.finding for the CRITICAL one and every exploited one (critical, with the date listed)" || _f "vuln events" "$_e"
  _e=$(jq -r 'select(.wasp.type == "vuln.scan") | [.wasp.severity, .wasp.vulnerable, .wasp.exploited, .wasp.result] | join(" ")' "$T/events.log")
  [ "$_e" = "critical 2 2 complete" ] && _p "SIEM: then vuln.scan critical, 2 vulnerable, 2 exploited, complete" || _f "vuln.scan" "$_e"
fi
printf '%s\n' "$o" | grep -E '^  \[MEDIUM\] elementor 3.0.0 +ACTIVELY EXPLOITED$' >/dev/null \
  && _p "a MEDIUM on CISA's list: the finding line says ACTIVELY EXPLOITED" || _f "marked" "$o"
printf '%s\n' "$o" | grep -A4 'Exploited RCE' | grep -q "on CISA's list since 2026-10-01, used in ransomware campaigns" \
  && _p "with the date it was listed, and ransomware use" || _f "detail" "$o"
printf '%s\n' "$o" | grep -E '^  \[CRITICAL\] elementor 3.0.0$' >/dev/null && _p "a CRITICAL not on the list is not marked" || _f "unmarked" "$o"
printf '%s\n' "$o" | grep -A3 'Exploited low' | grep -q 'since 2026-09-12$' && _p "the date alone when no ransomware use is known" || _f "no ransomware" "$o"
_has "the summary names them first" "$o" "ACTIVELY EXPLOITED, deal with these first: contact-form elementor"
_has "Sources names the list and its age" "$o" "CISA KEV, exploited in the wild (0h old)"
[ "$rc" = 0 ] && _p "a complete scan" || _f "rc" "$rc"
: > "$T/requests"; _scan >/dev/null
grep -q cisa.gov "$T/requests" && _f "kev cache" "fetched again within a day" || _p "the list is fetched once a day"
: > "$T/notify"; _cron >/dev/null
grep -q '^ACTIVELY EXPLOITED: 2 -- 1 critical, 3 total vulnerability finding(s)$' "$T/notify" \
  && _p "the daily mail's subject leads with them" || _f "subject" "$(head -3 "$T/notify")"
awk '/^ACTIVELY EXPLOITED -- CISA/ {a=NR} /^All findings:/ {b=NR} END {exit !(a && b && a < b)}' "$T/notify" \
  && grep -q '^  \[LOW\] contact-form 2.5 *ACTIVELY EXPLOITED' "$T/notify" \
  && _p "and the body, before all findings, including a LOW one" || _f "body" "$(cat "$T/notify")"
o=$(_dig --print)
_has "the weekly report counts them" "$o" "2 ACTIVELY EXPLOITED (CISA KEV)"
: > "$T/notify"; _dig >/dev/null
grep -q '^Weekly security report: ATTENTION -- .*2 finding(s) actively exploited in the wild' "$T/notify" \
  && _p "and says so in its subject" || _f "digest subject" "$(head -2 "$T/notify")"

_reset; _conf 'WPVULNERABILITY=1'
api plugin-elementor 0 "$(vuln 'Exploited RCE' ge 1.0.0 lt 3.5.0 0 CVE-2026-7100 6.4 m)"
printf '<html>Service unavailable</html>' > "$T/kev.json"
o=$(_scan); rc=$?
[ "$rc" = 0 ] && _p "the list cannot be downloaded: the scan is still complete (it is not a source)" || _f "kev down rc" "exit $rc"
_has "and says findings are not marked either way" "$o" "findings are not marked as exploited or not"
_hasnt "nothing is marked" "$o" "ACTIVELY EXPLOITED"
_kev ''; printf '{"vulnerabilities":[{"cveID":"CVE-2026-7100","dateAdded":"2026-10-01"}]}' > "$T/kev.json"
o=$(_scan)
[ ! -s "$T/cache/kev.txt" ] && _p "a list of a handful of entries is refused (a truncated or wrong file)" || _f "short list" "$(cat "$T/cache/kev.txt")"
_kev '{"cveID":"CVE-2026-7100","dateAdded":"2026-10-01","knownRansomwareCampaignUse":"Unknown"}'; _scan >/dev/null
touch -d "@$(( $(date +%s) - 30 * 3600 ))" "$T/cache/kev.txt"; printf 'x' > "$T/kev.json"
o=$(_scan)
_has "a refresh that fails keeps the day-old copy" "$o" "ACTIVELY EXPLOITED"
_hasnt "...without a note while it is under a week old" "$o" "could not be refreshed"
touch -d "@$(( $(date +%s) - 200 * 3600 ))" "$T/cache/kev.txt"
o=$(_scan)
_has "over a week old: said" "$o" "could not be refreshed for 200h"
_reset; _conf 'WPVULNERABILITY=1' 'KEV=0'
_kev '{"cveID":"CVE-2026-7100","dateAdded":"2026-10-01","knownRansomwareCampaignUse":"Unknown"}'
api plugin-elementor 0 "$(vuln 'Exploited RCE' ge 1.0.0 lt 3.5.0 0 CVE-2026-7100 6.4 m)"
o=$(_scan)
grep -q cisa.gov "$T/requests" && _f "KEV=0" "fetched anyway" || _p "KEV=0: the list is not fetched"
_hasnt "and nothing is marked" "$o" "ACTIVELY EXPLOITED"
o=$(PATH="$T/bin:$PATH" ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" vuln-source kev on 2>&1)
grep -q '^KEV=1$' "$T/etc/vuln-sources.conf" && ! grep -q '^KEV=0$' "$T/etc/vuln-sources.conf" && _p "vuln-source kev on|off sets it" || _f "vuln-source" "$o"

echo ""
echo "── A second Wordfence token for the production feed (10.46)"
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_API_KEY_2=second' 'WORDFENCE_FEED=both' 'WPVULNERABILITY=0' 'KEV=0'; wf '{}'
o=$(_scan)
grep -qx 'scanner first' "$T/auth" && grep -qx 'production second' "$T/auth" && [ "$(grep -c . "$T/auth")" = 2 ] \
  && _p "both feeds: scanner with the first token, production with the second" || _f "tokens" "$(cat "$T/auth")"
! grep -qx 60 "$T/sleeps" && _p "...and no 60s wait between them" || _f "no wait" "$(cat "$T/sleeps")"
_has "the fetch says which token" "$o" "production feed (second token)"
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_API_KEY_2=second' 'WORDFENCE_FEED=both' 'WPVULNERABILITY=0' 'KEV=0'; wf '{}'
printf 429 > "$T/wf-code-first"
o=$(_scan)
grep -qx 'production second' "$T/auth" && [ -f "$T/cache/wordfence-production.json" ] \
  && _p "the first token refused (429): the production feed still comes, with the second" || _f "429 first" "$(cat "$T/auth") :: $o"
_hasnt "...and the old 'skipping the production feed' is not said" "$o" "Skipping the production feed"
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_API_KEY_2=second' 'WORDFENCE_FEED=both' 'WPVULNERABILITY=0' 'KEV=0'; wf '{}'
printf 401 > "$T/wf-code-second"
o=$(_scan)
_has "the second token rejected: said, by name" "$o" "rejected the second token (HTTP 401)"
_has "...with how to replace or remove it" "$o" "set-key wordfence2 <token>"
grep -qx 'production first' "$T/auth" && grep -qx 60 "$T/sleeps" && [ -f "$T/cache/wordfence-production.json" ] \
  && _p "...and the production feed is fetched with the first token after 60s, as before" || _f "fallback" "$(cat "$T/auth") :: $(cat "$T/sleeps")"
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_FEED=both' 'WPVULNERABILITY=0' 'KEV=0'; wf '{}'
o=$(_scan)
grep -qx 'production first' "$T/auth" && grep -qx 60 "$T/sleeps" && _p "no second token: both with the first, 60s apart, unchanged" || _f "one token" "$(cat "$T/auth")"
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_API_KEY_2=second' 'WORDFENCE_FEED=scanner' 'WPVULNERABILITY=0' 'KEV=0'; wf '{}'
o=$(_scan)
[ "$(cat "$T/auth")" = 'scanner first' ] && _p "feed scanner: the second token is not used" || _f "scanner only" "$(cat "$T/auth")"
_sk() { PATH="$T/bin:$PATH" ${WASP_TEST_SH:-sh} "$T/wp-plugins.sh" "$@" 2>&1; }
_reset; _conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_FEED=both'
o=$(_sk set-key wordfence2 second)
grep -qx 'WORDFENCE_API_KEY_2=second' "$T/etc/vuln-sources.conf" && [ "$(stat -c %a "$T/etc/vuln-sources.conf")" = 600 ] \
  && _p "set-key wordfence2 stores it (0600)" || _f "set-key" "$o"
o=$(_sk set-key wordfence2 first); rc=$?
[ "$rc" != 0 ] && printf '%s' "$o" | grep -q 'That is the first token' && _p "the first token again: refused" || _f "same token" "rc=$rc $o"
o=$(_sk set-key wordfence2 'bad token'); rc=$?
[ "$rc" != 0 ] && _p "a value with spaces: refused" || _f "bad" "$o"
o=$(_sk vuln-sources)
_has "vuln-sources shows it in use" "$o" "set — fetches the production feed"
o=$(_sk set-key wordfence2 none)
! grep -q 'WORDFENCE_API_KEY_2' "$T/etc/vuln-sources.conf" && grep -q 'WORDFENCE_API_KEY=first' "$T/etc/vuln-sources.conf" \
  && _p "set-key wordfence2 none removes only it" || _f "none" "$o"
_conf 'WORDFENCE_API_KEY=first' 'WORDFENCE_FEED=scanner'
o=$(_sk set-key wordfence2 second)
_has "set on a VM whose feed is not 'both': it says the token is unused" "$o" "used only with 'both'"

# The installer's questions, run with scripted answers.
awk '/^WORDFENCE_FEED="scanner"$/ {p=1} p {print} p && /^  msg_warn "  Add later:  wp-plugins.sh set-key wordfence <token>"$/ {getline; print; exit}' \
  "$REPO/lib/01-interactive-setup.sh" > "$T/wfq.sh"
_wfq() { printf "$1" | bash -c 'msg_ok() { echo "OK: $*"; }; msg_warn() { echo "WARN: $*"; }; _sec_note() { :; }; _sec_head() { :; }
  BLD=; CL=; YW=; . "$1"; echo "K1=$WORDFENCE_API_KEY K2=$WORDFENCE_API_KEY_2 FEED=$WORDFENCE_FEED"' _ "$T/wfq.sh" 2>&1; }
o=$(_wfq 'first\n3\n\n')
_has "install, feed 'both', Enter: the primary token for both feeds (the default)" "$o" "K1=first K2= FEED=both"
_has "...said so, with the 429 note as before" "$o" "One Wordfence token fetches both feeds"
_has "...(the note)" "$o" "may report 429"
o=$(_wfq 'first\n3\n1\n')
_has "...1: the primary for both" "$o" "K1=first K2= FEED=both"
o=$(_wfq 'first\n3\n2\nsecond\n')
_has "...2: two separate tokens, the second kept" "$o" "K1=first K2=second FEED=both"
_has "...and said" "$o" "Two Wordfence tokens"
o=$(_wfq 'first\n3\n2\n\n')
_has "...2 with no second token entered: the primary for both, said" "$o" "No second token entered"
o=$(_wfq 'first\n3\n2\nfirst\n')
_has "...2 with the first token again: ignored" "$o" "K1=first K2= FEED=both"
o=$(_wfq 'first\n1\n')
_has "feed 'scanner': the question is not asked" "$o" "K1=first K2= FEED=scanner"
case "$o" in *"Tokens?"*) _f "scanner asked about tokens" "$o" ;; *) _p "...(no token question)" ;; esac
grep -q '^WORDFENCE_API_KEY_2=\$(_vars_q' "$REPO/lib/06-vars-and-payload-inject.sh" \
  && grep -q "printf 'WORDFENCE_API_KEY_2=%s" "$REPO/payload/stages/08-update-tooling.sh" \
  && grep -q 'WORDFENCE_API_KEY WORDFENCE_API_KEY_2' "$REPO/payload/bin/wasp-capture.sh" \
  && _p "it reaches the VM (vars.sh), is stored in vuln-sources.conf, and is redacted from captures" || _f "wiring" ""

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
