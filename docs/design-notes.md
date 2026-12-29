# Design notes

The longer stories behind some files: why a thing exists, what was tried, what
went wrong on a real site. They used to be the opening comments of those files,
which made the files slow to start reading. Each file keeps what you need while
changing it; this keeps the rest, moved here in 10.58 and otherwise unchanged.

A file's opening comment stays at 60 lines or fewer (`test/check-header-length.py`).

## One profile

*The installer, until 10.58.*

There were two deployment profiles. `standard` let a verification failure (a
registry that did not answer during digest pinning, a Squid that would not
start) warn and carry on, for a lab machine; `production` stopped. In practice
every fail-closed control had two behaviours, and every outside evaluation
reported the same class of finding: "X fails open under standard". Each was
accurate. A client VM built on the wrong answer to one question looked identical
and guaranteed nothing.

The installer stopped offering `standard` first, and 10.58 removed the branches
that still honoured it in the stages, `update.sh` and `validate-wordpress.sh`.
The same release stopped asking about Squid and about image pinning: "no" to the
first built a VM the installer refused to certify, and "no" to the second was
overruled a few lines later. The one escape is `WASP_DEV_UNVERIFIED=1`, for a
checkout with no signed release, and such a VM is marked UNVERIFIED for good.

## The contact form handler

*`payload/mu-plugins/05-wasp-contact.php`*

```text
WHY THIS EXISTS

Every WordPress site needs a contact form, and the usual answer is a plugin
— Contact Form 7, WPForms, Gravity Forms. Each is tens of thousands of lines
of code, an admin UI, a database table of submissions, and a supply-chain
dependency, to accomplish "take three fields and email them".

Contact form plugins are also disproportionately represented in WordPress
vulnerability disclosures, because they accept unauthenticated input by
definition and are installed on millions of sites.

This is the same job in ninety lines, using wp_mail() and therefore whatever
relay the VM already has configured. It has no admin screen, stores nothing,
and cannot be deactivated from wp-admin because it is a mu-plugin.

THE ONE RULE THAT MAKES THIS SAFE

THE RECIPIENT IS DECIDED SERVER-SIDE AND NEVER READ FROM THE REQUEST.

A handler that emails whatever address the form supplies is an open relay:
anyone can POST to it and have your server send mail to anybody, with your
domain's reputation attached. That is how a contact form becomes a spam
cannon and a domain ends up on a blocklist.

The recipient here is get_option('admin_email'), overridable only by a
constant in wp-config.php or a PHP filter — both of which require access to
the server. Nothing in $_POST can change where mail goes.

USING IT WITH ANY FORM

Your form needs three things:

  1. action="/wp-admin/admin-post.php"  and  method="post"
  2. <input type="hidden" name="action" value="wasp_contact">
  3. A honeypot field named "website", visually hidden

Field names default to name / email / message. To use different ones — a
form you did not write, or a translated theme — filter them:

  add_filter('wasp_contact_fields', function ($f) {
      return array('name' => 'your_name',
                   'email' => 'your_email',
                   'message' => 'enquiry');
  });

Any additional fields are included in the email automatically, so a form
with "company" or "budget" needs no code change at all.

To send somewhere other than the admin address, in wp-config.php:

  define('WASP_CONTACT_TO', 'sales@example.com');

WHAT THIS DELIBERATELY DOES NOT DO

NO CSRF NONCE. A nonce must be generated in PHP when the form renders, and
these forms frequently live in page-builder HTML modules that do not execute
PHP. The realistic threat to a contact form is spam, not forgery — an
attacker gains nothing by causing you to email yourself. The honeypot and
rate limit are the proportionate controls.

If your form IS rendered by PHP, add wp_nonce_field('wasp_contact') to it and
this handler will verify it. It checks for a nonce and requires one when
present, so adding it strengthens the form without any change here.

NO STORAGE. Submissions are emailed, never written to the database. Nothing
to breach, nothing to export under a subject access request, no admin screen
to secure. Your mailbox is the record.

NO FILE UPLOADS. An unauthenticated upload endpoint is a materially
different risk from an unauthenticated text endpoint, and is not worth it
for a contact form.

DOWNLOADS BEHIND A FORM (1.1, WASP 10.37)

The job Gravity Forms is often installed for: a visitor leaves their name
and email, and gets a brochure in return. Add one field to the form:

  <input type="hidden" name="download" value="brochure.pdf">

The handler emails you the lead (subject "Download: brochure.pdf"), then
sends the visitor to a link that serves the file and stops working after an
hour (WASP_DOWNLOAD_TTL, seconds). A message is optional on such a form.

  - The files live in wp-content/wasp-downloads/, put there with
    `wp-downloads.sh add`. Its .htaccess refuses every direct request, so
    the file has no public address to find, guess or pass around. The
    handler refuses to hand anything out if that .htaccess is missing.
  - The link is signed (HMAC-SHA256 with the site's auth salt) over the file
    name and the expiry, so neither can be changed.
  - Only a plain file name, of a document, archive, media or image type, that
    is a regular file in that folder. No paths, no symlinks, no .php.
  - The visitor's address is never mailed: the link is given on screen. A
    handler that sends mail to an address taken from the form is the open
    relay the rule above exists to prevent.
  - Rate limit: 10 downloads an hour per address, apart from the five-minute
    enquiry limit, so someone taking two files is not turned away.
  - define('WASP_DOWNLOAD_NOTIFY', false) stops the lead email; the file is
    still served.

Every form can also say where to come back to, on this site only:

  <input type="hidden" name="return" value="/thank-you/">

A path on this site; anything else (another host, //host, a full URL) is
ignored and the home page used.
```

