#!/bin/sh
# WordPress VM Security Feature Toggle
# Usage: wp-hardening.sh [status|enable <f>|disable <f>|restart-wp]   f: 8g xmlrpc uploads-php debug file-mods
# From Proxmox: qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status
# Features: 8g  xmlrpc  uploads-php  author-enum  debug
set -e
# v7-16: auto-elevate via doas instead of hard-failing (see update.sh for the
# full rationale) — the admin can only copy/paste over SSH as the unprivileged
# wheel user, so re-exec through doas so this works over SSH. "$@" is intact
# here (dispatch is later), so it survives the exec.
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then
    exec doas "$0" "$@"
  fi
  echo "Run as root (or install doas and run as a wheel user)" >&2
  exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh
PRUN() {
  podman "$@"
}

HTACCESS="/home/wpuser/wp/htaccess/.htaccess"
APACHE_CONF="${WASP_APACHE_CONF:-/home/wpuser/wp/apache-conf/wp-security.conf}"
EMBEDS_STATE="${WASP_EMBEDS_STATE:-/etc/wp-install/embeds}"   # wp-hardening.sh embeds
HEADERS_STATE="${WASP_HEADERS_STATE:-/etc/wp-install/headers}" # wp-hardening.sh headers
WP_LOG_DIR="${WP_LOG_DIR:-/home/wpuser/wp/logs}"
TRIVY_CACHE_DIR="/var/cache/trivy"
# FORENSIC FIX (new-audit High finding, confirmed accurate): "enable
# uploads-php" (i.e. open the PHP-execution block) had no automatic
# expiration — a real risk since wp-content/uploads is exactly where an
# attacker who can get a file onto the server would want PHP to execute.
# Left open and forgotten, it's a standing hole with no timer on it. This
# marker file's mtime is the timer: written when opened, checked by a cron
# entry (see payload/cron/wordpress-vm.cron) that re-blocks automatically
# after UPLOADS_PHP_MAX_OPEN_SECS, and removed by any re-block (manual or
# automatic) so the timer can't double-fire. Persistent under
# /etc/wp-install/ (not /var/run) so a reboot while open doesn't reset the
# clock — the whole point is a bound on how long this stays open.
UPLOADS_PHP_MARKER="/etc/wp-install/uploads-php-opened-at"
EGRESS_EXTRA_FILE="/etc/wp-install/egress-extra.nft"
UPLOADS_PHP_MAX_OPEN_SECS=3600

# Parsed, never sourced: this runs as root, and cti-key writes operator input.
_load_cti_conf() {
  [ -r "$1" ] || return 0
  while IFS= read -r _cc_l || [ -n "$_cc_l" ]; do
    case "$_cc_l" in
      CTI_API_KEY=*)        CTI_API_KEY=${_cc_l#*=} ;;
      CTI_MONTHLY_BUDGET=*) CTI_MONTHLY_BUDGET=${_cc_l#*=} ;;
    esac
  done < "$1"
  unset _cc_l
}

restart_wp() { PRUN restart wordpress >/dev/null 2>&1 && echo "  ✔  WordPress restarted" || true; }

feature_state() {
  case "$1" in
    8g)          grep -q '^# 8G DISABLED' "$HTACCESS" 2>/dev/null && echo DISABLED || echo ENABLED ;;
    # Multi-line aware. The old form was a single-line grep for
    # 'xmlrpc.php.*Require all denied', but the directive spans three lines:
    #   <Files "xmlrpc.php">
    #       Require all denied
    #   </Files>
    # so it never matched and reported OPEN on a file that had been blocked
    # since install. A status check that under-reports protection is worse
    # than none: it prompts an operator to "fix" something already correct,
    # which is how a duplicate block gets appended.
    xmlrpc)      awk '/<Files[^>]*xmlrpc\.php/{f=1} f&&/Require all denied/{print "BLOCKED"; exit} /<\/Files>/{f=0} END{if(!f)exit}' \
                   "$APACHE_CONF" 2>/dev/null | grep -q BLOCKED && echo BLOCKED || echo OPEN ;;
    uploads-php) grep -q 'wp-content/uploads' "$APACHE_CONF" 2>/dev/null && echo BLOCKED || echo OPEN ;;
    debug)       PRUN exec wordpress php -r 'echo (defined("WP_DEBUG") && WP_DEBUG)?"ON":"OFF";' 2>/dev/null || echo UNKNOWN ;;
    file-mods)
      # Report the CONSEQUENCE, not just the flag. "BLOCKED" tells an operator
      # nothing about why wp-admin has no update section — and that specific
      # confusion has already cost a real session, with a correct licence, a
      # working egress allowlist and a vendor that was reachable.
      _fm=$(PRUN exec wordpress php -r 'echo (defined("DISALLOW_FILE_MODS") && DISALLOW_FILE_MODS)?"BLOCKED":"ALLOWED";' 2>/dev/null || echo UNKNOWN)
      printf '%s' "$_fm"
      [ "$_fm" = "BLOCKED" ] && printf '%s' "  (no install OR update UI in wp-admin — use wp-plugins.sh install-file)"
      echo ;;
    php-exec)    PRUN exec wordpress php -r 'echo function_exists("system")?"ALLOWED":"BLOCKED";' 2>/dev/null || echo UNKNOWN ;;
  esac
}

show_status() {
  echo ""
  echo "WordPress VM — Security Features"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf "  %-18s %s\n" "8G Firewall:"    "$(feature_state 8g)"
  printf "  %-18s %s\n" "xmlrpc.php:"     "$(feature_state xmlrpc)"
  printf "  %-18s %s\n" "uploads PHP:"    "$(feature_state uploads-php)"
  printf "  %-18s %s\n" "WP_DEBUG:"       "$(feature_state debug)"
  echo ""
  echo "Containers:"
  PRUN ps --format "  {{.Names}}: {{.Status}}" 2>/dev/null | head -5
  echo ""
  echo "Trivy cache: $(du -sh ${TRIVY_CACHE_DIR} 2>/dev/null | cut -f1 || echo 'not installed')"
  echo "Lynis last:  $(stat -c '%y' /var/log/lynis-report.dat 2>/dev/null | cut -d. -f1 || echo 'not run yet')"
  echo ""
  echo "Commands: enable|disable [8g|xmlrpc|uploads-php|debug|author-enum]"
  echo "          egress-list | egress-allow <port> [tcp|udp] | egress-deny <port>"
  echo "          geoip-test [ip] | proxy-check | remoteip-fix [--check] | nginx-snippet"
  echo "          exceptions | exceptions-check"
  echo "          admin-rule [show|strict|simple] | security-txt <contact>|renew"
  echo "          web-list | web-allow <ip> | web-deny <ip>"
  echo "          cti [ip|--status] | cti-key <key> [budget] | cti-watch"
  echo "          lynis [run] | disk | disk-check | tls [domain]"
  echo "          embeds [status|scan|allow <what>|deny <what>|add <directive> <origin>|"
  echo "                  remove <directive> <origin>|mode report|enforce|report [hours]|apply]"
  echo "          headers [status|coop on|off|hotlink on|off|apply|check]"
  echo "          siem-allow <manager-ip> [ports] | siem-deny | siem-status"
  echo "          crowdsec-whitelist [list|add <ip>|remove <ip>]"
  echo "          cs-doctor | cs-lapi <url> <login> <password>"
  echo "Proxmox:  qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status"
}

# Both of these change wp-config.php from inside the site, which locked code
# (10.78) does not allow. Saying "done" would be wrong.
_code_locked() {
  case "$1" in file-mods|debug) : ;; *) return 1 ;; esac
  grep -qx 'lock=on' "${WASP_CODE_LOCK:-/etc/wp-install/code-lock}" 2>/dev/null || return 1
  echo "✗ The site's code is locked, so nothing is changed." >&2
  [ "$1" != file-mods ] || echo "  wp-admin cannot install anything now. From here:  doas wp-plugins.sh install-file <file.zip> --activate" >&2
  echo "  Or unlock first:  doas wasp-code-lock.sh off" >&2
}

enable_feature() {
  ! _code_locked "$1" || exit 1
  case "$1" in
    8g)
      sed -i 's/^# 8G DISABLED //' "$HTACCESS" 2>/dev/null || true
      echo "✔ 8G Firewall enabled"; restart_wp ;;
    xmlrpc)
      sed -i '/<Files "xmlrpc\.php">/,/<\/Files>/d' "$APACHE_CONF" 2>/dev/null
      echo "✔ xmlrpc.php unblocked (Jetpack etc. can now use it)"
      echo "  ⚠ Monitor with: podman exec crowdsec cscli decisions list"
      restart_wp ;;
    uploads-php)
      sed -i '/<DirectoryMatch.*uploads/,/<\/DirectoryMatch>/d' "$APACHE_CONF" 2>/dev/null
      mkdir -p "$(dirname "$UPLOADS_PHP_MARKER")"
      date +%s > "$UPLOADS_PHP_MARKER"
      echo "✔ PHP in uploads unblocked  ⚠ security risk — auto re-blocks in $((UPLOADS_PHP_MAX_OPEN_SECS/60)) min (or run: wp-hardening.sh disable uploads-php)"
      restart_wp ;;
    php-exec)
      # Edit the HOST file. The in-container copy is a READ-ONLY bind mount
      # (/usr/local/etc/php/conf.d/wp-security.ini), so sed inside the
      # container fails silently -- which would have made this toggle report
      # success while changing nothing.
      sed -i 's|^;*disable_functions.*|disable_functions = exec,passthru,shell_exec,system,proc_open,popen,proc_nice,proc_terminate,proc_get_status,proc_close,pcntl_exec,dl|' \
        /home/wpuser/wp/php-conf/security.ini 2>/dev/null || true
      echo "  ✔  Process-execution functions BLOCKED. Restarting WordPress…"
      restart_wp ;;
    file-mods)
      # "enable file-mods" means ENABLE THE RESTRICTION, i.e. block installs.
      PRUN exec wordpress sh -c \
        "grep -q 'DISALLOW_FILE_MODS' /var/www/html/wp-config.php || \
         sed -i \"s|/\\* That's all, stop editing|define('DISALLOW_FILE_MODS',true);\\n/* That's all, stop editing|\" /var/www/html/wp-config.php" 2>/dev/null || true
      PRUN exec wordpress sh -c \
        "sed -i \"s|define('DISALLOW_FILE_MODS',false)|define('DISALLOW_FILE_MODS',true)|;s|define(\\\"DISALLOW_FILE_MODS\\\",false)|define(\\\"DISALLOW_FILE_MODS\\\",true)|\" /var/www/html/wp-config.php" 2>/dev/null || true
      echo "  ✔  Plugin/theme installs and updates are BLOCKED in wp-admin."
      echo "     Install from the console instead, which is logged:"
      echo "       doas wp-plugins.sh install <slug> --activate"
      ;;
    debug)
      PRUN exec wordpress sh -c \
        "sed -i 's/define(\"WP_DEBUG\",false)/define(\"WP_DEBUG\",true)/' /var/www/html/wp-config.php" 2>/dev/null || true
      echo "✔ WP_DEBUG ON  ⚠ DISABLE after troubleshooting — exposes internals" ;;
    *) echo "Unknown: $1. Valid: 8g xmlrpc uploads-php debug" ;;
  esac
}

disable_feature() {
  ! _code_locked "$1" || exit 1
  case "$1" in
    8g)
      sed -i 's/^  RewriteEngine On$/# 8G DISABLED   RewriteEngine On/g;s/^  RewriteCond /# 8G DISABLED   RewriteCond /g;s/^  RewriteRule /# 8G DISABLED   RewriteRule /g' \
        "$HTACCESS" 2>/dev/null
      echo "✔ 8G Firewall disabled  |  re-enable: wp-hardening.sh enable 8g"
      restart_wp ;;
    xmlrpc)
      grep -q 'xmlrpc' "$APACHE_CONF" \
        || printf '\n<Files "xmlrpc.php">\n    Require all denied\n</Files>\n' >> "$APACHE_CONF"
      echo "✔ xmlrpc.php blocked"; restart_wp ;;
    uploads-php)
      grep -q 'wp-content/uploads' "$APACHE_CONF" \
        || cat >> "$APACHE_CONF" << 'B'

<DirectoryMatch "^/var/www/html/wp-content/uploads">
    php_admin_flag engine off
    <FilesMatch "\.ph(p[0-9]?|tml)$">
        Require all denied
    </FilesMatch>
</DirectoryMatch>
B
      rm -f "$UPLOADS_PHP_MARKER"
      echo "✔ PHP in uploads blocked"; restart_wp ;;
    debug)
      PRUN exec wordpress sh -c \
        "sed -i 's/define(\"WP_DEBUG\",true)/define(\"WP_DEBUG\",false)/' /var/www/html/wp-config.php" 2>/dev/null || true
      echo "✔ WP_DEBUG OFF" ;;
    php-exec)
      sed -i 's|^disable_functions.*|;disable_functions = (disabled by wp-hardening.sh)|' \
        /home/wpuser/wp/php-conf/security.ini 2>/dev/null || true
      echo "✔ PHP can call system(), shell_exec() and exec() again."
      echo ""
      echo "  ⚠  This is the control that breaks commodity PHP webshells. Nearly"
      echo "     every one dropped through a vulnerable plugin calls system() or"
      echo "     shell_exec() in its first few lines. With this off, they work."
      echo ""
      echo "  Only leave it off if a plugin genuinely needs to shell out, and"
      echo "  consider whether that plugin is worth the exposure. Restore with:"
      echo "     doas wp-hardening.sh enable php-exec"
      restart_wp ;;
    file-mods)
      # "disable file-mods" means DISABLE THE RESTRICTION, i.e. allow installs.
      #
      # Why this toggle exists: DISALLOW_FILE_MODS is set on every
      # install, and it removes Plugins → Add New,
      # Appearance → Themes → Add New, and the theme/plugin UPLOAD form
      # entirely. That is the intent -- a hijacked admin session cannot install
      # arbitrary PHP -- but it also means an operator cannot upload a
      # commercial theme like Divi or Elementor, which is a normal, legitimate
      # thing to need to do. Reported from a real install: "I do not see the
      # theme upload section".
      #
      # The honest trade: turn it off, upload what you need, turn it back on.
      # Leaving it off is a real reduction in hardening, not a cosmetic one.
      PRUN exec wordpress sh -c \
        "sed -i \"s|define('DISALLOW_FILE_MODS',true)|define('DISALLOW_FILE_MODS',false)|;s|define(\\\"DISALLOW_FILE_MODS\\\",true)|define(\\\"DISALLOW_FILE_MODS\\\",false)|\" /var/www/html/wp-config.php" 2>/dev/null || true
      echo "✔ Plugin/theme installs and uploads are ALLOWED in wp-admin again."
      echo ""
      echo "  ⚠  This is a real reduction in hardening while it is off: anyone"
      echo "     with an admin session -- including one that has been stolen --"
      echo "     can now install arbitrary PHP through the upload form."
      echo ""
      echo "  Turn it back on the moment you are finished:"
      echo "     doas wp-hardening.sh enable file-mods"
      ;;
    *) echo "Unknown: $1. Valid: 8g xmlrpc uploads-php debug file-mods php-exec" ;;
  esac
}

# ── Security-header exceptions: embeds (10.28) ───────────────────────────────
# WASP's Content-Security-Policy lets the browser load scripts, frames, styles
# and fonts only from the site. Imported sites embed Google Maps, reCAPTCHA,
# Google Fonts and YouTube; on two field VMs that meant a missing footer map
# and a contact form failing "The Captcha field cannot be blank", fixed by
# hand-editing wp-security.conf -- an edit nothing knew about, and one the
# container did not even apply until it was restarted. This makes it a setting:
# recorded in /etc/wp-install/embeds, written into the two header lines, the
# container restarted, and the live header read back.
EMBED_SERVICES="google-maps recaptcha google-fonts youtube"
_emb_sources() {  # service -> "directive origin" lines
  case "$1" in
    google-maps)  printf '%s\n' "frame-src https://www.google.com" "frame-src https://maps.google.com" ;;
    recaptcha)    printf '%s\n' "script-src https://www.google.com" "script-src https://www.gstatic.com" "frame-src https://www.google.com" ;;
    google-fonts) printf '%s\n' "style-src https://fonts.googleapis.com" "font-src https://fonts.gstatic.com" ;;
    youtube)      printf '%s\n' "frame-src https://www.youtube.com" "frame-src https://www.youtube-nocookie.com" ;;
    *) return 1 ;;
  esac
}
_emb_why() {
  case "$1" in
    google-maps)  echo "a Google map in a page or footer" ;;
    recaptcha)    echo "a form's reCAPTCHA box (and the server's check, through egress)" ;;
    google-fonts) echo "fonts loaded from Google (Elementor and many themes)" ;;
    youtube)      echo "embedded YouTube videos" ;;
  esac
}
# Directives a custom origin may be added to. img-src already allows any
# https image, form-action any https address (_emb_policy).
_emb_dir_ok() { case "$1" in script-src|style-src|font-src|frame-src|connect-src|media-src) return 0 ;; esac; return 1; }
_emb_origin_ok() { printf '%s' "$1" | grep -qE '^https://[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+(:[0-9]{1,5})?$'; }
# blob: is what a page builds in the browser itself. A streaming video player
# needs it to show the video it has fetched. For video only: a script from a
# blob: is a way round the header.
_emb_pair_ok() { _emb_dir_ok "$1" && { _emb_origin_ok "$2" || { [ "$1" = media-src ] && [ "$2" = blob: ]; }; }; }

