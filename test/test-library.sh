#!/usr/bin/env bash
# test-library.sh -- themes and plugins from a WASP Hive (10.80, Hive 2.0)
#
# A real Hive on localhost, a real upload, the real wasp-library.sh. What matters
# is what is refused: the Hive's word alone must never be enough. Shared by the
# WASP and WASP-Hive repositories, like test-hive-report.sh.
#   WASP_TEST_HIVE=<a WASP-Hive checkout> / WASP_TEST_WASP=<a WASP checkout>
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
W="${WASP_TEST_WASP:-}"; H="${WASP_TEST_HIVE:-}"
[ -f "$REPO/payload/bin/wasp-library.sh" ] && W="$REPO"; [ -f "$REPO/hive/library.py" ] && H="$REPO"
echo ""; echo "The Hive's library (10.80)"
if [ -z "$W" ] || [ -z "$H" ] || [ ! -f "$H/hive/library.py" ] || [ ! -f "$W/payload/bin/wasp-library.sh" ]; then
  echo "  [SKIPPED] needs both repositories: WASP_TEST_HIVE / WASP_TEST_WASP"; exit 0; fi
for c in python3 openssl curl jq unzip minisign; do command -v $c >/dev/null 2>&1 || { echo "  [SKIPPED] $c is not here"; exit 0; }; done
[ "$(id -u)" = 0 ] || { echo "  run as root"; exit 1; }
T=$(mktemp -d); SRV=""; trap '[ -z "$SRV" ] || kill "$SRV" 2>/dev/null; rm -rf "${T:?}"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
mkdir -p "$T/hive/data" "$T/bin" "$T/etc" "$T/wp/html/wp-content/themes" "$T/wp/html/wp-content/plugins" "$T/z"
WC="$T/wp/html/wp-content"

# ── Packages ─────────────────────────────────────────────────────────────────
python3 - "$T/z" <<'P'
import sys, zipfile, os
d = sys.argv[1]
def z(name, files, link=None):
    with zipfile.ZipFile(os.path.join(d, name), "w", zipfile.ZIP_DEFLATED) as f:
        for n, c in files.items(): f.writestr(n, c)
        if link:
            i = zipfile.ZipInfo(link); i.external_attr = 0o120777 << 16; f.writestr(i, "/etc/passwd")
th = lambda v: {"acme/style.css": "/*\nTheme Name: Acme Pro\nVersion: %s\n*/" % v, "acme/index.php": "<?php // v%s" % v}
z("acme-2.0.zip", th("2.0")); z("acme-2.10.zip", th("2.10")); z("acme-1.9.zip", th("1.9"))
z("tool.zip", {"tool/readme.txt": "x", "tool/tool.php": "<?php\n/**\n * Plugin Name: Tool\n * Version: 1.0\n */", "__MACOSX/tool/._x": "y"})
z("bad.zip", {"badtool/badtool.php": "<?php\n/* Plugin Name: Bad\n Version: 3 */ eval(base64_decode('eA=='));"})
z("vendor.zip", {"Acme/licence.txt": "x", "Acme/acme.zip": "PK", "Acme/docs/a.html": "x"})
z("slip.zip", {"acme/style.css": "Theme Name: A", "acme/../../evil.php": "x"})
z("link.zip", {"acme/style.css": "Theme Name: A"}, link="acme/l"); z("none.zip", {"stuff/a.txt": "x"}); z("two.zip", {"a/a.php": "<?php /* Plugin Name: A */", "b/b.php": "x"})
open(os.path.join(d, "text.zip"), "w").write("not a zip")
P
minisign -GW -p "$T/pub" -s "$T/key" >/dev/null 2>&1; minisign -GW -p "$T/pub2" -s "$T/key2" >/dev/null 2>&1
PUB=$(sed -n 2p "$T/pub")
# As the Library page says to, with no comment of our own: minisign then writes one
# with tabs in it, and until 2.6 the Hive refused every such signature.
for f in acme-2.0 acme-2.10 acme-1.9 bad; do minisign -S -s "$T/key" -m "$T/z/$f.zip" >/dev/null 2>&1 </dev/null; done
grep -q "$(printf '\t')" "$T/z/acme-2.10.zip.minisig" || echo "  [note] this minisign writes no tab"

