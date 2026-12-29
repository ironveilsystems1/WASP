#!/usr/bin/env bash
# test-pve-notes.sh — the Proxmox notes command wasp-pve-notes.sh prints
#
# The command runs on a Proxmox host. Here it runs against stand-ins for pvesh
# (which answers with a VM config as JSON) and qm (which records what would be
# written), with the host's perl and JSON::PP, as on Proxmox VE.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TOOL="$REPO/payload/bin/wasp-pve-notes.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
_f() { echo "  [FAIL] $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /' | head -20; FAIL=$((FAIL + 1)); }
command -v perl >/dev/null && perl -MJSON::PP -e1 2>/dev/null || { echo "  perl with JSON::PP is needed (Proxmox has it)"; exit 1; }

mkdir -p "$T/bin"
printf "WASP_VERSION='10.49'\nPVE_VMID='500'\n" > "$T/vars.sh"
echo 3.25.0 > "$T/rel"
cat > "$T/notes.md" <<'EOF'
### WASP

WordPress Alpine Security Platform

**Build** 10.4
**Alpine** 3.24.1 (built from Alpine's packages)
**Installed** 2026-10-17

---
Operator's own note: call before changes; it's "the fire site".
EOF
_cfg() { python3 -c 'import json,sys; d={"cores":2}
if sys.argv[1]: d["description"]=open(sys.argv[1]).read()
print(json.dumps(d))' "${1:-}" > "$T/cfg.json"; }
cat > "$T/bin/pvesh" <<EOF
#!/bin/sh
[ -f "$T/pvefail" ] && { echo "no such VM" >&2; exit 2; }
case "\$2" in "/nodes/\$(hostname)/qemu/500/config") cat "$T/cfg.json" ;; *) echo "wrong path \$2" >&2; exit 2 ;; esac
EOF
cat > "$T/bin/qm" <<EOF
#!/bin/sh
[ "\$1 \$2 \$3" = "set 500 --description" ] || exit 1
printf '%s' "\$4" > "$T/written.md"
EOF
chmod +x "$T/bin/"*

for SH in /bin/sh "${BUSYBOX:-$(command -v busybox || echo /nonexistent)} sh"; do
  L=$(printf '%s' "$SH" | awk '{print ($2=="sh") ? "busybox" : "host"}')
  $SH -c 'exit 0' 2>/dev/null || { _f "$L: shell not available"; continue; }
  out=$(WASP_VARS="$T/vars.sh" WASP_ALPINE_RELEASE_FILE="$T/rel" $SH "$TOOL")
  cmd=$(printf '%s\n' "$out" | grep '^VMID=')
  [ -n "$cmd" ] && [ "$(printf '%s\n' "$out" | grep -c '^VMID=')" = 1 ] \
    && _p "$L: prints one host command" || _f "$L: command" "$out"
  _cfg "$T/notes.md"; rm -f "$T/written.md"
  res=$(PATH="$T/bin:$PATH" bash -c "$cmd" 2>&1)
  want=$(sed -e 's/^\*\*Build\*\* 10.4$/**Build** 10.49/' -e 's/^\*\*Alpine\*\* 3.24.1 /**Alpine** 3.25.0 /' \
             -e "s/^\(\*\*Installed\*\* 2026-10-17\)$/\1\n**Upgraded** $(date -u +%Y-%m-%d)/" "$T/notes.md")
  [ "$(cat "$T/written.md" 2>/dev/null)" = "$want" ] && printf '%s' "$res" | grep -q 'VM 500 notes: Build 10.49, Alpine 3.25.0' \
    && _p "$L: Build and Alpine lines updated, Upgraded added, every other line kept" \
    || _f "$L: rewrite" "$(diff <(printf '%s\n' "$want") "$T/written.md" 2>&1) $res"
  cp "$T/written.md" "$T/w1.md"; _cfg "$T/w1.md"
  PATH="$T/bin:$PATH" bash -c "$cmd" >/dev/null 2>&1
  cmp -s "$T/w1.md" "$T/written.md" && [ "$(grep -c '^\*\*Upgraded\*\*' "$T/written.md")" = 1 ] \
    && _p "$L: run twice, the same notes (one Upgraded line)" || _f "$L: twice" "$(cat "$T/written.md")"
  _cfg ""; rm -f "$T/written.md"
  PATH="$T/bin:$PATH" bash -c "$cmd" >/dev/null 2>&1
  grep -q '^\*\*Build\*\* 10.49$' "$T/written.md" 2>/dev/null && grep -q '^\*\*Upgraded\*\*' "$T/written.md" \
    && _p "$L: empty notes get a Build and Upgraded line" || _f "$L: empty" "$(cat "$T/written.md" 2>/dev/null)"
  touch "$T/pvefail"; rm -f "$T/written.md"
  res=$(PATH="$T/bin:$PATH" bash -c "$cmd" 2>&1)
  rm -f "$T/pvefail"
  [ ! -f "$T/written.md" ] && printf '%s' "$res" | grep -q 'notes not changed' \
    && _p "$L: notes that cannot be read are not written" || _f "$L: unreadable" "$res"
  printf "WASP_VERSION='10.49'\n" > "$T/vars-old.sh"
  out=$(WASP_VARS="$T/vars-old.sh" WASP_ALPINE_RELEASE_FILE="$T/rel" $SH "$TOOL" 2>&1); rc=$?
  [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'wasp-pve-notes.sh <vmid>' \
    && _p "$L: a VM from before 10.49 is asked for its ID" || _f "$L: no vmid" "$out"
  out=$(WASP_VARS="$T/vars-old.sh" WASP_ALPINE_RELEASE_FILE="$T/rel" $SH "$TOOL" 500 2>&1)
  printf '%s' "$out" | grep -q '^VMID=500 ' && _p "$L: ...and takes it as an argument" || _f "$L: vmid arg" "$out"
  out=$(WASP_VARS="$T/vars-old.sh" WASP_ALPINE_RELEASE_FILE="$T/rel" $SH "$TOOL" '500;reboot' 2>&1); rc=$?
  [ "$rc" = 1 ] && ! printf '%s' "$out" | grep -q '^VMID=' && _p "$L: an ID that is not a number is refused" || _f "$L: bad vmid" "$out"
done
# ── full (10.82): the notes anew, the operator's own kept ──
printf "WASP_VERSION='10.82'\nPVE_VMID='500'\nWP_DOMAIN='www.example.com'\nWP_SCHEME='https'\nWP_ADMIN_SLUG='door'\nADMIN_CIDR='10.0.0.0/24'\nPROXY_IP='10.0.0.9'\nADMIN_USER='ops'\n" > "$T/vars-full.sh"
for SH in /bin/sh "${BUSYBOX:-$(command -v busybox || echo /nonexistent)} sh"; do
  L=$(printf '%s' "$SH" | awk '{print ($2=="sh") ? "busybox" : "host"}')
  # The printed command, with the host's /root moved into the test's folder.
  _full() { : > "$T/written.md"; WASP_NOTES_IP=192.0.2.5 WASP_VARS="$T/vars-full.sh" WASP_ALPINE_RELEASE_FILE="$T/rel" $SH "$TOOL" full | grep '^VMID=' | sed "s#O=/root/notes-#O=$T/old-$1-#" > "$T/full-cmd"; PATH="$T/bin:$PATH" bash "$T/full-cmd" 2>&1; }
  _cfg "$T/notes.md"; o=$(_full "$L-1"); w=$(cat "$T/written.md")
  grep -qx '\*\*Installed\*\* 2026-10-17' <<<"$w" && grep -qx '\*\*Build\*\* 10.82' <<<"$w" && grep -qF '](https://www.example.com/door)' <<<"$w" && grep -qF '`ssh ops@192.0.2.5`' <<<"$w" && ! grep -q '@@\|#DATE#' <<<"$w" \
    && _p "$L: full: every value filled in, the install date taken from the old notes" || _f "$L: full" "$o $w"
  grep -q "it's \"the fire site\"" <<<"$w" && [ "$(cat "$T/old-$L-1"-*)" = "$(cat "$T/notes.md")" ] && _p "$L: ...text it does not know is kept at the end, and the old notes in a file" || _f "$L: full, own notes" "$w"
  cp "$T/written.md" "$T/w2.md"; _cfg "$T/w2.md"; _full "$L-2" >/dev/null; [ "$(cat "$T/w2.md")" = "$(cat "$T/written.md")" ] && _p "$L: ...and run again, nothing changes" || _f "$L: full twice" "$(diff "$T/w2.md" "$T/written.md")"
  { cat "$T/w2.md"; echo; echo "Tony has the key."; } > "$T/w3.md"; _cfg "$T/w3.md"; _full "$L-3" >/dev/null
  [ "$(grep -c 'Tony has the key' "$T/written.md")" = 1 ] && [ "$(grep -c '^#### Your own notes' "$T/written.md")" = 1 ] && _p "$L: ...what is written under Your own notes stays" || _f "$L: own section" "$(cat "$T/written.md")"
  printf '#!/bin/sh\necho "no such VM" >&2; exit 2\n' > "$T/nobin-pvesh"; mkdir -p "$T/bad"; cp "$T/nobin-pvesh" "$T/bad/pvesh"; cp "$T/bin/qm" "$T/bad/qm"; chmod +x "$T/bad/"*
  : > "$T/written.md"; o=$(PATH="$T/bad:$PATH" bash "$T/full-cmd" 2>&1); [ ! -s "$T/written.md" ] && grep -q 'not changed' <<<"$o" && _p "$L: ...unreadable notes are not written" || _f "$L: full unreadable" "$o"
done
n=$(HN=wp01 REPO_DIR="$REPO" WP_DOMAIN='a&b|`x`.example' VM_IP=192.0.2.7 VMID=9 ADMIN_USER=ops ALPINE_VER=3.25 WASP_VERSION=1 bash -c 'eval "$(sed -n "/^_wasp_vm_notes() {/,/^}/p" "$1/lib/07-vm-create-and-start.sh")"; _wasp_vm_notes' _ "$REPO")
grep -q '^## abx.example$' <<<"$n" && ! grep -q '@@' <<<"$n" && ! LC_ALL=C grep -q '[^ -~]' <<<"$n" \
  && _p "the installer writes the same text: plain ASCII, no markup from a name" || _f "render" "$n"
# The installer records the ID in vars.sh.
grep -q '^PVE_VMID=$(_vars_q "${VMID:-}")$' "$REPO/lib/06-vars-and-payload-inject.sh" \
  && _p "the installer records PVE_VMID in vars.sh" || _f "PVE_VMID not recorded at install"
echo ""
echo "  pve notes: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