# A VM whose header was edited by hand before 10.28: what it already allows.
_emb_detect() {
  _l=$(grep -m1 -E '^[[:space:]]*Header[[:space:]]+always[[:space:]]+set[[:space:]]+Content-Security-Policy' "$APACHE_CONF" 2>/dev/null)
  case "$_l" in *maps.google.com*) echo "allow google-maps" ;; esac
  case "$_l" in *www.gstatic.com*) echo "allow recaptcha" ;; esac
  case "$_l" in *fonts.googleapis.com*) echo "allow google-fonts" ;; esac
  case "$_l" in *youtube.com*) echo "allow youtube" ;; esac
}
# The settings, created on first use from what the header already allows, so
# a hand-made exception is kept rather than silently dropped.
_emb_state() {
  if [ ! -f "$EMBEDS_STATE" ]; then
    mkdir -p "$(dirname "$EMBEDS_STATE")"
    { echo "# wp-hardening.sh embeds: what the security header allows beyond the site."
      echo "mode=enforce"
      _emb_detect; } > "$EMBEDS_STATE"
    chmod 0644 "$EMBEDS_STATE"
  fi
}
_emb_mode() { _m=$(sed -n 's/^mode=//p' "$EMBEDS_STATE" 2>/dev/null | tail -1); printf '%s' "${_m:-enforce}"; }
_emb_allowed() { sed -n 's/^allow //p' "$EMBEDS_STATE" 2>/dev/null; }
_emb_customs() { sed -n 's/^custom //p' "$EMBEDS_STATE" 2>/dev/null; }
# Every "directive origin" pair the settings grant.
_emb_pairs() {
  { for _s in $(_emb_allowed); do _emb_sources "$_s"; done; _emb_customs; } | awk 'NF==2 && !seen[$0]++'
}
_emb_list() {  # directive -> " origin origin"
  _emb_pairs | awk -v d="$1" '$1==d {printf " %s", $2}'
}
# The policy. Same as WASP has always sent, plus the granted origins; the
# admin pages keep 'unsafe-eval' (the block editor needs it) and send no reports.
_emb_policy() {  # public|admin
  _ev=""; [ "$1" = admin ] && _ev=" 'unsafe-eval'"
  _fr=$(_emb_list frame-src); _cn=$(_emb_list connect-src); _md=$(_emb_list media-src)
  printf "default-src 'self'; script-src 'self' 'unsafe-inline'%s%s; style-src 'self' 'unsafe-inline'%s; img-src 'self' data: https:; font-src 'self' data:%s;" \
    "$_ev" "$(_emb_list script-src)" "$(_emb_list style-src)" "$(_emb_list font-src)"
  [ -n "$_fr" ] && printf " frame-src 'self'%s;" "$_fr"
  [ -n "$_cn" ] && printf " connect-src 'self'%s;" "$_cn"
  [ -n "$_md" ] && printf " media-src 'self'%s;" "$_md"
  # 10.87. These two do not fall back to default-src: left out, planted HTML could
  # send every link and form of a page elsewhere (<base>), or a form's answers over
  # plain http. Any https address stays allowed: donation and newsletter forms
  # post to their own service.
  printf " base-uri 'self'; form-action 'self' https:; frame-ancestors 'self'"
  [ "$1" = public ] && printf "; report-uri /?wasp_csp_report=1"
  return 0
}
# The header the container serves now, read from inside it.
_emb_live() {
  PRUN exec --user www-data wordpress php -r '
    error_reporting(0);
    $c = stream_context_create(["http" => ["method" => "HEAD", "timeout" => 8, "follow_location" => 0, "ignore_errors" => true]]);
    @file_get_contents("http://127.0.0.1:80/", false, $c);
    $hdr = function_exists("http_get_last_response_headers") ? (http_get_last_response_headers() ?: []) : ($http_response_header ?? []);
    foreach ($hdr as $h) {
      if (stripos($h, "Content-Security-Policy") === 0) { echo $h, "\n"; }
    }' 2>/dev/null
}
# embeds scan (10.70): the scripts and frames the site's own pages load, against
# the header they are served with. `embeds report` waits for a visitor's browser
# to complain; an old browser, or nobody looking, leaves it empty. Found on two
# sites that had gone unnoticed: a footer map, and a contact form whose
# reCAPTCHA never loaded, so that every message was taken for spam. The front
# page and up to 14 pages it links to, as a browser: Apache refuses a request
# without a User-Agent. Exit 0 nothing blocked, 1 something is,
# 3 the site could not be read.
_emb_scan() {
  _es_out=$(PRUN exec -i --user www-data -e "WASP_HOST=${WP_DOMAIN:-localhost}" -e "WASP_BASE=${WASP_SCAN_BASE:-http://127.0.0.1:80}" wordpress php <<'EMBSCAN'
<?php
error_reporting(0);
$host = getenv('WASP_HOST'); $base = getenv('WASP_BASE');
function wasp_get($base, $host, $path) {
    $c = stream_context_create(['http' => ['timeout' => 20, 'follow_location' => 0, 'ignore_errors' => true,
        'header' => "Host: $host\r\nX-Forwarded-Proto: https\r\nUser-Agent: Mozilla/5.0 (WASP embeds scan)\r\n"]]);
    $b = file_get_contents($base . $path, false, $c);
    $h = function_exists('http_get_last_response_headers') ? (http_get_last_response_headers() ?: []) : ($http_response_header ?? []);
    // Only a page counts. A refusal or a redirect has nothing in it to block,
    // and would pass for a clean site (10.71).
    return [preg_match('#^HTTP/\S+ 200\b#', $h[0] ?? '') ? $b : '', $h];
}
function wasp_allows($csp, $dir, $origin) {
    $d = [];
    foreach (explode(';', $csp) as $p) { $t = preg_split('/\s+/', trim($p)); $n = strtolower(array_shift($t)); if ($n !== '' && !isset($d[$n])) $d[$n] = $t; }
    $src = $d[$dir] ?? ($dir === 'frame-src' ? ($d['child-src'] ?? null) : null) ?? $d['default-src'] ?? null;
    if ($src === null) return true;
    $h = parse_url($origin, PHP_URL_HOST);
    foreach ($src as $s) {
        $s = strtolower($s);
        if ($s === '*' || $s === 'https:' || $s === $origin || $s === $h) return true;
        if (strpos($s, $origin . '/') === 0) return true;
        $w = preg_replace('#^https?://#', '', $s);
        if (strpos($w, '*.') === 0 && substr($h, -strlen(substr($w, 1))) === substr($w, 1)) return true;
    }
    return false;
}
$todo = ['/']; $seen = []; $bad = []; $read = 0;
while ($todo && count($seen) < 15) {
    $p = array_shift($todo); if (isset($seen[$p])) continue; $seen[$p] = 1;
    [$b, $hdr] = wasp_get($base, $host, $p);
    if (!is_string($b) || $b === '') continue;
    $read++; $csp = '';
    foreach ($hdr as $l) if (stripos($l, 'Content-Security-Policy:') === 0) $csp = trim(substr($l, 24));
    // A style sheet counts too, and so does the site's other name: 'self' is
    // the address in the bar, not www. in front of it.
    if ($csp !== '' && preg_match_all('#<link\b[^>]*\srel=["\']stylesheet["\'][^>]*>#i', $b, $m))
        foreach ($m[0] as $l) if (preg_match('#\shref=["\'](?:https?:)?//([^/"\'?]+)#i', $l, $x)) {
            $eh = strtolower($x[1]); $o = 'https://' . $eh;
            if ($eh !== strtolower($host) && !wasp_allows($csp, 'style-src', $o)) $bad["style-src $o"][$p] = 1;
        }
    if ($csp !== '' && preg_match_all('#<(script|iframe)\b[^>]*?\ssrc=["\']((?:https?:)?//([^/"\'?]+))#i', $b, $m, PREG_SET_ORDER)) {
        foreach ($m as $x) {
            $eh = strtolower($x[3]); if ($eh === strtolower($host)) continue;
            $dir = strtolower($x[1]) === 'script' ? 'script-src' : 'frame-src'; $o = 'https://' . $eh;
            if (!wasp_allows($csp, $dir, $o)) $bad["$dir $o"][$p] = 1;
        }
    }
    // A form that sends to another site over plain http (10.87).
    if ($csp !== '' && preg_match_all('#<form\b[^>]*\saction=["\'](http://([^/"\'?]+))#i', $b, $m, PREG_SET_ORDER))
        foreach ($m as $x) if (strtolower($x[2]) !== strtolower($host)) $bad['form-action ' . strtolower($x[1])][$p] = 1;
    if ($p === '/' && preg_match_all('#<a\b[^>]*?\shref=["\'](?:https?://' . preg_quote($host, '#') . ')?(/[^"\'\#?]*)#i', $b, $m))
        foreach (array_unique($m[1]) as $l) if (!preg_match('#^//|/wp-|\.[a-z0-9]{2,5}$#i', $l)) $todo[] = $l;
}
echo "read $read\n";
foreach ($bad as $k => $ps) echo "blocked $k ", count($ps), ' ', implode(' ', array_slice(array_keys($ps), 0, 3)), "\n";
EMBSCAN
) || _es_out=""
  case "$_es_out" in "read 0"*|"") echo "✗  The site's pages could not be read." >&2; return 3 ;; esac
  _es_n=$(printf '%s\n' "$_es_out" | sed -n 's/^read //p')
  _es_bad=$(printf '%s\n' "$_es_out" | sed -n 's/^blocked //p')
  if [ -z "$_es_bad" ]; then echo "✔  ${_es_n} page(s) read: the security header blocks no script, frame or style sheet they load"; return 0; fi
  echo "⚠  The security header blocks what the site's own pages load:"
  printf '%s\n' "$_es_bad" | while read -r _es_d _es_o _es_c _es_p; do
    echo "   ${_es_o} (${_es_d}) on ${_es_c} of ${_es_n} page(s): ${_es_p}"
    if [ "$_es_d" = form-action ]; then
      echo "      a form there sends what people type over plain http, for anyone on the way to read."
      echo "      Change its address to https:// in the page; the header will not allow it"; continue
    fi
    _es_h="${_es_o#https://}"; _es_me="${WP_DOMAIN:-}"
    if [ -n "$_es_me" ] && [ "${_es_h#www.}" = "${_es_me#www.}" ]; then
      echo "      the site's own other name, left in old links. Correct them in the page builder"
      echo "      (Elementor: Tools, Replace URL), or allow it:  doas wp-hardening.sh embeds add ${_es_d} ${_es_o}"; continue
    fi
    case "${_es_d} ${_es_o}" in
      "frame-src https://www.google.com"|"frame-src https://maps.google.com") echo "      a Google map, usually:  doas wp-hardening.sh embeds allow google-maps" ;;
      "script-src https://www.google.com"|"script-src https://www.recaptcha.net") echo "      reCAPTCHA, usually. Without it a form takes every message for spam:  doas wp-hardening.sh embeds allow recaptcha" ;;
      *) echo "      if you know it:  doas wp-hardening.sh embeds add ${_es_d} ${_es_o}" ;;
    esac
  done
  return 1
}
# Write both header lines from the settings, check Apache accepts them, restart
# WordPress (a graceful reload did not apply a changed header on a field VM),
# and read the header back.
_emb_apply() {
  [ -f "$APACHE_CONF" ] || { echo "✗  ${APACHE_CONF} not found." >&2; return 1; }
  _pub=$(_emb_policy public); _adm=$(_emb_policy admin)
  _hdr="Content-Security-Policy"; [ "$(_emb_mode)" = report ] && _hdr="Content-Security-Policy-Report-Only"
  _new=$(mktemp); _rc=0
  awk -v pub="$_pub" -v adm="$_adm" -v hdr="$_hdr" '
    /<LocationMatch[^>]*wp-admin/ { inadm = 1 }
    /<\/LocationMatch>/           { inadm = 0 }
    /^[[:space:]]*Header[[:space:]]+always[[:space:]]+set[[:space:]]+Content-Security-Policy(-Report-Only)?[[:space:]]/ {
      match($0, /^[[:space:]]*/); ind = substr($0, 1, RLENGTH)
      if (inadm) { print ind "Header always set Content-Security-Policy \"" adm "\""; a++ }
      else       { print ind "Header always set " hdr " \"" pub "\""; p++ }
      next
    }
    { print }
    END { if (p != 1 || a != 1) exit 3 }' "$APACHE_CONF" > "$_new" || _rc=$?
  if [ "$_rc" != 0 ]; then
    rm -f "$_new"
    echo "✗  ${APACHE_CONF} does not have the two header lines WASP writes (one for the site, one" >&2
    echo "   inside the wp-admin LocationMatch). Nothing was changed. Compare it with" >&2
    echo "   payload/apache-conf/wp-security-fallback.conf before editing by hand." >&2
    return 1
  fi
  if cmp -s "$_new" "$APACHE_CONF"; then
    rm -f "$_new"; echo "  The header already matches these settings."
  else
    _bak="${APACHE_CONF}.bak-embeds-$(date -u +%Y%m%d%H%M%S)"
    cp -p "$APACHE_CONF" "$_bak"
    # In place: the container is given this one file, and a replaced file
    # leaves it reading the old copy.
    cat "$_new" > "$APACHE_CONF"; rm -f "$_new"
    if ! PRUN exec wordpress apache2ctl -t >/dev/null 2>&1; then
      cat "$_bak" > "$APACHE_CONF"
      echo "✗  Apache refused the new header; the previous file is back. Nothing else changed." >&2
      return 1
    fi
    ls -1t "${APACHE_CONF}".bak-embeds-* 2>/dev/null | tail -n +6 | while IFS= read -r _o; do rm -f "$_o"; done  # subshell-ok: one line, no counter
    echo "  ✔  Header written (previous copy: $(basename "$_bak"))"
  fi
  if [ "${_EMB_NO_RESTART:-0}" = 1 ]; then
    echo "  Not restarted (--no-restart): the change applies at the next restart of WordPress."
    return 0
  fi
  echo "  Restarting WordPress so Apache applies it (10–20 seconds)…"
  PRUN restart wordpress >/dev/null 2>&1 || { echo "✗  podman restart wordpress failed." >&2; return 1; }
  _live=""; _i=0
  while [ "$_i" -lt 30 ]; do
    _live=$(_emb_live); [ -n "$_live" ] && break
    _i=$((_i + 1)); sleep 1
  done
  case "$_live" in
    *"${_hdr}: ${_pub}"*) echo "  ✔  The site now serves it." ;;
    "") echo "  ⚠  Could not read the header back: the site did not answer within 30 seconds." >&2; return 1 ;;
    *) echo "  ⚠  The site serves a different header than the file holds:" >&2
       printf '%s\n' "$_live" | sed 's/^/       /' >&2
       echo "     Another file may set it too (an imported .htaccess):" >&2
       echo "       doas podman exec wordpress grep -rln Content-Security-Policy /etc/apache2/ /var/www/html/.htaccess" >&2
       return 1 ;;
  esac
}
# What the browser reported blocking: the reports plugin's lines, grouped.
_emb_report() {
  _hrs="${1:-168}"
  case "$_hrs" in ''|*[!0-9]*) echo "Usage: wp-hardening.sh embeds report [hours]" >&2; return 1 ;; esac
  _since=$(date -u -d "@$(( $(date +%s) - _hrs * 3600 ))" +%s)
  echo ""
  echo "What browsers reported blocking, last ${_hrs} hours"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  # PHP writes these lines to its own log, php-errors.log. Reading error.log
  # only, this said "nothing reported" whatever browsers had complained of.
  _rows=$(for _lf in "$WP_LOG_DIR"/error.log* "$WP_LOG_DIR"/php-errors.log*; do
            [ -f "$_lf" ] || continue
            [ "$(stat -c %Y "$_lf" 2>/dev/null || echo 0)" -ge "$_since" ] || continue
            case "$_lf" in *.gz) gzip -dc "$_lf" 2>/dev/null ;; *) cat "$_lf" ;; esac
          done | sed -n 's/.*\[wasp-csp\] \([a-z-]*\) blocked \([^ ]*\) on \([^ ]*\).*/\1 \2 \3/p')
  if [ -z "$_rows" ]; then
    echo "  Nothing reported. Either nothing was blocked, or no browser has visited since"
    echo "  the header began asking for reports (10.28, or the last: embeds apply)."
    return 0
  fi
  printf '%s\n' "$_rows" | awk '{k=$1" "$2; n[k]++; if (!(k in p)) p[k]=$3} END {for (k in n) printf "%7d  %s  (first seen on %s)\n", n[k], k, p[k]}' | sort -rn | head -30
  echo ""
  _sug=""
  _pairs=$(mktemp)
  printf '%s\n' "$_rows" | awk '{print $1" "$2}' | sort -u > "$_pairs"
  while read -r _d _o; do
    _hit=""
    for _s in $EMBED_SERVICES; do
      _emb_sources "$_s" | grep -qx "${_d} ${_o}" && { _hit="$_s"; break; }
    done
    if [ -n "$_hit" ]; then
      case " $_sug " in *" $_hit "*) : ;; *) _sug="${_sug} ${_hit}" ;; esac
    elif [ "$_d $_o" = "media-src blob" ]; then
      echo "  blob (media-src): a video player builds its video in the browser. If a video does not play:"
      echo "      doas wp-hardening.sh embeds add media-src blob:"
    elif _emb_dir_ok "${_d%-elem}" && _emb_origin_ok "$_o"; then
      _d="${_d%-elem}"
      echo "  ${_o} (${_d}): not one WASP knows. If the site needs it:"
      echo "      doas wp-hardening.sh embeds add ${_d} ${_o}"
    fi
  done < "$_pairs"
  rm -f "$_pairs"
  for _s in $_sug; do
    if _emb_allowed | grep -qx "$_s"; then
      echo "  ${_s}: already allowed (reports from before it was, or a page loads more than it covers)"
    else
      echo "  ${_s}: $(_emb_why "$_s").  doas wp-hardening.sh embeds allow ${_s}"
    fi
  done
  echo "  inline/eval lines are the site's own scripts; nothing to allow."
}
_emb_status() {
  echo ""
  echo "Security header: what the browser may load beyond the site"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  case "$(_emb_mode)" in
    report) echo "  Mode:     REPORT ONLY — nothing is blocked, everything is reported"
            echo "            (enforce when the report is clean: embeds mode enforce)" ;;
    *)      echo "  Mode:     enforce" ;;
  esac
  for _s in $EMBED_SERVICES; do
    if _emb_allowed | grep -qx "$_s"; then printf "  %-13s allowed   — %s\n" "$_s" "$(_emb_why "$_s")"
    else printf "  %-13s blocked\n" "$_s"; fi
  done
  _emb_customs | while read -r _d _o; do printf "  %-13s allowed   — %s (added by hand)\n" "$_o" "$_d"; done  # subshell-ok: one line, no counter
  _want=$(_emb_policy public)
  _live=$(_emb_live)
  echo ""
  case "$_live" in
    *": ${_want}"*) echo "  The site serves exactly this. ✔" ;;
    "") echo "  Could not read the live header (is WordPress running?)." ;;
    *) echo "  ⚠  The site serves something else:"
       printf '%s\n' "$_live" | sed 's/^/       /'
       echo "     Apply the settings:  doas wp-hardening.sh embeds apply" ;;
  esac
  echo ""
  echo "  What browsers reported blocking:  doas wp-hardening.sh embeds report"
}
_embeds() {
  _emb_state
  _EMB_NO_RESTART=0
  _a=""; for _x in "$@"; do case "$_x" in --no-restart) _EMB_NO_RESTART=1 ;; *) _a="${_a} ${_x}" ;; esac; done
  # shellcheck disable=SC2086
  set -- $_a
  case "${1:-status}" in
    status) _emb_status ;;
    allow|deny)
      _act="$1"; shift
      [ -n "${1:-}" ] || { echo "Usage: wp-hardening.sh embeds ${_act} <google-maps|recaptcha|google-fonts|youtube>..." >&2; return 1; }
      for _s in "$@"; do
        _emb_sources "$_s" >/dev/null || { echo "✗  Unknown: ${_s}. Known: ${EMBED_SERVICES}. Anything else: embeds add <directive> <https://host>" >&2; return 1; }
      done
      for _s in "$@"; do
        _t=$(mktemp); grep -vx "allow ${_s}" "$EMBEDS_STATE" > "$_t" || true
        [ "$_act" = allow ] && echo "allow ${_s}" >> "$_t"
        cat "$_t" > "$EMBEDS_STATE"; rm -f "$_t"
      done
      _emb_apply || return 1
      # reCAPTCHA is checked twice: in the browser, and by the form plugin on
      # the server, which asks www.google.com through the egress proxy.
      case " $* " in *" recaptcha "*)
        if command -v wasp-egress.sh >/dev/null 2>&1 && [ -f /opt/squid/config/allowlist-runtime.txt ]; then
          if [ "$_act" = allow ]; then
            echo "  reCAPTCHA's server-side check needs www.google.com through the egress proxy:"
            wasp-egress.sh allow www.google.com --permanent
          else
            echo "  www.google.com stays on the egress allowlist unless you remove it:"
            echo "      doas wasp-egress.sh deny www.google.com"
          fi
        fi ;;
      esac ;;
    add|remove)
      _act="$1"; _d="${2:-}"; _o="${3:-}"
      _emb_dir_ok "$_d" || { echo "Usage: wp-hardening.sh embeds ${_act} <script-src|style-src|font-src|frame-src|connect-src|media-src> <https://host>" >&2; return 1; }
      _emb_pair_ok "$_d" "$_o" || { echo "✗  '${_o}' is not an https origin (https://host, no path; for media-src also blob:)." >&2; return 1; }
      # Say what was there (10.45): a remove of an entry the settings did not
      # hold printed "The header already matches these settings" and
      # restarted WordPress, which read as though the remove had failed.
      _had=0; grep -qx "custom ${_d} ${_o}" "$EMBEDS_STATE" 2>/dev/null && _had=1
      if [ "$_act" = remove ] && [ "$_had" = 0 ]; then
        echo "  ${_o} is not allowed for ${_d} in the settings: nothing to remove."
        _emb_live | grep -q "${_o}" && echo "  ⚠  but the live header has it: doas wp-hardening.sh embeds apply"
        return 0
      fi
      if [ "$_act" = add ] && [ "$_had" = 1 ]; then
        echo "  ${_o} is already allowed for ${_d}."
        return 0
      fi
      _t=$(mktemp); grep -vx "custom ${_d} ${_o}" "$EMBEDS_STATE" > "$_t" || true
      [ "$_act" = add ] && echo "custom ${_d} ${_o}" >> "$_t"
      cat "$_t" > "$EMBEDS_STATE"; rm -f "$_t"
      _emb_apply ;;
    mode)
      case "${2:-}" in report|enforce) : ;; *) echo "Usage: wp-hardening.sh embeds mode report|enforce" >&2; return 1 ;; esac
      _t=$(mktemp); grep -v '^mode=' "$EMBEDS_STATE" > "$_t" || true
      echo "mode=${2}" >> "$_t"; [ "$2" = report ] && echo "report_since=$(date -u +%Y-%m-%d)" >> "$_t"
      [ "$2" = enforce ] && { grep -v '^report_since=' "$_t" > "${_t}.2"; mv "${_t}.2" "$_t"; }
      cat "$_t" > "$EMBEDS_STATE"; rm -f "$_t"
      _emb_apply ;;
    report) _emb_report "${2:-}" ;;
    apply)  _emb_apply ;;
    # For validate-wordpress.sh: one line, and the exit code says it all.
    # 0 live header matches the settings (enforced), 2 report-only mode,
    # 1 it differs, 3 it could not be read.
    check)
      _al=$(_emb_allowed | tr '\n' ' '); _cu=$(_emb_customs | awk '{print $2}' | tr '\n' ' ')
      _what=$(printf '%s%s' "$_al" "$_cu" | sed 's/ *$//'); _what="${_what:-nothing beyond the site}"
      _live=$(_emb_live)
      _hdr="Content-Security-Policy"; [ "$(_emb_mode)" = report ] && _hdr="Content-Security-Policy-Report-Only"
      [ -n "$_live" ] || { echo "could not read the live header"; return 3; }
      case "$_live" in *"${_hdr}: $(_emb_policy public)"*) : ;; *) echo "allows: ${_what}; the live header differs"; return 1 ;; esac
      if [ "$(_emb_mode)" = report ]; then
        echo "report-only since $(sed -n 's/^report_since=//p' "$EMBEDS_STATE" | tail -1); allows: ${_what}"; return 2
      fi
      echo "allows: ${_what}"; return 0 ;;
    scan) _emb_scan ;;
    *) echo "Usage: wp-hardening.sh embeds [status|scan|allow <what>|deny <what>|add <directive> <origin>|remove <directive> <origin>|mode report|enforce|report [hours]|apply] [--no-restart]" >&2; return 1 ;;
  esac
}

