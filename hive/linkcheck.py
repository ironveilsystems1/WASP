#!/usr/bin/env python3
"""
linkcheck.py — where do a site's links to other sites lead NOW?

The case this exists for: a school linked to a local church years ago. The
church let its domain lapse, a gambling or porn operator bought it, and the
school's page now sends children there. Nothing on the school's site changed,
so nothing that reads the school's site can see it: the link text still says
the church's name and the domain still looks like a church. Only looking at
the destination shows it.

For each domain it answers, with evidence:

  family filter   Cloudflare's 1.1.1.1 for Families classes it as adult content
                  or malware (asked over DNS-over-HTTPS; a known test domain is
                  asked first, so a filter that is not really being reached is
                  reported as "not checked", never as "clean")
  exists          the domain still resolves; if it does not, anyone can buy it
  registered      the registry's record (RDAP): a domain registered AFTER the
                  site last saved the link changed hands in between
  the page        what the front page is now: gambling, adult or pharmacy
                  wording, an adult rating label, or a "for sale" parking page,
                  and whether it now sends visitors to a different site

It never decides alone. Every finding names what was seen, so a person can
judge it, and a page is fetched once a week at most, by one request.

USED BY the WASP Hive (hive_server.py, LINKCHECK=1), which checks the whole
fleet's outbound links from the one machine that may reach the internet; and
from a workstation, against a site's export:

    doas wp-links.sh destinations --export > site-links.json     (on the VM)
    python3 linkcheck.py site-links.json                         (anywhere)

Python standard library only.

SAFETY. The list of URLs comes from a WordPress database, which an intruder
may have written. So a page is fetched only over http/https on ports 80 and
443, only from a public address (the name is resolved first, every address
checked, and the connection made to that checked address, so DNS cannot be
re-pointed at the internal network between the check and the request), at
most five redirects each checked the same way, 512 KB at most, ten seconds,
no cookies, no scripts run.
"""
import datetime
import html
import http.client
import ipaddress
import json
import re
import socket
import ssl
import sys
import time
import urllib.parse
import urllib.request

UA = "Mozilla/5.0 (compatible; WASP-LinkCheck/1.0; +https://github.com/ironveilsystems1/WASP)"
DOH_FAMILY = "https://family.cloudflare-dns.com/dns-query"      # malware + adult
DOH_SECURITY = "https://security.cloudflare-dns.com/dns-query"  # malware only
DOH_PUBLIC = "https://cloudflare-dns.com/dns-query"             # unfiltered
RDAP_BOOTSTRAP = "https://data.iana.org/rdap/dns.json"
# Cloudflare's own test domain for the adult category: the family resolver
# must answer it with 0.0.0.0, or the filter is not being reached.
FAMILY_CANARY = "nudity.testcategory.com"
MAX_BYTES = 512 * 1024
TIMEOUT = 10

# ── What a page is about ─────────────────────────────────────────────────────
# The same narrow categories as WASP's content scan (wasp-content-scan.php):
# gambling, adult and pharmacy spam. Wide enough to name the casino that bought
# a church's domain, narrow enough that a page mentioning "poker night" once
# is not one: a match in the title, description or address decides; in the
# body it takes three different words.
CATS = {
    "gambling": r"casinos?|casinò|kasino|kasyno|slots?|slot machines?|free spins|poker|roulette|blackjack|jackpots?|"
                r"sportsbooks?|bookmakers?|betting|sports betting|bet365|betway|1xbet|mostbet|melbet|scommesse|apuestas|"
                r"gambling|online pokies|baccarat",
    "adult": r"porn[a-z]*|xxx|sex ?cams?|live sex|escorts?|nude|nudes|hentai|onlyfans leaks|adult videos?|milf",
    "pharmacy": r"viagra|cialis|levitra|kamagra|sildenafil|tadalafil|online pharmacy|no prescription",
}
CAT_RE = {k: re.compile(r"\b(?:%s)\b" % v, re.I) for k, v in CATS.items()}
HOST_RE = re.compile(r"(casin(?!g)|kasin|kasyn|slot|poker|roulette|blackjack|jackpot|betting|bet365|betway|1xbet|"
                     r"mostbet|melbet|bookmaker|gambl|porn|xxx|escort|viagra|cialis(?![tme])|levitra|kamagra)", re.I)
