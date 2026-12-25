#!/usr/bin/env bash
# =============================================================================
# test-core-version.sh — "core matches the pinned image" compares versions
# =============================================================================
# The check compared core's version with the TEXT of the image tag. A tag names
# a release line: "7.1-php8.4-apache" holds 7.1.5, so four up-to-date live
# sites were told they served an older version (10.65). It now reads the version
# from the image's own copy, and an older core still fails.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
echo ""; echo "Core version against the pinned image"
{ printf 'pass() { echo "PASS $1"; }; fail() { echo "FAIL $1"; }; info() { echo "INFO $1"; }\n'
  sed -n '/^_wpver=/,/^# --- MFA enforcement/p' "$REPO/payload/bin/validate-wordpress.sh" \
    | sed "s|/etc/wp-install/pinned.env|$T/pinned.env|"; } > "$T/v.sh"
cat > "$T/podman" <<STUB
#!/bin/sh
# exec wordpress sh -c <script>: run it with the two trees moved to the test's.
s=\$(printf '%s' "\$5" | sed "s|/var/www/html|$T/live|; s|/usr/src/wordpress|$T/image|")
sh -c "\$s"
STUB
chmod +x "$T/podman"; mkdir -p "$T/live/wp-includes" "$T/image/wp-includes"
_t() {  # <core> <image, - for unreadable> <tag> <PASS|FAIL> <what>
  printf "<?php\n\$wp_version = '%s';\n" "$1" > "$T/live/wp-includes/version.php"
  rm -f "$T/image/wp-includes/version.php"
  [ "$2" = - ] || printf "<?php\n\$wp_version = '%s';\n" "$2" > "$T/image/wp-includes/version.php"
  printf "WP_TAG='%s'\n" "$3" > "$T/pinned.env"
  _o=$(PATH="$T:$PATH" sh "$T/v.sh" 2>&1)
  case "$_o" in "$4 "*) PASS=$((PASS+1)); echo "  [PASS] $5" ;;
    *) FAIL=$((FAIL+1)); echo "  [FAIL] $5"; echo "         $_o" ;; esac
}
_t 7.1.5  7.1.5  7.1-php8.4-apache   PASS "a release-line tag with the image's own version is up to date"
_t 7.1.4  7.1.5  7.1-php8.4-apache   FAIL "core older than the image still fails, on the same line"
_t 7.0.9  7.1    7.1-php8.4-apache   FAIL "core from an older line still fails"
_t 7.1.10 7.1.9  7.1-php8.4-apache   PASS "WordPress updated itself past the image: 7.1.10 is newer than 7.1.9"
_t 7.2    7.2    7.2-php8.5-apache   PASS "a first release"
_t 7.1.5  -      7.1-php8.4-apache   PASS "image version unreadable: the tag's line is compared"
_t 7.0.9  -      7.1-php8.4-apache   FAIL "image version unreadable, older line"
_t 7.10.1 -      7.1-php8.4-apache   FAIL "7.10 is not on the 7.1 line"
echo "  core-version: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