# ── Cross-origin headers: opener isolation and hotlink protection (10.29) ────
#
# Two headers the security header does not cover, both written into one block
# of wp-security.conf that this command owns, from /etc/wp-install/headers:
#
#   Cross-Origin-Opener-Policy: same-origin-allow-popups   (coop, on by default)
#     A page from another site that opens this one in a window or tab loses its
#     handle on it, so it cannot navigate it or read anything about it. Popups
#     this site opens itself keep theirs: a PayPal checkout or a "sign in with
#     Google" window still reports back. `same-origin` would break those.
#     With it, since 10.86: Cross-Origin-Resource-Policy: same-origin on pages
#     (text/html) only. Another site's script cannot pull a page of this site
#     into its own memory as an "image". Pictures, fonts, files and the REST API
#     do not carry it, so newsletters, link previews and embeds keep working.
#   Cross-Origin-Resource-Policy: same-site, on /wp-content/uploads/   (hotlink, off by default)
#     Browsers refuse to show the site's uploaded images and files on another
#     site's pages. Its own www and bare names are the same site. Search
#     engines and link previews fetch from their servers, not a browser page,
#     so they are not affected; a newsletter or a second site of the client's
#     on another domain that shows these images IS. Hence a setting.
#
# Neither touches the Content-Security-Policy lines (wp-hardening.sh embeds),
# and embeds leaves this block alone.
_HDR_BEGIN="# BEGIN WASP managed headers -- written by wp-hardening.sh headers; change the setting, not these lines"
_HDR_END="# END WASP managed headers"
_hdr_get() {  # key default
  _hv=$(sed -n "s/^${1}=//p" "$HEADERS_STATE" 2>/dev/null | tail -1)
  case "$_hv" in on|off) echo "$_hv" ;; *) echo "$2" ;; esac
}
_hdr_set() {  # key on|off
  mkdir -p "$(dirname "$HEADERS_STATE")"
  _t=$(mktemp); grep -v "^${1}=" "$HEADERS_STATE" > "$_t" 2>/dev/null || true
  echo "${1}=${2}" >> "$_t"; cat "$_t" > "$HEADERS_STATE"; rm -f "$_t"
}
_hdr_block() {
  echo "$_HDR_BEGIN"
  if [ "$(_hdr_get coop on)" = on ]; then
    echo 'Header always set Cross-Origin-Opener-Policy "same-origin-allow-popups"'
    echo 'Header always set Cross-Origin-Resource-Policy "same-origin" "expr=%{CONTENT_TYPE} =~ m#^text/html#"'
  fi
  if [ "$(_hdr_get hotlink off)" = on ]; then
    echo '<LocationMatch "^/wp-content/uploads/">'
    echo '    Header always set Cross-Origin-Resource-Policy "same-site"'
    echo '</LocationMatch>'
  fi
  echo "$_HDR_END"
}
# What the container serves on a path: the status line and its Cross-Origin-*
# headers, read from inside it.
_hdr_live() {
  PRUN exec --user www-data wordpress php -r '
    error_reporting(0);
    $c = stream_context_create(["http" => ["method" => "HEAD", "timeout" => 8, "follow_location" => 0, "ignore_errors" => true]]);
    @file_get_contents("http://127.0.0.1:80" . $argv[1], false, $c);
    $hdr = function_exists("http_get_last_response_headers") ? (http_get_last_response_headers() ?: []) : ($http_response_header ?? []);
    foreach ($hdr as $h) {
      if (stripos($h, "HTTP/") === 0 || stripos($h, "Cross-Origin-") === 0) { echo $h, "\n"; }
    }' "$1" 2>/dev/null
}
# 0 the live headers match the settings, 1 they differ, 3 the site did not answer.
_hdr_match() {
  _lr=$(_hdr_live /); _lu=$(_hdr_live /wp-content/uploads/)
  printf '%s' "$_lr" | grep -q '^HTTP/' && printf '%s' "$_lu" | grep -q '^HTTP/' || return 3
  _ok=0
  if [ "$(_hdr_get coop on)" = on ]; then
    printf '%s\n' "$_lr" | grep -qi '^Cross-Origin-Opener-Policy: same-origin-allow-popups' || _ok=1
    # Read only where the answer is a page: a redirect from / carries no type.
    ! printf '%s\n' "$_lr" | grep -q '^HTTP/[0-9.]* 200' || printf '%s\n' "$_lr" | grep -qi '^Cross-Origin-Resource-Policy: same-origin' || _ok=1
  else
    printf '%s\n' "$_lr" | grep -qiE '^Cross-Origin-(Opener|Resource)-Policy:' && _ok=1
  fi
  if [ "$(_hdr_get hotlink off)" = on ]; then
    printf '%s\n' "$_lu" | grep -qi '^Cross-Origin-Resource-Policy: same-site' || _ok=1
  else
    printf '%s\n' "$_lu" | grep -qi '^Cross-Origin-Resource-Policy: same-site' && _ok=1
  fi
  printf '%s\n' "$_lr" | grep -qi '^Cross-Origin-Resource-Policy: same-site' && _ok=1   # only uploads, never pages
  return "$_ok"
}
_hdr_apply() {
  [ -f "$APACHE_CONF" ] || { echo "✗  ${APACHE_CONF} not found." >&2; return 1; }
  _nb=$(grep -c '^# BEGIN WASP managed headers' "$APACHE_CONF") || _nb=0
  _ne=$(grep -c '^# END WASP managed headers' "$APACHE_CONF") || _ne=0
  if [ "$_nb" != "$_ne" ] || [ "$_nb" -gt 1 ]; then
    echo "✗  ${APACHE_CONF} has a damaged managed-headers block (${_nb} begin, ${_ne} end lines)." >&2
    echo "   Nothing was changed. Remove the block's lines by hand, then: doas wp-hardening.sh headers apply" >&2
    return 1
  fi
  _blk=$(mktemp); _hdr_block > "$_blk"
  _new=$(mktemp)
  # The block goes after the site-wide Permissions-Policy line, where the other
  # site-wide headers are; on a file without one, at the end.
  awk -v blk="$_blk" '
    /^# BEGIN WASP managed headers/ { skip = 1; next }
    skip && /^# END WASP managed headers/ { skip = 0; next }
    skip { next }
    /<LocationMatch/ { inloc = 1 }
    /<\/LocationMatch>/ { inloc = 0 }
    { print }
    !done && !inloc && /^[[:space:]]*Header[[:space:]]+always[[:space:]]+set[[:space:]]+Permissions-Policy[[:space:]]/ {
      while ((getline l < blk) > 0) print l; done = 1 }
    END { if (!done) while ((getline l < blk) > 0) print l }' "$APACHE_CONF" > "$_new"
  rm -f "$_blk"
  if cmp -s "$_new" "$APACHE_CONF"; then
    rm -f "$_new"; echo "  The file already matches these settings."
  else
    _bak="${APACHE_CONF}.bak-headers-$(date -u +%Y%m%d%H%M%S)"
    cp -p "$APACHE_CONF" "$_bak"
    # In place: the container is given this one file by inode.
    cat "$_new" > "$APACHE_CONF"; rm -f "$_new"
    if ! PRUN exec wordpress apache2ctl -t >/dev/null 2>&1; then
      cat "$_bak" > "$APACHE_CONF"
      echo "✗  Apache refused the new headers; the previous file is back. Nothing else changed." >&2
      return 1
    fi
    ls -1t "${APACHE_CONF}".bak-headers-* 2>/dev/null | tail -n +6 | while IFS= read -r _o; do rm -f "$_o"; done  # subshell-ok: one line, no counter
    echo "  ✔  Headers written (previous copy: $(basename "$_bak"))"
  fi
  if [ "${_HDR_NO_RESTART:-0}" = 1 ]; then
    echo "  Not restarted (--no-restart): the change applies at the next restart of WordPress."
    return 0
  fi
  echo "  Restarting WordPress so Apache applies it (10–20 seconds)…"
  PRUN restart wordpress >/dev/null 2>&1 || { echo "✗  podman restart wordpress failed." >&2; return 1; }
  _i=0; _mr=3
  while [ "$_i" -lt 30 ]; do
    _mr=0; _hdr_match || _mr=$?
    [ "$_mr" != 3 ] && break
    _i=$((_i + 1)); sleep 1
  done
  case "$_mr" in
    0) echo "  ✔  The site now serves them." ;;
    3) echo "  ⚠  Could not read the headers back: the site did not answer within 30 seconds." >&2; return 1 ;;
    *) echo "  ⚠  The site serves different cross-origin headers than the file holds. Another" >&2
       echo "     file may set them (an imported .htaccess):" >&2
       echo "       doas podman exec wordpress grep -rlni Cross-Origin /etc/apache2/ /var/www/html/.htaccess" >&2
       return 1 ;;
  esac
}
_hdr_status() {
  echo ""
  echo "Cross-origin headers"
  echo "━━━━━━━━━━━━━━━━━━━━"
  if [ "$(_hdr_get coop on)" = on ]; then
    echo "  Opener isolation (COOP)   on   another site that opens this one cannot reach into it;"
    echo "                                 popups this site opens (payment, sign-in) still work"
  else
    echo "  Opener isolation (COOP)   off  turn on: doas wp-hardening.sh headers coop on"
  fi
  if [ "$(_hdr_get hotlink off)" = on ]; then
    echo "  Hotlink protection (CORP) on   other sites' pages cannot show this site's uploads"
  else
    echo "  Hotlink protection (CORP) off  other sites can show this site's uploaded images"
    echo "                                 turn on: doas wp-hardening.sh headers hotlink on"
  fi
  echo ""
  _mr=0; _hdr_match || _mr=$?
  case "$_mr" in
    0) echo "  The site serves exactly this. ✔" ;;
    3) echo "  Could not read the live headers (is WordPress running?)." ;;
    *) echo "  ⚠  The site serves something else:"
       { _hdr_live /; _hdr_live /wp-content/uploads/; } | grep -i '^Cross-Origin' | sed 's/^/       /'
       grep -q '^# BEGIN WASP managed headers' "$APACHE_CONF" 2>/dev/null \
         || echo "     This VM's header file predates them."
       echo "     Apply the settings:  doas wp-hardening.sh headers apply" ;;
  esac
}
_headers() {
  _HDR_NO_RESTART=0
  _a=""; for _x in "$@"; do case "$_x" in --no-restart) _HDR_NO_RESTART=1 ;; *) _a="${_a} ${_x}" ;; esac; done
  # shellcheck disable=SC2086
  set -- $_a
  case "${1:-status}" in
    status) _hdr_status ;;
    coop|hotlink)
      case "${2:-}" in on|off) : ;; *) echo "Usage: wp-hardening.sh headers ${1} on|off" >&2; return 1 ;; esac
      _hdr_set "$1" "$2"
      if [ "$1" = hotlink ] && [ "$2" = on ]; then
        _dom=$(sed -n 's/^WP_DOMAIN=//p' "${WASP_VARS:-/etc/wp-install/vars.sh}" 2>/dev/null | tr -d "\"'" | sed 's/^www\.//')
        echo "  Hotlink protection: browsers will refuse this site's uploads on any page outside"
        echo "  ${_dom:-this domain} and its subdomains. A newsletter or another of the client's"
        echo "  sites, on a different domain, that shows these images will show them broken."
      fi
      _hdr_apply ;;
    apply) _hdr_apply ;;
    # For validate-wordpress.sh: 0 match, 1 differ, 3 unreadable.
    check)
      _what="COOP $(_hdr_get coop on), hotlink protection $(_hdr_get hotlink off)"
      _mr=0; _hdr_match || _mr=$?
      case "$_mr" in
        0) echo "${_what}"; return 0 ;;
        3) echo "could not read the live headers"; return 3 ;;
        *) echo "${_what}; the live headers differ"; return 1 ;;
      esac ;;
    *) echo "Usage: wp-hardening.sh headers [status|coop on|off|hotlink on|off|apply|check] [--no-restart]" >&2; return 1 ;;
  esac
}

# ── Security events (10.31) ──────────────────────────────────────────────────
# Structured events for a SIEM (wasp-event.sh, docs/SIEM.md).
_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wp-hardening "$_e" "$@" >/dev/null 2>&1; return 0; }
# Every command that changes what this VM lets in or out, or how it defends
# itself, is recorded with its outcome: an attacker with root weakening a
# protection is exactly what a SIEM is there to see, and so is the operator
# doing it at 3am and forgetting. Recorded by an EXIT trap, so the result is
# the command's real exit status however it ends. Arguments are recorded for
# the commands whose arguments are not secret; cti-key and cs-lapi carry a key
# and a password, so only their names are kept.
_CFG_CMD=""
case "${1:-status}" in
  enable|disable|egress-allow|egress-deny|web-allow|web-deny|security-txt|siem-allow|siem-deny)
    _CFG_CMD="$*" ;;
  cti-key|cs-lapi|smtp-repin) _CFG_CMD="$1" ;;
  crowdsec-whitelist) case "${2:-list}" in add|remove) _CFG_CMD="$*" ;; esac ;;
  admin-rule) case "${2:-show}" in strict|simple) _CFG_CMD="$*" ;; esac ;;
  remoteip-fix) case "${2:-}" in --check) ;; *) _CFG_CMD="$*" ;; esac ;;
  embeds) case "${2:-status}" in allow|deny|add|remove|mode|apply) _CFG_CMD="$*" ;; esac ;;
  headers) case "${2:-status}" in coop|hotlink|apply) _CFG_CMD="$*" ;; esac ;;
esac
_cfg_ev() {
  _r=$?
  [ -n "$_CFG_CMD" ] || return 0
  # Turning a protection off, or opening a way out, rates higher than the rest.
  case "$_CFG_CMD" in
    "disable "*|"enable uploads-php"*|"enable debug"*|egress-allow*|web-allow*|siem-allow*|"embeds allow"*|"embeds add"*|"crowdsec-whitelist add"*)
      _cs=medium ;;
    *) _cs=low ;;
  esac
  if [ "$_r" = 0 ]; then
    _ev config.change "$_cs" "wp-hardening.sh ${_CFG_CMD}" command="${_CFG_CMD%% *}" args="$_CFG_CMD" result=ok \
      by="${DOAS_USER:-${SUDO_USER:-root}}"
  else
    _ev config.change low "wp-hardening.sh ${_CFG_CMD} (failed, exit ${_r})" command="${_CFG_CMD%% *}" args="$_CFG_CMD" \
      result=fail rc="$_r" by="${DOAS_USER:-${SUDO_USER:-root}}"
  fi
  _CFG_CMD=""
}
[ -n "$_CFG_CMD" ] && trap '_cfg_ev' EXIT