# The page says the domain is for sale, or a parking service serves it.
PARKED_RE = re.compile(r"(this domain (?:name )?(?:is|may be) for sale|domain (?:is )?for sale|buy this domain|"
                       r"make an offer on this domain|this domain (?:name )?has expired|domain has been parked|"
                       r"parked free|is parked|the domain owner may be|sedoparking|parkingcrew|bodis\.com|"
                       r"hugedomains|afternic|dan\.com|sedo\.com|"
                       # GoDaddy: its expired-domain and for-sale pages, and its auctions
                       r"(?:this )?domain (?:name )?(?:has )?expired (?:and|on)|renew (?:this|your) domain|"
                       r"if you are the (?:owner|registrant) of this domain|godaddy auctions|"
                       r"get this domain|inquire about this domain|is available for purchase)", re.I)
PARKING_HOSTS = ("sedo.com", "sedoparking.com", "dan.com", "afternic.com", "hugedomains.com", "parkingcrew.net",
                 "bodis.com", "above.com", "undeveloped.com", "parklogic.com", "domainmarket.com", "namefind.com",
                 "uniregistrymarket.link")
# A redirect to one of GoDaddy's own for-sale, search or auction pages.
PARKING_URL_RE = re.compile(r"^https?://(?:[a-z0-9-]+\.)*godaddy\.com/(?:forsale|domainsearch|domain-auctions|"
                            r"auctions|domains/searchresults)|^https?://(?:auctions|forsale)\.godaddy\.com/", re.I)
# Nameservers that belong to a parking or domain-sale service: the domain is
# not anybody's site any more. Matched on the nameserver's own domain.
PARKING_NS = ("sedoparking.com", "bodis.com", "parkingcrew.net", "above.com", "namefind.com", "dan.com",
              "afternic.com", "hugedomains.com", "parklogic.com", "domainmarket.com", "undeveloped.com",
              "uniregistrymarket.link", "parkingspa.com", "dnparking.com")
# Nameservers a registrar moves a lapsed domain to (its "expired" page).
EXPIRED_NS_RE = re.compile(r"(expired|pendingrenewal|pendingdelet|renewyourname|suspended|\bhold\b)", re.I)
# Registry statuses (RFC 8056 names, as RDAP spells them) of a domain the
# owner did not renew. Hold and the deletion steps mean it is about to be
# sold or released; the auto-renew period means it passed its expiry date.
STATUS_LAPSED = ("client hold", "server hold", "redemption period", "pending delete", "pending restore")
STATUS_EXPIRING = ("auto renew period",)
RTA_RE = re.compile(r"RTA-5042-1996-1400-1577-RTA", re.I)   # the industry's own adult label

# Public suffixes with a second level, for "which site is this". Not the full
# Public Suffix List (that is a dependency); enough that a school's links to
# a .org.uk church or a .k12 district are compared as the right unit.
SECOND_LEVEL = {"co.uk", "org.uk", "ac.uk", "gov.uk", "sch.uk", "ltd.uk", "plc.uk", "me.uk", "net.uk", "nhs.uk",
                "police.uk", "com.au", "net.au", "org.au", "edu.au", "gov.au", "co.nz", "org.nz", "school.nz",
                "co.za", "org.za", "com.br", "com.mx", "co.jp", "or.jp", "ne.jp", "ac.jp", "com.cn", "com.sg",
                "co.in", "org.in", "co.il", "com.tr", "co.kr", "com.ar", "com.hk", "gc.ca", "qc.ca", "on.ca"}


def registrable(host):
    """The registered name a host belongs to: www.stmarys.org.uk -> stmarys.org.uk."""
    h = (host or "").strip(".").lower()
    labels = h.split(".")
    if len(labels) <= 2:
        return h
    if len(labels) >= 4 and labels[-1] == "us" and len(labels[-2]) == 2 and labels[-3] in ("k12", "lib", "cc", "tec"):
        return ".".join(labels[-4:])
    if ".".join(labels[-2:]) in SECOND_LEVEL:
        return ".".join(labels[-3:])
    return ".".join(labels[-2:])


def parking_ns(nameservers):
    """-> (kind, the nameserver) or (None, ""). kind: parked | expired."""
    for ns in nameservers or []:
        n = ns.lower().rstrip(".")
        if any(n == p or n.endswith("." + p) for p in PARKING_NS):
            return "parked", n
        if EXPIRED_NS_RE.search(n):
            return "expired", n
    return None, ""


