#!/usr/bin/env bash
# test-age-key.sh — a backup key is tried when it is given, and can be changed (10.59)
# The shipped tool, with the real age where there is one and stand-ins for an old
# one (which cannot use a post-quantum key) and a new one.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
ok() { if [ "$1" = 1 ]; then PASS=$((PASS+1)); echo "  [PASS] $2"; else FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$2" "${3:-}"; fi; }
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: needs root"; exit 0; }
mkdir -p "$T/old" "$T/new"
printf '#!/bin/sh\n[ "$1" = --version ] && { echo 1.2.1; exit 0; }\ncat >/dev/null\ncase "$2" in age1pq1*) echo "age: error: pq plugin: not found" >&2; exit 1 ;; esac\n' > "$T/old/age"
printf '#!/bin/sh\n[ "$1" = --version ] && { echo 1.4.0; exit 0; }\ncat >/dev/null\n' > "$T/new/age"; chmod +x "$T"/*/age
X=$(printf 'q%.0s' $(seq 1 58)); K1="age1$X"; K2="age1z$X"; PQ="age1pq1$(printf 'z%.0s' $(seq 1 1952))"
echo "The backup key"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  R() { v=$1; a=$2; shift 2; printf '%s\n' "$a" | WASP_OFFSITE_CONF="$T/c" PATH="$T/$v:$PATH" $SH "$REPO/payload/bin/wasp-offsite-backup.sh" "$@" 2>&1; }
  C() { printf 'OFFSITE_METHOD=rclone\nOFFSITE_DEST=r:b/p\nOFFSITE_RETAIN=14\nOFFSITE_AGE_RECIPIENT=%s\nOFFSITE_APPEND_ONLY=yes\n' "$K1" > "$T/c"; rm -f "$T/c.prev"; }
  key() { sed -n 's/^OFFSITE_AGE_RECIPIENT=//p' "$T/c"; }
  C; o=$(R old y set-key "$PQ"); rc=$?
  ok "$([ $rc != 0 ] && [ "$(key)" = "$K1" ] && printf '%s' "$o" | grep -q 'needs 1.3 or newer' && printf '%s' "$o" | grep -q 'pq=false' && echo 1)" "$L: an old age and a post-quantum key: refused when given, with both ways out, nothing changed" "rc=$rc $o"
  o=$(R new y set-key "$PQ"); rc=$?
  ok "$([ $rc = 0 ] && [ "$(key)" = "$PQ" ] && [ "$(grep -c RECIPIENT "$T/c")" = 1 ] && grep -q '^OFFSITE_DEST=r:b/p$' "$T/c" && grep -q "$K1" "$T/c.prev" && printf '%s' "$o" | grep -q 'OLD private key' && [ "$(stat -c %a "$T/c")" = 600 ] && echo 1)" "$L: a new age takes it, all 1,959 characters; the other settings and the old key are kept" "rc=$rc $(wc -c < "$T/c") $o"
  C; o=$(R new n set-key "$K2"); ok "$([ "$(key)" = "$K1" ] && printf '%s' "$o" | grep -q 'Nothing changed' && echo 1)" "$L: without the private key put away, nothing changes" "$o"
  o=$(R new y set-key "AGE-SECRET-KEY-1ABC"); rc=$?; ok "$([ $rc != 0 ] && [ "$(key)" = "$K1" ] && printf '%s' "$o" | grep -q 'PRIVATE key' && ! printf '%s' "$o" | grep -q 1ABC && echo 1)" "$L: a private key is refused and not repeated" "$o"
  o=$(R new y set-key age1short); rc=$?; ok "$([ $rc != 0 ] && [ "$(key)" = "$K1" ] && echo 1)" "$L: half a key is refused" "$o"
  if command -v age-keygen >/dev/null; then
    rm -f "$T/k"; age-keygen -o "$T/k" 2>/dev/null; p=$(sed -n 's/^# public key: //p' "$T/k"); mkdir -p "$T/none"
    o=$(R none y set-key "$p"); echo data | gzip > "$T/b.gz"; rm -f "$T/b.age"; age -r "$(key)" -o "$T/b.age" "$T/b.gz" 2>/dev/null
    ok "$([ "$(age -d -i "$T/k" "$T/b.age" 2>/dev/null | gunzip)" = data ] && echo 1)" "$L: a real key, set, encrypts what its private half opens" "$o"
  fi
done
echo "  ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