## Username privacy

*`payload/mu-plugins/06-wasp-username-privacy.php`*

```text
WHY THIS MATTERS MORE HERE THAN ON A TYPICAL SITE

WordPress leaks usernames through five separate routes, and on most sites
that is treated as low severity: knowing a username still leaves the
password.

On a VM running WASP it is worse than that, because the login guard locks
accounts BY USERNAME. An attacker who learns a real administrator's login
name can lock that administrator out repeatedly — five wrong passwords every
twenty minutes, escalating to a twenty-four hour lockout — without ever
coming close to guessing the password.

That turns a protective control into a denial-of-service against the client,
and the client cannot tell the difference from the outside. Closing the
enumeration routes is what stops brute-force protection being weaponised.

THE FIVE ROUTES

  1. REST:    /wp-json/wp/v2/users  returns every author's slug and name to
              an unauthenticated caller.
  2. Author:  /?author=1  redirects to /author/<username>/, which is the
              login name unless the slug was changed by hand.
  3. Errors:  the login form distinguishes "unknown username" from
              "incorrect password", which confirms a guess in one request.
  4. Sitemap: /wp-sitemap-users-1.xml lists every author archive URL, and
              WordPress pings search engines with it on publish.
  5. oEmbed:  /wp-json/oembed/1.0/embed returns author_url UNAUTHENTICATED.

All five are closed below. None of this is obscurity for its own sake —
each one converts a single request into a confirmed username.

ROUTES 4 AND 5 WERE MISSED, AND THIS IS WHAT THAT COST

Version 1.0 of this file closed routes 1-3 and asserted, in a comment, that
oEmbed "exposes the display name rather than the login name". That was
wrong. oEmbed returns author_url, which is built from user_nicename, and
user_nicename DEFAULTS TO user_login. It was never tested.

Route 4 was not considered at all. WordPress has generated a users sitemap
by default since 5.5, and it is submitted to search engines automatically.

On a live client site this published the administrator login name in a
crawlable, indexed file for the lifetime of the install. A credential
attack against that exact account followed, and the username was initially
assumed to have come from a prior compromise of the client's old host — it
had not. This file published it.

The lesson is in the shape of the failure, not the detail: routes 1-3 are
the ones security guidance names, closing them made the control read as
present, and enumeration kept working through the two nobody checked.

ROUTE 6 DOES NOT EXIST, BECAUSE user_nicename IS THE REAL FIX

Every public surface — author archives, the sitemap, oEmbed, theme bylines,
feeds, comment links — prints user_nicename, not user_login. Blocking each
surface one at a time is a losing game against a plugin or theme that adds
a sixth. Decoupling nicename from login closes all of them at once and
keeps closing them.

So section 4 below is the control. Sections 5 and 6 are defence in depth
for accounts this plugin did not create — an imported database, a user made
before this file was installed, a slug reset by hand.

WHAT IS DELIBERATELY LEFT ALONE

The users endpoint is restricted, not removed. An authenticated user with
`list_users` still gets it, because the block editor and several legitimate
tools need it — breaking wp-admin to hide a username would be a poor trade.

Author archives still resolve. They are a published URL that themes link
to, and 404ing them breaks navigation on sites that use them. With section
4 in force the slug in that URL is not the login name, so the archive
working costs nothing.
```

## Links: spam, broken, and where they lead

*`payload/bin/wp-links.sh`*