case "${1:-status}" in
  embeds) shift; _embeds "$@" ;;
  headers) shift; _headers "$@" ;;

  smtp-repin)
    # Re-resolve the relay and rewrite the SMTP destination rule. Needed when a
    # hosted relay changes IP, which silently breaks mail until re-run -- the
    # known cost of pinning the destination rather than allowing any host on
    # port 587.
    #
    # The client's own SMTP server (wp-mail.sh client, transport smtp) shares
    # the rule: both servers' addresses go in the one set. Microsoft 365
    # through Graph needs nothing here; it is HTTPS through the proxy.
    _h=$(sed -n 's/^SMTP_HOST=//p' "${WASP_VARS:-/etc/wp-install/vars.sh}" 2>/dev/null | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
    _cm="${WASP_CLIENT_MAIL:-/home/wpuser/wp/secrets/client-mail.ini}"; _ch=""
    if [ -r "$_cm" ]; then
      _ct=$(sed -n 's/^[[:space:]]*transport[[:space:]]*=[[:space:]]*//p' "$_cm" | head -1 | tr -d ' \r')
      if [ "${_ct:-smtp}" = smtp ]; then
        _ch=$(sed -n 's/^[[:space:]]*host[[:space:]]*=[[:space:]]*//p' "$_cm" | head -1 | tr -d ' \r')
        case "$_ch" in *[!A-Za-z0-9.-]*) echo "✗  client-mail.ini has an invalid host: ${_ch}" >&2; exit 1 ;; esac
      fi
    fi
    [ -n "${_h}${_ch}" ] || { echo "No SMTP relay configured." >&2; exit 1; }
    _ips=""
    for _x in $_h $_ch; do
      _r=$(getent ahostsv4 "$_x" 2>/dev/null | awk '{print $1}' | sort -u | head -8)
      [ -n "$_r" ] || { echo "✗  Could not resolve ${_x}. Check DNS before re-pinning." >&2; exit 1; }
      echo "  ${_x} now resolves to: $(printf '%s' "$_r" | tr '\n' ',' | sed 's/,$//')"
      _ips="${_ips} ${_r}"
    done
    _ips=$(printf '%s\n' $_ips | sort -u | head -16 | tr '\n' ',' | sed 's/,$//')
    _nf="${WASP_NFT_FILE:-/etc/nftables.nft}"
    # A VM from before 10.77, built without a relay: its mail rule names no
    # destination, which is any host. Give it one, and the line below fills it.
    if ! grep -q 'ip daddr { [0-9.,]* } tcp dport' "$_nf" 2>/dev/null; then
      sed -i '/tcp dport { 25, 465, 587 } ct state new limit rate .* accept$/s|ip saddr 10.89.10.0/24 tcp dport|ip saddr 10.89.10.0/24 ip daddr { 0.0.0.0 } tcp dport|' "$_nf"
    fi
    grep -q 'ip daddr { [0-9.,]* } tcp dport' "$_nf" 2>/dev/null \
      || { echo "✗  ${_nf} has no SMTP destination rule to re-pin (built without a relay?)." >&2; exit 1; }
    if nft -c -f "$_nf" 2>/dev/null; then
      sed -i "s|ip daddr { [0-9.,]* } tcp dport|ip daddr { ${_ips} } tcp dport|" "$_nf"
      if nft -c -f "$_nf" 2>/dev/null && nft -f "$_nf" 2>/dev/null; then
        echo "  ✔  SMTP destination re-pinned and the ruleset reloaded."
        echo "     Verify:  doas wp-mail.sh doctor"
      else
        echo "✗  The edited ruleset did not validate — nothing was loaded." >&2
        echo "   Inspect /etc/nftables.nft before retrying." >&2
        exit 1
      fi
    else
      echo "✗  The current ruleset does not validate; refusing to edit it." >&2
      exit 1
    fi ;;

  status)      show_status ;;
  enable)      [ -n "$2" ] && enable_feature "$2"  || echo "Usage: wp-hardening.sh enable <feature>" ;;
  disable)     [ -n "$2" ] && disable_feature "$2" || echo "Usage: wp-hardening.sh disable <feature>" ;;
  restart-wp)  restart_wp ;;
  crowdsec-doctor|cs-doctor)
    # PROVE remediation end to end, rather than trusting either the console or
    # a service that merely started.
    #
    # Reported from a live VM: the CrowdSec console showed 1 log processor and
    # 0 remediation components, while the install had verified "Bouncer
    # connected to LAPI". Both can be true. The console is a dashboard that
    # syncs periodically and reflects what the enrolled engine last reported;
    # enforcement is local, and it is the local chain that decides whether an
    # attacker is actually blocked.
    #
    # So this walks the whole chain and inserts a REAL test decision, because
    # the only question that matters is "does a decision become a firewall
    # entry", and nothing short of trying it answers that.
    echo ""
    echo "CrowdSec remediation chain"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━"
    _cs_fail=0

    # What this VM was BUILT to do. Without it, every check below is answering
    # "is the local bouncer enforcing" — a question with no correct answer on a
    # VM behind a reverse proxy, where the local bouncer cannot enforce and its
    # health therefore proves nothing either way.
    _cs_mode="local"; _cs_proxy=""; _cs_lapi=""; _cs_login=""
    if [ -r /etc/wp-install/crowdsec-topology ]; then
      while IFS='=' read -r _k _v; do
        case "$_k" in
          enforcement) _cs_mode="${_v:-local}" ;;
          proxy_ip)    _cs_proxy="$_v" ;;
          lapi_url)    _cs_lapi="$_v" ;;
          lapi_login)  _cs_login="$_v" ;;
        esac
      done < /etc/wp-install/crowdsec-topology
    elif [ -r /etc/wp-install/vars.sh ]; then
      # Built before this file existed. Infer, and say that it is inferred.
      _cs_proxy=$(sed -n 's/^PROXY_IP=["'"'"']*\([^"'"'"']*\).*/\1/p' /etc/wp-install/vars.sh 2>/dev/null | head -1)
      [ -n "$_cs_proxy" ] && _cs_mode="local-inferred"
    fi

    case "$_cs_mode" in
      upstream)
        echo "  Topology:  detect here, enforce upstream at ${_cs_lapi}"
        echo "             No local bouncer by design — behind ${_cs_proxy} one"
        echo "             would ban addresses that never reach this VM." ;;
      detect-only)
        echo "  Topology:  DETECTION ONLY — nothing this VM knows of blocks."
        _cs_fail=$((_cs_fail+1)) ;;
      local-inferred)
        echo "  Topology:  no record of how this VM was built (pre-10.4 install)."
        echo "             A proxy is configured at ${_cs_proxy}, so the local"
        echo "             bouncer below very likely enforces nothing: it bans"
        echo "             real client addresses, and every packet arrives from"
        echo "             the proxy. Step 7 will still pass — it injects a"
        echo "             decision and watches nftables, which proves the"
        echo "             plumbing, not that any attacker is stopped."
        echo "             Confirm with step 8." ;;
      *)
        if [ -n "$_cs_proxy" ]; then
          echo "  Topology:  local enforcement, behind a proxy at ${_cs_proxy}."
          echo "             Only correct if that proxy preserves the client"
          echo "             source address at layer 3, or clients also reach"
          echo "             this VM directly. Otherwise see step 8."
        else
          echo "  Topology:  direct access, local enforcement. Steps below apply."
        fi ;;
    esac
    echo ""

    printf "  %-38s " "1. Engine container running"
    if podman ps --filter 'name=^crowdsec$' --filter status=running --format '{{.Names}}' 2>/dev/null | grep -qx crowdsec; then
      echo "yes"
    else
      echo "NO"; _cs_fail=$((_cs_fail+1))
      echo "     doas podman logs --tail 30 crowdsec"
    fi

    printf "  %-38s " "2. LAPI answering"
    if podman exec crowdsec cscli lapi status >/dev/null 2>&1; then echo "yes"
    else echo "NO"; _cs_fail=$((_cs_fail+1)); fi

    printf "  %-38s " "3. Bouncer registered with LAPI"
    _bl=$(podman exec crowdsec cscli bouncers list -o raw 2>/dev/null | tail -n +2)
    if [ -n "$_bl" ]; then
      echo "yes"
      printf '%s\n' "$_bl" | sed 's/^/       /'
    else
      echo "NO — nothing registered"; _cs_fail=$((_cs_fail+1))
      echo "     This is what the console reports as 0 remediation components."
    fi

    printf "  %-38s " "4. Bouncer service running"
    if [ "$_cs_mode" = "upstream" ] || [ "$_cs_mode" = "detect-only" ]; then
      # Inverted on purpose. In these modes a RUNNING local bouncer is the
      # fault, not the fix: it writes this VM's nftables full of client
      # addresses that never send it a packet, and that set is then read as
      # evidence of blocking.
      if rc-service cs-firewall-bouncer status >/dev/null 2>&1; then
        echo "RUNNING — should not be"
        echo "     This VM is not supposed to enforce. The entries it is"
        echo "     writing match no traffic and will be mistaken for"
        echo "     enforcement by anyone reading them later."
        echo "     doas rc-service cs-firewall-bouncer stop"
        echo "     doas rc-update del cs-firewall-bouncer default"
        _cs_fail=$((_cs_fail+1))
      else
        echo "absent (correct for this topology)"
      fi
    elif rc-service cs-firewall-bouncer status >/dev/null 2>&1; then echo "yes"
    else echo "NO"; _cs_fail=$((_cs_fail+1)); echo "     doas rc-service cs-firewall-bouncer restart"; fi

    printf "  %-38s " "5. Bouncer has pulled recently"
    # A registered bouncer that never pulls is the "registered but inactive"
    # state the console flags after 24h. last_pull is the field that matters.
    # Informational, NOT a failure. On a live VM this reported "NO last_pull
    # recorded" while step 7 -- an actual injected ban reaching nftables in 8
    # seconds -- passed. The field is absent until the first pull is recorded
    # and its name has varied between CrowdSec releases, so its absence proves
    # nothing. The live test is the authority; treating this as a fault meant
    # reporting "attackers may be detected and NOT blocked" about a VM that was
    # demonstrably blocking.
    _lp=$(podman exec crowdsec cscli bouncers list -o json 2>/dev/null \
          | sed -n 's/.*"last_pull": *"\([^"]*\)".*/\1/p' | head -1)
    if [ -n "$_lp" ]; then echo "yes (${_lp})"
    else echo "not recorded (see step 7 — that is the authority)"; fi

    # Does the acquisition actually SEE the login events? Every component can
    # be healthy while the first link reads the wrong file -- which is exactly
    # what happened: mu-plugin logging correctly, parser grok matching, scenario
    # valid, bouncer pulling, and no ban ever issued because the acquisition
    # watched error.log while PHP wrote php-errors.log.
    printf "  %-38s " "5b. CrowdSec sees Login Guard events"
    _acq=$(podman exec crowdsec sh -c 'cat /etc/crowdsec/acquis.yaml 2>/dev/null' 2>/dev/null)
    _phplog=$(podman exec wordpress sh -c 'ls -1 /var/log/apache2/php-errors.log 2>/dev/null' 2>/dev/null)
    if [ -n "$_phplog" ] && ! printf '%s' "$_acq" | grep -q 'php-errors.log'; then
      echo "NO"
      echo "     PHP writes login events to php-errors.log, but the acquisition"
      echo "     does not list that file. The parser and scenario will never"
      echo "     receive them, and no ban can be issued however many attempts"
      echo "     are made. Add it to /etc/crowdsec/acquis.yaml and restart."
      _cs_fail=$((_cs_fail+1))
    else
      echo "yes"
    fi

    printf "  %-38s " "6. nftables has the crowdsec set"
    if [ "$_cs_mode" = "upstream" ] || [ "$_cs_mode" = "detect-only" ]; then
      if nft list ruleset 2>/dev/null | grep -qi "crowdsec"; then
        echo "present — leftover from a local bouncer"
        echo "     Harmless in itself and misleading to read. Clear it:"
        echo "     doas nft delete table inet crowdsec"
        else echo "absent (correct for this topology)"; fi
    elif nft list ruleset 2>/dev/null | grep -qi "crowdsec"; then echo "yes"
    else echo "NO"; _cs_fail=$((_cs_fail+1))
         echo "     The bouncer creates its own set. Absent means it has never"
         echo "     successfully written a rule."; fi

    # ── The only test that actually proves it ────────────────────────────────
    echo ""
    if [ "$_cs_mode" = "upstream" ]; then
      echo "  7. Live test: does a decision reach the upstream LAPI?"
      _tip="192.0.2.222"   # TEST-NET-1, RFC 5737 — never routable, safe to ban
      podman exec crowdsec cscli decisions add --ip "$_tip" --duration 2m --reason "wasp crowdsec-doctor test" >/dev/null 2>&1
      if podman exec crowdsec cscli decisions list -o raw 2>/dev/null | grep -q "$_tip"; then
        echo "     PASS — the decision was accepted by ${_cs_lapi}."
      else
        echo "     FAIL — the decision did not appear on ${_cs_lapi}."
        echo "     Detection here is reaching nobody."
        _cs_fail=$((_cs_fail+1))
      fi
      podman exec crowdsec cscli decisions delete --ip "$_tip" >/dev/null 2>&1 || true
      echo ""
      echo "     This VM cannot prove the rest. A decision accepted by the LAPI"
      echo "     is dropped only if that host's bouncer is enforcing, and that"
      echo "     is checked there, not here:"
      echo "       on the LAPI host    cscli bouncers list     (needs a recent"
      echo "                                                   Last API pull)"
      echo "       on OPNsense         pfctl -t crowdsec_blocklists -T show"
      echo "       on a Linux bouncer  nft list set inet crowdsec crowdsec-blacklists"
      echo "     A registered bouncer is not an enforcing one — a row with no"
      echo "     Last API pull has never authenticated."
    elif [ "$_cs_mode" = "detect-only" ]; then
      echo "  7. Live test: skipped — nothing here enforces, by declaration."
      echo "     To change that:  doas wp-hardening.sh cs-lapi <url> <login> <pw>"
    else
      echo "  7. Live test: does a decision become a firewall entry?"
      _tip="192.0.2.222"   # TEST-NET-1, RFC 5737 — never routable, safe to ban
      podman exec crowdsec cscli decisions add --ip "$_tip" --duration 2m --reason "wasp crowdsec-doctor test" >/dev/null 2>&1
      _ok=0
      for _i in 1 2 3 4 5 6 7 8 9 10; do
        sleep 2
        if nft list ruleset 2>/dev/null | grep -q "$_tip"; then _ok=1; break; fi
      done
      podman exec crowdsec cscli decisions delete --ip "$_tip" >/dev/null 2>&1 || true
      if [ "$_ok" = 1 ]; then
        echo "     PASS — the ban reached nftables in ~$((_i * 2))s."
        echo "     Remediation is working regardless of what the console shows."
      else
        echo "     FAIL — a decision was added and never appeared in nftables"
        echo "     within 20s. Detection may work, but nothing is being blocked."
        _cs_fail=$((_cs_fail+1))
      fi
    fi

    # ── 8. The question steps 1-7 cannot ask ─────────────────────────────────
    # Every step above can pass on a VM where no attacker is ever blocked. Step
    # 7 injects a decision and watches the local nftables, which proves the
    # plumbing works -- and says nothing about whether traffic from a banned
    # address ever arrives here to be dropped. Behind a reverse proxy it never
    # does. This is the step that looks at that.
    if [ -n "$_cs_proxy" ]; then
      echo ""
      echo "  8. Can a local ban match real traffic?"
      _seen=$(awk '{print $1}' /home/wpuser/wp/logs/access.log 2>/dev/null \
              | grep -vxF "$_cs_proxy" | grep -cE '^[0-9]+\.' 2>/dev/null)
      _seen="${_seen:-0}"
      if [ "$_cs_mode" = "local" ] || [ "$_cs_mode" = "local-inferred" ]; then
        if [ "$_seen" -gt 0 ]; then
          echo "     YES — ${_seen} log lines from addresses other than"
          echo "     ${_cs_proxy}, so clients do reach this VM directly and a"
          echo "     local ban can drop them."
        else
          echo "     NO — every request in the access log arrived from"
          echo "     ${_cs_proxy}. A ban on a client address therefore matches"
          echo "     nothing this firewall ever sees. Steps 3-7 can all pass"
          echo "     while no attacker is slowed down at all."
          echo "     Move enforcement to where the client connection ends:"
          echo "       doas wp-hardening.sh cs-lapi <url> <login> <password>"
          _cs_fail=$((_cs_fail+1))
        fi
      else
        echo "     n/a — this VM does not enforce (see Topology)."
      fi
    fi

    echo ""
    if [ "$_cs_fail" -eq 0 ]; then
      if [ "$_cs_mode" = "upstream" ]; then
        echo "  Detection is healthy and reporting to ${_cs_lapi}."
        echo "  Whether anything is BLOCKED depends on that host's bouncer,"
        echo "  which is verified there — see the commands under step 7."
      else
        echo "  Chain is intact. If the console still shows 0 remediation"
        echo "  components, that is a console sync question, not an enforcement"
        echo "  one — it reflects what the enrolled engine last reported and can"
        echo "  lag. Re-check it after the next pull."
      fi
    else
      echo "  ${_cs_fail} problem(s) above. Attackers may be detected and NOT blocked."
      exit 1    # 10.62: it said this and exited 0, so the menu called it fine
    fi
    ;;

  cs-lapi)
    # Point this VM's agent at a central LAPI after install, or repair the
    # credentials. Exists because the install cannot always know them: the
    # machine has to be registered ON the LAPI host first, and that is often a
    # different person's job or a different sitting.
    _u="${2:-}"; _l="${3:-}"; _p="${4:-}"
    if [ -z "$_u" ] || [ -z "$_l" ] || [ -z "$_p" ]; then
      echo "Usage: wp-hardening.sh cs-lapi <lapi-url> <machine-login> <password>"
      echo ""
      echo "  Register the machine first — these run on the LAPI host, not here:"
      echo "    on the LAPI host       cscli machines add <login> --password '<pw>' -f /dev/null"
      echo "    on NPMplus (container) podman exec crowdsec cscli machines add … -f /dev/null"
      echo ""
      echo "  Then point this VM at it, e.g.:"
      echo "      doas wp-hardening.sh cs-lapi http://10.20.10.10:8080/ wp01 's3cret'"
      echo ""
      echo "  The URL must be reachable from this VM. A stock CrowdSec install"
      echo "  binds its LAPI to 127.0.0.1:8080, which is not reachable from"
      echo "  anywhere else however correct the credentials are — publishing it"
      echo "  is a change on that host, not here."
      exit 1
    fi
    _topo=/etc/wp-install/crowdsec-topology
    _proxy=""
    [ -r "$_topo" ] && _proxy=$(sed -n 's/^proxy_ip=//p' "$_topo" | head -1)

    # This VM's own egress filter, checked before anything is torn down. With
    # restricted egress, :8080 -- where nearly every LAPI listens -- is closed,
    # and the agent then fails exactly like a wrong password or a LAPI bound
    # to loopback. Opening a way out is the operator's decision, so this
    # names the command rather than running it.
    _lhp="${_u#*://}"; _lhp="${_lhp%%/*}"
    _lhost="${_lhp%%:*}"; _lport="${_lhp##*:}"
    if [ "$_lport" = "$_lhp" ]; then
      case "$_u" in https://*) _lport=443 ;; *) _lport=80 ;; esac
    fi
    if nft list chain inet filter output 2>/dev/null | grep -q "nft-egress-drop"; then
      case "$_lport" in
        80|443) : ;;
        *)
          if ! nft list set inet filter egress_extra_tcp 2>/dev/null | grep -qw "$_lport" \
             && ! nft list chain inet filter output 2>/dev/null \
                  | grep -q "ip daddr ${_lhost} tcp dport ${_lport} accept"; then
            echo "✗  This VM's egress is restricted and tcp/${_lport} is not allowed out,"
            echo "   so the agent could never reach ${_u}. Nothing has been changed."
            echo "   Allow it, then re-run this command:"
            echo "      doas wp-hardening.sh egress-allow ${_lport} tcp"
            exit 1
          fi ;;
      esac
    fi

    # Resolve the image BEFORE destroying the container that knows it.
    # Order matters: the running container's own image first (true even on a
    # VM built before the recorded file existed), then the recorded value.
    # No ":latest" fallback — this install digest-pins its images, and quietly
    # substituting a floating tag during a credential fix would throw that away
    # at the one moment nobody is thinking about image versions.
    _img=$(podman inspect --format '{{.ImageName}}' crowdsec 2>/dev/null)
    case "$_img" in ''|'<no value>') _img=$(cat /etc/wp-install/crowdsec-image 2>/dev/null) ;; esac
    if [ -z "$_img" ]; then
      echo "✗  Cannot determine which CrowdSec image this VM runs, and will not"
      echo "   guess a tag. Nothing has been changed."
      echo "   Find it with:  doas podman images | grep crowdsec"
      echo "   Record it:     echo '<image@sha256:...>' | doas tee /etc/wp-install/crowdsec-image"
      exit 1
    fi
    podman rm -f crowdsec >/dev/null 2>&1 || true
    # Re-create with the agent-only variables. Every other flag is taken from
    # the existing container's definition rather than retyped, because a
    # second copy of a 20-flag hardened run command is a copy that drifts.
    if ! podman run -d --name crowdsec --restart always --network host \
      --cap-drop ALL --cap-add DAC_OVERRIDE --cap-add SETUID --cap-add SETGID \
      --cap-add CHOWN --security-opt no-new-privileges:true --read-only \
      --tmpfs /tmp:size=32M,noexec,nosuid,nodev \
      --tmpfs /var/run:size=16M,noexec,nosuid,nodev \
      --pids-limit 100 --memory=512m --label io.containers.autoupdate=image \
      -e COLLECTIONS="crowdsecurity/apache2 crowdsecurity/wordpress crowdsecurity/linux crowdsecurity/sshd crowdsecurity/http-cve crowdsecurity/appsec-wordpress" \
      -e DISABLE_LOCAL_API=true -e LOCAL_API_URL="$_u" \
      -e AGENT_USERNAME="$_l" -e AGENT_PASSWORD="$_p" \
      -v /opt/crowdsec/config:/etc/crowdsec:rw \
      -v /opt/crowdsec/data:/var/lib/crowdsec/data:rw \
      -v /opt/crowdsec/acquis.yaml:/etc/crowdsec/acquis.yaml:ro \
      -v /home/wpuser/wp/logs:/var/log/wordpress:ro \
      -v /var/log/messages:/var/log/host/messages:ro \
      "$_img" >/dev/null 2>&1; then
      echo "✗  Could not start the agent on ${_img}. The previous container is"
      echo "   gone — check: doas podman logs crowdsec"
      exit 1
    fi
    echo "Waiting for the agent to authenticate…"
    _up=0
    for _i in 1 2 3 4 5 6 7 8 9 10 11 12; do
      sleep 5
      podman exec crowdsec cscli lapi status >/dev/null 2>&1 && { _up=1; break; }
    done
    if [ "$_up" != "1" ]; then
      echo "✗  The agent could not authenticate to ${_u}."
      echo "   On the LAPI host:   cscli machines list      (is '${_l}' there?)"
      echo "   On the LAPI host:   is it listening off 127.0.0.1?"
      echo "   From here:          nc -z -w 5 ${_lhost} ${_lport}"
      echo "   Nothing has been lost — re-run this command with corrections."
      exit 1
    fi
    mkdir -p /etc/wp-install
    {
      printf 'enforcement=upstream\n'
      printf 'proxy_ip=%s\n'   "$_proxy"
      printf 'lapi_url=%s\n'   "$_u"
      printf 'lapi_login=%s\n' "$_l"
    } > "$_topo"
    chmod 600 "$_topo"
    # The local bouncer is now actively harmful: it would fill this VM's
    # nftables with addresses no packet arrives from, and be read as proof of
    # blocking by the next person to look.
    rc-service cs-firewall-bouncer stop >/dev/null 2>&1 || true
    rc-update del cs-firewall-bouncer default >/dev/null 2>&1 || true
    nft delete table inet crowdsec >/dev/null 2>&1 || true
    echo "✔  Agent reporting to ${_u} as ${_l}"
    echo "✔  Local bouncer stopped and its nftables table removed"
    echo ""
    echo "   Enforcement now lives on that LAPI's bouncer. Confirm it there:"
    echo "     on the LAPI host     cscli bouncers list   — needs a recent"
    echo "                                                  Last API pull"
    echo "   Then re-check this VM:  doas wp-hardening.sh cs-doctor"
    echo "   If a production blocker was recorded for enforcement:"
    echo "       doas wasp-triage.sh --recheck-blockers"
    ;;

  crowdsec-whitelist)
    _WL=/opt/crowdsec/config/postoverflows/s01-whitelist/wpvm-operator.yaml
    _act="${2:-list}"; _ip="${3:-}"
    case "$_act" in
      list|"")
        echo ""
        echo "CrowdSec whitelist — addresses that are never banned"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        if [ -r "$_WL" ]; then
          sed -n 's/^    - "\(.*\)"/  • \1/p' "$_WL" | grep . || echo "  (file exists but lists nothing)"
        else
          echo "  (no whitelist configured)"
          echo ""
          echo "  A ban applies at nftables and drops SSH as well as HTTP, so an"
          echo "  admin address getting banned locks you out of the VM until you"
          echo "  use the Proxmox console."
        fi
        echo ""
        echo "  Currently banned addresses:"
        podman exec crowdsec cscli decisions list -o raw 2>/dev/null \
          | tail -n +2 | head -20 | sed 's/^/    /' || echo "    (none, or cscli unavailable)"
        echo ""
        echo "  Add:     wp-hardening.sh crowdsec-whitelist add <ip|cidr>"
        echo "  Remove:  wp-hardening.sh crowdsec-whitelist remove <ip|cidr>"
        echo "  Unban now (does not whitelist): podman exec crowdsec cscli decisions delete --ip <ip>" ;;
      add|remove)
        [ -n "$_ip" ] || { echo "Usage: wp-hardening.sh crowdsec-whitelist ${_act} <ip|cidr>" >&2; exit 1; }
        printf '%s' "$_ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}(/[0-9]{1,2})?$' \
          || { echo "✗ '${_ip}' is not a valid IPv4 address or CIDR." >&2; exit 1; }
        mkdir -p "$(dirname "$_WL")"
        if [ ! -f "$_WL" ]; then
          {
            printf 'name: ironveil/wpvm-operator-whitelist\n'
            printf 'description: "Addresses the operator declared must never be banned"\n'
            printf 'whitelist:\n'
            printf '  reason: "operator-declared address"\n'
          } > "$_WL"
        fi
        case "$_ip" in */*) _key="cidr" ;; *) _key="ip" ;; esac
        if [ "$_act" = "add" ]; then
          grep -q "\"${_ip}\"" "$_WL" && { echo "Already whitelisted: ${_ip}"; exit 0; }
          grep -q "^  ${_key}:" "$_WL" || printf '  %s:\n' "$_key" >> "$_WL"
          # Insert directly under the right key so ip: and cidr: lists stay
          # separate -- CrowdSec validates the shape and silently ignores the
          # whole file if a CIDR turns up under ip:.
          awk -v k="  ${_key}:" -v v="    - \"${_ip}\"" \
            '{print} $0==k && !d {print v; d=1}' "$_WL" > "${_WL}.tmp" && mv -f "${_WL}.tmp" "$_WL"
          echo "✔ Whitelisted ${_ip}"
          echo "  ⚠ Anything at that address can now brute-force this site without being banned."
        else
          grep -v -- "- \"${_ip}\"" "$_WL" > "${_WL}.tmp" && mv -f "${_WL}.tmp" "$_WL"
          echo "✔ Removed ${_ip} from the whitelist"
        fi
        chmod 644 "$_WL"
        # The engine reads these at start; a reload is what makes the change real.
        if podman exec crowdsec kill -HUP 1 2>/dev/null || podman restart crowdsec >/dev/null 2>&1; then
          echo "  CrowdSec reloaded — change is live."
        else
          echo "  ⚠ Could not reload CrowdSec. Apply with: podman restart crowdsec"
        fi ;;
      *) echo "Usage: wp-hardening.sh crowdsec-whitelist [list|add <ip>|remove <ip>]" >&2; exit 1 ;;
    esac ;;

  security-txt)
    # RFC 9116. A one-line file that tells a researcher who finds something
    # where to send it. Without one they either give up, post publicly, or
    # try the WHOIS address -- none of which is how you want to learn about a
    # vulnerability in a client's site.
    #
    # Flagged as missing by an external scan of a live deployment.
    . "${WASP_VARS:-/etc/wp-install/vars.sh}" 2>/dev/null || true
    _dir="${WASP_WP_HTML:-/home/wpuser/wp/html}/.well-known"; _c="${2:-}"
    # renew (cron, weekly; 10.86): the same contact, another year, once less than
    # 60 days are left. Silent, and never makes a file that was not asked for.
    if [ "$_c" = renew ]; then
      [ -f "$_dir/security.txt" ] || exit 0
      _e=$(sed -n 's/^[Ee]xpires: *\([0-9-]*\)T.*/\1/p' "$_dir/security.txt" | head -1 | tr -d -)
      [ "${_e:-0}" -lt "$(date -u -d "@$(( $(date +%s) + 60 * 86400 ))" +%Y%m%d)" ] || exit 0
      _c=$(tr -d '\r' < "$_dir/security.txt" | sed -n 's/^[Cc]ontact: *//p' | head -1)
    fi
    # Published: never an address nobody chose to publish.
    if [ -z "$_c" ]; then
      echo "Usage: wp-hardening.sh security-txt <contact-email-or-url>   (it will be PUBLIC)" >&2
      echo "       wp-hardening.sh security-txt renew" >&2
      echo "  e.g. wp-hardening.sh security-txt security@example.com" >&2
      exit 1
    fi
    case "$_c" in *[[:space:]]*) echo "✗ One address, without spaces" >&2; exit 1 ;; esac
    case "$_c" in
      https://*|mailto:*) _uri="$_c" ;;
      *@*)                _uri="mailto:${_c}" ;;
      *)                  echo "✗ Give an email address or an https:// URL" >&2; exit 1 ;;
    esac
    # Expires is required by RFC 9116 and is the field everyone forgets. A
    # stale security.txt is worse than none: it tells a researcher the contact
    # is current when it may not be.
    # An epoch offset: BusyBox date (Alpine) has no "+1 year", and the old
    # fallback wrote NOW -- a security.txt expired the moment it was written.
    _exp=$(date -u -d "@$(( $(date +%s) + 365 * 86400 ))" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || \
      { echo "✗ Could not work out the Expires date; security.txt not written" >&2; exit 1; }
    mkdir -p "$_dir"
    {
      printf 'Contact: %s\n' "$_uri"
      printf 'Expires: %s\n' "$_exp"
      printf 'Preferred-Languages: en\n'
      [ -n "${WP_DOMAIN:-}" ] && printf 'Canonical: https://%s/.well-known/security.txt\n' "$WP_DOMAIN"
    } > "$_dir/security.txt"
    chown -R 33:33 "$_dir" 2>/dev/null || true
    chmod 644 "$_dir/security.txt"
    echo "✔ Written to ${_dir}/security.txt"
    echo "  Contact : ${_uri}"
    echo "  Expires : ${_exp}  (renewed by itself each year)"
    echo ""
    echo "  Confirm it is reachable:"
    echo "    curl -s https://${WP_DOMAIN:-your-domain}/.well-known/security.txt"
    echo ""
    echo "  If it 404s, the .well-known path may be blocked by the dotfile"
    echo "  deny rule at the proxy. Add an exception ABOVE that rule:"
    echo "    location ^~ /.well-known/ { allow all; proxy_pass http://VM-IP:80; }" ;;

  nginx-snippet)
    # Prints proxy-side configuration filled in with THIS VM's actual values: a
    # snippet transcribed by hand with one of them wrong is worse than none,
    # since it looks configured.
    #
    # Rewritten in 10.59 against NPM's and NPMplus's own templates, and run in a
    # real nginx (test/test-nginx-snippet.sh). The one before it
    #   * hid the VM's security headers and re-added them at server level, where
    #     NPM's "location /" ignores add_header: the front page lost them;
    #   * printed "deny all" alone on a VM whose wp-admin is open, and a whole
    #     list on one allow line where there was more than one address;
    #   * matched every path that began with the login address.
    . "${WASP_VARS:-/etc/wp-install/vars.sh}" 2>/dev/null || true
    _vmip=$(ip -4 addr show scope global 2>/dev/null \
            | sed -n 's/.*inet \([0-9.]*\)\/.*/\1/p' | head -1)
    [ -n "$_vmip" ] || _vmip=VM_IP
    _slug="${WP_ADMIN_SLUG:-}"
    if [ -n "$_slug" ]; then _loginpath="/${_slug}"; else _loginpath="/wp-login.php"; fi
    _allow=$(printf '%s %s' "${ADMIN_CIDR:-}" "${ALLOWED_ADMIN_IP:-}" | tr ',' ' ' | tr -s ' ' '\n' | grep . | sort -u)
    _to_vm() {
      printf '    proxy_pass http://%s:80;\n' "$_vmip"
      printf '    proxy_set_header Host              $host;\n'
      printf '    proxy_set_header X-Real-IP         $remote_addr;\n'
      printf '    proxy_set_header X-Forwarded-For   $remote_addr;\n'
      printf '    proxy_set_header X-Forwarded-Proto $scheme;\n'
      printf '}\n\n'
    }
    cat <<SNIPPET

═══════════════════════════════════════════════════════════════════
 NPMplus / Nginx Proxy Manager configuration for this VM
═══════════════════════════════════════════════════════════════════

  VM address        : ${_vmip}
  wp-admin open to  : $(printf '%s' "${_allow:-everyone}" | tr '\n' ' ')
  Login path        : ${_loginpath}
  Trusted proxy     : ${PROXY_IP:-<none configured>}

  Do step 1 before step 2. Step 2 names a zone that step 1 creates, and
  without it nginx refuses the whole site.

───────────────────────────────────────────────────────────────────
 1. ONCE PER PROXY: http_top.conf
───────────────────────────────────────────────────────────────────

   NPMplus   /opt/npmplus/custom_nginx/http_top.conf   on its host
   NPM       /data/nginx/custom/http_top.conf          in its container

SNIPPET
    cat <<'SNIPPET1'
map $request_method $wplogin_limit_key {
    POST    $binary_remote_addr;
    default "";
}
limit_req_zone $wplogin_limit_key zone=wplogin:10m rate=6r/m;

 Restart the proxy, then see that it was read (it must print a line):

   docker exec npmplus nginx -T 2>/dev/null | grep 'zone=wplogin'

───────────────────────────────────────────────────────────────────
 2. THIS SITE'S PROXY HOST: the Advanced (custom Nginx) box
───────────────────────────────────────────────────────────────────

