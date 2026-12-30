# Behind a reverse proxy: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Behind a reverse proxy

Most WASP deployments sit behind something — Nginx Proxy Manager, Caddy,
HAProxy, an OPNsense-fronted NPMplus. That one fact changes what this VM can
enforce, and for a long time the installer got it wrong in a way that looked
right from every angle.

Read this section before putting a WASP site behind a proxy. It is short and it
is the difference between a site that blocks attackers and a site that writes
down their addresses.

### The enforcement gap

A reverse proxy terminates the client connection. Every packet that reaches
this VM therefore comes **from the proxy**, not from the visitor.

`mod_remoteip` recovers the real client address from `X-Forwarded-For` and
hands it to Apache, so the access log is correct, and CrowdSec — which reads
that log — detects correctly and bans the correct address.

Then `cs-firewall-bouncer` adds that address to this VM's nftables.

Nothing is blocked. Not one packet from that address ever arrives here.

```
cscli decisions list                  →  the ban is there
nft list set inet crowdsec ...        →  the address is there
the CrowdSec console                  →  1 remediation component
the attacker                          →  unaffected
```

Every signal agrees that enforcement is working, and none of them is looking at
the only thing that matters: whether traffic from a banned address can reach
the firewall holding the ban.

This is the worst failure shape in the whole project, and it had a second
layer. The installer **refused to certify a VM whose local bouncer was
not running and registered** — so the strictest setting insisted on the one
configuration that cannot work behind a proxy, and read its presence as proof.
A fail-closed gate on an inert control is not fail-closed; it is a gate that
cannot fail.

### Three answers, and the installer makes you pick one

When you give the installer a reverse proxy address, it asks where bans should
be enforced. There is no safe default, so there is no default.

| Mode | Detection | Enforcement | When it is right |
|---|---|---|---|
| `upstream` | here | the LAPI's bouncer, at the proxy or the edge firewall | **Behind a proxy. Nearly always this one.** |
| `detect-only` | here | nowhere | You want the alerts and enforcement lives somewhere this VM cannot see. Recorded as a production blocker. |
| `local` | here | this VM's nftables | Direct access, or a proxy that preserves the client source address at layer 3 (transparent/DSR). Blocked under production when a proxy is set. |

In `upstream` mode the agent reports to a central LAPI and **no local bouncer is
installed**. That absence is deliberate: a bouncer here would fill this VM's
nftables with client addresses that never send it a packet, and the next person
to read that set would reasonably conclude blocking was happening.

Detection stays local in every mode, because this VM is the only place that
sees real client addresses at all.

### Pointing a VM at a central LAPI

The machine has to be registered on the LAPI host first — often someone else's
job, or a later sitting — so this works during the install or afterwards.

```sh
# On the LAPI host. If it runs in a container, as it does on NPMplus,
# prefix with: podman exec crowdsec
# -f /dev/null matters: without it cscli also writes the new login into the
# LAPI host's own credentials file, and refuses because that file exists.
# Never --force -- that overwrites the LAPI host's own login.
cscli machines add wp01 --password 'generated-password' -f /dev/null

# On the WASP VM
doas wp-hardening.sh cs-lapi http://10.20.10.10:8080/ wp01 'generated-password'
```

