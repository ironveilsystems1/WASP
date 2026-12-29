#!/bin/sh
# =============================================================================
# wasp-pve-notes.sh — bring the VM's Proxmox notes up to date with what it runs
# =============================================================================
#
#   wasp-pve-notes.sh [<vmid>]     print the command to run on the Proxmox host
#   wasp-pve-notes.sh full [<vmid>]   the same, for the whole notes in this
#                                  release's form; your own notes are kept
#   wasp-pve-notes.sh values       the build, Alpine release and date it uses
#
# 10.49. The installer writes the VM's notes on the Proxmox host (lib/07):
# "Build 10.4, Alpine 3.24.1, Installed ...". Nothing changed them after that,
# so a VM upgraded to 10.48 still read "Build 10.4" in the Proxmox panel
# (a client VM, 2026-12-20). The VM cannot change them itself, by
# design: it holds no Proxmox credential. So this prints the one command that
# does, with this VM's values in it, for the operator to run on the host.
#
# The command, run on the host as root:
#   - reads the notes as they are (pvesh, JSON, decoded with perl's JSON::PP,
#     both on every Proxmox VE host)
#   - sets the "**Build**" line to this VM's build and the release number on
#     the "**Alpine**" line to the running Alpine; adds or replaces a single
#     "**Upgraded**" line under "**Installed**"
#   - leaves every other line alone, the operator's own notes included
#   - writes them back with qm set, and says so; nothing is written if the
#     notes could not be read
#
# The VM's Proxmox ID is recorded at install from 10.49 (PVE_VMID in vars.sh);
# an older VM names it: wasp-pve-notes.sh 500.
# =============================================================================
set -u
VARS="${WASP_VARS:-/etc/wp-install/vars.sh}"
REL_FILE="${WASP_ALPINE_RELEASE_FILE:-/etc/alpine-release}"
[ -r "$VARS" ] && . "$VARS" 2>/dev/null

# ── The notes themselves (10.82) ────────────────────────────────────────────
# One text for the installer (lib/07 calls "render" with its values in N_*) and
# for "full" below. Proxmox shows it as Markdown in a narrow panel, so: tables of
# two short columns, about 46 characters, and plain ASCII, because the panel
# showed dashes and arrows as "???". The Build, Alpine and Installed lines keep
# their form: the command below, printed by older releases too, looks for them.
_render() {
  _v() { printf '%s' "$1" | tr -d '\n\r|&\\`<>'; }
  cat <<'NOTES' | sed -e "s|@@SITE@@|$(_v "$N_SITE")|g" -e "s|@@URL@@|$(_v "$N_URL")|g" -e "s|@@LOGIN@@|$(_v "$N_LOGIN")|g" \
    -e "s|@@BUILD@@|$(_v "$N_BUILD")|g" -e "s|@@ALPINE@@|$(_v "$N_ALPINE")|g" -e "s|@@DATE@@|$(_v "$N_DATE")|g" \
    -e "s|@@ADMINIP@@|$(_v "$N_ADMINIP")|g" -e "s|@@PROXY@@|$(_v "$N_PROXY")|g" -e "s|@@ADMIN@@|$(_v "$N_ADMIN")|g" \
    -e "s|@@IP@@|$(_v "$N_IP")|g" -e "s|@@VMID@@|$(_v "$N_VMID")|g"
## @@SITE@@

IronVeil Systems - WASP
WordPress Alpine Security Platform

**Build** @@BUILD@@
**Alpine** @@ALPINE@@
**Installed** @@DATE@@

| Open | |
|:--|:--|
| Site | [@@SITE@@](@@URL@@) |
| Sign in | [WordPress admin](@@LOGIN@@) |
| Help | [Manual](https://github.com/ironveilsystems1/WASP/blob/main/docs/manual/README.md) |
| Releases | [What changed](https://github.com/ironveilsystems1/WASP/blob/main/CHANGELOG.md) |

| Access | |
|:--|:--|
| SSH | `ssh @@ADMIN@@@@@IP@@` |
| Console | `qm terminal @@VMID@@` |
| wp-admin from | @@ADMINIP@@ |
| Through proxy | @@PROXY@@ |

Everybody else gets 403. Root cannot sign in over SSH.

#### Every day

Start with `doas wasp-menu.sh`: it asks what you want to do. Or directly, each with `doas`:

| Question | Command |
|:--|:--|
| Is it healthy? | `validate-wordpress.sh` |
| Any updates? | `update.sh check` |
| Known flaws? | `wasp-host-scan.sh` |
| Backed up? | `wasp-offsite-backup.sh status` |

#### Something is wrong

| | |
|:--|:--|
| Find the cause | `wasp-triage.sh` |
| Collect it to send | `wasp-capture.sh report` |
| Locked out | `wasp-users.sh` |

Local backups: `/root/wp-db-backups/`. Off-site copies open only with your age key: keep it where you can reach it without this VM.

#### New VM

1. Finish WordPress at Sign in, above.
2. Set up two-factor. **Print the backup codes.**
3. Run `doas validate-wordpress.sh`.

#### Your own notes

NOTES
}
if [ "${1:-}" = render ]; then _render; exit 0; fi

BUILD="${WASP_VERSION:-unknown}"
ALPINE=$(head -1 "$REL_FILE" 2>/dev/null | tr -cd '0-9.')
DATE=$(date -u +%Y-%m-%d)

case "${1:-}" in
  values)
    printf 'build=%s alpine=%s date=%s vmid=%s\n' "$BUILD" "${ALPINE:-unknown}" "$DATE" "${PVE_VMID:-unknown}"
    exit 0 ;;
  -h|--help)
    sed -n '4,9p' "$0"; exit 0 ;;