SNIPPET1
    printf '# The largest single file the VM accepts. Bigger is refused here.\n'
    printf 'client_max_body_size 64m;\n\n'
    printf '# Visitors use these two: forms, page builders, WASP'"'"'s contact form.\n'
    printf '# Without them the limit below would break the public site.\n'
    printf 'location = /wp-admin/admin-ajax.php {\n'; _to_vm
    printf 'location = /wp-admin/admin-post.php {\n'; _to_vm
    _limits() {
      if [ -n "$_allow" ]; then
        printf '%s\n' "$_allow" | sed 's/^/    allow /; s/$/;/'
        printf '    deny all;\n'
      else
        printf '    # Open to everyone, as on the VM. To limit it, add here:\n'
        printf '    #   allow 203.0.113.0/24;    (your network, one line each)\n'
        printf '    #   deny all;\n'
      fi
    }
    printf '# The login page. The limit counts sign-in attempts, not page loads.\n'
    printf 'location ~* ^/(wp-login\\.php'
    [ -n "$_slug" ] && printf '|%s(/|$)' "$_slug"
    printf ') {\n'; _limits
    printf '    limit_req zone=wplogin burst=5 nodelay;\n'
    printf '    limit_req_status 429;\n'
    _to_vm
    printf '# The admin area. No limit: uploading ten pictures is ten requests.\n'
    printf 'location ~* ^/wp-admin/ {\n'; _limits
    _to_vm
    printf '# Never needed by a visitor. The VM refuses them as well.\n'
    printf 'location = /xmlrpc.php { deny all; }\n'
    printf 'location ~* ^/(wp-config\\.php|readme\\.html|license\\.txt)$ { deny all; }\n'
    printf 'location ~* /\\.(git|env|svn|ht) { deny all; }\n'
    printf 'location ~* ^/wp-content/uploads/.*\\.(php|phtml|phar|php[0-9])$ { deny all; }\n'
    cat <<'SNIPPET2'

 Nothing here sets security headers: the VM sends them and the proxy
 passes them on. If an older version of this is in the box (it has lines
 starting proxy_hide_header and add_header), replace all of it: on NPM it
 removed them from the site's pages.

───────────────────────────────────────────────────────────────────
 3. THE BUTTONS
───────────────────────────────────────────────────────────────────

   Force SSL, HTTP/2        on
   HSTS                     on, once HTTPS works. "Subdomains" only if
                            every subdomain has HTTPS
   Websockets (NPM)         off, unless a plugin needs it
   X-Frame-Options (NPMplus)  "upstream": the VM decides
   CrowdSec AppSec (NPMplus)  refuses uploads over 10 MB. For a site that
                            takes larger ones: "Disable CrowdSec AppSec"

───────────────────────────────────────────────────────────────────
 4. CHECK, IN THIS ORDER
───────────────────────────────────────────────────────────────────

SNIPPET2
    printf ' a) From an allowed address, load %s. It must still work.\n' "$_loginpath"
    if [ -n "$_allow" ]; then
      printf ' b) From a phone with wifi off: %s says 403, and the site loads.\n' "$_loginpath"
    else printf ' b) From a phone with wifi off: the site loads.\n'; fi
    cat <<'SNIPPET3'
 c) Send yourself something through a form.
 d) On this VM:  doas wp-hardening.sh proxy-check
    It must show visitors' own addresses, never the proxy's.
 e) From your computer, the headers must arrive:
      curl -sI https://YOUR-DOMAIN/ | grep -iE 'x-frame|nosniff|referrer|content-security'

 More: the manual, chapter 9.

