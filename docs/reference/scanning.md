# Scanning: malware, links, integrity, vulnerabilities

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Malware & Integrity Scanning

`wp-malware-scan.sh` covers the layer container scanning cannot reach: the site's own files and database.

```sh
wp-malware-scan.sh              # full scan
wp-malware-scan.sh quick        # structural + core + DB (the daily cron job)
wp-malware-scan.sh structural   # PHP in uploads, permissions, stray files
wp-malware-scan.sh core         # core files vs the pinned image
wp-malware-scan.sh yara         # signature scan
wp-malware-scan.sh db           # database content analysis
wp-malware-scan.sh status       # last scan result
wp-malware-scan.sh quarantine <file>
wp-malware-scan.sh accept <file> "why it is legitimate"   # a file you have reviewed
wp-malware-scan.sh accepted     # every accepted file: unchanged, CHANGED or gone
wp-malware-scan.sh revoke <file>
```

**Layers, ordered by signal-to-noise rather than by how impressive they sound:**

| Layer | What it catches | Noise |
|---|---|---|
| **Structural** | `.php` in `wp-content/uploads`, PHP hidden in `.jpg`, world-writable files, stray PHP | Near zero — nothing legitimate does these, apart from WordPress's directory-index guards, which are recognised by content |
| **Core integrity** | Any modified or missing WordPress core file | Zero — compared against `/usr/src/wordpress` in the **pinned** image |
| **YARA** | Webshells, obfuscation, request-data execution | Low; tiered critical/high/suspicious |
| **Database** | Code in autoloaded options, rogue admins, injected post content | Low, and unique — file-only scanners miss all of it |
| **ClamAV** | Broad signatures, uploaded binaries | Optional, not installed by default |

**Directory-index guards are the one legitimate PHP in uploads.** Plugins write `uploads/<dir>/index.php` holding nothing but `<?php // Silence is golden.` so the web server cannot list the directory. The structural check recognises one by *content* — at most 256 bytes, and nothing in it but the opening tag and that comment — and counts it instead of reporting it. The name buys nothing: an `index.php` with anything more in it is CRITICAL like any other PHP in uploads.

**A plugin's cached list is the other (10.73).** Some plugins store data as a PHP file that only returns an array. PHP's own tokenizer reads the file without running it. If there is nothing in it but plain strings and numbers in one `return array(...)`, it is an `[info]` line. A variable, a function name, an include, a joined string, anything that would call something, or a long unbroken string, and it stays CRITICAL. It also stays CRITICAL when the WordPress container is not there to ask. `remediate` uses the same test.

**Pointed at a tree with no `wp-content`, it says so.** Every structural check is relative to `<path>/wp-content`, so pointed one directory too high they would all pass having looked at nothing. `--path` must be the WordPress root; `wp-import.sh scan` finds that root itself.

**Core integrity is the strongest check here**, and it's a side effect of digest pinning: the pinned image contains pristine WordPress core, is read-only, and was already Trivy-scanned. Most scanners have to fetch a checksum list over the network and trust it.

**On ClamAV:** asked for at install (default no), and the reason it's optional is *not primarily memory*.

ClamAV is a general-purpose, signature-driven file scanner built largely for email attachments. Its coverage of modern obfuscated PHP webshells is weak next to the YARA rules here, which were written for exactly that. It also false-positives on some minified JavaScript — and a WordPress tree is full of minified plugin assets, so that's triage noise, which is how a scanner stops being read. Its signatures need refreshing to stay meaningful, and a stale AV database is worse than none because it *looks* like coverage.

Where it genuinely earns its place: sites that accept **file uploads from visitors**, where someone may post a real malware binary rather than a PHP shell; **non-PHP payloads** such as dropped ELF binaries, which the YARA rules here don't target; and **compliance regimes that simply require an AV product**.

Memory is a secondary consideration rather than the main one, but it is real: the signature database alone is close to a gigabyte resident, which is a poor trade on a 4 GB VM already running WordPress, MariaDB and CrowdSec.

Answer yes and it's installed with signatures fetched and a weekly scan (Sunday 04:15). Answer no and the structural, core-integrity, YARA and database layers still run daily. Add it later with `apk add clamav clamav-libunrar && freshclam`.

**On Linux Malware Detect (maldet/LMD):** deliberately not included. It installs by piping an unsigned shell script from a third-party host — the same supply-chain pattern this project refuses for the Trivy installer — and its signatures overlap ClamAV heavily. Real trust cost, marginal added coverage.

**It reports; it does not delete.** Auto-removal breaks working sites on a false positive, and on a real compromise it destroys the evidence of how they got in — which is the part that stops it recurring. `quarantine` moves a file aside reversibly and records its original path.

### A file you have reviewed

Some legitimate files match a rule: a plugin's own PHP cache in uploads, a licence loader shipped encoded, a vendor's updater that downloads and writes. Reported on every scan, the daily mail named them until nobody read it. `accept` records the file's **sha256**, who accepted it, when and why (both required). While the content is unchanged the scan prints it as `[ACCEPTED]` with that note and does not count it: no CRITICAL mail, no non-zero exit. **One changed byte and it is reported again at its real severity,** with a line saying it was accepted once and has changed since. That is the case an attacker who appends to a trusted file creates.