```text
WHY

A real import carried casino links into three live pages and a casino advert
into a page title. Every file and signature scan passed: it is content, not
code. And a link-checking service could not reach the site at all, because
the site rightly refuses requests that carry no browser identity -- so the
check ran from a workstation, by hand. Both are now one command on the VM.

SPAM reads the database directly from inside the wordpress container
(wasp-content-scan.php, stdin; read-only; no WordPress or plugin code runs).

BROKEN crawls through the reverse proxy, as visitors do: the VM resolves its
own domain to the proxy (split-horizon DNS) and connects on 443, which its
firewall already allows. Only this site's pages are fetched. Links to OTHER
sites are listed, not fetched: this VM's outbound traffic is limited by
design, so it cannot tell a dead external link from a blocked one -- the
command for checking them from a workstation is printed instead.
One page a second by default, and never the login, admin or API paths: the
proxy's own crawler detection should not ban this VM for checking its site.

DESTINATIONS (10.34). Thousands of school sites link somewhere they never meant
to: a church, a club or a supplier let its domain lapse, and whoever bought it
serves gambling or pornography at the old address. Nothing on the site
changed, so no scan of the site sees it; the spam check judges a link by the
domain's name, and "stmarys-church" is a fine name. This asks where each
linked domain leads NOW, three ways:
  - Cloudflare's family resolver (1.1.1.3) blocks adult and malware domains;
    1.1.1.2 blocks malware only, which tells the two apart. Plain DNS on
    port 53, which this VM may already send anywhere: nothing is opened.
    Only trusted when its own test name (nudity.testcategory.com) comes back
    blocked: a firewall that answers DNS itself would make every domain look
    clean, so then the filter is reported as unavailable, never as clean.
  - The public resolver says when a domain no longer resolves (lapsed, on
    hold, deleted: whoever gets it next gets the link), trusted only when it
    resolves a name that certainly exists. It also gives each domain's
    nameservers (10.35): a parking or domain-sale service's, or a
    registrar's "expired" service, means nobody's site is there. This is
    what sees a domain a registrar sold before deleting it -- GoDaddy
    auctions lapsed domains that way, and the registration date never
    changes -- wherever the domain's DNS was hosted.
  - The WASP Hive, if this VM reports to one with LINKCHECK=1, asks the
    registry when each domain was last registered, opens its page and reads
    what it is, and keeps what it first saw: a domain registered again after
    the page linked to it has a new owner. The VM sends its list once a day
    and gets the verdicts back with the next report. The page check is what
    sees gambling: Cloudflare's filter does not class it.
A finding names the page, the words linked and the fix; the fix removes the
link wherever it is stored and keeps the words around it.
```

## Updates

*`payload/bin/update.sh`*