SNIPPET3
    ;;

  exceptions)
    # A reader for the exception log. Without one the log is write-only: a
    # governance process that records decisions and never surfaces them again
    # is a filing cabinet, not oversight. This is what a periodic review reads.
    _log=/var/log/wasp-vuln-exceptions.log
    _today=$(date -u +%Y-%m-%d)
    echo ""
    echo "Vulnerability exceptions"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━"
    if [ ! -s "$_log" ]; then
      echo "  None recorded. Every HIGH/CRITICAL finding has either been fixed"
      echo "  by an update or has blocked one — which is the intended state."
      exit 0
    fi
    _act=0; _exp=0; _soon=0
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      _when=$(printf '%s' "$line" | awk -F' \\| ' '{print $1}')
      _who=$(printf  '%s' "$line" | sed -n 's/.*who=\([^|]*\).*/\1/p' | sed 's/ *$//')
      _dig=$(printf  '%s' "$line" | sed -n 's/.*digest=\([^|]*\).*/\1/p' | sed 's/ *$//')
      _unt=$(printf  '%s' "$line" | sed -n 's/.*until=\([^|]*\).*/\1/p' | sed 's/ *$//')
      _cve=$(printf  '%s' "$line" | sed -n 's/.*cves=\([^|]*\).*/\1/p' | sed 's/ *$//')
      _rsn=$(printf  '%s' "$line" | sed -n 's/.*reason=//p')
      if [ "$_today" \> "$_unt" ]; then
        _st="EXPIRED"; _exp=$((_exp+1))
      else
        _st="active"; _act=$((_act+1))
        # 14 days is enough notice to re-argue an exception before the next
        # update run is blocked by it.
        # Epoch offset: BusyBox date has no "+14 days", and the fallback (today)
        # meant no exception was ever shown as expiring soon on Alpine.
        _warn=$(date -u -d "@$(( $(date +%s) + 14 * 86400 ))" +%Y-%m-%d 2>/dev/null || echo "$_today")
        [ "$_warn" \> "$_unt" ] && { _st="EXPIRING SOON"; _soon=$((_soon+1)); }
      fi
      echo ""
      printf '  [%s]  accepted %s by %s\n' "$_st" "${_when%T*}" "${_who:-unknown}"
      printf '    image digest : %s\n' "${_dig:-?}"
      printf '    expires      : %s\n' "${_unt:-?}"
      printf '    CVEs         : %s\n' "${_cve:-not recorded}"
      printf '    reason       : %s\n' "${_rsn:-none given}"
    done < "$_log"
    echo ""
    echo "  ────────────────────────────────────────────────────────"
    printf '  %s active, %s expiring within 14 days, %s expired\n' "$_act" "$_soon" "$_exp"
    echo ""
    echo "  An EXPIRED entry does not block anything by itself — it means the"
    echo "  next update touching that image will ask for the decision again."
    echo "  That is the intended behaviour: an exception nobody re-argues"
    echo "  should lapse rather than quietly become permanent policy."
    if [ "$_soon" -gt 0 ]; then
      echo ""
      echo "  ${_soon} exception(s) lapse within 14 days. Re-review them now,"
      echo "  rather than at the moment an update is blocked." >&2
    fi ;;

  exceptions-check)
    # Cron entry point. Silent unless something needs attention, so a weekly
    # job does not train the operator to ignore it.
    _log=/var/log/wasp-vuln-exceptions.log
    [ -s "$_log" ] || exit 0
    _today=$(date -u +%Y-%m-%d)
    _warn=$(date -u -d "@$(( $(date +%s) + 14 * 86400 ))" +%Y-%m-%d 2>/dev/null || echo "$_today")   # epoch: BusyBox-safe
    _due=$(mktemp)
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      _unt=$(printf '%s' "$line" | sed -n 's/.*until=\([^|]*\).*/\1/p' | sed 's/ *$//')
      [ -n "$_unt" ] || continue
      [ "$_today" \> "$_unt" ] && continue          # already lapsed; not news
      if [ "$_warn" \> "$_unt" ]; then
        printf '  expires %s : %s\n' "$_unt" \
          "$(printf '%s' "$line" | sed -n 's/.*reason=//p')" >> "$_due"
      fi
    done < "$_log"
    if [ -s "$_due" ]; then
      _n=$(grep -c . "$_due") || _n=0
      logger -t wasp-exceptions "${_n} vulnerability exception(s) lapse within 14 days"
      if [ -x /usr/local/bin/wp-notify.sh ]; then
        _b=$(mktemp)
        {
          printf 'Vulnerability exceptions on %s lapse within 14 days.\n\n' "$(hostname)"
          cat "$_due"
          printf '\nWhen one lapses, the next update touching that image asks for the\n'
          printf 'decision again. Re-review now rather than at the moment an update\n'
          printf 'is blocked.\n\n'
          printf 'Full detail:  wp-hardening.sh exceptions\n'
        } > "$_b"
        /usr/local/bin/wp-notify.sh wasp-vuln-exception \
          "${_n} vulnerability exception(s) expiring on $(hostname)" "$_b"
        rm -f "$_b"
      fi
    fi
    rm -f "$_due" ;;

  tls|tls-check)
    # TLS terminates at the reverse proxy, so this VM never sees its own
    # certificate — an openssl check against 127.0.0.1 would test nothing.
    # It has to go out to the public endpoint, which means it is also
    # verifying that the domain resolves and the proxy is answering.
    #
    # Worth having because a broken renewal is otherwise invisible until a
    # visitor's browser warns them, and by then it has been broken for days.
    #
    # 10.28, three gaps closed:
    #   - Only the bare domain was checked. A certificate that does not cover
    #     www, or a www host on the proxy with its own lapsed certificate,
    #     failed for everyone who typed www and nothing here noticed. Both
    #     names are checked now; a www with no DNS record is skipped, said.
    #   - Only the expiry date was read. A certificate served without its
    #     intermediate, or for the wrong name, is refused by browsers
    #     however far its expiry is. The chain and the name are verified.
    #   - A site that could not be reached exited 1 with no alert, on the
    #     one path whose job is alerting. It is retried once and then mailed.
    #   And it asks DNS, not /etc/hosts: the loopback entry WASP writes so
    #   WP-Cron keeps working (LOOPBACK_HOSTS) pointed this check at the VM
    #   itself, which has no certificate, so it failed silently every day.
    . /etc/wp-install/vars.sh 2>/dev/null || true
    command -v openssl >/dev/null 2>&1 || { echo "✗ openssl not installed: apk add openssl" >&2; exit 1; }
    if [ -n "${2:-}" ]; then
      _names="$2"
    elif [ -n "${TLS_CHECK_NAMES:-}" ]; then
      _names="$TLS_CHECK_NAMES"
    elif [ -n "${WP_DOMAIN:-}" ]; then
      _bare="${WP_DOMAIN#www.}"
      _names="$WP_DOMAIN"
      [ "$WP_DOMAIN" = "$_bare" ] && _names="$_names www.${_bare}" || _names="$_names ${_bare}"
    else
      echo "Usage: wp-hardening.sh tls [domain]" >&2; exit 1
    fi
    _primary=${_names%% *}

    # The public address of a name, from DNS. TLS_CHECK_ADDR in vars.sh sends
    # every check to one address instead (the proxy's inside address, where the
    # VLAN cannot reach the public one).
    _tls_addr() {
      [ -n "${TLS_CHECK_ADDR:-}" ] && { echo "$TLS_CHECK_ADDR"; return 0; }
      if command -v nslookup >/dev/null 2>&1; then
        _ra=$(_tls_t 10 nslookup "$1" 2>/dev/null | awk '
          /^Name:/ { n = 1; next }
          n && /^Address/ { sub(/^Address[^:]*:[ \t]*/, ""); if ($0 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/) { print; exit } }')
        [ -n "$_ra" ] && { echo "$_ra"; return 0; }
        return 1
      fi
      # No resolver tool: let openssl resolve, unless the hosts file points
      # the name at this VM.
      awk -v n="$1" '$1 ~ /^(127\.|::1$)/ { for (i = 2; i <= NF; i++) if ($i == n) f = 1 } END { exit !f }' \
        "${TLS_HOSTS_FILE:-/etc/hosts}" 2>/dev/null && return 1
      echo "$1"
    }
    _tls_t() { _tt="$1"; shift; if command -v timeout >/dev/null 2>&1; then timeout "$_tt" "$@"; else "$@"; fi; }

    # One name -> _T_STATE: ok | soon | expired | untrusted | unreachable | unresolved
    _tls_probe() {
      _T_STATE=""; _T_END=""; _T_LIFE=0; _T_DAYS=""; _T_ISS=""; _T_WHY=""; _T_ADDR=""
      _T_ADDR=$(_tls_addr "$1") || { _T_STATE=unresolved; return 0; }
      _out=$(echo | _tls_t 20 openssl s_client -servername "$1" -connect "${_T_ADDR}:${TLS_CHECK_PORT:-443}" \
               -verify_hostname "$1" ${TLS_CHECK_CAFILE:+-CAfile "$TLS_CHECK_CAFILE"} 2>&1) || true
      if ! printf '%s\n' "$_out" | grep -q 'BEGIN CERTIFICATE'; then
        _T_STATE=unreachable
        _T_WHY=$(printf '%s\n' "$_out" | grep -iE 'refused|timed out|unreachable|no route|errno|alert|handshake' | head -1 | cut -c1-120)
        return 0
      fi
      _T_END=$(printf '%s\n' "$_out" | openssl x509 -noout -enddate -dateopt iso_8601 2>/dev/null | sed 's/notAfter=//')
      [ -n "$_T_END" ] || _T_END=$(printf '%s\n' "$_out" | openssl x509 -noout -enddate 2>/dev/null | sed 's/notAfter=//')
      _T_ISS=$(printf '%s\n' "$_out" | openssl x509 -noout -issuer 2>/dev/null | sed 's/.*CN *= *//')
      _es=$(date -u -d "$(printf '%s' "$_T_END" | sed 's/Z$//')" +%s 2>/dev/null) || _es=0
      _T_DAYS=$(( ( _es - $(date -u +%s) ) / 86400 ))
      # How long the certificate was issued for decides when it is late.
      # Let's Encrypt also issues 7-day certificates, which clients renew at
      # half their life: "14 days or fewer" called every healthy one overdue,
      # every day. Late is a third of the life left for those, and otherwise
      # a quarter of it, never more than 14 days.
      _sd=$(printf '%s\n' "$_out" | openssl x509 -noout -startdate -dateopt iso_8601 2>/dev/null | sed 's/notBefore=//')
      [ -n "$_sd" ] || _sd=$(printf '%s\n' "$_out" | openssl x509 -noout -startdate 2>/dev/null | sed 's/notBefore=//')
      _ss=$(date -u -d "$(printf '%s' "$_sd" | sed 's/Z$//')" +%s 2>/dev/null) || _ss=0
      _late=$((15 * 86400))
      if [ "$_ss" -gt 0 ] && [ "$_es" -gt "$_ss" ]; then
        _life=$((_es - _ss)); _T_LIFE=$(( (_life + 43200) / 86400 ))
        if [ "$_life" -le 864000 ]; then _late=$((_life / 3))
        elif [ $((_life / 4)) -lt "$_late" ]; then _late=$((_life / 4)); fi
      fi
      _vr=$(printf '%s\n' "$_out" | sed -n 's/^ *Verify return code: \([0-9]*\) (\(.*\))/\1|\2/p' | tail -1)
      if [ "$_es" -gt 0 ] && [ "$_es" -le "$(date -u +%s)" ]; then
        _T_STATE=expired
      elif [ -n "$_vr" ] && [ "${_vr%%|*}" != 0 ]; then
        _T_STATE=untrusted; _T_WHY="${_vr#*|}"
        case "${_vr%%|*}" in
          20|21|2) _T_WHY="${_T_WHY} -- the proxy is not sending the intermediate certificate (incomplete chain)" ;;
          62)      _T_WHY="${_T_WHY} -- the certificate does not cover ${1}" ;;
          18|19)   _T_WHY="${_T_WHY} -- self-signed, not from a public authority" ;;
        esac
      elif [ "$_es" = 0 ]; then
        _T_STATE=untrusted; _T_WHY="could not read the certificate's expiry"
      elif [ $((_es - $(date -u +%s))) -lt "$_late" ]; then
        _T_STATE=soon
      else
        _T_STATE=ok
      fi
      return 0
    }
    _tls_line() {  # name -> one line saying what was found
      case "$_T_STATE" in
        ok)          printf '✔ %s day(s) left, chain and name verified (%s)' "$_T_DAYS" "${_T_ISS:-unknown issuer}" ;;
        soon)        printf '⚠ %s day(s) left -- automatic renewal is late%s' "$_T_DAYS" "$([ "$_T_LIFE" = 0 ] || printf ' for a %s-day certificate' "$_T_LIFE")" ;;
        expired)     printf '✗ EXPIRED (%s)' "$_T_END" ;;
        untrusted)   printf '✗ browsers will refuse it: %s' "$_T_WHY" ;;
        unreachable) printf '✗ could not connect to %s:%s%s' "$_T_ADDR" "${TLS_CHECK_PORT:-443}" "${_T_WHY:+ ($_T_WHY)}" ;;
        unresolved)  printf '%s' '- no DNS record from this VM; not checked' ;;
      esac
    }

    if [ "${1}" = "tls-check" ]; then
      # Cron path: silent unless it matters. A certificate that its client
      # would not have renewed yet is healthy.
      _b=$(mktemp); _bad=0; _subj=""
      for _n in $_names; do
        _tls_probe "$_n"
        if [ "$_T_STATE" = unreachable ]; then
          sleep "${TLS_RETRY_WAIT:-30}"; _tls_probe "$_n"
        fi
        case "$_T_STATE" in
          ok) continue ;;
          unresolved) [ "$_n" = "$_primary" ] || continue ;;
        esac
        _bad=$((_bad + 1))
        logger -t wasp-tls "${_n}: $(_tls_line)" 2>/dev/null || true
        case "$_T_STATE" in expired|untrusted) _tsev=high ;; soon) _tsev=medium ;; *) _tsev=low ;; esac
        _ev tls.problem "$_tsev" "${_n}: $(_tls_line)" name="$_n" state="$_T_STATE" days="${_T_DAYS:-}" \
          expires="${_T_END:-}" issuer="${_T_ISS:-}"
        printf '  %s\n    %s\n' "$_n" "$(_tls_line)" >> "$_b"
        [ -n "$_T_END" ] && printf '    expires %s, issuer %s\n' "$_T_END" "${_T_ISS:-unknown}" >> "$_b"
        [ -n "$_subj" ] || case "$_T_STATE" in
          soon)        _subj="TLS certificate for ${_n} expires in ${_T_DAYS} days" ;;
          expired)     _subj="TLS certificate for ${_n} has EXPIRED" ;;
          untrusted)   _subj="TLS certificate for ${_n} is refused by browsers" ;;
          *)           _subj="${_n} could not be reached over HTTPS from $(hostname)" ;;
        esac
      done
      if [ "$_bad" = 0 ] || [ ! -x /usr/local/bin/wp-notify.sh ]; then rm -f "$_b"; exit 0; fi
      _m=$(mktemp)
      {
        printf 'HTTPS for this site needs attention.\n\n'
        cat "$_b"
        printf '\nCertificates are renewed and served by the reverse proxy, not by\n'
        printf 'this VM. "Expires soon": automatic renewal has had time to run and\n'
        printf 'has not -- a common cause is an ACME HTTP-01 challenge blocked by a\n'
        printf 'rule denying dotfile paths (/.well-known/ begins with a dot):\n'
        printf '  curl -sI https://%s/.well-known/acme-challenge/test\n' "$_primary"
        printf '"Refused by browsers": the proxy host for that name needs the full\n'
        printf 'chain, or a certificate that covers the name.\n'
        printf '"Could not connect": tried twice, 30s apart. It may be this VM'"'"'s\n'
        printf 'own path out rather than the site -- check from a browser first.\n\n'
        printf 'Re-check:  doas wp-hardening.sh tls\n'
      } > "$_m"
      NOTIFY_COOLDOWN_HOURS=72 /usr/local/bin/wp-notify.sh wasp-tls "$_subj" "$_m"
      rm -f "$_b" "$_m"
      exit 0
    fi

    echo ""
    echo "TLS — $(echo $_names)"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    _rc=0
    for _n in $_names; do
      _tls_probe "$_n"
      printf '  %s\n    %s\n' "$_n" "$(_tls_line)"
      [ -n "$_T_END" ] && printf '    expires %s   via %s\n' "$_T_END" "$_T_ADDR"
      case "$_T_STATE" in
        ok) : ;;
        soon) [ "$_T_DAYS" -le 7 ] && _rc=2 || { [ "$_rc" -ge 1 ] || _rc=1; } ;;
        unresolved) [ "$_n" = "$_primary" ] && _rc=2 ;;
        *) _rc=2 ;;
      esac
    done
    echo ""
    echo "  Renewal is the proxy's job — this VM only observes the result."
    [ "$_rc" = 0 ] || echo "  The daily check (09:00) mails this; at most once in 72 hours."
    exit "$_rc" ;;

  disk)
    # Disk exhaustion is the classic "site stopped working overnight for no
    # apparent reason". MariaDB refuses writes, backups fail, logs stop, and
    # none of it names the disk as the cause. validate-wordpress.sh reports a
    # percentage; this shows what is actually consuming it and what can safely
    # be reclaimed.
    echo ""
    echo "Disk usage"
    echo "━━━━━━━━━━"
    df -h / | sed 's/^/  /'
    _pct=$(df -P / | awk 'NR==2{gsub("%","",$5); print $5}')
    echo ""
    echo "  Largest consumers:"
    for _d in /var/lib/containers /root/wp-db-backups /home/wpuser/wp/logs \
              /var/cache/wp-vulns /var/lib/wp-quarantine /var/log; do
      [ -d "$_d" ] && printf '    %-28s %s\n' "$_d" "$(du -sh "$_d" 2>/dev/null | cut -f1)"
    done
    echo ""
    echo "  Reclaimable:"
    _dang=$(podman images -f dangling=true -q 2>/dev/null | grep -c .) || _dang=0
    printf '    %-28s %s image(s)\n' "unreferenced container images" "$_dang"
    [ "${_dang:-0}" -gt 0 ] && printf '      doas podman image prune -f --filter dangling=true\n'
    _oldq=$(find /var/lib/wp-quarantine -maxdepth 1 -type f -mtime +30 2>/dev/null | grep -c .) || _oldq=0
    [ "${_oldq:-0}" -gt 0 ] && printf '    %-28s %s file(s)  →  wp-malware-scan.sh purge\n' "quarantine over 30 days" "$_oldq"
    echo ""
    if [ "${_pct:-0}" -ge 90 ]; then
      echo "  ✗ CRITICAL at ${_pct}%. MariaDB will refuse writes before the disk is"
      echo "    actually full, and the resulting errors will not mention disk."
      exit 2
    elif [ "${_pct:-0}" -ge 75 ]; then
      echo "  ⚠ ${_pct}% used. Act now rather than at 95% — a full disk during a"
      echo "    backup leaves you with neither space nor a backup."
      exit 1
    fi
    echo "  ${_pct}% used — healthy." ;;

  disk-check)
    # Cron entry point. Silent below the threshold; emails once above it.
    _pct=$(df -P / | awk 'NR==2{gsub("%","",$5); print $5}')
    [ "${_pct:-0}" -ge 80 ] || exit 0
    logger -t wasp-disk "root filesystem at ${_pct}%"
    [ -x /usr/local/bin/wp-notify.sh ] || exit 0
    _b=$(mktemp)
    {
      printf 'Root filesystem on %s is at %s%%.\n\n' "$(hostname)" "$_pct"
      df -h / | sed 's/^/  /'
      printf '\nWhat is using it:\n'
      for _d in /var/lib/containers /root/wp-db-backups /home/wpuser/wp/logs /var/cache/wp-vulns; do
        [ -d "$_d" ] && printf '  %-28s %s\n' "$_d" "$(du -sh "$_d" 2>/dev/null | cut -f1)"
      done
      printf '\nUsually reclaimable:\n'
      printf '  doas podman image prune -f --filter dangling=true   # old images after updates\n'
      printf '  wp-malware-scan.sh purge                       # quarantined samples\n'
      printf '  wp-hardening.sh disk                           # full breakdown\n\n'
      printf 'Acting at 80%% rather than 95%% matters: MariaDB refuses writes before\n'
      printf 'the disk is full, and a backup that runs out of space leaves you with\n'
      printf 'neither the space nor the backup.\n'
    } > "$_b"
    NOTIFY_COOLDOWN_HOURS=48 /usr/local/bin/wp-notify.sh wasp-disk \
      "Disk at ${_pct}% on $(hostname)" "$_b"
    rm -f "$_b" ;;

  lynis)
    # Reads the last audit rather than running one — a full audit takes
    # minutes and already runs weekly from cron. `lynis run` forces a fresh
    # one when that matters.
    _rep=/var/log/lynis-report.dat
    if [ "${2:-}" = "run" ]; then
      command -v lynis >/dev/null 2>&1 || { echo "✗ lynis is not installed" >&2; exit 1; }
      echo "Running an audit (this takes a few minutes)…"
      lynis audit system --quiet --logfile /var/log/lynis.log --report-file "$_rep" >/dev/null 2>&1
    fi
    [ -r "$_rep" ] || { echo "No Lynis report yet. Run: wp-hardening.sh lynis run" >&2; exit 1; }
    echo ""
    echo "Lynis audit"
    echo "━━━━━━━━━━━"
    printf '  Report age : %s day(s)\n' "$(( ( $(date +%s) - $(stat -c %Y "$_rep") ) / 86400 ))"
    _idx=$(sed -n 's/^hardening_index=//p' "$_rep" | head -1)
    printf '  Hardening index : %s / 100\n' "${_idx:-unknown}"
    echo ""
    echo "  The index is a comparison against a general-purpose server profile."
    echo "  It is a trend to watch, not a target to chase: several controls that"
    echo "  matter here — digest pinning, the internal database network, the"
    echo "  signed manifest — are invisible to it, and some of what it wants"
    echo "  would be actively wrong on a single-purpose container host."
    echo ""
    _w=$(sed -n 's/^warning\[\]=//p' "$_rep" | head -12)
    if [ -n "$_w" ]; then
      echo "  Warnings:"
      printf '%s\n' "$_w" | sed 's/^/    /'
    else
      echo "  No warnings recorded."
    fi
    echo ""
    _s=$(sed -n 's/^suggestion\[\]=//p' "$_rep" | grep -c .) || _s=0
    printf '  %s suggestion(s). Full detail: %s\n' "$_s" "$_rep"
    echo "  Exclusions and why: /etc/lynis/custom.prf" ;;

  cti-lookup)
    # Machine-readable single lookup, for other tools. Same cache and same
    # budget guard as the interactive command -- a second code path with its
    # own accounting is how a quota gets spent twice over.
    # Prints: reputation|noise|as_name|country|behaviours|false_positive
    _ip="${2:-}"
    CTI_CONF=/etc/wp-install/cti.conf
    CTI_CACHE=/var/cache/wp-cti
    _load_cti_conf "$CTI_CONF"
    CTI_MONTHLY_BUDGET="${CTI_MONTHLY_BUDGET:-120}"
    [ -n "${CTI_API_KEY:-}" ] || exit 2
    command -v jq >/dev/null 2>&1 || exit 2
    printf '%s' "$_ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || exit 2
    mkdir -p "$CTI_CACHE" 2>/dev/null; chmod 700 "$CTI_CACHE" 2>/dev/null

    _cf="${CTI_CACHE}/${_ip}.json"
    _need=1
    if [ -f "$_cf" ]; then
      _age=$(( ( $(date +%s) - $(stat -c %Y "$_cf") ) / 86400 ))
      [ "$_age" -lt 7 ] && _need=0
    fi
    if [ "$_need" = 1 ]; then
      _m=$(date -u +%Y-%m); _uf="${CTI_CACHE}/.used-${_m}"
      _used=$(cat "$_uf" 2>/dev/null || echo 0)
      [ "${_used:-0}" -ge "$CTI_MONTHLY_BUDGET" ] && exit 3   # budget spent
      _t=$(mktemp)
      _c=$(curl -sS --max-time 15 -w '%{http_code}' -H "x-api-key: ${CTI_API_KEY}" \
             -o "$_t" "https://cti.api.crowdsec.net/v2/smoke/${_ip}" 2>/dev/null || echo 000)
      echo $(( _used + 1 )) > "$_uf"
      case "$_c" in
        200) mv -f "$_t" "$_cf"; chmod 600 "$_cf" ;;
        404) rm -f "$_t"; printf 'unknown|-|-|-|not seen in CrowdSec network|no\n'; exit 0 ;;
        *)   rm -f "$_t"; exit 4 ;;
      esac
    fi
    jq -r '[
      (.reputation // "unknown"),
      ((.background_noise_score // "?") | tostring),
      (.as_name // "?"),
      (.location.country // "?"),
      ((.behaviors // []) | map(.label) | join(", ") | if . == "" then "none recorded" else . end),
      (if ((.false_positives // []) | length) > 0 then "YES" else "no" end)
    ] | join("|")' "$_cf" 2>/dev/null || exit 4 ;;

  cti-watch)
    # Cron entry point. Enriches NEW login-guard bans only, and only when the
    # operator opted in -- because at the free tier's 40/month this would
    # otherwise consume the entire budget on commodity scanners within a day.
    #
    # Login-guard bans specifically, not every CrowdSec decision: an address
    # that reached the login form and failed repeatedly is targeting THIS
    # site. An http-probing ban is background noise hitting everyone.
    CTI_CONF=/etc/wp-install/cti.conf
    CTI_CACHE=/var/cache/wp-cti
    _load_cti_conf "$CTI_CONF"
    [ "${CTI_ENRICH_BANS:-0}" = "1" ] || exit 0
    [ -n "${CTI_API_KEY:-}" ] || exit 0
    mkdir -p "$CTI_CACHE"; _seen="${CTI_CACHE}/.notified"
    touch "$_seen"; chmod 600 "$_seen"

    podman exec crowdsec cscli decisions list -o raw 2>/dev/null | tail -n +2 | \
    while IFS=, read -r _id _src _val _scen _rest; do
      case "$_val" in Ip:*) _ip="${_val#Ip:}" ;; *) continue ;; esac
      case "$_scen" in *wpvm-login*) : ;; *) continue ;; esac
      grep -qxF "$_ip" "$_seen" 2>/dev/null && continue
      printf '%s\n' "$_ip" >> "$_seen"

      _cti=$("$0" cti-lookup "$_ip" 2>/dev/null) || _cti=""
      _b=$(mktemp)
      {
        printf 'An address was banned for repeated failed logins.\n\n'
        printf '  IP       : %s\n' "$_ip"
        printf '  Scenario : %s\n' "$_scen"
        printf '  Host     : %s\n\n' "$(hostname)"
        if [ -n "$_cti" ]; then
          printf 'CrowdSec threat intelligence:\n'
          printf '%s' "$_cti" | awk -F'|' '{
            printf "  Reputation : %s\n  Noise      : %s / 10\n  Network    : %s (%s)\n  Behaviours : %s\n  False pos. : %s\n",
              $1,$2,$3,$4,$5,$6 }'
          case "$_cti" in
            *"|YES") printf '\n  ⚠ FLAGGED AS A POSSIBLE FALSE POSITIVE — a crawler, monitor or\n'
                     printf '    CDN. Confirm before treating this as an attack.\n' ;;
          esac
        else
          printf '(No CTI data — no key, quota spent, or lookup failed.)\n'
        fi
        printf '\nWhat it did HERE, which CTI cannot tell you:\n'
        printf '  wp-forensics.sh timeline --hours 48 | grep %s\n' "$_ip"
        printf '  wp-hardening.sh crowdsec-whitelist list\n'
      } > "$_b"
      [ -x /usr/local/bin/wp-notify.sh ] && \
        /usr/local/bin/wp-notify.sh wp-cti-ban "Login brute-force ban: ${_ip}" "$_b"
      rm -f "$_b"
    done
    # Keep the seen-list bounded; a ban expiring and recurring is worth
    # hearing about again eventually.
    tail -500 "$_seen" > "${_seen}.tmp" 2>/dev/null && mv -f "${_seen}.tmp" "$_seen" ;;

  cti)
    # CrowdSec CTI lookup — what is this address known for globally?
    #
    # QUOTA IS THE DESIGN CONSTRAINT. The free Community key allows
    # **40 lookups per MONTH**, and unused quota does not roll over. That is
    # roughly 1.3 per day. Older documentation and blog posts say 50 per day;
    # that figure is out of date and building against it would exhaust a
    # month of quota in an afternoon on a site with normal scanner traffic.
    #
    # So this is deliberately NOT wired into ban notifications by default. A
    # busy WordPress site bans dozens of addresses a day and every one of them
    # is a scanner; spending the entire monthly budget confirming that is a
    # poor trade. It is an operator command, used when an address actually
    # matters — the one in a malware timeline, or a repeat offender that
    # reached the login form.
    #
    # Answers are cached for 7 days. CTI describes weeks of observed
    # behaviour, so a same-week repeat lookup buys nothing and costs quota.
    _ip="${2:-}"
    CTI_CONF=/etc/wp-install/cti.conf
    CTI_CACHE=/var/cache/wp-cti
    _load_cti_conf "$CTI_CONF"
    CTI_MONTHLY_BUDGET="${CTI_MONTHLY_BUDGET:-120}"
    mkdir -p "$CTI_CACHE" 2>/dev/null || true
    chmod 700 "$CTI_CACHE" 2>/dev/null || true

    case "$_ip" in
      ""|--status)
        echo ""
        echo "CrowdSec CTI"
        echo "━━━━━━━━━━━━"
        if [ -z "${CTI_API_KEY:-}" ]; then
          echo "  Not configured."
          echo ""
          echo "  A free Community key gives 40 lookups per MONTH (not per day —"
          echo "  older docs say otherwise). Enough for investigating addresses"
          echo "  that matter; not enough to enrich routine bans, which is why"
          echo "  nothing here does that automatically."
          echo ""
          echo "  Generate one in the CrowdSec Console under Settings -> CTI API"
          echo "  Keys, then:  wp-hardening.sh cti-key <key>"
          exit 0
        fi
        _m=$(date -u +%Y-%m)
        _used=$(cat "${CTI_CACHE}/.used-${_m}" 2>/dev/null || echo 0)
        printf '  Key        : configured (%s chars)\n' "${#CTI_API_KEY}"
        printf '  This month : %s of %s lookups used\n' "$_used" "$CTI_MONTHLY_BUDGET"
          _cached=$(ls -1 "$CTI_CACHE"/*.json 2>/dev/null | grep -c .) || _cached=0
          printf '  Cached     : %s address(es), 7-day life\n' "$_cached"
        echo ""
        echo "  Look one up:  wp-hardening.sh cti <ip>"
        exit 0 ;;
    esac

    printf '%s' "$_ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' \
      || { echo "✗ '${_ip}' is not an IPv4 address" >&2; exit 1; }
    [ -n "${CTI_API_KEY:-}" ] || { echo "✗ No CTI key. wp-hardening.sh cti-key <key>" >&2; exit 1; }
    command -v jq >/dev/null 2>&1 || { echo "✗ jq required: apk add jq" >&2; exit 1; }

    _cf="${CTI_CACHE}/${_ip}.json"
    _fresh=0
    if [ -f "$_cf" ]; then
      _age=$(( ( $(date +%s) - $(stat -c %Y "$_cf") ) / 86400 ))
      [ "$_age" -lt 7 ] && _fresh=1
    fi

    if [ "$_fresh" = 0 ]; then
      _m=$(date -u +%Y-%m)
      _uf="${CTI_CACHE}/.used-${_m}"
      _used=$(cat "$_uf" 2>/dev/null || echo 0)
      # Refuse rather than exhaust. Discovering the budget is gone at the
      # moment an address actually matters is the failure worth avoiding.
      if [ "${_used:-0}" -ge "$CTI_MONTHLY_BUDGET" ]; then
        echo "✗ Monthly CTI budget spent (${_used}/${CTI_MONTHLY_BUDGET})." >&2
        echo "  It resets on the 1st and does not roll over." >&2
        [ -f "$_cf" ] && echo "  A cached answer from $(date -u -d "@$(stat -c %Y "$_cf")" '+%Y-%m-%d') exists — showing it." >&2
        [ -f "$_cf" ] || exit 1
      else
        _tmp=$(mktemp)
        _code=$(curl -sS --max-time 20 -w '%{http_code}' \
                  -H "x-api-key: ${CTI_API_KEY}" \
                  -o "$_tmp" "https://cti.api.crowdsec.net/v2/smoke/${_ip}" 2>/dev/null || echo 000)
        case "$_code" in
          200) mv -f "$_tmp" "$_cf"; chmod 600 "$_cf"
               echo $(( _used + 1 )) > "$_uf"
               _used=$(( _used + 1 )) ;;
          404) rm -f "$_tmp"
               echo "  ${_ip} is not in CrowdSec's database."
               echo "  That is meaningful: it has not been seen attacking anyone in"
               echo "  their network. Not proof of innocence, but it does mean this"
               echo "  is not a known mass-scanner."
               echo $(( _used + 1 )) > "$_uf"
               exit 0 ;;
          429) rm -f "$_tmp"; echo "✗ CrowdSec rate-limited the request (429). Quota may be exhausted." >&2; exit 1 ;;
          403|401) rm -f "$_tmp"; echo "✗ Key rejected (HTTP ${_code}). Check it in the Console." >&2; exit 1 ;;
          *)   rm -f "$_tmp"; echo "✗ Lookup failed (HTTP ${_code})." >&2; exit 1 ;;
        esac
      fi
    fi

    [ -s "$_cf" ] || { echo "✗ No data for ${_ip}" >&2; exit 1; }
    echo ""
    echo "CTI — ${_ip}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    [ "$_fresh" = 1 ] && echo "  (cached $(date -u -d "@$(stat -c %Y "$_cf")" '+%Y-%m-%d') — no quota used)"
    jq -r '
      "  Reputation   : \(.reputation // "unknown")",
      "  Confidence   : \(.confidence // "unknown")",
      "  Network      : \(.as_name // "?") (\(.location.country // "?"))",
      "  Range        : \(.ip_range // "?")  range score \(.ip_range_score // "?")",
      "  Noise score  : \(.background_noise_score // "?") / 10   (10 = hits everyone constantly)",
      "  First seen   : \(.history.first_seen // "?")",
      "  Last seen    : \(.history.last_seen // "?")",
      "",
      "  Behaviours   : \((.behaviors // []) | map(.label) | join(", ") | if . == "" then "none recorded" else . end)",
      "  Top attacks  : \((.attack_details // []) | map(.name) | .[0:6] | join(", ") | if . == "" then "none recorded" else . end)",
      "  Targets      : \((.target_countries // {}) | to_entries | sort_by(-.value) | .[0:5] | map("\(.key) \(.value)%") | join(", "))",
      "  False pos.   : \((.false_positives // []) | join(", ") | if . == "" then "none flagged" else . end)"
    ' "$_cf" 2>/dev/null || { echo "  Could not parse the response."; exit 1; }
    echo ""
    _fp=$(jq -r '(.false_positives // []) | length' "$_cf" 2>/dev/null || echo 0)
    if [ "${_fp:-0}" -gt 0 ]; then
      echo "  ⚠ Flagged as a possible FALSE POSITIVE — a search engine crawler,"
      echo "    monitoring service or CDN. Check before banning it permanently."
    fi
    echo "  This describes what the address does GLOBALLY, across CrowdSec's"
    echo "  network. It does not tell you what it did to this site — for that:"
    echo "    wp-forensics.sh timeline --hours 48 | grep ${_ip}" ;;

  cti-key)
    _k="${2:-}"
    [ -n "$_k" ] || { echo "Usage: wp-hardening.sh cti-key <key>" >&2; exit 1; }
    mkdir -p /etc/wp-install
    { printf 'CTI_API_KEY=%s\n' "$_k"
      printf 'CTI_MONTHLY_BUDGET=%s\n' "${3:-40}"; } > /etc/wp-install/cti.conf
    chmod 600 /etc/wp-install/cti.conf
    echo "✔ CTI key stored (0600, root-only)"
    echo "  Budget set to ${3:-40} lookups/month — the Community free tier."
    echo "  If you have a paid key, pass the real figure:"
    echo "    wp-hardening.sh cti-key <key> 5000"
    echo ""
    echo "  Test it:  wp-hardening.sh cti 45.148.10.62" ;;

  web-list|web-allow|web-deny)
    # WEB_CIDR restricts who may open a TCP connection to 80/443 at all.
    # It is deliberately separate from the wp-admin rule, which decides who
    # may reach the admin PATHS once connected.
    #
    # The useful configuration is both: the proxy, so external visitors are
    # funnelled through it, PLUS the operator's own addresses, so admin work
    # can go direct to the VM. Direct access has no proxy in the path, so it
    # does not depend on mod_remoteip substituting anything — which is the
    # fragile part, and the one that produces a 403 when it breaks.
    . /etc/wp-install/vars.sh 2>/dev/null || true
    _act="${1}"; _ip="${2:-}"
    _nft=/etc/nftables.nft

    case "$_act" in
      web-list)
        echo ""
        echo "Who may connect to ports 80/443"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        if [ -z "${WEB_CIDR:-}" ]; then
          echo "  ANY source. External visitors can reach this VM directly,"
          echo "  bypassing the proxy and whatever it enforces."
        else
          printf '%s' "$WEB_CIDR" | tr ',' '\n' | sed 's/^/  • /'
          echo ""
          printf '  Proxy configured : %s\n' "${PROXY_IP:-none}"
          case ",${WEB_CIDR}," in
            *",${PROXY_IP:-__none__},"*) echo "  ✔ The proxy is allowed — normal visitors can reach the site." ;;
            *) echo "  ✗ The proxy (${PROXY_IP:-?}) is NOT in this list. Visitors cannot" ;;
          esac
          echo ""
          echo "  wp-admin additionally requires the CLIENT address to match:"
          printf '    %s %s\n' "${ADMIN_CIDR:-none}" "${ALLOWED_ADMIN_IP:-}"
          echo "    Reaching the VM directly from one of those is the reliable"
          echo "    way in: no proxy means no X-Forwarded-For to get wrong."
        fi
        echo ""
        echo "  Live rule:"
        nft list ruleset 2>/dev/null | grep -E "tcp dport \{ 80, 443 \}" | sed 's/^/    /'
        echo ""
        echo "  Add:  wp-hardening.sh web-allow <ip|cidr>"
        echo "  Drop: wp-hardening.sh web-deny  <ip|cidr>" ;;

      web-allow|web-deny)
        [ -n "$_ip" ] || { echo "Usage: wp-hardening.sh ${_act} <ip|cidr>" >&2; exit 1; }
        printf '%s' "$_ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}(/[0-9]{1,2})?$' \
          || { echo "✗ '${_ip}' is not a valid IPv4 address or CIDR." >&2; exit 1; }
        [ -w "$_nft" ] || { echo "✗ Cannot write ${_nft}" >&2; exit 1; }

        # 10.61: on a VM with no list the address was written down, reported as
        # allowed and enforced nowhere, and the next check failed. A first entry
        # could only mean shutting everybody else out, which is not "allow".
        if [ -z "${WEB_CIDR:-}" ]; then
          echo "Nothing to do: this VM has no list, so anyone can already reach the site on 80/443."
          echo "  (wp-admin has a list of its own: wp-hardening.sh admin-rule)"
          exit 0
        fi
        _new="$WEB_CIDR"
        if [ "$_act" = "web-allow" ]; then
          case ",${WEB_CIDR}," in
            *",${_ip},"*) echo "Already allowed: ${_ip}"; exit 0 ;;
          esac
          _new="${WEB_CIDR:+${WEB_CIDR},}${_ip}"
        else
          # Removing the proxy would take the site offline for every visitor.
          if [ "$_ip" = "${PROXY_IP:-}" ]; then
            echo "✗ That is the reverse proxy address. Removing it stops every" >&2
            echo "  visitor reaching the site, not just you." >&2
            exit 1
          fi
          _new=$(printf '%s' "$WEB_CIDR" | tr ',' '\n' | grep -vxF "$_ip" | paste -sd, -)
        fi

        # mktemp, not a fixed /tmp name: this runs as root and a predictable
        # path is one a local user can pre-create as a symlink.
        _NFTERR=$(mktemp) || exit 1
        _nbak="${_nft}.bak-$(date -u +%Y%m%d%H%M%S)-$$"   # restored by name below (10.29)
        cp "$_nft" "$_nbak"
        # Both places: the input rule and the forward rule. Editing only one
        # leaves the two disagreeing, and the forward rule is the one that
        # actually decides for a published container port.
        # The input rule holds WEB_CIDR AND the proxy (lib/03's WEB_RULE), so
        # matching "{ ${WEB_CIDR} }" found nothing whenever a proxy was set --
        # every installed VM -- and only the forward rule changed (10.52). It
        # is rewritten whole now: the new list plus the proxy, once each.
        _inset=$(printf '%s,%s' "$_new" "${PROXY_IP:-}" | tr ',' '\n' | sed 's/[[:space:]]//g; /^$/d' \
                 | awk '!s[$0]++' | paste -sd, - | sed 's/,/, /g')
        sed -i "s|ip saddr { [^}]* } tcp dport { 80, 443 } accept|ip saddr { ${_inset} } tcp dport { 80, 443 } accept|" "$_nft"
        sed -i "s|ip saddr != { ${WEB_CIDR}, 127.0.0.0/8, 10.89.0.0/16 }|ip saddr != { ${_new}, 127.0.0.0/8, 10.89.0.0/16 }|g" "$_nft"
        sed -i "s|^WEB_CIDR=.*|WEB_CIDR='${_new}'|" /etc/wp-install/vars.sh 2>/dev/null || true

        if nft -c -f "$_nft" 2>"$_NFTERR"; then
          nft -f "$_nft" && echo "✔ Web access now: ${_new}"
          echo "  Rule reloaded. Verify: wp-hardening.sh web-list"
        else
          echo "✗ The edited ruleset does NOT parse — nothing was applied." >&2
          sed 's/^/    /' "$_NFTERR" >&2
          cp "$_nbak" "$_nft"
          echo "  Restored the previous ruleset." >&2
          exit 1
        fi
        rm -f "$_NFTERR" ;;
    esac ;;

  admin-rule)
    # Switch the wp-admin/wp-login authorization rule between two forms,
    # live, without reinstalling. Exists because the fail-closed form uses
    # `Require not ip`, and if that turns out to be what returns 503 on this
    # Apache build there needs to be a way back that does not involve
    # rebuilding the VM.
    _conf=/home/wpuser/wp/apache-conf/wp-security.conf
    . /etc/wp-install/vars.sh 2>/dev/null || true
    _mode="${2:-show}"
    [ -r "$_conf" ] || { echo "✗ ${_conf} not found" >&2; exit 1; }

    case "$_mode" in
      show|"")
        echo ""
        echo "wp-admin authorization rule"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        if grep -q "Require not ip" "$_conf"; then
          echo "  Mode: STRICT (fail-closed)"
          echo "    Denies the proxy's own address, so a mod_remoteip failure"
          echo "    produces 403 instead of allowing everyone."
        else
          echo "  Mode: SIMPLE (allow-list only)"
          echo "    ⚠ If ${PROXY_IP:-the proxy} is inside ${ADMIN_CIDR:-the admin range},"
          echo "      a mod_remoteip failure would ALLOW every request rather than"
          echo "      deny them — silently."
        fi
        echo ""
        sed -n '/<Files "wp-login.php">/,/<\/Files>/p' "$_conf" | sed 's/^/    /'
        echo ""
        echo "  Switch:  wp-hardening.sh admin-rule strict|simple"
        echo "  Then:    podman restart wordpress" ;;

      simple)
        # Strip the RequireAll wrapper, leaving the positive allow-list.
        cp "$_conf" "${_conf}.bak-$(date -u +%Y%m%d%H%M%S)"
        awk '
          /<RequireAll>/     { inall=1; next }
          /<\/RequireAll>/   { inall=0; next }
          /Require not ip/   { next }
          /<RequireAny>/     { if (inall) next }
          /<\/RequireAny>/   { if (inall) next }
          { print }
        ' "$_conf" > "${_conf}.new" && mv -f "${_conf}.new" "$_conf"
        echo "✔ Switched to SIMPLE. Backup kept alongside the original."
        echo "  ⚠ This restores the fail-OPEN behaviour: if mod_remoteip stops"
        echo "    substituting the client address and your proxy sits inside the"
        echo "    admin range, everyone is allowed. Use it to isolate a 503, not"
        echo "    as a resting state."
        echo "  doas podman restart wordpress" ;;

      strict)
        grep -q "Require not ip" "$_conf" && { echo "Already strict."; exit 0; }
        [ -n "${PROXY_IP:-}" ] || { echo "✗ No PROXY_IP configured; strict mode has nothing to deny." >&2; exit 1; }
        cp "$_conf" "${_conf}.bak-$(date -u +%Y%m%d%H%M%S)"
        awk -v proxy="$PROXY_IP" '
          /Require ip/ && !done {
            print "    <RequireAll>"
            print "        Require not ip " proxy
            print "        <RequireAny>"
            buf = 1
          }
          /Require ip/ { print "    " $0; next }
          buf && !/Require ip/ {
            print "        </RequireAny>"
            print "    </RequireAll>"
            buf = 0; done = 1
          }
          { print }
        ' "$_conf" > "${_conf}.new" && mv -f "${_conf}.new" "$_conf"
        echo "✔ Switched to STRICT. Backup kept alongside the original."
        echo "  doas podman exec wordpress apache2ctl configtest   # check BEFORE restarting"
        echo "  doas podman restart wordpress" ;;

      *) echo "Usage: wp-hardening.sh admin-rule [show|strict|simple]" >&2; exit 1 ;;
    esac ;;

  remoteip-fix)
    # Repairs a VM provisioned by 10.14 or earlier, whose wp-admin returns
    # Apache's 403 to an administrator who arrives through the proxy from a
    # PRIVATE address (LAN, or an overlay such as NetBird masquerading onto it).
    #
    # Those versions declared the proxy with RemoteIPTrustedProxy, which
    # discards private X-Forwarded-For values ("appears to be a private IP or
    # nonsensical. Ignored"), so Apache kept the proxy as the client and the
    # `Require not ip <proxy>` guard denied it. They also wrote the same
    # directive into a SECOND mounted file, mods-enabled/remoteip.conf -- and
    # mod_remoteip's proxy lists append, so correcting one file alone changed
    # nothing.
    #
    # The repair: wp-security.conf declares RemoteIPInternalProxy <PROXY_IP>
    # (one literal address -- TRUST-COUNT is unchanged), and the mods-enabled
    # file becomes a directive-free mask. Both are bind-mounted, so they are
    # rewritten IN PLACE (`cat tmp > file`): sed -i or mv replaces the inode
    # and the running container keeps reading the old file.
    #
    # 10.21: a THIRD source. The WordPress image ships its own
    # conf-enabled/remoteip.conf declaring 10/8, 172.16/12 and 192.168/16 as
    # internal proxies -- Apache then takes X-Forwarded-For from ANY private
    # address, not only PROXY_IP. VMs provisioned from 10.6 mount an empty file
    # over it, recorded in wp-run-extra.env so every path that recreates the
    # container keeps it. A VM provisioned earlier has neither, and the two-file
    # repair above passed on one (a 10.4 VM upgraded to 10.20) while Apache
    # still read all three ranges. So this now also records the mount, and
    # disables the image's file in the running container until the next rebuild
    # applies the mount. The live check asks Apache which files it loads,
    # instead of searching /etc/apache2, where the disabled original still sits
    # in conf-available.
    #
    #   remoteip-fix           repair, configtest, restart, verify
    #   remoteip-fix --check   report only; exit 1 if a repair is needed
    _rf_sec="${WASP_RF_SEC:-$APACHE_CONF}"
    _rf_mask="${WASP_RF_MASK:-/home/wpuser/wp/apache-mods/remoteip.conf}"
    _rf_env="${WASP_RF_ENV:-/etc/wp-install/wp-run-extra.env}"
    _rf_imask="${WASP_RF_IMGMASK:-/home/wpuser/wp/apache-conf/remoteip-masked.conf}"
    _rf_imgc=/etc/apache2/conf-enabled/remoteip.conf
    _rf_mount="${_rf_imask}:${_rf_imgc}:ro"
    _rf_check=0; [ "${2:-}" = "--check" ] && _rf_check=1
    echo ""
    echo "mod_remoteip declaration"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━"
    if [ -z "${PROXY_IP:-}" ]; then
      echo "  No PROXY_IP configured — mod_remoteip is not used. Nothing to do."
      exit 0
    fi
    case "$PROXY_IP" in
      */*|*,*|*[[:space:]]*)
        echo "  ✗  PROXY_IP is '${PROXY_IP}' — a range or a list. The trusted proxy" >&2
        echo "     must be ONE literal address; refusing to write it." >&2
        exit 1 ;;
    esac
    echo "$PROXY_IP" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || {
      echo "  ✗  PROXY_IP is '${PROXY_IP}', not an IPv4 address. Refusing." >&2; exit 1; }
    [ -f "$_rf_sec" ] || { echo "  ✗  ${_rf_sec} not found." >&2; exit 1; }
    _rf_re=$(printf '%s' "$PROXY_IP" | sed 's/\./\\./g')
    _rf_legacy=0; _rf_maskdir=0; _rf_have=0
    grep -qE '^[[:space:]]*RemoteIPTrustedProxy[[:space:]]' "$_rf_sec" && _rf_legacy=1
    grep -qE "^[[:space:]]*RemoteIPInternalProxy[[:space:]]+${_rf_re}[[:space:]]*\$" "$_rf_sec" && _rf_have=1
    [ -f "$_rf_mask" ] && grep -qE '^[[:space:]]*RemoteIP' "$_rf_mask" && _rf_maskdir=1
    # Anything other than the one expected declaration is not something to
    # rewrite by guessing: a hand-added range is exactly what TRUST-COUNT
    # exists to refuse, and silently keeping or dropping it are both wrong.
    _rf_other=$(grep -E '^[[:space:]]*RemoteIP(Internal|Trusted)Proxy[[:space:]]' "$_rf_sec" \
      | grep -vE "^[[:space:]]*RemoteIP(Internal|Trusted)Proxy[[:space:]]+${_rf_re}[[:space:]]*\$" || true)
    if [ -n "$_rf_other" ]; then
      echo "  ✗  ${_rf_sec} declares a proxy other than ${PROXY_IP}:" >&2
      printf '       %s\n' "$_rf_other" >&2
      echo "     The trusted proxy must be one literal address, the one in PROXY_IP." >&2
      echo "     Correct it by hand, then re-run this." >&2
      exit 1
    fi
    # The image's file: live if the running container reads directives from it
    # (-s: once masked it is an empty file; once disabled it is gone). An exec
    # that fails -- container stopped -- reads as "not live", and the env check
    # below still catches a VM that lacks the mount.
    _rf_img=0; _rf_envneed=0; _rf_noenv=0
    PRUN exec wordpress test -s "$_rf_imgc" >/dev/null 2>&1 && _rf_img=1
    if [ -f "$_rf_env" ]; then
      grep -qF -- "$_rf_mount" "$_rf_env" || _rf_envneed=1
    else
      _rf_noenv=1
    fi
    if [ "$_rf_legacy" = 0 ] && [ "$_rf_maskdir" = 0 ] && [ "$_rf_have" = 1 ] \
       && [ "$_rf_img" = 0 ] && [ "$_rf_envneed" = 0 ]; then
      echo "  ✔  RemoteIPInternalProxy ${PROXY_IP}, declared once. Nothing to repair."
      [ "$_rf_noenv" = 1 ] && echo "  ⚠  ${_rf_env} is missing: if the image's ${_rf_imgc} returns on a rebuild, nothing masks it."
      exit 0
    fi
    if [ "$_rf_legacy" = 0 ] && [ "$_rf_have" = 0 ]; then
      echo "  ✗  ${_rf_sec} has no mod_remoteip proxy declaration at all." >&2
      echo "     This is not the 10.14 shape; it was edited or never generated." >&2
      echo "     Expected the line:  RemoteIPInternalProxy ${PROXY_IP}" >&2
      exit 1
    fi
    [ "$_rf_legacy" = 1 ] && echo "  ⚠  wp-security.conf uses RemoteIPTrustedProxy (discards private client addresses)"
    [ "$_rf_maskdir" = 1 ] && echo "  ⚠  ${_rf_mask} still configures mod_remoteip (a second declaration)"
    if [ "$_rf_legacy" = 1 ] || [ "$_rf_maskdir" = 1 ]; then
      echo "     Symptom: wp-admin returns Apache's 403 to an administrator arriving"
      echo "     through ${PROXY_IP} from a LAN or overlay (e.g. NetBird) address."
    fi
    if [ "$_rf_img" = 1 ]; then
      echo "  ⚠  The image's own ${_rf_imgc} is live: it declares 10/8, 172.16/12"
      echo "     and 192.168/16 as proxies, so Apache takes X-Forwarded-For from ANY"
      echo "     private address, not only ${PROXY_IP}."
    fi
    [ "$_rf_envneed" = 1 ] && echo "  ⚠  ${_rf_env} does not mount the mask over it, so it returns on every rebuild"
    [ "$_rf_noenv" = 1 ] && echo "  ⚠  ${_rf_env} is missing (a VM provisioned before it existed)"
    if [ "$_rf_check" = 1 ]; then
      echo "     Repair:  doas wp-hardening.sh remoteip-fix"
      exit 1
    fi
    _rf_tmp=$(mktemp) || exit 1
    _rf_bsec=$(mktemp) || exit 1
    _rf_bmask=$(mktemp) || exit 1
    _rf_benv=$(mktemp) || exit 1
    cat "$_rf_sec" > "$_rf_bsec"
    [ -f "$_rf_mask" ] && cat "$_rf_mask" > "$_rf_bmask"
    [ -f "$_rf_env" ] && cat "$_rf_env" > "$_rf_benv"
    _rf_imgrm=0; _rf_imadd=0
    _rf_restore() {
      cat "$_rf_bsec" > "$_rf_sec"
      [ -f "$_rf_mask" ] && cat "$_rf_bmask" > "$_rf_mask"
      [ -f "$_rf_env" ] && cat "$_rf_benv" > "$_rf_env"
      [ "$_rf_imadd" = 1 ] && rm -f "$_rf_imask"
      # Debian's a2enconf link, as the image ships it.
      [ "$_rf_imgrm" = 1 ] && PRUN exec wordpress ln -s ../conf-available/remoteip.conf "$_rf_imgc" >/dev/null 2>&1
      rm -f "$_rf_tmp" "$_rf_bsec" "$_rf_bmask" "$_rf_benv"
    }
    sed "s/^\([[:space:]]*\)RemoteIPTrustedProxy[[:space:]][[:space:]]*${_rf_re}[[:space:]]*\$/\1RemoteIPInternalProxy ${PROXY_IP}/" \
      "$_rf_sec" > "$_rf_tmp"
    # In place: these files are bind-mounted into the container.
    cat "$_rf_tmp" > "$_rf_sec"
    [ -f "$_rf_mask" ] && \
      printf '# masked: mod_remoteip is configured in conf-enabled/wp-security.conf\n' > "$_rf_mask"
    if grep -qE '^[[:space:]]*RemoteIPTrustedProxy[[:space:]]' "$_rf_sec"; then
      _rf_restore
      echo "  ✗  RemoteIPTrustedProxy is still present after the rewrite. Restored the" >&2
      echo "     original files; nothing changed." >&2
      exit 1
    fi
    echo "  ✔  wp-security.conf: RemoteIPInternalProxy ${PROXY_IP}"
    [ -f "$_rf_mask" ] && echo "  ✔  ${_rf_mask}: masked (no directives)"
    # The mask over the image's file: recorded once, in the one list the GeoIP
    # rebuild, the OpenRC service and update.sh all read. Appended as its own
    # line: the file is sourced, so it extends whatever the install recorded.
    if [ "$_rf_envneed" = 1 ]; then
      if [ ! -e "$_rf_imask" ]; then
        : > "$_rf_imask" && chmod 0644 "$_rf_imask" && _rf_imadd=1
      fi
      printf 'WP_EXTRA_VOLS="${WP_EXTRA_VOLS} -v %s"\n' "$_rf_mount" >> "$_rf_env"
      echo "  ✔  ${_rf_env}: the image's remoteip.conf is masked from the next rebuild on"
    fi
    if [ "$_rf_img" = 1 ]; then
      if PRUN exec wordpress rm -f "$_rf_imgc" >/dev/null 2>&1; then
        _rf_imgrm=1
        echo "  ✔  The image's remoteip.conf is disabled in the running container"
      else
        _rf_restore
        echo "  ✗  Could not disable ${_rf_imgc} in the container. Restored the" >&2
        echo "     original files; nothing was restarted." >&2
        exit 1
      fi
    fi
    _rf_ct=$(PRUN exec wordpress apache2ctl configtest 2>&1) || {
      _rf_restore
      echo "  ✗  apache2ctl configtest failed. Restored the original files; nothing" >&2
      echo "     was restarted." >&2
      printf '%s\n' "$_rf_ct" | sed 's/^/       /' >&2
      exit 1; }
    echo "  ✔  apache2ctl configtest: Syntax OK"
    rm -f "$_rf_tmp" "$_rf_bsec" "$_rf_bmask" "$_rf_benv"
    PRUN restart wordpress >/dev/null 2>&1 || {
      echo "  ✗  podman restart wordpress failed. The files are repaired; start the" >&2
      echo "     container: rc-service wp-container restart" >&2
      exit 1; }
    echo "  ✔  WordPress restarted"
    # Ask the running container what Apache actually reads: the only evidence
    # that matters, since the 10.14 field fix looked right on disk and did not
    # take effect. The files Apache loads, from Apache itself -- not a search of
    # /etc/apache2, which also finds conf-available copies nothing includes.
    _rf_live=$(PRUN exec wordpress sh -c \
      'apache2ctl -t -D DUMP_INCLUDES 2>/dev/null | sed -n "s/^[[:space:]]*([0-9*]*)[[:space:]]*//p" | while read -r f; do grep -hE "^[[:space:]]*RemoteIP(Internal|Trusted)Proxy[[:space:]]" "$f" 2>/dev/null; done' \
      2>/dev/null | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | sort -u)
    if [ "$_rf_live" = "RemoteIPInternalProxy ${PROXY_IP}" ]; then
      echo "  ✔  Live: Apache reads exactly one declaration, RemoteIPInternalProxy ${PROXY_IP}"
    else
      echo "  ⚠  Live declarations in the container:"
      printf '%s\n' "${_rf_live:-    (none read — the exec failed)}" | sed 's/^/       /'
      echo "     Expected exactly: RemoteIPInternalProxy ${PROXY_IP}"
      echo "     Check: podman inspect wordpress --format '{{range .Mounts}}{{.Destination}} {{end}}'"
      exit 1
    fi
    if [ "$_rf_noenv" = 1 ] && [ "$_rf_imgrm" = 1 ]; then
      echo "  ⚠  Correct now, but ${_rf_env} is missing, so nothing records the mask:"
      echo "     the image's remoteip.conf returns when the container is next rebuilt."
      echo "     Add to that container's run command:  -v ${_rf_mount}"
      exit 1
    fi
    echo ""
    echo "  Next: open https://<site>/wp-admin/ from your admin path, then"
    echo "        wp-hardening.sh proxy-check"
    echo "  If the 403 page is a bare 'Forbidden' with nothing else, the PROXY refused"
    echo "  you, not Apache: your browser reached it from an address its admin rule"
    echo "  does not allow (usually public DNS hairpinning through the router)."
    echo "  See README: 'Reaching wp-admin through the proxy'."
    ;;

  proxy-check)
    # Answers the one question that decides every "works on the LAN IP but
    # not through the domain" report: what address does Apache believe the
    # client is? Everything else (slug, wp-admin restriction, CSP) keys off
    # that, so guessing at those first wastes time.
    . /etc/wp-install/vars.sh 2>/dev/null || true
    DBG=/home/wpuser/wp/logs/remoteip-debug.log
    echo ""
    echo "Reverse-proxy / client IP diagnosis"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    if [ -z "${PROXY_IP:-}" ]; then
      echo "  No PROXY_IP configured — mod_remoteip is not loaded."
      echo "  Apache uses the raw connection address as the client IP."
      exit 0
    fi
    echo "  Trusted proxy (RemoteIPInternalProxy): ${PROXY_IP}"
    echo "  wp-admin allowed                     : ${ADMIN_CIDR:-none} ${ALLOWED_ADMIN_IP:-}"
    # 10.14 and earlier declared the proxy with RemoteIPTrustedProxy, in two
    # files. Checked first because it decides the commonest report: Apache's
    # 403 on wp-admin for an administrator on the LAN or an overlay.
    if grep -qE '^[[:space:]]*RemoteIPTrustedProxy[[:space:]]' "$APACHE_CONF" 2>/dev/null \
       || grep -qE '^[[:space:]]*RemoteIP' /home/wpuser/wp/apache-mods/remoteip.conf 2>/dev/null; then
      echo ""
      echo "  ⚠  Pre-10.15 mod_remoteip declaration (RemoteIPTrustedProxy, or a second"
      echo "     declaration in apache-mods/remoteip.conf). It discards private client"
      echo "     addresses, so an administrator arriving from the LAN or over an overlay"
      echo "     such as NetBird is seen as the proxy and refused at wp-admin."
      echo "     Repair:  doas wp-hardening.sh remoteip-fix"
    fi
    echo ""
    if [ ! -s "$DBG" ]; then
      echo "  ${DBG} is empty."
      echo "  Make one request through the domain, then re-run this."
    # Sample the ACCESS LOG instead of relying on a debug log that may never
    # have been written. This said "make one request, then re-run" on a VM that
    # was serving traffic continuously -- unhelpful, and it hid the real
    # finding, which was PARTIAL coverage: /slug resolved the client correctly
    # while / showed the proxy, because the forwarding headers had been set
    # inside one location block instead of at server level.
    #
    # Per-path is the question that matters. A single yes/no cannot express
    # "some paths work", and that is the state people actually end up in.
    # Is the image's over-broad default still enabled? It declares every
    # RFC1918 range an internal proxy, which both widens the trust boundary
    # beyond the configured proxy AND discards a LAN client's real address as
    # "an internal hop". Checked here because it is invisible in the generated
    # config -- it lives in a file WASP does not write.
    # -s, not -L: once masked the path is an empty regular file, so the
    # question is whether Apache is reading DIRECTIVES from it, not how the
    # image happens to ship it.
    if podman exec wordpress test -s /etc/apache2/conf-enabled/remoteip.conf 2>/dev/null; then
      echo ""
      echo "  ⚠  The image's default remoteip.conf is ENABLED."
      echo "     It declares 10/8, 172.16/12 and 192.168/16 as internal proxies,"
      echo "     so Apache accepts X-Forwarded-For from ANY private address --"
      echo "     not only ${PROXY_IP:-the configured proxy} -- and discards the"
      echo "     real address of any client sharing a private range with it."
      echo ""
      echo "     Removing it inside the container DOES NOT HOLD: the file is in"
      echo "     the image layer, so it returns on the next container rebuild."
      echo "     That is how it came back on a provisioned VM. Mask it instead,"
      echo "     which survives every rebuild:"
      echo ""
      echo "       doas sh -c ': > /home/wpuser/wp/apache-conf/remoteip-masked.conf'"
      echo "       doas chmod 0644 /home/wpuser/wp/apache-conf/remoteip-masked.conf"
      echo ""
      echo "     then add this to WP_EXTRA_VOLS in /etc/wp-install/wp-run-extra.env,"
      echo "     which is the one list the GeoIP rebuild, the OpenRC service and"
      echo "     update.sh all read, and recreate the container:"
      echo ""
      echo "       -v /home/wpuser/wp/apache-conf/remoteip-masked.conf:/etc/apache2/conf-enabled/remoteip.conf:ro"
      echo ""
      echo "     A VM provisioned from 10.6 does this automatically. Mounted"
      echo "     anywhere else it lasts until the next rebuild, which is how a"
      echo "     10.5 install lost it. For an immediate stop-gap until then:"
      echo "       doas podman exec wordpress rm /etc/apache2/conf-enabled/remoteip.conf"
      echo "       doas podman exec wordpress apache2ctl -k graceful"
      echo "     -- effective now, gone at the next rebuild."
    fi

    _al=/home/wpuser/wp/logs/access.log
    if [ -r "$_al" ]; then
      _proxy_ip="${PROXY_IP:-}"
      _tot=$(tail -300 "$_al" 2>/dev/null | wc -l | tr -d ' ')
      if [ "${_tot:-0}" -gt 0 ] && [ -n "$_proxy_ip" ]; then
        _as_proxy=$(tail -300 "$_al" | awk -v p="$_proxy_ip" '$1==p' | wc -l | tr -d ' ')
        _as_client=$(( _tot - _as_proxy ))
        echo ""
        echo "  Last ${_tot} requests, by apparent client:"
        printf '    %-6s showed the PROXY  (%s)\n' "$_as_proxy" "$_proxy_ip"
        printf '    %-6s showed a real client address\n' "$_as_client"
        if [ "$_as_proxy" -gt 0 ] && [ "$_as_client" -gt 0 ]; then
          echo ""
          echo "  PARTIAL COVERAGE — some paths forward the client, some do not."
          echo "  That is the signature of proxy_set_header being set INSIDE a"
          echo "  location block rather than at server level. Paths still"
          echo "  showing the proxy:"
          tail -300 "$_al" | awk -v p="$_proxy_ip" '$1==p {print $7}' \
            | sed 's/?.*//' | sort -u | head -6 | sed 's/^/      /'
          echo "  Move the proxy_set_header lines OUTSIDE every location block."
          echo "  Generated config:  doas wp-hardening.sh npm-config"
        elif [ "$_as_proxy" -eq "$_tot" ]; then
          echo ""
          echo "  NO path forwards the client address. Rate limiting, CrowdSec"
          echo "  and GeoIP are all keyed to the proxy and cannot distinguish"
          echo "  visitors. Add the forwarding headers at the proxy:"
          echo "    doas wp-hardening.sh npm-config"
        else
          echo "  ✔  Every sampled request carried a real client address."
        fi
      fi
    fi
      exit 0
    fi
    echo "  Last 15 requests (peer = who connected, interpreted = who Apache thinks it is):"
    tail -15 "$DBG" | sed 's/^/    /'
    echo ""
    # The decisive comparison: if peer never equals the configured proxy,
    # mod_remoteip cannot trust anything and the X-Forwarded-For header is
    # ignored regardless of whether the proxy sent one.
    _peers=$(sed -n 's/.*peer=\([^ ]*\).*/\1/p' "$DBG" | sort -u | head -8)
    echo "  Distinct peers seen: $(printf '%s' "$_peers" | tr '\n' ' ')"
    if printf '%s\n' "$_peers" | grep -qx "$PROXY_IP"; then
      echo "  ✔ ${PROXY_IP} does connect — mod_remoteip will trust its header."
      _bad=$(grep "peer=${PROXY_IP} " "$DBG" | sed -n 's/.*interpreted=\([^ ]*\).*/\1/p' \
             | grep -x "$PROXY_IP" | head -1)
      if [ -n "$_bad" ]; then
        echo "  ✗ But interpreted is ALSO ${PROXY_IP} on some requests, which means the"
        echo "    proxy did not send a usable X-Forwarded-For. Apache then treats the"
        echo "    proxy as the client, and the wp-admin rules reject it."
        echo "    Fix in the proxy, not here: enable X-Forwarded-For on that host."
      else
        echo "  ✔ interpreted differs from the peer — the header is being honoured."
        echo "    If wp-admin still 403s, compare the interpreted value above against"
        echo "    the allowed list at the top: that address must appear in it."
      fi
    else
      echo "  ✗ Nothing has connected from ${PROXY_IP}."
      echo "    The proxy reaches this VM from a DIFFERENT address than configured"
      echo "    — common when the proxy runs in a container or has several"
      echo "    interfaces, so its management IP is not its egress IP."
      echo "    Use one of the peers listed above as the trusted proxy:"
      echo "      edit PROXY_IP in /etc/wp-install/vars.sh, then re-run"
      echo "      wp-geoip-setup.sh or recreate the container to regenerate config."
    fi
    echo ""
    # The check that matters most, done directly rather than inferred: does
    # the live config actually deny the proxy's own address?
    echo ""
    if grep -q "Require not ip ${PROXY_IP}" /home/wpuser/wp/apache-conf/wp-security.conf 2>/dev/null; then
      echo "  ✔ wp-admin rules deny the proxy's own address, so a mod_remoteip"
      echo "    failure produces 403 rather than allowing everyone."
    else
      echo "  ✗ wp-admin rules do NOT deny ${PROXY_IP}."
      if printf '%s' "${ADMIN_CIDR:-}" | grep -q '/'; then
        echo "    Your admin range is ${ADMIN_CIDR}. If the proxy is inside it,"
        echo "    then any mod_remoteip failure ALLOWS EVERY REQUEST rather than"
        echo "    denying them — and nothing looks wrong."
        echo "    Test it: browse to the login page from a phone on mobile data."
        echo "    You should get 403. If you get the login form, this is live."
      fi
    fi
    echo ""
    echo "  Status codes are the last field of each line; 403 on a /wp-login.php"
    echo "  or /wp-admin request means the interpreted address was not allowed." ;;

  geoip-test)
    # Functional test of country filtering. validate-wordpress.sh only checks
    # that mod_maxminddb is LOADED, which says nothing about whether the
    # database resolves addresses correctly or whether your allow/block list
    # does what you think it does.
    _ip="${2:-}"
    GEOIP_DB=/home/wpuser/wp/geoip-db/GeoLite2-Country.mmdb
    echo ""
    echo "GeoIP filtering — functional test"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    if [ "${GEOIP_ENABLED:-0}" != "1" ]; then
      echo "  GeoIP is not enabled on this VM. Nothing to test."
      echo "  Enable it with:  doas /usr/local/bin/wp-geoip-setup.sh"
      exit 0
    fi

    # 1. Module actually loaded in the running Apache.
    if podman exec wordpress apache2ctl -M 2>/dev/null | grep -qi maxminddb; then
      echo "  ✔  mod_maxminddb is loaded in the running Apache"
    else
      echo "  ✗  mod_maxminddb is NOT loaded — filtering is inactive right now"
      echo "     doas podman logs --tail 30 wordpress"
      exit 1
    fi

    # 2. Database present, and FRESH. GeoLite2 is republished weekly and IP
    #    allocations move; a database left to rot quietly misclassifies real
    #    visitors, which looks like random 403s rather than a stale file.
    if [ -s "$GEOIP_DB" ]; then
      _age_days=$(( ( $(date +%s) - $(stat -c %Y "$GEOIP_DB" 2>/dev/null || echo 0) ) / 86400 ))
      _size=$(du -h "$GEOIP_DB" | cut -f1)
      if [ "$_age_days" -gt 60 ]; then
        echo "  ⚠  Database present (${_size}) but ${_age_days} days old — refresh it:"
        echo "     doas /usr/local/bin/wp-geoip-setup.sh"
      else
        echo "  ✔  Database present (${_size}, ${_age_days} days old)"
      fi
    else
      echo "  ✗  Database missing at ${GEOIP_DB}"
      exit 1
    fi

    # 3. Configured policy, read from the live config rather than from vars.sh
    #    -- the running Apache is what actually decides.
    _conf=/home/wpuser/wp/apache-conf/geoip.conf
    _mode=$(grep -o 'AllowCountry\|BlockCountry' "$_conf" 2>/dev/null | head -1)
    _list=$(sed -n 's/.*MM_COUNTRY_CODE "\^(\([^)]*\))\$".*/\1/p' "$_conf" 2>/dev/null | head -1)
    case "$_mode" in
      AllowCountry) echo "  ℹ  Policy: WHITELIST — only [${_list}] may reach the site" ;;
      BlockCountry) echo "  ℹ  Policy: BLOCKLIST — [${_list}] is denied, everyone else allowed" ;;
      *)            echo "  ⚠  Could not read the policy from ${_conf}" ;;
    esac
    echo "  ℹ  Private/loopback addresses are always exempt (your LAN is never blocked)"

    # 4. Resolve a specific address, if one was given.
    if [ -n "$_ip" ]; then
      echo ""
      echo "  Looking up ${_ip}…"
      if command -v mmdblookup >/dev/null 2>&1; then
        _cc=$(mmdblookup --file "$GEOIP_DB" --ip "$_ip" country iso_code 2>/dev/null \
              | sed -n 's/.*"\([A-Z][A-Z]\)".*/\1/p' | head -1)
        if [ -z "$_cc" ]; then
          echo "  ⚠  No country for ${_ip} in the database."
          echo "     Private, reserved and some newly-allocated ranges have no entry."
          echo "     Under a WHITELIST that means DENIED unless the address is"
          echo "     private (private is exempt); under a BLOCKLIST it means allowed."
        else
          echo "  ℹ  ${_ip} → ${_cc}"
          case "$_mode" in
            AllowCountry)
              if echo "$_list" | tr '|' ' ' | grep -qw "$_cc"; then
                echo "  ✔  Expected verdict: ALLOWED (${_cc} is in the whitelist)"
              else
                echo "  ✔  Expected verdict: BLOCKED (${_cc} is not in the whitelist)"
              fi ;;
            BlockCountry)
              if echo "$_list" | tr '|' ' ' | grep -qw "$_cc"; then
                echo "  ✔  Expected verdict: BLOCKED (${_cc} is in the blocklist)"
              else
                echo "  ✔  Expected verdict: ALLOWED (${_cc} is not in the blocklist)"
              fi ;;
          esac
        fi
      else
        # Offer to install it rather than just reporting its absence. A
        # diagnostic that stops to tell you to go and install a diagnostic is
        # a poor trade for ~100 KB.
        echo "  ⚠  mmdblookup is not installed, so the address cannot be resolved."
        printf "     Install it now (~100 KB, does not touch the containers)? [Y/n] : "
        read -r _mi
        case "${_mi:-y}" in
          n|N) echo "     Skipped.  doas apk add libmaxminddb" ;;
          *)
            if apk add --no-cache libmaxminddb >/dev/null 2>&1; then
              echo "     ✔ Installed — re-run: wp-hardening.sh geoip-test ${_ip}"
            else
              echo "     ✗ Could not install. Try by hand: apk add libmaxminddb"
            fi ;;
        esac
      fi
    else
      echo ""
      echo "  Resolve a specific address:  wp-hardening.sh geoip-test 8.8.8.8"
    fi

    # 5. Be honest about what this proved.
    echo ""
    echo "  What this checked: the module is live, the database is present and"
    echo "  fresh, the policy is what you think it is, and how a given address"
    echo "  resolves. That is the configuration."
    echo ""
    echo "  What it CANNOT check from inside the VM: Apache's actual verdict on"
    echo "  a real foreign request. Every request originating here comes from a"
    echo "  private address, which is exempt by design, so it will always be"
    echo "  allowed no matter what the policy says."
    echo ""
    echo "  The only true end-to-end test is from outside:"
    echo "    • From a host in a blocked country (a cheap VPS, or a VPN exit):"
    echo "        curl -o /dev/null -w '%{http_code}\\n' http://<your-site>/"
    echo "        expect 403 when blocked, 200 when allowed"
    echo "    • Or, if a reverse proxy fronts this VM, from the proxy itself:"
    echo "        curl -o /dev/null -w '%{http_code}\\n' \\"
    echo "             -H 'X-Forwarded-For: <foreign-ip>' http://<vm-ip>/"
    echo "      (only the configured proxy IP is trusted for that header, so"
    echo "       this cannot be forged from anywhere else)" ;;

  egress-list)
    # Show what the LIVE ruleset permits, not what a config file says it
    # should -- the two diverge the moment someone edits by hand.
    echo ""
    echo "Outbound (egress) policy"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━"
    if nft list chain inet filter output 2>/dev/null | grep -q "nft-egress-drop"; then
      echo "  Mode: RESTRICTED — anything not listed below is dropped and logged."
    else
      echo "  Mode: UNRESTRICTED — only the hypervisor management ports are blocked."
      echo "        (Enable at install time, or add rules by hand.)"
    fi
    echo ""
    echo "  Always allowed:  53 DNS · 123 NTP · 67/68 DHCP · 80 HTTP · 443 HTTPS"
    echo "                   25/465/587 mail (connection-rate-limited)"
    echo ""
    # The upstream CrowdSec LAPI, if the installer allowed it to one host.
    _lapir=$(nft list chain inet filter output 2>/dev/null | grep 'wasp-lapi' \
             | sed -n 's/.*ip daddr \([^ ]*\) tcp dport \([0-9]*\).*/\1:\2/p')
    [ -n "$_lapir" ] && echo "  CrowdSec LAPI:   tcp to ${_lapir} only (set at install)" && echo ""
    echo "  Operator-added TCP ports:"
    nft list set inet filter egress_extra_tcp 2>/dev/null \
      | sed -n 's/.*elements = {\(.*\)}.*/    \1/p' | grep . || echo "    (none)"
    echo "  Operator-added UDP ports:"
    nft list set inet filter egress_extra_udp 2>/dev/null \
      | sed -n 's/.*elements = {\(.*\)}.*/    \1/p' | grep . || echo "    (none)"
    echo ""
    echo "  Recent drops (last 10):"
    grep "nft-egress-drop" /var/log/messages 2>/dev/null | tail -10 | sed 's/^/    /' \
      || echo "    (none logged)"
    echo ""
    echo "  Open a port:   wp-hardening.sh egress-allow <port> [tcp|udp]"
    echo "  Close it:      wp-hardening.sh egress-deny  <port> [tcp|udp]" ;;

  egress-allow|egress-deny)
    _act="$1"; _port="${2:-}"; _proto="${3:-tcp}"
    case "$_port" in
      ''|*[!0-9]*) echo "Usage: wp-hardening.sh ${_act} <port> [tcp|udp]" >&2; exit 1 ;;
    esac
    [ "$_port" -ge 1 ] && [ "$_port" -le 65535 ] || { echo "Port must be 1-65535" >&2; exit 1; }
    case "$_proto" in tcp|udp) : ;; *) echo "Protocol must be tcp or udp" >&2; exit 1 ;; esac
    _set="egress_extra_${_proto}"
    # Applied to the running ruleset AND written to the persistence file that
    # the main ruleset includes. Doing only the first is lost on reboot;
    # doing only the second is a change that appears to have had no effect.
    mkdir -p "$(dirname "$EGRESS_EXTRA_FILE")"
    [ -f "$EGRESS_EXTRA_FILE" ] || {
      printf '# Operator-added egress ports (wp-hardening.sh egress-allow).\n' > "$EGRESS_EXTRA_FILE"
      printf '# Included by /etc/nftables.nft — do not delete; empty is valid.\n' >> "$EGRESS_EXTRA_FILE"
      chmod 644 "$EGRESS_EXTRA_FILE"
    }
    _line="add element inet filter ${_set} { ${_port} }"
    if [ "$_act" = "egress-allow" ]; then
      nft add element inet filter "$_set" "{ ${_port} }" 2>/dev/null \
        || { echo "✗ Could not add to the live ruleset — is nftables loaded?" >&2; exit 1; }
      grep -qxF "$_line" "$EGRESS_EXTRA_FILE" 2>/dev/null || echo "$_line" >> "$EGRESS_EXTRA_FILE"
      echo "✔ ${_proto}/${_port} allowed outbound (live now, and persisted)"
      echo "  ⚠ Every port opened here is one more way out for a compromised site."
      echo "    Review periodically:  wp-hardening.sh egress-list"
    else
      nft delete element inet filter "$_set" "{ ${_port} }" 2>/dev/null || true
      if [ -f "$EGRESS_EXTRA_FILE" ]; then
        grep -vxF "$_line" "$EGRESS_EXTRA_FILE" > "${EGRESS_EXTRA_FILE}.tmp" 2>/dev/null \
          && mv -f "${EGRESS_EXTRA_FILE}.tmp" "$EGRESS_EXTRA_FILE"
      fi
      echo "✔ ${_proto}/${_port} no longer allowed outbound"
    fi ;;

  siem-allow|siem-deny|siem-status)
    # ── A SIEM manager, and only it (10.31) ─────────────────────────────────
    # A Wazuh agent (or any agent speaking plain TLS on its own ports) reaches
    # its manager on 1514/tcp (events) and 1515/tcp (enrolment). That is not
    # HTTP, so the Squid egress proxy does not carry it, and under
    # RESTRICT_EGRESS=1 the output chain drops it. `egress-allow 1514` would
    # open the PORT to every address on the internet: a compromised site could
    # then use it to anywhere. This opens it to ONE address, the manager's, as
    # a single named rule (wasp-fw-rule.sh, tag "siem") that is live at once and
    # kept across reboots. docs/SIEM.md has the rest of the integration.
    _sst="${WASP_SIEM_STATE:-/etc/wp-install/siem}"
    _fw="${FW_RULE:-/usr/local/bin/wasp-fw-rule.sh}"
    case "$1" in
      siem-allow)
        _sip="${2:-}"; _spt="${3:-1514-1515}"
        _v4ok=0
        case "$_sip" in
          *[!0-9.]*|*..*|.*|*.|'') ;;
          *) _v4ok=1
             _o=$(printf '%s' "$_sip" | tr '.' ' ')
             set -- $_o
             [ $# = 4 ] || _v4ok=0
             for _q in "$@"; do [ "$_q" -le 255 ] 2>/dev/null || _v4ok=0; done ;;
        esac
        if [ "$_v4ok" != 1 ]; then
          echo "Usage: wp-hardening.sh siem-allow <manager IPv4 address> [port|port-port]" >&2
          echo "  One address, not a network or a name: the point is that nothing else is reachable." >&2
          exit 1
        fi
        case "$_sip" in
          0.*|127.*|255.255.255.255|10.89.*)
            echo "✗ ${_sip} cannot be a SIEM manager (unspecified, loopback, broadcast, or this VM's own container network)." >&2
            exit 1 ;;
        esac
        case "$_spt" in
          *[!0-9-]*|-*|*-|*-*-*|'') echo "Ports: one port or a range such as 1514-1515" >&2; exit 1 ;;
        esac
        for _p in $(printf '%s' "$_spt" | tr '-' ' '); do
          [ "$_p" -ge 1 ] && [ "$_p" -le 65535 ] || { echo "Ports must be 1-65535" >&2; exit 1; }
        done
        [ -x "$_fw" ] || { echo "✗ ${_fw} is missing: this VM needs the 10.13 firewall helper." >&2; exit 1; }
        "$_fw" add siem output ip daddr "$_sip" tcp dport "$_spt" accept || exit 1
        mkdir -p "$(dirname "$_sst")"
        { printf 'MANAGER=%s\n' "$_sip"; printf 'PORTS=%s\n' "$_spt"
          printf 'SINCE=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"; } > "$_sst"
        chmod 644 "$_sst"
        echo "✔ tcp/${_spt} allowed outbound to ${_sip} only"
        [ "${RESTRICT_EGRESS:-0}" = 1 ] \
          || echo "  Outbound is not restricted on this VM (RESTRICT_EGRESS=0); the rule is kept for when it is."
        echo "  The network firewall in front of this VM needs the same rule."
        echo "  Check it end to end:  wp-hardening.sh siem-status" ;;
      siem-deny)
        [ -x "$_fw" ] && "$_fw" del siem >/dev/null 2>&1
        rm -f "$_sst"
        echo "✔ The SIEM manager rule is removed; tcp/1514-1515 is blocked outbound again under RESTRICT_EGRESS=1." ;;
      siem-status)
        echo ""
        echo "SIEM — what this VM sends, and whether it gets there"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        _sm=$(sed -n 's/^MANAGER=//p' "$_sst" 2>/dev/null | head -1)
        _sp=$(sed -n 's/^PORTS=//p' "$_sst" 2>/dev/null | head -1)
        if [ -n "$_sm" ]; then
          echo "  Manager   : ${_sm}  tcp/${_sp:-1514-1515}  (since $(sed -n 's/^SINCE=//p' "$_sst" | head -1))"
          if nft list chain inet filter output 2>/dev/null | grep -q 'comment "wasp:siem"'; then
            echo "  Firewall  : rule wasp:siem is live"
          elif [ "${RESTRICT_EGRESS:-0}" = 1 ]; then
            echo "  Firewall  : ✗ the rule is NOT in the live ruleset — re-run: wp-hardening.sh siem-allow ${_sm}"
          else
            echo "  Firewall  : outbound not restricted (RESTRICT_EGRESS=0)"
          fi
          for _p in 1514 1515; do
            if command -v nc >/dev/null 2>&1; then
              if nc -z -w 5 "$_sm" "$_p" >/dev/null 2>&1; then echo "  Reach     : ${_sm}:${_p} answers"
              else echo "  Reach     : ✗ ${_sm}:${_p} does not answer (network firewall, or the manager is down)"; fi
            fi
          done
        else
          echo "  Manager   : none set — wp-hardening.sh siem-allow <manager IP>"
        fi
        _ag=$(podman ps -a --filter name=wazuh-agent --format '{{.Names}} {{.Status}}' 2>/dev/null | head -1)
        echo "  Agent     : ${_ag:-no wazuh-agent container on this VM}"
        _el="${WASP_EVENT_LOG:-/home/wpuser/wp/logs/wasp-events.log}"
        if [ -f "$_el" ]; then
          _eln=$(grep -c . "$_el" 2>/dev/null) || _eln=0
          echo "  Events    : ${_el} (${_eln} line(s) since rotation)"
          echo "              last: $(tail -1 "$_el" 2>/dev/null | cut -c1-90)"
        else
          echo "  Events    : no event log yet — wasp-event.sh test"
        fi
        echo ""
        echo "  Send a test event the SIEM should show:  wasp-event.sh test"
        echo "  What each event means:                   docs/SIEM.md" ;;
    esac ;;

  check-expiry)
    # Called every 15 min from cron (payload/cron/wordpress-vm.cron). Not a
    # user-facing command, but harmless if run by hand. No-ops silently
    # unless the marker exists AND is older than UPLOADS_PHP_MAX_OPEN_SECS —
    # both the common "not open" case and "open but still within budget"
    # case produce no output, so this doesn't spam cron's mail/log output
    # every 15 minutes for the entire life of the VM.
    if [ -f "$UPLOADS_PHP_MARKER" ]; then
      opened_at=$(cat "$UPLOADS_PHP_MARKER" 2>/dev/null || echo 0)
      now=$(date +%s)
      case "$opened_at" in ''|*[!0-9]*) opened_at=0 ;; esac
      age=$((now - opened_at))
      if [ "$age" -ge "$UPLOADS_PHP_MAX_OPEN_SECS" ]; then
        echo "wp-hardening: uploads-php was open ${age}s (limit ${UPLOADS_PHP_MAX_OPEN_SECS}s) — auto re-blocking" | logger -t wp-hardening
        disable_feature uploads-php >/dev/null 2>&1 || true
        _ev config.change low "uploads-php re-blocked automatically after ${age}s open" command=auto-reblock \
          args="uploads-php" result=ok by=cron
      fi
    fi ;;
  trivy-scan)
    echo "Scanning running containers for vulnerabilities..."
    for img in $(PRUN ps --format "{{.Image}}"); do
      echo "  → Scanning ${img}"
      trivy image --cache-dir "${TRIVY_CACHE_DIR}" --severity HIGH,CRITICAL --quiet "${img}" 2>/dev/null \
        && echo "  ✔  Clean" || echo "  ⚠  Vulnerabilities found — run: update.sh"
    done ;;
  *)
    echo "Usage: wp-hardening.sh [status|enable <f>|disable <f>|restart-wp|trivy-scan|lynis]"
    ;;
esac