- Accepting is by path **and** content: the same bytes under another name are not accepted, and a scan of another tree (`--path`, an import) ignores the list.
- Only the site's own files can be accepted, resolved through `..` and links.
- A file the last scan called CRITICAL also needs `--critical`. Compare it with a copy from its vendor first.
- `accepted` lists each one as unchanged, CHANGED (exit 1) or gone. Accepting a file again after a legitimate update replaces its entry; `revoke` removes it.
- The list is `/var/lib/wp-malware-scan/accepted.tsv`, root-only. Accepted files appear in `last-scan.tsv` and the JSON as `ACCEPTED`, with a count, and in the weekly report.

Menu: Security, 38 and 39.

### What the first real infection taught the structural layer

The first compromised site imported with WASP carried a hex-obfuscated SEO-spam injector as `mu-plugins/<name>.php.bak` — found and disarmed by renaming by a previous cleaner, still present — and a planted administrator. The scanner reported nothing about either: its structural checks looked at uploads, and YARA had no literal `eval`, `base64_decode` or `curl_exec` to match because every function name was a `\xNN` escape behind a dispatcher. Three checks now cover that shape, shared through `wasp-threats.sh` so the importer, the daily scan and the clean-up cannot disagree:

| Check | Severity |
|---|---|
| PHP renamed so it does not run | HIGH, by name. Nothing builds or ships these; a cleaner made them out of a file they were afraid of |
| Escape-obfuscated PHP — at least 64 escapes, in runs, making up at least 20% of the file | CRITICAL outside plugins and themes, HIGH inside them |
| A top-level mu-plugin WASP did not install | SUSPECT. It runs on every request; fine if you put it there |
| An account with two or more planted-account signals (live database) | HIGH, by name |

**The obfuscation threshold is measured, not guessed.** Across WordPress core, WooCommerce, Yoast SEO, Elementor, Jetpack, PhpSpreadsheet, TCPDF, phpseclib and wp-cli (about 21,000 PHP files) the densest legitimate file — phpseclib's DES S-box table — is 14%. Only escapes next to another escape count: WordPress core's HTML5 entity table is a quarter isolated `\x00` separators, which is how real code writes a byte, while hiding a name means escaping every letter in a row. A stand-in built like the field-test injector measures 48%. YARA carries the same rule (`wpvm_escape_density`) for the weekly signature scan.

**`wasp-known-good.sh`** (10.66) answers another question: is this the file its author published? It gives every PHP and JavaScript file one status. `verified` files are left out of HIGH and SUSPICIOUS signature results; a CRITICAL match still counts, because a release can itself be poisoned. `added` files that match a signature are raised one level. The broad NSA rules run on everything that is not `verified`, and on nothing WordPress.org gave no answer for. The lists are in `/var/lib/wp-malware-scan/known-good`, out of the WordPress container's reach.

- WordPress.org is told the name and version of each plugin and theme, as WordPress's own update check does.
- Its list sometimes leaves out files that are in its own zip. Before a file is called added, WASP looks in the zip.
- When most of the *published* files are missing or different, the folder is another product with the same name, or was replaced. That is one HIGH line, and the files are held against their first record from then on. What was added does not count towards this (10.67): eleven planted files used to be enough to pass as another product.
- WASP's own must-use plugins and its transfer plugin are compared with the signed release, this VM's sign-in address and two-factor settings filled in. A file with one of those names and other content is HIGH.

**`wasp-threats.sh`** is where those patterns live: read-only, usable on its own against any tree or dump, and the one copy the importer, the scanner and the clean-up all call.

```sh
wasp-threats.sh renamed    /path/to/wp-content     # PHP renamed so it does not run
wasp-threats.sh obfuscated /path/to/wp-content     # percent, escapes, file
wasp-threats.sh foreign-mu /path/to/wp-content/mu-plugins
gzip -dc backup.sql.gz | wasp-threats.sh dump-users wp_   # accounts from a dump, never loaded
```

`suspect-users` takes `id, login, email, registered, capabilities` as tab-separated lines and prints the accounts that look planted, with the signals each shows. Reach for it directly when a backup arrives from somewhere you do not want to import yet, or to check a dump a client sent before you quote the work.

### Automated remediation

```sh
doas wp-malware-scan.sh remediate                # the plan; changes nothing
doas wp-malware-scan.sh remediate --apply        # carry it out (asks you to type REMEDIATE)
doas wp-malware-scan.sh remediate --apply --yes  # unattended
```

One pass over what the checks above find:

- **Files** — PHP in uploads that is not a directory-index guard, renamed PHP, escape-obfuscated PHP outside plugins and themes, handler overrides in uploads, and renamed copies of `wp-config.php` (a database password the web server may serve as plain text) are **quarantined with their paths kept**, under `/var/lib/wp-quarantine/remediate-<time>/`, with a timeline captured first and every move in `manifest.tsv`.
- **Plugins** — `wp-plugins.sh repair-modified`: every wordpress.org plugin whose files differ from what wordpress.org published for that version is moved aside and reinstalled clean. If no clean copy can be fetched, the original goes back and the failure is reported; a broken site is not a cleaner one.
- **Accounts** — `wp-plugins.sh lock-user`: no role, unknown password, sessions ended, unreachable e-mail. Undo with `wp-plugins.sh unlock-user <id> <role> <email>`. Only administrators and role-stripped accounts are locked automatically, and never more than five at once.

It does not touch themes or commercial plugins (no published copy to restore from), options in the database (`db` reports code in an option; deleting one blind breaks sites), or anything outside the WordPress tree — those are listed "for a human". And it removes what was found, not how it got in: `wp-forensics.sh entry-class` is the next step, or the site is reinfected within days.