# ── The Hive, with one user and two VMs ──────────────────────────────────────
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -keyout "$T/hive/key" -out "$T/hive/crt" -subj /CN=hive.test >/dev/null 2>&1
printf 'LISTEN_ADDR=127.0.0.1\nLISTEN_PORT=%s\nDATA_DIR=%s\nCERT=%s\nKEY=%s\nLIBRARY_PUBKEY=%s\nLIBRARY_MAX_MB=1\n' "$PORT" "$T/hive/data" "$T/hive/crt" "$T/hive/key" "$PUB" > "$T/hive/conf"
SECRET=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP
python3 - "$H/hive" "$T/hive/data/hive.db" "$SECRET" <<'P'
import sys, time; sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True
import hive_server as hs
s = hs.Store(sys.argv[2])
with s.conn() as c: c.execute("INSERT INTO users VALUES ('ops',?,?,0,?,0)", (hs.hash_password("correct horse battery"), sys.argv[3], int(time.time()))); c.execute("INSERT INTO accounts (name, role) VALUES ('ops','admin')")
P
PYTHONDONTWRITEBYTECODE=1 python3 "$H/hive/hive_server.py" --config "$T/hive/conf" 2>"$T/hive/log" & SRV=$!
U="https://127.0.0.1:$PORT"
for _ in 1 2 3 4 5 6 7 8 9 10; do curl -sk "$U/api/v1/ping" 2>/dev/null | grep -q wasp-hive && break; sleep 0.3; done
_enroll() { HIVE_CONF="$T/hive/conf" HIVE_PUBLIC_URL="$U" PYTHONDONTWRITEBYTECODE=1 python3 "$H/hive/hive_admin.py" enroll "$1" | grep 'report.sh enroll'; }
set -- $(_enroll vm-a); printf 'url=%s\nnode=%s\npin=%s\n' "$U" vm-a "$7" > "$T/etc/hive.conf"; printf '%s\n' "$6" > "$T/etc/hive.token"
_enroll vm-b >/dev/null

# What a browser does: sign in, ask for a ticket with a fresh code, upload with it.
cat > "$T/up.py" <<'P'
import base64, json, os, ssl, sys, time, urllib.request, sqlite3
sys.path.insert(0, os.environ["HIVEPY"]); sys.dont_write_bytecode = True
import hive_server as hs
U, S, DB = os.environ["U"], os.environ["SECRET"], os.environ["DB"]
ctx = ssl._create_unverified_context(); ck = ""
def call(p, body=None, hdr=None):
    r = urllib.request.Request(U + p, data=body, headers=dict(hdr or {}, Cookie=ck))
    try: x = urllib.request.urlopen(r, context=ctx)
    except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or b"{}"), e.headers
    return x.status, json.loads(x.read() or b"{}"), x.headers
