#!/usr/bin/env python3
"""
outside-check.py — what a WASP site gives away to a stranger.

Run it from a workstation, never from the VM, against a site you run or have
written permission to test. It asks ordinary questions: a few dozen GET requests,
one a second. It exploits nothing, uploads nothing and changes nothing.

  python3 test/outside-check.py https://site.example --authorized
      --connect 192.0.2.10     connect there instead of what DNS says (a test VM)
      --insecure               accept a self-signed certificate
      --lockout                also send 6 wrong logins to --login URL, for a user
                               name that cannot exist, and expect to be locked out
      --login URL              the site's own login address (for --lockout)
      --json FILE              the results as JSON
      --delay S                seconds between requests (default 1)

Some of these paths are what CrowdSec watches for: your address may be banned
for a while afterwards. That is the site working. Exit 0 all passed, 1 a check
failed, 2 it could not run.
"""
import argparse, http.client, json, re, secrets, socket, ssl, sys, time
from urllib.parse import urlsplit, urlencode

a = argparse.ArgumentParser(add_help=True)
a.add_argument("url"); a.add_argument("--authorized", action="store_true"); a.add_argument("--connect")
a.add_argument("--insecure", action="store_true"); a.add_argument("--lockout", action="store_true")
a.add_argument("--login"); a.add_argument("--json"); a.add_argument("--delay", type=float, default=1.0)
a = a.parse_args()
u = urlsplit(a.url)
if u.scheme not in ("http", "https") or not u.hostname:
    sys.exit("Give the site's address, e.g. https://site.example")
if not a.authorized:
    print("Add --authorized to confirm you run this site or have written permission to test it.", file=sys.stderr); sys.exit(2)
if a.lockout and not a.login:
    print("--lockout needs --login URL", file=sys.stderr); sys.exit(2)
TLS = u.scheme == "https"; PORT = u.port or (443 if TLS else 80); IP = a.connect or u.hostname
res = []

def ctx():
    c = ssl.create_default_context()
    if a.insecure: c.check_hostname = False; c.verify_mode = ssl.CERT_NONE
    return c

def req(path, method="GET", body=None, headers=None):
    time.sleep(a.delay)
    s = socket.create_connection((IP, PORT), 20)
    if TLS: s = ctx().wrap_socket(s, server_hostname=u.hostname)
    c = http.client.HTTPConnection(u.hostname, PORT, timeout=20); c.sock = s
    h = {"Host": u.netloc, "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) wasp-outside-check", "Accept": "*/*", "Connection": "close"}
    h.update(headers or {})
    c.request(method, path, body, h); r = c.getresponse(); d = r.read(400000).decode("utf-8", "replace"); c.close()
    return r.status, {k.lower(): v for k, v in r.getheaders()}, d

def say(ok, name, detail=""):
    st = {True: "PASS", False: "FAIL", None: "INFO"}[ok]
    res.append({"result": st, "check": name, "detail": detail}); print(f"  [{st}] {name}" + (f"\n         {detail}" if detail and ok is not True else ""))

try:
    st, h, front = req("/")
except Exception as e:
    print(f"Could not reach {a.url}: {e}", file=sys.stderr); sys.exit(2)
print(f"Outside check of {a.url}\n")
say(st == 200, "the front page answers", f"HTTP {st}")

print("\n── What the answers say about themselves")
if TLS: say("strict-transport-security" in h, "HSTS is set")
say(h.get("x-content-type-options", "").lower() == "nosniff", "X-Content-Type-Options: nosniff")
say("x-frame-options" in h or "frame-ancestors" in h.get("content-security-policy", ""), "framing by other sites is refused")
say("x-powered-by" not in h, "no X-Powered-By", h.get("x-powered-by", ""))
say(not re.search(r"\d", h.get("server", "")), "the Server header has no version", h.get("server", ""))
g = re.search(r'<meta[^>]+generator[^>]+content="WordPress ([\d.]+)', front, re.I)
say(not g, "the page does not state its WordPress version", g.group(1) if g else "")

print("\n── The login")
form = re.compile(r'name="(log|pwd)"')
for p in ("/wp-login.php", "/wp-admin/"):
    st, h, d = req(p); say(not form.search(d), f"{p} shows a stranger no login form", f"HTTP {st}")