```text
INTEGRATION NOTES (read before dropping this in):
 - Rootful only. No ROOTLESS_MODE, no PRUN dispatch wrapper — every call is
   a plain `podman ...`. If your install script still writes ROOTLESS_MODE
   into /etc/wp-install/vars.sh that's harmless; it's just never read here.
 - Assumes container names wordpress / mariadb / crowdsec, and the
   network-segmented layout from the v7-6/v7-6c line: wp-front (public,
   WordPress's egress + published port) and wp-db (--internal,
   WordPress+MariaDB only). MariaDB is addressed purely by DNS name
   ("mariadb", via aardvark-dns + an explicit --network-alias on wp-db)
   rather than a fixed IP baked into WordPress — v7-11 removed the old
   --add-host "mariadb:10.89.20.2" entries that used to shadow this (see
   that patch note for why a static entry was actively wrong, not just
   redundant, and why removing it doesn't touch wp-db's own isolation).
   If your main script still uses a single flat wp-net, wp-front/wp-db
   is the only naming assumption left to adjust to match.
 - Reads /etc/wp-install/vars.sh for USE_DIGEST_PINNING and GEOIP_ENABLED
   (same file your installer already writes) and reads/writes a new
   /etc/wp-install/pinned.env for per-component pinned tag+digest — see
   the PINNED STATE note below. Pair this file with the companion
   installer-side snippet (digest-pinning + Skopeo block) so pinned.env
   exists from first boot; if it doesn't exist yet, this script bootstraps
   it from whatever's currently running the first time it's invoked.
 - Container-recreation commands (the actual `podman run ...` blocks in
   do_wp_update/do_db_update/do_cs_update) mirror the flags your install
   script should already be using to create these containers the first
   time (caps, mounts, env-file, etc.). If your install script customizes
   any of that, mirror the same customization here or the recreated
   container will drift from the original.
 - `update.sh wp` validates a freshly pulled WordPress image on a
   throwaway "wordpress-candidate" container bound to 127.0.0.1:18080
   (WP_CANDIDATE_PORT, defined below) — using the same wp-health-check.sh
   depth as every other health-check site in this script — before it
   ever touches the production container on :80. Production is only
   renamed and stopped once that candidate passes. Needs 127.0.0.1:18080
   free on the VM; change WP_CANDIDATE_PORT if that's already in use for
   something else.

WHAT CHANGED FROM THE PRE-SKOPEO VERSION OF THIS SCRIPT:
 - `digest-check` (and therefore a bare `update.sh`/`update.sh check`)
   used to `podman pull` WordPress, MariaDB, AND CrowdSec on every single
   invocation just to see whether the registry had republished anything
   under the same tag — 500 MB-1 GB+ downloaded to answer "did anything
   change?", every time, even when the answer was no. Skopeo's
   `inspect docker://ref` asks the registry's manifest endpoint directly
   (a few KB, no layer data) and reports the digest currently published
   for a tag without pulling anything. Every digest check below tries
   Skopeo first; a `podman pull` only happens once a digest is actually
   going to be used — because it's new, or because Skopeo itself failed,
   in which case this falls back to pulling by tag and asking Podman what
   it resolved (the old method — still correct, just back to the old
   bandwidth cost for that one check).
 - The old version derived "what tag/digest is currently pinned" by
   sed-parsing it back out of the running container's own
   `{{.Config.Image}}` string, which only worked because a pinned
   reference still had a visible tag in it (`repo:tag@sha256:digest`) —
   itself dependent on a runtime test of whether this Podman accepted a
   combined tag+digest reference at all. Every pull below is now a plain
   `repo@sha256:digest` (no tag, no ambiguity, no version-dependent
   combined-reference test needed), and the tag is tracked explicitly in
   /etc/wp-install/pinned.env instead of being re-derived from a string
   that may no longer contain it.
 - A bare `update.sh` / `update.sh check` / `update.sh status` is now
   READ-ONLY: it reports what's running, what's pinned, and whether the
   registry has anything newer (Skopeo only — no pulls, no prompts).
   `update.sh all` is the explicit "update everything" command (unchanged
   otherwise — each component still asks before touching anything).
   `update.sh digest-check` still exists as a shortcut for "refresh
   wp/db/crowdsec if the registry has anything newer, skip the OS package
   prompt" — it now shares the same Skopeo-first check the wp/db/crowdsec
   update paths use directly, instead of a separate implementation that
   used to re-pull everything just to compare.
```

## Do the fail-closed controls close?

*`test/test-fail-closed.sh`*

```text
WHY THIS EXISTS

Every other check in this suite is a POSITIVE test: it proves a control is
present and correctly formed. None of them proves the control does anything
when the thing it guards actually fails.

That distinction is not academic here. This release series is a catalogue of
controls that were present, well-formed, and inert:

  * the CrowdSec chain — mu-plugin logging, parser matching, scenario valid,
    bouncer pulling — while the acquisition read the wrong filename, so not
    one login failure ever reached it
  * TRIVY_CHECKSUMS_SHA256 declared with a comment claiming it anchored the
    download, and referenced by nothing
  * the nftables ruleset failing to load while the install reported success
  * the SMTP allow rule sitting after the catch-all drop, so it was never
    reached and mail silently stopped

In each case the positive test passed. The control was there. It did nothing.

THE FIRST ONE IN THAT LIST HAS NOW BEEN PROVEN TO WORK

2026-10-25, client-a.example, against a real attacker rather than a
fixture. A credential attempt arrived from 198.51.100.23 as POST //xmlrpc.php
(the doubled slash is a deliberate attempt to slip past path-based blocks):

  14:39:09 UTC  02-wpvm-login-guard logs the failure and sends the alert
  14:39:25 UTC  the bouncer at the edge denies that address with 'ban'

Sixteen seconds, unattended, on a Sunday. Every link in the chain that was
once inert — mu-plugin logging, acquisition reading the right file, parser
matching, scenario firing, LAPI decision, bouncer pulling — carried the
event, and each link is observable in the record: the alert mail carries the
detection timestamp and the nginx log carries the enforcement one, so the
gap between them is measurable rather than asserted.

That is recorded here, in the file that holds up this chain as the canonical
failure, because a document that only accumulates defects teaches the wrong
lesson. The chain is no longer a cautionary tale. It is a control with a
live result and a measured latency.

