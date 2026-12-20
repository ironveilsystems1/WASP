#!/usr/bin/env bash
# =============================================================================
# test-php-compat.sh — WASP's PHP, checked under the PHP that runs it
# =============================================================================
#
# 10.47. Production runs WASP's PHP on PHP 8.5: the mu-plugins in the WordPress
# image (wordpress:7.2-php8.5-apache), the content tools in the wp-cli image.
# CI ran it on Ubuntu's PHP 8.3, whose php.ini hides deprecations, and the
# suite's own lint threw php -l's output away and looked only at its exit code,
# which is 0 for a file that is deprecated but still parses. A break that only
# 8.5 reports would have passed every check.
#
# What this checks, under whichever php is on PATH (or WASP_TEST_PHP):
#
#   version     WASP_TEST_PHP_EXPECT=8.5 makes a runner that quietly got
#               another PHP fail, rather than test the wrong thing and pass
#   lint        every PHP file a release ships, with every error level on:
#               a parse error, or any deprecation, warning or notice the
#               compiler reports, fails it
#   embedded    the same for the PHP inside WASP's shell scripts (php -r,
#               wp eval, the PHP heredoc), cut out by extract-embedded-php.py.
#               The first PHP 8.5 deprecation found was there and in no .php
#               file: a plain read of $http_response_header, which 8.5 reports
#               while compiling, before error_reporting(0) inside the block runs
#   run         every PHP test (test/*.php) with every error level on and
#               errors logged to a file: its exit code, and any deprecation,
#               warning or notice raised in this repository's code
#
#   --log FILE  a PHP error log written while other tests ran (the real
#               WordPress tests in CI: see test/README.md): fails on any
#               deprecation, warning or notice raised in a file WASP ships,
#               or in code WASP's tools hand to wp eval; WordPress's and
#               wp-cli's own are listed and counted, not failed, because
#               they are not ours to fix and a WordPress release fixes them
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PHP=${WASP_TEST_PHP:-php}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /'; return 0; }

# The levels PHP reports below an error. A fatal is caught by the exit code.
LEVELS='PHP (Deprecated|Warning|Notice|Strict Standards):'

# The PHP a release ships: what this test holds to the line above.
shipped() { (cd "$REPO" && find payload lib hive -name '*.php' -type f 2>/dev/null | LC_ALL=C sort); }

# A log line is ours if it names a file WASP ships (by name: the real WordPress
# tests copy the mu-plugins into a WordPress tree, so the path differs) or code
# WASP's tools pass to wp eval / eval-file.
ours_pattern() {
  shipped | sed 's|.*/||; s/[.]/[.]/g' | paste -sd'|' -
}

scan_log() {   # $1 log, $2 label
  _log=$1; _label=$2
  [ -s "$_log" ] || { _p "$_label: nothing reported"; return 0; }
  _pat=$(ours_pattern)
  grep -E "$LEVELS" "$_log" | sed 's/^\[[^]]*\] //' | sort | uniq -c | sort -rn > "$T/levels" || true
  # eval()'d code: what WASP's tools hand to wp eval. Command line code: php -r,
  # which only WASP's tools run.
  grep -E "($_pat)|eval\(\)'d code|Command line code|$REPO/test/" "$T/levels" > "$T/ours" || true
  grep -vE "($_pat)|eval\(\)'d code|Command line code|$REPO/test/" "$T/levels" > "$T/theirs" || true
  if [ -s "$T/theirs" ]; then
    printf '  [info] %s: %s reported by WordPress or wp-cli (not ours; counted, not failed):\n' \
      "$_label" "$(awk '{n+=$1} END {print n+0}' "$T/theirs")"
    head -15 "$T/theirs" | sed 's/^/         /'
  fi
  if [ -s "$T/ours" ]; then
    _f "$_label: WASP's code raised these" "$(head -30 "$T/ours")"
  else
    _p "$_label: no deprecation, warning or notice from WASP's code"
  fi
}

if ! command -v "$PHP" >/dev/null 2>&1; then
  echo "  SKIPPED: no php (set WASP_TEST_PHP)"; exit 0
fi

if [ "${1:-}" = --log ]; then
  [ -n "${2:-}" ] || { echo "usage: test-php-compat.sh --log FILE" >&2; exit 2; }
  echo "── PHP compatibility: error log $2 ──────────────────────"
  if [ ! -e "$2" ]; then
    # No log at all means the logging set-up did not take, so nothing was
    # checked. That must not read as clean.
    _f "no log at $2: the tests did not log through it, so nothing was checked"
  else
    scan_log "$2" "the logged run"
  fi
  printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]; exit $?
fi

VER=$("$PHP" -r 'echo PHP_VERSION;' 2>/dev/null)
echo "── PHP compatibility: PHP ${VER:-unknown} ──────────────────────"

# --- version ------------------------------------------------------------------
if [ -n "${WASP_TEST_PHP_EXPECT:-}" ]; then
  case "$VER" in
    "$WASP_TEST_PHP_EXPECT"|"$WASP_TEST_PHP_EXPECT".*) _p "PHP $VER is the $WASP_TEST_PHP_EXPECT this run was asked for" ;;
    *) _f "PHP $VER is not the $WASP_TEST_PHP_EXPECT this run was asked for" ;;
  esac
fi

# --- the checks catch what they are for ---------------------------------------
# A check that cannot fail proves nothing, so each is shown failing first.
printf '<?php\n$who = "x";\necho "hi ${who}";\n' > "$T/deprecated.php"   # ${var}: deprecated since 8.2
_o=$("$PHP" -n -d error_reporting=-1 -d display_errors=1 -l "$T/deprecated.php" 2>&1)
if printf '%s' "$_o" | grep -q 'Deprecated:'; then
  _p "the lint reports a deprecation php -l still passes (exit code alone would not)"
