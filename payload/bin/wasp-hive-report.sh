#!/bin/sh
# =============================================================================
# wasp-hive-report.sh — report this VM's state to a WASP Hive
# =============================================================================
#   wasp-hive-report.sh enroll <https://hive-host> <node-name> <token> <pin>
#                        the line `hive-admin enroll` prints, pasted here
#   wasp-hive-report.sh send          collect and push (cron, every 15 minutes)
#   wasp-hive-report.sh live          only the attacks and blocks since the last
#                        time, for the Hive's map (cron, every 2 minutes)
#   wasp-hive-report.sh history [days]   send the attacks CrowdSec still has, once
#                        (it forgets after some days; the Hive keeps a year)
#   wasp-hive-report.sh show          print the report, send nothing
#   wasp-hive-report.sh status        where it reports, and when it last did
#   wasp-hive-report.sh leave         stop reporting and forget the Hive
#
# PUSH, NOT PULL. The Hive never logs in to this VM and holds nothing that
# could. This VM holds one token that can do one thing: replace this VM's own
# row on the Hive, and fetch themes and plugins the Hive offers
# (wasp-library.sh, which trusts your signature and not the Hive). A Hive that is broken into can be made to show wrong
# numbers; it cannot be used to reach, change or read anything on the fleet.
# That is the line docs/FLEET.md draws -- "monitor with tools that observe,
# not tools that control" -- and it is why nothing here accepts a command.
#
# PINNED, NOT TRUSTED. The Hive uses its own self-signed certificate. The
# public key's hash is pinned at enrollment (curl --pinnedpubkey), so a
# machine-in-the-middle on the VLAN cannot read the report or the token, and
# no certificate authority is involved at all.
#
# CHEAP. Nothing here runs a scan. It reads what the scheduled jobs already
# recorded -- the daily vulnerability report, the last malware scan, the
# integrity check, backup markers -- so a report every 15 minutes costs a few
# file reads and three podman execs.
# =============================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
# Every path can be overridden from the environment, for test/test-hive-report.sh.
ETC=${WASP_ETC:-/etc/wp-install}
BIN=${WASP_BIN:-/usr/local/bin}
[ -r "$ETC/vars.sh" ] && . "$ETC/vars.sh"

CONF=$ETC/hive.conf                     # url, node, pin (not secret)
TOKEN_FILE=$ETC/hive.token              # 0600: the one secret
STATE=${HIVE_STATE:-/var/lib/wasp-hive}
VULN_REPORT=${VULN_REPORT:-/var/cache/wp-vulns/last-report.txt}
VULN_STATE=${VULN_STATE:-/var/cache/wp-vulns/.last-scan}
VERIFY_STATE=${VERIFY_STATE:-/var/cache/wp-vulns/.last-verify}
MALWARE=${MALWARE_STATE:-/var/lib/wp-malware-scan}
LEDGER=${EGRESS_LEDGER:-/opt/squid/config/.temporary}
BACKUP_DIR=${BACKUP_DIR:-/root/wp-db-backups}
SMTP_INI=${SMTP_INI:-/home/wpuser/wp/secrets/smtp.ini}
HIVE_EGRESS=${HIVE_EGRESS:-$ETC/hive-egress}
APPSEC_STATE=${APPSEC_STATE:-/var/lib/wasp-appsec}
APPSEC_INI=${APPSEC_INI:-/home/wpuser/wp/secrets/appsec.ini}
LINKS_STATE=${WASP_LINKS_STATE:-/var/lib/wasp-links}
SEO_STATE=${WASP_SEO_STATE:-/var/lib/wasp-seo}
HOST_STATE=${WASP_HOST_STATE:-/var/lib/wasp-host-scan}
OUTSIDE_STATE=${WASP_OUTSIDE_STATE:-/var/lib/wasp-outside}

_ok()  { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad() { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_note(){ printf '     %s\n' "$1"; }

# Parsed, never sourced: three keys, assigned by case.
_load_conf() {
  HIVE_URL=""; HIVE_NODE=""; HIVE_PIN=""; HIVE_CENTRAL=0
  [ -r "$CONF" ] || return 1
  while IFS= read -r _l || [ -n "$_l" ]; do
    case "$_l" in
      url=*)  HIVE_URL=${_l#url=} ;;
      node=*) HIVE_NODE=${_l#node=} ;;
      pin=*)  HIVE_PIN=${_l#pin=} ;;
      central=1) HIVE_CENTRAL=1 ;;
    esac
  done < "$CONF"
  [ -n "$HIVE_URL" ] && [ -n "$HIVE_NODE" ] && [ -n "$HIVE_PIN" ]
}

_epoch_of() { [ -e "$1" ] && stat -c %Y "$1" 2>/dev/null || echo 0; }
_num() { case "$1" in ''|*[!0-9]*) echo 0 ;; *) echo "$1" ;; esac; }

