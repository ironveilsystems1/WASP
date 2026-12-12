#!/usr/bin/env python3
"""test-linkcheck.py — where a site's links to other sites lead now (10.34).

The case: a school linked to a church; the church's domain lapsed and a
gambling site bought it. Nothing on the school's site changed. This checks
that linkcheck.py sees it from every angle it claims -- the family filter,
the registry record, the page itself, a parking page, a redirect -- that it
never calls a filter it could not reach "clean", and that it will not let a
link in a WordPress database make the Hive fetch an internal address.

The DNS-over-HTTPS and registry answers are stood in (their documented JSON
shapes); the pages are served by a real HTTP server on 127.0.0.1, fetched by
the real code with only the public-address rule relaxed. The Hive end is
driven through its real ingest and node API.

    python3 test/test-linkcheck.py
"""
import http.server
import json
import os
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import http.client

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(REPO, "hive"))
import linkcheck as lc  # noqa: E402
import hive_server as hs  # noqa: E402

DAY = 86400
NOW = int(time.time())


def iso(t):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


# ── Stand-ins ────────────────────────────────────────────────────────────────
PAGES = {
    "/church": (200, {}, "<html><head><title>St Mary's Parish Church</title>"
                         "<meta name=\"description\" content=\"Services, baptisms and the parish hall\"></head>"
                         "<body>Sunday services at 10am. Choir practice. Coffee morning.</body></html>"),
    "/casino": (200, {}, "<html><head><title>Best Online Casino UK 2026 | 200 Free Spins</title></head>"
                         "<body>Play slots now</body></html>"),
    "/quiet-casino": (200, {}, "<html><head><title>St Marys</title></head><body>Welcome! Try our roulette, "
                               "blackjack and poker tables, and the jackpot of the week.</body></html>"),
    "/parked": (200, {}, "<html><head><title>stmarys-church.org.uk</title></head><body>This domain is for sale! "
                         "Make an offer.</body></html>"),
    "/rta": (200, {}, "<html><head><title>Welcome</title><meta name=\"rating\" content=\"RTA-5042-1996-1400-1577-RTA\">"
                      "</head><body>enter</body></html>"),
    "/moved": (301, {"Location": "/church"}, ""),
    "/refresh": (200, {}, "<html><head><meta http-equiv=\"refresh\" content=\"0; url=/casino\"></head></html>"),
    "/loop": (302, {"Location": "/loop"}, ""),
    "/poker-night": (200, {}, "<html><head><title>PTA news</title></head><body>Poker night raised 300 pounds "
                              "for the library.</body></html>"),
}