def code():          # a code is good once; the test does not wait 30 seconds for the next
    c = sqlite3.connect(DB); c.execute("UPDATE users SET totp_last_step=0"); c.commit(); c.close()
    return hs.totp_at(S, int(time.time() // 30))
def login():
    global ck
    s, _, h = call("/api/v1/login", json.dumps({"user": "ops", "password": "correct horse battery", "totp": code()}).encode())
    assert s == 200, s; ck = h["Set-Cookie"].split(";")[0]
def ticket(c=None): return call("/api/v1/library/ticket", json.dumps({"totp": c or code()}).encode())
def upload(path, sig=None, nodes=None, tk=None):
    h = {"X-Hive-Ticket": ticket()[1].get("ticket", "") if tk is None else tk, "Content-Type": "application/octet-stream"}
    if sig: h["X-Hive-Signature"] = base64.b64encode(open(sig, "rb").read()).decode()
    if nodes is not None: h["X-Hive-Nodes"] = json.dumps(nodes)
    return call("/api/v1/library/upload", open(path, "rb").read(), h)[:2]
P
export HIVEPY="$H/hive" U SECRET DB="$T/hive/data/hive.db" Z="$T/z" KEY2="$T/key2"
python3 - "$T" <<'P' > "$T/up.out" 2>&1
import sys, os, hashlib; sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True
from up import *; import up
Z = os.environ["Z"]; n = lambda f: os.path.join(Z, f)
def t(ok, what, got=""): print(("P " if ok else "F ") + what + ("" if ok else "\t" + str(got)))
s = call("/api/v1/library/ticket", b'{"totp":"123456"}'); t(s[0] == 401, "nobody signed in: no ticket", s[:2])
login()
s = ticket("000000"); t(s[0] == 403, "a wrong code buys no upload", s[:2])
s = upload(n("tool.zip"), tk=""); t(s[0] == 403, "being signed in is not enough: an upload needs a fresh code", s)
tk = ticket()[1]["ticket"]; a = upload(n("tool.zip"), tk=tk); b = upload(n("tool.zip"), tk=tk)
t(a[0] == 200 and a[1]["slug"] == "tool" and a[1]["version"] == "1.0" and a[1]["signature"] == "none" and b[0] == 403, "a plugin is recognised and kept; the code was good for one upload", (a, b))
sh = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
many = lambda f: call("/api/v1/library/ticket", json.dumps({"totp": code(), "files": f}).encode())
tk = many([sh(n("tool.zip")), "a" * 64])[1]["ticket"]; a = upload(n("tool.zip"), tk=tk); b = upload(n("tool.zip"), tk=tk); c = upload(n("acme-2.0.zip"), tk=tk)
t(a[0] == 200 and b[0] != 200 and c[0] != 200 and "not the file" in c[1]["error"], "one code for several files: each named file once, and no other", (a[:2], b[:2], c[:2]))
s = call("/api/v1/library/remove", json.dumps({"sha256": sh(n("tool.zip"))}).encode(), {"X-Hive-Ticket": tk}); t(s[0] == 403, "...and it removes nothing", s[:2])
s = [many(x)[0] for x in ([], ["x"], ["a" * 64] * 21, "a" * 64)]; t(s == [400] * 4, "...a wrong list of files is refused", s)
c = code(); ticket(c); s = call("/api/v1/library/ticket", json.dumps({"totp": c}).encode()); t(s[0] == 403, "the same code twice is refused", s[:2])
s = upload(n("acme-2.10.zip"), n("acme-2.10.zip.minisig")); t(s[0] == 200 and s[1]["signature"] == "good" and s[1]["kind"] == "theme", "a signed theme: the signature is checked", s)
s = upload(n("acme-2.0.zip"), n("acme-2.10.zip.minisig")); t(s[0] == 400 and "signature" in s[1]["error"], "another file's signature is refused", s)
s = upload(n("bad.zip"), n("bad.zip.minisig")); t(s[0] == 200 and any("hidden code" in x for x in s[1]["notes"]), "code that deserves a look is pointed out", s)
for f, w in (("text.zip", "not a zip"), ("vendor.zip", "zip inside"), ("slip.zip", "outside"), ("link.zip", "symbolic"), ("none.zip", "no theme or plugin"), ("two.zip", "no theme or plugin")):
    s = upload(n(f)); t(s[0] == 400 and w in s[1]["error"], "refused, with the reason: " + f, s)
open(n("big.zip"), "wb").write(b"x" * 1100000); s = upload(n("big.zip")); t(s[0] in (413, 403) and s[0] == 413, "larger than the limit: refused before it is read", s)
s = upload(n("acme-1.9.zip"), n("acme-1.9.zip.minisig"), nodes=["vm-b"]); t(s[0] == 200, "a package can be for one site only", s)
s = upload(n("acme-1.9.zip"), nodes=["nobody"]); t(s[0] == 400, "...but not for one that is not enrolled", s)
s = call("/api/v1/library/ticket", b'{"totp":"123456"}', {"Origin": "https://evil.example"}); t(s[0] == 403 and "cross" in s[1]["error"], "another website cannot do it through the browser", s[:2])
s = call("/api/v1/library"); t(s[0] == 200 and len(s[1]["packages"]) == 4 and not [k for k in s[1]["packages"][0] if k == "sig"], "the page lists them", s[1])
P
while IFS="$(printf '\t')" read -r l why; do case "$l" in "P "*) _p "${l#P }" ;; "F "*) _f "${l#F }" "$why" ;; *) _f "upload script" "$l $why" ;; esac; done < "$T/up.out"
ls -A "$T/hive/data/library" | grep -q '^\.upload' && _f "a refused upload was left behind" || _p "a refused upload leaves nothing behind"