# ── Attacks and blocks (10.80) ───────────────────────────────────────────────
# From the CrowdSec this VM reports to. A central one (crowdsec-topology:
# upstream) answers with every site's. Since 10.81 a VM sends only those on its own
# site: one client's VM has no business passing on another client's visitors.
# One VM of yours, not a client's, can be told to send them all, for what no site
# reports itself (wasp-hive-report.sh central on).
# Community blocklists are not attacks on you. The Hive cleans the text.
_ATTACKS='[ .[]? | select((.source.scope // "") | ascii_downcase | . == "ip" or . == "range")
  | { at: ((.created_at // "") | sub("\\.[0-9]+"; "") | sub("[+]00:00$"; "Z") | try fromdateiso8601 catch 0),
      ip: (.source.value // .source.ip // ""), cn: (.source.cn // ""), lat: (.source.latitude // 0), lon: (.source.longitude // 0),
      net: (.source.as_name // ""), what: (.scenario // ""), hits: (.events_count // 0),
      site: ([ .events[]?.meta[]? | select(.key == "target_fqdn") | .value ] | first // ""),
      blocked: ([ .decisions[]? | select(.origin != "CAPI" and .origin != "lists") ] | length > 0) } ]
  | if $d == "" then . else map(select(.site | ascii_downcase | sub("^www\\."; "") | . == $d or endswith("." + $d))) end'
_BLOCKS='[ .[]? | .source as $s | .decisions[]? | select(.origin != "CAPI" and .origin != "lists")
  | { ip: (.value // ""), kind: (.type // ""), why: (.scenario // ""), origin: (.origin // ""), left: (.duration // ""),
      cn: ($s.cn // ""), net: ($s.as_name // "") } ] | .[:1500]'
# Nothing to filter by: "" = all. Otherwise this site's domain.
_scope() {
  { grep -q '^enforcement=upstream' "$ETC/crowdsec-topology" 2>/dev/null && [ "${HIVE_CENTRAL:-0}" != 1 ]; } || return 0
  _sd=$(printf '%s' "${WP_DOMAIN:-$(sed -n 's/^WP_DOMAIN=//p' "$ETC/vars.sh" 2>/dev/null | head -1 | tr -d "\"'")}" | tr 'A-Z' 'a-z'); _sd=${_sd#www.}
  printf '%s' "${_sd:-this-vm-has-no-domain}"
}
_alerts()    { podman exec crowdsec cscli alerts list --since "$1" --limit 0 -o json 2>/dev/null; }
_decisions() { podman exec crowdsec cscli decisions list --limit 0 -o json 2>/dev/null; }
# The flaws wasp-host-scan.sh found in Alpine and in the running images, from
# its report: "CRITICAL CVE-…  package version -> fix", under a line per part.
# From 10.82 the scan writes them out itself, with the reason for each one that
# cannot be used here ("na"). The report's own text is read when that is missing.
_host_findings() {
  if [ -s "$HOST_STATE/findings.json" ] && [ ! "$HOST_STATE/report" -nt "$HOST_STATE/findings.json" ] \
     && jq -ce 'if type == "array" then sort_by((.na // "" | length > 0), .severity != "CRITICAL")[:300] else error("") end' "$HOST_STATE/findings.json" 2>/dev/null; then return; fi
  awk '/^  \[/ { w = $0; sub(/^  \[[^]]*\] +/, "", w); sub(/:.*/, "", w); next }
       /^ +(CRITICAL|HIGH) [A-Z]+-/ { s = $1; c = $2; l = $0; sub(/^ +[A-Z]+ [^ ]+ +/, "", l); f = l; sub(/.* -> /, "", f); sub(/ -> .*/, "", l)
         print w "\t" s "\t" c "\t" l "\t" f }' "$HOST_STATE/report" 2>/dev/null | head -200 \
    | jq -R -s 'split("\n") | map(select(length > 0) | split("\t") | {where: .[0], severity: .[1], cve: .[2], component: .[3], fix: .[4]})' 2>/dev/null
}

# ── Collect ──────────────────────────────────────────────────────────────────
collect() {
  command -v jq >/dev/null 2>&1 || { echo "jq is required: apk add jq" >&2; return 1; }
  _now=$(date +%s)

  # Health: the one line validate-wordpress.sh already exists to produce.
  if [ -x "$BIN/validate-wordpress.sh" ]; then
    _hrc=0; _hl=$("$BIN/validate-wordpress.sh" --check 2>/dev/null) || _hrc=$?
    _hl=$(printf '%s\n' "$_hl" | head -1)
  else
    _hl="validate-wordpress.sh missing"; _hrc=2
  fi
  _disk=$(df -P / 2>/dev/null | awk 'NR==2 {gsub("%","",$5); print $5}')
  _up=$(cut -d. -f1 /proc/uptime 2>/dev/null)

  # Versions.
  _wpv=$(podman exec wordpress php -r 'include "/var/www/html/wp-includes/version.php"; echo $wp_version;' 2>/dev/null | tr -cd '0-9A-Za-z.-')
  _phpv=$(podman exec wordpress php -r 'echo PHP_VERSION;' 2>/dev/null | tr -cd '0-9.')
  _dbv=$(podman exec mariadb mariadb --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)

  # Vulnerabilities: the daily scan's own report, parsed. Not re-run.
  _vat=0; _vres=unknown; _vsrc=""
  if [ -r "$VULN_STATE" ]; then
    _vat=$(_num "$(sed -n 's/^at=//p' "$VULN_STATE")")
    _vres=$(sed -n 's/^result=//p' "$VULN_STATE"); _vres=${_vres:-unknown}
  fi
  _vfind="[]"
  if [ -r "$VULN_REPORT" ]; then
    _vsrc=$(sed -n 's/^  Sources: //p' "$VULN_REPORT" | head -1)
    _vfind=$(awk '
      /^  \[(CRITICAL|HIGH|MEDIUM|LOW)\] / {
        if (sev != "") print sev "\t" comp "\t" title "\t" cve "\t" ex "\t" fix
        sev=substr($1, 2, length($1) - 2); comp=$0; sub(/^  \[[A-Z]+\] /, "", comp)
        ex = sub(/ +ACTIVELY EXPLOITED$/, "", comp) ? "true" : "false"
        title=""; cve=""; fix=""; n=0; next }
      sev != "" && n < 4 { n++; line=$0; sub(/^ +/, "", line)
        if (n == 1) title=line
        else if (line ~ /^CVE-/) { split(line, a, " "); cve=a[1] }
        else if (line ~ /^fix: /) fix=substr(line, 6) }
      END { if (sev != "") print sev "\t" comp "\t" title "\t" cve "\t" ex "\t" fix }' "$VULN_REPORT" \
      | head -100 \
      | jq -R -s 'split("\n") | map(select(length > 0) | split("\t")
                  | {severity: .[0], component: .[1], title: .[2], cve: .[3], exploited: (.[4] == "true"), fix: (.[5] // "")})')
  fi

  # Malware: the last live-site scan.
  _mat=0; _mfind="[]"
  if [ -r "$MALWARE/last-scan-time" ]; then
    _mat=$(date -u -d "$(sed 's/T/ /; s/Z$//' "$MALWARE/last-scan-time")" +%s 2>/dev/null || echo 0)
  fi
  [ -r "$MALWARE/last-scan.tsv" ] && _mfind=$(grep -E '^(CRITICAL|HIGH|SUSPICIOUS)' "$MALWARE/last-scan.tsv" \
      | head -50 | jq -R -s 'split("\n") | map(select(length > 0) | split("\t")
                  | {severity: .[0], finding: .[1], detail: (.[2] // "")})')

  # Integrity: installed tooling vs the signed manifest (fast: cmp only),
  # and the last plugin/core checksum verification.
  _ir=unknown
  if [ -x "$BIN/wasp-verify-integrity.sh" ]; then
    _irc=0; _io=$("$BIN/wasp-verify-integrity.sh" 2>&1) || _irc=$?
    if printf '%s' "$_io" | grep -q 'No manifest on this VM'; then _ir=unsigned
    elif [ "$_irc" -eq 0 ]; then _ir=pass
    elif [ "$_irc" -eq 2 ]; then _ir=unknown
    else _ir=fail; fi
    _imod=$(printf '%s\n' "$_io" | grep -c 'MODIFIED since install') || _imod=0
  fi
  _pvat=0; _pvres=unknown; _pvmod=0
  if [ -r "$VERIFY_STATE" ]; then
    _pvat=$(_num "$(sed -n 's/^at=//p' "$VERIFY_STATE")")
    _pvres=$(sed -n 's/^result=//p' "$VERIFY_STATE"); _pvres=${_pvres:-unknown}
    _pvmod=$(_num "$(sed -n 's/^modified=//p' "$VERIFY_STATE")")
  fi

  # CrowdSec.
  _csmode=local
  grep -q '^enforcement=upstream' "$ETC/crowdsec-topology" 2>/dev/null && _csmode=upstream
  _csup=false; podman exec crowdsec cscli lapi status >/dev/null 2>&1 && _csup=true
  _csblk=$(_decisions | jq -c "$_BLOCKS" 2>/dev/null); _csblk=${_csblk:-[]}
  _csdec=$(printf '%s' "$_csblk" | jq length 2>/dev/null)
  # 10.80: all of them (cscli stops at 50 unless told), and with a central
  # CrowdSec only those on this site: the rest are other sites' alerts.
  # An answer that did not come, or was cut, is said to be that: no attacks and
  # "could not ask" look the same otherwise (10.81).
  _csst=ok; _csal=$(_alerts 24h) || _csst=failed
  _csatt=$(printf '%s' "$_csal" | jq -c --arg d "$(_scope)" "$_ATTACKS" 2>/dev/null) || _csst=failed
  _csatt=${_csatt:-[]}
  [ "$(printf '%s' "$_csatt" | jq length)" -le 1000 ] || { _csst=cut; _csatt=$(printf '%s' "$_csatt" | jq -c 'sort_by(-.at) | .[:1000]'); }
  _csdom=$(printf '%s' "${WP_DOMAIN:-}" | tr 'A-Z' 'a-z'); _csdom=${_csdom#www.}
  [ "$_csmode" = upstream ] && _csal=$(printf '%s' "$_csal" | jq -c --arg d "$_csdom" '[ .[]? | select([ .events[]?.meta[]? | select(.key == "target_fqdn") | .value | ascii_downcase | sub("^www\\."; "") ] | index($d) != null) ]' 2>/dev/null)
  _csaln=$(printf '%s' "$_csal" | jq 'if type=="array" then length else 0 end' 2>/dev/null)
  _cstop=$(printf '%s' "$_csal" | jq -c 'if type=="array" then (map(.scenario // "unknown") | group_by(.) | map({scenario: .[0], count: length}) | sort_by(-.count) | .[:5]) else [] end' 2>/dev/null)
  _csb=n/a
  if [ "$_csmode" = local ]; then
    rc-service cs-firewall-bouncer status >/dev/null 2>&1 && _csb=active || _csb=stopped
  fi
  # AppSec (wasp-appsec.sh): on or off, listening, memory, watchdog restarts,
  # and how many alerts in 24 h came from in-band rules (virtual patches,
  # generic rules) -- requests refused before WordPress ran.
  _ase=false; grep -q '^enabled = 1' "$APPSEC_INI" 2>/dev/null && _ase=true
  _asl=false
  if [ "$_ase" = true ]; then
    _asc=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' --max-time 3 http://127.0.0.1:7422/ 2>/dev/null)
    case "$_asc" in ''|000) : ;; *) _asl=true ;; esac
  fi
  _asf=passthrough; grep -q '^failure_action = ban' "$APPSEC_INI" 2>/dev/null && _asf=ban
  _asm=$(_num "$(awk '{print $2}' "$APPSEC_STATE/last-mem" 2>/dev/null)")
  _asr=$(awk -v s="$(( $(date +%s) - 86400 ))" '$1 >= s' "$APPSEC_STATE/restarts" 2>/dev/null | grep -c .) || _asr=0
  _asb=$(printf '%s' "$_csal" | jq '[.[]? | select((.scenario // "") | test("vpatch|appsec|generic"))] | length' 2>/dev/null)

  # Backups.
  _bl=$(ls -1t "$BACKUP_DIR"/*.gz 2>/dev/null | head -1)
  _blat=0; [ -n "$_bl" ] && _blat=$(_epoch_of "$_bl")
  _boat=$(_num "$(cat "$ETC/offsite-last-ok" 2>/dev/null)")
  _boerr=false; [ -e "$ETC/offsite-last-error" ] && _boerr=true
  _bocfg=false; [ -r "$ETC/offsite.conf" ] && _bocfg=true
  _bohv=false; [ -r "$ETC/offsite-hypervisor" ] && _bohv=true
  # 10.33: backed up by Proxmox and seen here. A copy recorded as kept off the
  # Proxmox host counts as the off-VM backup, dated by the last backup seen.
  _bovia=""
  if [ "$_bohv" = true ] && [ "$_bocfg" = false ] \
     && [ "$(sed -n 's/^kind=//p' "$ETC/offsite-hypervisor" 2>/dev/null | tail -1)" = proxmox ]; then
    _bovia=proxmox
    if [ "$(sed -n 's/^offsite=//p' "$ETC/offsite-hypervisor" 2>/dev/null | tail -1)" = yes ]; then
      _bocfg=true
      _boat=$(_num "$(sed -n 's/^thaw=//p' "${WASP_HV_SEEN:-/var/lib/wasp-backup/hypervisor-seen}" 2>/dev/null | tail -1)")
    fi
  fi

  # Egress open temporarily.
  _tmp="[]"
  [ -r "$LEDGER" ] && _tmp=$(awk 'NF>=3 {print $1 "\t" $2 "\t" $3}' "$LEDGER" \
      | jq -R -s 'split("\n") | map(select(length > 0) | split("\t")
                  | {until: (.[0] | tonumber), tag: .[1], domain: .[2]})')

  # 10.34: links to other sites (wp-links.sh destinations, daily). The list
  # itself goes only when it is newer than the one last delivered -- once a
  # day -- and the Hive keeps it per VM; every report carries the summary.
  _lat=$(_epoch_of "$LINKS_STATE/inventory.json")
  _lsent=$(_num "$(cat "$STATE/links-sent" 2>/dev/null)")
  _ldom=null
  if [ "$_lat" -gt "$_lsent" ] && jq -e '(.domains | type) == "array"' "$LINKS_STATE/inventory.json" >/dev/null 2>&1; then
    _ldom=$(jq -c '[.domains[:500][] | {domain, url, text, where, linked_by, count}]' "$LINKS_STATE/inventory.json" 2>/dev/null) || _ldom=null
    [ -n "$_ldom" ] || _ldom=null
  fi
  _lcnt=$(_num "$(jq '.domains | length' "$LINKS_STATE/inventory.json" 2>/dev/null)")
  _lflag=$(grep -c . "$LINKS_STATE/flagged" 2>/dev/null) || _lflag=0
  _lfilt=$(jq -r '.filter.family // "unknown"' "$LINKS_STATE/destinations.json" 2>/dev/null) || _lfilt=unknown
  [ -n "$_lfilt" ] || _lfilt=unknown

  # 10.39: search engines (wasp-seo.sh check, daily). Above all, a site left
  # with "discourage search engines" on, which hides it from Google.
  _sk() { sed -n "s/^$1=//p" "$SEO_STATE/last-check" 2>/dev/null | head -1; }
  _sat=$(_num "$(_sk at)")
  _sidx=$(_sk indexing); case "$_sidx" in public|discouraged) : ;; *) _sidx=unknown ;; esac
  _splug=$(_sk plugin | tr -cd 'A-Za-z0-9 ._-' | cut -c1-40); [ -n "$_splug" ] || _splug=unknown
  _sbiz=$(_sk business); case "$_sbiz" in set|unset) : ;; *) _sbiz=unknown ;; esac

  # Controls: what is switched on, read from the install record.
  _smtp=false; [ -r "$SMTP_INI" ] && grep -q '^host = .' "$SMTP_INI" && _smtp=true
  _hb=false; [ -r "$ETC/heartbeat.conf" ] && _hb=true
  # Verified is what the check just proved, not the absence of a mark (10.77).
  case "$_ir" in pass) _sig=verified ;; unknown) _sig=unknown ;; *) _sig=unverified ;; esac
  [ -e "$ETC/UNVERIFIED" ] && _sig=unverified
  _wf=false; grep -q '^WORDFENCE_API_KEY=.' "$ETC/vuln-sources.conf" 2>/dev/null && _wf=true

  # 10.80: what is under the site (wasp-host-scan.sh, daily).
  _hk() { sed -n "s/^$1=//p" "$HOST_STATE/last" 2>/dev/null | head -1; }
  _hfind=$(_host_findings); _hfind=${_hfind:-[]}
  _ht=$(mktemp -d) || return 1; chmod 700 "$_ht"
  # In files: a thousand attacks are more than one argument may hold.
  printf '%s' "$_csatt" > "$_ht/a"; printf '%s' "$_csblk" > "$_ht/b"; printf '%s' "$_hfind" > "$_ht/h"

  # 10.86: the site as an outside checker sees it (wasp-outside.sh, daily).
  jq -c '{at, host, zone, items: [.items[] | {group, id, state, what, do}]}' "$OUTSIDE_STATE/last.json" > "$_ht/o" 2>/dev/null || echo '{"at":0,"items":[]}' > "$_ht/o"

  jq -n --slurpfile fout "$_ht/o" --slurpfile fatt "$_ht/a" --slurpfile fblk "$_ht/b" --slurpfile fhost "$_ht/h" \
    --argjson hat "$(_num "$(_hk at)")" --arg hres "$(_hk result)" \
    --arg node "$HIVE_NODE" --argjson now "$_now" --arg release "${WASP_RELEASE:-unknown}" \
    --arg hostname "$(hostname)" --arg domain "${WP_DOMAIN:-}" \
    --arg hl "$_hl" --argjson hrc "$(_num "$_hrc")" --argjson disk "$(_num "$_disk")" --argjson up "$(_num "$_up")" \
    --arg wpv "$_wpv" --arg phpv "$_phpv" --arg dbv "$_dbv" \
    --argjson vat "$_vat" --arg vres "$_vres" --arg vsrc "$_vsrc" --argjson vfind "${_vfind:-[]}" \
    --argjson mat "$_mat" --argjson mfind "${_mfind:-[]}" \
    --arg ir "$_ir" --argjson imod "$(_num "${_imod:-0}")" \
    --argjson pvat "$_pvat" --arg pvres "$_pvres" --argjson pvmod "$_pvmod" \
    --arg csst "$_csst" --arg csmode "$_csmode" --argjson csup "$_csup" --argjson csdec "$(_num "$_csdec")" \
    --argjson csaln "$(_num "$_csaln")" --argjson cstop "${_cstop:-[]}" --arg csb "$_csb" \
    --argjson ase "$_ase" --argjson asl "$_asl" --arg asf "$_asf" --argjson asm "$_asm" \
    --argjson asr "$(_num "$_asr")" --argjson asb "$(_num "$_asb")" \
    --argjson blat "$_blat" --argjson boat "$_boat" --argjson boerr "$_boerr" --argjson bocfg "$_bocfg" --argjson bohv "$_bohv" --arg bovia "$_bovia" \
    --argjson tmp "${_tmp:-[]}" \
    --argjson lat "$_lat" --argjson lcnt "$_lcnt" --argjson lflag "$(_num "$_lflag")" --arg lfilt "$_lfilt" --argjson ldom "$_ldom" \
    --argjson sat "$_sat" --arg sidx "$_sidx" --arg splug "$_splug" --arg sbiz "$_sbiz" \
    --argjson spages "$(_num "$(_sk pages)")" --argjson smiss "$(_num "$(_sk missing_desc)")" \
    --argjson sdup "$(_num "$(_sk dup_titles)")" --argjson snoi "$(_num "$(_sk noindex)")" \
    --argjson sold "$(_num "$(_sk old_redirects)")" --argjson sred "$(_num "$(_sk redirects)")" \
    --arg mfa "${MFA_ENFORCE:-0}" --arg mfag "${MFA_GRACE_DAYS:-7}" \
    --arg eproxy "${EGRESS_PROXY:-0}" --arg erestrict "${RESTRICT_EGRESS:-0}" \
    --arg profile production --arg geoip "${GEOIP_ENABLED:-0}" \
    --arg slug "$( [ -n "${WP_ADMIN_SLUG:-}" ] && echo 1 || echo 0)" \
    --arg admincidr "$( [ -n "${ADMIN_CIDR:-}${ALLOWED_ADMIN_IP:-}" ] && echo 1 || echo 0)" \
    --arg clamav "${INSTALL_CLAMAV:-0}" --arg wpvuln "${WPVULNERABILITY:-1}" \
    --argjson wf "$_wf" --argjson smtp "$_smtp" --argjson hb "$_hb" --arg sig "$_sig" \
    '{
      schema: 1, node: $node, sent_at: $now, wasp_release: $release,
      hostname: $hostname, domain: $domain,
      health:   {check_rc: $hrc, check: $hl, disk_used_pct: $disk, uptime_s: $up},
      versions: {wordpress: $wpv, php: $phpv, mariadb: $dbv},
      vulns:    {at: $vat, result: $vres, sources: $vsrc, findings: $vfind},
      malware:  {at: $mat, findings: $mfind},
      host:     {at: $hat, result: $hres, findings: $fhost[0]},
      outside:  $fout[0],
      attacks:  $fatt[0], blocks: $fblk[0],
      integrity:{tooling: $ir, tooling_modified: $imod,
                 checksums_at: $pvat, checksums: $pvres, checksums_modified: $pvmod},
      crowdsec: {attacks_state: $csst, mode: $csmode, lapi_ok: $csup, decisions: $csdec, alerts_24h: $csaln,
                 top_scenarios: $cstop, bouncer: $csb,
                 appsec: {enabled: $ase, listening: $asl, failure_action: $asf, mem_mb: $asm,
                          watchdog_restarts_24h: $asr, blocked_24h: $asb}},
      backups:  {local_at: $blat, offsite_at: $boat, offsite_error: $boerr, offsite_configured: $bocfg, offsite_hypervisor: $bohv, offsite_via: $bovia},
      egress:   {temporary: $tmp},
      links:    ({at: $lat, count: $lcnt, flagged_local: $lflag, filter: $lfilt}
                 + (if $ldom == null then {} else {domains: $ldom} end)),
      seo:      {at: $sat, indexing: $sidx, plugin: $splug, business: $sbiz, pages: $spages,
                 missing_desc: $smiss, dup_titles: $sdup, noindex: $snoi,
                 old_redirects: $sold, redirects: $sred},
      controls: {mfa_enforce: ($mfa == "1"), mfa_grace_days: ($mfag | tonumber? // 7),
                 egress_proxy: ($eproxy == "1"), restrict_egress: ($erestrict == "1"),
                 deployment_profile: $profile, geoip: ($geoip == "1"), login_slug: ($slug == "1"),
                 admin_ip_restricted: ($admincidr == "1"), clamav: ($clamav == "1"),
                 wpvulnerability: ($wpvuln != "0"), wordfence_feed: $wf,
                 smtp_alerts: $smtp, heartbeat: $hb, release_signature: $sig}
    }'
  _jrc=$?; rm -rf "$_ht"; return $_jrc
}

# ── Push ─────────────────────────────────────────────────────────────────────
push() { # [live|history]   history: the body is ready
  _load_conf || { echo "Not enrolled. Run: wasp-hive-report.sh enroll …" >&2; return 1; }
  [ -r "$TOKEN_FILE" ] || { echo "Token missing: ${TOKEN_FILE}" >&2; return 1; }
  mkdir -p "$STATE"; chmod 700 "$STATE"
  _body="$STATE/report.json"
  _path=report
  if [ "${1:-}" = live ]; then
    # Overlapping on purpose: a missed run loses nothing, and the Hive keeps
    # each alert once.
    _path=live; _body="$STATE/live.json"
    { _alerts 15m | jq -c --arg d "$(_scope)" "$_ATTACKS | .[:1000]" 2>/dev/null || echo '[]'; } > "$STATE/live.a"
    { _decisions | jq -c "$_BLOCKS" 2>/dev/null || echo null; } > "$STATE/live.b"
    jq -n --slurpfile a "$STATE/live.a" --slurpfile b "$STATE/live.b" '{attacks: ($a[0] // [])} + (if $b[0] == null then {} else {blocks: $b[0]} end)' > "$_body" || return 1
  elif [ "${1:-}" = history ]; then _path=live; _body="$STATE/history.json"
  else
    collect > "$_body" || return 1
  fi
  # The token goes in a header FILE: never on a command line, where `ps`
  # would show it to every local account.
  _hdr="$STATE/auth${1:+.$1}.hdr"
  ( umask 077; printf 'Authorization: Bearer %s\nX-Hive-Node: %s\n' "$(cat "$TOKEN_FILE")" "$HIVE_NODE" > "$_hdr" )
  # The address recorded by `wasp-egress hive set` is the one the firewall
  # allows, so connect to exactly that address (the name still goes in SNI
  # and Host). Never through a proxy: this is a direct, pinned connection.
  _res=""
  _hh="${HIVE_URL#https://}"; _hh="${_hh%%/*}"
  case "$_hh" in *:*) _hp="${_hh##*:}"; _hh="${_hh%:*}" ;; *) _hp=443 ;; esac
  if [ -r "$HIVE_EGRESS" ] && [ "$(sed -n 's/^host=//p' "$HIVE_EGRESS")" = "$_hh" ]; then
    _hi=$(sed -n 's/^ip=//p' "$HIVE_EGRESS")
    [ -n "$_hi" ] && [ "$_hi" != "$_hh" ] && _res="${_hh}:${_hp}:${_hi}"
  fi
  _code=$(curl -sS --max-time 30 -k --noproxy '*' ${_res:+--resolve "$_res"} --pinnedpubkey "sha256//${HIVE_PIN}" \
            -H @"$_hdr" -H 'Content-Type: application/json' \
            --data-binary @"$_body" -o "$STATE/last-response${1:+.$1}" -w '%{http_code}' \
            "${HIVE_URL%/}/api/v1/${_path}" 2>"$STATE/last-error") || true
  rm -f "$_hdr"
  # The quarter-hourly report says what is wrong; the map stays quiet about it.
  [ "$_path" = report ] || { case "$_code" in 200) return 0 ;; *) return 1 ;; esac; }
  case "$_code" in
    200|204)
      date +%s > "$STATE/last-ok"; rm -f "$STATE/last-fail"
      _links_answer
      return 0 ;;
    *)
      { printf 'at=%s\ncode=%s\n' "$(date +%s)" "${_code:-none}"; head -3 "$STATE/last-error"; } > "$STATE/last-fail"
      # A pin mismatch is the one failure that must never be "fixed" quietly:
      # it is either a re-keyed Hive or someone in the middle.
      if grep -qi 'pinned' "$STATE/last-error" 2>/dev/null; then
        logger -t wasp-hive "Hive certificate does NOT match the pinned key — report withheld. Re-enroll only if the Hive was re-keyed." 2>/dev/null || true
        _ev hive.pin_mismatch high "Hive certificate does NOT match the pinned key; report withheld" url="$HIVE_URL"
      else
        logger -t wasp-hive "report to ${HIVE_URL} failed (HTTP ${_code:-none})" 2>/dev/null || true
        _ev hive.report_failed low "Report to the WASP Hive failed (HTTP ${_code:-none})" url="$HIVE_URL" code="${_code:-none}"
      fi
      return 1 ;;
  esac
}

# 10.34: what the Hive found about this VM's links comes back in its answer.
# Kept for `wp-links.sh destinations`, which shows and acts on it. A list the
# report carried is marked delivered; a Hive that has no list (a new or rebuilt
# Hive) gets it again with the next report.
_links_answer() {
  _la=$(jq -r '.links.at // empty' "$STATE/report.json" 2>/dev/null)
  if jq -e '.links.domains' "$STATE/report.json" >/dev/null 2>&1 && [ -n "$_la" ]; then
    printf '%s\n' "$_la" > "$STATE/links-sent"
  fi
  jq -e '(.links | type) == "object"' "$STATE/last-response" >/dev/null 2>&1 || return 0
  if [ "$(jq -r '.links.inventory_at // 0' "$STATE/last-response")" = 0 ]; then
    rm -f "$STATE/links-sent"
  fi
  ( umask 077; mkdir -p "$LINKS_STATE" \
      && jq --argjson now "$(date +%s)" '.links + {at: $now}' "$STATE/last-response" > "$LINKS_STATE/hive-verdicts.json.new" \
      && mv "$LINKS_STATE/hive-verdicts.json.new" "$LINKS_STATE/hive-verdicts.json" ) 2>/dev/null
  return 0
}

# 10.31: structured events for a SIEM (docs/SIEM.md).
_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wasp-hive-report "$_e" "$@" >/dev/null 2>&1; return 0; }

case "${1:-status}" in
  enroll)
    _u="${2:-}"; _n="${3:-}"; _t="${4:-}"; _p="${5:-}"
    case "$_u" in https://*) : ;; *) echo "Usage: wasp-hive-report.sh enroll <https://hive-host> <node> <token> <pin>" >&2; exit 1 ;; esac
    case "$_n" in ''|*[!A-Za-z0-9._-]*) echo "Node name: letters, digits, . _ - only" >&2; exit 1 ;; esac
    case "$_t" in ''|*[!A-Za-z0-9_-]*) echo "That token does not look like one hive-admin prints." >&2; exit 1 ;; esac
    case "$_p" in ''|*[!A-Za-z0-9+/=]*) echo "That pin does not look like one hive-admin prints." >&2; exit 1 ;; esac
    mkdir -p "$ETC"
    { printf 'url=%s\nnode=%s\npin=%s\n' "$_u" "$_n" "$_p"; } > "$CONF"; chmod 644 "$CONF"
    ( umask 077; printf '%s\n' "$_t" > "$TOKEN_FILE" ); chmod 600 "$TOKEN_FILE"
    if push; then
      _ok "Enrolled as ${_n}. First report delivered to ${_u}."
      _note "It reports every 15 minutes from cron. Nothing on the Hive can reach this VM."
    else
      _bad "Enrolled, but the first report was not accepted:"
      sed 's/^/       /' "$STATE/last-fail" 2>/dev/null
      _note "Is ${_u} reachable from here on 443?  curl -k ${_u}/api/v1/ping"
      exit 1
    fi ;;
  send)
    [ ! -e /etc/wp-install/staging ] || exit 0
    push >/dev/null 2>&1 || exit 1 ;;
  live)
    [ ! -e /etc/wp-install/staging ] || exit 0
    push live >/dev/null 2>&1 || exit 1 ;;
  history)
    _load_conf || { echo "Not enrolled. Run: wasp-hive-report.sh enroll …" >&2; exit 1; }
    _hd="${2:-90}"; case "$_hd" in ''|*[!0-9]*|????*) echo "Usage: wasp-hive-report.sh history [days, up to 365]" >&2; exit 1 ;; esac
    mkdir -p "$STATE"; chmod 700 "$STATE"; _hf="$STATE/history.all"; ( umask 077; : > "$_hf" )
    if ! _alerts "$(( _hd * 24 ))h" | jq -c --arg d "$(_scope)" "$_ATTACKS" > "$_hf" 2>/dev/null || [ ! -s "$_hf" ]; then
      _bad "CrowdSec could not be asked:  doas podman exec crowdsec cscli alerts list"; rm -f "$_hf"; exit 1; fi
    _ht=$(jq length "$_hf"); _hi=0
    while [ "$_hi" -lt "$_ht" ]; do
      jq -c --argjson i "$_hi" '{attacks: .[$i:$i + 500]}' "$_hf" > "$STATE/history.json"
      push history || { _bad "The Hive did not take them (${_hi} of ${_ht} sent). Run it again: none is counted twice."; rm -f "$_hf" "$STATE/history.json"; exit 1; }
      _hi=$((_hi + 500))
    done
    if [ "$_ht" = 0 ]; then _ok "CrowdSec has no attack of the last ${_hd} days."
    else _ok "Sent ${_ht} attack(s). The oldest CrowdSec still had: $(date -u -d "@$(jq '[.[].at] | min' "$_hf")" '+%Y-%m-%d' 2>/dev/null)"; fi
    rm -f "$_hf" "$STATE/history.json" ;;
  show)
    _load_conf || HIVE_NODE="(not enrolled)"
    collect ;;
  status)
    echo ""
    echo "WASP Hive reporting"
    echo "━━━━━━━━━━━━━━━━━━━"
    if _load_conf; then
      printf '  Hive : %s\n  Node : %s\n  Pin  : sha256//%s\n' "$HIVE_URL" "$HIVE_NODE" "$HIVE_PIN"
      _lo=$(_num "$(cat "$STATE/last-ok" 2>/dev/null)")
      if [ "$_lo" -gt 0 ]; then
        printf '  Last delivered: %s minute(s) ago\n' "$(( ( $(date +%s) - _lo ) / 60 ))"
      else
        echo "  Last delivered: never"
      fi
      [ -r "$STATE/last-fail" ] && { echo "  Last failure:"; sed 's/^/    /' "$STATE/last-fail"; }
    else
      echo "  Not enrolled. On the Hive:  hive-admin enroll <node-name>"
      echo "  then paste the line it prints here."
    fi ;;
  central)
    _load_conf || { echo "Not enrolled. Run: wasp-hive-report.sh enroll …" >&2; exit 1; }
    case "${2:-}" in
      on|off)
        sed '/^central=/d' "$CONF" > "$CONF.new" || exit 1
        [ "$2" = off ] || echo central=1 >> "$CONF.new"
        chmod 644 "$CONF.new" && mv "$CONF.new" "$CONF" || exit 1
        if [ "$2" = on ]; then _ok "This VM sends the attacks on every site its CrowdSec knows of."; _note "For a VM of your own. Not for a client's."
        else _ok "This VM sends the attacks on its own site only."; fi ;;
      *) [ "$HIVE_CENTRAL" = 1 ] && echo "on: every site's attacks" || echo "off: this site's attacks only" ;;
    esac ;;
  leave)
    rm -f "$CONF" "$TOKEN_FILE" "$STATE/last-ok"
    _ok "This VM no longer reports. Revoke it on the Hive too: hive-admin revoke <node>" ;;
  *) sed -n '4,16p' "$0"; exit 1 ;;
esac
