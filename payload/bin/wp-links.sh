#!/bin/sh
# =============================================================================
# wp-links.sh — spam links in the content, and broken links on the site
# =============================================================================
#   wp-links.sh spam [--json] [--all-domains]   injected links, spam titles and
#                                               pages, what was announced to
#                                               search engines; names each page
#                                               and Elementor widget
#   wp-links.sh spam --notify                   the same, emailed when it finds
#                                               anything (weekly cron)
#   wp-links.sh broken [--max-pages N] [--delay S] [--url URL]
#                                               crawl the site the way a visitor
#                                               does; broken pages, images,
#                                               files, and certificate problems
##   wp-links.sh clean                           what could be cleaned, with IDs
#   wp-links.sh clean [--links DOMAIN,..] [--widgets ID,..] [--title POST=TEXT]
#                     [--trash POST,..] [--revisions] [--indexnow] [--apply [--yes]]
#                                               --links: every link to those spam domains,
#                                               whichever builder, theme setting, widget
#                                               or menu holds it
#                                               remove named spam: preview first,
#                                               then --apply (evidence saved and a
#                                               database backup taken first)
#   wp-links.sh destinations [--json] [--notify] where links to OTHER sites lead
#                                               now: a domain that lapsed and was
#                                               bought for gambling or adult
#                                               content, or no longer exists
#   wp-links.sh destinations --export           the list, for linkcheck.py on a
#                                               workstation
#   wp-links.sh destinations --flag DOMAIN      mark a domain to remove (one you
#                                               found yourself) | --unflag DOMAIN
#
# WHY
#
# A real import carried casino links into three live pages and a casino advert
# into a page title. Every file and signature scan passed: it is content, not
# code. And a link-checking service could not reach the site at all, because
# the site rightly refuses requests that carry no browser identity -- so the
# check ran from a workstation, by hand. Both are now one command on the VM.
#
# SPAM reads the database directly from inside the wordpress container
# (wasp-content-scan.php, stdin; read-only; no WordPress or plugin code runs).
#
# BROKEN crawls through the reverse proxy, as visitors do: the VM resolves its
# own domain to the proxy (split-horizon DNS) and connects on 443, which its
# firewall already allows. Only this site's pages are fetched. Links to OTHER
# sites are listed, not fetched: this VM's outbound traffic is limited by
# design, so it cannot tell a dead external link from a blocked one -- the
# command for checking them from a workstation is printed instead.
# One page a second by default, and never the login, admin or API paths: the
# proxy's own crawler detection should not ban this VM for checking its site.
#
# DESTINATIONS (10.34). One school site in four links somewhere it never meant
# to: a church, a club or a supplier let its domain lapse, and whoever bought it
# serves gambling or pornography at the old address. Nothing on the site
# changed, so no scan of the site sees it; the spam check judges a link by the
# domain's name, and "stmarys-church" is a fine name. This asks where each
# linked domain leads NOW, three ways:
#   - Cloudflare's family resolver (1.1.1.3) blocks adult and malware domains;
#     1.1.1.2 blocks malware only, which tells the two apart. Plain DNS on
#     port 53, which this VM may already send anywhere: nothing is opened.
#     Only trusted when its own test name (nudity.testcategory.com) comes back
#     blocked: a firewall that answers DNS itself would make every domain look
#     clean, so then the filter is reported as unavailable, never as clean.
#   - The public resolver says when a domain no longer resolves (lapsed, on
#     hold, deleted: whoever gets it next gets the link), trusted only when it
#     resolves a name that certainly exists. It also gives each domain's
#     nameservers (10.35): a parking or domain-sale service's, or a
#     registrar's "expired" service, means nobody's site is there. This is
#     what sees a domain a registrar sold before deleting it -- GoDaddy
#     auctions lapsed domains that way, and the registration date never
#     changes -- wherever the domain's DNS was hosted.
#   - The WASP Hive, if this VM reports to one with LINKCHECK=1, asks the
#     registry when each domain was last registered, opens its page and reads
#     what it is, and keeps what it first saw: a domain registered again after
#     the page linked to it has a new owner. The VM sends its list once a day
#     and gets the verdicts back with the next report. The page check is what
#     sees gambling: Cloudflare's filter does not class it.
# A finding names the page, the words linked and the fix; the fix removes the
# link wherever it is stored and keeps the words around it.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh

PAYLOAD="${WASP_PAYLOAD:-/etc/wp-install/payload}"
SCANNER="${WASP_CONTENT_SCANNER:-${PAYLOAD}/php-tools/wasp-content-scan.php}"
NOTIFY="${WASP_NOTIFY:-/usr/local/bin/wp-notify.sh}"
ALERTS_INI="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}/alerts.ini"
UA="Mozilla/5.0 (compatible; WASP-LinkCheck/1.0)"
CLEANER_DIR="${WASP_PHP_TOOLS:-${PAYLOAD}/php-tools}"
WP_PLUGINS="${WASP_WP_PLUGINS:-/usr/local/bin/wp-plugins.sh}"
DB_BACKUP="${WASP_DB_BACKUP:-/usr/local/bin/wp-db-backup.sh}"
EVIDENCE="${WASP_EVIDENCE_DIR:-/var/lib/wasp/evidence}"
LINKS_STATE="${WASP_LINKS_STATE:-/var/lib/wasp-links}"
DNS_FAMILY="${WASP_DNS_FAMILY:-1.1.1.3}"
DNS_SECURITY="${WASP_DNS_SECURITY:-1.1.1.2}"
DNS_PUBLIC="${WASP_DNS_PUBLIC:-1.1.1.1}"
DNS_CANARY="${WASP_DNS_CANARY:-nudity.testcategory.com}"
DNS_KNOWN="${WASP_DNS_KNOWN:-cloudflare.com}"
# Nameservers of parking and domain-sale services (GoDaddy's NameFind and
# Afternic among them), matched on the nameserver's own domain. Add more with
# WASP_PARKING_NS_EXTRA="one.example two.example".
PARKING_NS="sedoparking.com bodis.com parkingcrew.net above.com namefind.com dan.com afternic.com hugedomains.com parklogic.com domainmarket.com undeveloped.com uniregistrymarket.link parkingspa.com dnparking.com ${WASP_PARKING_NS_EXTRA:-}"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }

_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wp-links "$_e" "$@" >/dev/null 2>&1; return 0; }

# One DNS question to one server: ok | blocked (0.0.0.0 or ::) | nx | fail.
# BusyBox nslookup on the VM; bind's has the same answer lines. Only the lines
# after "Name:" are answers (the first Address: is the server's own).
_dns() { # server name
  if command -v timeout >/dev/null 2>&1; then
    _dq=$(timeout 8 nslookup -type=a "$2" "$1" 2>&1)
  else
    _dq=$(nslookup -type=a "$2" "$1" 2>&1)
  fi
  printf '%s\n' "$_dq" | awk '
    /NXDOMAIN|[Nn]on-existent domain/ { nx = 1 }
    /^Name:/ { ans = 1; next }
    ans && /^Address/ { sub(/^Address( [0-9]+)?:[ \t]*/, ""); split($0, f, /[ \t#]/)
                        if (f[1] == "0.0.0.0" || f[1] == "::") b = 1; else if (f[1] != "") ok = 1 }
    END { if (b) print "blocked"; else if (ok) print "ok"; else if (nx) print "nx"; else print "fail" }'
}

# A domain's nameservers, one per line, lower case, no trailing dot. A name
# with none of its own (www.church.example) is asked about its parent.
_nsrv() { # server domain
  _nd=$2
  for _try in 1 2; do
    if command -v timeout >/dev/null 2>&1; then
      _nq=$(timeout 8 nslookup -type=ns "$_nd" "$1" 2>&1)
    else
      _nq=$(nslookup -type=ns "$_nd" "$1" 2>&1)
    fi
    _nl=$(printf '%s\n' "$_nq" | sed -n 's/.*nameserver = \([^ ]*\).*/\1/p' | tr 'A-Z' 'a-z' | sed 's/\.$//')
    [ -n "$_nl" ] && { printf '%s\n' "$_nl"; return 0; }
    case "${_nd#*.}" in *.*) _nd=${_nd#*.} ;; *) return 0 ;; esac
  done
}

# parked:<ns> | expired:<ns> | -   for one domain's nameservers.
_ns_kind() { # nameservers (newline-separated)
  for _n in $1; do
    for _p in $PARKING_NS; do
      case "$_n" in "$_p"|*."$_p") echo "parked:$_n"; return 0 ;; esac
    done
    case "$_n" in *expired*|*pendingrenewal*|*pendingdelet*|*renewyourname*|*suspended*|hold.*|*.hold.*)
      echo "expired:$_n"; return 0 ;; esac
  done
  echo -
}

# Domains this VM will let `clean --links` remove although their NAME is not
# spam: what `destinations` flagged on its last run, and what an operator
# marked with --flag.
_flagged_ok() { # domain
  grep -qxF "$1" "$LINKS_STATE/flagged" 2>/dev/null && return 0
  cut -f1 "$LINKS_STATE/flagged-by-hand" 2>/dev/null | grep -qxF "$1"
}

_alert_on() { # alerts.ini key; on unless explicitly off
  [ -r "$ALERTS_INI" ] || return 0
  case "$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$ALERTS_INI" | head -1 | tr 'A-Z' 'a-z')" in
    off|0|no|false) return 1 ;;
  esac
  return 0
}

case "${1:-}" in

# ── spam ─────────────────────────────────────────────────────────────────────
spam)
  shift
  _notify=0; _pass=""
  for _a in "$@"; do
    case "$_a" in
      --notify) _notify=1 ;;
      --json|--all-domains) _pass="${_pass} ${_a}" ;;
      *) echo "Unknown option: ${_a}" >&2; exit 1 ;;
    esac
  done
  [ -r "$SCANNER" ] || { _bad "Content scanner not found: ${SCANNER}"; exit 2; }
  _out=$(mktemp) || exit 2
  _rc=0
  # shellcheck disable=SC2086
  podman exec -i --user www-data wordpress php -d display_errors=stderr -d memory_limit=512M -- $_pass \
    < "$SCANNER" > "$_out" 2>&1 || _rc=$?
  if [ "$_rc" -ge 2 ]; then
    _bad "The content scan did not run (exit ${_rc}):"
    sed 's/^/       /' "$_out" >&2
    _note "Is WordPress running?  doas podman ps"
    rm -f "$_out"; exit 2
  fi
  if [ "$_notify" = 1 ]; then
    if [ "$_rc" = 1 ] && _alert_on content_spam && [ -x "$NOTIFY" ]; then
      _b=$(mktemp)
      { echo "The weekly content check found spam in this site's pages."
        echo "This is content placed through WordPress, not a file: no malware scan sees it."
        sed 's/\x1b\[[0-9;]*m//g' "$_out"
        echo "Run it again on the VM:  doas wp-links.sh spam"; } > "$_b"
      # Default cooldown: the same findings are not re-sent within a day, and
      # are sent again next week if still there.
      NOTIFY_EMAIL="$(sed -n 's/^[[:space:]]*to[[:space:]]*=[[:space:]]*//p' "$ALERTS_INI" 2>/dev/null | head -1)" \
        "$NOTIFY" wp-content-spam "Spam links found in the site's content" "$_b" >/dev/null 2>&1
      rm -f "$_b"
    fi
    logger -t wp-links "content scan: exit ${_rc}" 2>/dev/null
  else
    cat "$_out"
  fi
  rm -f "$_out"
  exit "$_rc"
  ;;

