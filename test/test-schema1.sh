#!/usr/bin/env bash
# test-schema1.sh — image manifests in Docker Schema 1 are refused (10.50)
#
# CVE-2026-111361: for a Schema 1 manifest, containers/image took the digest from
# the unverified signature header, so a registry could serve other layers under
# a trusted image's digest. update.sh and stage 02 refuse a Schema 1 answer and
# never fall back to a tag pull for it. The same test proves that the "no such
# tag" message now reaches update.sh's caller: until 10.50 the reason was set in
# a subshell and lost.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
U="$REPO/payload/bin/update.sh"; S2="$REPO/payload/stages/02-kernel-and-runtime.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
_f() { echo "  [FAIL] $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /' | head -12; FAIL=$((FAIL + 1)); }

{ echo '_SKOPEO_ERR=""'; sed -n 's/^_SKOPEO_ERRFILE=.*/_SKOPEO_ERRFILE="$T_ERRFILE"/p' "$U"
  for fn in _skopeo_err _skopeo_digest _resolve_digest _check_component; do sed -n "/^${fn}() {/,/^}/p" "$U"; done
  echo 'sleep() { :; }'
} > "$T/fns.sh"
grep -q '^_check_component() {' "$T/fns.sh" && grep -q '^_skopeo_err() {' "$T/fns.sh" || { echo "  [FAIL] functions not found in update.sh"; exit 1; }
sed -n '/^_is_schema1() {/,/^}/p' "$S2" > "$T/s2.sh"
grep -q '^_is_schema1() {' "$T/s2.sh" || { echo "  [FAIL] _is_schema1 not found in stage 02"; exit 1; }

D=sha256:$(printf 'a%.0s' $(seq 64))
mkdir -p "$T/bin"
# skopeo inspect [--format X|--raw] docker://ref : answers by $MODE
cat > "$T/bin/skopeo" <<EOF
#!/bin/sh
case "\$MODE" in
  notag) echo "manifest unknown: MANIFEST_UNKNOWN" >&2; exit 1 ;;
esac
case "\$2" in
  --format) echo "$D" ;;
  --raw) if [ "\$MODE" = schema1 ]; then printf '{\n   "schemaVersion": 1,\n   "name": "library/wordpress",\n   "signatures": []\n}\n'
         else printf '{"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[]}\n'; fi ;;
esac
EOF
chmod +x "$T/bin/skopeo"

for SH in /bin/sh "${BUSYBOX:-$(command -v busybox || echo /none)} sh"; do
  L=$(printf '%s' "$SH" | awk '{print ($2=="sh") ? "busybox" : "host"}')
  $SH -c 'exit 0' 2>/dev/null || { _f "$L: shell missing"; continue; }
  _run() { # mode
    env -i PATH="$T/bin:/usr/bin:/bin" MODE="$1" T_ERRFILE="$T/err.$L" USE_DIGEST_PINNING=1 $SH -c ". '$T/fns.sh'
      _check_component docker.io/library/wordpress 7.1-php8.5-apache $D 7.2-php8.5-apache; rc=\$?
      echo \"rc=\$rc action=\$_UPD_ACTION ref=\$_UPD_PULL_REF\"" 2>&1
  }
  out=$(_run schema2)
  printf '%s' "$out" | grep -q "rc=0 action=bump ref=docker.io/library/wordpress@$D" \
    && _p "$L: Schema 2 / OCI: pinned by digest as before" || _f "$L: schema2" "$out"
  out=$(_run schema1)
  printf '%s' "$out" | grep -q 'rc=1 action=schema1' && printf '%s' "$out" | grep -q 'Schema 1 manifest. Refused' \
    && ! printf '%s' "$out" | grep -q 'comparing by tag only' \
    && _p "$L: Schema 1: refused, no tag-only fallback" || _f "$L: schema1" "$out"
  out=$(_run notag)
  printf '%s' "$out" | grep -q 'rc=1 action=notag' && printf '%s' "$out" | grep -q 'registry has no such tag' \
    && _p "$L: a tag the registry does not have is named (lost in a subshell before 10.50)" || _f "$L: notag" "$out"
  [ ! -e "$T/err.$L" ] && _p "$L: the error file is removed after reading" || _f "$L: error file left behind"
  for m in schema1 schema2; do
    env -i PATH="$T/bin:/usr/bin:/bin" MODE=$m $SH -c ". '$T/s2.sh'; _is_schema1 docker.io/library/wordpress:7.2" ; r=$?
    { [ $m = schema1 ] && [ $r = 0 ]; } || { [ $m = schema2 ] && [ $r = 1 ]; } \
      && _p "$L: stage 02 tells ${m} apart" || _f "$L: stage 02 ${m}: rc=$r"
  done
done
grep -q 'err "Refused images served as Docker Schema 1 manifests' "$S2" && grep -q '_is_schema1 "$ref" && return 1' "$S2" \
  && _p "stage 02 stops the install on a Schema 1 image and never pins one" || _f "stage 02 refusal missing"
echo ""
echo "  schema1: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