class PageServer(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        code, hdr, body = PAGES.get(self.path, (404, {}, "nope"))
        self.send_response(code)
        for k, v in hdr.items():
            self.send_header(k, v)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(body.encode())


class FakeNet(lc.Net):
    """DNS-over-HTTPS and RDAP answered from tables, in Cloudflare's and
    RFC 9083's JSON shapes; pages fetched for real from the local server."""

    def __init__(self, port, family=None, public=None, rdap=None, filter_up=True, **kw):
        super().__init__(allow_private=True, **kw)
        self.port = port
        self.family = family or {}       # name -> "adult" | "malware"
        self.public = public or {}       # name -> "nx"
        self.reg = rdap or {}            # domain -> epoch | 404 | {record fields}
        self.filter_up = filter_up
        self.asked = []

    def get_json(self, url, accept="application/json"):
        self.asked.append(url)
        if url.startswith("https://data.iana.org/"):
            return 200, {"services": [[["uk"], ["https://rdap.nominet.example/"]], [["example"], ["https://rdap.example/"]],
                                      [["com", "net"], ["http://old.example/", "https://rdap.verisign.example/com/v1/"]]]}
        if url.startswith("https://rdap.registrar.example/domain/"):
            # The registrar's own record (RFC 9083 shape), where the registry points.
            v = self.reg.get(url.rsplit("/", 1)[1]) or {}
            return 200, {"events": [{"eventAction": "expiration", "eventDate": iso(v["registrar_expires"])}]
                         if v.get("registrar_expires") else [], "status": v.get("registrar_status", [])}
        if "/domain/" in url:
            dom = url.rsplit("/domain/", 1)[1]
            v = self.reg.get(dom)
            if v == 404:
                return 404, None
            if v is None:
                return 200, {"events": [{"eventAction": "last changed", "eventDate": "2025-01-01T00:00:00Z"}]}
            if not isinstance(v, dict):
                v = {"registered": v}
            rec = {"events": [{"eventAction": "registration", "eventDate": iso(v["registered"])}],
                   "status": v.get("status", ["client transfer prohibited"]),
                   "nameservers": [{"objectClassName": "nameserver", "ldhName": n.upper()}
                                   for n in v.get("ns", ["ns1.church-host.example", "ns2.church-host.example"])],
                   "entities": [{"objectClassName": "entity", "roles": ["registrar"],
                                 "vcardArray": ["vcard", [["version", {}, "text", "4.0"],
                                                          ["fn", {}, "text", v.get("registrar", "GoDaddy.com, LLC")]]]}]}
            if v.get("expires"):
                rec["events"].append({"eventAction": "expiration", "eventDate": iso(v["expires"])})
            if v.get("related"):
                rec["links"] = [{"rel": "related", "type": "application/rdap+json",
                                 "href": "https://rdap.registrar.example/domain/" + dom}]
            return 200, rec
        name = url.split("name=")[1].split("&")[0]
        which = "family" if "family." in url else "security" if "security." in url else "public"
        if which == "family" and not self.filter_up:
            return 200, {"Status": 0, "Answer": [{"type": 1, "data": "203.0.113.7"}]}  # intercepted: never 0.0.0.0
        if name == lc.FAMILY_CANARY and which == "family":
            return 200, {"Status": 0, "Answer": [{"type": 1, "data": "0.0.0.0"}]}
        cat = self.family.get(name)
        if which == "public" and self.public.get(name) == "nx":
            return 200, {"Status": 3}
        if (which == "family" and cat) or (which == "security" and cat == "malware"):
            return 200, {"Status": 0, "Answer": [{"type": 1, "data": "0.0.0.0"}]}
        return 200, {"Status": 0, "Answer": [{"type": 5, "data": "cdn.example."}, {"type": 1, "data": "198.51.100.4"}]}

    def fetch(self, url):
        # Every domain is served by the one local server; the path picks the page.
        u = lc.urllib.parse.urlsplit(url)
        local = "http://127.0.0.1:%d%s" % (self.port, u.path or "/")
        r = lc.Net.fetch(self, local)
        r["final_url"] = r["final_url"].replace("http://127.0.0.1:%d" % self.port, "https://" + u.hostname)
        return r


class Pieces(unittest.TestCase):
    def test_registrable(self):
        for host, want in (("www.stmarys.org.uk", "stmarys.org.uk"), ("stmarys.org.uk", "stmarys.org.uk"),
                           ("a.b.example.com", "example.com"), ("example.com", "example.com"),
                           ("www.lincoln.k12.ne.us", "lincoln.k12.ne.us"), ("parish.sch.uk", "parish.sch.uk"),
                           ("www.school.sch.uk", "school.sch.uk")):
            self.assertEqual(lc.registrable(host), want, host)

    def test_classify(self):
        self.assertEqual(lc.classify("Best Online Casino UK", "", "", "https://x.example/")[0], "gambling")
        self.assertEqual(lc.classify("St Mary's", "", "roulette blackjack poker jackpot", "https://x.example/")[0], "gambling")
        self.assertIsNone(lc.classify("PTA news", "", "Poker night raised money for the library", "https://x.example/")[0],
                          "one word in the body is a poker night, not a casino")
        self.assertEqual(lc.classify("x", "", "", "https://www.sedo.com/search?d=x")[0], "parked")
        self.assertEqual(lc.classify("x", "", "This domain is for sale", "https://x.example/")[0], "parked")
        self.assertEqual(lc.classify("x", "", "RTA-5042-1996-1400-1577-RTA", "https://x.example/")[0], "adult")
        self.assertEqual(lc.classify("Home", "", "", "https://bestcasinoslots.example/")[0], "gambling")
        self.assertIsNone(lc.classify("St Mary's Parish Church", "Services", "Choir practice", "https://stmarys.example/")[0])


class Domains(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), PageServer)
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()

    def check(self, net, dom, path, linked_by=0, baseline=None):
        r = lc.check_domain(net, dom, "https://%s%s" % (dom, path))
        return r, lc.verdict(r, linked_by, baseline)

    def test_the_church_that_became_a_casino(self):
        net = FakeNet(self.port, rdap={"stmarys-church.org.uk": NOW - 30 * DAY})
        r, (lvl, why) = self.check(net, "stmarys-church.org.uk", "/casino", linked_by=NOW - 3 * 365 * DAY)
        self.assertEqual(lvl, "bad")
        self.assertTrue(any("looks like gambling" in w and "Casino" in w for w in why), why)
        self.assertTrue(any("registered again on" in w and "new owner" in w for w in why), why)
        self.assertEqual(r["family"], "clean", "Cloudflare's filter does not class gambling; the page check does")

    def test_a_church_that_is_still_a_church(self):
        net = FakeNet(self.port, rdap={"stmarys.org.uk": NOW - 15 * 365 * DAY})
        r, (lvl, why) = self.check(net, "stmarys.org.uk", "/church", linked_by=NOW - 2 * 365 * DAY)
        self.assertEqual((lvl, why), ("ok", []))
        self.assertEqual(r["title"], "St Mary's Parish Church")

    def test_quiet_casino_by_its_words(self):
        r, (lvl, why) = self.check(FakeNet(self.port), "stmarys.example", "/quiet-casino")
        self.assertEqual(lvl, "bad", why)

    def test_poker_night_is_not_a_casino(self):
        self.assertEqual(self.check(FakeNet(self.port), "pta.example", "/poker-night")[1][0], "ok")

    def test_family_filter_adult_and_malware(self):
        net = FakeNet(self.port, family={"adult.example": "adult", "bad.example": "malware"})
        self.assertTrue(any("adult content" in w for w in self.check(net, "adult.example", "/church")[1][1]))
        self.assertTrue(any("malware" in w for w in self.check(net, "bad.example", "/church")[1][1]))

    def test_filter_not_reached_is_never_clean(self):
        net = FakeNet(self.port, family={"adult.example": "adult"}, filter_up=False)
        r, (lvl, _) = self.check(net, "adult.example", "/church")
        self.assertEqual(r["family"], "unavailable")
        self.assertEqual(lvl, "ok", "the other checks still decide")
        self.assertNotIn("security.", " ".join(net.asked))

    def test_lapsed_domain(self):
        net = FakeNet(self.port, public={"oldclub.example": "nx"}, rdap={"oldclub.example": 404})
        r, (lvl, why) = self.check(net, "oldclub.example", "/church")
        self.assertEqual(lvl, "bad")
        self.assertTrue(any("no longer registered" in w for w in why), why)
        net.reg["oldclub.example"] = None
        why = self.check(net, "oldclub.example", "/church")[1][1]
        self.assertTrue(any("does not resolve" in w for w in why), "registered but not resolving (on hold): %s" % why)
        self.assertEqual(r["final_url"], "", "a name that does not resolve is not fetched")

    def test_parked_and_rta(self):
        self.assertTrue(any("for sale" in w for w in self.check(FakeNet(self.port), "p.example", "/parked")[1][1]))
        self.assertTrue(any("adult" in w for w in self.check(FakeNet(self.port), "r.example", "/rta")[1][1]))

    def test_redirects_followed(self):
        r, (lvl, _) = self.check(FakeNet(self.port), "m.example", "/moved")
        self.assertEqual((r["title"], lvl), ("St Mary's Parish Church", "ok"))
        r, (lvl, _) = self.check(FakeNet(self.port), "f.example", "/refresh")
        self.assertEqual(lvl, "bad", "a meta refresh to a casino is a redirect to a casino")
        r, _ = self.check(FakeNet(self.port), "l.example", "/loop")
        self.assertEqual(r["error"], "too many redirects")

    # ── 10.35: sold by the registrar before it was deleted (GoDaddy) ──────
    # The registration date never changes on that path, so the "registered
    # again" rule cannot see it. Caught while it lapses, and after the sale.
    def test_lapsing_on_hold(self):
        net = FakeNet(self.port, rdap={"stmarys.example": {"registered": NOW - 20 * 365 * DAY,
                                                         "status": ["client hold", "auto renew period"]}})
        r, (lvl, why) = self.check(net, "stmarys.example", "/church", linked_by=NOW - 3 * 365 * DAY)
        self.assertEqual(lvl, "bad", why)
        self.assertTrue(any("did not renew" in w and "client hold" in w for w in why), why)
        self.assertEqual(r["registrar"], "GoDaddy.com, LLC")
        self.assertEqual(r["nameservers"], ["ns1.church-host.example", "ns2.church-host.example"],
                         "nameservers are kept lower-case, as names")

    def test_registrar_expiry_counts_over_the_registry_auto_renew(self):
        net = FakeNet(self.port, rdap={"stmarys.example": {"registered": NOW - 20 * 365 * DAY,
                                                         "expires": NOW + 330 * DAY, "related": True,
                                                         "registrar_expires": NOW - 20 * DAY}})
        r, (lvl, why) = self.check(net, "stmarys.example", "/church")
        self.assertEqual(lvl, "bad", why)
        self.assertTrue(any("expired on" in w for w in why), why)

    def test_recently_expired_is_a_look(self):
        net = FakeNet(self.port, rdap={"stmarys.example": {"registered": NOW - 20 * 365 * DAY,
                                                         "status": ["auto renew period"]}})
        self.assertEqual(self.check(net, "stmarys.example", "/church")[1][0], "look")

    def test_parking_and_expired_nameservers(self):
        for ns, want in (("ns1.namefind.com", "parking or sale service"), ("ns2.afternic.com", "parking or sale"),
                         ("ns1.pendingrenewaldeletion.com", "expired-domain service")):
            net = FakeNet(self.port, rdap={"stmarys.example": {"registered": NOW - 20 * 365 * DAY, "ns": [ns]}})
            r, (lvl, why) = self.check(net, "stmarys.example", "/church")
            self.assertEqual(lvl, "bad", (ns, why))
            self.assertTrue(any(want in w and ns in w for w in why), (ns, why))

    def test_sold_without_new_registration(self):
        net = FakeNet(self.port, rdap={"stmarys.example": {"registered": NOW - 20 * 365 * DAY}})
        first, _ = self.check(net, "stmarys.example", "/church")
        base = {"final_domain": first["final_domain"], "at": NOW - 90 * DAY, "registrar": first["registrar"],
                "nameservers": first["nameservers"], "rdap_at": NOW - 90 * DAY}
        net.reg["stmarys.example"] = {"registered": NOW - 20 * 365 * DAY, "ns": ["ns51.domaincontrol.example",
                                                                               "ns52.domaincontrol.example"]}
        r, (lvl, why) = self.check(net, "stmarys.example", "/church", linked_by=NOW - 3 * 365 * DAY, baseline=base)
        self.assertEqual(lvl, "look", why)
        self.assertTrue(any("DNS moved from ns1.church-host.example" in w for w in why), why)
        net.reg["stmarys.example"] = {"registered": NOW - 20 * 365 * DAY, "registrar": "Other Registrar Inc."}
        why = self.check(net, "stmarys.example", "/church", baseline=base)[1][1]
        self.assertTrue(any("moved from GoDaddy.com, LLC to Other Registrar Inc." in w for w in why), why)

    def test_godaddy_pages(self):
        PAGES["/gd-expired"] = (200, {}, "<html><head><title>stmarys.example</title></head><body>This domain has "
                                         "expired and is pending renewal or deletion.</body></html>")
        self.assertTrue(any("expired" in w for w in self.check(FakeNet(self.port), "s.example", "/gd-expired")[1][1]))
        res = {"domain": "s.example", "final_domain": "godaddy.com", "family": "clean", "dns": "ok"}
        self.assertEqual(lc.classify("", "", "", "https://www.godaddy.com/forsale/s.example", "s.example")[0], "parked")
        self.assertIsNone(lc.classify("GoDaddy", "", "", "https://www.godaddy.com/forsale/x", "godaddy.com")[0],
                          "a link to GoDaddy itself is not a parked domain")
        self.assertEqual(lc.verdict(res)[0], "ok")

    def test_led_somewhere_else_since_first_check(self):
        base = {"final_domain": "stmarys.example", "at": NOW - 60 * DAY}
        res = {"domain": "stmarys.example", "final_domain": "othersite.example", "family": "clean", "dns": "ok"}
        lvl, why = lc.verdict(res, 0, base)
        self.assertEqual(lvl, "look")
        self.assertIn("now leads to othersite.example", why[0])

    def test_rdap_bootstrap_prefers_https(self):
        net = FakeNet(self.port, rdap={"example.com": NOW})
        self.assertEqual(net.rdap_registered("example.com")[0], "ok")
        self.assertTrue(any(u.startswith("https://rdap.verisign.example/com/v1/domain/example.com") for u in net.asked))
        self.assertEqual(net.rdap_registered("example.zz")[0], "unknown")


