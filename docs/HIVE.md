# WASP Hive — the VM side

WASP Hive is the read-only fleet console an MSP runs beside its WASP VMs: one
page with every VM's health, known vulnerabilities, malware findings, file
integrity, CrowdSec activity, backups, open egress and security controls, and a
compliance view across five frameworks, a map of the attacks, and a library of paid themes and
plugins the VMs can fetch. It observes and cannot control.

<!-- diagram:hive -->
<img src="diagrams/hive.svg" alt="Many sites on one page. Each site sends its own report, over a connection it opens. New attacks follow every two minutes, and are kept for a year. The Hive compares each site with what it should be. Your team sees every site on one page. A site that goes quiet is shown as stale, not as healthy. It holds no key to any site: break in, and you still cannot change one." width="100%">

<details><summary>The same in words</summary>

1. Each site sends its own report, over a connection it opens.
2. New attacks follow every two minutes, and are kept for a year.
3. The Hive compares each site with what it should be.
4. Your team sees every site on one page.
5. A site that goes quiet is shown as stale, not as healthy.
6. It holds no key to any site: break in, and you still cannot change one.

</details>
<!-- /diagram -->

**Since 10.51 the Hive itself is a separate project, [WASP Hive](https://github.com/ironveilsystems1/hive)**, with its own
repository, releases and Proxmox installer (until 10.50 it lived here and was
a role of this installer). Its guide (installing it, users, Wazuh, the
compliance map, backing it up) is in that repository. This page covers what a
WASP VM does: how it reports, how it joins, how its report gets out, and what
it sends.

## How it is secured (both ends)

**Push, not pull.** Each WASP VM sends a report every 15 minutes
(`wasp-hive-report.sh send`, from cron) and new attacks every two (`live`). The Hive never connects to a VM and
holds no credential that could. Its database holds status, not keys. If the
Hive is broken into, the attacker can show wrong numbers; they cannot reach,
read or change anything on the fleet. A dashboard that held SSH keys or API
tokens for every client site would be the most valuable machine you own. This
one is worth very little to an attacker, by design.

**One token per VM, one power.** `hive-admin enroll` creates a random token
for a single VM. It is shown once and stored on the Hive as a SHA-256 hash,
compared in constant time. It can do two things: add that VM's own
reports and attacks, up to [a limit](https://github.com/ironveilsystems1/hive/blob/main/docs/HIVE.md#what-one-vm-may-store-25), and fetch the library packages that VM may have.
The Hive takes the node name from the token, not from the report body,
so a VM cannot write another VM's row. A VM also cannot claim evidence that
only the Hive holds (see *Wazuh*). On the VM the token sits in a 0600 file and
is passed to curl in a header file, never on a command line, where `ps` would
show it.

**Pinned key, not a certificate authority.** The Hive makes its own
self-signed key at install. Enrollment pins the SHA-256 of that public key on
each VM (`curl --pinnedpubkey`). A machine in the middle on the VLAN therefore
cannot read a report or a token, and no CA is trusted at all. If the Hive's key
changes, every VM **withholds its report** and logs *"Hive certificate does NOT
match the pinned key"*. That means the Hive was re-keyed, or someone is in the
middle. Do not re-enroll until you know which. The pin is of the key, not the
certificate, so the certificate can be renewed with the same key without
touching the VMs.

**The sign-in is hard, and there is little to do with it.**

- **Sign-in:** a password (PBKDF2-SHA256, 600,000 iterations) **and** a TOTP
  code from an authenticator app. A code cannot be used twice. Five failures
  from one address lock it out for 15 minutes. An unknown user name costs the
  same time as a known one, so response timing does not reveal which names
  exist.
- **Session cookie:** `HttpOnly; Secure; SameSite=Strict`, eight hours. It is
  stored on the Hive only as a hash.
- **Headers:** a strict Content-Security-Policy (no inline script, no
  third-party origin, `frame-ancestors 'none'`), `nosniff`, `no-referrer` and
  `no-store`. A POST is refused unless it comes from the dashboard's own
  origin.
- **Rendering:** every value comes from a VM, so all of it is treated as
  untrusted. The page builds its DOM with `textContent`, never `innerHTML`. A
  VM reporting `<img onerror=…>` as its hostname gets exactly that text
  displayed.
- **Two things can be written from the web:** the library (Hive 2.0) and the users (2.2), by an
  administrator, with a new authenticator code for every change. No VM takes what is in the
  library on the Hive's word. Enrolling and revoking a VM happen only in `hive-admin`, on the
  Hive's console.

**Small.** The server is Python's standard library and nothing else: no pip,
no npm, no CDN. A console that sees the whole fleet's weak spots should not
pull a dependency tree at install time. WASP-Hive's installer verifies the
release signature, then checks the Hive's files against the signed manifest,
and refuses to install on a mismatch.

**Network.**

- **Port:** the service runs unprivileged on 8443, and nftables redirects
  443 to it. A VM with `RESTRICT_EGRESS=1` may reach tcp/443 only.
- **Inbound:** nothing else is accepted, and SSH can be limited to
  `--admin-cidr`.
- **Address limits:** `DASHBOARD_CIDRS` and `INGEST_CIDRS` in `hive.conf`
  narrow who may open the dashboard and who may send reports.
- **TLS:** the handshake runs in each connection's own thread, so one client
  that never finishes it cannot stall the others.

**What it cannot protect against.** A report is what the VM says about
itself, and a fully compromised VM can lie. The Hive makes that harder in two
ways:

- the Wazuh view, which comes from the manager, not the VM;
- staleness: a VM that stops reporting turns purple after 45 minutes.

It cannot make it impossible, and the page footer says so.

---

## Joining a VM to a Hive

On the Hive:

```sh
doas hive-admin enroll wp-acme-www --client "Acme Dental"
```

It prints one line. Run that line on the VM (or open menu → All tools → Security → 24 and
paste it):

```sh
doas wasp-hive-report.sh enroll https://10.20.0.5 wp-acme-www <token> <pin>
```

The first report goes out straight away, and cron sends one every 15 minutes
after that. **At install instead:** the WASP installer asks for this line (or
takes `WASP_HIVE_ENROLL`), and the VM joins as the last step of its install.
The line holds the token, so it is removed from `vars.sh` once used.

### How a VM reaches the Hive

The report is one HTTPS POST from the VM itself: `wasp-hive-report.sh`, run
by cron as root on the host, not inside WordPress. **Squid is not in the
path and has nothing to allow.** Three things decide whether it arrives:

1. **The VM's own firewall (outbound).**
   - With `RESTRICT_EGRESS=0`, nothing is blocked.
   - With `RESTRICT_EGRESS=1`, tcp/443 is already allowed, so a Hive on 443
     needs nothing.
   - A Hive on any other port needs exactly one rule, to that address and
     port: `wasp-egress.sh hive set <address>` adds it (menu → All tools → Security →
     25). It refuses Proxmox management and mail ports, which are blocked
     above the egress list on purpose.
2. **The network between them.** The firewall between the WASP VMs' VLANs and
   the Hive must allow the VMs to reach the Hive on tcp/443. In the
   NPMplus + OPNsense layout that is one rule from each site VLAN to the Hive.
   Nothing is needed the other way: the Hive never connects to a VM.
3. **The Hive's own firewall and its `INGEST_CIDRS`.** Both list the VM
   networks given at install.

**Names are resolved once.** `wasp-egress.sh hive set hive.mgmt.lan` resolves
the name, records the address, and the reporter connects to exactly that
address (`curl --resolve`), so the firewall rule and the connection always
agree. A changed DNS answer cannot redirect the report.
`wasp-egress.sh hive refresh` re-resolves deliberately. The reporter also
never uses a proxy (`--noproxy '*'`).

**Proving it.** `wasp-egress.sh hive test` (menu → All tools → Security → 26) does three
things:

- it asks the Hive for `/api/v1/ping`;
- it prints the key the Hive presents;
- it says whether that key matches the pin this VM enrolled with.

Compare that key with `hive-admin pin` before enrolling a VM. A mismatch
after enrolling means reports are being withheld, correctly, until you know
why.

Day to day, on the VM:

| | |
|---|---|
| `wasp-hive-report.sh status` | where it reports, when it last did, the last failure |
| `wasp-hive-report.sh show` | the exact JSON it would send |
| `wasp-hive-report.sh leave` | stop reporting and delete the token |

---

## What a VM reports

Nothing in the report is measured at send time except health and CrowdSec.
Everything else is read from what the scheduled jobs already recorded, so a
report costs a few file reads and three `podman exec` calls.

| Section | Source on the VM |
|---|---|
| `health` | `validate-wordpress.sh --check` (line and exit code), disk use, uptime |
| `versions` | WordPress, PHP and MariaDB, from the containers |
| `vulns` | the daily scan's saved report (`/var/cache/wp-vulns/last-report.txt`) and its state: when, complete or not, which sources, each finding with severity and CVE |
| `malware` | the last live-site scan (`/var/lib/wp-malware-scan`) |
| `integrity` | `wasp-verify-integrity.sh` (installed tooling vs the signed manifest) and the weekly core/plugin checksum verification |
| `crowdsec` | LAPI reachable, bouncer state, active bans, alerts in 24h, top five scenarios; `appsec`: on or off, listening, failure action, memory, watchdog restarts and requests blocked in 24h |
| `backups` | newest local dump, last off-VM upload, whether off-VM is configured, last error |
| `attacks`, `blocks` | what CrowdSec saw and blocked on this VM's own site; also sent every two minutes by `live`. The Hive keeps each attack once |
| `host` | the daily scan of Alpine, Podman and the running images: every flaw with a fix, and why it is "not affected" where that holds |
| `seo` | whether search engines may index the site, and pages without a description |
| `egress.temporary` | what `wasp-egress` has open temporarily, and when it closes |
| `controls` | MFA, admin IP restriction, login slug, egress proxy, VM egress restriction, profile, release signature, alert mail, heartbeat, vulnerability sources |
| `links` | 10.34: how many other sites the content links to, how many the VM's own check flagged, and whether Cloudflare's family filter was usable; once a day also `domains`, the list itself (see *Where links lead*) |

`wasp-hive-report.sh show` prints it. The schema is `1`. A field an older VM
does not send makes a compliance control **unknown**, never **fail**.

### States on the fleet page

| State | Means |
|---|---|
| **critical** | validate says CRITICAL, or a CRITICAL malware finding, a CRITICAL known vulnerability, or installed tooling that does not match the signed manifest |
| **warning** | validate says WARN, a HIGH vulnerability or malware finding, an incomplete vulnerability scan, a core/plugin file that fails its checksum, CrowdSec unable to reach its LAPI, AppSec switched on but not listening (requests passing uninspected), or a link the Hive found leading somewhere it should not (10.34) |
| **stale** | no report for 45 minutes (`STALE_MINUTES`). Stale outranks everything: an old report describes a VM that may not exist in that state any more |
| **never** | enrolled, but no report has arrived |

---

## Where links lead (10.34, `LINKCHECK=1`)

A site links to a church, a club, a supplier. One of them lets its domain
lapse, and whoever buys it serves gambling or pornography at the old address.
Nothing on the site changed. The VM can ask Cloudflare's family filter about
each domain over plain DNS, but it may not open web pages: its egress is
limited by design. The Hive can, so it does the rest.

**On the Hive** it is `LINKCHECK=1` in `hive.conf` (on in a new install); the
WASP-Hive guide has the settings.

**How it works.**

- Each VM runs `wp-links.sh destinations` daily and sends the list of other
  sites its content links to (at most 500) with its next report. The Hive keeps
  the latest list per VM, apart from the reports.
- A background worker checks one domain at a time, `LINKCHECK_PER_HOUR` an hour
  (60), and each domain again after `LINKCHECK_DAYS` (7). A domain linked from
  several VMs is checked once. Never-checked domains go first.
- For each domain:
  - **Cloudflare's family and security resolvers**, over DNS-over-HTTPS:
    adult and malware. Only believed when the family resolver blocks its own
    test name.
  - **The registry (RDAP)**: when the domain was last registered, or that it no
    longer is; its status, expiry, registrar and nameservers; and the
    registrar's own record where the registry points to it (a registry
    auto-renews `.com` at expiry, the registrar has the real date). The
    registry for each top-level domain comes from IANA's list.
  - **The page**: fetched as a browser would, redirects and meta refreshes
    followed (at most five), and read for gambling, adult and pharmacy words in
    its title and description, the adult-content (RTA) label, domain-parking
    services and "this domain is for sale" pages.
  - **The first look is kept** as a baseline: where the page led, and who
    held the domain and ran its DNS. A domain that later leads to a different
    site, has another registrar or other nameservers is shown to look at. A
    10.34 baseline gains the registry part on its next check.
- The verdict is worked out per VM, because only the VM knows since when its
  page has carried the link. A domain registered again after that has a new
  owner, and is flagged even if its page looks ordinary.
- **A registrar's own auction keeps the registration date** (10.35). GoDaddy
  sells lapsed domains before they are deleted, so the buyer never registers
  again. Caught on the way: hold, redemption period or pending delete, or an
  expiry date passed in the registrar's record (flagged; "auto renew period"
  alone is shown to look at). Caught after: nameservers of a parking or
  domain-sale service (GoDaddy's NameFind and Afternic among them) or of a
  registrar's expired-domain service (flagged), a change of registrar or
  nameservers since the first look (to look at), and GoDaddy's expired and
  for-sale pages.
- The answer to every report carries the verdicts for that VM.
  `wp-links.sh destinations` shows them on the VM with the page, the words
  linked and the fix, and `clean --links` will remove them.
- On the fleet page a VM with a link to remove turns **warning**. The node page
  has a "Links to other sites" panel: what is to remove, what to look at, and
  how far the checking has got.

**What this changes about the Hive.** It is the first thing on the Hive that
connects out to addresses that come from the VMs, so:

- **Public addresses only, ports 80 and 443 only.** A name is resolved once,
  every address it gives is checked, and the connection goes to that checked
  address (the name still goes in the TLS SNI and Host header). A redirect is
  checked the same way before it is followed. A link in a WordPress database
  therefore cannot make the Hive fetch `http://10.0.0.1/` or a cloud metadata
  address.
- **Read, never run.** At most 512 KB of a page, ten seconds, no cookies, no
  scripts. The dashboard shows what it found as text, never as a link or HTML.
- **A compromised VM** could make the Hive visit up to 500 public sites of its
  choosing, at the worker's pace. That is the whole of what it gains.
- **Sites see the Hive's address.** A site's owner can tell that the Hive
  looked at it, and a parked domain may log it. If that matters, give the Hive
  its own way out.
- The Hive needs outbound 443 (and 80, for sites without HTTPS) to the
  internet. It already had it: only inbound is filtered.

**Checking without a Hive.** WASP-Hive's `linkcheck.py` runs the same checks on
any machine with Python 3: `wp-links.sh destinations --export > links.json` on
the VM, then `python3 linkcheck.py links.json` (or `--domain <name>`).

---

## Tests

`test/test-hive-report.sh` runs this repository's `wasp-hive-report.sh` and
`wasp-egress.sh hive` against a real WASP Hive server, end to end: pinning, a
re-keyed Hive, token rotation, cross-node writes, the token never on a command
line, the egress path and `--resolve`, the links list sent once and the
verdicts kept. The server is WASP-Hive's: set `WASP_TEST_HIVE=<a WASP-Hive
checkout>`; without it the test says SKIPPED. The same file runs in WASP-Hive
against public WASP.
