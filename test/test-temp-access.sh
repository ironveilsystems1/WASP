#!/usr/bin/env bash
# test-temp-access.sh — wasp-temp-access.sh against a real Apache (10.60)
# Every grant failed until 10.60: the marker stood at the end of the rule, and
# Apache has no comments there. The config is what the installer's own code writes.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
ok() { if [ "$1" = 1 ]; then PASS=$((PASS+1)); echo "  [PASS] $2"; else FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$2" "${3:-}"; fi; }
A=$(command -v apache2 || command -v httpd) || { echo "  SKIPPED: needs Apache"; exit 0; }
M=""; for d in /usr/lib/apache2/modules /usr/lib/apache2; do [ -f "$d/mod_authz_core.so" ] && { M=$d; break; }; done
[ -n "$M" ] || { echo "  SKIPPED: no Apache modules found"; exit 0; }
mkdir -p "$T/bin" "$T/c" "$T/www"
{ echo "ServerName t"; echo "ServerRoot $T"; echo "PidFile $T/pid"; echo "ErrorLog $T/err"; echo "Listen 127.0.0.1:1"
  for m in mpm_event mpm_prefork; do [ -f "$M/mod_$m.so" ] && { echo "LoadModule ${m}_module $M/mod_$m.so"; break; }; done
  for m in authz_core authz_host; do [ -f "$M/mod_$m.so" ] && echo "LoadModule ${m}_module $M/mod_$m.so"; done
  echo "DocumentRoot $T/www"; echo "IncludeOptional $T/c/*.conf"; } > "$T/httpd.conf"
"$A" -t -f "$T/httpd.conf" >/dev/null 2>&1 || { echo "  SKIPPED: this Apache does not start here: $("$A" -t -f "$T/httpd.conf" 2>&1 | head -1)"; exit 0; }
printf '#!/bin/sh\ncase "$*" in *configtest*) exec "%s" -t -f "%s" ;; *graceful*) echo reload >> "%s" ;; esac\n' "$A" "$T/httpd.conf" "$T/reloads" > "$T/bin/podman"
printf '#!/bin/sh\necho "${CODE:-200}"\n' > "$T/bin/curl"; printf '#!/bin/sh\n:\n' > "$T/bin/rc-service"; printf '#!/bin/sh\n:\n' > "$T/bin/sleep"; chmod +x "$T"/bin/*
strict='<RequireAll>\nRequire not ip 192.0.2.5\n        <RequireAny>\n            Require ip 192.0.2.9/32\n        </RequireAny>\n    </RequireAll>'; plain='            Require ip 192.0.2.9/32'
W() { printf '<DirectoryMatch "^/var/www/html/wp-admin">\n%b\n</DirectoryMatch>\n<Files "wp-login.php">\n%b\n</Files>\n<LocationMatch "^/wp-admin/admin-(ajax|post)\\.php$">\n    Require all granted\n</LocationMatch>\n' "$1" "$1" > "$T/c/wp-security.conf"
      printf '<Location />\n        <RequireAny>\n            Require ip 127.0.0.1\n            <RequireAll>\n                Require all denied\n            </RequireAll>\n        </RequireAny>\n    </Location>\n' > "$T/c/geoip.conf"; printf '0 1 * * * /x\n' > "$T/cron"; : > "$T/reloads"; cp "$T/c/wp-security.conf" "$T/s0"; cp "$T/c/geoip.conf" "$T/g0"; }
echo "Temporary access to wp-admin"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  R() { WASP_APACHE_CONF_DIR="$T/c" WASP_TA_LOG="$T/log" WASP_CRONTAB="$T/cron" WASP_VARS="$T/vars" PATH="$T/bin:$PATH" $SH "$REPO/payload/bin/wasp-temp-access.sh" "$@" 2>&1; }
  same() { cmp -s "$T/s0" "$T/c/wp-security.conf" && cmp -s "$T/g0" "$T/c/geoip.conf" && ! grep -q WASP-TEMP "$T/cron"; }
  for K in strict plain; do W "${!K}"; echo "PROXY_IP='192.0.2.5'" > "$T/vars"; i=$(stat -c %i "$T/c/wp-security.conf")
    o=$(R grant dev 7 10.0.0.160 198.51.100.0/28); rc=$?
    ok "$([ $rc = 0 ] && "$A" -t -f "$T/httpd.conf" 2>/dev/null; [ $rc = 0 ] && [ -s "$T/reloads" ] && [ "$(grep -c '^ *Require ip 10.0.0.160$' "$T/c/wp-security.conf")" = 2 ] && [ "$(grep -c '^ *Require ip 198.51.100.0/28$' "$T/c/geoip.conf")" = 1 ] && [ "$(stat -c %i "$T/c/wp-security.conf")" = "$i" ] && grep -q 'revoke dev' "$T/cron" && echo 1)" "$L, $K list: Apache accepts the grant; wp-admin, the login page and the country test all have it" "$o"
    ok "$(printf '%s' "$o" | grep -q '192.0.2.5' && printf '%s' "$o" | grep -q 'allow 10.0.0.160;' && echo 1)" "$L, $K list: it says the proxy has its own list, and what to add" "$o"
    l=$(R list); ok "$(printf '%s' "$l" | grep -Eq 'dev +10\.0\.0\.160 +expires 20[0-9-]+T[0-9:]+Z$' && [ "$(printf '%s' "$l" | grep -c '10.0.0.160 ')" = 1 ] && echo 1)" "$L, $K list: list shows the name, address and end" "$l"
    R grant dev2 1 203.0.113.7 >/dev/null; o=$(R revoke dev); ok "$(! grep -q '10.0.0.160\|198.51.100' "$T"/c/*.conf && grep -q '203.0.113.7' "$T/c/geoip.conf" && echo 1)" "$L, $K list: ending one leaves the other" "$o"
    R revoke dev2 >/dev/null; ok "$(same && echo 1)" "$L, $K list: afterwards both files are as they were" "$(diff "$T/s0" "$T/c/wp-security.conf")"
  done
  W "$strict"; rm "$T/c/geoip.conf"; o=$(R grant dev 7 10.0.0.160); rc=$?
  ok "$([ $rc = 0 ] && "$A" -t -f "$T/httpd.conf" 2>/dev/null && [ "$(grep -c '^ *Require ip 10.0.0.160$' "$T/c/wp-security.conf")" = 2 ] && [ ! -e "$T/c/geoip.conf" ] && R revoke dev >/dev/null && cmp -s "$T/s0" "$T/c/wp-security.conf" && echo 1)" "$L: a VM with no country filter: granted, and ended again" "$o"
  W "$strict"; sed -i '/<RequireAny>/a\            Require ip 10.0.0.160  # WASP-TEMP-ACCESS old expires=2026-12-30T00:00:00Z' "$T/c/wp-security.conf"; R revoke old >/dev/null
  ok "$(same && echo 1)" "$L: a line left by an older version is removed, and only that line" "$(diff "$T/s0" "$T/c/wp-security.conf")"
  W "$strict"; echo "Nonsense on" > "$T/c/z.conf"; o=$(R grant dev 7 10.0.0.160); rc=$?; rm "$T/c/z.conf"
  ok "$([ $rc != 0 ] && same && [ ! -s "$T/reloads" ] && echo 1)" "$L: Apache refuses for another reason: everything goes back, nothing is reloaded" "$o"
done
echo "  ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