class Safety(unittest.TestCase):
    """A link in a WordPress database must not make the Hive fetch inside the network."""

    def test_private_addresses_refused(self):
        net = lc.Net()
        for url in ("http://127.0.0.1/", "http://localhost/", "http://10.20.1.5/admin", "http://169.254.169.254/latest/",
                    "http://[::1]/", "http://192.168.1.1/", "http://100.64.0.1/"):
            r = net.fetch(url)
            self.assertTrue(r["error"], url)
            self.assertEqual(r["status"], 0, url)

    def test_other_ports_and_schemes_refused(self):
        net = lc.Net()
        self.assertIn("port 8080", net.fetch("http://example.com:8080/")["error"])
        self.assertEqual(net.fetch("ftp://example.com/")["error"], "not a web address")
        self.assertEqual(net.fetch("file:///etc/passwd")["error"], "not a web address")

    def test_redirect_into_the_network_refused(self):
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), PageServer)
        port = srv.server_address[1]
        PAGES["/to-internal"] = (302, {"Location": "http://10.20.1.5/"}, "")
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        try:
            # The test server stands in for a public site; every other address
            # goes through the real rule. The redirect's target is checked
            # again on its own, before anything is sent to it.
            net = lc.Net(allow_private=True)
            real = lc.Net()
            net._public_ip = lambda h, p: "127.0.0.1" if h == "127.0.0.1" else real._public_ip(h, p)
            r = net.fetch("http://127.0.0.1:%d/to-internal" % port)
            self.assertIn("non-public", r["error"])
            self.assertEqual(r["redirects"], ["http://10.20.1.5/"])
        finally:
            srv.shutdown()