def classify(title, desc, text, final_url, own=""):
    """-> (category or None, evidence). Category: gambling, adult, pharmacy, parked.
    own: the linked domain, so a link to a seller's own site is not "parked"."""
    host = (urllib.parse.urlsplit(final_url or "").hostname or "").lower()
    mine = own and registrable(host) == registrable(own)
    if not mine and any(host == p or host.endswith("." + p) for p in PARKING_HOSTS):
        return "parked", "sent to the domain seller " + host
    if not mine and PARKING_URL_RE.search(final_url or ""):
        return "parked", "sent to a GoDaddy domain sale or search page"
    if RTA_RE.search(text or ""):
        return "adult", "the page carries the adult-content (RTA) label"
    head = " ".join(x for x in (title or "", desc or "") if x)
    for cat, rx in CAT_RE.items():
        m = rx.search(head)
        if m:
            return cat, "the page title or description says “%s”" % m.group(0)
    m = HOST_RE.search(host)
    if m:
        w = m.group(1).lower()
        cat = "adult" if w in ("porn", "xxx", "escort") else \
              "pharmacy" if w in ("viagra", "cialis", "levitra", "kamagra") else "gambling"
        return cat, "it now sends visitors to " + host
    pm = PARKED_RE.search(" ".join((head, (text or "")[:6000])))
    if pm:
        return "parked", "the page says “%s”" % pm.group(0)
    for cat, rx in CAT_RE.items():
        words = {w.lower() for w in rx.findall(text or "")}
        if len(words) >= 3:
            return cat, "the page uses " + ", ".join(sorted(words)[:4])
    return None, ""