That re-creates the agent against the new LAPI, confirms it authenticated,
stops the local bouncer, removes its nftables table, and records the topology.
With [restricted egress](network-planning.md#outbound-firewall-optional-host-service-layer), it
first checks that this VM may reach the LAPI's port at all; if not it changes
nothing and names the `egress-allow` command. The installer allows the LAPI by
itself; this check is for a LAPI added or moved later.
If it cannot authenticate it says so and changes nothing permanent — the
credentials are the easy part to get wrong and the easy part to retry.

**A stock CrowdSec install binds its LAPI to `127.0.0.1:8080`.** It is then
unreachable from anywhere else no matter how correct your credentials are, and
the symptom — an agent that starts cleanly and reports nothing — points at
credentials. Publishing the LAPI is a change on that host, not on this VM. The
installer refuses a loopback LAPI URL for this reason, and tests the address
you give it from the Proxmox host before the build starts, so a loopback
binding is named as the cause instead of being hunted through password resets.

That test is from the Proxmox host, which is not where the VM will be, and the
installer says so in both directions: a refused connection is strong evidence
of a loopback binding, and a successful one does not prove the VM's own segment
is permitted. The install tests again from inside the VM and records a
production blocker if the agent cannot authenticate.

**One machine credential per tenant, never a shared login.** A shared login
makes `cscli machines list` useless for working out which site raised an alert,
and revoking one site's access takes every site down with it. The installer
defaults the machine name to the VM's hostname, which is already unique and
already written down everywhere else.

Three things present identically from a WASP VM and have different causes, which
is why the installer asks about each rather than assuming: an agent that cannot
reach the LAPI, an agent whose login was never registered, and an agent pointed
at a LAPI with no bouncer behind it. All three give a clean start, a healthy
service, and nothing blocked.

### Never-ban lists, and why they matter more behind a proxy

A whitelist on a WASP VM is usually described as self-protection: CrowdSec bans
at the packet filter, so mistyping an admin password five times locks you out of
HTTP and SSH together, recoverable only from the Proxmox console.

With upstream enforcement the blast radius changes. A decision made here is
sent to the central LAPI, and the bouncer there applies it to **every site
behind that proxy**. A false positive on your own address stops being a
one-site problem and becomes a fleet-wide outage you cannot fix remotely,
because the path you would fix it through is also blocked.

The whitelist runs on this VM's engine, so it stops the ban being *proposed*.
That is the only place it can be stopped — once a decision reaches the LAPI it
is already shared.

**Include the proxy's own address.** There is a specific route to needing it,
and it is not unlikely: if `X-Forwarded-For` substitution breaks — a proxy
config change, a header set inside one `location` block instead of at server
level — this VM sees every request as coming from the proxy. One brute-force
attempt then bans the proxy, and the site is gone. Behind a central LAPI, every
site is gone. The installer offers it as the default and asks again if you
remove it.

**`100.64.0.0/10` if you administer over an overlay.** NetBird, Tailscale and
ZeroTier put your real source address in CGNAT space, which is **not** RFC1918,
so CrowdSec's own stock whitelist never covers it. Remote administration is
exactly the case where a lockout is expensive. The installer offers this
separately rather than folding it into the default, because a `/10` is a large
trust grant and should be a deliberate yes.

**Entries are written as a postoverflow, not a parser-stage whitelist.** The
bucket still fills, the alert still fires, and only the ban is dropped — so a
whitelisted machine of your own that starts tripping scenarios is still visible
in `cscli alerts list`. At the parser stage the events are discarded before any
scenario sees them and the address becomes invisible, which is the wrong trade
for a machine you administer from.

**This covers only what this VM proposes.** The engine on the proxy reads its
own logs; the one on the firewall reads SSH and GUI auth failures. Neither
consults this file, so either can ban you while this VM proposed nothing —
fumbling an SSH password on the firewall is the usual way. Put the same
addresses on each enforcing engine, as a postoverflow:

```yaml
# /etc/crowdsec/postoverflows/s01-whitelist/trusted.yaml  — on the ENFORCING host
name: trusted-management
description: "Never ban management sources"
whitelist:
  reason: "trusted management"
  ip:
    - "10.0.0.160"
  cidr:
    - "10.20.0.0/16"
    - "100.64.0.0/10"
```

Do that **before** enabling the bouncer there. The installer prints this block
filled in with your own answers, so it is in the install log when you need it.

Nothing is permanent — adjust later without reinstalling:

```sh
doas wp-hardening.sh crowdsec-whitelist list
doas wp-hardening.sh crowdsec-whitelist add 10.0.0.161
doas wp-hardening.sh crowdsec-whitelist remove 10.0.0.161
```

### Proving enforcement, which this VM cannot do alone

```sh
doas wp-hardening.sh cs-doctor
```

`cs-doctor` now reads the topology first and answers accordingly. In `upstream`
mode it tests that a decision reaches the LAPI, and then tells you plainly that
it cannot see the rest — a decision the LAPI accepted is only dropped if that
host's bouncer is enforcing, and that is checked there:

```sh
# on the LAPI host — a registered bouncer is not an enforcing one.
# A row with no recent Last API pull has never authenticated.
cscli bouncers list

# on OPNsense
pfctl -t crowdsec_blocklists -T show | head

# on a Linux bouncer
nft list set inet crowdsec crowdsec-blacklists
```

It also adds a step that none of the others could ask: **can a local ban match
real traffic at all?** It counts addresses in the access log other than the
proxy's. If every request came from the proxy and this VM is set to enforce
locally, that is reported as a fault — because steps one through seven can all
pass on a VM where nothing is ever blocked.

On a VM built before 10.4 there is no recorded topology. `cs-doctor` says so,
infers from the configured proxy address, and warns that the live test proves
the plumbing rather than the protection.

### The trusted proxy must be exactly one address

```apache
RemoteIPInternalProxy 10.20.10.10      # correct (10.15 and later)
RemoteIPInternalProxy 10.20.0.0/16     # authentication bypass
RemoteIPTrustedProxy  10.20.10.10      # 10.14 and earlier: locks LAN/overlay admins out
```

`mod_remoteip` walks `X-Forwarded-For` from the **right**, popping entries for
as long as they match a declared proxy, and takes the first address it does not
trust as the client. Name a range and every host inside that range can prepend
whatever client address it likes and have Apache believe it.

That forged address is:

- the address CrowdSec bans — so any third party can be banned on demand
- the address `Require ip` is evaluated against for wp-admin
- the address the login guard counts failed attempts against
- the address the contact-form rate limit keys on

One compromised neighbour on the same segment becomes an authentication bypass.
This is why it is a contract rather than a recommendation, enforced at four
points: `install.sh` refuses a CIDR or a list before anything is built,
`lib/03` and `lib/06` each assert it before writing, and
`test/check-trusted-proxy.py` stops the constraint being loosened in the source
tree — the one failure the runtime assertions cannot catch, since they would
faithfully assert whatever weaker rule replaced them.

A hostname is refused too. Apache resolves the directive once at startup, so a
name that later resolves elsewhere leaves Apache trusting an address nothing
told it about.

**Why `InternalProxy` and not `TrustedProxy` (10.15).** `RemoteIPTrustedProxy`
treats what the proxy reports as an *external* address and throws away any
private value (`appears to be a private IP or nonsensical. Ignored`). Behind a
private reverse proxy the administrator's own address is always private — the
LAN, or an overlay such as NetBird masquerading onto it. So Apache kept the
proxy as the client, the `Require not ip <proxy>` guard denied it, and wp-admin
returned Apache's 403 to the operator on every tenant, while every internet
visitor was substituted correctly and the site looked healthy.
`RemoteIPInternalProxy` with **one** address accepts private client values
without widening who may set the header: only a connection *from* that address
has its `X-Forwarded-For` read at all, and the proxy overwrites the header with
`$remote_addr` (see the NPMplus configuration below), so the value is the
proxy's own observation of the client.

**Declared once.** `mod_remoteip`'s proxy lists append across files. Through
10.14 the directive was written into `wp-security.conf` *and* into a second file
mounted over `mods-enabled/remoteip.conf`, so correcting one changed nothing.
Since 10.15 that second file is a directive-free mask, and the static check
refuses a declaration anywhere but `lib/03`.

**The WordPress image works against you here.** It ships
`/etc/apache2/conf-enabled/remoteip.conf` declaring every RFC1918 range as
`RemoteIPInternalProxy`. That widens XFF trust to all private space. The
danger is the ranges, not the directive. WASP masks that file at install, and
the static check refuses any declaration that is not a single variable. A VM
provisioned before 10.6 was built without the mask; `remoteip-fix` (below, and
the 10.21 upgrade step) records it in `wp-run-extra.env` and disables the file
in the running container until the next rebuild applies the mount.

**A VM built by 10.14 or earlier** has the old declaration. Repair it on the VM:

```sh
doas wp-hardening.sh remoteip-fix --check   # report only
doas wp-hardening.sh remoteip-fix           # rewrite in place, configtest, restart, verify
```

or from the Proxmox host, before the tool is on the VM, with the commands in the
10.15 entry of `CHANGELOG.md`. `validate-wordpress.sh` fails on the old
declaration, and the menu has it under Security → 31.

### Reaching wp-admin through the proxy

Two different 403 pages mean two different refusals:

| Page | Who refused you | Why |
|---|---|---|
| A bare **403 Forbidden** (nginx) | The reverse proxy | You reached it from an address its admin rule does not allow |
| **Forbidden** — *You don't have permission to access this resource.* | Apache on the VM | `mod_remoteip` did not substitute your address; on 10.14 and earlier, the `TrustedProxy` declaration above |

The first is almost always DNS. If your workstation resolves the site's name
through public DNS, the request leaves for the internet and comes back through
the router's NAT loopback, which rewrites the source to the premises' public
address. The proxy then sees every device at that location as one public IP,
and none of them matches an allow rule for the overlay or the LAN.

Check what your workstation resolves, and what the proxy saw:

```sh
resolvectl query <domain>                          # workstation: want the proxy's private address
docker logs npmplus 2>&1 | grep wp-admin | tail -3   # on the proxy host: the client: field
```

Make your admin machines resolve the published name to **the proxy's private
address**, by one of:

- a line in each admin machine's hosts file: `10.20.10.10 <domain> www.<domain>`
  (`resolvectl` then reports `Data from: synthetic`)
- a DNS record in the overlay (NetBird DNS), or a nameserver group sending the
  client domains to the split-horizon resolver (OPNsense Unbound), which covers
  every enrolled device at once

The request then crosses the overlay and arrives at the proxy from the overlay's
masquerade address, which is the one the proxy's admin rule allows. Do **not**
add the premises' public address to that rule: it admits every device at that
location.

A brand-new site shows the bare 403 to *everyone*, on every page: with no
database, WordPress redirects every request to `/wp-admin/install.php`, which
is behind the admin rule. That is the rule working. It clears once the site is
imported or installed from the admin path.

### WP-Cron and the loopback path

WordPress calls its own public hostname for WP-Cron, Site Health and parts of
the REST API. With split-horizon DNS that name resolves to the proxy, so those
calls leave the VM, cross a segment boundary, and need a permitted path back to
the proxy on 80 and 443.

Where each site sits on its own VLAN — which is the point of putting it there —
that path does not exist by default. The calls are dropped and the symptom is
"scheduled posts stopped working", which mentions neither DNS nor the firewall.

Two fixes. Pick one deliberately and write down which:

**A hosts entry on the VM.** The installer offers this when a proxy and a
domain are both set, and writes `127.0.0.1 example.com www.example.com`. The
call never leaves the VM, so no firewall rule is needed. The cost: loopback
stops exercising the real path, so a broken proxy host or certificate no longer
surfaces in Site Health.

**A firewall rule.** Permit the site's segment to the proxy on 80 and 443. On
OPNsense this needs an explicit sequence number inside the interface-group band
so it sorts *above* the east-west block — a rule saved at the GUI default lands
below it and does nothing. The Sequence field is advanced-mode only; type `seq`
in the dialog's Search form box to reach it.

Doing both and forgetting which one is load-bearing is how this becomes
unexplainable six months later.

### Rolling out a fleet

Ten sites behind one proxy means answering the same three questions ten times,
and the tenth answer is the one that gets mistyped. Those answers can be preset
in the environment, which also means the values live in a runbook rather than in
someone's terminal history:

```sh
export WASP_PROXY_IP=10.20.10.10          # single literal address
export WASP_CS_ENFORCEMENT=upstream       # local | upstream | detect-only
export WASP_CS_LAPI_URL=http://10.20.10.10:8080/
export WASP_CS_LAPI_LOGIN=wp01            # must already exist on that LAPI
export WASP_CS_LAPI_PASSWORD='...'
export WASP_LOOPBACK_HOSTS=1              # 1 = hosts entry, 0 = via the proxy
export WASP_CROWDSEC_WHITELIST=10.20.10.10,10.0.0.160,100.64.0.0/10

sudo -E ./install.sh
```

`WASP_CS_LAPI_LOGIN` is the one to vary per tenant — one machine credential
each. The whitelist is usually identical across every site behind one proxy,
which is exactly why it should not depend on remembering it ten times.

`install.sh` validates all of it before downloading an image or creating a
disk. A typo costs two seconds rather than fifteen minutes and a half-built VM
to clean up. It refuses:

- a CIDR, a list, or a hostname in `WASP_PROXY_IP`
- an unrecognised `WASP_CS_ENFORCEMENT`
- `upstream` missing any of the URL, login or password — which would otherwise
  degrade to detect-only with a message nobody is there to read
- a LAPI URL with no scheme, or one pointing at loopback
- a malformed entry in `WASP_CROWDSEC_WHITELIST`. This one is validated for a
  different reason than the rest: a bad entry fails *nowhere* at runtime.
  CrowdSec loads the file, ignores what it cannot parse, and the address you
  believe is protected is not — found out during a lockout, or never.

and it warns, without refusing, when the proxy's address is absent from the
whitelist, since an unattended run cannot be asked at a prompt.

and prints the contract it was given, so an unattended run records what it was
told and not only what it did.

`sudo -E` matters. Without `-E`, sudo strips the environment and every preset
is silently absent.

Per tenant, end to end:

1. Build the VM on its own segment.
2. Add a proxy host pointing at `http://<vm>:80`. Websockets on. Raise
   `client_max_body_size`, or media uploads fail partway with an unhelpful
   error.
3. Issue the certificate by DNS-01 rather than HTTP-01 — inbound 80 may be
   blocked upstream, and DNS-01 gets you wildcards besides.
4. Confirm `RemoteIPInternalProxy` is the proxy's single literal address,
   declared once (`doas wp-hardening.sh remoteip-fix --check`).
5. Add the split-horizon record for the published name → **the proxy**, never
   the VM's own address. Internal clients then take the identical path external
   clients take, so what you test inside is what the world gets.
6. Register the CrowdSec agent against the central LAPI; no local bouncer.

Then confirm the real client address — not the proxy's — is reaching WordPress,
on day one:

```sh
doas tail -5 /home/wpuser/wp/logs/access.log
doas wp-hardening.sh proxy-check
```

Historical log data is not re-derivable. Catching this on day one costs a
minute; catching it after a month of traffic costs the month.

### Split-horizon DNS (Technitium) — so LAN clients get a real IP

A client on your own LAN resolving the public name goes out to the router and
hairpins back, and the router rewrites the source address on the way. nginx
genuinely sees the router, not the workstation — so rate limiting, CrowdSec and
GeoIP treat every LAN device as one visitor. No Apache or proxy setting fixes
that; the client address is gone before the proxy is reached.

Split-horizon DNS fixes it by keeping LAN traffic on the LAN.

**Use a Conditional Forwarder Zone, not the Split Horizon app.** The app is for
serving different answers per client subnet from a zone you host. If your public
DNS lives at Cloudflare (or anywhere else), you only need to override one name
locally — and Technitium's maintainer says so directly on a case like this:
*"just adding the A record in the forwarder zone will work. You do not need to
use the APP record for Split Horizon app here."*

1. **Zones → Add Zone**
   - Zone: `example.com` (your apex, not the subdomain)
   - Type: **Conditional Forwarder**
   - Forwarder: your normal upstream — `9.9.9.9`, or whatever the VM uses
2. **Add an A record inside that zone**
   - Name: `test` (the subdomain only)
   - Type: `A`
   - IP: `192.168.100.101` — **the proxy's LAN address, not the VM's.** TLS
     terminates at the proxy; pointing at the VM skips it and breaks HTTPS.
3. **Point LAN clients at Technitium** — DHCP option 6, or per-device.

Anything in that zone without a record still forwards upstream, so the rest of
your domain keeps resolving publicly. Only the name you override stays local.

Verify from a LAN client:

```sh
nslookup site.example.com          # should return your proxy's LAN IP
```

Then load the site and check the access log shows the workstation's address
rather than the router's:

```sh
doas tail -5 /home/wpuser/wp/logs/access.log
doas wp-hardening.sh proxy-check
```

**Two things worth knowing before you do this.** The certificate must still
validate — you are reaching the same proxy by the same name, so it does, but
only if you point at the proxy rather than the VM. And if Technitium goes down,
LAN clients lose that name entirely rather than falling back to the public
answer; a second Technitium instance, or a hosts-file entry on the machine you
administer from, is worth having.

**This matters less than it looks.** Your LAN is inside the admin CIDR already,
so the controls that degrade are ones that were never doing much for trusted
addresses. External clients — the ones CrowdSec exists for — resolve correctly
without any of this.

### Nginx Proxy Manager and NPMplus

The steps, the settings and what each error means are in the manual: [The reverse
proxy](../manual/09-the-reverse-proxy.md). The settings themselves come from the VM, with
its own values in them, and are not repeated here: a copy went out of date and lost the
two lines that keep public forms working.

```sh
doas wp-hardening.sh nginx-snippet
```

`test/test-nginx-snippet.sh` runs what that prints in a real nginx, laid out as each
product lays out its pages. The reasons behind it:

- **nginx drops inherited headers.** A `location` with any `proxy_set_header` of its own
  ignores all of them from the level above, and the same goes for `add_header`. Both
  products have headers of their own in `location /`, so either directive typed at the top
  of the Advanced box does nothing for the site's pages. `proxy_hide_header` *is*
  inherited. Until 10.59 the snippet used all three: it hid the VM's security headers and
  put nothing in their place on NPM.
- **`X-Forwarded-For`.** NPM appends the visitor's address to whatever the visitor sent, so
  a forged header arrives as `<forged>, <real>`. `mod_remoteip` reads from the right and
  stops at the first address that is not the proxy, so it takes the real one, as long as
  the VM trusts exactly one address ([above](#the-trusted-proxy-must-be-exactly-one-address)).
  NPMplus, and the snippet's own locations, send only the real one.
- **The limit counts `POST` to the login page only.** Counted by address alone, the page's
  own styles and scripts use it up, and nginx's default answer is 503. Counted across
  wp-admin, uploading ten pictures is refused.
- **An address that starts like the login page.** `/desk` also matches `/desktop-computers/`
  unless the pattern ends there.
- **CSP stays on the VM.** wp-admin needs `unsafe-eval` and the public site does not, so one
  policy at the proxy would break one or weaken the other.

#### Verify the headers actually arrive

Setting a header on the VM is not the same as a visitor receiving it. Check from outside:

```sh
curl -sI https://your-domain/ | grep -iE 'x-frame|x-content-type|referrer|permissions|strict-transport|content-security'
```

An external scan of a live WASP site once found **none** of the VM's headers reaching the
internet. The likeliest cause is this project's own snippet of the time (above). If yours
are missing, print it again and replace what is in the Advanced box.

#### Maps, reCAPTCHA and fonts: what the security header allows

WASP's Content-Security-Policy lets a page load scripts, frames, styles and fonts from the site itself and nowhere else. An imported site that embeds a Google map, reCAPTCHA or Google Fonts then breaks without a word: on one field site the footer map vanished and every enquiry failed with "The Captcha field cannot be blank". Each outside service is a setting, kept in `/etc/wp-install/embeds`, so the header can be rebuilt from it and an upgrade leaves it alone.

```sh
doas wp-hardening.sh embeds status                 # what is allowed; does the live header match?
doas wp-hardening.sh embeds allow google-maps recaptcha
doas wp-hardening.sh embeds deny youtube
doas wp-hardening.sh embeds add frame-src https://player.vimeo.com   # anything else
doas wp-hardening.sh embeds mode report            # block nothing, report everything
doas wp-hardening.sh embeds scan                   # read the site's own pages: what does the header block?
doas wp-hardening.sh embeds report [hours]         # what browsers reported blocking (default 168)
doas wp-hardening.sh embeds mode enforce
```

| Service | Allows | For |
|---|---|---|
| `google-maps` | frames from `www.google.com`, `maps.google.com` | an embedded map |
| `recaptcha` | scripts from `www.google.com`, `www.gstatic.com`; frames from `www.google.com` | the captcha widget. Also opens `www.google.com` in the egress allowlist, which the server-side check needs |
| `google-fonts` | styles from `fonts.googleapis.com`; fonts from `fonts.gstatic.com` | Google-hosted fonts |
| `youtube` | frames from `www.youtube.com`, `www.youtube-nocookie.com` | embedded videos |

Each change rewrites the public and wp-admin lines of `wp-security.conf` together, in place (the container is given that one file), and keeps the previous copy. Apache must accept it, or the old file goes back. Then WordPress restarts, which a graceful reload did not do for this header, and the live header is read back. A header edited by hand before 10.28 is adopted on first use, so a site fixed by hand keeps working.

**Forms** (10.87). A form may send to the site itself or to any `https://` address (`form-action 'self' https:`), so donation and newsletter forms that post to their own service keep working. One that sends over plain `http://` is stopped, and `embeds scan` names it: change its address to `https://` in the page. `base-uri 'self'` keeps planted HTML from sending every link of a page elsewhere. Neither is a setting.

**Not sure what a site needs?** `embeds scan` reads the front page and up to 14 pages it links to, and names every script, frame or style sheet the header would block, with the command that allows it. It needs no visitor. `validate-wordpress.sh` runs it too. What a page loads later, from a script, it cannot see; for that, `embeds mode report` sends the policy as `Content-Security-Policy-Report-Only`. Nothing is blocked, and each page view that would have been blocked sends a report to the `08-wasp-csp-report.php` mu-plugin. That logs one line per report: the directive, the blocked origin (scheme and host only) and the page's path. It logs no visitor address, no query string and none of the code sample a browser may send, at most 300 lines an hour. `embeds report` groups those lines by host, names the service to allow, or prints the exact `embeds add` line. Browse the site, read the report, allow what it names, then `embeds mode enforce`. The enforcing header carries the same report address, so a later blocked embed shows up there as well.

`validate-wordpress.sh` checks that the live header matches the setting, warns while report-only mode is on, and says so when a Google embed was added by hand without the setting. Menu: Security, 35 to 37.

#### Opener isolation and hotlink protection

Two headers the security header does not cover, kept in `/etc/wp-install/headers` and written into one marked block of `wp-security.conf` (10.29):

| Header | Default | What it does |
|---|---|---|
| `Cross-Origin-Opener-Policy: same-origin-allow-popups` | on | Another site that opens this one in a window or tab loses its handle on it, so it cannot steer or probe the page. Popups this site opens itself keep theirs, so a PayPal checkout or a "sign in with Google" window still reports back. `same-origin` would break those. |
| `Cross-Origin-Resource-Policy: same-site`, on `/wp-content/uploads/` only | off | **Hotlink protection.** Browsers refuse to show the site's uploaded images and files on another site's pages; the site's own www and bare names are the same site. Search engines and link previews (Facebook, LinkedIn, Slack) fetch from their own servers, so they are not affected. A newsletter, or another of the client's sites on a different domain, that shows these images is, which is why it is a setting. |

```sh
doas wp-hardening.sh headers                 # what is on, and does the site serve it?
doas wp-hardening.sh headers hotlink on|off
doas wp-hardening.sh headers coop on|off
doas wp-hardening.sh headers apply           # rewrite the block from the settings
```

Each change rewrites only that block, in place, and keeps the previous file. Apache must accept it or the old file goes back. Then WordPress restarts and the live headers are read back. `embeds` leaves the block alone, and `headers` leaves the CSP lines alone. New builds have the block with opener isolation on; the 10.29 upgrade step adds it to older VMs. With opener isolation, pages (not pictures, files or the REST API) also carry `Cross-Origin-Resource-Policy: same-origin` (10.86), so another site cannot pull them into its own memory. `validate-wordpress.sh` checks the live headers against the settings. Menu: Security, 40 and 41.

#### `security.txt`

```sh
wp-hardening.sh security-txt security@yourdomain.com
```

[RFC 9116](https://www.rfc-editor.org/rfc/rfc9116). One small file telling a researcher who finds something where to send it. Without one they give up, post publicly, or email WHOIS — none of which is how you want to learn about a vulnerability in a client's site.

It writes `Expires:`, which the RFC requires and everyone forgets. A stale `security.txt` is worse than none: it tells a researcher the contact is current when it may not be. A weekly job gives it another year when less than 60 days are left (10.86). The installer asks for the address; it is **public**, so WASP never fills in one by itself.