The alert itself earned its keep too. It carries a line reading "if this
address is your reverse proxy rather than a real client, forwarding is
misconfigured and this lockout is affecting EVERY visitor" — self-diagnosing
output that tells the operator which of two very different situations they
are in, before they start investigating. In this case the address was a real
client and the note correctly did not apply.

The compliance-testing literature names this exactly: positive tests
"indicate whether system controls are designed effectively, but are unable to
ensure that an implemented control is actually effective at protecting an
asset". The fix is a negative control per scenario — feed the failure, assert
the system refuses.
```

## Reading .wpress archives

*`payload/lib/wasp-wpress-reader.php`*

```text
SOURCES, BECAUSE THIS IS NOT FROM THE PLUGIN'S CURRENT CODE

wordpress.org was unreachable when this was written. The old header layout
comes from the plugin's own 4.5 source. The 7.x layout, the end block, the
chunking and the encryption come from two independent open implementations
that agree (turbopress-de/wpress, tonystechofficial/wpress-restore), plus
ServMask's published description of the CRC32 change. None of it has been run
against a real 7.x export. A format surprise fails closed here, as a refusal.

bzip2 is refused: the wp-cli image has no bz2 extension.

A CRC IS NOT A SECURITY CONTROL

Anyone who can edit an archive can recompute it. It catches a truncated upload
and a damaged transfer, which is what it is for. The hostile-input checks below
are what stand against a crafted archive, and they do not rely on it.

WHY scan WALKS THE WHOLE ARCHIVE BEFORE extract WRITES A BYTE

A hostile member at the end of the archive has to refuse the import before the
first member exists on disk. So every extract is a full walk, then a write.
```

## Two-factor enforcement

*`payload/mu-plugins/03-wpvm-mfa-enforce.php`*

```text
WHY THIS EXISTS AS A SEPARATE PIECE

The Two Factor plugin (maintained by the WordPress core contributors) provides
the actual TOTP / backup-code / WebAuthn machinery, but deliberately has NO
enforcement: every user opts in from their own profile. For an MSP that is the
wrong default — an administrator who never visits their profile page has no
second factor, which is exactly the account that most needs one. This adds the
enforcement WITHOUT modifying the plugin, so the plugin can update freely.

THE THING THIS MUST NOT DO IS STRAND ANYONE

Enforcement that has no escape hatch is how a lost phone becomes a rebuild.
So this is built around recovery, not just around blocking. Past the grace
window an unenrolled administrator hits a wall from the network, on purpose
(see "The wall" below), and the escape hatch is the console:

  1. A GRACE WINDOW. A newly-created or newly-promoted admin is not blocked
     immediately; they are steered to set up 2FA and given a configurable
     number of days to do it. Blocking someone before they have had any
     chance to enrol is the fastest way to manufacture a lockout.

  2. BACKUP CODES ARE PART OF "ENROLLED". The Two Factor plugin's backup-code
     provider counts. An admin with TOTP + printed backup codes can always get
     back in from any device, which is the property that makes enforcement
     safe to turn on.

  3. A CONSOLE RECOVERY PATH. If every factor is lost, 2FA for a single user
     can be reset from the VM console with wp-cli — documented in
     SUPPORT-RUNBOOK.md — because the console is the one entry point WASP
     keeps working when everything else is locked. That is a deliberate,
     audited override, not a bypass reachable from the network.

HOW IT COMPOSES WITH THE REST OF THE LOGIN PATH

WASP already has three things on this path: the custom login slug
(00-wpvm-login-slug), the SMTP transport (01), and the brute-force login guard
(02). This is 03 and is ordered AFTER them on purpose:

  - The slug rewrite decides WHERE the login form lives; 2FA happens after the
    form is reached, so they do not interact.
  - The login guard runs on the `authenticate` filter and the wp_login_failed
    action, gating the FIRST factor (password). Two Factor runs its second
    factor AFTER a successful password on the `wp_login`/interim-login flow.
    They are sequential stages of the same login, not competitors for the same
    hook, so both apply cleanly: guard throttles password guessing, 2FA blocks
    a guessed-or-phished password from being enough.
  - The IP restriction is enforced at Apache, before PHP runs at all, so it is
    strictly outside this — a request that reaches here has already passed it.

The one real interaction risk is REST and XML-RPC: a second factor on the
interactive login does nothing if an attacker can authenticate via an API that
bypasses it. WASP already disables XML-RPC. This additionally blocks
application-password and basic REST authentication for administrators unless
they have 2FA enrolled, so the enforcement cannot be walked around the side.
```
