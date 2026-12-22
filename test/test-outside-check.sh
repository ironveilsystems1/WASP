#!/usr/bin/env bash
# test-outside-check.sh — outside-check.py passes a tight site and fails a leaky one (10.57)
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); PASS=0; FAIL=0; PIDS=""
trap 'kill $PIDS 2>/dev/null; rm -rf "$T"' EXIT
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "The outside check"
cat > "$T/s.py" <<'PY'
import sys, http.server
leaky = sys.argv[2] == "leaky"; n = [0]
class H(http.server.BaseHTTPRequestHandler):
    server_version = "Apache/2.4.1" if leaky else "Apache"; sys_version = ""
    def log_message(self, *a): pass
    def go(self):
        p = self.path; b = "<html>shop</html>"; c = 200; loc = None
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if p != "/":
            c, b = 404, "not found"
            if leaky:
                c = 200; b = {"/.env": "DB_PASSWORD=x", "/xmlrpc.php": "<methodResponse/>", "/wp-content/uploads/": "Index of /", "/wp-login.php": '<input name="log">'}.get(p, "x")
                if "wp/v2/users" in p: b = '[{"slug":"owner"}]'
                if p == "/?author=1": c, loc = 301, "/author/owner/"
        if self.command == "TRACE" and not leaky: c = 405
        if self.command == "POST" and p == "/door":
            n[0] += 1; c = 429 if n[0] > 4 and not leaky else 200; b = "wrong"
        self.send_response(c)
        if loc: self.send_header("Location", loc)
        if leaky: self.send_header("X-Powered-By", "PHP/8.5")
        else: self.send_header("X-Content-Type-Options", "nosniff"); self.send_header("X-Frame-Options", "SAMEORIGIN")
        self.end_headers(); self.wfile.write(b.encode())
    do_GET = do_POST = do_TRACE = go
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); open(sys.argv[1], "w").write(str(s.server_port)); s.serve_forever()
PY
for m in tight leaky; do python3 -I "$T/s.py" "$T/$m" $m & PIDS="$PIDS $!"; done
for _ in $(seq 1 50); do [ -s "$T/tight" ] && [ -s "$T/leaky" ] && break; sleep 0.1; done
O() { python3 "$REPO/test/outside-check.py" "$@" --delay 0 2>&1; }
o=$(O "http://127.0.0.1:$(cat "$T/tight")"); [ $? = 2 ] && _p "it does not run without --authorized" || _f "authorized" "$o"
o=$(O "http://site.example:$(cat "$T/tight")" --connect 127.0.0.1 --authorized --lockout --login "http://site.example/door" --json "$T/j"); rc=$?
[ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'locks a guesser out' && _p "a tight site passes, the lockout seen" || _f "tight" "rc=$rc $o"
python3 -c "import json,sys; d=json.load(open('$T/j')); sys.exit(0 if len(d['checks'])>25 else 1)" && _p "the results are written as JSON" || _f "json"
o=$(O "http://127.0.0.1:$(cat "$T/leaky")" --authorized --lockout --login "http://127.0.0.1/door"); rc=$?
miss=""; for w in 'no X-Powered-By' 'Server header' 'nosniff' 'framing' '/wp-login.php shows' 'xmlrpc.php' 'REST API lists' 'author=1' '/.env' 'uploads/ is not listed' 'TRACE' 'locks a guesser'; do
  printf '%s' "$o" | grep -F '[FAIL]' | grep -qF -- "$w" || miss="$miss [$w]"; done
[ "$rc" = 1 ] && [ -z "$miss" ] && _p "a leaky one fails on each leak" || _f "leaky" "rc=$rc missed:$miss"
o=$(O "http://127.0.0.1:1" --authorized); [ $? = 2 ] && _p "a site it cannot reach is not a pass" || _f "unreachable" "$o"
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