esac

FULL=0; [ "${1:-}" != full ] || { FULL=1; shift; }
VMID="${1:-${PVE_VMID:-}}"
case "$VMID" in
  ''|*[!0-9]*)
    echo "This VM's Proxmox ID is not recorded (VMs installed before 10.49). Name it:" >&2
    echo "  wasp-pve-notes.sh $([ "$FULL" = 0 ] || echo "full ")<vmid>        (the number in the Proxmox tree, e.g. 500)" >&2
    exit 1 ;;
esac
case "$BUILD$ALPINE" in *[!0-9.a-z]*) echo "Unexpected build or Alpine value; not printing a command." >&2; exit 1 ;; esac
[ -n "$ALPINE" ] || { echo "Cannot read ${REL_FILE}." >&2; exit 1; }

if [ "$FULL" = 1 ]; then
  N_SITE="${WP_DOMAIN:-$(hostname)}"; N_URL="${WP_SCHEME:-https}://${N_SITE}/"; N_LOGIN="${WP_SCHEME:-https}://${N_SITE}/${WP_ADMIN_SLUG:-wp-login.php}"
  N_BUILD=$BUILD; N_ALPINE=$ALPINE; N_DATE='#DATE#'; N_ADMINIP="${ADMIN_CIDR:-any} ${ALLOWED_ADMIN_IP:-}"; N_PROXY="${PROXY_IP:-none}"; N_ADMIN="${ADMIN_USER:-admin}"; N_VMID=$VMID
  N_IP="${WASP_NOTES_IP:-$(ip -4 route get 192.0.2.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -1)}"; N_IP="${N_IP:-vm-ip}"
  B64=$(_render | base64 | tr -d '\n')
  echo "Run this on the Proxmox host, as root. It writes this VM's notes anew. What you"
  echo "wrote yourself is kept at the end, and the old notes in /root:"
  echo ""
  cat <<CMD
VMID=${VMID} U=${DATE} N=${B64}; O=/root/notes-\$VMID-\$(date +%Y%m%d-%H%M%S).md; D=\$(pvesh get "/nodes/\$(hostname)/qemu/\$VMID/config" --output-format json | N=\$N U=\$U O=\$O perl -MJSON::PP -MMIME::Base64 -0777 -ne '\$d = decode_json(\$_)->{description} // ""; open(\$o, ">:utf8", \$ENV{O}) or die; print \$o \$d; close \$o or die; \$n = decode_base64(\$ENV{N}); (\$i) = \$d =~ /^\*\*Installed\*\*[ \t]*([0-9-]+)/m; \$i //= "unknown"; \$n =~ s/#DATE#/\$i\n**Upgraded** \$ENV{U}/; if (\$d =~ /^#### Your own notes[ \t]*\n(.*)\z/ms) { \$w = \$1 } elsif (\$d =~ /source of truth\.\*(.*)\z/s) { \$w = \$1 } else { \$w = \$d } \$w =~ s/\A\s+|\s+\z//g; binmode STDOUT, ":utf8"; print \$n, \$w, "\n"') && [ -n "\$D" ] && qm set "\$VMID" --description "\$D" >/dev/null && echo "VM \$VMID: new notes. The old ones: \$O" || echo "VM \$VMID notes not changed"
CMD
  exit 0
fi

echo "Run this on the Proxmox host, as root (it changes only this VM's notes):"
echo ""
# One line, single-quoted program, no single quote inside it.
cat <<CMD
VMID=${VMID} B=${BUILD} A=${ALPINE} U=${DATE}; F=/tmp/wasp-notes-\$VMID; pvesh get "/nodes/\$(hostname)/qemu/\$VMID/config" --output-format json | B=\$B A=\$A U=\$U perl -MJSON::PP -0777 -ne '\$d = decode_json(\$_)->{description} // ""; (\$b, \$a, \$u) = @ENV{qw(B A U)}; \$d =~ s/^\\*\\*Build\\*\\*[ \\t].*\$/**Build** \$b/m or \$d = "**Build** \$b\\n\$d"; \$d =~ s/^(\\*\\*Alpine\\*\\*[ \\t]+)[0-9][0-9.]*/\$1\$a/m; \$d =~ s/^\\*\\*Upgraded\\*\\*[^\\n]*\\n?//mg; \$d =~ s/^(\\*\\*Installed\\*\\*[^\\n]*)\$/\$1\\n**Upgraded** \$u/m or \$d =~ s/^(\\*\\*Build\\*\\*[^\\n]*)\$/\$1\\n**Upgraded** \$u/m; print \$d' > "\$F" && [ -s "\$F" ] && qm set "\$VMID" --description "\$(cat "\$F")" && echo "VM \$VMID notes: Build \$B, Alpine \$A, Upgraded \$U" || echo "VM \$VMID notes not changed"; rm -f "\$F"
CMD
echo ""
echo "It reads the notes first and writes nothing if it cannot; every other line is kept."