# ── broken ───────────────────────────────────────────────────────────────────
broken)
  shift
  _max=300; _delay=1; _url=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --max-pages) _max="${2:-}"; shift 2 ;;
      --delay)     _delay="${2:-}"; shift 2 ;;
      --url)       _url="${2:-}"; shift 2 ;;
      *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
  done
  case "$_max" in ''|*[!0-9]*) _bad "--max-pages takes a number"; exit 1 ;; esac
  case "$_delay" in ''|*[!0-9.]*) _bad "--delay takes seconds"; exit 1 ;; esac
  if [ -z "$_url" ]; then
    [ -n "${WP_DOMAIN:-}" ] || { _bad "No site domain (WP_DOMAIN) in vars.sh; give --url https://example.com"; exit 1; }
    _url="${WP_SCHEME:-https}://${WP_DOMAIN}/"
  fi
  command -v curl >/dev/null 2>&1 || { _bad "curl is required"; exit 2; }
  _scheme=${_url%%://*}
  _rest=${_url#*://}
  _host=${_rest%%/*}
  _bare=${_host#www.}
  _origin="${_scheme}://${_host}"
  _slug="${WP_ADMIN_SLUG:-}"
  W=$(mktemp -d) || exit 2
  trap 'rm -rf "$W"' EXIT
  : > "$W/seen"; : > "$W/queue"; : > "$W/status"; : > "$W/edges"; : > "$W/ext"; : > "$W/assets"; : > "$W/odd"

  # Normalise a link found on page $2 to an absolute URL, or nothing.
  # A link with any other scheme is not a path. 10.21 and earlier read
  # href="fax:5550100" as a relative path, so every page "linked to" a
  # missing /<page>/fax:5550100 -- 22 false 404s on one field site. Schemes
  # a device hands to an app are skipped; any other goes to $W/odd, reported
  # as a link visitors cannot follow rather than as a broken page.
  _abs() {
    _l=$(printf '%s' "$1" | sed 's/&amp;/\&/g; s/#.*$//; s/^[[:space:]]*//; s/[[:space:]]*$//')
    case "$_l" in
      ''|mailto:*|tel:*|javascript:*|data:*|sms:*|whatsapp:*|callto:*|skype:*|geo:*|maps:*|facetime:*|facetime-audio:*|webcal:*|tg:*|viber:*) return ;;
      //*)      printf '%s:%s' "$_scheme" "$_l" ;;
      http://*|https://*) printf '%s' "$_l" ;;
      /*)       printf '%s%s' "$_origin" "$_l" ;;
      *)        _sch=${_l%%:*}
                if [ "$_sch" != "$_l" ] && printf '%s' "$_sch" | grep -qE '^[A-Za-z][A-Za-z0-9+.-]*$'; then
                  printf '%s\t%s\n' "$_l" "$2" >> "$W/odd"; return
                fi
                _d=$(printf '%s' "$2" | sed 's#[^/]*$##'); printf '%s%s' "$_d" "$_l" ;;
    esac
  }
  _lhost() { printf '%s' "$1" | sed -E 's#^[a-zA-Z]+://##; s#[/?].*$##; s#:[0-9]+$##' | tr 'A-Z' 'a-z'; }
  _internal() { _h=$(_lhost "$1"); _hb=${_h#www.}; [ "$_hb" = "$_bare" ] || [ "$_h" = "${_host%%:*}" ]; }
  _skip() { # paths never crawled: admin, login, API, feeds, comment replies
    case "$1" in
      */wp-admin*|*/wp-login.php*|*/xmlrpc.php*|*/wp-json*|*/feed/*|*/feed|*replytocom=*|*/wp-cron.php*|*/?s=*|*\?s=*) return 0 ;;
    esac
    [ -n "$_slug" ] && case "$1" in */"$_slug"|*/"$_slug"/*|*/"$_slug"\?*) return 0 ;; esac
    return 1
  }
  _is_asset() {
    case "$(printf '%s' "${1%%\?*}" | tr 'A-Z' 'a-z')" in
      *.jpg|*.jpeg|*.png|*.gif|*.webp|*.svg|*.ico|*.avif|*.css|*.js|*.pdf|*.mp4|*.webm|*.mp3|*.woff|*.woff2|*.ttf|*.eot|*.zip|*.docx|*.xlsx) return 0 ;;
    esac
    return 1
  }
  # curl exit codes a person can act on.
  _why() {
    case "$1" in
      6)  echo "name does not resolve" ;;
      7)  echo "connection refused" ;;
      28) echo "timed out" ;;
      35) echo "TLS handshake failed" ;;
      51|60) echo "certificate does not match this name (add it to the proxy host and its certificate)" ;;
      47) echo "too many redirects" ;;
      *)  echo "request failed (curl ${1})" ;;
    esac
  }

  echo ""
  echo "Broken links — ${_origin}"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  _note "Crawling this site's own pages, at most ${_max}, one every ${_delay}s. Other sites' links are listed, not fetched."

  printf '%s\n' "$_url" > "$W/queue"; printf '%s\n' "$_url" > "$W/seen"
  _pages=0
  while [ "$_pages" -lt "$_max" ] && [ -s "$W/queue" ]; do
    _u=$(head -1 "$W/queue"); sed -i '1d' "$W/queue" 2>/dev/null || { tail -n +2 "$W/queue" > "$W/q2"; mv "$W/q2" "$W/queue"; }
    _pages=$((_pages + 1))
    _rc=0
    _meta=$(curl -sS --noproxy '*' -A "$UA" --max-time 20 -L --max-redirs 5 \
              -o "$W/body" -w '%{http_code}\t%{content_type}\t%{url_effective}' "$_u" 2>"$W/err") || _rc=$?
    _code=$(printf '%s' "$_meta" | cut -f1); _ct=$(printf '%s' "$_meta" | cut -f2)
    if [ "$_rc" -ne 0 ]; then
      printf '%s\t%s\n' "$_u" "$(_why "$_rc")" >> "$W/status"
    else
      printf '%s\t%s\n' "$_u" "$_code" >> "$W/status"
    fi
    if [ "$_rc" -eq 0 ] && [ "$_code" = 200 ] && case "$_ct" in *text/html*) true ;; *) false ;; esac; then
      _final=$(printf '%s' "$_meta" | cut -f3)
      { grep -oiE "(href|src)=\"[^\"]+\"" "$W/body"; grep -oiE "(href|src)='[^']+'" "$W/body"; } 2>/dev/null \
        | sed -E "s/^[a-zA-Z]+=[\"']//; s/[\"']$//" | sort -u > "$W/links"
      while IFS= read -r _raw; do
        _a=$(_abs "$_raw" "$_final"); [ -n "$_a" ] || continue
        case "$_a" in http://*|https://*) ;; *) continue ;; esac
        if _internal "$_a"; then
          _skip "$_a" && continue
          printf '%s\t%s\n' "$_a" "$_u" >> "$W/edges"
          grep -qxF "$_a" "$W/seen" && continue
          printf '%s\n' "$_a" >> "$W/seen"
          if _is_asset "$_a"; then printf '%s\n' "$_a" >> "$W/assets"
          else printf '%s\n' "$_a" >> "$W/queue"; fi
        else
          printf '%s\t%s\n' "$(_lhost "$_a")" "$_u" >> "$W/ext"
        fi
      done < "$W/links"
    fi
    [ "$_delay" = 0 ] || sleep "$_delay"
  done
  _left=$(grep -c . "$W/queue") || _left=0

  # Images, stylesheets, files: a HEAD each (GET when HEAD is refused).
  while IFS= read -r _a; do
    _rc=0
    _code=$(curl -sS --noproxy '*' -A "$UA" --max-time 20 -I -L --max-redirs 5 -o /dev/null -w '%{http_code}' "$_a" 2>/dev/null) || _rc=$?
    case "$_code" in 403|405|501)
      _rc=0; _code=$(curl -sS --noproxy '*' -A "$UA" --max-time 20 -L --max-redirs 5 -r 0-0 -o /dev/null -w '%{http_code}' "$_a" 2>/dev/null) || _rc=$? ;;
    esac
    if [ "$_rc" -ne 0 ]; then printf '%s\t%s\n' "$_a" "$(_why "$_rc")" >> "$W/status"
    else printf '%s\t%s\n' "$_a" "$_code" >> "$W/status"; fi
  done < "$W/assets"

  _nchk=$(grep -c . "$W/status") || _nchk=0
  awk -F '\t' '$2 !~ /^(2|3)[0-9][0-9]$/' "$W/status" > "$W/bad"
  _nbad=$(grep -c . "$W/bad") || _nbad=0
  echo ""
  if [ "$_nbad" = 0 ]; then
    _ok "No broken links: ${_pages} page(s) and $(grep -c . "$W/assets" || true) file(s) checked."
  else
    _bad "${_nbad} broken link(s) on this site (${_nchk} URLs checked)"
    while IFS="$(printf '\t')" read -r _a _c; do
      echo ""
      printf '     %s\n' "$_a"
      case "$_c" in
        404) printf '       404 — the page or file does not exist\n' ;;
        410) printf '       410 — removed on purpose\n' ;;
        403) printf '       403 — refused\n' ;;
        5*)  printf '       %s — the server failed on it\n' "$_c" ;;
        [0-9][0-9][0-9]) printf '       %s\n' "$_c" ;;
        *)   printf '       %s\n' "$_c" ;;
      esac
      _src=$(awk -F '\t' -v a="$_a" '$1 == a { print $2 }' "$W/edges" | sort -u)
      _ns=$(printf '%s\n' "$_src" | grep -c .) || _ns=0
      if [ "$_ns" -gt 0 ]; then
        printf '       linked from %s page(s):\n' "$_ns"
        printf '%s\n' "$_src" | head -5 | sed 's/^/         /'
        [ "$_ns" -gt 5 ] && printf '         … and %s more\n' "$((_ns - 5))"
      fi
    done < "$W/bad"
  fi
  [ "$_left" -gt 0 ] && { echo ""; _warn "Stopped at ${_max} pages with ${_left} still queued:  wp-links.sh broken --max-pages $((_max * 2))"; }

  # Links visitors cannot follow: not broken pages, so not in the count above.
  if [ -s "$W/odd" ]; then
    echo ""
    _warn "Links that are not web addresses (most browsers open nothing for these):"
    cut -f1 "$W/odd" | sort | uniq -c | sort -rn | while read -r _n _l; do
      _np=$(awk -F '\t' -v l="$_l" '$1 == l { print $2 }' "$W/odd" | sort -u | grep -c .) || _np=0
      printf '     %s   on %s page(s)\n' "$_l" "$_np"
      case "$_l" in
        fax:*) printf '       Show the number as plain text; a fax number cannot be clicked.\n' ;;
      esac
    done
    _note "Usually one link in the header or footer: fix it there once."
  fi

  echo ""
  _ne=$(cut -f1 "$W/ext" | sort -u | grep -c .) || _ne=0
  if [ "$_ne" -gt 0 ]; then
    echo "  Links to other sites: ${_ne} domain(s), NOT checked from here"
    _note "This VM may only reach the sites it needs, so a dead link and a blocked one look"
    _note "the same from here. The domains, by number of links to them:"
    cut -f1 "$W/ext" | sort | uniq -c | sort -rn | head -15 | awk '{ printf "       %-40s %s\n", $2, $1 }'
    [ "$_ne" -gt 15 ] && _note "  … and $((_ne - 15)) more"
    _note "Check them from a workstation that can reach ${_host} through NetBird:"
    _note "  on the admin machine:  podman run --rm --network host docker.io/raviqqe/muffet:latest ${_url} \\"
    _note "    --header 'User-Agent: ${UA}' --max-connections 3 --rate-limit 3 \\"
    _note "    --exclude 'wp-admin|wp-login|wp-json|xmlrpc${_slug:+|$_slug}'"
  fi
  echo ""
  [ "$_nbad" = 0 ] && exit 0 || exit 1
  ;;

