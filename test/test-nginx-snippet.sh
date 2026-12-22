#!/usr/bin/env bash
# test-nginx-snippet.sh — what `wp-hardening.sh nginx-snippet` prints, run in a real nginx (10.59)
# The page is laid out as Nginx Proxy Manager and NPMplus lay theirs out: the
# snippet at server level, then their own "location /", with a stand-in for the VM.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); PASS=0; FAIL=0; U=""; N=0
trap 'for c in "$T"/*.pid; do [ -s "$c" ] && kill "$(cat "$c" 2>/dev/null)" 2>/dev/null; done; [ -n "$U" ] && kill "$U" 2>/dev/null; rm -rf "$T"' EXIT
ok() { if [ "$1" = 1 ]; then PASS=$((PASS+1)); echo "  [PASS] $2"; else FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$2" "${3:-}"; fi; }
echo "The proxy settings a VM prints"
awk '/^  nginx-snippet\)$/{f=1;next} f&&/^    ;;$/{exit} f' "$REPO/payload/bin/wp-hardening.sh" > "$T/s.sh"
[ -s "$T/s.sh" ] || { echo "  [FAIL] no nginx-snippet in wp-hardening.sh"; exit 1; }
command -v nginx >/dev/null && command -v python3 >/dev/null || { echo "  SKIPPED: needs nginx and python3"; exit 0; }
cat > "$T/up.py" <<'P'
import http.server,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        s.send_response(200)
        for k,v in (("X-Frame-Options","SAMEORIGIN"),("X-Content-Type-Options","nosniff"),("Referrer-Policy","same-origin"),("Permissions-Policy","camera=()"),("Content-Security-Policy","default-src 'self'")): s.send_header(k,v)
        b=("xff=%s proto=%s host=%s"%(s.headers.get("X-Forwarded-For"),s.headers.get("X-Forwarded-Proto"),s.headers.get("Host"))).encode(); s.send_header("Content-Length",str(len(b))); s.end_headers(); s.wfile.write(b)
    do_POST=do_GET
    def log_message(s,*a): pass
v=http.server.ThreadingHTTPServer(("127.0.0.1",0),H); open(sys.argv[1],"w").write(str(v.server_port)); v.serve_forever()
P
python3 "$T/up.py" "$T/up.port" & U=$!; for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/up.port" ] && break; sleep .2; done; UP=$(cat "$T/up.port")
C() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
 for K in NPM NPMplus; do while IFS='|' read -r NAME CIDR IPS SLUG WANT; do
  printf "ADMIN_CIDR='%s'\nALLOWED_ADMIN_IP='%s'\nWP_ADMIN_SLUG='%s'\nPROXY_IP='192.0.2.1'\n" "$CIDR" "$IPS" "$SLUG" > "$T/vars"
  WASP_VARS="$T/vars" $SH "$T/s.sh" > "$T/out" 2>"$T/err"; W="$L, $K, $NAME"
  ok "$([ ! -s "$T/err" ] && [ "$(grep -n '1. ONCE PER PROXY' "$T/out" | cut -d: -f1)" -lt "$(grep -n 'PROXY HOST: the Advanced' "$T/out" | cut -d: -f1)" ] && echo 1)" "$W: the zone comes before what uses it" "$(cat "$T/err")"
  sed -n '/^map /,/^limit_req_zone/p' "$T/out" > "$T/top"
  sed -n '/PROXY HOST: the Advanced/,/^ Nothing here sets/p' "$T/out" | grep -vE '^(─| Nothing| 2\.)|PROXY HOST' | sed "s#proxy_pass http://[^;]*;#proxy_pass http://127.0.0.1:$UP;#" > "$T/adv"
  if [ $K = NPM ]; then D='add_header X-Served-By $host; proxy_set_header Host $host; proxy_set_header X-Forwarded-Proto $scheme; proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for; proxy_set_header X-Real-IP $remote_addr;'; A="$(cat "$T/adv")"; B=""
  else D='proxy_set_header X-Forwarded-For $remote_addr; proxy_set_header X-Real-IP $remote_addr; proxy_set_header Host $host; proxy_set_header X-Forwarded-Proto $scheme;'; A=""; B="$(cat "$T/adv")"; fi
  N=$((N+1)); P=$((21000 + ($$ + N) % 9000))
  { echo "error_log $T/e.log; pid $T/$N.pid; events {} http { access_log off; client_body_temp_path $T/b; proxy_temp_path $T/p; fastcgi_temp_path $T/f; uwsgi_temp_path $T/u; scgi_temp_path $T/g;"; cat "$T/top"; echo "server { listen 127.0.0.1:$P; $A"; echo "location / { $D proxy_pass http://127.0.0.1:$UP; }"; echo "$B } }"; } > "$T/$N.conf"
  if ! nginx -t -q -c "$T/$N.conf" 2>"$T/t.log"; then ok 0 "$W: nginx accepts it" "$(head -2 "$T/t.log")"; continue; fi
  nginx -c "$T/$N.conf" 2>/dev/null; for _ in 1 2 3 4 5; do [ "$(C "http://127.0.0.1:$P/")" = 200 ] && break; sleep .2; done
  h=$(curl -s -D- -o /dev/null "http://127.0.0.1:$P/" | grep -ciE '^(x-frame-options|x-content-type-options|referrer-policy|permissions-policy|content-security-policy):')
  ok "$([ "$h" = 5 ] && echo 1)" "$W: nginx accepts it, and all five security headers reach the visitor" "$h of 5"
  L1="/wp-login.php"; [ -n "$SLUG" ] && L1="/$SLUG"
  g="$(C "http://127.0.0.1:$P/wp-admin/") $(C "http://127.0.0.1:$P$L1") $(C "http://127.0.0.1:$P/wp-admin/admin-ajax.php") $(C "http://127.0.0.1:$P/wp-admin/admin-post.php") $(C "http://127.0.0.1:$P/desktop-computers/") $(C "http://127.0.0.1:$P/xmlrpc.php") $(C "http://127.0.0.1:$P/wp-content/uploads/a/x.php") $(C "http://127.0.0.1:$P/.env") $(C "http://127.0.0.1:$P/.well-known/security.txt")"
  ok "$([ "$g" = "$WANT $WANT 200 200 200 403 403 403 200" ] && echo 1)" "$W: admin and login $WANT, forms and ordinary pages open, the rest refused" "$g"
  b="$(C -X POST -H 'Content-Length: 70000000' -m 3 "http://127.0.0.1:$P/x")"; ok "$([ "$b" = 413 ] && echo 1)" "$W: a body over the VM's 64 MB limit stops at the proxy" "$b"
  if [ "$WANT" = 200 ]; then
    x=$(curl -s -H 'X-Forwarded-For: 198.51.100.66' "http://127.0.0.1:$P$L1"); ok "$(printf '%s' "$x" | grep -q 'xff=127.0.0.1 proto=http host=127.0.0.1' && echo 1)" "$W: a forged address does not reach the VM's login" "$x"
    r=$(for _ in 1 2 3 4 5 6 7 8 9 10; do C -X POST "http://127.0.0.1:$P$L1"; echo; done | sort | uniq -c | tr -s ' \n' ' '); gr=$(for _ in 1 2 3 4 5 6 7 8 9 10; do C "http://127.0.0.1:$P$L1"; echo; done | sort -u | tr '\n' ' ')
    ok "$([ "$r" = " 6 200 4 429 " ] && [ "$gr" = "200 " ] && echo 1)" "$W: the seventh sign-in in a row waits; loading the page never does" "$r / $gr"
    u=$(for _ in 1 2 3 4 5 6 7 8 9 10; do C -X POST "http://127.0.0.1:$P/wp-admin/async-upload.php"; echo; done | sort -u | tr '\n' ' '); ok "$([ "$u" = "200 " ] && echo 1)" "$W: ten uploads in a row all go through" "$u"
  fi
  kill "$(cat "$T/$N.pid" 2>/dev/null)" 2>/dev/null
 done <<'V'
open wp-admin|||desk|200
no login address of its own||||200
one network, allowed|127.0.0.0/8||desk|200
two networks and two addresses, not allowed|10.0.0.0/24,10.1.0.0/24|203.0.113.4 203.0.113.5|desk|403
V
 done
done
# The manual prints a whole example. It must be what the tool prints.
mkdir "$T/bin"; printf '#!/bin/sh\necho "    inet 192.168.10.20/24 brd 192.168.10.255 scope global eth0"\n' > "$T/bin/ip"; chmod +x "$T/bin/ip"
printf "ADMIN_CIDR='192.168.10.0/24'\nALLOWED_ADMIN_IP=''\nWP_ADMIN_SLUG='my-login'\nPROXY_IP='192.168.10.5'\n" > "$T/vars"
PATH="$T/bin:$PATH" WASP_VARS="$T/vars" sh "$T/s.sh" > "$T/out"
{ sed -n '/^map /,/^limit_req_zone/p' "$T/out"; sed -n '/PROXY HOST: the Advanced/,/^ Nothing here sets/p' "$T/out" | grep -vE '^(─| Nothing| 2\.)|PROXY HOST'; } | grep . > "$T/want"
awk '/^```nginx$/{f=1;next} /^```$/{f=0} f' "$REPO/docs/manual/09-the-reverse-proxy.md" | grep . > "$T/doc"
ok "$([ -s "$T/doc" ] && cmp -s "$T/want" "$T/doc" && echo 1)" "the example in the manual is what the tool prints" "$(diff "$T/want" "$T/doc" | head -5)"
[ -z "${WASP_PRINT_EXAMPLE:-}" ] || cp "$T/want" "$WASP_PRINT_EXAMPLE"
echo "  ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