else
  _f "the lint did not report a known deprecation" "$_o"
fi
{
  echo "[20-Dec-2026 10:00:00 UTC] PHP Deprecated:  Something in /srv/wp/wp-content/mu-plugins/09-wasp-events.php on line 3"
  echo "[20-Dec-2026 10:00:01 UTC] PHP Warning:  Something in /srv/wp/wp-includes/class-wpdb.php on line 9"
} > "$T/selfcheck.log"
_o=$(PASS=0; FAIL=0; scan_log "$T/selfcheck.log" "self-check"; echo "fail=$FAIL")
case "$_o" in
  *fail=1*) printf '%s' "$_o" | grep -q 'class-wpdb.php' \
        && _p "a log line from a WASP file fails; WordPress's own is listed, not failed" \
        || _f "the log scan did not list WordPress's own line" "$_o" ;;
  *) _f "the log scan let a WASP deprecation through" "$_o" ;;
esac

# --- lint: every shipped file, every level on ----------------------------------
_n=0; _bad=0
while IFS= read -r rel; do
  _n=$((_n+1))
  src="$REPO/$rel"; chk=$src
  case "$rel" in
    payload/mu-plugins/*)
      # The installer fills these in; a placeholder left bare is not valid PHP.
      chk="$T/lint-$(basename "$rel")"
      sed -e 's/WPVM_SLUG_PLACEHOLDER/testslug/' \
          -e 's/WPVM_MFA_ENFORCE_PLACEHOLDER/1/' \
          -e 's/WPVM_MFA_GRACE_PLACEHOLDER/7/' "$src" > "$chk" ;;
  esac
  _o=$("$PHP" -n -d error_reporting=-1 -d display_errors=1 -d log_errors=0 -l "$chk" 2>&1); _rc=$?
  if [ "$_rc" -ne 0 ] || printf '%s' "$_o" | grep -qE '(Deprecated|Warning|Notice|Strict Standards):'; then
    _bad=$((_bad+1))
    _f "lint $rel" "$(printf '%s' "$_o" | grep -v '^No syntax errors' | sed "s|$chk|$rel|g")"
  fi
done <<EOF
$(shipped)
EOF
[ "$_bad" -eq 0 ] && _p "lint: all $_n shipped PHP files parse with nothing reported"

# --- embedded: the PHP inside the shell scripts --------------------------------
if command -v python3 >/dev/null 2>&1; then
  # Shown failing first, on the form that was found: a plain read is reported
  # at compile time, a read through ?? is not.
  printf '%s\n' "php -r 'error_reporting(0); @file_get_contents(\"x\"); echo \$http_response_header[0];' 2>/dev/null" > "$T/probe.sh"
  mkdir -p "$T/probe/payload/bin"; cp "$T/probe.sh" "$T/probe/payload/bin/probe.sh"
  ( cd "$T/probe" && python3 "$REPO/test/extract-embedded-php.py" "$T/probe-out" ) > /dev/null
  _o=$("$PHP" -n -d error_reporting=-1 -d display_errors=1 -l "$T/probe-out/001.php" 2>&1)
  case "$_o" in
    *Deprecated*) _p "embedded: a plain \$http_response_header read in a php -r block is cut out and reported" ;;
    *) case "$VER" in
         8.[0-4].*) _p "embedded: the probe block is cut out (PHP $VER does not deprecate it)" ;;
         *) _f "embedded: the probe was not reported" "$_o" ;;
       esac ;;
  esac
  ( cd "$REPO" && python3 test/extract-embedded-php.py "$T/emb" ) > "$T/emb.list"
  _n=0; _bad=0
  while read -r f where; do
    [ -n "$f" ] || continue
    _n=$((_n+1))
    _o=$("$PHP" -n -d error_reporting=-1 -d display_errors=1 -d log_errors=0 -l "$f" 2>&1); _rc=$?
    if [ "$_rc" -ne 0 ] || printf '%s' "$_o" | grep -qE '(Deprecated|Warning|Notice|Strict Standards):'; then
      _bad=$((_bad+1))
      _f "embedded PHP at $where" "$(printf '%s' "$_o" | grep -v '^No syntax errors' | sed "s|$f|$where (block)|g")"
    fi
  done < "$T/emb.list"
  if [ "$_n" -lt 20 ]; then
    _f "embedded: only $_n blocks found; the extractor has stopped finding them"
  elif [ "$_bad" -eq 0 ]; then
    _p "embedded: all $_n PHP blocks in the shell scripts parse with nothing reported"
  fi
else
  echo "  [skip] embedded PHP: no python3 to cut the blocks out"
fi

# --- run: every PHP test, every level on, logged ------------------------------
for t in "$REPO"/test/*.php; do
  name=$(basename "$t")
  [ "$name" = php-error-recorder.php ] && continue   # the CI recorder, not a test
  log="$T/run-$name.log"; : > "$log"
  env WASP_CLEAN_BATCH=2 "$PHP" -d error_reporting=-1 -d display_errors=0 \
      -d log_errors=1 -d error_log="$log" "$t" > "$T/out" 2>&1
  rc=$?
  if [ "$rc" -ne 0 ]; then
    _f "$name exits $rc under PHP $VER" "$(tail -15 "$T/out")"
  fi
  scan_log "$log" "$name"
done

printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