# ── The network, kept in one place so tests can stand in for it ─────────────
class Net:
    """Everything that leaves the machine. allow_private is for tests only:
    with it, a page on 127.0.0.1 may be fetched."""

    def __init__(self, allow_private=False, doh_family=DOH_FAMILY, doh_security=DOH_SECURITY,
                 doh_public=DOH_PUBLIC, rdap_bootstrap=RDAP_BOOTSTRAP):
        self.allow_private = allow_private
        self.doh = {"family": doh_family, "security": doh_security, "public": doh_public}
        self.rdap_bootstrap = rdap_bootstrap
        self._boot = None
        self._boot_at = 0
        self._canary = None
        self._canary_at = 0

    # JSON over HTTPS: DNS-over-HTTPS and RDAP. Through the system's proxy, if any.
    def get_json(self, url, accept="application/json"):
        req = urllib.request.Request(url, headers={"Accept": accept, "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
                return r.status, json.loads(r.read(MAX_BYTES).decode("utf-8", "replace"))
        except urllib.error.HTTPError as e:
            return e.code, None

    # ── DNS over HTTPS ────────────────────────────────────────────────────
    def dns(self, name, which):
        """-> ("ok", [ips]) | ("blocked", []) | ("nx", []) | ("fail", reason)."""
        url = self.doh[which] + "?" + urllib.parse.urlencode({"name": name, "type": "A"})
        try:
            code, d = self.get_json(url, accept="application/dns-json")
        except Exception as e:  # noqa: BLE001 -- reported, never fatal
            return "fail", str(e)[:120]
        if code != 200 or not isinstance(d, dict):
            return "fail", "HTTP %s" % code
        if d.get("Status") == 3:
            return "nx", []
        if d.get("Status") != 0:
            return "fail", "DNS status %s" % d.get("Status")
        ips = [a.get("data", "") for a in d.get("Answer") or [] if a.get("type") == 1]
        if any(ip in ("0.0.0.0", "::") for ip in ips):
            return "blocked", []
        return "ok", ips

    def family_reachable(self):
        """The filter answers its own test domain with 0.0.0.0, or it is not
        the filter answering. Asked at most once an hour."""
        if self._canary is None or time.time() - self._canary_at > 3600:
            self._canary = self.dns(FAMILY_CANARY, "family")[0] == "blocked"
            self._canary_at = time.time()
        return self._canary

    # ── RDAP ──────────────────────────────────────────────────────────────
    def rdap_registered(self, domain):
        """-> ("ok", epoch) | ("none", 0) not registered | ("unknown", reason)."""
        info = self.rdap(domain)
        if info["state"] == "ok":
            return ("ok", info["registered"]) if info["registered"] else ("unknown", "no registration date in the record")
        return info["state"], (0 if info["state"] == "none" else info["note"])

    def rdap(self, domain):
        """The registry's record, and the registrar's where the registry
        points to it: {state: ok|none|unknown, note, registered, expires,
        status[], registrar, nameservers[]}.

        A registrar that auctions a lapsed domain before it is deleted (GoDaddy
        does) hands it to the buyer without a new registration: the date never
        changes. What does change is the status on the way (hold, redemption),
        the expiry date, and afterwards often the nameservers."""
        out = {"state": "unknown", "note": "", "registered": 0, "expires": 0, "status": [],
               "registrar": "", "nameservers": []}
        st, d = self._rdap_record(domain)
        if st != "ok":
            out.update(state=st, note=d if st == "unknown" else "")
            return out
        out["state"] = "ok"
        self._rdap_fold(d, out)
        # The registrar's own record has the expiry it acts on (a registry
        # auto-renews .com at expiry; the registrar has not).
        rel = [l.get("href", "") for l in d.get("links") or []
               if l.get("rel") == "related" and "rdap" in (l.get("type") or "") and
               (l.get("href") or "").startswith("https://")]
        if rel:
            try:
                code, r = self.get_json(rel[0], "application/rdap+json")
                if code == 200 and isinstance(r, dict):
                    self._rdap_fold(r, out, registrar=True)
            except Exception:  # noqa: BLE001 -- the registry's record stands
                pass
        return out

    @staticmethod
    def _rdap_fold(d, out, registrar=False):
        def when(s):
            try:
                return int(datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp())
            except (ValueError, AttributeError):
                return 0
        for ev in d.get("events") or []:
            a, t = ev.get("eventAction"), when(ev.get("eventDate"))
            if a == "registration" and t and not out["registered"]:
                out["registered"] = t
            elif a == "expiration" and t and (registrar or not out["expires"]):
                out["expires"] = t
        for s in d.get("status") or []:
            if isinstance(s, str) and s.lower() not in out["status"]:
                out["status"].append(s.lower())
        if not out["nameservers"]:
            out["nameservers"] = sorted({(n.get("ldhName") or "").lower().rstrip(".")
                                         for n in d.get("nameservers") or [] if n.get("ldhName")})
        if not out["registrar"]:
            for e in d.get("entities") or []:
                if "registrar" in (e.get("roles") or []):
                    for f in (e.get("vcardArray") or [None, []])[1]:
                        if isinstance(f, list) and len(f) > 3 and f[0] == "fn":
                            out["registrar"] = str(f[3])[:80]
                    break

    def _rdap_record(self, domain):
        """-> ("ok", record) | ("none", None) | ("unknown", reason)."""
        if self._boot is None or time.time() - self._boot_at > 86400:
            try:
                code, d = self.get_json(self.rdap_bootstrap)
                if code == 200 and isinstance(d, dict):
                    self._boot = {}
                    for tlds, urls in d.get("services", []):
                        for t in tlds:
                            https = [u for u in urls if u.startswith("https://")] or urls
                            if https:
                                self._boot[t.lower()] = https[0]
                    self._boot_at = time.time()
            except Exception as e:  # noqa: BLE001
                return "unknown", "registry list unavailable: " + str(e)[:80]
        if not self._boot:
            return "unknown", "registry list unavailable"
        labels = domain.split(".")
        base = None
        for i in range(len(labels)):
            base = self._boot.get(".".join(labels[i:]))
            if base:
                break
        if not base:
            return "unknown", "no public registry record service for ." + labels[-1]
        try:
            code, d = self.get_json(base.rstrip("/") + "/domain/" + urllib.parse.quote(domain), "application/rdap+json")
        except Exception as e:  # noqa: BLE001
            return "unknown", str(e)[:80]
        if code == 404:
            return "none", None
        if code != 200 or not isinstance(d, dict):
            return "unknown", "registry answered HTTP %s" % code
        return "ok", d

    # ── The page ──────────────────────────────────────────────────────────
    def _public_ip(self, host, port):
        try:
            infos = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)
        except socket.gaierror:
            raise LookupError("does not resolve")
        ips = []
        for fam, _t, _p, _c, sa in infos:
            ip = ipaddress.ip_address(sa[0])
            if not ip.is_global and not self.allow_private:
                raise PermissionError("resolves to a non-public address (%s): not fetched" % ip)
            ips.append(sa[0])
        if not ips:
            raise LookupError("does not resolve")
        return ips[0]

    def fetch(self, url):
        """-> dict(final_url, status, title, desc, text, redirects, error)."""
        out = {"final_url": url, "status": 0, "title": "", "desc": "", "text": "", "redirects": [], "error": ""}
        for _hop in range(6):
            u = urllib.parse.urlsplit(url)
            if u.scheme not in ("http", "https") or not u.hostname:
                out["error"] = "not a web address"
                return out
            port = u.port or (443 if u.scheme == "https" else 80)
            if port not in (80, 443) and not self.allow_private:
                out["error"] = "port %d: not fetched" % port
                return out
            try:
                ip = self._public_ip(u.hostname, port)
                conn = _Pinned(u.scheme, u.hostname, port, ip)
                path = (u.path or "/") + ("?" + u.query if u.query else "")
                conn.request("GET", path, headers={"User-Agent": UA, "Accept": "text/html,*/*;q=0.5",
                                                   "Accept-Language": "en"})
                r = conn.getresponse()
                body = r.read(MAX_BYTES)
                conn.close()
            except ssl.SSLError as e:
                if u.scheme == "https":
                    # Parking pages often have no certificate for the name.
                    url = urllib.parse.urlunsplit(("http",) + tuple(u)[1:])
                    out["redirects"].append("https failed (%s), tried http" % str(e)[:60])
                    continue
                out["error"] = str(e)[:120]
                return out
            except (OSError, LookupError, PermissionError, http.client.HTTPException) as e:
                out["error"] = str(e)[:160] or e.__class__.__name__
                return out
            out["status"] = r.status
            out["final_url"] = url
            loc = r.getheader("Location")
            if r.status in (301, 302, 303, 307, 308) and loc:
                url = urllib.parse.urljoin(url, loc)
                out["redirects"].append(url)
                continue
            ctype = (r.getheader("Content-Type") or "").lower()
            charset = "utf-8"
            m = re.search(r"charset=([\w-]+)", ctype)
            if m:
                charset = m.group(1)
            try:
                page = body.decode(charset, "replace")
            except LookupError:
                page = body.decode("utf-8", "replace")
            # A page that moves the visitor on with a meta refresh is a redirect too.
            mr = re.search(r'<meta[^>]+http-equiv=["\']?refresh["\']?[^>]+content=["\'][^"\']*url=([^"\'>\s]+)', page, re.I)
            if mr and len(out["redirects"]) < 5:
                url = urllib.parse.urljoin(url, html.unescape(mr.group(1)))
                out["redirects"].append(url)
                continue
            t = re.search(r"<title[^>]*>(.*?)</title>", page, re.I | re.S)
            out["title"] = _clean(t.group(1))[:200] if t else ""
            d = re.search(r'<meta[^>]+name=["\']description["\'][^>]+content=["\']([^"\']*)', page, re.I)
            out["desc"] = _clean(d.group(1))[:300] if d else ""
            if re.search(r'<meta[^>]+name=["\']rating["\'][^>]+content=["\'](adult|mature|RTA[^"\']*)', page, re.I):
                out["text"] = "RTA-5042-1996-1400-1577-RTA "
            body_txt = re.sub(r"<(script|style|noscript)\b.*?</\1>", " ", page, flags=re.I | re.S)
            out["text"] += _clean(re.sub(r"<[^>]+>", " ", body_txt))[:20000]
            return out
        out["error"] = "too many redirects"
        return out


class _Pinned(http.client.HTTPSConnection):
    """One connection to a checked address, with the name kept for the
    certificate and the Host header."""

    def __init__(self, scheme, host, port, ip):
        if scheme == "https":
            super().__init__(host, port, timeout=TIMEOUT, context=ssl.create_default_context())
        else:
            http.client.HTTPConnection.__init__(self, host, port, timeout=TIMEOUT)
        self._scheme, self._ip = scheme, ip

    def connect(self):
        sock = socket.create_connection((self._ip, self.port), self.timeout)
        if self._scheme == "https":
            sock = self._context.wrap_socket(sock, server_hostname=self.host)
        self.sock = sock


def _clean(s):
    return re.sub(r"\s+", " ", html.unescape(s or "")).strip()


# ── One domain ───────────────────────────────────────────────────────────────
def check_domain(net, domain, sample_url=""):
    """Everything observable about where links to `domain` lead, now."""
    domain = (domain or "").lower().strip(".")
    res = {"domain": domain, "at": int(time.time())}
    if net.family_reachable():
        st, _ = net.dns(domain, "family")
        if st == "blocked":
            st2, _ = net.dns(domain, "security")
            res["family"] = "malware" if st2 == "blocked" else "adult"
        elif st in ("ok", "nx"):
            res["family"] = "clean"
        else:
            res["family"] = "unavailable"
    else:
        res["family"] = "unavailable"
    st, _ = net.dns(domain, "public")
    res["dns"] = st if st in ("ok", "nx") else "fail"
    reg = registrable(domain)
    info = net.rdap(reg)
    res["rdap"] = info["state"]
    res["registered_at"] = info["registered"]
    res["expires_at"] = info["expires"]
    res["rdap_status"] = info["status"]
    res["registrar"] = info["registrar"]
    res["nameservers"] = info["nameservers"]
    if info["state"] == "unknown":
        res["rdap_note"] = info["note"]
    res.update({"final_url": "", "final_domain": "", "status": 0, "title": "", "category": None,
                "evidence": "", "error": ""})
    if res["dns"] != "nx":
        url = sample_url if sample_url.startswith(("http://", "https://")) else "https://" + domain + "/"
        if (urllib.parse.urlsplit(url).hostname or "").lower() != domain:
            url = "https://" + domain + "/"
        page = net.fetch(url)
        res.update(final_url=page["final_url"], status=page["status"], title=page["title"], error=page["error"],
                   redirects=page["redirects"][:5])
        res["final_domain"] = registrable(urllib.parse.urlsplit(page["final_url"]).hostname or "")
        if not page["error"]:
            res["category"], res["evidence"] = classify(page["title"], page["desc"], page["text"], page["final_url"], domain)
    return res


def verdict(res, linked_by=0, baseline=None):
    """One domain's result, for one site -> (level, reasons).
    level: "bad" (act on it), "look" (worth a person's look), "ok", "unknown"."""
    bad, look = [], []
    if res.get("family") == "adult":
        bad.append("Cloudflare's family filter classes it as adult content")
    elif res.get("family") == "malware":
        bad.append("Cloudflare's family filter classes it as malware or phishing")
    if res.get("rdap") == "none":
        bad.append("the domain is no longer registered: anyone can buy it, and this link goes with it")
    elif res.get("dns") == "nx":
        bad.append("the domain does not resolve: it has lapsed or been suspended, and whoever gets it next gets this link")
    now = res.get("at") or int(time.time())
    status = res.get("rdap_status") or []
    lapsed = [s for s in status if s in STATUS_LAPSED]
    if lapsed:
        bad.append("the owner did not renew it (registry status: %s): it is about to be sold or released"
                   % ", ".join(lapsed))
    elif res.get("expires_at") and res["expires_at"] < now:
        bad.append("it expired on %s and was not renewed: registrars sell lapsed domains, often before they are deleted"
                   % _day(res["expires_at"]))
    elif any(s in STATUS_EXPIRING for s in status):
        look.append("it passed its expiry date recently (registry status: auto renew period); "
                    "if the owner does not renew it, it will be sold")
    kind, ns = parking_ns(res.get("nameservers"))
    if kind == "parked":
        bad.append("its DNS is run by a domain parking or sale service (%s): nobody's site is there now" % ns)
    elif kind == "expired":
        bad.append("its DNS points at the registrar's expired-domain service (%s): it has lapsed" % ns)
    cat = res.get("category")
    if cat in ("gambling", "adult", "pharmacy"):
        bad.append("the site there now looks like %s: %s" % (cat, res.get("evidence", "")))
    elif cat == "parked":
        bad.append("parked or for sale, so the owner let it go: %s" % res.get("evidence", ""))
    reg = res.get("registered_at") or 0
    if reg and linked_by and reg > linked_by + 86400:
        bad.append("registered again on %s, after this site last saved the link (%s): a new owner"
                   % (_day(reg), _day(linked_by)))
    if baseline and baseline.get("final_domain") and res.get("final_domain") \
            and res["final_domain"] != baseline["final_domain"] and res["final_domain"] != registrable(res["domain"]):
        look.append("now leads to %s (it led to %s when first checked on %s)"
                    % (res["final_domain"], baseline["final_domain"], _day(baseline.get("at", 0))))
    # Sold without being registered again (a registrar's own auction keeps the
    # registration date): what changes is who holds it and where its DNS is.
    if baseline and baseline.get("registrar") and res.get("registrar") \
            and res["registrar"] != baseline["registrar"]:
        look.append("moved from %s to %s since first checked on %s"
                    % (baseline["registrar"], res["registrar"], _day(baseline.get("rdap_at", 0))))
    if baseline and baseline.get("nameservers") and res.get("nameservers") \
            and set(res["nameservers"]) != set(baseline["nameservers"]) and not kind:
        look.append("its DNS moved from %s to %s since first checked on %s: a new owner, or the old one moving host"
                    % (", ".join(baseline["nameservers"][:2]), ", ".join(res["nameservers"][:2]),
                       _day(baseline.get("rdap_at", 0))))
    if bad:
        return "bad", bad + look
    if look:
        return "look", look
    if res.get("error") and res.get("family") == "unavailable":
        return "unknown", ["could not be checked: " + res["error"]]
    return "ok", []


def _day(epoch):
    return time.strftime("%Y-%m-%d", time.gmtime(epoch)) if epoch else "?"


# ── From a workstation ───────────────────────────────────────────────────────
def _load_export(path):
    with open(path, encoding="utf-8") as fh:
        d = json.load(fh)
    doms = d.get("domains") if isinstance(d, dict) else None
    if not isinstance(doms, list):
        raise ValueError("not a wp-links.sh destinations --export file")
    return d.get("site", ""), doms


def main(argv):
    if len(argv) < 2 or argv[1] in ("-h", "--help"):
        sys.stderr.write(__doc__.split("USED BY")[0] + "\nUsage: linkcheck.py <site-links.json> [--json]\n"
                         "       linkcheck.py --domain <name>\n")
        return 2
    net = Net()
    if argv[1] == "--domain" and len(argv) > 2:
        r = check_domain(net, argv[2])
        lvl, why = verdict(r)
        print(json.dumps({"result": r, "level": lvl, "reasons": why}, indent=2))
        return 1 if lvl == "bad" else 0
    site, doms = _load_export(argv[1])
    as_json = "--json" in argv
    out, worst = [], 0
    if not net.family_reachable():
        sys.stderr.write("! Cloudflare's family filter could not be reached from here: adult and malware\n"
                         "  classification is skipped; the other checks still run.\n")
    for i, d in enumerate(doms):
        if not isinstance(d, dict) or not d.get("domain"):
            continue
        if not as_json:
            sys.stderr.write("\r  checking %d/%d %-50s" % (i + 1, len(doms), d["domain"][:50]))
        r = check_domain(net, d["domain"], d.get("url", ""))
        lvl, why = verdict(r, int(d.get("linked_by") or 0))
        out.append({"link": d, "result": r, "level": lvl, "reasons": why})
        worst = max(worst, {"bad": 2, "look": 1}.get(lvl, 0))
    if as_json:
        print(json.dumps({"site": site, "checked": out}, indent=2))
        return 1 if worst == 2 else 0
    sys.stderr.write("\r" + " " * 70 + "\r")
    print("\nWhere %s's links to other sites lead now" % (site or "this site"))
    print("━" * 60)
    flagged = [x for x in out if x["level"] in ("bad", "look")]
    for x in flagged:
        lk = x["link"]
        print("\n  %s  %s" % ("✗" if x["level"] == "bad" else "!", x["result"]["domain"]))
        print("     Linked as “%s” on %s" % (lk.get("text") or "(no text)", lk.get("where") or "a page"))
        for w in x["reasons"]:
            print("     - " + w)
        if x["result"].get("title"):
            print("     Its page now: “%s”" % x["result"]["title"][:90])
        print("     Remove it, on the VM:  doas wp-links.sh destinations --flag %s" % x["result"]["domain"])
        print("                            doas wp-links.sh clean --links %s   (preview; then --apply)" % x["result"]["domain"])
    print("\n  %d site(s) checked, %d to act on, %d worth a look." % (
        len(out), sum(1 for x in out if x["level"] == "bad"), sum(1 for x in out if x["level"] == "look")))
    print("  Open a flagged address only on a machine you would not mind being shown it.")
    return 1 if worst == 2 else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