# ── The VM ───────────────────────────────────────────────────────────────────
cat > "$T/bin/wp-plugins.sh" <<'S'
#!/bin/sh
# install-file FILE --sha256 H [--activate]
[ "$(sha256sum "$2" | cut -d' ' -f1)" = "$4" ] || exit 1
[ ! -e "$WC/../../../half" ] || { mkdir -p "$WC/plugins/tool" "$WC/themes/acme"; for d in plugins/tool themes/acme; do [ -e "$WC/$d/keepme" ] || rm -rf "${WC:?}/$d"; done; k=plugins; unzip -l "$2" | grep -q '/style.css$' && k=themes; n=$(unzip -l "$2" | awk '$4 ~ /\// { split($4, p, "/"); print p[1]; exit }'); rm -rf "${WC:?}/$k/$n"; mkdir -p "$WC/$k/$n"; echo half > "$WC/$k/$n/partial.txt"; exit 1; }
k=plugins; unzip -l "$2" | grep -q '/style.css$' && k=themes
unzip -q -o "$2" -d "$WC/$k" -x '__MACOSX/*' && echo "$*" >> "$LOG"
case "$*" in *--activate*) [ -e "$WC/../../../noact" ] || echo "  ✔  Activated and verified active: x" ;; esac
S
printf '#!/bin/sh\n[ ! -e "%s/noyara" ] || { echo "    yara is not installed"; exit 0; }\ngrep -rlq "eval(base64" "$2" && { printf "CRITICAL\\twebshell\\tbadtool.php\\n" >> "$WASP_FINDINGS_OUT"; exit 1; }\necho "No signature matches"\n' "$T" > "$T/bin/wp-malware-scan.sh"
printf '#!/bin/sh\n[ ! -e "%s/down" ]\n' "$T" > "$T/bin/wp-health-check.sh"; chmod +x "$T/bin/"*
export WC LOG="$T/log"; : > "$LOG"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
_suite() { L=$1; SH=$2; PP=$3
  rm -rf "${WC:?}/themes/acme" "${WC:?}/plugins/tool" "$T/etc/library.pub" "$T/keep"; : > "$LOG"
  l() { env WASP_ETC="$T/etc" WASP_BIN="$T/bin" WASP_LIBRARY_KEEP="$T/keep" WASP_WP_ROOT="$T/wp" PATH="$PP" $SH "$W/payload/bin/wasp-library.sh" "$@" 2>&1 </dev/null; }
  o=$(l list); { printf '%s\n' "$o" | grep -qE 'theme +acme +2\.10 +- +1 MB +yes' && printf '%s\n' "$o" | grep -qE 'plugin +tool +1\.0 +- +1 MB +no' && ! printf '%s' "$o" | grep -q '1\.9'; } \
    && _p "$L: the list: what is here, what is there, and nothing that is for another site" || _f "$L: list" "$o"
  o=$(l install tool); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'not signed' && [ ! -d "$WC/plugins/tool" ]; } && _p "$L: not signed and no SHA-256: refused" || _f "$L: unsigned" "$o"
  o=$(l install tool --sha256 "$(printf '%064d' 0)"); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'None of the Hive'; } && _p "$L: a SHA-256 the Hive does not have: refused" || _f "$L: wrong sha" "$o"
  o=$(l install tool --sha256 "$(sha256sum "$T/z/tool.zip" | cut -d' ' -f1)" --activate); rc=$?; { [ $rc = 0 ] && [ -f "$WC/plugins/tool/tool.php" ] && grep -q -- --activate "$LOG"; } && _p "$L: with the SHA-256 from your computer: installed" || _f "$L: sha install" "$o"
  o=$(l install acme); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'does not know your key'; } && _p "$L: signed, but no key here: refused" || _f "$L: no key" "$o"
  l key 'RWbad;id' >/dev/null && _f "$L: a wrong key was taken" || _p "$L: a key that is none is refused"
  l key "$(sed -n 2p "$T/pub2")" >/dev/null; o=$(l install acme); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'SIGNATURE IS NOT VALID' && [ ! -d "$WC/themes/acme" ]; } && _p "$L: signed with another key: refused" || _f "$L: other key" "$o"
  l key "$PUB" >/dev/null; o=$(l check acme); { printf '%s' "$o" | grep -q 'only the check' && [ ! -d "$WC/themes/acme" ]; } && _p "$L: check installs nothing" || _f "$L: check" "$o"
  o=$(l install acme); rc=$?; { [ $rc = 0 ] && grep -q '2\.10' "$WC/themes/acme/style.css" && printf '%s' "$o" | grep -q 'Signed with your key'; } && _p "$L: signed with your key: installed" || _f "$L: signed install" "$o"
  o=$(l install bad); printf '%s' "$o" | grep -q 'has no bad' && _p "$L: a name the Hive does not have" || _f "$L: unknown name" "$o"
  o=$(l install badtool); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'malware rules found' && [ ! -d "$WC/plugins/badtool" ]; } && _p "$L: malware in a package you signed: refused" || _f "$L: malware" "$o"
  : > "$T/noyara"; o=$(l install acme); rc=$?; rm -f "$T/noyara"; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'scan did not run'; } && _p "$L: a scan that did not run is not a clean one" || _f "$L: no yara" "$o"
  # The same name again: newer is kept and can be undone; older is refused.
  sed -i 's/2\.10/2.9/' "$WC/themes/acme/style.css"; : > "$T/down"; o=$(l install acme); rc=$?; rm -f "$T/down"
  { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'from before is back' && grep -q 'Version: 2\.9' "$WC/themes/acme/style.css"; } && _p "$L: the site stops answering: the old version is put back" || _f "$L: rollback" "$o"
  o=$(l install acme) && l undo acme >/dev/null && grep -q 'Version: 2\.9' "$WC/themes/acme/style.css" && _p "$L: 2.9 to 2.10 is newer; undo brings 2.9 back" || _f "$L: undo" "$o"
  # 10.81, after an outside review: what fails halfway leaves nothing behind.
  : > "$T/half"; o=$(l install acme); rc=$?; rm -f "$T/half"
  { [ $rc != 0 ] && grep -q 'Version: 2\.9' "$WC/themes/acme/style.css" && [ ! -e "$WC/themes/acme/partial.txt" ]; } && _p "$L: half an install (a full disk): the whole old version is put back" || _f "$L: half" "$o $(ls "$WC/themes/acme")"
  printf '#!/bin/sh\ncase "$2" in */themes/acme) case "$1" in */back/*) mkdir -p "$2"; echo x > "$2/partial.txt"; exit 1 ;; esac ;; esac\nexec %s "$@"\n' "$(PATH=$PP command -v mv)" > "$T/bin/mv"; chmod +x "$T/bin/mv"
  o=$(PP="$T/bin:$PP"; l undo acme); rc=$?; rm -f "$T/bin/mv"
  { [ $rc != 0 ] && grep -q 'Version: 2\.9' "$WC/themes/acme/style.css" && [ ! -e "$WC/themes/acme/partial.txt" ]; } && _p "$L: putting back fails halfway: what was live is live again, whole" || _f "$L: half undo" "$o $(ls "$WC/themes/acme")"
  rm -rf "${WC:?}/plugins/tool"; ts=$(sha256sum "$T/z/tool.zip" | cut -d' ' -f1); : > "$T/down"; o=$(l install tool --sha256 "$ts" --activate); rc=$?; rm -f "$T/down"
  { [ $rc != 0 ] && [ ! -d "$WC/plugins/tool" ] && [ -f "$T/keep/failed-tool/tool.php" ]; } && _p "$L: a new plugin that takes the site down is taken out" || _f "$L: new, down" "$o"
  : > "$T/noact"; o=$(l install tool --sha256 "$ts" --activate); rc=$?; rm -f "$T/noact"; { [ $rc != 0 ] && [ ! -d "$WC/plugins/tool" ]; } && _p "$L: asked to be active, and it is not: that is no success" || _f "$L: not active" "$o"
  sed -i 's/2\.9/2.10-beta2/' "$WC/themes/acme/style.css"; o=$(l install acme); rc=$?; [ $rc = 0 ] && _p "$L: 2.10-beta2 to 2.10 is newer" || _f "$L: beta" "$o"
  sed -i 's/Version: 2\.10/Version: 2.10.0/' "$WC/themes/acme/style.css"; o=$(l install acme); rc=$?; [ $rc = 0 ] && _p "$L: 2.10.0 and 2.10 are the same" || _f "$L: 2.10.0" "$o"
  cp "$T/keep/versions" "$T/v"; printf 'theme/acme\t2.12\n' > "$T/keep/versions"; mv "$WC/themes/acme" "$T/away"; o=$(l install acme); rc=$?; mv "$T/away" "$WC/themes/acme"; cp "$T/v" "$T/keep/versions"
  { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'has had 2.12'; } && _p "$L: removed first, then offered as an older one: refused" || _f "$L: floor" "$o"
  o=$(WASP_LIBRARY_MAX_MB=0 l install tool --sha256 "$ts"); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'Nothing was unpacked'; } && _p "$L: too much inside: refused before it is unpacked" || _f "$L: size" "$o"
  sed -i 's/2\.10/2.11/' "$WC/themes/acme/style.css"; o=$(l install acme); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'older than 2.11'; } && _p "$L: signed, but older than what is here: refused" || _f "$L: downgrade" "$o"
  # The Hive's owner is hostile: a good signature on another package, another name.
  python3 - "$DB" <<'P'