class HiveEnd(unittest.TestCase):
    """The VM's list arrives with a report; the Hive checks it and answers
    with what it found, on the next report and on the node page."""

    @classmethod
    def setUpClass(cls):
        cls.page = http.server.ThreadingHTTPServer(("127.0.0.1", 0), PageServer)
        threading.Thread(target=cls.page.serve_forever, daemon=True).start()
        cls.d = tempfile.mkdtemp()
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes",
                        "-days", "2", "-keyout", cls.d + "/k", "-out", cls.d + "/c", "-subj", "/CN=t"],
                       check=True, capture_output=True)
        cfg = dict(hs.DEFAULTS)
        cfg.update(LISTEN_ADDR="127.0.0.1", LISTEN_PORT="0", DATA_DIR=cls.d + "/data", CERT=cls.d + "/c",
                   KEY=cls.d + "/k", LINKCHECK="1")
        cls.hive = hs.Hive(cfg)
        cls.hive.links.net = FakeNet(cls.page.server_address[1], rdap={"stmarys-church.org.uk": NOW - 30 * DAY,
                                                                       "stmarys.org.uk": NOW - 15 * 365 * DAY})
        h = hs.make_handler(cls.hive)
        h.log_message = lambda *a: None
        cls.srv = hs.Server(("127.0.0.1", 0), h)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(cfg["CERT"], cfg["KEY"])
        cls.srv.tls = ctx
        cls.port = cls.srv.server_address[1]
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        with cls.hive.store.conn() as c:
            c.execute("INSERT INTO nodes VALUES ('school', ?, 'Acme Trust', 0, 0)", (hs.sha256_hex("tok"),))

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.page.shutdown()
        shutil.rmtree(cls.d, ignore_errors=True)

    def post(self, body):
        c = http.client.HTTPSConnection("127.0.0.1", self.port, context=ssl._create_unverified_context(), timeout=10)
        c.request("POST", "/api/v1/report", body=json.dumps(body).encode(),
                  headers={"Authorization": "Bearer tok", "X-Hive-Node": "school", "Content-Type": "application/json"})
        r = c.getresponse()
        out = r.read()
        c.close()
        return r.status, json.loads(out or b"{}")

    def test_round_trip(self):
        doms = [{"domain": "stmarys-church.org.uk", "url": "https://stmarys-church.org.uk/casino",
                 "text": "St Mary's Church", "where": "Our community", "linked_by": NOW - 3 * 365 * DAY, "count": 1},
                {"domain": "stmarys.org.uk", "url": "https://stmarys.org.uk/church", "text": "Parish",
                 "where": "Links", "linked_by": NOW - DAY},
                {"domain": "not a domain!", "url": "javascript:alert(1)"},
                {"domain": "10.20.1.5", "url": "http://10.20.1.5/"}]
        st, ans = self.post({"schema": 1, "sent_at": NOW, "links": {"at": NOW, "domains": doms}})
        self.assertEqual(st, 200)
        self.assertEqual((ans["links"]["domains"], ans["links"]["pending"]), (2, 2),
                         "two valid domain names kept; a name that is an address, and junk, dropped")
        with self.hive.store.conn() as c:
            body = json.loads(c.execute("SELECT body FROM reports WHERE node='school'").fetchone()["body"])
        self.assertNotIn("domains", body["links"], "the list is kept once per VM, not in every report")
        while self.hive.links.check_one():
            pass
        st, ans = self.post({"schema": 1, "sent_at": NOW})
        bad = ans["links"]["bad"]
        self.assertEqual([b["domain"] for b in bad], ["stmarys-church.org.uk"], ans)
        self.assertEqual(bad[0]["text"], "St Mary's Church")
        self.assertEqual(ans["links"]["checked"], 2)
        with self.hive.store.conn() as c:
            lk = hs.node_links(c, "school", self.hive.cfg, NOW)
            healthy = {"schema": 1, "health": {"check_rc": 0}}
            self.assertEqual(hs.summarise(hs.with_hive_facts(healthy, None, NOW, 10, None), NOW, NOW, 45)["state"], "ok")
            rep = hs.with_hive_facts(healthy, None, NOW, 10, lk)
        s = hs.summarise(rep, NOW, NOW, 45)
        self.assertEqual((s["state"], s["links_bad"]), ("warning", 1), "a link to remove makes the VM a warning")
        with self.hive.store.conn() as c:
            b = json.loads(c.execute("SELECT baseline FROM linkcheck WHERE domain='stmarys.org.uk'").fetchone()[0])
        self.assertEqual((b["final_domain"], b["registrar"], b["nameservers"][0]),
                         ("stmarys.org.uk", "GoDaddy.com, LLC", "ns1.church-host.example"),
                         "the first look keeps the page, the registrar and the nameservers")
        with self.hive.store.conn() as c:
            c.execute("UPDATE linkcheck SET baseline=?, checked_at=0 WHERE domain='stmarys.org.uk'",
                      (json.dumps({"final_domain": "stmarys.org.uk", "at": NOW - DAY}),))
        while self.hive.links.check_one():
            pass
        with self.hive.store.conn() as c:
            b = json.loads(c.execute("SELECT baseline FROM linkcheck WHERE domain='stmarys.org.uk'").fetchone()[0])
        self.assertEqual((b["at"], b["registrar"]), (NOW - DAY, "GoDaddy.com, LLC"),
                         "a 10.34 baseline keeps its page and gains the registry part")
        self.assertIsNone(self.hive.links.check_one(), "nothing due again until LINKCHECK_DAYS have passed")
        self.assertIsNotNone(self.hive.links.due(NOW + 8 * DAY))


if __name__ == "__main__":
    unittest.main(verbosity=1)