On a live site it stays a decision — a false positive here moves a working file — so nothing changes without `--apply`, and the daily scan only reports. `wp-import.sh apply` runs it with `--apply --yes`.

**How much it finds is measured** (`test/malware-rates.sh`): of malware found on real WordPress sites between 2023 and 2026, and never used to write a rule, 53 of 76 files, 70%; of other webshells never read, 135 of 184, 73%. Of 20,947 files of published WordPress code it called none CRITICAL. So the signature scan alone misses about three in ten: the structural, core and database layers are there because of that. Figures and method: [`docs/MEASUREMENTS.md`](../MEASUREMENTS.md).

Nothing here detects a backdoor written specifically for your site. Clean output is evidence, not proof.

---

## Spam links and broken links

```sh
wp-links.sh spam                 # injected links, spam titles and pages, per page and widget
wp-links.sh spam --all-domains   # ...and every other site this one links to
wp-links.sh broken               # crawl the site; missing pages, images, files, certificate problems
wp-links.sh clean                # what could be cleaned, with the IDs to name (changes nothing)
wp-links.sh clean --links casino-site.example,slots-site.example --trash 214 --revisions --indexnow
                                 # a preview of exactly that; then the same with --apply
wp-links.sh clean --widgets w1spam1 --title 120="Our services"   # Elementor widgets by ID; a title
```

**Spam is content, not code.** One real import brought over:
- casino links in three live pages;
- a casino advert appended to a page title;
- spam articles in three languages, which Rank Math's IndexNow had announced to search engines.

Every file and signature check passed, because nothing in it is code. It was pasted into the editor through a valid session. Finding it took six hand-written SQL queries. `wp-links.sh spam` does the same in one pass, from inside the WordPress container:

- **What it reads.** The database directly, read-only, with the container's own credentials. It never loads WordPress, so no plugin code runs and a compromised plugin cannot hide its own content.
- **Where it looks**, whichever builder or theme made the site (10.19):
  - every post, page, draft and template, in its content as stored: classic HTML, the block editor and block plugins (links inside block settings too), and shortcode builders such as Divi, WPBakery and Avada (links inside module settings, URL-encoded or not);
  - Elementor's page data, widget by widget;
  - every other builder's page data, kept as post meta: Beaver Builder, Bricks, Oxygen, Breakdance, SiteOrigin, Thrive, Brizy, Themify and Cornerstone (serialized, JSON or base64), plus SEO titles and descriptions;
  - site-editor templates and template parts (headers, footers), patterns and theme-builder layouts, each named as such;
  - theme settings (Customizer, Divi, Avada, Astra, GeneratePress …) and any other setting holding a spam link, with where it is edited;
  - menu items, sidebar widgets, and Rank Math's IndexNow log.
- **What counts as spam.** Gambling, pharmacy, adult and payday-loan words in link targets, link text, titles and URL slugs, in several languages. The list is deliberately narrow: "slot" counts in a domain but not in text, because an ordinary business site may say "slotted posts".
- **Reported beside the spam:**
  - links pasted from a Google Sheet (`data-sheets-root`), the usual trail of paid link placement;
  - links hidden with CSS;
  - revisions that still hold spam.