st, h, d = req("/xmlrpc.php", "POST", "<?xml version='1.0'?><methodCall><methodName>system.listMethods</methodName></methodCall>", {"Content-Type": "text/xml"})
say("methodResponse" not in d, "xmlrpc.php answers no calls", f"HTTP {st}")

print("\n── User names")
st, h, d = req("/?rest_route=/wp/v2/users"); say(not re.search(r'"slug"\s*:', d), "the REST API lists no users", f"HTTP {st}")
st, h, d = req("/?author=1"); say("/author/" not in h.get("location", ""), "?author=1 does not lead to a user name", h.get("location", ""))
st, h, d = req("/wp-sitemap-users-1.xml"); say(not (st == 200 and "/author/" in d), "there is no users sitemap", f"HTTP {st}")
st, h, d = req("/?" + urlencode({"rest_route": "/oembed/1.0/embed", "url": f"{u.scheme}://{u.netloc}/"})); say("author_url" not in d, "oEmbed names no author", f"HTTP {st}")

print("\n── Files that should not be there")
leak = {"/.env": r"^\w+=", "/.git/HEAD": r"^ref:|^[0-9a-f]{40}", "/wp-config.php": r"DB_|<\?php", "/wp-config.php.bak": r"DB_|<\?php", "/wp-config.php~": r"DB_|<\?php",
        "/wp-config.php.save": r"DB_|<\?php", "/wp-content/debug.log": r"PHP |Stack trace|\[\d", "/error_log": r"PHP |\[\d", "/backup.sql": r"CREATE TABLE|INSERT INTO",
        "/database.sql": r"CREATE TABLE|INSERT INTO", "/phpinfo.php": r"phpinfo|PHP Version", "/readme.html": r"WordPress", "/wp-admin/install.php": r"language|setup"}
for p, rx in leak.items():
    st, h, d = req(p); say(not (st == 200 and re.search(rx, d, re.M)), f"{p} gives nothing away", f"HTTP {st}, and its content matches")
for p in ("/wp-content/uploads/", "/wp-content/plugins/", "/wp-includes/"):
    st, h, d = req(p); say("Index of" not in d, f"{p} is not listed", f"HTTP {st}")
st, h, d = req("/wp-content/uploads/wasp-check-not-there.php")
say(True if st == 403 else None, "PHP under uploads is refused by rule, not only missing", f"HTTP {st}: could be a plain 'not found'; check the rule on the VM")
st, h, d = req("/", "TRACE"); say(st in (400, 403, 405, 501), "TRACE is refused", f"HTTP {st}")

if TLS:
    print("\n── TLS")
    for name, v in (("1.0", ssl.TLSVersion.TLSv1), ("1.1", ssl.TLSVersion.TLSv1_1)):
        c = ctx(); c.check_hostname = False; c.verify_mode = ssl.CERT_NONE
        try:
            c.set_ciphers("ALL:@SECLEVEL=0"); c.minimum_version = v; c.maximum_version = v
            with socket.create_connection((IP, PORT), 10) as s, c.wrap_socket(s, server_hostname=u.hostname): say(False, f"TLS {name} is refused")
        except (ssl.SSLError, OSError): say(True, f"TLS {name} is refused (or this computer cannot offer it)")

if a.lockout:
    print("\n── Six wrong logins")
    l = urlsplit(a.login); path = (l.path or "/") + ("?" + l.query if l.query else "")
    if l.hostname != u.hostname: say(False, "--login is on another host; not sent")
    else:
        d = ""; cut = False; who = "nobody-" + secrets.token_hex(4)
        for _ in range(6):
            try: st, h, d = req(path, "POST", urlencode({"log": who, "pwd": secrets.token_hex(8), "wp-submit": "Log In"}), {"Content-Type": "application/x-www-form-urlencoded", "Cookie": "wordpress_test_cookie=WP%20Cookie%20check"})
            except OSError: cut = True; break
        say(cut or st in (403, 429) or bool(re.search(r"too many|locked|try again", d, re.I)), "the login locks a guesser out", f"HTTP {st} after 6 attempts")

bad = [r for r in res if r["result"] == "FAIL"]
print(f"\n  {len([r for r in res if r['result'] == 'PASS'])} passed, {len(bad)} failed, {len([r for r in res if r['result'] == 'INFO'])} to look at")
if a.json: json.dump({"site": a.url, "at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "checks": res}, open(a.json, "w"), indent=1)
sys.exit(1 if bad else 0)