# ── clean ────────────────────────────────────────────────────────────────────
# Removes what `spam` found, through WordPress and Elementor's own save (the
# page's HTML copy and CSS are rebuilt; a database edit would leave them holding
# the spam). Only what is NAMED and also tests as spam is changed: see
# php-tools/wasp-content-clean.php. --apply saves the evidence first -- the scan,
# the plan and the IndexNow log -- then takes a database backup, and refuses to
# go on if that backup fails. Afterwards the scan runs again and says what is left.
clean)
  shift
  _w=""; _t=""; _tr=""; _lk=""; _rev=0; _ix=0; _apply=0; _yes=0; _titles=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --widgets) _w="${2:-}"; shift 2
                 case "$_w" in ''|*[!a-z0-9,]*) _bad "--widgets takes Elementor widget IDs, comma-separated (from the scan)"; exit 1 ;; esac ;;
      --links)   _lk=$(printf '%s' "${2:-}" | tr 'A-Z' 'a-z'); shift 2
                 case "$_lk" in ''|*[!a-z0-9.,-]*|.*|*,) _bad "--links takes domains, comma-separated (from the scan), e.g. --links casino-site.example"; exit 1 ;; esac ;;
      --trash)   _tr="${2:-}"; shift 2
                 case "$_tr" in ''|*[!0-9,]*) _bad "--trash takes post IDs, comma-separated"; exit 1 ;; esac ;;
      --title)   _t="${2:-}"; shift 2
                 case "$_t" in [0-9]*=?*) : ;; *) _bad "--title takes POST_ID=new title, e.g. --title 120='Our services'"; exit 1 ;; esac
                 case "${_t%%=*}" in *[!0-9]*) _bad "--title: the part before = is a post ID"; exit 1 ;; esac
                 _titles="${_titles}${_titles:+
}title=${_t}" ;;
      --revisions) _rev=1; shift ;;
      --indexnow)  _ix=1; shift ;;
      --apply)     _apply=1; shift ;;
      --yes|-y)    _yes=1; shift ;;
      *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
  done
  [ -r "${CLEANER_DIR}/wasp-content-clean.php" ] || { _bad "Cleaner not found: ${CLEANER_DIR}/wasp-content-clean.php"; exit 2; }
  [ -x "$WP_PLUGINS" ] || { _bad "wp-plugins.sh not found (${WP_PLUGINS}): it runs WP-CLI for this"; exit 2; }
  _wpc() { WPCLI_MOUNT="-v ${CLEANER_DIR}:/tmp/wasp-php-tools:ro" "$WP_PLUGINS" __wp "$@"; }
  _admin=$(_wpc user list --role=administrator --field=ID --orderby=ID --order=ASC 2>/dev/null | head -1)
  case "$_admin" in ''|*[!0-9]*) _bad "Could not find an administrator to act as (is WordPress running?  doas podman ps)"; exit 2 ;; esac
  # Arguments for the cleaner, one per line (a title may hold spaces).
  _al=""; _add() { _al="${_al}${_al:+
}$1"; }
  if [ -n "$_lk" ]; then
    _add "links=${_lk}"
    # 10.34: a domain `destinations` flagged (a lapsed church domain now a
    # casino) does not read as spam by its name; the cleaner takes it when
    # this VM vouches for it.
    _fl=""
    for _d in $(printf '%s' "$_lk" | tr ',' ' '); do
      _flagged_ok "$_d" && _fl="${_fl}${_fl:+,}${_d}"
    done
    [ -n "$_fl" ] && _add "flagged=${_fl}"
  fi
  [ -n "$_w" ] && _add "widgets=${_w}"
  [ -n "$_tr" ] && _add "trash=${_tr}"
  [ -n "$_titles" ] && _add "$_titles"
  [ "$_rev" = 1 ] && _add revisions
  [ "$_ix" = 1 ] && _add indexnow
  [ -z "$_al" ] && { _add report; _apply=0; }
  _run() { # extra words...
    _oifs=$IFS; IFS='
'
    # shellcheck disable=SC2086
    set -- $_al "$@"; IFS=$_oifs
    _wpc --user="$_admin" eval-file /tmp/wasp-php-tools/wasp-content-clean.php --use-include "$@"
  }
  if [ "$_apply" != 1 ]; then
    _run; _rc=$?
    [ "$_al" = report ] || { echo ""; _note "Nothing was changed. To do it:  the same command with --apply"; }
    exit "$_rc"
  fi
  # ── apply ──
  _plan=$(mktemp) || exit 2
  _run > "$_plan" 2>&1; _prc=$?
  cat "$_plan"
  if [ "$_prc" != 0 ]; then
    rm -f "$_plan"
    _bad "Some of what you named is refused above. Fix the command (nothing was changed)."; exit 1
  fi
  if [ "$_yes" != 1 ]; then
    [ -t 0 ] || { rm -f "$_plan"; _bad "Not a terminal: add --yes to apply without the prompt."; exit 1; }
    printf '  Apply the changes above? Type CLEAN to continue: '; read -r _ans
    # Spaces and a stray CR from a paste are not part of the word (a field operator's
    # CLEAN was refused for a trailing space and nothing was applied).
    _ans=$(printf '%s' "$_ans" | tr -d ' \t\r')
    [ "$_ans" = CLEAN ] || { rm -f "$_plan"; _note "Not applied."; exit 1; }
  fi
  _ev="${EVIDENCE}/content-spam-$(date -u +%Y%m%dT%H%M%SZ)"
  ( umask 077; mkdir -p "$_ev" ) || { _bad "Cannot create ${_ev}"; exit 2; }
  mv "$_plan" "$_ev/plan.txt"
  sh "$0" spam > "$_ev/scan-before.txt" 2>&1
  _wpc --user="$_admin" eval-file /tmp/wasp-php-tools/wasp-content-clean.php --use-include export-indexnow > "$_ev/indexnow-log.json" 2>/dev/null
  _ok "Evidence saved: ${_ev}"
  if ! "$DB_BACKUP" >"$_ev/db-backup.log" 2>&1; then
    _bad "The database backup failed (${_ev}/db-backup.log). Nothing was changed."; exit 2
  fi
  _ok "Database backed up first ($(basename "$DB_BACKUP"))"
  _run apply > "$_ev/applied.txt" 2>&1; _arc=$?
  cat "$_ev/applied.txt"
  sh "$0" spam > "$_ev/scan-after.txt" 2>&1; _src=$?
  logger -t wp-links "content clean applied (exit ${_arc}); evidence ${_ev}" 2>/dev/null
  echo ""
  if [ "$_src" = 0 ]; then
    _ok "The content scan now finds no spam."
  else
    _warn "The content scan still finds something (${_ev}/scan-after.txt):"
    sed 's/\x1b\[[0-9;]*m//g' "$_ev/scan-after.txt" | grep -E '^ *(page|post|elementor_library|menu item|widget|Announced|[0-9]+ saved revision)' | head -12 | sed 's/^/       /'
    _note "Run  wp-links.sh clean  again for the IDs that are left."
  fi
  _note "Next: tell search engines (README: \"Cleaning up content spam\")."
  [ "$_arc" = 0 ] || exit 1
  [ "$_src" = 0 ] || exit 1
  exit 0 ;;