- **What each finding names.** The page, its ID and status, the account that last saved it, and where the link sits (the **Elementor widget ID**, the builder's layout, the theme setting). It ends with the `clean --links` command naming the spam domains, what to do in order, and an inventory of every outside domain the site links to.

It also runs weekly from cron and emails you only when it finds something. Since 10.18 a spam link is also emailed **as it is saved**, naming the page and the widget; since 10.19 whichever builder, theme setting or widget it is saved into (`content_spam` in [Security alerts](alerts-and-monitoring.md#security-alerts)).

### Cleaning up content spam

`wp-links.sh clean` removes what `spam` found. It goes through WordPress and Elementor's own save, which rebuilds the page's HTML copy and its CSS; a database edit would leave both still holding the spam.

- **Nothing is removed by pattern alone.** A widget, title, post or domain changes only when you **name** it and the scanner's own test also finds spam in it. A mistyped ID, a real widget named by mistake, or a domain that is not spam is refused and left alone.
- **What it can do:**
  - `--links <domains>` (10.19): remove every link to those spam domains, **whichever builder or theme stores it**. That covers the content (classic, block editor and block plugins, Divi/WPBakery/Avada shortcodes, URL-encoded or not), every builder's page data in post meta (Beaver Builder, Bricks, Oxygen, Breakdance …), Elementor widgets, theme and Customizer settings and sidebar widgets. A menu item pointing there is deleted.
    - The smallest unit around a link goes with it, **only when** nothing but spam is left once the link is out: a pasted spreadsheet cell, a paragraph, a block, a shortcode module, an Elementor widget. A real paragraph with a spam link slipped into it keeps its words.
    - A domain is accepted only when it reads as spam by the scanner's own test, or `wp-links.sh destinations` flagged it (10.34), and is not the site itself.
    - For a flagged domain whose name is not spam (the church domain bought by a casino), the link goes and **its words stay** as plain text: "St Mary's Church" was written by the site. A spam domain's link takes its spam text with it.
    - Content and builder data are written directly, so no content filter rewrites the rest of the page. Then the caches are cleared: Elementor, Beaver Builder and Divi, plus WP Rocket, W3 Total Cache, WP Super Cache and LiteSpeed when present;
  - remove Elementor widgets by ID;
  - set a page title (`--title <id>="<real title>"`), refused if the old title holds no spam or the new one does;
  - move spam articles to the Trash, where WordPress keeps them 30 days; their addresses answer 404 at once;
  - delete the saved revisions that still hold spam, judged one by one, leaving clean revisions alone;
  - drop the spam entries from Rank Math's IndexNow log, keeping the rest.
- **Preview first.** Without `--apply` it says exactly what it would change and changes nothing.
- **Before `--apply` changes anything**, it saves the evidence to `/var/lib/wasp/evidence/content-spam-<time>/`: the scan, the plan and the IndexNow log. It then takes a database backup (`wp-db-backup.sh`) and stops if that fails. Afterwards it scans again and says what, if anything, is left.

**After cleaning, tell the search engines.** The spam articles' addresses now answer 404.
- In Rank Math → Instant Indexing, submit those addresses: Bing and Yandex re-crawl them, see the 404 and drop them.
- In Google Search Console, check Security & Manual Actions, request removal of the addresses, and resubmit the sitemap.
- In Bing Webmaster Tools, do the same.

The full sequence, from first alert to all-clear, is in `INCIDENT-PLAYBOOK.md` (Content spam).

### Where your links lead

```sh
wp-links.sh destinations              # where each linked site leads now; exit 1 when one must go
wp-links.sh destinations --json       # the same, for a script
wp-links.sh destinations --export     # the list, to check from a workstation with WASP-Hive's linkcheck.py
wp-links.sh destinations --flag <domain>     # one you found yourself, so clean --links takes it
wp-links.sh destinations --unflag <domain>
```

**The problem.** A school's page links to the church down the road. Years
later the church lets its domain lapse, and someone buys it for a casino or an
adult site. The link still says "St Mary's Church". Nothing on the school's
site changed, so no scan of the site sees it, and the spam check judges a link
by the domain's name: "stmarys-church" is a fine name. Such links were found on
[more than 5,000 school websites](https://www.tes.com/magazine/news/general/malicious-links-discovered-thousands-school-websites)
in 2026. Councils, clinics and charities have the same trouble: [Who it helps](../WHO-IT-HELPS.md).

<!-- diagram:links -->
<img src="../../docs/diagrams/links.svg" alt="A link that changed hands. A school&#x27;s page links to the church down the road. The church lets the name lapse, and somebody buys it for the links. The link still says St Mary&#x27;s Church. It opens a casino. Nothing on the school&#x27;s site changed, so a scan of it finds nothing. So WASP asks where each link leads now, every day. You hear which page and why. The link goes, the words stay." width="100%">

<details><summary>The same in words</summary>

1. A school's page links to the church down the road.
2. The church lets the name lapse, and somebody buys it for the links.
3. The link still says St Mary's Church. It opens a casino.
4. Nothing on the school's site changed, so a scan of it finds nothing.
5. So WASP asks where each link leads now, every day.
6. You hear which page and why. The link goes, the words stay.

</details>
<!-- /diagram -->

**What it checks, for every other site the content links to:**

- **Cloudflare's family filter.** `1.1.1.3` refuses to resolve adult and malware
  domains, and `1.1.1.2` refuses malware only, which tells the two apart. It is
  plain DNS on port 53, which a WASP VM may already send: nothing is opened.
  A firewall that answers DNS itself would make every domain look clean, so the
  filter is only believed when it blocks its own test name
  (`nudity.testcategory.com`). When it does not, the check says "family filter
  not usable" and calls nothing clean.
- **Whether the domain still resolves.** A domain that has lapsed, been put
  on hold or been deleted passes to whoever gets it next, with your link. This
  is only believed when the public resolver (`1.1.1.1`) can find a name that
  certainly exists.
- **Who runs its DNS (10.35).** The nameservers of a parking or domain-sale
  service (GoDaddy's NameFind and Afternic, Sedo, Bodis, ParkingCrew, Dan and
  others), or a registrar's "expired domain" service, mean nobody's site is
  there any more. Add services with `WASP_PARKING_NS_EXTRA`.
- **The registry and the page itself, from a WASP Hive** with `LINKCHECK=1`
  (`docs/HIVE.md`). The VM sends its list once a day; the Hive asks the
  registry when each domain was last registered, opens its page and reads what
  it is (gambling, adult, an online pharmacy, a parked "for sale" page), and
  keeps what it first saw. Its verdicts come back with the next report.
  - **A domain registered again after the page linked to it has a new owner.**
    The date the link was known to be there is the oldest last-edit of a page
    carrying it.
  - **A domain the owner did not renew**: the registry's hold, redemption or
    pending-delete status, or an expiry date passed in the registrar's own
    record. This is the moment to remove the link, before anyone buys it.
  - **A domain sold without being registered again.** GoDaddy and other
    registrars auction lapsed domains before they are deleted, and the buyer
    keeps the old registration date. What changes is the registrar or the
    nameservers, which the Hive compares with what it first saw, and often the
    page (GoDaddy's expired and for-sale pages are recognised).
  - **This is what sees gambling.** Cloudflare's family filter does not class
    gambling sites.
  - **A domain that now leads somewhere else** than when it was first checked
    is shown to look at, and does not count as a finding.

Without a Hive: `wp-links.sh destinations --export > links.json`, then on a
workstation WASP-Hive's `python3 linkcheck.py links.json` runs the same registry and
page checks (Python's standard library only).

**Where it looks.** Everything `spam` reads: content, every builder's page data
and link settings (buttons, menus, Beaver Builder, Bricks and the rest), menus
and sidebar widgets.

**Each finding names** the page and its ID, the words that are linked, since
when the page has carried it, why it is flagged, what the page there is now,
and the fix:

```
  ✗  stmarys-church.example
     linked as “St Mary's Church” on page "Our community" (ID 10) (on the page since 2017-09-20 or earlier)
     https://www.stmarys-church.example/visit
     why: the page looks like gambling: the page title or description says “Online Casino”
     why: registered again on 2026-10-01, after the page linked to it: a new owner
     fix: doas wp-links.sh clean --links stmarys-church.example   (preview; then add --apply)
```

`clean --links` takes a domain this check flagged although its name is not
spam. The link is removed wherever it is stored; the sentence around it and
the words of the link stay.

**Daily**, from cron, with `--notify`: an email when something must go
(`link_destinations` in [Security alerts](alerts-and-monitoring.md#security-alerts)), at most weekly
for the same list and at once when a new domain appears, and a
`links.destination` event for a SIEM for each newly flagged domain.

**Open a flagged address only on a machine you would not mind being shown
it.** The check reads pages for you so that you do not have to.

**It does not matter where any DNS is hosted.** The school's own domain, and
every linked domain, can be at GoDaddy, Cloudflare or anywhere: `1.1.1.3` and
`1.1.1.1` are only used to *look names up*, and the registry records are the
same whichever registrar holds a domain.

**Not covered.** Images and scripts loaded from other sites (`<img src>`), and
links inside PDFs and other uploaded files. A domain that changed hands
within the same registrar, kept its nameservers and still looks like an
ordinary site is shown only if it now leads somewhere else.

**The import scan checks the same things in the dump**, before it is loaded:
- links to spam domains, with escaping undone so a link stored inside Elementor's JSON reads like any other;
- Google Sheets pastes;
- hidden links;
- spam article addresses on the site's own domain;
- since 10.18, from the posts table itself: titles carrying spam and spam articles by address, each with the post ID that `wp-links.sh clean` takes.

The importer, the scanner and the save-time alert share one word list. `test-links.sh` fails if the copies drift apart.

**Broken links.** Online link checkers usually cannot reach a WASP site: it refuses requests that carry no browser identity, which is what most scripted attacks send. `wp-links.sh broken` crawls from the VM itself, through the reverse proxy, as a visitor would:
- **What it reports:** missing or failing pages, images and files, each with the pages that link to it. Certificate problems are reported too, for example a `www.` link the certificate does not cover.
- **Pace:** one page a second by default, and never the login, admin, login-slug or API paths. The proxy's crawler detection should not ban the VM for checking its own site.
- **Links to other sites are listed, not fetched.** The VM may only reach the sites it needs, so from there a dead link and a blocked one look the same. The tool prints a ready-made command for checking them from a workstation that reaches the site over NetBird.

## File integrity: WordPress checksums

`wp-plugins.sh verify` compares core and plugin files against the checksums
WordPress.org publishes. It detects a file that has been **modified since it was
installed** — the signature of a backdoor injected through a vulnerable plugin,
which is how most WordPress compromises actually persist.

```sh
doas wp-plugins.sh verify           # core + all plugins
doas wp-plugins.sh verify --strict  # also flag readme.txt-level changes
```

Runs weekly (Monday 04:30 UTC) and is step nine of the commission check.

**It does not trust wp-cli's exit code, and neither should you.** This is
documented behaviour, not a bug: `wp plugin verify-checksums --all` can report
*"Verified 2 of 3 plugins (1 skipped)"* and still exit 0. The skip happens
because a plugin has no checksum published on WordPress.org — true of every
commercial and every bespoke plugin. A caller trusting the exit code sees
success while a plugin went unchecked.

So this parses the counts and reports three states, because they mean different
things:

| State | Meaning |
|---|---|
| **VERIFIED** | Files match what WordPress.org published |
| **MODIFIED** | They do not — investigate. This is the finding |
| **SKIPPED** | No published checksum exists. Expected for Divi, Elementor Pro, anything bespoke. Not a failure, but those files are outside this control |

It also checks the arithmetic: if `total − verified − skipped` is greater than
zero, something was checked and failed even when no message matched. Wording
changes between wp-cli releases; the numbers do not.

### Verification at install time

A plugin installed by slug is checksum-verified **immediately**, not at the next
weekly run. An install is the one moment something arrives over the network from
outside the VM, and leaving it unchecked until Monday was a real window.

Three outcomes, reported distinctly:

- **Verified** — the files match what WordPress.org published.
- **Mismatch** — they do not. Reported loudly with what to check. The install is
  NOT silently undone: WordPress has already written the files, and removing
  them quietly would leave you wondering why a plugin you installed is absent.
  The decision is yours; the information is not withheld.
- **No published checksums** — expected for commercial and bespoke plugins, and
  said plainly so it is not mistaken for a pass.

`install-file` gets the same treatment, where the answer is almost always the
third one — which is the point. A commercial theme has no WordPress.org
checksums, so the `--sha256` you record at install is its only integrity
evidence, and those files are exactly what your SIEM's FIM should watch.

### Feeding it to Wazuh

Every outcome goes to syslog tagged `wasp-integrity` in key=value form, so a
decoder matches fields rather than prose:

```
wasp_integrity result=FAIL component=core reason=checksum_mismatch
wasp_integrity result=SKIP component=plugins reason=no_published_checksum count=2
wasp_integrity result=PASS component=all core=ok plugins_verified=8 plugins_total=8 plugins_skipped=0
```

`auth.crit` for FAIL, `auth.notice` for SKIP, `auth.info` for PASS. A Wazuh rule
matching `wasp_integrity` and alerting on `result=FAIL` is the whole
integration — no agent-side script needed.

**The SKIP line is the one worth wiring up deliberately.** It names the files
this control cannot cover, which is precisely where a SIEM's own file-integrity
monitoring should be pointed. Checksums handle what WordPress.org publishes;
Wazuh FIM handles the rest.

Since 10.31 the same results are also `integrity.check` events in the security
event log, with these key=value pairs as fields. See below.

## Plugin Vulnerability Scanning

`wp-plugins.sh status` shows what's *out of date*. `wp-plugins.sh vulns` shows what's actually **vulnerable** — matching installed plugins and themes against known-vulnerable version ranges.

| Source | Cost | Default | Notes |
|---|---|---|---|
| **Wordfence Intelligence** | Free (personal + commercial), **free account token required** | **Primary** | Fetched as one **bulk feed**, matched locally |
| **WPVulnerability** | Free, **no token** | **On** (`vuln-source wpvulnerability off` to stop) | One request per component, so the provider sees the VM's address and what it runs. Adds core, PHP and MariaDB |

**A free Wordfence token is required.** The old v2 feed was open with no key and has been retired, so v3 with a token is the only way to read the database now. Generate one under **Integrations** in a free [Wordfence account](https://www.wordfence.com/products/wordfence-intelligence/). The installer asks for it alongside the CrowdSec enrolment key; add it later with `wp-plugins.sh set-key wordfence <token>`.

Without a token, `wp-plugins.sh status` (update availability) still works — you lose vulnerability matching only.

**Both run together.** With a token, every scan matches the installed plugins and themes against the Wordfence feed *and* asks WPVulnerability about each one; WPVulnerability alone covers WordPress core, PHP and MariaDB. A vulnerability reported by both, with the same CVE, is printed once. Either source on its own still makes a complete scan, so a VM without a token is scanned rather than unscanned.

**How WPVulnerability answers are read.** The rules are the ones the provider's own client applies (checked against its source):

- A plugin, theme, PHP or MariaDB entry applies when the installed version is inside its stated bounds — both, or whichever one is given. An entry with **no** bounds does not apply. Earlier builds treated "no bounds" as "every version" and reported entries the provider itself would not.
- Core's endpoint is per version, so everything it returns applies.
- **No record** (a 404 or an error flag) is normal for commercial and bespoke plugins: reported as not checked by that source, not as a failure.
- **No answer, and no earlier one,** makes the scan **INCOMPLETE**, which is never shown as clean. A rate limit (429), a timeout or a 5xx is retried twice — after `Retry-After` when the server sends one, otherwise after 5 and then 15 seconds, capped at 60 — before it counts. Only a 429 that survives every try stops the run asking.
- **No answer this run, but an earlier one** (10.28): the component is checked against the cached answer and the scan says how old it is ("checked against WPVulnerability's answer from up to 20h ago"). Up to 72 hours old this is not a gap, and the scan stays complete. Older than that, the answer is still checked, since old bugs are still bugs, and the scan is INCOMPLETE ("has not answered for over 72h"). Before 10.28 a refusal made the component failed even with yesterday's answer on disk, so a busy service turned into an INCOMPLETE mail.
- **Answers expire at different times.** Each is refreshed after 12 to 17 hours, the extra fixed per component by its name, and at most 15 are refreshed in one run (`WPV_REFRESH_MAX`). The rest are used as they are and refreshed on a later run; a component with no answer at all is always asked. Every answer used to be fetched in the same minute and expire in the same minute, so the daily run asked for all of them at once, which is what a rate limit refuses.
- **Exploited in the wild** (10.29). CISA publishes the vulnerabilities it has evidence of attackers using, the Known Exploited Vulnerabilities catalog, as one free file. It is downloaded whole once a day and matched on the VM, so nothing about the VM is sent. A finding whose CVE is on it carries `ACTIVELY EXPLOITED` on its first line, with the date it was listed and whether it is used in ransomware. The scan's summary names those components first, the daily mail's subject leads with them ("ACTIVELY EXPLOITED: 1 -- 0 critical, 3 total…"), its body lists them before everything else whatever their severity, the weekly report counts them in its subject, and the WASP Hive marks them. A list that cannot be downloaded is said, and is not a gap in the scan: it marks findings, it does not find them. Turn it off with `wp-plugins.sh vuln-source kev off`.
- **Does the update on offer fix it?** On the live site each finding says, from the version WordPress would install: "update available now: 3.6.0 fixes this", or "the update available now (3.6.0) does NOT fix this one". The summary names the plugins an update fixes now. That was "update" for every finding, including the ones the newest release still has.

```sh
wp-plugins.sh vulns                          # scan (Wordfence + WPVulnerability)
wp-plugins.sh vuln-sources                   # what's enabled and why
wp-plugins.sh vuln-source wpvulnerability off # stop sending component names
wp-plugins.sh vuln-refresh                   # force a feed refresh
```

**Which feed?** Two exist, and the difference isn't just size:

| Feed | Contains | Trade-off |
|---|---|---|
| `scanner` *(default)* | Minimal detection format — **plus vulnerabilities still under research**, not yet in production | Detects **more**, and **earlier**. ~10 MB. Little detail per record. |
| `production` | Fully analysed: descriptions, CVSS vectors, references, patched versions | Better for deciding what to do and for client-facing evidence. A record only lands once analysis completes, so **on its own it can miss the newest issues**. 100 MB+. |
| `both` | Scanner for coverage, production for detail | No blind spot. Two downloads, more parse time. |

**Production is optional, and the reason is security before resources.** Using it *alone* narrows what you detect: a freshly disclosed plugin flaw is the one most likely to be under active exploitation, and that's exactly the record that hasn't finished analysis yet. Richer detail about issues you already know of is worth less than knowing about the one that landed today. Pick `both` if you want the detail without giving up the early warning — that costs disk and parse time rather than accuracy.

Change it later: `wp-plugins.sh set-key wordfence <token>` and set `WORDFENCE_FEED` in `/etc/wp-install/vuln-sources.conf`.

**A second token for `both` (10.46, optional).** With one token, `both` asks for the scanner feed and then, 60 seconds later, the 100 MB production feed, and the second request is the one Wordfence tends to refuse (429); when the scanner request itself was refused, production is skipped for that run. A second token fetches the production feed instead: no 60-second wait, and it is tried even when the scanner request was refused. If Wordfence rejects the second token outright, production is fetched with the first, 60 seconds later, as before. When you choose `both`, the installer asks which you want — **1) the primary token for both feeds** (the default, enough for most sites) or **2) two separate Wordfence tokens**, and only then asks for the second. On a VM:

```sh
wp-plugins.sh set-key wordfence2 <token>     # stored beside the first, 0600
wp-plugins.sh set-key wordfence2 none        # remove it: both feeds use the first token
wp-plugins.sh vuln-sources                   # shows whether it is in use
```

It is used only when the feed is `both`, and it must differ from the first token. Hold only tokens Wordfence's terms allow you to, and keep each confidential as they require. Wordfence does not say whether its limit counts per token or per account, so a second token from the same account may not avoid the 429; the existing retry and the 12-hour cache still apply either way.

**Wordfence is primary for a privacy reason as much as a cost one.** It's downloaded as a single complete feed and queried on the VM, so **Wordfence never sees your plugin inventory**. WPVulnerability does: it is on by default for its coverage and because it needs no token, and it can be turned off per VM, or per plugin with `WPV_SKIP` in `vuln-sources.conf` — the token authenticates the download, it doesn't report what you run. The **Scanner** feed is used rather than Production: Production carries full analysed records and is well over 100 MB, which is a poor thing to hand `jq` on a 4 GB VM, while Scanner is the minimal detection format *and* includes newly discovered vulnerabilities not yet fully analysed — smaller and earlier. The opt-in sources query per plugin slug, which discloses your exact attack surface to that provider. Reasonable trade for better coverage — but it should be your decision, so they're off by default.

Keys live in `/etc/wp-install/vuln-sources.conf` (0600, root-only).

### Email alerts

Scheduled jobs email you when they find something, using the same relay you configured for WordPress.

```sh
wp-notify.sh --status     # relay, recipient, cooldown, recent alerts
wp-notify.sh --test       # send a test alert now
```

| Job | Emails on |
|---|---|
| Vulnerability scan | any CRITICAL/HIGH/MEDIUM finding, **and any run that did not complete** |
| Malware scan | **CRITICAL only** |
| Database backup | **any failure** — no cooldown |
| **Weekly security report** | **always** — Monday, whether or not anything was found |
| Automated remediation | whenever it runs |
| **Security alerts** | administrators, sign-ins, credentials, two-factor, plugins, key settings, site down, planted admins, modified files. See [Security alerts](alerts-and-monitoring.md#security-alerts) |

**Sent host-side via `msmtp`, not through WordPress.** Reusing `wp_mail()` would be the tidier reuse, but these alerts fire when something is wrong — and "WordPress or MariaDB is down" is both the moment an alert matters most and the moment `wp_mail()` cannot run. Credentials come from the same `smtp.ini` the mu-plugin uses; no second config is written, and the password reaches msmtp via `--passwordeval` rather than the argument list where `ps` would expose it.

> **Before 10.11 these emails were not being sent.** `wp-notify.sh` handed msmtp a password command written for the old `smtp.php` format while the settings lived in `smtp.ini`, so msmtp authenticated with an empty password and every alert — scan findings, backup failures — failed. The failure was logged as `SEND FAILED` in syslog and nowhere else, because the jobs that send exit 0 either way. A VM still on `smtp.php` was treated as not configured and sent nothing at all. Both are fixed, and `test/test-notify.sh` runs the real password command against a real `smtp.ini`. **On an existing VM, update `wp-notify.sh` and run `doas wp-notify.sh --test`.**

**Alerts are deduplicated by content**, once per 24h by default. A daily scan that emails the same unpatched plugin every morning becomes a filter rule within a week — and then the finding that matters arrives unread. Change the findings and you get a new alert immediately; repeat the same ones and you don't.

Two deliberate exceptions:

- **Malware emails on CRITICAL only.** HIGH includes things like a world-writable file — worth fixing, not worth waking up for. Emailing those daily is how the CRITICAL mail stops being read.
- **Backup failure has no cooldown.** A repeated failure is exactly what you need to keep hearing about, and the error text is likely identical each night. A backup silently failing for months is the most common way people discover they have no backups, at the worst possible moment.

Not configured? Everything still logs to syslog — `doas grep -E 'wp-vulns|wp-malware|wp-db-backup' /var/log/messages`.

**Scheduled scans** (all times UTC):

| When | Job | Reports |
|---|---|---|
| Daily 06:30 | Vulnerability scan (Wordfence feed + WPVulnerability) | syslog `wp-vulns` and email, on findings or an incomplete run |
| Monday 07:15 | **Weekly security report** | **email, always** |
| Every minute | Close expired temporary egress (`wasp-egress expire`) | syslog `wasp-egress`, when something closes |
| Every 15 min | Report to a WASP Hive (`wasp-hive-report.sh send`), **only once enrolled** | syslog `wasp-hive` on failure; a pin mismatch is named |
| Every 5 min | AppSec memory watchdog (`wasp-appsec.sh watchdog`), **only when AppSec is on** | syslog `wasp-appsec` on a restart, with the reason |
| Daily 03:30 | Malware scan — structural + core + DB | syslog `wp-malware`; email on CRITICAL |
| Sunday 03:45 | YARA signature scan | syslog `wp-malware`, only on findings |
| Monday 07:00 | Plugin/theme update availability | syslog `wp-plugins`, only when updates pending |
| Daily 02:00 | Verified database backup | — |
| Sunday 04:00 | Container image update check (dry run) | syslog `podman-autoupdate` |

Daily rather than weekly for vulnerabilities is deliberate: Wordfence adds dozens of records per week, and disclosure-to-exploitation for WordPress plugins is frequently measured in hours. A weekly scan can leave a known-exploited plugin live for six days.

Every daily job is **silent when there is nothing to report**. A daily "nothing found" trains you to ignore it, and an ignored alert is worse than none because it manufactures the feeling of monitoring.

**The weekly report is the exception, on purpose.** Silence on a clean day also looks exactly like a VM whose scans stopped running or whose mail stopped going out. So every Monday at 07:15 UTC each VM sends one report, whatever it says: a fresh vulnerability check with the sources used, when the daily vulnerability scan last ran and whether it completed, the last malware scan's result, and what egress is open temporarily. The subject line says **ATTENTION** when a daily scan has not run for 48 hours, a scan is incomplete, or there is a CRITICAL malware finding. With a dozen VMs, the Monday inbox is the fleet check: **a VM whose report did not arrive is the one to look at.**

```sh
doas wp-vuln-cron.sh --digest           # send it now (also menu: All tools → Security → 22)
doas wp-vuln-cron.sh --digest --print   # just print it
```

```sh
doas grep wp-vulns /var/log/messages       # what the scan found
doas wp-plugins.sh vulns                   # run it now
```

Clean output means *no disclosed vulnerability in that feed* — not that the site is safe. Around 46% of plugin vulnerabilities have no patch when disclosed, and a plugin nobody has audited has no CVEs by definition.

*Vulnerability data from Wordfence Intelligence; records sourced from MITRE remain © MITRE Corporation. Vulnerability data from WPVulnerability.*

---

## Vulnerability Exceptions

Accepting a HIGH or CRITICAL finding in order to update is sometimes the right call — the fix may not exist yet. What must not happen is that it becomes a private decision nobody sees again.

There is no approval workflow here, deliberately: that belongs in whatever process you already use, and a half-built one inside an installer would be worse than none. What this does is make the decision **recorded, scoped, expiring and visible**.

```sh
wp-hardening.sh exceptions          # every exception, with status
wp-hardening.sh exceptions-check    # the weekly cron entry point
```

Accepting a finding requires a written justification of at least 15 characters, and records:

| Field | Why |
|---|---|
| **Only what the update would add** (10.70) | If the image running now has every one of the findings too, the update takes risk away and goes ahead without an exception. One finding of its own, or a running image that cannot be scanned, and it is argued |
| **Image digest** | The exception applies to *that image only*. A different image has different vulnerabilities; a blanket "yes" outliving its subject is how exceptions become policy by accident |
| **The CVE list** | So a reviewer can tell whether the reason still applies — the only question a review actually asks |
| **Who accepted it** | |
| **Expiry** (90 days default) | Without it, the first person to type a reason decides forever |

An unexpired exception for the same digest is honoured without re-asking — re-prompting for a recorded decision is how people learn to type anything to get past a prompt. An expired one says so and must be re-argued.

**The log is the record; the email is a copy.** Mail fails, and an audit trail that depends on delivery isn't one. `/var/log/wasp-vuln-exceptions.log` is append-only and root-owned.

Notices go to the governance address collected at install — with a warning if it matches the admin address, since a record only the decision-maker receives is a diary rather than oversight. The email now carries **the actual CVEs accepted**, so it's reviewable without SSHing in.

A weekly job (Monday 08:00 UTC) emails when an exception lapses within 14 days — enough notice to re-argue it before an update is blocked by it. Silent otherwise.

---

## Flaws marked "not affected"

A scanner lists what is in an image, not what runs. `wasp-host-scan.sh` (10.82) marks a flaw "not affected" when nobody can use the program that carries it on this VM, says why, and counts it apart. The programs it knows: `gosu` in MariaDB's image (runs once at the start, on a fixed command), `yq` in CrowdSec's (reads CrowdSec's own settings at the start), and CrowdSec's notification add-ons, as long as no profile uses one.

**It means "not usable as this VM runs now", not "never".** Switch a CrowdSec notification on, or start the program some other way, and at the next daily scan the flaw counts again. Until that scan, up to a day, the old mark stands: after such a change run `doas wasp-host-scan.sh`. The flaw is still in the image, and still listed, so the cure is still a newer image.

Each reason is checked on the VM at every scan. If the check fails or cannot run, there is no mark. The same flaw in a program that does run is not marked. There is no setting to mark a flaw by hand: to accept one, use the recorded exception that [`update.sh`](updating.md) asks for.