import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); c.execute("UPDATE library SET slug='tool2' WHERE slug='acme' AND version='2.10'"); c.commit()
P
  o=$(l install tool2); rc=$?; { [ $rc != 0 ] && printf '%s' "$o" | grep -q "not tool2"; } && _p "$L: a signed package under another's name: refused" || _f "$L: renamed" "$o"
  python3 -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(\"UPDATE library SET slug='acme' WHERE slug='tool2'\"); c.commit()" "$DB"
  rm -rf "${WC:?}/themes/acme"; f="$T/hive/data/library/$(sha256sum "$T/z/acme-2.10.zip" | cut -d' ' -f1).zip"; cp "$f" "$T/save"; cp "$T/z/acme-2.0.zip" "$f"
  o=$(l install acme); rc=$?; cp "$T/save" "$f"; { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'NOT VALID' && [ ! -d "$WC/themes/acme" ]; } && _p "$L: the file changed on the Hive after signing: refused" || _f "$L: swapped file" "$o"
  cp "$T/etc/hive.conf" "$T/c"; sed -i 's#^pin=.*#pin=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=#' "$T/etc/hive.conf"; o=$(l list); rc=$?; cp "$T/c" "$T/etc/hive.conf"
  { [ $rc != 0 ] && printf '%s' "$o" | grep -q 'not the one this VM knows'; } && _p "$L: another machine in the Hive's place: nothing is fetched" || _f "$L: pin" "$o"
  [ -z "$(find "$T/keep" -name '.work.*')" ] && _p "$L: no work files are left" || _f "$L: left" "$(ls -A "$T/keep")"
}
_suite sh sh "$T/bin:$PATH"
if [ -n "$BB" ]; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do case $a in sh|unzip|awk|sed|grep|cut|sort|tr|tar|find|head|tail|df|stat|mktemp|sha256sum|cat|cp|mv|rm|mkdir|chmod|id|ls) ln -s "$BB" "$T/bb/$a" ;; esac; done
  _suite BusyBox "$BB sh" "$T/bb:$PATH"
else echo "  [SKIP] BusyBox is not here"; fi
c=$(curl -sk -o /dev/null -w '%{http_code}' "$U/api/v1/packages"); [ "$c" = 401 ] && _p "without a VM's token the library gives nothing" || _f "no token" "$c"
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