# ── destinations ─────────────────────────────────────────────────────────────
destinations)
  shift
  _notify=0; _json=0; _export=0; _flag=""; _unflag=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --notify) _notify=1; shift ;;
      --json)   _json=1; shift ;;
      --export) _export=1; shift ;;
      --flag|--unflag)
        _d=$(printf '%s' "${2:-}" | tr 'A-Z' 'a-z')
        case "$_d" in *.*) : ;; *) _bad "$1 takes one domain, e.g. $1 stmarys-church.example"; exit 1 ;; esac
        case "$_d" in *[!a-z0-9.-]*|.*|*.|*..*) _bad "$1 takes one domain, e.g. $1 stmarys-church.example"; exit 1 ;; esac
        [ "$1" = --flag ] && _flag=$_d || _unflag=$_d
        shift 2 ;;
      *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
  done
  ( umask 077; mkdir -p "$LINKS_STATE" ) && chmod 700 "$LINKS_STATE" || { _bad "Cannot create ${LINKS_STATE}"; exit 2; }
  if [ -n "$_flag" ]; then
    _by="${DOAS_USER:-${SUDO_USER:-root}}"
    _flagged_ok "$_flag" || printf '%s\t%s\t%s\n' "$_flag" "$(date +%s)" "$_by" >> "$LINKS_STATE/flagged-by-hand"
    logger -t wp-links "destination flagged by ${_by}: ${_flag}" 2>/dev/null
    _ev links.flagged info "Link destination marked for removal by an operator" domain="$_flag" by="$_by"
    _ok "${_flag} is marked for removal."
    _note "See every link to it:   doas wp-links.sh clean --links ${_flag}"
    _note "Then remove them:       doas wp-links.sh clean --links ${_flag} --apply"
    exit 0
  fi
  if [ -n "$_unflag" ]; then
    if [ -f "$LINKS_STATE/flagged-by-hand" ]; then
      awk -F '\t' -v d="$_unflag" '$1 != d' "$LINKS_STATE/flagged-by-hand" > "$LINKS_STATE/flagged-by-hand.new" \
        && mv "$LINKS_STATE/flagged-by-hand.new" "$LINKS_STATE/flagged-by-hand"
    fi
    _ok "${_unflag} is no longer marked by hand."
    exit 0
  fi
  command -v jq >/dev/null 2>&1 || { _bad "jq is required: apk add jq"; exit 2; }
  [ -r "$SCANNER" ] || { _bad "Content scanner not found: ${SCANNER}"; exit 2; }

  # 1. Every other site the content links to, with where and since when.
  W=$(mktemp -d) || exit 2
  trap 'rm -rf "$W"' EXIT
  _rc=0
  podman exec -i --user www-data wordpress php -d display_errors=stderr -d memory_limit=512M -- --outbound \
    < "$SCANNER" > "$W/inv.json" 2> "$W/inv.err" || _rc=$?
  if [ "$_rc" -ne 0 ] || ! jq -e '(.domains | type) == "array"' "$W/inv.json" >/dev/null 2>&1; then
    _bad "The content scan did not run (exit ${_rc}):"
    sed 's/^/       /' "$W/inv.err" | head -5 >&2
    _note "Is WordPress running?  doas podman ps"
    exit 2
  fi
  ( umask 077; cp "$W/inv.json" "$LINKS_STATE/inventory.json" )
  if [ "$_export" = 1 ]; then
    cat "$W/inv.json"
    exit 0
  fi
  _n=$(jq '.domains | length' "$W/inv.json")

  # 2. DNS. The filters' own test names say whether their answers mean anything.
  _fam=unavailable; [ "$(_dns "$DNS_FAMILY" "$DNS_CANARY")" = blocked ] && _fam=usable
  _pub=unavailable
  if [ "$(_dns "$DNS_PUBLIC" "$DNS_KNOWN")" = ok ] && [ "$(_dns "$DNS_PUBLIC" "$DNS_CANARY")" = ok ]; then _pub=usable; fi
  : > "$W/dns.tsv"
  jq -r '.domains[].domain' "$W/inv.json" | while IFS= read -r _d; do
    _f=-; _p=-; _k=-
    if [ "$_fam" = usable ]; then
      _f=$(_dns "$DNS_FAMILY" "$_d")
      if [ "$_f" = blocked ]; then
        [ "$(_dns "$DNS_SECURITY" "$_d")" = blocked ] && _f=malware || _f=adult
      fi
    fi
    if [ "$_pub" = usable ]; then
      _p=$(_dns "$DNS_PUBLIC" "$_d")
      _k=$(_ns_kind "$(_nsrv "$DNS_PUBLIC" "$_d")")
    fi
    printf '%s\t%s\t%s\t%s\n' "$_d" "$_f" "$_p" "$_k" >> "$W/dns.tsv"
  done

  # 3. The Hive's verdicts, from the last report it answered (wasp-hive-report.sh).
  _hv="$LINKS_STATE/hive-verdicts.json"
  jq -e 'type == "object"' "$_hv" >/dev/null 2>&1 || _hv=/dev/null

  # 4. One record per domain with a finding, joined to where it is linked.
  jq -n --slurpfile inv "$W/inv.json" --rawfile dns "$W/dns.tsv" --slurpfile hv "$_hv" \
        --arg fam "$_fam" --arg pub "$_pub" --argjson now "$(date +%s)" '
    ($inv[0]) as $i | (($hv[0]) // {}) as $h
    | ($i.domains | map({key: .domain, value: .}) | from_entries) as $by
    | ($dns | split("\n") | map(select(length > 0) | split("\t") | {d: .[0], f: .[1], p: .[2], k: (.[3] // "-")})) as $rows
    | ([$rows[] | . as $r
        | [ (if $r.f == "adult" then "Cloudflare'"'"'s family filter blocks it as adult content" else empty end),
            (if $r.f == "malware" then "Cloudflare blocks it as malware or phishing" else empty end),
            (if $r.p == "nx" then "the domain no longer resolves: it lapsed, is on hold or was deleted, and whoever gets it next gets this link" else empty end),
            (if ($r.k | startswith("parked:")) then "its DNS is run by a domain parking or sale service (" + ($r.k | ltrimstr("parked:")) + "): nobody'"'"'s site is there now" else empty end),
            (if ($r.k | startswith("expired:")) then "its DNS points at the registrar'"'"'s expired-domain service (" + ($r.k | ltrimstr("expired:")) + "): it has lapsed" else empty end) ]
        | select(length > 0) | {domain: $r.d, level: "bad", reasons: .}]
       + [($h.bad // [])[] | {domain: .domain, level: "bad", reasons: (.reasons // []), title: (.title // ""), final_url: (.final_url // "")}]
       + [($h.look // [])[] | {domain: .domain, level: "look", reasons: (.reasons // []), title: (.title // ""), final_url: (.final_url // "")}])
      as $all
    | ($all | map(select($by[.domain] != null)) | group_by(.domain)
        | map({domain: .[0].domain,
               level: (if any(.[]; .level == "bad") then "bad" else "look" end),
               reasons: ([.[].reasons[]] | unique),
               title: ([.[].title // empty | select(. != "")] | first // ""),
               final_url: ([.[].final_url // empty | select(. != "")] | first // "")}
             + ($by[.[0].domain] | {text, where, url, id, linked_by, count}))
        | sort_by(.level != "bad", .domain)) as $f
    | {at: $now, site: ($i.site // ""), domains: ($i.domains | length),
       filter: {family: $fam, public: $pub},
       hive: (if $h == {} then {connected: false}
              else {connected: true, enabled: ($h.enabled // false), at: ($h.at // 0),
                    checked: ($h.checked // 0), pending: ($h.pending // 0)} end),
       flagged: $f}' > "$W/dest.json" || { _bad "Could not combine the results"; exit 2; }
  ( umask 077; cp "$W/dest.json" "$LINKS_STATE/destinations.json" )
  jq -r '.flagged[] | select(.level == "bad") | .domain' "$W/dest.json" > "$W/flagged"
  _nbad=$(grep -c . "$W/flagged") || _nbad=0
  _nlook=$(jq '[.flagged[] | select(.level == "look")] | length' "$W/dest.json")

  # Newly flagged since the last run: one event each for a SIEM.
  _new=$(grep -vxF -f "$LINKS_STATE/flagged" "$W/flagged" 2>/dev/null) || _new=""
  [ -f "$LINKS_STATE/flagged" ] || _new=$(cat "$W/flagged")
  printf '%s\n' "$_new" | head -20 | while IFS= read -r _d; do
    [ -n "$_d" ] || continue
    _why=$(jq -r --arg d "$_d" '.flagged[] | select(.domain == $d) | .reasons | join("; ")' "$W/dest.json")
    _wh=$(jq -r --arg d "$_d" '.flagged[] | select(.domain == $d) | .where' "$W/dest.json")
    _ev links.destination medium "A link on the site leads somewhere it should not" domain="$_d" reasons="$_why" where="$_wh"
  done
  ( umask 077; cp "$W/flagged" "$LINKS_STATE/flagged" )

  # 5. Say it.
  jq -r --arg fam "$_fam" --arg pub "$_pub" '
    def when: if (.linked_by // 0) > 0 then " (on the page since " + (.linked_by | strftime("%Y-%m-%d")) + " or earlier)" else "" end;
    .flagged[] |
    (if .level == "bad" then "B " else "L " end) + .domain,
    ". " + (if (.text // "") != "" then "linked as \u201c" + .text + "\u201d" else "linked" end) + " on " + (.where // "?") + (if (.id // 0) > 0 then " (ID " + (.id | tostring) + ")" else "" end) + when,
    ". " + (.url // ""),
    (.reasons[] | ". why: " + .),
    (if (.title // "") != "" then ". the page there now: \u201c" + .title + "\u201d" + (if (.final_url // "") != "" then " (" + .final_url + ")" else "" end) else empty end),
    ". fix: doas wp-links.sh clean --links " + .domain + "   (preview; then add --apply)"
  ' "$W/dest.json" > "$W/text"
  _hc=$(jq -r 'if .hive.connected then (if .hive.enabled then "checked by the Hive: \(.hive.checked) of \(.domains), \(.hive.pending) waiting" else "the Hive does not check links (LINKCHECK=1 in hive.conf turns it on)" end) else "no Hive verdicts (registry and page checks need a Hive with LINKCHECK=1)" end' "$W/dest.json")
  if [ "$_json" = 1 ]; then
    cat "$W/dest.json"
  elif [ "$_notify" = 1 ]; then
    logger -t wp-links "destinations: ${_n} domain(s), ${_nbad} to remove, ${_nlook} to look at" 2>/dev/null
    if [ "$_nbad" -gt 0 ] && _alert_on link_destinations && [ -x "$NOTIFY" ]; then
      _b=$(mktemp)
      { echo "Links on this site lead somewhere they should not."
        echo "The pages did not change: the sites they link to did. A domain that lapsed"
        echo "and was bought by someone else now serves their content at the old link."
        echo ""
        awk '/^B / { on = 1; print ""; print "  " substr($0, 3); next } /^L / { on = 0; next } on { print "    " substr($0, 3) }' "$W/text"
        echo ""
        echo "Removing a link keeps the words around it. On the VM:  doas wp-links.sh destinations"; } > "$_b"
      # Weekly at most for the same list; a new domain changes the list and is sent at once.
      NOTIFY_COOLDOWN_HOURS=168 \
      NOTIFY_EMAIL="$(sed -n 's/^[[:space:]]*to[[:space:]]*=[[:space:]]*//p' "$ALERTS_INI" 2>/dev/null | head -1)" \
        "$NOTIFY" wp-link-destinations "Links on the site now lead to gambling, adult or abandoned domains" "$_b" >/dev/null 2>&1
      rm -f "$_b"
    fi
  else
    echo ""
    echo "Where this site's links to other sites lead now"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    _note "${_n} other domain(s) linked from the content"
    [ "$_fam" = usable ] && _note "family filter (${DNS_FAMILY}): asked about each" \
      || _warn "Family filter not usable: ${DNS_FAMILY} did not block its own test name. A firewall may answer DNS itself; adult and malware domains are NOT checked this way."
    [ "$_pub" = usable ] || _warn "Public DNS (${DNS_PUBLIC}) not usable: domains that no longer exist are not checked."
    _note "$_hc"
    echo ""
    if [ "$_nbad" = 0 ] && [ "$_nlook" = 0 ]; then
      _ok "No link leads anywhere it should not, as far as these checks see."
    else
      while IFS= read -r _l; do
        case "$_l" in
          "B "*) echo ""; _bad "${_l#B }" ;;
          "L "*) echo ""; _warn "${_l#L } — look at it" ;;
          *)     _note "${_l#. }" ;;
        esac
      done < "$W/text"
    fi
    echo ""
    _note "From a workstation (registry and page checks without a Hive):"
    _note "  doas wp-links.sh destinations --export > links.json; python3 hive/linkcheck.py links.json"
  fi
  [ "$_nbad" = 0 ] && exit 0 || exit 1 ;;

*)
  sed -n '4,31p' "$0"
  exit 1 ;;
esac
