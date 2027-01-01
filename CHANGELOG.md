# Changelog

All notable changes to this project are documented in this file. Versions
follow the informal `vMAJOR-MINOR` scheme this project has used since v7;
this restructuring keeps that scheme rather than switching to SemVer, so
existing references in the field (support tickets, internal docs) still
resolve.

## 10.93 — The checks on GitHub pass on Alpine again

- **The upgrade test failed on Alpine since 10.90, the upgrade tool did not**: a page of the starter theme that was changed on the VM stays, as it
  should, but Alpine's `diff` words that differently from Ubuntu's and the test knew one wording. It knows both. Nothing on a VM changes; there is no
  need to upgrade from 10.92 for it.

## 10.92 — The heartbeat looks twice

- **The external heartbeat said "down" after a single missed check**, so a crawler that kept the site busy for some seconds, or the maintenance page during
  one plugin update, sent an alarm. It looks again after 20 seconds now and reports only what is still wrong. A real outage is reported in the same run.

## 10.91 — The question can be read on every theme

- **On a theme with white text the question about recordings was white on white**: a visitor saw two buttons and no question. Its text, link and buttons
  keep their own colours now, whatever the theme says. If replay is on and your theme is dark, look at your site once after the update.

## 10.90 — Recordings, for visitors who agree

- **Session replay and heatmaps with an Umami of your own**: `wasp-site.sh analytics replay on`. Visitors see a small question with *No* and *Yes* of the
  same size. Without a yes the recorder is not even loaded, and a browser that says "do not track me" is not asked. What is typed is never recorded.
  Off by default, on every site. The Umami for it comes with WASP Hive 2.18, as a VM of its own.
- **Fixed: `install.sh` hung on a host with an IPv6 address and no way out over IPv6**, for minutes at each download, and could look dead. It notices,
  and uses the mirror's IPv4 address while it builds. The host's own settings are not touched.

## 10.89 — Photos in the three new designs

- **Eight photos from Unsplash**: files, a meeting room, a tax form, an office, pantry shelves, vegetables, two hands and a laundromat. They come with the theme, so nothing is loaded from another site. No faces: the lawyers and accountants stay initials until the firm puts in its own people.
- They have their own licence, not WASP's. Each photographer is named in `assets/photos/LICENSE.txt`.
- Pages already made from 10.88 do not change. Choose the design again to get the photos, or use Replace on a picture.

## 10.88 — Three designs, drawn anew

- **Law firm, CPA firm and non-profit are new, with four pages each** instead of one. The law firm opens with a contract and the clause that matters marked. The CPA firm opens with the next tax date. The non-profit opens with two doors: *I need food*, *I want to help*. "Use this design" makes all four pages and the menu; rename a page and the menu follows, delete it and it leaves. [What is in them](docs/reference/starter-theme.md)
- **New block: WASP next dates.** The nearest date large, with the days left, then the following ones. It comes with the federal tax dates and moves them past weekends and holidays as the IRS does. Any yearly list works.
- **New block: WASP open today.** Today's hours, or the next day you are open. Both blocks work with every theme and send no script to visitors.
- **A notice that goes by itself.** Give any block the CSS class `until-2027-12-31`, or `from-2027-11-20`, and visitors see it only on those days.
- **Trying designs leaves no litter.** Sample pages nobody changed go to the bin when you choose another design. A page somebody worked on is never touched. Until now each try left another "Home".
- **Every page with invented names stays out of Google**, not only the front page, and the dashboard names them all.
- **A site that already uses the 10.86 law, CPA or non-profit design keeps it**: its page, colours and menu do not change.
- **The upgrade removes theme files a release no longer has.** Left there, the malware scan would have reported them as planted.
- Fixed: the ZAP check could start before PHP was ready and fail the build.

## 10.87 — Where a form may send

- **The security header names two more things.** `form-action`: a page's forms may send to the site itself or to any `https://` address, never over plain `http://`. `base-uri`: planted text cannot redirect every link of a page at once. Donation and newsletter forms that post to their own service over https keep working. The upgrade adds both to the lines you have, leaves hand-made exceptions alone, and restarts WordPress once (10 to 20 seconds).
- **`wp-hardening.sh embeds scan` names a form that sends over plain `http://`**, which the header now stops. Change its address to `https://` in the page.
- **Every push has ZAP look at a new site.** The passive scan of [ZAP](https://www.zaproxy.org/), the scanner auditors use, walks a WordPress made as a new VM makes it, behind WASP's own header rules. It attacks nothing. Anything High fails the build, and so does a Medium without a reason in [`test/zap-accepted.txt`](test/zap-accepted.txt): five have one. The same scan must fail once the header is taken away, or the test does not count.
- **Fixed: a site whose theme disappeared served empty pages, with status 200.** WordPress falls back to its default theme only when somebody opens Appearance, so 10.86's safety net did not help visitors, and no monitor noticed. Now the next visitor gets the pages in WASP Starter, the dashboard names the lost theme, and the setting is not touched: put the folder back and the site is as it was. With no usable theme at all, visitors get a 503 and a sentence.
- **Fixed: the contact form made people wait five minutes after a typo.** The limit was counted before the form was looked at. Now it counts when a mail goes out. When the mail relay is down, the visitor is told and may try again after 20 seconds.
- **Fixed: the PHP check blamed WASP for WordPress's own warnings** (10.86's three red jobs). It knew files by name, and WASP Starter brought a `functions.php`, a name WordPress has too. It now goes by the path. Found by an outside review.
- Tested for the first time: the contact form against a filled hidden field, made-up tokens, line breaks in a name and a relay that is down; each file of WASP Starter damaged in turn.
- [Run ZAP on your own site](docs/reference/outside-check.md#zap): what it needs, and which scan never to point at a client.

## 10.86 — A site without a designer

- **New: WASP Starter, the theme a new site begins with.** Ten complete designs: CPA firm, law firm, school, local government, non-profit, personal site, resume, IT provider, hosting company, local shop. Made only of WordPress's own blocks: no page builder, no licence, no JavaScript for visitors, nothing loaded from other sites. Under **Appearance, WASP designs**. [About it](docs/reference/starter-theme.md)
- **It is the safety net too.** If the active theme goes missing, WordPress uses WASP Starter. `wasp-upgrade.sh` adds it to the sites you have and never changes which theme they use; the first plan lists its files, some sixty lines.
- **WordPress's own themes are gone from new VMs**, and its updates no longer add one a year. On a site you have: `wp-plugins.sh shipped-themes` shows the ones nobody uses, and deletes them after a yes.
- **New: the contact form as a block**, "WASP contact form", with any theme. The receiving address is not in the page, so a visitor cannot change it.
- **Sample text stays out of Google.** While a page still has the invented names and numbers, search engines are asked to stay away and the dashboard says what is left.
- **The malware scan compares WASP Starter with the signed release**, so one changed line in it is found.
- **New: `wasp-outside.sh`, the site as an outside checker sees it.** Clients send you the picture from web-check.xyz; this looks at the same 24 points first, daily, and says what to do and whose job it is, down to the DNS record to add. The Hive (2.12) shows it for every site. [More](docs/reference/outside-check.md)
- **`security.txt` is asked at install** and renewed by itself. On a VM you have: `wp-hardening.sh security-txt <address>`. It is public, so no address is filled in for you. Before, it took your alert address when you gave none.
- **Pages carry `Cross-Origin-Resource-Policy: same-origin`**: another site cannot load them as data. Pictures and files do not, so newsletters and embeds keep working. The upgrade adds it and restarts WordPress once (10 to 20 seconds).
- [What each WASP plugin does](docs/reference/starter-theme.md#what-each-wasp-plugin-does), in one table.

## 10.85 — https all the way

- **Fixed: a download that starts on `https://` could be sent on to `http://`.** curl follows a redirect to plain http unless told not to. Now refused for: the installer's own download, a WASP release, the GeoIP database and module, and a site fetched for an import. A release's signature and the module's checksum would still have caught a swapped file; an import had nothing after it but the scan, and the GeoIP database nothing at all.
- An import given a plain `http://` address still works, and says what that means.
- `test/check-https-redirects.py` fails the build when a new download leaves this out.
- **Fixed: the certificate test failed at random** (seen once, on Alpine, for 10.83; the same commit passed beside it). It made a serial number with an odd number of digits about once in 120 runs, OpenSSL refused it, and the test's server never started. The certificate check itself was right.

## 10.84 — Who it helps, and why

Documentation only. The code a VM runs is that of 10.83, so there is no hurry to upgrade.

- **New: [Who it helps](docs/WHO-IT-HELPS.md)**: schools, councils, clinics, charities and others whose old links now lead to casinos or worse, with what was found where, and what the daily check of links does and does not do. The "one in four school sites" in older notes had no source we could find again; the published count of more than 5,000 replaces it.
- **The documentation was read against the code.** Corrected: what the Hive's web page can change, what a VM's token is good for, what the Hive connects to, that an off-site backup exists only if you set one up, and where a ban takes effect. New moving pictures: a header, the code lock, a paid plugin's way to a site, and a link that changed hands.
- **Why it was built** is written again in the [README](README.md#why-i-built-this), with the published numbers and where they come from.

## 10.83 — What a fresh install showed

- **Fixed: the installer said "no Proxmox backup job" about a VM that is backed up.** A job set to "every VM" copies a new VM too, whatever you answer. It says so now, and how to keep a VM out.
- **Each patched Squid image leaves a record on the VM**: its image ID, the pinned image under it, the time, and every package with its version. Two builds on different days are different images, and until now nothing said which one ran. `wasp-squid-image.sh builds` lists them.
- **"Not affected" is explained better**: it means not usable as the VM runs now, not never. [How](docs/reference/scanning.md#flaws-marked-not-affected)
- **[TODO.md](TODO.md)**: a full code audit with Cloudflare's open audit tool is at the top of the open work, with what it costs and [how to help](https://ko-fi.com/ironveilsystems).
- **Proven on hardware**: a new VM installed from the signed 10.82, asked for a signature.

## 10.82 — The filter's own flaws

- **Fixed: Squid ran with six HIGH flaws that had a fix.** Squid is the filter every site's outgoing traffic passes through. `update.sh squid` said "already on target" because the pinned image had not changed; Canonical had not rebuilt it for 13 months, while Ubuntu had long fixed the packages in it. WASP now adds Ubuntu's security updates in a layer over the pinned image, on the VM. `update.sh squid` offers that when the running image has a flaw with a fix, and a new VM starts with it.
- **The new Squid is used only after a completed scan**, only if it adds no flaw, and only if WordPress still gets out through it. Otherwise the old one comes back.
- **New: flaws nobody can use are marked "not affected", with the reason**, in the daily scan of the VM and in the [Hive](docs/HIVE.md) (2.4). MariaDB's image carries 30 in a helper that runs once at the start, on a fixed command; CrowdSec's carries more in add-ons that are switched off. They are still listed, and no longer counted as something to do. The VM checks each reason at every scan, and no answer means no mark. [How](docs/reference/scanning.md#flaws-marked-not-affected)
- **Fixed: the Hive got at most 12 flaws per image**, because it read them from the shortened report. It gets the scan's full list now.
- **New: `wasp-hive-report.sh history`** sends the Hive the attacks CrowdSec still has from before the VM joined. The Hive (2.4) keeps them for a year; CrowdSec forgets after days, and its website after 500 a month.
- **The VM's notes in Proxmox are clearer**: links to the site, the sign-in page and the manual, then how to get in and what to run. `wasp-pve-notes.sh full` prints the command that gives an older VM the same, with your own notes kept.
- **Removed: `docs/wasp-logo.png`**, the old logo, 1.4 MB that nothing used. The IronVeil WASP seal stays.
- **The restore drill and the code lock are proven on a real VM**: a backup restored as a second machine, with its site, database and lock as they were ([TODO.md](TODO.md)).

## 10.81 — What an outside review of 10.80 found

- **Fixed: putting back an old theme or plugin could lose it.** If `wasp-library.sh` failed halfway, on a full disk for example, half a plugin stayed live and the good copy was thrown away. The exchange is now one step, and whatever stops it, what was live is live again. A new plugin that takes the site down, or does not become active, is taken out.
- **Fixed: a site's VM sent the Hive the attacks on every site** when they share a central CrowdSec. It sends its own now. One VM of yours can send them all: `wasp-hive-report.sh central on`.
- **Fixed: the egress test took any error for a refusal.** A bad certificate or a page that answers 500 means the request got out, and now counts as a hole. Silence counts as blocked only if the VM itself reaches the same address in that moment; otherwise the line says "not tested".
- **The library refuses more:** a zip that unpacks to far more than its size, the same file twice, `2.0-beta` over `2.0`, and an old version of something you removed earlier.
- **Fixed: a VM could stay "critical" for months over a problem that was gone.** `wasp-triage.sh --recheck-blockers` could not re-test the sign-in to a central CrowdSec.
- The Hive is told when a VM could not ask its CrowdSec, or had to cut the list. No attacks and no answer looked the same.
- **[The Proxmox firewall guide](docs/PROXMOX-FIREWALL.md) covers rules per VM**, and why a VPN on the host then no longer reaches them.

## 10.80 — One library, and a map for the wall

For VMs that report to a [WASP Hive](docs/HIVE.md), version 2.0. Without one, nothing changes.

- **New: `wasp-library.sh`, to install a paid theme or a client's own plugin from the Hive** instead of copying the zip to every VM. The VM does not trust the Hive with it: a package must be signed with your key, or you type the SHA-256 your own computer shows. It also refuses an older version, looks for malware, keeps what it replaces and puts that back if the site stops answering. [How](docs/reference/plugins-and-themes.md#from-the-hives-library)
- **The Hive gets the attacks and blocks** your CrowdSec saw, every two minutes (`wasp-hive-report.sh live`, from cron), for its map.
- **...and the flaws under the site**: what the daily host scan finds in Alpine and in the running images, and the version that fixes each flaw.
- **Fixed: the Hive was told of at most 50 attacks a day.** CrowdSec's tool stops at 50 unless asked for all. And on a VM that reports to a central CrowdSec, the number was every site's; it is now this site's.
- All in the menu under Security.

## 10.79 — The machine underneath

Nothing on a VM changes. A VM on 10.78 has no reason to upgrade.

- **New: [a guide to the Proxmox host's own firewall](docs/PROXMOX-FIREWALL.md)**, which arrives switched off, with example files and a list for the day a server moves.
- **New: `tools/pve-firewall-try.sh`, to try rules without locking yourself out.** It has Proxmox compile them in a private copy first and treats a rule Proxmox would skip as an error. Switched on, they undo themselves after ten minutes unless you say `keep`.
- **Fixed: a check on GitHub failed for 10.76, 10.77 and 10.78.** One test read the output of `diff` the way Ubuntu prints it, and Alpine prints it differently. The rules it tests were right.

## 10.78 — Locked code, and a map of the attacks

- **New: `wasp-code-lock.sh`, so a hacked plugin cannot change the site's code.** WordPress runs every plugin as the user that owns its files, so one with a hole could write into the others, the themes, WordPress and `.htaccess`. Locked, all of that is read-only for the running site. Uploads and known cache folders stay writable, and Apache runs no PHP there.
- **It is off until you switch it on**, per site: `doas wasp-code-lock.sh check` says what the site would miss, `on` locks it and undoes that by itself if the site does not answer. [What stops working, and what it does not protect](docs/reference/plugins-and-themes.md#locked-code-a-hacked-plugin-cannot-change-the-others)
- **Updates go on working** through `update.sh`, `wp-plugins.sh` and the menu. While they write, no plugin or theme is loaded. A paid plugin that fetches its own update cannot; install its zip.
- `validate-wordpress.sh` fails a site that is set to locked and is not.
- **New: `wasp-attack-map.sh`, a world map of the attacks in the terminal**, with countries, what was tried and on which site; `--live` draws it again every 30 seconds. It asks your own CrowdSec, so the monthly quota of CrowdSec's website does not hide anything, and nothing leaves the VM. [How](docs/reference/crowdsec.md#a-map-of-the-attacks)
- Both are in the menu under Security.

## 10.77 — Rules that did less than they said

An outside reading of 10.76 ran parts of the code and found these. Each is now tested, the firewall ones with real packets between machines (`test/test-review-1076.sh`).

- **Fixed: the Proxmox management ports were not always closed to a VM.** The rule dropped five connections a minute and let the rest on to the next rule. On a VM with `RESTRICT_EGRESS=0` that meant through: 7 of 12 in the test. With the stricter setting the list after it still stopped them.
- **Fixed: mail could go to any host on a VM built without a relay, or whose relay's name did not resolve.** The installer said mail was closed, and wrote a rule that opened it. It is closed now until a relay is known. A VM with its relay pinned was not affected.
- **An upgrade repairs both on a running VM**, keeps the old file, and puts it back if the new one does not load. Mail that is in use without a relay is reported, not cut off. `validate-wordpress.sh` fails a VM where mail may go anywhere.
- **Fixed: a plugin that did not match WordPress.org's checksums was activated all the same**, and called verified: the code looked for words that WP-CLI does not use. It is moved out of the site now. Checksums that could not be fetched were called verified; now the plugin is not activated unless you add `--unverified`.
- **Fixed: the weekly check of plugin files passed when a plugin had been changed.** WP-CLI words its last line differently then, and WASP read "0 of 0 plugins". It names the plugin and file now, and says so when WordPress.org could not be asked. The daily malware scan compares the same files by another way and was not affected. Run `doas wp-plugins.sh verify` after upgrading.
- **Fixed: `wasp-wp` did not know the way out**, so commands that ask WordPress.org timed out.
- **Fixed: a two-factor plugin that would not activate was recorded as done.** The automatic setup now tries again.
- **Fixed: `wasp-verify-integrity.sh` did not notice a deleted tool**, and called a VM fine when the signature could not be checked. Exit 2 now means "not verified". The Hive shows a release as verified only when that was just proved.
- **An install or upgrade without a signature marks the VM itself.** The mark was left on the Proxmox host only.
- **The installer refuses files the signed list does not name**, and stops when its key differs from the one in DNS. That was a question before.
- **`wasp-egress.sh test`: a probe that could not run is "not tested"**, not "refused". It tries HTTPS through the proxy too.
- **The restore drill no longer writes your backup key to a file.** [Better still, do it on a computer of your own](docs/KEY-CUSTODY.md).
- **Fixed: `install-file` did not keep the vendor's zip as a reference on a VM without Info-ZIP**, and said nothing. On such a VM: `doas wasp-known-good.sh vendor themes/<name> <file.zip>`.
- Two larger points of the review are open, with what they need: [plugins that can change other plugins, and DNS as a way out](TODO.md#open).

## 10.76 — A person called Chapman

- **Fixed: ordinary pages and files answered 403 because of their name.** Two of the 8G address rules matched any run of letters: "pma" (phpMyAdmin) refused a page about a person called Chapman, ".log" a picture called my.logo.png, ".dat" a script called jquery.dataTables.js. They match whole names and real file endings now. 49 addresses that attackers ask for are still refused, tested on a real Apache.
- **An upgrade corrects the rules on a VM**, in place and without a restart. Rules changed by hand, or switched off, stay as they are.
- **The installer takes a post-quantum SSH key** (`ssh-mldsa44-ed25519`, OpenSSH 10.6). It called one unknown, although the VM accepts it. The computer you log in from needs 10.6 too.
- **An update that changes the database was rehearsed on a VM**: the copy went from schema 57155 to 64486, production stayed as it was. [TODO](TODO.md)
- **New: [an experimental roadmap](docs/EXPERIMENTAL.md)**: WASP on an operating system that cannot be changed while it runs (Fedora CoreOS), on Proxmox first and a rented server after. Also what is post-quantum today, and what is not.

## 10.75 — The checks run where they can

Nothing on a VM changes. A VM on 10.74 has no reason to upgrade.

- **Fixed: two of the automatic checks on GitHub failed for 10.74.** One test needs private networks, which the container it ran in does not allow; it has a job of its own now. The other needs `ssh-keygen`, which the Alpine test machine did not have; every WASP VM does.
- **That second test also passed one of its checks without a key to look at.** It asks for the new key now.
- The first rehearsal of an update on a VM is recorded in [TODO](TODO.md).

## 10.74 — Tried on a copy, measured in nine places

- **Fixed: code in the database was not found on current WordPress.** The scan asked for options marked "yes"; since WordPress 6.6 they are marked "on" or "auto". On a site set up since, it saw none of them and said "no code found". Of 76 held-out infections placed in such an option it now finds 57, and before none. Run `doas wp-malware-scan.sh db` after upgrading.
- **New: `update.sh wp --isolated`, and `--rehearse` to stop before the switch.** The new WordPress gets a masked copy of the database in a throwaway MariaDB, on a network with no way out, and upgrades it for real. Until now the test copy showed only that the new version starts. [How](docs/manual/13-updates.md).
- **The ordinary candidate no longer sees the site's keys.** Its `wp-config.php` is a copy with keys, salts, tokens and licences replaced. Every passed or failed isolated candidate, and every filtered view, is an event.
- **New: every layer of the scan has numbers**, not only the signatures: [the same unread samples in nine places](docs/MEASUREMENTS.md#every-layer-on-the-same-samples). CI fails if any of them gets worse, and asks whether newer samples exist.
- **New: findings end in plain words and one next step.** "An added file in wp-admin. Only WordPress's own files belong there, so somebody put it there", what not to do, and the first command. `wp-malware-scan.sh quarantined` lists what was moved away, why, and how to undo it.
- **New: paid plugins next to their vendor's zip.** `wasp-known-good.sh paid`: "This paid plugin has 3 file(s) that are not in its vendor's zip", or that the zip is of an older version. `install-file` keeps the zip by itself. `fingerprint` gives one code per plugin, the same on every site.
- **New: `wasp-staging.sh`** turns a clone of the VM into a staging copy that cannot mail customers or overwrite production's backups. [The recipe](docs/manual/14-many-sites.md#a-staging-copy).
- **Fixed: the daily look for flaws skipped the WordPress image on sites with country filtering.** That image is built on the VM, so no registry has it. It was reported as "not checked" with no reason. Its files are scanned now.
- **A stopped QEMU guest agent is started again** within ten minutes. One badly encoded command stopped it on two VMs, and Proxmox needs it for a clean backup.
- **Fixed: real pictures were called PHP.** A rule took two characters in a GIF's pixels for code. Found in two paid themes.

## 10.73 — A list is not a backdoor

- **Fixed: a plugin's cached list in uploads was CRITICAL, every day.** MetForm keeps its icon outlines in a PHP file that only returns an array. The scan reads such a file with PHP's tokenizer, without running it, and notes it as data. [Anything that could run stays CRITICAL](docs/reference/scanning.md). `remediate` no longer plans to quarantine it either.

## 10.72 — Two checks that told the wrong story

Both found by reading a real SIEM: one cried wolf every day, the other never spoke.

- **Fixed: healthy 7-day certificates were called overdue, every day.** Let's Encrypt also issues certificates for 7 days, and the check warned at 14 days left whatever the length. It looks at the length now: 14 days left of 90, about 2 days left of 7. Found in a SIEM, where it was hiding a real one: a `www` name its certificate did not cover.
- **Fixed: `embeds report` always said nothing was blocked.** It read Apache's log; PHP writes the reports to its own, `php-errors.log`.
- **`embeds scan` checks style sheets too**, and the site's own `www` name: a page at `example.org` may not load from `www.example.org` unless the header says so.
- **`embeds add media-src blob:`** for streaming video players. Refused for scripts.

## 10.71 — It read the wrong page

- **Fixed: `embeds scan` passed every site without looking.** WASP's own Apache refuses a request that names no browser, and the scan sent none: it read the "403 Forbidden" page, found nothing blocked in it and said so. Seen within minutes on six sites, each reporting "1 page(s) read". It names itself now, only a page answered with 200 counts, and a site it cannot read is a warning in `validate-wordpress.sh`, not silence. Anything 10.70's scan said is worth nothing: run it again.
- **The last host script outside the signature is inside it.** `wasp-topology.sh` runs as root on the Proxmox host and was in `tools/`, which is not signed. It is `payload/host/wasp-topology.sh` now.
- **Said plainly:** nobody outside has audited WASP (one page still spoke of "independent security review"), Git commits are not signed, and [what the signature does cover](docs/SIGNING.md#what-the-signature-covers-and-what-it-does-not). Two outside readers pointed these out.

## 10.70 — What six live sites showed

Six production sites were moved to WordPress 7.2, PHP 8.5 and Alpine 3.25 in one night, every page compared before and after. [Measurements](docs/MEASUREMENTS.md#six-sites-brought-up-to-date-in-one-night). It also turned up four faults.

- **New: `wp-hardening.sh embeds scan`** reads the site's own pages and names every script or frame its security header blocks. Two sites had gone unnoticed: a footer map, and a contact form whose reCAPTCHA never loaded, so that WordPress took every message for spam and nobody was told. `validate-wordpress.sh` runs it and warns.
- **Fixed: the image check refused updates that only removed risk.** CrowdSec 1.8.3 has 11 HIGH or CRITICAL findings with a fix; 1.8.1, which it would replace, has 31. The update was refused and the worse image stayed. Now, if the running image has every finding too, the update goes ahead. One finding of its own and a written reason is asked for, as before.
- **Fixed: files that a new WordPress drops stayed behind** after `update.sh wp`. WordPress's own updater deletes them. They are moved to quarantine now, by WordPress's own list.
- **Fixed: a vulnerable theme was reported with the command for plugins.** It says `update-themes` now.

## 10.69 — Submissions with an end date

- **New: stored form submissions can expire.** Contact Form 7 with Flamingo keeps every message for ever. `wasp-site.sh forms keep 30` deletes messages and address book entries older than 30 days, once a day. No limit unless you set one.
- **Fixed: turning the request filter on undid an older repair.** On a VM built before 10.6, `wasp-appsec.sh on` rewrote the line that masks the WordPress image's own proxy list. After the container was recreated, Apache took a visitor's address from any private machine, not only the proxy. The upgrade checks for this and repairs it; WordPress then restarts once. Newer VMs were not affected.
- **Fixed: `validate-wordpress.sh` failed a correct VM.** After that repair it still counted a disabled file that Apache does not load.

## 10.68 — Measured on a heavy site

A test VM was filled with six large plugins (17,984 PHP files) and put through every big job at 4 GB and at 2 GB. [Measurements](docs/MEASUREMENTS.md#how-much-memory-a-vm-needs).

- **New: the installer asks how much memory.** 2, 3 or 4 GB, 3 suggested. It was 4 for every site. 2 GB was enough for every job, imports and updates included. `WASP_RAM` presets it.
- **Ten Apache workers instead of sixteen.** On that site sixteen reached the container's limit and one was killed. Ten served more pages in half the memory.
- **Fixed: a genuine plugin file was called CRITICAL.** GiveWP carries a barcode library that lists control characters by number, and a rule took that for a hidden word. An import would have taken the file out. The rule now asks for characters that print.
- **A file identical to its published copy is never CRITICAL now**, whichever rule it matches. It is still reported, at HIGH, because a release can itself be poisoned; an import keeps it.
- **An import leaves comment spam filters out** (Akismet, Antispam Bee and the like) when comments are off on the VM, as they are on a new one. `--keep-plugin akismet` brings it.
- **Fixed: mail that worked was reported as about to stop.** `wp-mail.sh status` compared the relay with the first address list in the firewall, which is another rule's on some VMs. It reads the mail rule now.
- **Fixed: a PHP warning in the log for every page view**, "Constant WP_DEBUG already defined". From the next time the WordPress container is created (`update.sh wp` does that).
- Themes that ship with WordPress are no longer said to have no published copy.

## 10.67 — A crowd is not a disguise

A review of 10.66 found the first two.

- **Fixed: planting many files lowered the alarm.** More than ten added files, if they were more than half of the plugin, made WASP take the folder for another product with the same name: one mild line instead of a HIGH finding for each. Now only the plugin's own published files decide that. If most of them are missing or changed, the folder is one HIGH finding and every later change to it is reported.
- **Fixed: CI had failed since 10.61, on Alpine only.** Two of WASP's tests expected GNU tools where Alpine has BusyBox; the tools they test were right. Both now pass with either.
- **WASP's own files are never reported by its scanners.** Its must-use plugins with this VM's sign-in address and two-factor settings in them, and the plugin a site is pulled with, are recognised by content against the signed release.
- **Fixed: a changed WASP plugin passed the daily scan.** The check for foreign must-use plugins went by file name, so a file with one of WASP's names was taken for WASP's. It is HIGH now.
- **Fixed: a burst of visitors could run WordPress out of memory.** Apache was allowed 150 workers in a container that holds about 30. Sixty visitors at once on a test site: 39 workers killed, 39 pages lost. Now 16 work and the rest wait: none lost, and as many pages a second. From the next restart of WordPress.
- The comparison's own tests also run with BusyBox underneath, as on a VM.

## 10.66 — Is this the file its author published?

- **New: every program file is compared with its published copy.** WordPress.org plugins and themes with WordPress.org, WordPress with the image, paid plugins with the vendor's zip or with how they first looked. An added or changed file is found whatever is in it. Part of the daily and full scans and of every import; alone: `wp-malware-scan.sh known`. See `wasp-known-good.sh`.
- **Fixed: a file added to `wp-admin` or `wp-includes` was never reported.** The check looked for changed and missing files only, and at PHP only. Added files are CRITICAL now, and WordPress's own JavaScript is checked too.
- **Fewer false alarms, more malware.** A signature match in a file that is exactly as published is counted, not listed. The NSA's broad webshell rules now run over the files nobody vouches for. On infections no rule was written from: 74%, up from 70%; other webshells 83%, up from 73%. HIGH and CRITICAL on clean code did not go up. [Measurements](docs/MEASUREMENTS.md).
- **An infected old backup in the uploads folder is reported as that**, not as sixteen "near-certain backdoors". An import still leaves it out.
- **Files that older WordPress versions left behind** are named in one line, and `wasp-known-good.sh leftovers --remove` moves them away.
- **Every self-test is recorded.** The weekly restore test kept its result in `/tmp`. Now: `wasp-selftest.sh history`, a check in `validate-wordpress.sh`, and a `selftest.result` event.
- **Faster.** The WordPress core check started six processes for each of 1,500 files; it took 9 seconds on the test machine and takes 0.1. PHP's compiled-code cache has room for the largest sites, from the next restart of WordPress.
- **For an outside review:** [docs/AUDIT.md](docs/AUDIT.md) has the claims, how to test each, what a VM can prove, and what is missing. CI's one outside action is pinned to a commit instead of a tag. Publishing a `security.txt` is in the menu.

## 10.65 — Six live sites

Six production sites were upgraded to 10.64, connected to a Wazuh server and given AppSec, CrowdSec's request filter.

- **Fixed: switching AppSec on could leave the site down.** On a VM installed before 10.13 it has to recreate the WordPress container. It removed the container and then restarted the service, which refuses to restart when there is nothing to stop. One site answered 502 for four minutes. The service is now stopped first, and reset if WordPress is still missing.
- **Fixed: an up-to-date site was told its WordPress core was old.** The check compared the version with the image tag's text, and `7.1-php8.4-apache` never contains `7.1.5`. It reads the version from the image itself now. Core that really is older still fails.
- **Fixed: WPForms' own guard file was reported as a backdoor.** It answers 404 and does nothing else. Only that exact content is let through.
- [Measurements](docs/MEASUREMENTS.md#on-live-sites) from the six sites: upgrade, checks, malware and vulnerability scans, and what AppSec and the Wazuh agent cost.

## 10.64 — Found by connecting a SIEM

A 10.63 VM was installed with two Wordfence tokens and connected to a Wazuh server.

- **Fixed: the firewall's dropped connections never reached `/var/log/messages`.** `klogd`, which copies the kernel's lines there, was never started. The egress report in `wp-hardening.sh`, CrowdSec and a SIEM all read that file and saw none. It starts now, and the upgrade starts it on VMs that run already.
- **Fixed: a new scheduled job could wait up to an hour.** Alpine's cron re-reads its list hourly unless told. The two-factor plugin, promised within 10 minutes of finishing the WordPress setup, was one of them. Cron is now told after the install, an upgrade and the country filter's setup.
- `wasp-upgrade.sh check` no longer explains how to apply an upgrade when there is nothing to change.

## 10.63 — Tested with real accounts

10.62 was installed with a real mail relay, Wordfence and CrowdSec accounts, MaxMind, and an encrypted Cloudflare R2 backup.

- **Fixed: the Wordfence check took about 12 seconds for every plugin.** The feed is now over 90 MB and was read again for each one, so a new site took two and a half minutes and one with thirty plugins would have taken far longer. It is read once for all of them: 144 seconds became 21 on the test VM, with the same findings. **A feed that could not be read used to count as "no known flaw"**; the scan now says it is incomplete.
- **Fixed: `wasp-offsite-backup.sh remote-restore-drill` failed with "Access denied"** on a good backup. It started restoring before its temporary database had set its password, because `mariadb-admin ping` answers even when it is refused. The backups were never at fault.
- **The installer tries the storage key when you type it.** A key that had been deleted at Cloudflare was accepted without a word, and would have shown up only when the first backup failed. Works with Cloudflare R2, Backblaze B2, Wasabi and AWS.

## 10.62 — What the second test install found

10.61 was installed from GitHub on a new VM without country filtering, and a 10.60 VM was upgraded to it. Everything 10.61 set out to fix held. Four smaller things came out of it:

- **Fixed: Lynis was missing from every recently built VM.** Alpine moved it from `edge/testing` to `edge/community`, and the installer looked only in the first. No Lynis meant no weekly audit of the machine. The upgrade installs it and schedules the audit.
- **Fixed: the CrowdSec check could list a problem and still report success**, so the new menu said a test attacker was blocked right under "Attackers may be detected and NOT blocked". It now fails, and the menu says attackers may be getting through. On a VM whose proxy does the blocking, the menu no longer claims the VM blocked anything.
- **Fixed: the same check showed the blocker's last contact as `(: )`** instead of the time.
- **Fixed: switching AppSec off took a minute**, waiting for the listener it had just switched off.

## 10.61 — A menu in plain words, and a real install tested end to end

- **`wasp-menu` starts with how the site is and what you want to do.** Four lights (site, backup, attackers, disk), then *Help someone sign in*, *Something is wrong*, *Is my site safe?* and five more. After a check it says what the answer means. `f` finds a tool by a word, `8` connects email, Wordfence, CrowdSec and backups with keys that never show, and `a` has every option the old menu had, with the same numbers. **It is in colour now**: it asked `tput`, which WASP does not install, so no VM had ever shown any.
- **A training guide**, [chapter 17 of the manual](docs/manual/17-training.md): ten lessons for someone who has never used a server, with exercises and answers. Its pictures are taken from the menu itself, and the build fails when they differ.

The rest was found by building a VM from the published 10.60 and testing everything on it.

- **Fixed: an install without country filtering stopped half way, silently.** The last line of stage 6 was false, which ended the installer: **no CrowdSec, no backups, no updates, no scans**, and a site that worked. If you built a VM and did not switch on country filtering, type `doas wasp-menu` on it: if there is no such command, build it again with 10.61. An install that stops now says so at every sign-in and in `PRODUCTION-BLOCKERS`.
- **Fixed: an install that started again changed the database passwords** and locked WordPress out of its own data.
- **Fixed: changing the database password could take the site down.** If one of WordPress's own scheduled tasks was running, Podman refused to remove the container, the error was thrown away, and the old one came back with the old password. The same in switching AppSec or country filtering on. If it still cannot be replaced, the old password is put back.
- **Fixed: CrowdSec stopped whenever WordPress was stopped, and stayed stopped,** after a password change for one.
- **Fixed: the CrowdSec blocker could be dead and reported as running.** It exits when CrowdSec is slow to answer, as at install. It is now restarted whenever it stops, and believed only when its table is in the firewall.
- **Fixed: Trivy could not fetch its database** on a VM (`/tmp` holds 256 MB), so the daily check of the machine said NOT CHECKED. `curl` is on every VM; it came only with country filtering, and 15 tools use it.
- **Fixed: temporary wp-admin access failed without country filtering**; the AppSec test failed because CrowdSec renamed its test rule; `web-allow` on a VM open to all wrote down an address and enforced nothing; `update.sh trivy`, which only looks, asked for a reason to accept what it found and skipped the other images; the malware scan reported two of WASP's own files.
- **Installer:** the survey of other guests took 2½ silent minutes on a host with 24 and takes a moment; Proxmox's internal firewall bridges are not offered; **a password beginning with `-` broke the install and was printed on screen**; the closing summary shows real versions and the address.

The upgrade brings `curl`, the restarted blocker, CrowdSec's independence and the AppSec rule to VMs already built.

## 10.60 — Letting someone in for a week

- **Fixed: `wasp-temp-access.sh grant` never worked.** It put its note at the end of the rule, and Apache has no comments there, so it refused the file and the tool took the grant back out. Nobody was let in, and nothing was left open. Its tests read the script and never gave the result to Apache; `test-temp-access.sh` now does.
- **It says what the reverse proxy needs.** The proxy can have a list of its own, which a VM cannot change, so a grant that worked would still have been a 403. The lines to add there are printed, with a reminder that they do not expire.
- **The README shows an ordinary WordPress server beside WASP,** the same attack on both, step by step.
- It works where the admin rule is a plain list (no proxy, or `admin-rule simple`). There it changed the country test alone, and said it had done both.

## 10.59 — The machine under the site, and a manual

- **Alpine, its kernel, Podman and the running images are checked every day.** Images were scanned before an update and never again; Alpine's packages were updated by a line that said nothing when it failed; and nothing noticed a new kernel waiting for a restart. `wasp-host-scan.sh` does all of it, and emails what is new. In the menu under Testing, 22.
- **Protection against this autumn's flaws**, on new VMs and by the upgrade on old ones. Each is explained in [`docs/ADVISORIES.md`](docs/ADVISORIES.md).
  - **CVE-2026-98432** (remote code execution through any open TCP port): the packets it needs are dropped ahead of everything else, for the VM and its containers, and multipath TCP is off. A kernel without the fix is named.
  - CVE-2026-139281 (IPv6 fragments past the firewall): dropped. CVE-2026-145930 (root through the kernel's TLS): the module does not load.
  - CVE-2026-119977 (code run during a WordPress update): `wp-content/upgrade` is closed to browsers.
  - MariaDB older than its fix for CVE-2026-92262 is named. Trivy cannot see it, because the image takes MariaDB from MariaDB's own packages.
  - The installer warns when the Proxmox host's own kernel is open to CVE-2026-98432.
- **Fixed: `wasp-triage.sh` passed WordPress versions that attackers were exploiting.** Anything from 7.0.4 up was "not known vulnerable", 7.1.1 and 7.1.3 among them. Each branch now has its own fixed release.
- **Fixed: the malware scan stopped counting.** It read the first 1,000 signature matches, 50 PHP files in uploads and 400 media files, and said nothing about the rest. A badly infected site had files the scan never reported. All limits are gone; the screen shows 20 of a kind and says how many more. **Scan again after upgrading, above all a site imported while badly infected.**
- **More malware found.** On WordPress infections from 2023 to 2026 that no rule was written from: 70%, up from 66% on the same files. On other webshells: 73%, up from 69%. 24 rules of WASP's own, written from samples and published analyses, and 29 by Arnim Rupp from signature-base. Published plugins called CRITICAL: still none, of 20,947 files. A rule file that fails to load is a finding now, not silence.
- **Fixed: the settings `nginx-snippet` prints for NPM and NPMplus. Print them again and replace the old ones.** On NPM the old ones **removed four security headers from the site's pages**. They also locked everyone out of wp-admin where it was open, were refused by nginx where more than one address was allowed, blocked pages that began like the login page, counted picture uploads as sign-in attempts, and gave the steps in the order that takes the site down. Rewritten against both products' own templates, and run in a real nginx by `test-nginx-snippet.sh`. It also stops uploads over 64 MB, the VM's own limit, at the proxy. The manual has a complete example, which the same test compares with what the tool prints.
- **The backup key is tried when you give it.** age 1.4 (1 December) makes post-quantum keys by default, which an older age cannot use: every upload would have been refused, starting that night. `wasp-offsite-backup.sh set-key` changes the key; the pages that said `init` could were wrong, and two said the private key was made on the VM, which it never is.
- **A manual.** `docs/manual/`, sixteen chapters from planning to a break-in, in plain language, and a PDF of it. The README is a page and a half. What it used to hold is in `docs/reference/`.
- **Moving diagrams.** The nine architecture diagrams are redrawn from the code as it is and light up step by step. They had still shown PHP 8.3, an optional Squid and the removed profiles.
- **Two new checks on the documents**: every command and option they mention must exist, and links are followed between files. The first run found commands that never did.
- **`SECURITY.md`**: where to report a flaw privately, and what happens then.
- Installer: an SSH key is required, since SSH here does not take passwords and the prompt had offered one. The closing summary counts four images, and no longer offers HTTPS on the VM.

## 10.58 — One set of guarantees, and numbers for the scanner

- **Squid is always on.** The installer asked, with "no" as the default, although the README called it required and a VM built on "no" was refused certification. It no longer asks. `validate-wordpress.sh` fails a VM with no Squid, a stopped Squid, or a firewall that lets WordPress round it, and counts Squid's image among the pinned ones (4/4).
- **No profiles.** The installer stopped offering `standard` earlier, but 17 places still honoured it, so a VM carrying the old setting updated without a scanner and warned where others stopped. All of it is gone, as is the question about image pinning, whose "no" was overruled a few lines later. The 10.58 upgrade step drops the old setting and makes the database need its firewall. A VM without Squid is told, not changed: switching it on under a live site would break whatever is not on the list.
- **The malware scan is measured.** `test/malware-rates.sh` runs the shipped scanner over 212 real malware samples and 18,658 files of published WordPress code, fetched at recorded commits and never run or kept here. The first run found 60% of the samples. Twelve rules later: **93% of the 28 they were written against, and 69% of the 184 they were not**, which is the number to believe. Clean files called CRITICAL: none, before and after. Called HIGH: 8, before and after.
  - New: a request that picks the function to call; request data run after unwrapping; an include with a scrambled path; a command run through a variable; decoded lists that call themselves; names spelled a letter at a time; string tables in `$GLOBALS`; several ways to run a command; server probing; small uploaders outside WordPress.
  - Two of them first flagged Jetpack and WooCommerce as CRITICAL, which an import would have quarantined. The clean set caught it.
  - CI runs it on every push and fails if a number gets worse.
- **Speed figures.** `test/benchmark.sh` times the import, the scan and the pages of a small, a medium and a large site: on a two-CPU test machine an import takes 16 seconds, one minute and four minutes. Both sets of numbers: `docs/MEASUREMENTS.md`.
- **The CrowdSec enrolment key is hidden during the install.** `cscli` takes it only as an argument, which every account on the VM could read. Other accounts' processes are now hidden while it runs, and this is checked first; if it cannot be done, the key is not used. Everywhere else WASP now suggests `cscli console enroll --quick`, which prints a link and needs no key.
- **The Alpine CI job gates** like the others, after its first green run on 10.57.
- **Openings of 60 lines or fewer.** Seven files began with up to 125 lines of story. It moved to `docs/design-notes.md`, and `check-header-length.py` holds the line.
- **`AGENTS.md`: a guide for AI agents auditing this code.** Where to look, what should always hold, how to run the tests and check a release, and how to weigh and write up a finding. `check-agent-guide.py` keeps the files it names real.
- README: the update candidate's description still said it could read password hashes, which 10.57 ended.

## 10.57 — What an update candidate can see

- **An update candidate no longer reads the live database.** `update.sh wp` checks a new image beside the running site. Since 10.40 that candidate could not write, but its account could read everything, password hashes and form entries included. It now gets a temporary database of views, and its account has no right on the live one.
  - Password, token, key, e-mail, phone and IP columns read `-`. Tables of form entries, orders, sessions, logs and mail queues are empty. Options and meta whose name says secret, token or licence are left out, and so are order and submission posts.
  - Views hold no data: they take a moment at any size, and the site is not copied.
  - It stops if any table cannot be covered. The candidate's own PHP then proves it: a live table must be refused, and no password hash readable.
  - The views go with the account on every way out; the daily sweep removes what a killed run left.
  - **What it does not do.** It goes by names, so a secret stored under an innocent one is still readable, and so are the site's files, `wp-config.php` with its salts among them. The candidate keeps production's way out. It still does not test a schema upgrade.
  - `test-candidate-view.sh`: a real WordPress serves its front page, a post and its login through the views, and nothing planted is found in anything the account can read. `test-update-wp-e2e.sh`: the views failing, and an account that can also read the live tables, both stop the update with nothing left.
- **CRITICAL files stay out, tested through every import format.** `test-import-critical-paths.sh` brings one site with a backdoor in a plugin and one in a theme in as a tar.gz, a zip, a cPanel export, two files (what a live pull leaves), an UpdraftPlus set and a `.wpress`. 10.54's import let them in through all six.
- **`test/outside-check.py`: what the site gives away to a stranger.** Run from a workstation against a site you run: headers, login, user names, leftover files, listings, old TLS and, on request, the lockout. A few dozen plain requests, nothing exploited or changed. It needs `--authorized`.
- The malware scan reads its list of matches on a descriptor of its own, so no command it runs along the way can swallow the rest.

## 10.56 — The checks on GitHub, and what the import calls spam

- **Fixed: GitHub's checks had failed on every release since 10.51, and 10.52's note that they pass again was wrong.** Three faults had been fixed; two were left.
  - `check-transfer-zip.py` compared the plugin's zip byte for byte with one it built. Compressed bytes depend on the zlib Python was built with, so on GitHub's machines the same source gave another zip. It compares the content, name, date and mode now.
  - The tests on real WordPress picked ports Linux also gives to outgoing connections, so a test database could find its port taken. All of them use 22000-30000 now.
  - `test-threats.sh` looked for the bare letters `DES` in full paths, and a random temporary folder name can hold them. It matches file names now.
  - `run-all-checks.sh` names every step that failed at the end. The zip check had printed its reason 2,600 lines above "CHECKS FAILED".
- **The import scan tells old spam traces from spam pages.** It reported 17 "spam page addresses" on a real import and advised deleting the articles. None existed: the addresses were left in an SEO plugin's index and in logs. An address counts as a page only if its slug is in the dump's posts or terms table. The rest are listed for review, with nothing to delete. If those tables cannot be found in the dump, nothing is called a leftover.
- **Fixed: tools that came with an upgrade had no short name.** The installer links `wasp-wp` to `wasp-wp.sh`; upgrades did not, so a VM built before 10.45 answered "not found" to a command WASP's own hint gave. The 10.56 step adds the missing names, and every upgrade does so from now on.
- **A failed Trivy database pre-seed says why.** It is tried three times, and the last error is in the install log. It had gone to `/dev/null`.
- **README and TODO name the current version, and a check holds them to it.** README said 10.48 and TODO 10.52 while the release was 10.55. README also called offsite copies and test restores open items; both exist and were proven on hardware.

## 10.55 — The import keeps out what its scan calls CRITICAL

- **Fixed: a backdoor the scan had named CRITICAL was imported into the live site.** The verdict said "quarantined at import, not copied into the site". That was true only of PHP in uploads and of renamed or obfuscated files outside plugins and themes. A file matched by signature inside a plugin or theme was copied with the rest. It happened on a real import, and `wp-malware-scan.sh full` found the file afterwards.
  - `apply` now moves every CRITICAL file in the findings record to the staging set's `quarantined/critical/`, with its path, and names each one. `--force` and `--no-remediate` do not change that.
  - The signatures then run again over what is left. Anything still critical stops the import before a file is copied. That also catches a file changed after the scan.
  - **Any site imported with `--force` by an earlier release should be scanned:** `wp-malware-scan.sh full`. Upgrade first: before 10.52 the signature scan could stop listing matches part way.
  - A signature match in a path with a space was recorded cut off at the space. The whole path is kept now.
- **Fixed: importing an SQL dump onto a VM with another address left the old one in the content.** `home` and `siteurl` were changed, but only a `.wpress` import rewrote posts, builder data and widgets. Every import does now, from the addresses in the dump itself: http and https, with and without www, plain and JSON-escaped. The number of changes is printed.
- **Fixed: remediation after an import acted on files that were fine.**
  - It quarantined Wordfence's and Gravity Forms' `.htaccess` files that turn PHP off. The scan had passed them since 10.52; the plan now uses the same test.
  - It called a plugin modified when wordpress.org's checksum list omits a file that is in wordpress.org's own download (Elementor 4.4.2). The repair now accepts a fresh download whose only difference from the list is such an extra file; a file whose checksum does not match is still refused. If the fresh copy is identical to the one flagged, it says so and remembers it until a file changes.
  - Hello Dolly as WordPress ships it differs from wordpress.org's copy in its header. It is compared with the pinned image's copy, comments aside. One whose code differs is replaced with that copy.
- `test-import-findings.sh` and `test-threats.sh` cover all of it, and the new cases fail on 10.54.

## 10.54 — The encoded-blob rule is linear; WPVulnerability answers are all read

- **Fixed: on 10.53 the import scan still sat at "Summary", now in the PHP-only pass.** The site's PHP was 13,531 files, 117 MB. One of them, Wordfence's `wp-content/wflogs/config-transient.php` (1.6 MB), holds a single long base64 run. The regex started again at every character inside such a run and ran each attempt to its end, so a run of n characters cost about n²/2 steps. On a test machine, that one file took 398 seconds.
  - The regex now counts 400 base64 characters from the start of a run only (the character before is not base64, or the run opens the file): one step per character, and the same files match. That file now takes under a second, and WordPress core as a whole 13 seconds.
  - Every other rule was timed against the same file and a 40 MB JavaScript bundle; none takes more than a second.
  - `test-malware-scan.sh` adds a PHP file with a 1.6 MB base64 run: scanned in under 20 s and reported. With 10.53's rule the test takes 398 s and fails.
- **Fixed: WPVulnerability "did not answer" for 15 components of one site, though it had answered every one.** For an entry with no CVSS score it sends `"impact": []`, and with one, `"impact": {"cvss": …}`. Reading `.impact.cvss` failed on the empty array, and that failure marked the whole component as unanswered. Akismet, Elementor, Yoast SEO, UpdraftPlus, Gravity Forms, Rank Math, CleanTalk, ManageWP Worker and others were never checked by this source, on imports and on every VM's daily scan, which reported INCOMPLETE.
  - The score is now read by its type; an entry without one is still reported.
  - Whatever decides whether an entry applies stays strict: a list or an operator of a shape the scanner does not know is still a failure, never "no vulnerabilities".
  - `test-vuln-scan.sh` serves entries with `"impact": []` and `"impact": "n/a"` beside a scored one. All are reported and the scan is complete. An `"operator": []` still makes it incomplete. The first four checks fail on the old parser.
- **Fixed: every Wordfence feed download left a `.hdr.<pid>` file in `/var/cache/wp-vulns`.** It was removed by a `RETURN` trap, which BusyBox's ash does not have, and `|| true` hid that. A wrapper removes it now, and files left by earlier runs (older than a day) go too. The test runs under BusyBox and fails with the old trap.

## 10.53 — The signature scan no longer stalls on a large site

- **Fixed: the import scan sat at "Structural checks … Summary" for more than half an hour on a 1.1 GB site.** The signature scan was running, at full CPU on both cores, inside one rule: `large_encoded_blob`. Its regex (400 or more base64 characters) has no fixed text for YARA to search for, so YARA tries it at every byte of every file. That is 285 seconds for WordPress core alone, and far longer for a site with large JavaScript bundles, images and fonts. More CPU would not have fixed it.
  - It was always that slow. Until 10.52 the output was cut at 200 lines (`| head -200`), which also stopped YARA early on a site with many matches. 10.52 removed that cut so no match goes unreported, and the cost showed.
  - The rule moved to `wp-malware-php.yar`, and YARA gets the list of PHP files only (`--scan-list`: .php, .php5 and the like, .phtml, .phar, .inc), which is what the rule describes: "A very long base64-looking string inside a PHP file". WordPress core's 2,072 PHP files take about a second.
  - Fonts and images no longer need exceptions in it (10.45, 10.52). An image or font that hides PHP is reported by `php_in_nonphp_extension` and the uploads rules.
  - `test-malware-scan.sh`: a 40 MB JavaScript bundle is scanned in under 20 seconds. With the rule over the whole tree, the test took 45 s and failed. The blob in a PHP file is still found.
  - Installed by stage 10 and by the upgrade (files.map).

## 10.52 — Live pulls past host firewalls; fewer false alarms at import

From the first live pull of a client site on a shared host.

- **A live pull gets past a web host's firewall.** `wp-import.sh pull` sent its POST requests with no body. Shared hosts often put ModSecurity in front of WordPress, and its core rule 920180 refuses a POST without a Content-Length with the web server's own 403, before WordPress sees it. The pull stopped at "Could not start the export:" with nothing after the colon, because it only read the plugin's JSON messages.
  - **`--host-firewall`** sends an empty body (Content-Length: 0) with every POST from the first request.
  - **Without the flag**, the first such refusal switches it on by itself: an HTML 403, 406 or 411 from the web server, not JSON from the plugin, is the sign. The refused request never reached WordPress, so it is sent again, and the output says so.
  - **A host that refuses even then is named as the cause**: "HTTP 403 from the web server, not WordPress (403 Forbidden)", what to ask the host to allow, and that the code was not used up (the plugin never saw it, so no wrong-code count either).
  - The plugin is unchanged (1.0.0); only the VM side changed.
  - `test-transfer-wordpress.sh` puts a stand-in for that firewall in front of the real WordPress: a POST without Content-Length gets Apache's 403 page. The pull gets past it, says so, and `--host-firewall` meets no refusal. A firewall refusing every POST is named, and the code is untouched. 46 cases; the pull fails without the fix.
- **Import scan: three CRITICALs that were not findings, and blocked the import without `--force`.**
  - **Wordfence's "code execution protection"** in `uploads/.htaccess`: `AddHandler cgi-script .php …` with `Options -ExecCGI` maps PHP to CGI precisely so that Apache refuses to run it. A CGI handler counts as protection only where the file turns ExecCGI off and never on.
  - **Gravity Forms' `uploads/gravity_forms/.htaccess`**: `SetHandler none`, `Options -ExecCGI`, `php_flag engine off`. An `Options` line that only subtracts no longer counts as an override (10.45 had dropped the `php_flag engine off` lines already).
  - **BackupBuddy's `uploads/pb_backupbuddy/index.php`, which is `<html></html>`.** PHP 7 and later run nothing before `<?`, so a small index.php with no open tag is a directory guard, like "Silence is golden".
  - What still counts: mapping a handler to PHP (with or without `Options -ExecCGI`), a CGI handler with ExecCGI on, ExecCGI turned off on one line and on again on another, and an index.php with HTML and then PHP. Tested, each of them, alongside the real files.
- **Signature scan: three SUSPECT groups that named the wrong thing.**
  - `php_in_nonphp_extension` ("PHP code inside a file that is not a .php file") named four "Silence is golden" index.php files. A .php file in uploads is the structural check's, which reports it precisely and passes the guards.
  - `htaccess_handler_injection` named Wordfence's protection; it now uses the same test as the structural check.
  - `large_encoded_blob` named three theme PNGs: editors keep a base64 thumbnail in an image's XMP metadata. An image counts only if it also holds `<?php`.
  - Skipped matches are counted in one line, not dropped silently.
- **Fixed: the signature scan could stop listing matches part way.** YARA ran with `-s`, which prints every matching string on a line of its own, and the output was cut at 200 lines. One long base64 run is hundreds of overlapping matches, so the list ended at the first such file, and every match after it went unreported with no word. One line per rule and file now, with a cap of 2000 that is announced when reached. The test that found it: an image with a blob and `<?php`, which was not reported.
- **Fixed: `wp-hardening.sh web-allow` and `web-deny` changed only the forward rule on a VM with a reverse proxy.** The input rule holds `WEB_CIDR` and the proxy, and the edit looked for `WEB_CIDR` alone. It found nothing, on every installed VM. The forward rule is the one that decides for the site's published port, so access worked, but the two rules disagreed. The input rule is now rewritten whole: the new list plus the proxy, once each. `test-firewall-reload.sh` runs both commands against lib/03's real ruleset with nft.
- **CI: 10.51's checks failed on GitHub, and pass again.**
  - The suite still listed `test-hive-role.sh`, which went to WASP-Hive, and reported it MISSING.
  - On the Alpine runner, `test-php-floor.sh` cut the validator's PHP check together with 10.49's Alpine release check. That check read the runner's own `/etc/alpine-release` and added a PASS after every PHP line, so every case failed there. The test now points it at nothing.
  - `test-busybox-run.sh`: Alpine 3.25's BusyBox tar refuses a hard link to an absolute path by itself, before WASP's check on what landed. Nothing was staged either way. The check is now tested with a link inside the archive, which every tar extracts; the absolute link passes if tar or the check refuses it and nothing is staged.
- **No client details in the tests.** `test-upgrade-from-old.sh` used a client's admin user name and login slug as fixture values since 10.48; they are now neutral.

## 10.51 — The WASP Hive moves to its own repository

- **The Hive is its own project, WASP-Hive**, with its own repository, releases and Proxmox installer. `hive/`, its tests (`test-hive.py`, `test-linkcheck.py`, `test-hive-role.sh`, `hive_fixtures.py`) and this installer's Hive role are removed from WASP in this release: a clean cut, nothing kept in two places.
  - **The installer builds WordPress VMs only.** The first question ("WordPress VM or WASP Hive?") is gone, and lib/01, lib/03, lib/06 and lib/07 lose their Hive branches. `WASP_ROLE=hive`, preset from habit, is refused with a pointer to WASP-Hive's installer rather than building a WordPress VM by surprise.
  - **The VM side stays here:** `wasp-hive-report.sh`, `wasp-egress.sh hive`, the join step at install (`WASP_HIVE_ENROLL`) and menu → Security → 24–26. A VM reports to a WASP-Hive Hive exactly as before; nothing changes on existing VMs or Hives.
  - **`docs/HIVE.md` is now the VM side's guide**: how a VM joins, how its report gets out, what it sends. The Hive's own guide (install, users, Wazuh, the compliance map, backups) is in WASP-Hive.
  - **`test/test-hive-report.sh` is the same file in both repositories.** Here it runs this reporter against a WASP-Hive checkout (`WASP_TEST_HIVE=…`) and says SKIPPED without one; WASP-Hive's CI runs it against public WASP on every push. 45 cases pass both ways.
  - **Signing:** the manifest covers `install.sh`, `lib/` and `payload/` (`check-manifest-coverage.py`, the CI signature job and `docs/SIGNING.md` agree). The release tools (kept with the key) sign and publish both projects; they tell them apart by `payload/` and `hive/`.
  - `test-firewall-reload.sh` keeps WordPress's ruleset and the 10.42 step's rewrite of an old Hive file (still shipped: it ran on Hives built by 10.41 and earlier); the Hive's own ruleset is tested in WASP-Hive.

## 10.50 — Pull a live site; post-quantum SSH; Schema 1 images refused

- **Live import: `wp-import.sh pull <https://old-site>` and the WASP Site Transfer plugin.** The old site runs a plugin (`payload/lib/wasp-transfer.php`, shipped as `wasp-transfer.zip`, `wp-import.sh plugin` says where it is). The VM drives it; the old host builds and the VM pulls.
  - The plugin does nothing until its administrator creates a code under Tools > WASP Transfer. The code lasts 24 hours and one transfer, only its SHA-256 is stored, it is compared in constant time, and ten wrong codes lock it. It travels in the `X-WASP-Transfer` header from a 0600 file on the VM, never in a URL or on a command line; `pull` asks for it without echoing it.
  - Plain HTTP is refused on both sides unless chosen (`--insecure-http` on the VM, a checkbox on the old site).
  - The export is built in steps of a few seconds (no host time limit is hit): the database in batches of 500 rows into one gzip stream (BLOBs as hex, NULLs kept, views left out), a list of the files, a tar of them (pax headers for long names) cut into 256 MB parts, then a SHA-256 for each part. A step that is cut off resumes; running `pull` again resumes the export.
  - The VM downloads each part with resume and checks it against the plugin's manifest; downloads are served only by manifest name.
  - Left out, and named: links, caches, other backup plugins' folders, files over 2 GB, unreadable files.
  - Afterwards the plugin deletes its export (a 128-bit random directory, refused to the web by `.htaccess` and `web.config`) and forgets the code; deactivating it does the same. `--keep-remote` keeps both.
  - The result is the pair `restore` already takes (10.30), `<host>-<time>-files.tar.gz` and `-db.sql.gz`; `--restore` runs it at once, with the same scan, findings and confirmation.
  - With egress filtering, the old host is opened in the proxy for the pull only (60 minutes, renewed while it runs) and closed at the end.
  - Menu: Import 9 and 10. `test/test-transfer-wordpress.sh` (41 cases, in CI on `wordpress:7.2-php8.5-apache`): the real plugin on real WordPress 7.2 and MariaDB, pulled by the real `wp-import.sh` in 2-second steps and 300 KB parts (581 of them): every file byte for byte, read by GNU and BusyBox tar; the dump imported into an empty MariaDB with quotes, a newline, Unicode and a BLOB with NUL bytes intact; the refusals (no code, wrong code, the code in a URL, plain HTTP, a name outside the manifest, the lockout); the resume; the clean-up. Also run with PHP 8.5 serving the old site: no deprecation. `test/check-transfer-zip.py` keeps the zip byte for byte the plugin.
- **Post-quantum SSH.** The installer pinned sshd's key exchange to sntrup761x25519 and curve25519; `mlkem768x25519-sha256`, the hybrid NIST standardised and OpenSSH 10's own default, was not offered. New VMs offer it first. Upgrade step 10.50 puts it first on an existing VM, keeps the rest of the line, checks the file with `sshd -t` first (an OpenSSH without ML-KEM keeps its file), keeps `sshd_config.pre-10.50` and reloads sshd (open sessions stay). `test/test-ssh-kex.sh`, with a real OpenSSH 9.6 refusing it as well.
- **Image manifests in Docker Schema 1 are refused (CVE-2026-111361).** For Schema 1, containers/image took the digest from an unverified signature header, so a registry could serve other layers under a trusted digest. `update.sh` refuses a Schema 1 answer with nothing pulled, never falling back to a tag pull; stage 02 stops the install the same way. Alpine 3.25's skopeo 1.25.2 carries the library fix too.
- **Fixed: "the registry has no such tag" never showed.** `update.sh` set the lookup's error in a subshell, so its caller always saw nothing and a mistyped tag became a long detour through a misleading scan failure. The reason now reaches the caller. `test/test-schema1.sh` covers both.

## 10.49 — Moving a VM to Alpine 3.25; the Proxmox notes kept up to date

- **`wasp-os-upgrade.sh` (new): Alpine 3.24 → 3.25 in place.** Alpine supports a release's community repository only until the next release, and Podman, crun, netavark, skopeo and the CrowdSec firewall bouncer come from it. New VMs have been built on 3.25 since 10.43; existing ones had no way across.
  - `check` changes nothing. It reads 3.25's package lists through a temporary repositories file and simulates `apk upgrade --available`, so a conflict shows before anything stops. A repositories line it does not understand stops it and is named. Edge lines are kept as they are.
  - Podman 6 (3.25) no longer reads BoltDB. `apply` migrates with `podman system migrate --migrate-db` first, with every container stopped, and checks every container is still there. Podman 5.8's own migration at boot has a known race, so it is not relied on. netavark is set to nftables where it was not (Podman 6 has no iptables driver).
  - `apply` prints the `qm snapshot` command for the VM and asks for `UPGRADE`: the snapshot is the way back. It keeps the repositories, world, package list and crontab; stops crond (the nightly `apk upgrade` must not run alongside) and the site, WordPress before MariaDB; upgrades; checks the release, Podman, and a kernel and initramfs in `/boot` that the boot loader names. It does not reboot without them.
  - A failure before the repositories change puts everything back and starts the site. A failure in `apk upgrade` leaves the site stopped, records it, and says to run it again or restore the snapshot.
  - After the reboot a one-time `/etc/local.d` script checks the release, that the kernel running is the one installed, Podman's database, the four containers, WASP's and netavark's firewall tables and `wp-health-check.sh`; records the result (`status`), emails it, sends an event, and removes itself.
  - Menu: Updates 27–29. `validate-wordpress.sh` warns while a VM is on 3.24. `test/test-os-upgrade.sh`: 24 cases under the host shell and BusyBox.
  - **Proven on a clone of a field VM** (built 10.4 from the 3.24.1 cloud image; linux-lts and linux-virt both installed, apk-tools 3), 2026-12-20, on Proxmox with its network moved to a spare address: `check` listed 297 package changes and no conflicts; `apply --reboot` came back on Alpine 3.25.1, kernel 7.3.10-lts, Podman 6.2.1 and netavark 2.1, with the after-reboot check `RESULT ok` on every line; `validate-wordpress.sh` passed 56 checks (its three failures were the clone's crontab, emptied for the test); a Proxmox snapshot froze and thawed the guest filesystem through the upgraded guest agent. Found there and fixed before release: with both kernels installed the tool now checks the one running, and reads versions from `apk info -v` without a name (apk-tools 3 prints the description for `apk info -v <name>`).
- **`wasp-pve-notes.sh` (new): the Proxmox notes.** The installer writes the build, Alpine release and install date into the VM's notes on the host; nothing changed them afterwards, so an upgraded VM still showed the build it was installed with. The VM holds no Proxmox credential, so the tool prints one command for the host. It reads the notes with `pvesh`, sets the Build line and the Alpine release, adds or replaces one Upgraded line, keeps every other line, and writes nothing if the notes cannot be read. The installer now records the VM's Proxmox ID (`PVE_VMID`); an older VM names it (`wasp-pve-notes.sh 500`). Menu: Updates 30. `wasp-upgrade.sh` mentions it after each upgrade. `test/test-pve-notes.sh`: 17 cases.
- **PHP below the 17 December 2026 releases is flagged.** PHP 8.6.1, 8.5.14, 8.4.29, 8.3.38 and 8.2.37 fix 15 CVEs, five critical, two in the Apache module the image serves through (neither set up by WASP). `validate-wordpress.sh` warns below them, after the CVE-2026-109618/109619 check, and knows the 8.6 branch. `test/test-php-floor.sh`.
- **The Trivy gate argues only findings that have a fix.** `update.sh` stopped every image whose scan had a HIGH or CRITICAL finding and asked for an exception, including the Debian findings no one can fix yet (146 on one update). A second scan with `--ignore-unfixed` now separates them: with nothing fixable, the findings are reported and the update goes on; otherwise the exception lists only the fixable IDs. `test/test-trivy-gate.sh`.
- **Trivy: the pinned, verified download comes first in `update.sh` too.** Stage 10 has preferred it since 10.36, but `update.sh` still tried edge/testing first, so a VM that lost Trivy got whatever edge carried. edge/testing is now the fallback for a first install, and says it is not the pinned version. `test/test-trivy-refresh.sh` has two new cases that fail on the old order.
- **Upgrade step 10.49.** Records the Trivy version and checksum anchor where `pinned.env` lacks them (VMs whose Trivy came from apk before 10.36); downloads nothing. Says when the Trivy in use is apk's, when the VM is on Alpine 3.24, and how to update the Proxmox notes.
- **CI on Alpine.** The job installs `tar`, `perl` and `util-linux-misc` (GNU tar, the egress test's perl, `script`), and two `test-fail-closed.sh` patterns no longer use `\${`, which musl's `grep -E` rejects.
- **No client names.** 10.48's CHANGELOG and two comments named a client site; they now say "a client VM".

## 10.48 — Upgrades no longer empty root's crontab; the installer opens with the seal

- **The bug.** Every `wasp-upgrade.sh` up to 10.47 rewrote `/etc/crontabs/root` with `awk 'NR == FNR { d[$0] = 1; next } !($0 in d)' cron.del crontab`. When an upgrade retired no cron line, `cron.del` was empty, awk read the crontab itself as the delete list, and the new crontab held only the lines that upgrade added. Gone, with nothing said: the nightly database backup, wp-cron, the malware and vulnerability scans, the alert watchers and the operator's own jobs. `test-upgrade.sh` never saw it, because its VM always had a retired line to remove.
- **Found by a new test, `test/test-upgrade-from-old.sh`.** It lays out a VM the way an old release's installer left it, and upgrades it with that VM's own upgrade tool, which is what runs in the field:
  - the old release comes from `WASP_TEST_FROM`; CI takes 10.26 from the repository's history;
  - the VM has the old staged payload and stages, tools, mu-plugins with their placeholders filled, cron lines and `vars.sh`;
  - its `wp-container` service is rendered from the old stage 07, with and without the proxy mount; its `registries.conf` is the old v1 file, and `wp-config.php.pre-inject` sits in the web root.
  - Checked afterwards: every step after the old release ran once, in order, and none failed; the service creates WordPress through `wasp-wp-run.sh` and waits for WordPress's own database connection; `registries.conf` is in Podman 6's format; the installer's config copy has left the web root; the event log exists; every tool is installed byte for byte and executable; the mu-plugins keep the VM's settings; cron is whole; a second apply changes nothing; and the new tool finds nothing left to do.
  - From 10.26 it found the emptied crontab; with the fix, all 32 checks pass. The step is also run alone on a crontab holding the cron file twice: each job once, comments as they were, the old crontab kept, and nothing to do the second time (37 checks in all).
- **The fix.** The tool now uses `FILENAME == ARGV[1]`, which is right when the first file is empty, in BusyBox awk, mawk and gawk alike. The same change is made in its five other two-file comparisons and in `wp-plugins.sh`'s update report. `test/check-awk-two-file.py` refuses the old idiom anywhere WASP ships.
- **The repair: upgrade step 10.48.** A VM upgraded by a tool older than this one runs that tool's cron step first, so the step repairs what it may just have done, or what an earlier upgrade did:
  - every line this release's cron file ships comes back, unless the same command is there with another schedule;
  - the lines the crontab held before come back too (from the newest upgrade backup that holds a fuller crontab), unless retired;
  - a job listed more than once is left once. On a client VM (10.26) the whole cron file was installed twice, comments and all, so every job ran twice: hand-pasted upgrade blocks from before 10.18 appended it again;
  - nothing else present is removed, and the previous crontab is kept as `root.bak-10.48`.
- **The installer opens with the WASP seal.** `lib/logo.sh` draws `docs/wasp-seal.png` in half blocks:
  - "IRONVEIL SYSTEMS" and "WASP" are written in real characters over the seal's banner and plate;
  - beside it are the wordmark (an amber A), the subtitle and the build;
  - under it are the links to support WASP (`https://ko-fi.com/ironveilsystems`) and to `https://ironveil.systems`, which both install summaries also end with.
  - It uses 24-bit colour where the terminal says so, and 256 colours otherwise. Every line fits 79 columns.
  - A plain title and the two links are printed instead when output is not a terminal (install logs), `NO_COLOR` is set, `TERM` is dumb, the terminal is under 80 columns, the locale is not UTF-8, or `WASP_NO_LOGO=1`. `test/test-logo.sh` checks both.

## 10.47 — CI tests WASP's PHP on the PHP production runs

- **Why.** Production has run WASP's PHP on PHP 8.5 since 10.36: the mu-plugins in `wordpress:7.2-php8.5-apache`. CI ran it on Ubuntu's PHP 8.3, whose `php.ini` hides deprecations, and the suite's lint threw `php -l`'s output away and looked only at the exit code, which is 0 for a file that is deprecated but still parses. A break only PHP 8.5 reports would have passed every check; the only 8.5 run was a manual one before each release.
- **The real-WordPress job runs in the production image.** It runs inside `wordpress:7.2-php8.5-apache`, the tag a VM pulls, so the PHP under test is that image's own build with its own extensions, and again in the `php8.4` and `php8.3` images. 8.4 is what VMs built before 10.36 keep until `update.sh wp` moves them, and an upgrade still lands new mu-plugins on it. The job prints the PHP version it ran, and fails if the image carries another PHP than its name says.
- **`test/test-php-compat.sh` (new).**
  - Lints every PHP file a release ships with every error level on. A parse error, or any deprecation, warning or notice the compiler reports, fails it.
  - Runs every PHP test (`test/*.php`) with every error level logged, and fails on its exit code or on anything raised in WASP's code.
  - `--log FILE` checks a PHP error log written while other tests ran. A line from a file WASP ships, or from code its tools pass to `wp eval`, fails it. WordPress's and wp-cli's own are listed and counted, not failed.
  - Each check is shown failing first: a known deprecation that `php -l` passes, and a log line from a WASP file.
  - `test/run-all-checks.sh` runs it, so every suite run, on any PHP, gets it.
- **Every PHP error during the WordPress tests is recorded and checked.** `test/php-error-recorder.php`, loaded with `auto_prepend_file` from the image's own ini directory, writes every deprecation, warning and notice to one file and changes nothing else. It is loaded even by processes started with a cleared environment. Moving PHP's `error_log` instead was tried first: it took away the output several tests read, and the AppSec and downloads tests failed. The CI ini also empties the image's `error_log = /dev/stderr`: PHP opens that as a second handle on a test's redirected log, and lines written through the two overwrite each other. CI proves the recorder is running before anything relies on it, since an empty log from a recorder that never started would read as clean. The log is checked after the tests, pass or fail.
- **The PHP inside the shell scripts is linted too.** `test/extract-embedded-php.py` cuts out the 26 `php -r`, `wp eval` and heredoc blocks; `test-php-compat.sh` lints each with every level on.
- **Found and fixed: seven reads of `$http_response_header`.** PHP 8.5 deprecates the variable (PHP 9 removes it), and reports a plain read while compiling, before the block's own `error_reporting(0)` runs. The health check, `validate-wordpress.sh`'s page checks, the security headers and embeds checks (`wp-hardening.sh`), the egress probe, the heartbeat and stage 10's check now read `http_get_last_response_headers()` (PHP 8.4+), and `$http_response_header` through `??` only on older PHP, which 8.5 does not report. On a VM nothing visible changes: the image hides deprecations and the blocks discard stderr. It showed under a PHP with no ini, where the deprecation went to standard output: `update.sh wp`'s health check under BusyBox then read it as the HTTP response and failed 5 cases. When the variable is removed (planned for PHP 9), these checks would have seen no response at all and reported every site down.
- **The Alpine job runs Alpine 3.25 and PHP 8.5.** That is what a VM is built on (10.43), instead of 3.20 and PHP 8.3. It still does not gate.
- **Result.** The whole suite under PHP 8.5.14, built from `php-src`, with the image's error settings and the recorder: nothing raised by WASP's code. `test-php-compat.sh` under PHP 8.3: the same.
- **Not yet run.** The first run in GitHub's job containers.

## 10.46 — A second Wordfence token for the production feed

- **Why.** With `WORDFENCE_FEED=both` one token fetched the scanner feed and then, after 60 seconds, the 100 MB production feed. The second request is the one Wordfence tends to refuse (429), and when the scanner request was refused the production feed was skipped for the run. The production feed's full records (descriptions, CVSS vectors, patched versions) were the part most often missing.
- **What.** An optional second token, `WORDFENCE_API_KEY_2` in `/etc/wp-install/vuln-sources.conf`, fetches the production feed when the feed is `both`: no 60-second wait, and tried even when the scanner request was refused. If Wordfence rejects it outright (401/403), it is named, with how to replace or remove it, and the production feed is fetched with the first token 60 seconds later, as before. The first token and the other feed choices are unchanged.
- **Where.** After `both` is chosen, the installer asks one token or two: *1) use the primary token for both feeds* (the default; most sites need only one) or *2) use two separate Wordfence tokens*, and asks for the second only on 2 (nothing entered, or the first token again, falls back to one). On a VM: `wp-plugins.sh set-key wordfence2 <token>`, `set-key wordfence2 none` to remove it; `vuln-sources` says whether it is in use. It reaches the VM in `vars.sh`, is stored 0600 beside the first, and `wasp-capture.sh` redacts it.
- **Caveat.** Wordfence does not say whether its limit counts per token or per account, so a second token from the same account may not avoid the 429. Hold only tokens its terms allow, and keep each confidential.
- **Tests.** `test-vuln-scan.sh` grows to 143 cases: which token fetched which feed (a stand-in curl records it), no wait, the first token refused, the second rejected and the fallback, one token unchanged, `set-key wordfence2`, and the installer's questions with scripted answers.

## 10.45 — Fixes from the first 10.44 install, and a backup job at install

From the first real install of 10.44: Alpine 3.25, Podman 6.2, a site behind NPMplus with GeoIP and upstream CrowdSec enforcement, and an UpdraftPlus import. Each fault below was seen on that VM; its workaround there is what the fix replaces.

- **One definition of the WordPress container.** Rotating the database password removed the container and had the `wp-container` service create it again, and the site stayed down. The service's own `podman run` ended early on every VM with a reverse proxy: the remoteip mount was spliced into a heredoc as `'\\<newline>'`, so the run line ended in a doubled backslash, podman ran with no image ("requires at least 1 arg") and the next line ran as a command ("-v: not found"). Its output went to `/dev/null` and `eend` reported the network-connect line, so OpenRC said it was running. Once fixed by hand, the rebuilt container had the GeoIP image but none of GeoIP's three mounts, so country filtering was off. The container is now created in one place, `wasp-wp-run.sh`, by stage 06, the service, `wp-geoip-setup.sh` and `update.sh`; it shows podman's error and returns its status, and mounts GeoIP's files only for the GeoIP image. The upgrade rewrites an existing service (previous file: `wp-container.bak-10.45`). `test-wp-run.sh` runs the 10.44 service as a proxied GeoIP VM had it, shows the field failure, upgrades it and checks the result.
- **A copy of `wp-config.php` with the database password, in the web root.** Stage 06 kept `wp-config.php.pre-inject` beside the original when it repaired missing defines; Apache's wp-config rule did not match the name (the 8G rules did refuse any address containing `wp-config.php`). The copy now goes to `/etc/wp-install/` (0600), the rule refuses every `wp-config*` name, and the upgrade moves an existing copy and suggests `wp-rotate-secrets.sh db`.
- **Podman 6 refuses the old `registries.conf`.** Stage 02 wrote the v1 format; every pull failed ("must be in v2 format"). It is written as `unqualified-search-registries`, and the upgrade rewrites the file where it is exactly as WASP wrote it.
- **The guest's `/etc` was 0750.** `install.sh`'s `umask 027` reached the image builder: `/etc` 0750, `/etc/passwd` 0640, so only root could resolve a name (`scp: unknown user 1000`) and chrony could not read `resolv.conf`. The builder runs under `umask 022`; the files `lib/05` writes for the guest are 0644; `lib/07` refuses an image whose system directories or account files others cannot read; CI builds under 027 and logs in as an ordinary user.
- **First boot.** The clock sync (`chronyd -q`) had no limit and hung while chrony could not resolve a server; it now has 20 seconds a server and says when the clock is left unset. The installer ran in the foreground of OpenRC's `local` service, so the consoles showed no login prompt for the whole install; it runs in the background, with a lock in `/run`.
- **Stage 10 and the banner.** "Port 80 listening" asked netstat, and Podman 6 holds no listener; it asks Podman whether port 80 is published. The bouncer check failed every upstream-enforcement VM; there, no local bouncer is the pass. The banner said ENROLLED over a failed CrowdSec enrolment, printed `<run: ip addr ...>` instead of an address (BusyBox's `hostname` has no `-I`), and its hand-padded right border drifted; it now reports enrolment as it went, shows the site's address (the VM's when there is no domain) and has no right border on content lines.
- **Alerts went to the client's domain.** With no operator address given, alerts defaulted to the relay login, which was an address on the site's own domain. That is never the default now, and the install summary says who gets alerts, or that nobody does.
- **Import false alarms.** WPForms' `uploads/wpforms/.htaccess`, which turns PHP *off*, was CRITICAL; lines that disarm PHP are no longer an override. The cron check matched any URL after `'cron'` on the same INSERT line (the site's own address); it tests the cron value, quote-aware. Font files matched `large_encoded_blob`. Five "links in the site's content" were spam comments Akismet had caught; comments are counted apart, as a review item with the command that empties the spam queue. `apply` kept the source host's world-writable modes in plugins and themes; nothing imported is writable by others now. A plugin's stylesheet at the top of wp-content (TablePress's) is imported; PHP there is not, and is named.
- **`wp-links.sh clean --links` ran out of memory** (256 MB, in `class-wpdb.php`) on a site with WooCommerce orders and Smush data; posts, meta and settings are read a few hundred rows at a time.
- **New: `wasp-wp`** — wp-cli against the site in one command, instead of a podman line pasted from the runbook into a root shell. Recorded in the event log with the command and subcommand only.
- **New: `wasp-users.sh add <login> <email> [--role]`** — an account with a password nobody knows and a one-time link to set it; `account.created` in the event log.
- **New: the installer puts the VM in a Proxmox backup job.** It lists the host's jobs (`pvesh`, read with Perl's JSON::PP), asks which, adds the VM once it exists and reads the job back, and the VM records the job (`wasp-offsite-backup.sh proxmox`) at the end of its install. Jobs for every VM, by pool, or excluding the VM are left alone and named. No job is a choice the summary shows. Presettable: `WASP_PVE_BACKUP_JOB`, `WASP_PVE_BACKUP_OFFSITE`.
- **Smaller.** `validate-wordpress.sh` prints this release's note only (it carried every release back to 10.12). `embeds add` and `remove` say when nothing changes instead of "the header already matches" and a restart.
- **Tests.** New: `test-wp-run.sh` (33), `test-field-fixes.sh` (22), `test-proxmox-backup.sh` (28). Grown: the malware scan (WPForms, fonts), the UpdraftPlus import (the field case: cron, comments, stylesheet, modes), the users test (`add`), the embeds test, the image test (umask, modes), the links cleaner (run in batches of two).
- **Still to do**: why the Trivy database pre-seed failed on that install; an install on a Proxmox host with this release.

## 10.44 — The built image, reviewed

From a review of 10.43, which asked eight questions. Each was checked against the code; five led to changes.

- **Verified is not reproducible (the review's main point).** Alpine's signatures prove a package is Alpine's; they do not make a rebuild match. The same branch built later has newer point releases, and each build has its own filesystem UUID and timestamps. So each VM now carries `/etc/wp-install/base-image.txt`, written by `lib/04` into the disk before first boot: the exact release and branch, the mirror and `/etc/apk/repositories`, every package with its version (from apk's own database in the image), the builder's version, commit and sha256, its options, each signing key's sha256, and the sha256 of the image as it left the builder (taken by `lib/02` before WASP adds anything). The Proxmox notes point to it. It is written once; first boot's upgrade moves packages on, and `apk info -v` shows what runs now.
- **The trust anchor no longer depends on the host.** The builder uses `/etc/apk/keys` on the build host when that directory exists, and only otherwise the keys embedded in it. It is now always given `--keys-dir lib/vendor/alpine-keys`: Alpine's five public keys, written out of the script's own block and checked against it by the test, covered by the signed manifest.
- **Overrides are narrowed.** `WASP_ALPINE_BRANCH` was any `v3.N`, which includes branches the mirror still serves long after support ended. It must now be a release WASP has been tested on (v3.25, v3.24). `WASP_ALPINE_MIRROR` must be an `https://` URL with nothing but URL characters: packages are signature-checked either way, but plain HTTP would let someone on the path serve an older, still validly signed index. Both are checked in preflight and again in the build function, which runs nothing when either is refused.
- **Interrupted builds.** The builder already unmounts and disconnects its nbd device on failure or Ctrl-C. The work image in `/tmp`, the VM's whole disk, was left behind by an interrupted build or an install that stopped later; the installer's exit handler now deletes it whenever it is still there (`lib/07` removes it after import on success).
- **CI boots the image the way Proxmox would.** The `base-image` job now uses an i440fx machine with SeaBIOS, the disk on a virtio-scsi controller (as WASP's `scsihw virtio-scsi-single`), and a virtio NIC; 10.43 booted it from a virtio-blk disk with no network. It writes a DHCP interface and a test key into the image from outside, as `lib/05` writes WASP's, then checks the serial login, the network, sshd accepting the key, the release and kernel over SSH, the build record's contents, that the image trusts only WASP's keys, and that the record lists exactly the packages apk has installed. WASP's own network and SSH settings still need a Proxmox install to test.
- **No change needed.**
  - *Supply chain*: the static apk is checked against a pinned SHA-256, every package and index against Alpine's keys, and the builder itself is in the signed manifest; nothing else is downloaded.
  - *The extra upstream fix*: one line (`dda7771`). 0.13.4's exit handler ended in `exit 0`, so a failed build reported success; the fix lets the failure through, which `lib/02` relies on. `lib/vendor/README.md` now explains it.
  - *Disk layout*: ext4 is created at the VM's full size, so there is nothing to grow on first boot, and with no partition table a disk enlarged later in Proxmox needs only `resize2fs`.
- **Tests.** `test-alpine-image.sh` grows to 51 cases (the keys, the branch and mirror checks, the record from a stand-in image root, the exit handler).
- **Still to do**: CI's first run of `base-image`, and `install.sh` on a Proxmox host.

## 10.43 — New VMs run Alpine 3.25, built from Alpine's packages

Alpine 3.25 came out on 3 December 2026, and Alpine supports a release's community repository only until the next one, about six months. WASP's container stack lives there: Podman, crun, skopeo and the CrowdSec firewall bouncer. Every WASP VM was on 3.24, and new ones could not start on anything newer, because WASP built from Alpine's x86_64 BIOS cloud image and Alpine published none after 3.24.1 (3.24.4 and 3.25 boot with Limine only).

- **The image is built, not downloaded.** `lib/02` now builds each VM's disk from Alpine's package repositories with `alpine-make-vm-image`, Alpine's own tool, vendored unchanged in `lib/vendor/` at commit `f6af120` (0.13.4 plus one fix), with its MIT licence and a README recording its sha256. Nothing is fetched and run as a script at install time; the file is in the signed manifest like WASP's own code.
- **One set of options.** `lib/alpine-image.sh` holds them, for install.sh and CI alike: Alpine 3.25, qcow2 at the VM's full disk size, the `linux-lts` kernel, extlinux for BIOS boot (Proxmox's SeaBIOS), a serial console on ttyS0, ext4 with no partition table, plus openssh, chrony, qemu-guest-agent, doas, e2fsprogs, busybox-openrc and ca-certificates. No cloud-init, which WASP only ever switched off.
- **Verified package by package.** apk checks every package against Alpine's signing keys, embedded in the vendored script, as it installs it; on a Proxmox host the static apk it uses is checked against a pinned SHA-256 first. Before, the whole image was checked against a SHA-512 downloaded from the same server as the image. A refused package, or a mirror that does not answer, stops the build before any VM exists, and the installer prints the end of the build log.
- **One reboot fewer.** The image boots `linux-lts`, so Stage 1 finds the kernel already right instead of installing it and rebooting.
- **Preflight.** The host must have `rsync`, `sfdisk` and `mkfs.ext4` (all on a stock Proxmox host) and reach the branch on Alpine's mirror; each is checked before the first prompt is answered. `lib/04` reads the exact point release from the built image for the VM's notes and summary.
- **Another release for one install.** `WASP_ALPINE_BRANCH=v3.24 ./install.sh` builds what earlier releases built, if 3.25 ever needs to be stepped back from. Only a release branch name is accepted.
- **Existing VMs** stay on 3.24. Moving them in place is the next step (`TODO.md`).
- **Tests.** `test-alpine-image.sh` (33 cases) checks the options, lib/02's success and failure paths against a stand-in tool, the branch check, lib/04's release read and the vendored file's checksum. A new CI job, `base-image`, builds the real image with the same function and boots it under QEMU's SeaBIOS to a login prompt on the serial console, checking for Alpine 3.25 and linux-lts. Upstream's own CI built x86_64 BIOS and UEFI images of 3.25 with this commit.
- **Still to do on hardware**: `install.sh` on a Proxmox host through both install stages on 3.25's new versions: Podman 6.2 (which drops iptables and BoltDB; WASP already uses nftables, cgroup v2 and SQLite, and 10.42 keeps netavark's tables across firewall reloads), netavark and aardvark-dns 2.1, kernel 7.3, BusyBox 1.38.

## 10.42 — A firewall reload replaces WASP's table only

From the 10.39 review, which called it release-blocking. Checked against the code and reproduced in a network namespace first.

- **The defect.** `/etc/nftables.nft` began with `flush ruleset`. That removes every table in the kernel, not just WASP's `inet filter`: Podman's (netavark's NAT and forwarding for the containers, or iptables-nft's tables) and the CrowdSec bouncer's (its ban set). Each reload of the file therefore took them too: `wp-hardening.sh web-allow`/`web-deny`, `smtp-repin`, or `nft -f` by hand. Container traffic could stop and every active ban vanished until each component happened to re-add its own.
- **The fix.** The file now opens with `table inet filter` then `delete table inet filter`, then defines the table. `table` creates it if missing, so the delete always has one to remove, and `nft -f` applies the whole file as one transaction: there is no moment without WASP's table, and no other table is touched. The Hive's file (written by `install.sh` and `install-hive.sh`) does the same for `table inet hive`.
- **VMs built before 10.42.** The `10.42` upgrade step rewrites the file a VM already has the same way, keeps the old one as `nftables.nft.pre-10.42`, keeps its mode, and checks the result with `nft -c` (a result nft refuses puts the old file back and says so). It does not reload: the rules in the kernel are already right. A file with no WASP table is left alone.
- **No more restart advice.** Stopping Alpine's `nftables` service flushes the whole ruleset, so `rc-service nftables restart` has the same effect as the old file. `validate-wordpress.sh` suggested it in two places; it now suggests `nft -c -f /etc/nftables.nft && nft -f /etc/nftables.nft`. The README says why.
- **Tests.** `test-firewall-reload.sh` loads the ruleset `lib/03` really generates (WordPress and Hive) into a private network namespace that already holds stand-ins for netavark, iptables-nft's `ip nat` and the CrowdSec bouncer's table with a banned address, loads it again, and checks those tables and the ban survive and WASP's rules are replaced, not doubled. It shows the old file removing them, so the test can see the defect, and runs the upgrade step on old WordPress and Hive files under the host shell and BusyBox. 34 cases, about a second. Putting `flush ruleset` back, in the generator or in the upgrade step, fails it.
- **Still to do on a VM**: the upgrade on a field VM, then `nft list tables` before and after `doas wp-hardening.sh web-allow`, with the site still answering and `cscli decisions list` matching the bouncer's set.

## 10.41 — The candidate's database account, checked end to end

From a second review asking six things of 10.40. Each was checked against the code first; four were not yet true.

- **Production's login through another path.** The env file was clean, but the candidate mounts the live docroot. A `wp-config.php` that sets its own `DB_USER`/`DB_PASSWORD`, or the production password left in any file there (a config backup, a migration note), would have handed it over. Both are looked for before the candidate starts (text-sized files; the password goes to grep from a 0600 file, never on a command line); either stops the update and names the files, never the password.
- **Off every command line.** The candidate's own password was passed as `podman run -e`, and the `CREATE USER` statement carrying it as an argument to `podman exec`: both on the host's process list while they ran. Its login now goes in its 0600 env file, and every root statement goes to MariaDB on stdin.
- **Bound to the candidate, shown.** After the candidate proves its account reads and is refused a write, production's container (a different address on `wp-db`) tries the same login, password on stdin, and must be refused (MariaDB's 1045). If it is let in, the update stops.
- **Killed outright.** `kill -9`, the OOM killer or a power cut runs no handler. The next run, holding the lock, now removes any `wp_cand_*` account and leftover env file before it makes its own, and `update.sh candidate-sweep` does the same daily from cron (skipping while an update holds the lock). Accounts it removes are reported and sent as an event.
- **Earlier updates left an account every time.** Before 10.40, every `update.sh wp` that reached its candidate left a `wp_cand_<pid>@'%'` account (SELECT-only, a random password nobody saw). The `10.41` upgrade step runs the sweep once, so they go at the upgrade rather than the next morning.
- **A failed drop is reported.** The drop is confirmed by asking MariaDB, not assumed. If the account cannot be confirmed gone: a ✗ on stderr, an `update.candidate_account` event (`result=left`), and exit 5 even though the update itself finished; the sweep retries it. A failing `DROP` under `set -e` no longer aborts the cleanup.
- **The override cannot stick.** `CANDIDATE_DB_READONLY` was an environment variable, so a root profile, `vars.sh` or `pinned.env` could have set it for every run. It is no longer read (a warning says so). Production's login is only `update.sh wp <tag> --candidate-production-login`: that run's own argument, confirmed at a terminal (refused with no one to answer), announced, and an event (`result=override`). `update.sh all` never passes it.
- **`wp-health-check.sh` on PHP 8.** Since PHP 8.1 a refused login makes `new mysqli()` throw; the probe ended with no output and the check said "PHP/mysqli unavailable" instead of "connection failed". It now turns mysqli's exceptions off and reports the refused login. (Found by the new test.)
- **Tests: the real script.** `test-update-wp-e2e.sh` replaces 10.40's `test-update-candidate.sh`, which re-created `do_wp_update`'s order in a driver. It runs `payload/bin/update.sh` itself, `update.sh wp <tag>` from its own dispatcher through the candidate, `wp-health-check.sh`, the cutover and `pinned.env`. It runs inside a private mount namespace, so the system paths are scratch copies, against a real MariaDB, under the host shell and BusyBox. 43 cases:
  - the good path, with the account bound to the candidate during the check and nothing left after;
  - the candidate's env and podman's command lines;
  - a broken root login, a `wp-config.php` login, a stray password, a wrong address, an account production can use, a refused grant, an account that can write;
  - a failed candidate; TERM; Ctrl-C;
  - `kill -9` of the update and of its parent wrapper; the sweep;
  - a drop that fails; the override refused and confirmed; persistence attempts.

  Breaking the address binding, the sweep or the exit 5 on purpose each fails it. About 80 seconds.
- **Still to do on a VM**: one real `update.sh wp` (the account bound to the candidate's wp-db address during the check, gone after; production's container refused), and the upgrade's sweep on a VM that has run updates before 10.40.

## 10.40 — The update candidate's read-only database account fails closed

From an outside review of the candidate's database account; every finding checked against the code and reproduced under BusyBox before it was fixed.

- **Fails closed.** With `CANDIDATE_DB_READONLY=1`, the default, the candidate reaches the live database only through its temporary SELECT-only account. Before, a MariaDB root login that did not work skipped the account without a word and the candidate ran on production's login; a refused grant did the same with a warning. Now either stops the update before the candidate starts, production untouched, and says how to choose otherwise. Production's login only with `CANDIDATE_DB_READONLY=0`, announced.
- **Proven before use.** Once the candidate is on `wp-db`, its own PHP, with its own login, must read the database and be refused a write (`DELETE … WHERE 1 = 0` on one of its tables), or the update stops. A login that can write is caught.
- **Bound to the candidate.** The account was `'wp_cand_<pid>'@'%'`; it is now made for the candidate's own address on `wp-db`, after it joins, so nothing else on the network can use it. A candidate that cannot join `wp-db` stops the update instead of running on.
- **Production's login never enters the candidate.** It gets its own 0600 env file with the `WORDPRESS_*` values minus the database user and password (and so never the root password from a pre-10.10 single env file).
- **The right database.** The grant named `${WORDPRESS_DB_NAME:-wordpress}`, a variable `update.sh` never set, so it relied on the database being called `wordpress`, as every install so far makes it. It reads the name from the env file now, so a renamed database would not leave the candidate unable to read.
- **One exit handler.** The lock and the account had two traps on the same signals, and the account's replaced the lock's: the lock was never removed (the next run cleared it as stale), and the handler ran after `do_wp_update` returned, when its `local` account name no longer existed, so **the account was left in MariaDB after every successful update and every failed validation**. An INT handler that did not exit also meant **Ctrl-C did not stop an update**. Now one idempotent handler removes both, INT and TERM exit (130, 143), the state it needs is global, and every way out of `do_wp_update` once the account exists drops it explicitly.
- **Said plainly.** A healthy candidate's message adds that a schema upgrade is not tested. The README's opening note, `update.sh wp`, Known Limitations (write isolation yes, data isolation no, migrations no) and the Self-Test section say what the account does and does not do; the update diagram has the new stops. An opt-in mode with a restored copy, for data separation and migration testing, is an open item.
- **Tests.** `test-update-candidate.sh`: update.sh's own functions, as written, against a real MariaDB that resolves no names, as the official image does, under the host shell and BusyBox: the account bound and proven, the env file, root login refused, an account bound elsewhere really refused, the grant refused, a login that can write, the opt-out, an exit that forgot to drop, TERM, Ctrl-C; and do_wp_update's every way out. Breaking Ctrl-C or the success path's drop on purpose fails it. CI installs mariadb-server.
- **Still to do on a VM**: one real `update.sh wp`, and one with MariaDB's root login broken on purpose (`TODO.md`).

## 10.39 — Search engines without an SEO plugin

- **Per page** (`11-wasp-seo.php`): a "Search & sharing" box in the editor for the title and description in search results and the "keep out of search results" choice. Stored only where it differs from what an old plugin said; nonce and capability checked; tags stripped.
- **Carried over** from Yoast, Rank Math, All in One SEO (its table and its older post fields) and SEOPress: titles, descriptions, noindex, the front page's, categories', and the separator. Their placeholders are expanded (`%%title%% %%sep%% %%sitename%%`, `%title%`, `#post_title #separator_sa #site_title`...); unknown ones are dropped. Nothing is copied. WASP's own field wins. While any of them is active, WASP outputs nothing.
- **In `<head>`**: the description; Open Graph and X card tags with the featured image (its size), a share image, or the site icon; JSON-LD for the business and the site on the front page, and BlogPosting on posts, encoded so no field can close the script tag.
- **Hygiene**: noindex from any source also leaves the sitemap; date archives noindex; attachment pages 301 to the file; `sitemap_index.xml`, `post-sitemap.xml` and the like 301 to `/wp-sitemap.xml`.
- **`wasp-seo.sh`**: `check` (daily, emailed when the site is hidden from search engines, state for the Hive), `indexing on|off`, `business set|show|clear` (every field checked first; asks at a terminal), `share-image`, `home`, `separator`, `attachment-pages`, `redirect add|gone|remove|list|import|apply`, `switch` (redirects over, SEO and redirect plugins deactivated, never deleted).
- **Redirects in Apache**: a block of `wp-security.conf` the tool owns, written in place, `apache2ctl -t` before use and the old file back on refusal, graceful reload. Any case, trailing slash optional, query string carried on; WordPress's own addresses, the login slug and unsafe characters refused; loops refused, chains warned.
- **Import**: `wp-import.sh` runs the check at the end.
- **Upgrade**: the `10.39` step prints the choices; a site with an SEO plugin is unchanged until `switch`. The daily cron line arrives with the upgrade.
- **Hive**: the report carries the check; "discourage search engines" makes a VM a warning, shown on its tile and in a Search engines panel.
- **SIEM**: `seo.indexing`, `seo.redirects`, `seo.switch`; the `wasp-seo` alert is `high`.
- **Menu 10, Search engines**, ten entries with help cards.
- **Tests.**
  - `test-seo-wordpress.sh`: 29 cases on real WordPress, with each plugin's data stored the way it stores it and the real tool. Passes on 7.2 and 6.9.12, and on 7.2 under PHP 8.5.13.
  - `test-seo-tool.sh`: 25 cases under the host shell and BusyBox, plus the generated block served by a real Apache 2.4. CI installs apache2.
  - Hive: the report's `seo` section and the warning.
  - `test-busybox-run.sh`: a rotated password that began with "-" was read by grep as an option, failing one check and passing another without looking; both now pass it with `-e`.
  - `test-downloads-wordpress.sh`: the "broken signature" case set the last character to 0, which left one signature in sixteen unbroken; it now always changes it.

## 10.38 — Site options without four plugins

- **Comments off** (`10-wasp-site.php`, `wasp-site.sh comments off|on`). Closed and pingbacks refused on every page, whatever its own Discussion setting; existing comments hidden and counted 0, kept in the database for `comments on`. The form, the comment feed (404), XML-RPC's pingback methods, `X-Pingback`, the Comments menu, the admin-bar bubble, the editor's Discussion box and the Recent Comments widget go. `wp-comments-post.php` refuses with 403.
- **WebP** (`webp on|off`). New JPEG and PNG uploads are saved as WebP with every resized copy, by the image library in the WordPress image; WordPress keeps the file as uploaded as the original. A PHP without WebP keeps JPEG/PNG. Existing images are not converted.
- **A maintenance page** (`maintenance on [--message] [--until 2h|"YYYY-MM-DD HH:MM"]`, `off`, `preview`, `status`).
  - Animated and self-contained: no fonts, scripts or images from anywhere, still for reduced motion. The site name, the operator's message (escaped, up to 300 characters) and the time back.
  - 503 with `Retry-After`, `noindex`, not cached. Login, wp-admin, admin-post, admin-ajax, cron and REST keep working. Signed-in editors see the real site with an admin-bar reminder; `?wasp-maintenance=preview` shows them the page.
  - It never switches itself off; `off` checks the site answers again.
- **Umami visitor statistics** (`analytics umami <script-url> <website-id> [--host-url] [--track-editors]`, `off`, `status`). The tracker on public pages, not counting signed-in editors. Browsers report to Umami directly, so the Umami server is added to the security header (`script-src`, `connect-src`, through `wp-hardening.sh embeds`, one restart), recorded, and taken back out on `off` or a move to another server. Umami Cloud's collection host is allowed with it. An https URL of plain characters and a UUID only, checked by the tool and again by the plugin.
- **Settings outside WordPress.** `secrets/site.ini`, read-only to WordPress, written only by `wasp-site.sh`: an administrator session cannot reopen comments, take the site down or swap the tracker. A message is stored base64, so any punctuation is safe.
- **How a site starts.**
  - Install: comments off (the installer asks, default off), WebP on, Umami if given (the installer asks for the script URL and website ID and applies them at the end, once the security header tool is in place).
  - Import: `wp-import.sh` sets comments off and WebP on where nothing is set yet, and says how many approved comments are now hidden.
  - Upgrade: nothing changes. The `10.38` step prints the choices; the main menu shows **New: 9) Site options** until one is set; from now on the menu offers Umami after an upgrade (Updates 24) when a site has none.
- **Menu 9, Site options**, ten entries with help cards.
- **Tests.**
  - `test-site-wordpress.sh`: 26 cases on real WordPress with the settings written by the real tool. Passes on 7.2 and 6.9.12, and on 7.2 under PHP 8.5.13 with no warning or deprecation. In CI (which now installs php-gd).
  - `test-site-tool.sh`: 22, under the host shell and BusyBox.

## 10.37 — Downloads behind a form

- **The job Gravity Forms is often installed for, without it.** A visitor leaves their name and email and gets a file in return. One hidden field in a WASP contact form, `<input type="hidden" name="download" value="brochure.pdf">`:
  - The lead is emailed to the site's contact address (`Download: brochure.pdf by <name>`), with every field. A message is optional on such a form.
  - The visitor goes straight to a link that serves the file as an attachment, not cached, with `nosniff`. The link is signed (HMAC-SHA256, the site's auth salt) over the file name and expiry, and stops working after an hour (`WASP_DOWNLOAD_TTL`).
  - Nothing is mailed to the visitor's address: that would let anyone make the site mail anybody. The link is given on screen.
- **The files have no public address.** They live in `wp-content/wasp-downloads/`, whose `.htaccess` refuses every direct request. The handler refuses to hand anything out while that file is missing.
  - Only a plain name of a document, archive, media or image type, a regular file in that folder: no path, no symlink, no `.php`, whatever the signature says.
- **Limits.** Ten downloads an hour per address, counted apart from the five-minute enquiry limit. `WASP_DOWNLOAD_NOTIFY` false stops the lead email. A relay failure still gives the visitor the file and logs `lead=FAILED`.
- **`return`, for every form.** `<input type="hidden" name="return" value="/thank-you/">` comes back to a path on this site. Another host, `//host`, a URL, a backslash or a line break goes to the home page.
- **`wp-downloads.sh`** (`list`, `add <file> [--as name]`, `form`, `remove`, `check`):
  - `add` copies a file in (0640, the web server's), closes the folder (`.htaccess`) and prints the form. It warns when the file came from the Media Library, where it stays public until deleted.
  - `check` asks Apache for a file directly and expects 403, restores a missing `.htaccess`, and names a contact handler too old to hand files out.
  - Menu: Diagnostics 16 to 18.
- **The contact handler (`05-wasp-contact.php` 1.1)** redirects with 303 and builds its query strings properly; an enquiry behaves as before. It had no test until now.
- **Tests.**
  - `test-downloads-wordpress.sh`: 20 cases on real WordPress, served by PHP's web server. Passes on 7.2 and 6.9.12, and under PHP 8.5.13 with no warning or deprecation. In CI.
  - `test-downloads-tool.sh`: 26, under the host shell and BusyBox.

## 10.36 — Components brought up to date

Checked against upstream on 2026-12-09.

- **WordPress 7.2 on PHP 8.5 for new VMs** (`wordpress:7.2-php8.5-apache`, was `7.1-php8.4-apache`).
  - WordPress 7.2 was tagged on 2026-12-08; image 7.2.0 is in Docker's official images for PHP 8.2 to 8.6.
  - PHP 8.4 leaves active support on 2026-12-31 (security fixes to 2028-12-31). 8.5 has active support to 2027-12-31. WordPress has documented full support for 8.5 since May 2026.
  - WASP's PHP (mu-plugins, content scanner and cleaner, AppSec hook, `.wpress` reader) and every real-WordPress test (links, mail, accounts with Two Factor) pass on WordPress 7.2 under PHP 8.5.13 with every deprecation reported.
  - The one 8.5 deprecation in WASP, `curl_close()` in the AppSec hook, is removed; it has done nothing since PHP 8.0.
  - `validate-wordpress.sh` already knows 8.5's fixed release for CVE-2026-109618/109619 (8.5.12).
- **CrowdSec v1.8.3** (was v1.8.1; released 2026-12-07). Not a security release. From 1.8.2: the file datasource no longer sends half-written log lines, simulated decisions no longer suppress real bans, Coraza 3.8.0. From 1.8.3: AppSec decompresses request bodies before matching. Metrics moved to their own listener and pprof is opt-in; WASP reads neither.
- **Trivy v0.77.0** (was v0.74.0). Checksums file fetched and hashed for the anchor, the binary verified against it, and every flag WASP passes checked in its `--help`. Trivy's install script is unchanged at the pinned commit.
- **Alpine:** the fallback image is 3.24.1 (was 3.23.4). Alpine's x86_64 cloud images are Limine-only from 3.24.2 and in 3.25.0. So 3.24.1 is the newest BIOS image, which is what the finder picks; the first boot's `apk upgrade` brings it current, including November's OpenSSH fix.
  - 3.25 is not used yet: no BIOS image, and Podman 6.2, netavark 2.1 and kernel 7.3 are untested here (TODO).
- **MariaDB stays 11.4** (11.4.14). 12.3 LTS (May 2026) is supported to June 2029 and 11.4 to May 2029, so moving gains a month for a migration.
- **Existing VMs are not moved.** `pinned.env` is authoritative. The 10.36 upgrade hook prints the commands for what the VM is behind on, and moves only the Trivy version and its anchor, together.
- **Fixed: Trivy never updated on an existing VM.** `setup_trivy` returned as soon as any `trivy` existed. Now one WASP installed that is older than the pin is replaced through the verified chain, and a refresh that cannot finish keeps the working copy.
- **Fixed: `update.sh` could never install Trivy itself.** It saved the download as `t.tgz` and then asked `sha256sum -c` to check `trivy_<ver>_Linux-64bit.tar.gz`, so verification always failed and only the apk route worked. Found by the new test.
- **Fixed: `wasp-triage.sh` called WordPress 7.2 CRITICAL "serving KNOWN VULNERABILITIES".** It passed a list (7.0.4, 7.0.5, 7.1.x), which also failed 7.0.6 onwards. It is a version comparison against 7.0.4 now, and its fix line points at `update.sh upgrade`.
- **CI:** WordPress 6.9.12 (was 6.8.3) and 7.2 (was 7.1.5), WP-CLI 3.0.1 by checksum (was 2.12.0), `actions/checkout@v7` (was v5; it refuses fork code in `pull_request_target`, which this workflow does not use).
- **Tests:** new `test-triage-core.sh` (36: 18 cases under the host shell and BusyBox) and `test-trivy-refresh.sh` (17, including the upgrade hook under both shells).

## 10.35 — Domains sold by their registrar (GoDaddy)

- **The gap in 10.34.** A registrar that auctions a lapsed domain before it is deleted (GoDaddy does, through its own auctions) hands it to the buyer without a new registration. The registry's creation date never changes, so the "registered again after the page linked to it" rule could not fire on what is probably the most common route for a lapsed church or club domain.
- **Caught while it lapses** (Hive): the registry's `client hold`, `server hold`, `redemption period`, `pending delete` or `pending restore` status, or an expiry date passed in the registrar's own RDAP record (followed from the registry's `related` link; the registry auto-renews `.com` at expiry). `auto renew period` alone is shown to look at.
- **Caught after the sale:**
  - **On the VM, without a Hive:** each linked domain's nameservers over plain DNS (`nslookup -type=ns`, asked of the parent when a `www.` name has none). A parking or domain-sale service's (`namefind.com` and `afternic.com`, both GoDaddy's, and Sedo, Bodis, ParkingCrew, Above, Dan, HugeDomains and others; more with `WASP_PARKING_NS_EXTRA`), or a registrar's expired-domain service, is a finding.
  - **On the Hive:** the same nameserver test from the registry record; a different registrar or different nameservers than at the first look (to look at). The baseline now keeps the registrar and nameservers; a 10.34 baseline gains them on its next check.
  - **The page:** GoDaddy's "this domain has expired" and for-sale wording, and a redirect to GoDaddy's for-sale, search or auction pages. A link to a seller's own site is not "parked".
- **Wording:** a domain that does not resolve "no longer resolves: it lapsed, is on hold or was deleted" (it may still be registered, on hold, waiting to be sold).
- **Works wherever DNS is hosted.** Cloudflare's resolvers are only used to look names up; any domain's DNS can be at GoDaddy or anywhere else.
- **Tests:** `test-linkcheck.py` 23 cases (6 new: on hold, the registrar's expiry over the registry's, auto renew, parking and expired nameservers, sold without a new registration, GoDaddy's pages, and the baseline kept and upgraded). `test-link-destinations.sh` 46 (nameserver cases under the host shell and BusyBox). The DNS parsing was also run against a real DNS server with both BusyBox's and bind's `nslookup`.

## 10.34 — Where links to other sites lead now

- **The problem.** A school's page links to the church down the road. The church lets its domain lapse; a casino or an adult site buys it. The link still reads "St Mary's Church", nothing on the site changed, and no scan of the site could see it: the spam check judges a link by the domain's name. Studies of school sites put this at one in four.
- **`wp-links.sh destinations`** lists every other site the content links to and asks where each one leads now.
  - **Cloudflare's family filter** (`1.1.1.3`) for adult and malware domains, told apart by asking `1.1.1.2`. Plain DNS on port 53, which a VM may already send: nothing is opened. Believed only when it blocks its own test name, so a firewall answering DNS itself gives "not usable", never "clean".
  - **A domain that no longer exists**, from the public resolver, believed only when it resolves a name that certainly exists.
  - **The Hive's verdicts** (below), merged in.
  - **Each finding names** the page and its ID, the words linked, since when the page has carried it, why, what the page there is now, and the fix. `--json`; `--export` for a workstation; `--flag`/`--unflag` for a domain found by hand. Exit 1 when something must go.
  - **Daily** from cron with `--notify`: email (`link_destinations` alert, on by default), the same list at most weekly and a new domain at once; a `links.destination` SIEM event per newly flagged domain. Menu: Security 45.
- **The content scanner's `--outbound`**: for each other domain, the first place it is linked, the link and its words, how many links, and the oldest last-edit of a page carrying it. It reads link settings that are not `<a href>` (buttons, builder link fields, serialized and JSON data), and in this mode every post field holding a URL, not only the ones that look like spam.
- **`clean --links` takes a flagged domain** although its name is not spam (`flagged=`, vouched for by the VM's own list). For such a domain the link goes and its words stay as plain text; a spam domain's link still takes its spam text with it. A domain neither spam by name nor flagged is refused, with the `--flag` command.
- **WASP Hive: `LINKCHECK=1`** (`docs/HIVE.md`, *Where links lead*).
  - The VM sends its list once a day; the Hive keeps it per VM, apart from the reports, and checks one domain at a time (`LINKCHECK_PER_HOUR`, 60), each again after `LINKCHECK_DAYS` (7), one check per domain however many VMs link to it.
  - Per domain: Cloudflare's family and security resolvers over DNS-over-HTTPS, the registry's RDAP record (when last registered, or not at all), and the page itself, redirects and meta refreshes followed, read for gambling, adult and pharmacy titles, the RTA label, parking services and "for sale" pages. The first look is kept; a domain that later leads elsewhere is shown to look at.
  - **A domain registered again after the page linked to it has a new owner**, flagged even when its page looks ordinary. The verdict is worked out per VM, because only the VM knows since when the link has been there.
  - Ingest answers `200` with the VM's verdicts (it was `204`), which `wasp-hive-report.sh` keeps for `wp-links.sh`. A Hive that has lost a VM's list gets it again with the next report.
  - Fleet page: a VM with a link to remove is **warning**. Node page: a "Links to other sites" panel.
  - **Public addresses and ports 80/443 only**, each address checked and connected to directly, redirects checked again, 512 KB and ten seconds at most, nothing run. A link in a WordPress database cannot make the Hive fetch an internal address.
  - New installs get `LINKCHECK=1`; an existing `hive.conf` is kept, and the installer says how to turn it on.
  - **`hive/linkcheck.py`** is also a workstation command (`--export` from the VM, then `python3 hive/linkcheck.py links.json`), Python's standard library only.
- **CI: the account test runs on WordPress 7.1.5.** Two Factor 0.17.0 requires WordPress 7.0 and does not activate on 6.8.3, so the 10.33 step could not pass. `test-users-wordpress.sh` now says so when given an older WordPress instead of failing every Two Factor case without a reason.
- **Tests.**
  - New: `test-linkcheck.py` (17 cases: the church that became a casino, a poker night that is not a casino, a lapsed domain, parking and adult pages, redirects into the network refused, the Hive round trip).
  - New: `test-link-destinations.sh` (22 cases, host shell and BusyBox: DNS as BusyBox prints it, an intercepted resolver, the Hive's verdicts, events, mail, `--flag` and `clean`).
  - Added: outbound inventory cases in `test-links.php` (16), flagged-domain cases in `test-links-clean.php` (3), the links round trip in `test-hive-report.sh` (5).

## 10.33 — Getting people back in; Proxmox backups checked

- **`wasp-users.sh`: "I can't get in", handled from the account.** Before, the answer was a page of wp-cli in `SUPPORT-RUNBOOK.md`: a wrapper to paste, user meta keys to delete by name (one wrong and nothing happens, silently), a different set for each case, and no way to see which case it was.
  - **`show` says which case it is.** The password, a lockout (from which address, for how long), a two-factor setup time that ended, a lost device, or the Two Factor plugin having reset the password itself after too many wrong codes. `list` gives every administrator's two-factor state and who is blocked.
  - **`password`, three ways.** WordPress's own reset email; a reset link shown to you to send them, for when mail is not arriving; or a temporary password shown once, with no `0`, `O`, `1` or `l` so it reads over the phone, which signs every session out. Then it checks for a lockout or an ended setup time that would still keep them out, and offers to fix it.
  - **`unlock`** clears the login guard's lockout for every address it came from (found from its own log lines; `--ip` for one that is not there yet) and the Two Factor plugin's wrong-code delay, and says if CrowdSec is also banning the address.
  - **`mfa-grace <who> [days]`** gives time from now, the usual window or up to 30 days, with the deadline to tell them. **`mfa-reset`** removes the authenticator and its secret (the lost phone holds it), the backup codes and the plugin's counters, signs them out, and starts a fresh window.
  - **Safer than the runbook.** The account can be named by login, email address or ID; left out, it is picked from a list; part of a name lists the matches. For an administrator, it shows the account and asks for the login to be typed back, after confirming who is asking. Nothing typed is ever placed into PHP. The password and link appear only on the operator's screen, never in syslog or the event log. Menu: 8, Users.
- **`wasp-offsite-backup.sh proxmox`: backed up by Proxmox, and checked.** `hypervisor "<where>"` (10.28) recorded the operator's word, which nothing could check. So `verify`, `doctor`, `list` and the restore drill all said "not configured", and the Hive counted the off-VM backup as missing.
  - **The VM now sees each backup.** A Proxmox backup with the QEMU guest agent freezes the guest's filesystems, and the agent runs a hook just before and just after. `proxmox` points the agent at `wasp-fsfreeze-hook.sh`, which writes the time down. `proxmox` asks where the backups go, whether the copy is kept off the Proxmox host, and how often the job runs.
  - **Every check tests the last backup seen.** `verify` and `status` pass when it is within the job's interval and fail when it is late or never seen. `doctor` checks the agent, its channel, the hook and the backups seen. `list` says where to see the copies. `validate-wordpress.sh` (`--check` and the full run), the self-test, the triage, the weekly report and the Hive report the same. The Hive's off-VM checks pass for a copy recorded as off the host.
  - **The local dumps are covered too.** They are on the disk Proxmox copies, so each backup carries them, and the nightly dump and its verification carry on as before.
  - **Restore drills happen at Proxmox.** `remote-restore-drill` gives the steps, and `proxmox drill "<what you did>"` records the result for 90 days.
  - **Your own freeze hook is kept.** If the agent already runs one, `proxmox` leaves it in place and says how to call WASP's from it.
  - Menu: Backup 11 and 12. The 10.33 upgrade step points VMs already recorded with `hypervisor` at this command.
- **The first-run walkthrough** (`g`) adds "Who has set it up, and who not" to step 3.
- **Tests.**
  - New: `test-users-wordpress.sh`, against a real WordPress, the real login guard and MFA enforcement mu-plugins, and the real Two Factor plugin (32 cases, host shell and BusyBox).
  - 20 Proxmox cases added to `test-offsite-hypervisor.sh`, run in both shells.
  - Hive report cases for a Proxmox copy kept off the host, and one kept on it.

## 10.32 — The first-run walkthrough runs the checks

- **`g` in `wasp-menu.sh` did nothing useful.** It showed one card listing menu and option numbers, then went back to the main menu. To an operator it looked like nothing had happened, and on a small console the top of the card scrolled away.
- **Now it is six short screens, one per step:** know what you have, make recovery real, close the admin door, prove the perimeter, a site you did not build, and when it all passes. Each screen says why the step matters and lists its checks.
  - **A letter runs the check** there and then, through the same `run` as every menu entry: the command shown first, and `yes` required for one marked `[!]`. Enter goes to the next step, `p` back, `1`-`6` jumps, `q` returns to the main menu.
  - **Results are kept** (`/var/lib/wasp-menu/guided`) and shown against each check: `✔` with the date, or `✗` with the exit code. Coming back with `g` shows where the VM stands. A check declined at its `yes` prompt, or not installed, records nothing.
  - **The last screen counts** what passed and failed, and says what is still owed: the commission check, then the off-site restore drill.
- **Tests.** New: `test-menu-guided.py` drives the real menu on a terminal against stand-in tools, under the host shell and BusyBox (18 cases). It fails 16 of 18 against the 10.31 menu. `check-menu-entries.py` covers the walkthrough's checks like every other entry.

## 10.31 — Security events for a SIEM

- **One JSON line per security event**, in `/home/wpuser/wp/logs/wasp-events.log`, for a SIEM to read. Everything WASP reported was in prose: email for a person, syslog lines whose wording changes between releases. A SIEM rule that matches a sentence breaks without a sound when the sentence is reworded. The new file is the machine-readable copy, and its field names are an interface: within schema v1 they are only ever added to. `docs/SIEM.md` lists every type and field.
  - **No decoder needed.** Wazuh reads it with `log_format json` and matches `wasp.type` and `wasp.severity`. The client address, where there is one, is top-level `srcip`, the name Wazuh's GeoIP and active response read.
  - **Where.** Beside the Apache logs, which a SIEM agent already mounts, rotated with them. WordPress sees the same file as `/var/log/apache2/wasp-events.log`, so events from inside the site and from the VM's tools land in one place, in one shape.
  - **What.**
    - Malware findings (CRITICAL and HIGH, at most 50 a scan) and each scan's counts, with accepting and revoking a file.
    - Vulnerability findings (HIGH, CRITICAL, and every one on CISA's exploited list, which is critical) and each scan's result.
    - Integrity results, backups local and off-VM (an `ok` every night, so a SIEM can notice one that stops), and certificate problems.
    - Every change to the VM's protection through `wp-hardening.sh`, with its real result. A key or password in the command is never recorded.
    - Sign-in lockouts, a broken reverse-proxy setup, and administrator, credential, two-factor, code and settings changes inside WordPress, whether or not they are emailed.
    - Blocked embeds, and Hive reports that failed or met an unexpected certificate.
    - Every alert email. `wp-notify.sh` writes it before it checks the relay and before it de-duplicates, so a VM with no relay still reports.
  - **Update windows.** `wp-plugins.sh update-plugins`, `update-themes` and `update-core`, `wasp-upgrade.sh apply`, `wp-import.sh apply` and `update.sh` write an `update` event when they start and when they end, however they end.
    - The end event of a plugin, theme or core update lists each change (`elementor:3.20.0>3.21.1 newone:new>1.0`), so a file-integrity alert can be matched to the update that explains it rather than muted by habit.
    - `update.sh` runs the update as a child of itself for this, so its own traps, exits and `set -e` behave exactly as before.
  - **Never fails its caller.** A missing folder or a full disk drops the event and the backup or scan carries on. Lines are cut to a fixed size without breaking UTF-8, and written with one append so two writers cannot interleave. `WASP_EVENTS=0` in `vars.sh` turns it off.
  - **Checking it.** `wasp-event.sh test` writes a `siem.test` event with a unique id. `status` and `show` read the file on the VM.
  - New: `payload/bin/wasp-event.sh`, and the `09-wasp-events.php` mu-plugin for the WordPress half. The login guard's `[wpvm-login]` lines are unchanged, because CrowdSec parses them.
- **`wp-hardening.sh siem-allow <manager IP>`.** A Wazuh agent reaches its manager on tcp/1514-1515. That is not HTTP, so the Squid proxy does not carry it, and under `RESTRICT_EGRESS=1` it was dropped.
  - `egress-allow 1514` opened the port to every address on the internet. `siem-allow` opens it to one, the manager's, as a single named rule (`wasp:siem`, through `wasp-fw-rule.sh`) that is live at once and kept across reboots. Running it again replaces the rule.
  - It refuses a network, a name, loopback and the VM's own container network.
  - `siem-status` shows the rule, whether the manager answers on 1514 and 1515, the agent container and the newest event. `siem-deny` removes the rule.
  - Menu: Security, 42 to 44.
- **`docs/SIEM.md`**: the files a VM writes and their formats, every event type and field, and what a Wazuh integration should and should not rely on. It covers:
  - `/var/log/messages` is not under the logs folder, so it needs its own mount.
  - `mod_remoteip`'s AH01569 never appears at the default log level.
  - There is no CrowdSec log file on the VM.
  - `admin-ajax.php` is public by design.
  - File-integrity alerts are correlated with update windows.
- **Tests.** New: `test-siem-events.sh` (54 cases, host shell and BusyBox) and `test-siem-events.php` (12). Event checks were added to `test-login-guard.php`, `test-malware-accept.sh`, `test-vuln-scan.sh` and `test-import-separate-db.sh`.

### Bringing a VM to 10.31

`doas wasp-upgrade.sh apply`. The 10.31 step creates the event log, owned by WordPress and unreadable to other local accounts, and records the upgrade as its first line. Then, for a SIEM:

```sh
doas wp-hardening.sh siem-allow <manager IP>
doas wasp-event.sh test
```

## 10.30 — Imports from two files; no redundant security plugins

- **The files and the database in two files.** Many hosts and control panels export a site as `site.tar.gz` (or `.zip`) and `site.sql.gz` (or `.sql`). The import only took one file, so the dump had to be copied into the staging set by hand.
  - `wp-import.sh restore site.tar.gz --db site.sql.gz` and `extract … --db …` take both.
  - `restore` with just those two in the inbox pairs them, and says so. It does not guess between two archives and one dump.
  - `wp-import.sh add-db <id> <dump>` adds the database to a set already extracted. The set then counts as unscanned until `scan` reads it again, and `apply` refuses in between.
  - The dump is checked before anything is unpacked: a readable gzip or plain `.sql`, not a tar archive, and SQL in its first megabyte. A dump with no options table is warned about.
  - The dump's "Dump completed on" date and the file's date are shown.
  - An archive's own dumps are set aside in `meta/archive-dumps/`, so the one named is used and the several-dumps refusal does not fire.
  - The dump is recorded as a source of the set, so clean-up removes it from the inbox with the archive.
  - `extract` and `inspect` say when an archive holds no dump, with the `--db` command.
  - The Import menu's Restore asks for a separate dump when an archive is named.
- **Plugins WASP replaces are not imported.** Wordfence (`wordfence`), login-hiding plugins (`wps-hide-login`, `rename-wp-login`, `hide-my-wp`, `wp-hide-security-enhancer`) and login limiters (`limit-login-attempts-reloaded`, `limit-login-attempts`):
  - WASP's scans, CrowdSec, its login guard and its own admin-only login address cover them. Imported, they conflict: Wordfence's firewall wants the `.user.ini` an import withholds, and a second login rewrite fights WASP's.
  - They are set aside at extract in `withheld/`, with the reason printed, so they are not scanned and not copied.
  - After the database is imported they are taken out of `active_plugins`. Wordfence's own tables are dropped, by name and never by pattern: its live-traffic and scan tables can be hundreds of MB.
  - `inspect` names them. `--keep-plugin <slug>` on `extract` or `restore` imports one anyway, and is checked to be a slug.
- **A small gzipped dump is no longer taken for an empty tar archive.** GNU tar, which stage 08 installs on every VM, lists a gzipped SQL file under a few kilobytes as an empty archive and exits 0. So `extract dump.sql.gz` "extracted" nothing and found no database. Archives are now recognised by the tar header (`ustar` at byte 257), or a member listed, in extract, inspect and the new dump checks.
- **The release-signing tool stays out of the public repository.** It is the operator's tool and lives with the key. It is handed over separately and never committed or shipped in a release package.
  - It refuses to sign or check a tree that contains a copy of itself, anywhere. That is the copy dropped into a tree to run it, which a browser upload would publish.
  - `.gitignore` lists its name, and `check-no-signing-tool.py` fails CI on any file of that name.
  - With no directory named, it uses the current directory (it had looked above its own folder, which only suited `tools/`).
  - The CI signature job checks the manifest's coverage inline instead of through the tool.
- **Tests.** New: `test-import-separate-db.sh` (26 cases, host shell and BusyBox). The UpdraftPlus, `.wpress`, findings and source import tests pass unchanged.

### Bringing a VM to 10.30

`doas wasp-upgrade.sh apply`. Nothing changes until the next import.

## 10.29 — Exploited first; a signed release that covers the Hive

- **The 10.28 release manifest left out `hive/`.** It was signed with a manifest built from `lib/` and `payload/` only, by a copy of the signing script that lived with the key and predated the Hive. VMs upgraded normally, because `wasp-upgrade.sh` checks `payload/`. `install-hive.sh` refused the release ("The signed manifest does not cover hive/"), and both CI jobs failed on `check-manifest-coverage.py`. Nothing on a VM was affected.
  - **A new release-signing tool, `wasp-sign-release.sh`**, handed over with this release and kept with the key, not in the repository (see 10.30). It builds `MANIFEST.sha256` from `install.sh`, `lib/`, `payload/` and `hive/`, signs it, and verifies it as a VM does against the key pinned in `install.sh`. It removes a signature that does not verify.
  - It refuses a tree with editor backups or compiled Python in it, and a manifest that misses a shipped file. It says what changed against the previous manifest ("9 file(s) added").
  - `--check` signs nothing and says whether a tree is ready to upload. `--manifest-only` builds the manifest without a key. It needs no root and passes the key file to `minisign` without reading it.
  - CI's signature job on main now also compares the signed manifest with the tree, so a signed manifest that misses files fails there by name.
  - SIGNING.md and STACK-DESIGN.md now name `hive/` in the signed set.
- **Exploited in the wild** (CISA's Known Exploited Vulnerabilities catalog):
  - The catalog is one free file, downloaded whole once a day (about 1.5 MB) and matched on the VM, so nothing about the VM is sent. Only an answer that is plainly the list (over 100 entries) replaces the copy.
  - A finding whose CVE is on it says `ACTIVELY EXPLOITED` on its first line, with the date it was listed and any known ransomware use. The first line keeps its shape, so everything that reads findings still does.
  - The scan's summary names those components first. The daily mail's subject leads with them ("ACTIVELY EXPLOITED: 2 -- 1 critical, 3 total vulnerability finding(s)"), and its body lists them before all findings, a LOW one included.
  - The weekly report counts them and puts them in its ATTENTION subject. The WASP Hive receives `exploited` per finding and marks it.
  - A list that cannot be downloaded is said and does not make the scan INCOMPLETE: it marks findings, it does not find them. A copy over a week old is said.
  - `KEV=0` in `vuln-sources.conf`, or `wp-plugins.sh vuln-source kev off`, turns it off. `vuln-sources` lists it.
- **Opener isolation and hotlink protection** (`wp-hardening.sh headers`):
  - Two headers written into one marked block of `wp-security.conf` from `/etc/wp-install/headers`.
  - `Cross-Origin-Opener-Policy: same-origin-allow-popups` is on by default. Another site that opens this one cannot reach into it, while popups this site opens (payment, sign-in) still work.
  - `Cross-Origin-Resource-Policy: same-site` on `/wp-content/uploads/` is hotlink protection, off by default. Browsers refuse the site's uploads on other sites' pages; search engines and link previews are not affected. Turning it on says what it breaks, naming the domain.
  - Each change rewrites only the block, in place, keeping five copies. Apache must accept it, then WordPress restarts and the live headers are read back.
  - `embeds` and `headers` leave each other's lines alone. `validate-wordpress.sh` checks the live headers. New builds have the block with COOP on.
  - The **10.29 upgrade step** adds the block to an older VM's file, which restarts WordPress once (10 to 20 seconds). Menu: Security, 40 and 41.
- **A failed change restores the right file.** `wasp-egress.sh` (allow, deny, reconcile) and `wp-hardening.sh web-allow` put the previous file back when Squid or nft refuses a change. They restored "the newest backup by time", and two backups made either side of a second boundary carry the same mtime second, so BusyBox's `ls -t` could pick the older one. That restored the wrong list. Each run now restores the copy it made, by name. Found by one flaky run of `test-egress-reconcile.sh` under BusyBox.
- **Tests.**
  - New: `test-headers.sh` (54 cases, host shell and BusyBox, the upgrade step included). The signing tool's own test (real minisign with a throwaway key, including the 10.28 manifest refused by `--check`) is kept with the tool.
  - `test-vuln-scan.sh` is now 114 cases (the exploited list: marking, mail, digest, a failed or truncated download, a stale copy, turned off). `test-hive-report.sh` is now 35.

### Bringing a VM to 10.29

`doas wasp-upgrade.sh apply`. The upgrade step adds opener isolation to the site's headers and restarts WordPress once. Then:

- check the headers with `doas wp-hardening.sh headers`;
- if a site's images are being shown elsewhere, turn on hotlink protection with `doas wp-hardening.sh headers hotlink on`;
- the first `wp-plugins.sh vulns` downloads CISA's list. It goes out from the VM itself on 443 to www.cisa.gov, like the Wordfence feed, so it needs no egress entry.

### Signing this release

`wasp-sign-release.sh --key ~/.minisign/wasp.key` from the tree's top (the tool kept outside the tree), then `--check`, then upload the tree, including `MANIFEST.sha256`, `MANIFEST.sha256.minisig`, `.github/workflows/checks.yml` and `.gitignore`.

## 10.28 — Fewer false alarms, more of the real ones

Field work after 10.27 kept finding the same two problems. Some alarms were false and repeated until nobody read them: a reviewed file was CRITICAL every day, a busy vulnerability service made the scan INCOMPLETE, and a VM backed up by Proxmox reported a failed off-VM copy after every backup. Some real problems raised no alarm at all: a footer map and a contact form broken by the security header, a certificate without `www`, and a certificate check that could not connect and said nothing.

- **The security header's exceptions, as a setting** (`wp-hardening.sh embeds`):
  - `allow`/`deny` for `google-maps`, `recaptcha`, `google-fonts` and `youtube`, and `add`/`remove <directive> <https://origin>` for anything else. Kept in `/etc/wp-install/embeds`; upgrades leave it alone.
  - Each change rewrites the public and wp-admin lines of `wp-security.conf` together, in place (the container is given that one file), keeping five previous copies. Apache must accept the new file, or the old one goes back. WordPress then restarts (a graceful reload did not apply a changed header) and the live header is read back.
  - `recaptcha` also opens `www.google.com` in the egress allowlist, which its server-side check needs; `deny` prints how to close it.
  - A header edited by hand before 10.28 is adopted on first use.
  - **Report-only mode.** `embeds mode report` sends the policy as `Content-Security-Policy-Report-Only`: nothing is blocked, and browsers report what would have been. The new `08-wasp-csp-report.php` mu-plugin logs one line per report: directive, blocked origin (scheme and host) and page path. It logs no visitor address, no query string, no code sample, and at most 300 lines an hour. `embeds report [hours]` groups the lines by host and names the service to allow, or the `embeds add` line. The enforcing header reports to the same address.
  - `validate-wordpress.sh` checks the live header against the setting and warns in report-only mode. Menu: Security, 35 to 37.
- **Accepting a reviewed file in the malware scan** (`wp-malware-scan.sh accept <file> "why"`, `accepted`, `revoke`):
  - It records the file's sha256, who accepted it, when and why. While unchanged, the file is printed as `[ACCEPTED]` with that note and not counted: no CRITICAL mail, no non-zero exit.
  - One changed byte and it is reported at its real severity again, saying it was accepted once and has changed since. YARA hits the same way, marked in the rule's block.
  - The acceptance covers that path and content only: not a copy under another name, not a scan of another tree. Only the site's own files can be accepted, through `..` and links. A file the last scan called CRITICAL needs `--critical`.
  - `last-scan.tsv` and the JSON carry `ACCEPTED` lines and a count. `status` and the weekly report show it. Menu: Security, 38 and 39.
- **The vulnerability scan** (`wp-plugins.sh vulns`):
  - **An older answer, said, instead of INCOMPLETE.** When WPVulnerability does not answer and there is a cached answer, the component is checked against it and the scan says how old it is. Up to 72 hours the scan stays complete. Past 72 hours it is still checked, and the scan is INCOMPLETE. Before, a refusal made the component failed with yesterday's answer on disk.
  - **Answers expire at different times.** Each is refreshed after 12 to 17 hours, fixed per component by its name. At most 15 are refreshed per run (`WPV_REFRESH_MAX`); the rest wait for a later run, and a component never answered is always asked. Every answer had been fetched, and so expired, in the same minute.
  - **Whether the update on offer fixes it.** On the live site each finding says "update available now: X fixes this" or "the update available now (X) does NOT fix this one", for both sources. The summary names the plugins an update fixes now.
- **The HTTPS check** (`wp-hardening.sh tls`, daily `tls-check`):
  - **Both names.** The bare domain and `www` (or the bare domain when the site's address is `www`). A `www` with no DNS record is skipped, and says so.
  - **What a browser checks.** The chain (a missing intermediate) and the name (`-verify_hostname`), as well as days left.
  - **A site it cannot reach is mailed.** The daily check tries again after 30 s, then mails. It used to exit 1 in silence. One mail covers every name, at most once in 72 hours.
  - **It asks DNS, not `/etc/hosts`.** The installer's loopback entry for WP-Cron (`LOOPBACK_HOSTS`) pointed the check at the VM itself, which has no certificate, so on those VMs it failed every day without a word. `TLS_CHECK_ADDR` points it at the proxy's inside address where the VLAN cannot reach the public one; `TLS_CHECK_NAMES` sets the names. Menu: Health, 6.
- **WordPress waits at boot until it could connect.** `mariadb-health-check.sh --wait [seconds]` waits until WordPress's own user can query its own database through InnoDB, up to 120 s by default. `wp-container` runs it before starting WordPress, up to `WASP_DB_WAIT` (120 s). The wait it replaces asked whether root's `ping` answered, which happens first; that gap was the "Error establishing a database connection" after a reboot. The **10.28 upgrade step** adds the wait to a service written before, keeping the previous file, and leaves alone one edited out of shape. Menu: Health, 7.
- **Offsite copies made at the hypervisor** (`wasp-offsite-backup.sh hypervisor "<where>"`, `hypervisor off`):
  - Records where the copies are made, by whom and when. Backups then log that there is nothing to send, instead of "Off-VM backup copy FAILED" mailed after every backup.
  - `status`, `wasp-triage.sh` and `wasp-selftest.sh` say so, and `validate-wordpress.sh` no longer reports the last copy as getting old. The WASP Hive receives `offsite_hypervisor`; its compliance view still counts the offsite checks as unmet, because nothing on the VM can see those copies.
  - A VM that also sends its own copies keeps doing so. `wasp-offsite-backup.sh mode` tells the other tools which applies. Menu: Backup, 10.
- **The weekly report** gains an OFF-VM BACKUPS section (the hypervisor, the last copy sent, or none; a failed push is in the subject) and the count of accepted files.
- **The Hive's log is rotated**: weekly, eight kept, sooner past 10 MB, by `/etc/logrotate.d/wasp-hive` from `install-hive.sh`.
- **Tests.**
  - New: `test-embeds.sh` (68 cases, host shell and BusyBox), `test-csp-report.php` (12), `test-malware-accept.sh` (33), `test-tls-check.sh` (19, with a throwaway CA and real TLS), `test-offsite-hypervisor.sh` (14), `test-boot-wait.sh` (12). All of them run under BusyBox too.
  - `test-vuln-scan.sh`, 92 cases: an older answer used and said, past 72 h INCOMPLETE but still checked, the spread of refresh times, the per-run cap, and whether the update on offer fixes a finding from either source.

### Bringing a VM to 10.28

`doas wasp-upgrade.sh apply`. The upgrade installs the tools and the new mu-plugin, and runs the 10.28 step that adds the boot wait to `wp-container`. Nothing else changes until it is used:

- a site whose header was fixed by hand: `doas wp-hardening.sh embeds status` adopts the edit;
- a Proxmox-backed VM: `doas wasp-offsite-backup.sh hypervisor "<where>"`;
- a VM whose VLAN cannot reach its own public address: `TLS_CHECK_ADDR=<proxy inside address>` in `vars.sh`, then `doas wp-hardening.sh tls`.

A Hive installed before 10.28 needs `apk add logrotate` and the stanza in `install-hive.sh` (section 6), added by hand.

## 10.27 — The site's mail through the client's own server

Every VM sent all of WordPress's mail through one relay, the operator's, set at install. That suits WASP's alerts, but not a client's contact forms: their enquiries arrived from the operator's address, through the client's own mail filter, which may quarantine mail from a server it does not know. Most clients use Microsoft 365 or Google Workspace, and Microsoft turns password-based SMTP off by default at the end of December 2026.

- **Two paths, decided per message** (`01-wpvm-smtp.php`, now "WASP — Mail Transport"):
  - **Operator relay, always:** WASP's security alerts (`X-WASP-Alert`), lockout notices (now tagged `X-WASP-Mail: operator`), `wp-mail.sh test`, and the host-side mail (backups, heartbeat, reports). A client changing their mailbox can never silence an alert.
  - **The client's server, when set up:** everything else WordPress sends, from contact forms (MetForm, Contact Form 7, WPForms, Elementor, WASP's own handler) to password resets and notifications. Without a client server, the relay as before.
- **Microsoft 365 through Graph.** The message WordPress built (attachments, Reply-To, HTML, Bcc) goes as MIME to `sendMail`, signed in with the client's app registration (client credentials). It uses HTTPS through the egress proxy to two hosts: no SMTP AUTH, no port 25, no firewall pin to drift. README, "Microsoft 365 for the site's mail", gives the admin's steps, including scoping the app to one mailbox with Exchange RBAC for Applications.
- **SMTP submission** on 587 (STARTTLS) or 465 (TLS) with a mailbox password or app password: Google Workspace, other hosts, Microsoft 365 while its tenant allows SMTP AUTH. Port 25 is refused.
- **Nothing lost when the client's path fails.** An expired secret, a changed password, Microsoft refusing, or a message over Graph's 4 MB request limit all end the same way: the message goes through the operator relay, From the relay's address, Reply-To still the visitor, marked `X-WASP-Mail-Fallback`. `wp_mail()` still succeeds, so the form shows no error. The reason is logged in one line, without Microsoft's trace lines or the secret.
- **`wp-mail.sh client`**: `status` (transport, mailbox, secret expiry, egress, recent fallbacks), `setup`, `test <addr>` (a fallback counts as a failure, with the reason), `off`. Settings go in `/home/wpuser/wp/secrets/client-mail.ini`, `0440 root:www-data`, as data with secrets encoded. `setup` adds Microsoft's two hosts (`wasp-egress.sh reconcile`) or re-pins the firewall to the client's SMTP server. Menu: Diagnostics, 13 to 15.
- **`validate-wordpress.sh`** checks the client settings' permissions and the Microsoft 365 secret's expiry (warning 30 days ahead, failing once expired). It also checks Microsoft's hosts are allowed and warns on a recent fallback.
- **`wp-hardening.sh smtp-repin`** pins the relay and the client's SMTP server in one rule, and says so when the ruleset has no pinned rule, instead of reporting success.
- **Fixed in `wp-mail.sh`:**
  - `setup` changed the relay and left the firewall pinned to the old one, so mail to a new relay was dropped. It now records the host and re-pins.
  - `log` looked in an undefined folder and always said "not found".
  - `status` never compared the relay with the firewall pin, because it never read the relay's host.
  - `setup` died without a terminal on `stty`, and no longer needs `install`, which some BusyBox builds lack.
- **Tests.**
  - `test-mail-wordpress.sh` (new, 32 cases) runs on real WordPress through `wp_mail()`, against two SMTP servers speaking STARTTLS and AUTH, with Microsoft's endpoints stood in. It covers each path and sender, Reply-To, envelope, attachment and Bcc through Graph, the fallback on a dead server, a refused send, a bad secret and an oversized message, and a half-written settings file.
  - `test-smtp-config.sh`, 68 cases: client setup for both transports, port 25 refused, the secret stored exactly and never in the clear, status, test, off, the relay's re-pin, and `smtp-repin` covering both servers.
  - `test-egress-reconcile.sh`, 43 cases: Microsoft 365 adds its two hosts; SMTP adds none.

### Bringing a VM to 10.27

`doas wasp-upgrade.sh apply`. Nothing changes until `wp-mail.sh client setup` is run: without it every message takes the relay, as before.

## 10.26 — Upgrades add the egress a VM needs

A field site running Ultimate Addons for Elementor was denied `support.brainstormforce.com` 134 times in a week. The plugin had installed fine and then could not reach its licence and update server, and nothing said so except the proxy log. The same scan reported a tax article as spam because it named a casino among the workplaces where tips are earned.

- **`wasp-egress reconcile`** adds what this VM needs and the allowlist lacks:
  - WordPress's own update servers, `.wordpress.org` and `.w.org`;
  - for each commercial plugin or theme **installed** on the VM (its directory exists), the server its licence and updates come from: Elementor Pro, Ultimate Addons for Elementor and Astra Pro (`support.brainstormforce.com`), the Wordfence plugin (`noc1.wordfence.com`), WPVulnerability, Divi and Extra, WPBakery, Beaver Builder, Kadence Pro and GeneratePress Premium. README, "Egress the VM needs", has the table.

  It only adds. It never re-adds an entry removed with `wasp-egress deny` (which now records the removal); `allow --permanent` restores one. It does not add a parent such as `.wordpress.org` beside narrower entries, which Squid refuses as a whole file, and says so. It writes in place, so Squid keeps reading the same file, and puts the previous list back if Squid rejects the new one. `--check` prints the plan and changes nothing.
- **`wasp-upgrade.sh`.** `check` lists the egress it would add (`+ egress <host>  (<why>)`). `apply` adds it after the files and upgrade steps, on every upgrade, including one that changes nothing else. `rollback` leaves egress entries in place and lists them with how to remove one: the allowlist is read by Squid through its inode, and a rollback should not narrow what the site needs.
- **`wasp-egress discovery`** names a denied host an installed plugin needs, with `reconcile` as the fix. It also recognises `support.brainstormforce.com` and `www.wpvulnerability.net`, and labels the probes `wasp-egress test` makes (`example.com`, `1.1.1.1`, `169.254.169.254`) as its own.
- **What it does not add.** WASP's own host tools (vulnerability feeds, CrowdSec, GeoIP, packages) run on the host, not through this proxy, and need nothing here. A single `www.wpvulnerability.net` denial comes from a plugin inside WordPress, not from WASP. Free plugins and themes update from wordpress.org.
- **Spam wording without a link.** One spam word in ordinary writing is no longer spam. Wording with no spam link is reported when it is:
  - dense: one spam word in every 40 words or fewer ("Best online casino bonuses in Italy");
  - hidden by its styling;
  - pasted from a Google Sheet.

  Spam with a link is still reported by its link, and a spam title by the title test. The scan's count, the cleaner and the import scan share the one test (`wcs_post_is_spam`), so the article's 34 revisions are no longer counted either.
- **Tests.**
  - `test-egress-reconcile.sh` (new, 41 cases, host shell and BusyBox): additions with their reasons; nothing for free or uninstalled plugins; in-place writes; idempotence; deny respected and restored; narrower entries; a refused list restored; discovery hints.
  - `test-upgrade.sh`, 82 cases: the plan lists the missing entry and not the present ones; apply adds it and reloads Squid; rollback keeps it and says so.
  - `test-links.php`, 47 cases: a long article mentioning a casino once is not spam, nor the Elementor widget holding it; a short blurb, hidden wording and Sheets-pasted wording still are.

### Bringing a VM to 10.26

A VM on 10.25 runs menu 24 and Enter, or:

```sh
doas wasp-upgrade.sh apply
```

A VM older than 10.25 needs the one manual fetch shown under 10.25 below. Either way the plan lists any egress it will add, before the `UPGRADE` prompt.

## 10.25 — One-step upgrades

Upgrading a VM meant downloading a release, unpacking it, and typing its path at the menu prompt. An operator stopped at that prompt, unsure what to type. The tool now gets the release itself.

- **`wasp-upgrade.sh check` and `apply` with no release** download the newest from the project's `main` branch, or from `WASP_RELEASE_URL` in `vars.sh` (https only). The download gets the same checks as a copied file:
  - its signature against the key pinned on the VM, then every file against the manifest, with unlisted files refused;
  - the archive itself: absolute or `../` paths and links are refused.

  Fetching changes nothing on the VM. A failed download says why and how to name a release instead.
- **`apply` downloads again and shows the plan before the `UPGRADE` prompt,** so what is confirmed is what gets applied. `check` says so, and names the file it saved for anyone who wants exactly the release they checked.
- **The menu.** Options 23 and 24 now read "the newest release" and need only Enter. A path still works for a release already on the VM.
- **The weekly report says what it is waiting for.** On a terminal it prints that it is checking every component and that this can take minutes. An operator took the silence for a hang. Cron mail is unchanged.
- **Tests.** `test-upgrade.sh` has 76 cases under the host shell and BusyBox. The new ones fetch and check without a release named, confirm fetching changes nothing, refuse a hostile fetched archive, report a failed download, and refuse a plain-http URL.

### Bringing a VM to 10.25

The tools installed on a VM before 10.25 cannot fetch, so this one upgrade is still done by hand:

```sh
doas sh -c 'rm -rf /root/wasp-up && mkdir -p /root/wasp-up && cd /root/wasp-up && wget -qO- https://github.com/ironveilsystems1/WASP/archive/refs/heads/main.tar.gz | tar xz'
doas sh /root/wasp-up/WASP-main/payload/bin/wasp-upgrade.sh apply /root/wasp-up/WASP-main
```

From 10.25 on, every later upgrade is menu 24 and Enter, or:

```sh
doas wasp-upgrade.sh check
doas wasp-upgrade.sh apply
```

## 10.24 — Alpine-only bugs, found by CI on Alpine

The CI workflow added in 10.22 ran on real Alpine for the first time and found four bugs that had shipped for many releases. Each fails silently, and only on Alpine, which is what every VM runs. The check suite's BusyBox pass never saw them: the build host's BusyBox is linked against glibc, so it borrows glibc's `date` parsing and regex engine. Alpine's BusyBox uses musl.

- **Vulnerability exceptions expired the day they were granted.** `update.sh` computed the expiry with `date -d "+90 days"`. BusyBox `date` has no relative dates, so the fallback gave today's date. An operator who accepted a finding for 90 days was blocked again by the next update.
- **"Expiring soon" never fired.** `wp-hardening.sh exceptions` and the weekly check computed the warning date with `+14 days` and fell back to today, so no exception was ever reported as about to lapse.
- **`security.txt` was written already expired.** `wp-hardening.sh security-txt` used `+1 year` and fell back to now. RFC 9116 treats an expired file as stale, so the contact it publishes looked out of date from the moment it was written.
- **The import scan's hidden-link check never ran.** Its pattern used `[^<]{0,300}`, and musl refuses a repeat count over 255. `grep` failed, the count was empty, and every import scan reported no hidden links.
- **Fixed.**
  - Every date is now an epoch offset (`date -d "@$(( $(date +%s) + N * 86400 ))"`), which BusyBox and GNU `date` read the same way. `update.sh` and `security-txt` refuse to record a date they could not work out, where before they recorded a wrong one.
  - The pattern is `{0,250}`.
- **New check.** `test/check-busybox-compat.py` fails on a relative `date` or `touch` date, and on a regex repeat count over 255 in a shell script. It finds all seven instances in 10.23.
- **Tests that only GNU could run.**
  - Two tests aged files with `touch -d '5 days ago'`; they now use epoch dates.
  - `test-alerts.sh` counted GNU `diff`'s `<`/`>` lines, which BusyBox `diff` does not print by default.
  - The nft tests now report when `nft` is present but may not check a ruleset (it needs `CAP_NET_ADMIN`). Before, "a broken ruleset is rejected" passed for the wrong reason in that case.
- **CI.**
  - The Alpine container gets `CAP_NET_ADMIN` and PHP's curl extension.
  - `actions/checkout` is v5, which runs on Node 24; v4 drew the Node 20 deprecation warning.
  - The Alpine job stays `continue-on-error` until its first green run.

### Bringing a VM to 10.24

No upgrade step. It replaces `update.sh`, `wp-hardening.sh` and `wp-import.sh`.

- **Exceptions already accepted on a VM** carry the wrong expiry date (the day they were granted). List them with `doas wp-hardening.sh exceptions`.
- **A `security.txt` written before** carries an expired date. Re-run `doas wp-hardening.sh security-txt <contact>`.

```sh
doas sh /root/wasp-10.24/payload/bin/wasp-upgrade.sh check /root/wasp-10.24
doas sh /root/wasp-10.24/payload/bin/wasp-upgrade.sh apply /root/wasp-10.24
```

## 10.23 — No false spam from ordinary words

Found the same night 10.22 was built, on the site it was cleaning. After `clean --revisions` deleted every revision holding spam, `wp-links.sh spam` still reported "115 saved revision(s) also hold spam". All 115 belonged to the Home page, and none held spam. The page says the company are *specialists*.

- **Two tests used two definitions of spam.**
  - **The cleaner** judges each revision with the scanner's real test: links to spam domains, spam wording as whole words, Elementor widgets.
  - **The scan's revision count** was an SQL `LIKE` on five words anywhere in the text, and "cialis" is inside "spe**cialis**t".
- **The same flaw in the domain and address tests.** They match word fragments because domains and slugs run words together ("bestcasinoslots"). "cialis" matched *specialist*, *socialism* and *specialised*, and "casin" matched *casing*. Run against 10.22, the new test shows what that did:
  - a link to a supplier such as `stonespecialists.example` was a spam link;
  - `clean --links` would have accepted that domain;
  - `clean --revisions` would have deleted the page revision that held the link.
- **Fixed.** `cialis` and `casin` no longer match those words: `(?![tme])` and `(?!g)` in PHP, `([^tme]|$)` and `([^g]|$)` in the shell. `buycialisonline`, `cialis20mg` and `casino` still match. The change is made in all four places that carry the lists:
  - the content scanner;
  - the save-time alert (`07-wasp-alerts.php`);
  - the import scan's two shell copies;
  - the SQL pre-filter, which strips the regex syntax.
- **One test for posts and revisions.** `wcs_post_is_spam()` is now in the scanner, and the cleaner calls it. The scan's revision count uses SQL only to narrow the candidates, then the same test, so the count is exactly what `clean --revisions` would delete.
- **Tests.**
  - `test-links.php`: specialist, socialism and window casing are not spam; pill and casino domains still are; a page about specialists linking a supplier named so is clean (42 cases).
  - `test-links-wordpress.sh`, on real WordPress: a Home page about specialists with two revisions, plus a page that held a spam link for one save. The scan's count must equal the cleaner's list, and the Home revisions must be in neither (20 cases with Elementor). Against 10.22 this case fails: the scan counted 3 and the cleaner 2, where the right answer is 1.
  - `test-links.sh` compares the PHP and shell spellings of the lists after translating one into the other.

### Bringing a VM to 10.23

No upgrade step of its own. 10.23 replaces the scanner, the cleaner, `wp-import.sh` and the alert mu-plugin:

```sh
doas sh /root/wasp-10.23/payload/bin/wasp-upgrade.sh check /root/wasp-10.23
doas sh /root/wasp-10.23/payload/bin/wasp-upgrade.sh apply /root/wasp-10.23
```

## 10.22 — Readable status, CI, cleaner crawls

This release changes what the repository says about itself as much as what it does. It acts on three suggestions from a review of the project, plus two fixes from cleaning up a client site.

- **`TODO.md` sorted by evidence.** The old file was 783 lines of history, and it contradicted itself: the offsite restore was CLOSED in one section and still awaiting hardware in another. The new `TODO.md` sorts every capability into three categories:
  - proven on hardware;
  - proven in automated tests only;
  - proven as a mechanism that each client deployment must show again with its own keys.

  Each entry says what backs it. The file then lists what is open and what was decided against, with the reason. The old file is kept unchanged in `docs/history/TODO-HISTORY.md`.
- **Subsystems.** `ARCHITECTURE.md` maps every shipped component to one of five subsystems:
  - Core: provisioning and lifecycle;
  - Security: hardening, detection and remediation;
  - Recovery: backup, restore and integrity;
  - Import: migration and inspection;
  - Hive: fleet monitoring.

  Nothing moves on disk: tool paths on every VM, the upgrade map and the integrity check depend on them. `test/check-subsystem-map.py` fails when a component is in no subsystem or in two, or when the map names something that no longer ships.
- **CI.** `.github/workflows/checks.yml` runs on every push and pull request:
  - the full suite on Ubuntu, as root, with BusyBox;
  - the content tools against real WordPress 6.8.3, with WP-CLI 2.12.0 pinned by checksum; a skipped run fails the job;
  - the shell suite inside Alpine, with only BusyBox's tools;
  - on `main` and tags, the release signature and every file against the manifest.

  CI never signs. The key stays offline, because every VM verifies upgrades against it: a key held by CI would let anyone who compromised CI ship a verified release to the fleet. The Alpine job was written without access to an Alpine image. It is marked `continue-on-error` until its first green run.
- **The link crawler ignores `fax:` links.** `wp-links.sh broken` read `href="fax:…"` as a relative path, so a header fax link showed up as a missing page under every page: 22 false 404s on one site.
  - **Non-web links:** any link with a scheme other than http or https is no longer treated as a path. Schemes a phone or desktop hands to an app (`tel:`, `sms:`, `geo:` and the like) are skipped.
  - **Links no browser opens:** `fax:` and other unknown schemes are listed separately, once each, with how many pages carry them. They do not count as broken.
- **Typed confirmations ignore pasted spaces.** `CLEAN`, `UPGRADE`, `ROLLBACK`, `IMPORT`, `REMEDIATE`, `PURGE` and `REPLACE` now ignore spaces and a stray carriage return. A pasted `CLEAN ` was refused on a client site, and nothing was applied: safe, but confusing.
- **Tests.**
  - `test-links.sh` has cases for `fax:` and `tel:` links (72 cases, host shell and BusyBox).
  - `check-subsystem-map.py` is new.
  - The CI WordPress step was run locally the way Actions runs it (18 passed, without Elementor).

### Bringing a VM to 10.22

The same as 10.21, with no upgrade step of its own:

```sh
doas sh /root/wasp-10.22/payload/bin/wasp-upgrade.sh check /root/wasp-10.22
doas sh /root/wasp-10.22/payload/bin/wasp-upgrade.sh apply /root/wasp-10.22
```

## 10.21 — Older VMs trust only their proxy

Found while bringing a VM provisioned at 10.4 up to 10.20. The 10.15 upgrade step reported that it could not complete. Apache in that VM still trusted three private ranges as proxies, although both of the files the step repairs were correct.

- **The cause.** The WordPress image ships its own `conf-enabled/remoteip.conf`. It declares 10/8, 172.16/12 and 192.168/16 as internal proxies, so Apache accepts `X-Forwarded-For` from any private address, not only the configured proxy. Any host on a private network that can reach the VM directly could therefore choose the client address Apache logs, CrowdSec bans and the wp-admin rules match. VMs provisioned from 10.6 mount an empty file over it, recorded in `wp-run-extra.env` so that the GeoIP rebuild, the boot service and `update.sh` all keep it. A VM provisioned earlier has neither, and `remoteip-fix` only looked at WASP's two files.
- **Fixed.** `wp-hardening.sh remoteip-fix` now also finds the image's file when it is live and when the mount is missing from `wp-run-extra.env`.
  - **The repair.** It records the mount as its own line in `wp-run-extra.env`, keeping what the install recorded. It also disables the image's file in the running container, so the fix takes effect now rather than at the next rebuild.
  - **A failure puts everything back.** A failed configtest restores the env file and the image's file, and restarts nothing.
  - **No env file.** A VM without `wp-run-extra.env` gets the immediate fix. The repair reports that the fix will not survive a rebuild, and does not create the file blind, because that file also carries the site address and mail settings.
- **The live check asks Apache.** It reads the directives from the files `apache2ctl -D DUMP_INCLUDES` lists. It used to search all of `/etc/apache2`, which also found the disabled original in `conf-available`.
- **New upgrade step.** The 10.21 upgrade step runs the check, and the repair where needed, on every VM. VMs that had already passed 10.15 get it too. VMs provisioned from 10.6, and one fixed by hand, are recognised and left alone.
- **Egress discovery names what it recognises.** `wasp-egress discovery report` names the Wordfence plugin's servers (`noc1.wordfence.com`), IndexNow, server-side Google Fonts, Gravatar and GitHub, and says when each is needed.
  - **Why Wordfence matters.** A site running the plugin without access to its servers keeps stale firewall rules and malware signatures without saying so. The `www.wordfence.com` entry on the default list is WASP's own vulnerability feed, not the plugin's.
  - **`wasp-egress status`** points to the report.
- **No duplicate module warning.** New builds load `mod_remoteip` in `wp-security.conf` only if nothing else has. This removes `AH01574: module remoteip_module is already loaded` from every Apache start. Existing VMs keep the harmless warning, because that file is build-time configuration.
- **Tests.** `test-remoteip-fix.sh` adds a VM provisioned before 10.6 and covers:
  - the check;
  - the repair, including the mount recorded once and the original line kept;
  - sourcing the result;
  - a second run as a no-op;
  - the field hand fix, recognised;
  - a failed configtest and a failed disable, both fully put back;
  - a missing env file;
  - a VM needing every repair at once.

  It now has 70 cases under the host shell and BusyBox. `test-upgrade.sh` asserts that the 10.21 step runs.

### Bringing a VM to 10.21

```sh
doas sh /root/wasp-10.21/payload/bin/wasp-upgrade.sh check /root/wasp-10.21
doas sh /root/wasp-10.21/payload/bin/wasp-upgrade.sh apply /root/wasp-10.21
```

A VM with WASP's 10.15 remoteip form already restarts nothing for the 10.21 step. A VM that needs the repair restarts WordPress once, for a few seconds.

## 10.20 — GeoIP VMs upgrade cleanly

Found by the first fleet upgrade to 10.19: `wasp-upgrade.sh check` reported `update.sh: MODIFIED since it was installed` on the two VMs with GeoIP filtering, and refused to go on. Nobody had tampered with them. WASP had made the change itself.

- **The cause.** `wp-geoip-setup.sh` ran `sed -i` on `/usr/local/bin/update.sh` to rewrite its `PINNED_WP_VER` line. It does this when GeoIP is set up and again every time `update.sh` rebuilds GeoIP after a WordPress update. That line is only `update.sh`'s fallback: `/etc/wp-install/pinned.env` holds the pin. But the edit left the installed tool different from its signed copy:
  - `wasp-verify-integrity.sh` reported it on every GeoIP VM;
  - the weekly `watch-integrity` alert would have emailed it every week;
  - `wasp-upgrade.sh` blocked as it should for an edited root tool.
- **Fixed.** GeoIP setup no longer touches `update.sh`.
- **For VMs already edited.** `wasp-upgrade.sh` recognises a difference confined to `update.sh`'s `PINNED_WP_VER` line as WASP's own old edit. It says so in the plan and replaces the tool. Any other difference still blocks.
- **New check.** `test/check-tool-self-edit.py` fails when any script writes, `sed -i`s or `tee`s a signed tool outside the stages and the upgrader. A tool's bytes stay the bytes that were signed; state goes in a state file.
- **Plan fix.** A retired cron line is listed once. It appeared twice when Lynis's cron file was installed. Removing it was already correct; only the listing doubled.
- **Tests.** `test-upgrade.sh` gains a VM with GeoIP's old `update.sh` edit and an installed Lynis cron line (64 cases, host shell and BusyBox).

### Bringing a VM to 10.20

On a VM that was blocked on `update.sh` by 10.19's check, nothing is needed beyond running 10.20's `wasp-upgrade.sh`, from the release as before:

```sh
doas sh /root/wasp-10.20/payload/bin/wasp-upgrade.sh check /root/wasp-10.20
doas sh /root/wasp-10.20/payload/bin/wasp-upgrade.sh apply /root/wasp-10.20
```

## 10.19 — Spam in any builder or theme

10.17 and 10.18 found and removed content spam as Elementor stores it. Sites built otherwise kept theirs where the scan never looked:
- link settings in block JSON and in shortcode attributes (Divi's `button_url`, WPBakery's URL-encoded `link="url:…"`);
- page data other builders keep in post meta;
- footers in the site editor;
- footer text in the Customizer.

### The scan (`wp-links.sh spam`)

- **URLs outside `<a href>`.** It reads links wherever they are stored: block settings, shortcode attributes, builder link fields, bare in the text. JSON-escaped (`https:\/\/`) and URL-encoded (`https%3A%2F%2F`) forms are undone first.
- **Every builder's page data in post meta.** A cheap SQL pre-filter feeds it Beaver Builder, Bricks, Oxygen, Breakdance, SiteOrigin, Thrive, Brizy (base64), Themify and Cornerstone data, plus SEO titles and descriptions. Each is labelled ("Beaver Builder layout"). Caches, edit locks and oEmbed data are skipped.
- **Theme settings and other site options.** It reads the Customizer (`theme_mods_*`) and Divi, Avada, Astra, GeneratePress, Kadence and Blocksy options, each with where it is edited. Any other setting is read for links only, never for wording. Transients, cron and rewrite rules are never read.
- **Named by part.** Site-editor templates and template parts, patterns, and Divi, Beaver, Bricks, Oxygen and Avada theme-builder parts are each named as what they are.
- **One command at the end.** "What to do" is no longer Elementor-only: it gives the `clean --links` command naming the spam domains found.

### `wp-links.sh clean --links <domains>`

- **Removes every link to those domains**, wherever it is stored:
  - post content (classic, the block editor and block plugins, Divi/WPBakery/Avada shortcodes);
  - every builder's post meta (arrays and objects keep their shape; JSON is decoded and re-encoded);
  - Elementor data (through Elementor's own save);
  - theme and Customizer settings and sidebar widgets.

  A menu item pointing there is deleted.
- **The unit around the link goes only when nothing but spam is left** once the link is out: a pasted Sheets cell, a paragraph, list item or heading, a leaf block, a self-closing block whose setting points there, a shortcode module (paired or self-closing), an Elementor widget. A real paragraph with a link slipped into it keeps its words.
- **Only spam domains are accepted.** A domain must read as spam by the scanner's test and must not be the site itself; anything else is refused.
- **`report` lists** each spam domain, the places that link to it, and the `--links` command.
- **Written directly.** Content and builder meta go straight to the database, so no content filter rewrites the rest of the page and no SEO ping fires.
- **Caches cleared afterwards:** Elementor, Beaver Builder and Divi, plus WP Rocket, W3 Total Cache, WP Super Cache and LiteSpeed when present.
- **Two fixes, found on real WordPress:**
  - `--title` now slashes its value for `wp_update_post`;
  - `--widgets` without Elementor active treats a page's stale HTML copy holding spam *wording* as a problem (exit 1, "click Update"), not only one holding a link.

### The save-time alert

- **More places watched:** any builder's page data saved to post meta, and any setting saved or added (`added_option` too). That covers theme and Customizer settings, not only sidebar widgets.
- **Links in any form:** JSON-escaped, URL-encoded, serialized arrays and objects.
- **Kept quiet:** transients, cron and plumbing are never judged.
- **The email** now gives the `clean --links <domains>` command, and `--widgets` too when the spam was in Elementor widgets.

### Tests

| Test | Cases |
|---|---|
| `test/test-links-wordpress.sh` (new) | the scan and the clean-up on **real WordPress 6.8 and MariaDB**, seeded as each builder and theme stores spam: classic, blocks with a block plugin's button, Divi, URL-encoded WPBakery, Beaver Builder objects, Elementor, a site-editor footer, the Customizer, a widget, a menu, an article. 19 with Elementor active, through its own save; 18 without. A preview leaves the tables' checksums unchanged; after `--links` the scan finds nothing; real content, the Beaver objects, other theme settings and the real menu item stay, and the block content still parses. Skips without `WASP_TEST_WP` and `WASP_TEST_WPCLI` |
| `test-links.php` | +13: each builder, theme setting and template; ordinary images, query strings, caches and theme credits not flagged |
| `test-links-clean.php` | +20: every removal function per builder, the spam-only rule, refusals, end-to-end through the stand-in |
| `test-alerts.php` | +2: Beaver meta, Divi, URL-encoded WPBakery, theme and site settings; caches, plumbing, wording and ordinary links stay quiet |
| `test-links.sh` | +2: `--links` passed and validated |

### Bringing a VM to 10.19

```sh
doas wasp-upgrade.sh apply /tmp/wasp-10.19-2026-11-14.tar.gz
```

On a VM older than 10.18, run it from the release once:

```sh
doas tar xzf /tmp/wasp-10.19-2026-11-14.tar.gz -C /root
doas sh /root/wasp-10.19/payload/bin/wasp-upgrade.sh apply /root/wasp-10.19
```

## 10.18 — Upgrades a VM runs itself, and cleaning spam up

### `wasp-upgrade.sh` (new): verified, planned, repeatable upgrades with rollback

Until now each release's CHANGELOG ended with a block of commands to paste on every VM, and each release added to it: copy the payload, install the tools, install a new mu-plugin, rewrite one cron line, append two more. Pasted by hand across a fleet, that drifts, and nothing checked that the release being pasted was the signed one.

- **`check <release>`** takes the tarball or its unpacked directory and changes nothing.
  - **Verifies:**
    - the minisign signature on `MANIFEST.sha256`, against the key pinned on the VM at build (`release.pub`), never one the release brings;
    - every file against the manifest;
    - that nothing under `payload/` is unlisted.
  - **Refuses:**
    - an unsigned release, unless `--unsigned`;
    - a tarball with absolute or `../` paths, or links.
  - **Plans:**
    - tools, mu-plugins, rules and cron lines that change, with line counts (`--diff` for the lines);
    - the version steps that will run;
    - build-time configuration that changed upstream, which is reported and never replaced.
- **`apply <release>`** works in this order:
  1. the same verification and plan;
  2. every new mu-plugin checked by PHP inside the wordpress container;
  3. a backup of everything it will touch (`/var/lib/wasp-upgrade/backups/`, newest five kept);
  4. the changes, from the new release's `payload/upgrade/files.map`;
  5. each version's step (`payload/upgrade/hooks/<version>.sh`);
  6. checks: PHP on each mu-plugin, the site's health, and the tooling against the manifest. A mu-plugin that fails PHP's check after install is put back at once.
- **Blocked by an edited tool.** A tool or mu-plugin that differs from what was installed blocks the upgrade, because an edited root script is evidence. `--force` overwrites it after you have looked.
- **Keeps this VM's settings:**
  - mu-plugins are rendered with the VM's own login slug and two-factor enforcement and grace, read from the installed files rather than vars.sh;
  - cron lines are added once and removed when retired (`cron-retired.txt` covers VMs upgraded by hand);
  - an operator's moved schedule and their own lines are kept.
- **Repeatable and reversible.** A second `apply` changes nothing. A downgrade is refused. **`rollback`** restores the last backup exactly and removes what the upgrade added. **`status`** shows the version, history and backups.
- **Version steps:**
  - 10.15: `wp-hardening.sh remoteip-fix`, when the check says it is needed;
  - 10.16: `wasp-alerts.sh setup` where no alerts.ini exists.
- **Guarded by `test/check-upgrade-map.py`.** It fails when a stage installs a payload file the map does not cover, or a tool no stage installs. New VMs get `wasp-upgrade.sh` from stage 08.
- **Menu:** Updates → 23 (check), 24 (apply), 25 (status), 26 (rollback).

### `wp-links.sh clean` (new): removing what `spam` found

- **How it saves.** Through WP-CLI and Elementor's own document save (`php-tools/wasp-content-clean.php`), so the page's HTML copy and CSS are rebuilt. A direct database edit leaves them holding the spam. If Elementor's save is unavailable, it writes the data directly and says to re-save the page.
- **What it removes:**
  - `--widgets` takes Elementor widget IDs;
  - `--title <id>=<text>` sets a page title;
  - `--trash` moves posts to the Trash, not deleting them;
  - `--revisions` deletes the revisions that hold spam, judged one by one;
  - `--indexnow` drops the spam entries from Rank Math's log and keeps the rest.
- **Only what is named and tests as spam.** Detection is the content scanner's own, included. A mistyped ID, a real widget, a clean title, a spam replacement title or a clean page is refused, and nothing in that run is applied.
- **Preview by default.** Without `--apply` it only describes the changes.
- **What `--apply` does, in order:**
  1. needs a terminal or `--yes`;
  2. saves the scan, the plan and the IndexNow log to `/var/lib/wasp/evidence/content-spam-<time>/` (0700);
  3. takes a database backup and stops if it fails;
  4. applies the changes, then scans again and says what is left.
- **Supporting changes:**
  - `wp-plugins.sh __wp` runs WP-CLI for WASP's own tools, so there is one definition of how WP-CLI runs;
  - the content scanner skips trashed posts;
  - the widget-text extraction is shared between the scanner and the cleaner.
- **Menu:** Security → 34.

### Spam links alerted as they are saved

- **New `content_spam` event in `07-wasp-alerts.php`.** It covers:
  - a post's content;
  - Elementor data, widget by widget;
  - a menu item's URL;
  - a sidebar widget.
- **What it judges.** Links only, never wording alone. Links to the site itself are ignored, and so are revisions and trashed posts.
- **One email per save.** A save seen by several hooks is one email. It names the page and each widget, gives the `wp-links.sh clean --widgets …` command, and says who saved it and from where. It repeats once a day per page while the spam stays.
- **One switch.** The same `content_spam` key in alerts.ini turns off this alert and the weekly scan's email. `test-links.sh` holds the alert's host list to the scanner's.

### The import scan, and accounts

- **Read from the posts table itself** (`wasp-threats.sh dump-posts`):
  - titles carrying spam;
  - spam articles by address, each with the post ID and the exact `wp-links.sh clean --trash` / `--title` command in the verdict. Revisions are left out.
- **Application passwords the site brings** (`dump-appwd`): listed by account and name, never their hashes, as a REVIEW item. They reach the API without the login page or two-factor, and survive the password changes everyone makes after a compromise.
- **`wp-forensics.sh app-passwords`** lists every one with when it was created and last used, and from where. **`app-passwords revoke <user id>|all`** removes them. Menu: Diagnostics → 12.

### Documentation

- README: "Upgrading WASP on a VM" and "Cleaning up content spam" (with the search-engine steps).
- INCIDENT-PLAYBOOK: "Content spam", from the first alert to the all-clear.

### Tests

| Test | Cases |
|---|---|
| `test/test-upgrade.sh` | 60, host shell and BusyBox: a VM root at 10.14 upgraded to this tree; refusals, plan, block, apply, settings kept, cron, idempotence, lint gate, rollback, downgrade |
| `test/check-upgrade-map.py` | every stage install covered by the map, every tool installed by a stage, hooks named and described |
| `test/test-links-clean.php` | 21: the cleaner against a stand-in WordPress |
| `test-links.sh` | +11: `clean` plumbing (evidence, backup before change, refusals), the alert's word list |
| `test-alerts.php` | +4: the save-time spam alert |
| `test-updraft-import.sh` | +3: spam titles, spam articles by ID, application passwords; now runs the real dump reader |

### Bringing a VM built earlier up to 10.18

From this release on, no blocks of commands to paste. On a VM at any earlier release, run the upgrader from the release once. It installs itself, applies every change since the VM's own version (including the 10.15, 10.16 and 10.17 ones), and runs their steps:

```sh
doas tar xzf /tmp/wasp-10.18-2026-11-14.tar.gz -C /root
doas sh /root/wasp-10.18/payload/bin/wasp-upgrade.sh check /root/wasp-10.18
doas sh /root/wasp-10.18/payload/bin/wasp-upgrade.sh apply /root/wasp-10.18
```

After that: `doas wasp-upgrade.sh apply <next release>`. Sign the manifest first (SIGNING.md); an unsigned release needs `--unsigned`.

## 10.17 — Spam links, broken links, and scan results a person can read

### Spam and broken links: `wp-links.sh` (new)

A real import brought casino links into three live pages, a casino advert into a page title, and spam articles that Rank Math's IndexNow had announced to search engines. Every file and signature check passed, because this is content, not code. Separately, an online link checker could not reach the site at all.

- **`wp-links.sh spam`** runs `payload/php-tools/wasp-content-scan.php` inside the wordpress container. The script is fed in on stdin; nothing is added to the site.
  - **What it reads:** the database directly, read-only, without loading WordPress.
  - **Where it looks:** posts, pages, drafts, Elementor templates, widget by widget inside Elementor's page data, menus, sidebar widgets and the IndexNow log.
  - **What each finding names:** the page, its status, who last saved it, and the Elementor widget ID to delete. Findings pasted from a Google Sheet or hidden with CSS are marked as such.
  - **Also reported:** revisions that still hold spam, and an inventory of every outside domain the site links to.
  - **Clean sites stay clean:** "slotted posts", a pricing table pasted from Sheets, supplier links and footer credits are not reported.
- **`wp-links.sh spam --notify`** runs weekly from cron and emails only when spam is found. Turn it off with `wasp-alerts.sh off content_spam`.
- **`wp-links.sh broken`** crawls the site through the reverse proxy, as a visitor does.
  - **What it reports:** missing pages, images and files, each with the pages that link to it, plus server errors and certificate problems (for example a `www.` link the certificate does not cover).
  - **How politely:** it sends a browser identity, which the site requires, and fetches one page a second.
  - **What it never touches:** login, admin, login-slug, API and search paths.
  - **Other sites:** their links are listed by domain, not fetched (the VM's outbound traffic is limited), with the command to check them from a workstation.
- Menu: Security → 32 (spam) and 33 (broken).

### The import scan, readable

- **New content section, run on the dump before it is loaded:**
  - links to gambling, pharmacy or adult domains, read through Elementor's JSON and SQL escaping;
  - Google Sheets pastes;
  - links hidden with CSS;
  - spam article addresses on the site's own domain, including from the IndexNow log.

  It uses the same word lists as the content scanner, and `test-links.sh` fails if they drift.
- **A verdict that says it in words:**
  - **A headline:** `ACTION NEEDED`, `REVIEW BEFORE IMPORTING` or `CLEAN`, with the counts.
  - **One line per kind of finding:** for example "5 × PHP file(s) where only images and documents belong (uploads)", and what happens to it: "quarantined at import", "locked at import", "remove after import (wp-links.sh spam)".
  - **The next commands, in order.** Before, the verdict was two numbers and a pointer to a report command that did not exist.
- **The report now exists:**
  - `wp-import.sh scan` saves the whole scan as plain text in `meta/scan-report.txt`, ending with every file finding and its full path;
  - `wp-import.sh report [id]` shows it.
- **Counts come from the findings record, one row per file.** Counting `[CRITICAL]` lines in the output stops being a count once findings are grouped.

### The malware scan, readable (live sites and imports)

- **Grouped by rule.** Signature matches are grouped as `[SEV] rule — N file(s)`, with:
  - what the rule means in plain words, from the new `wp-malware-scan.sh explain <rule>`;
  - the first eight files;
  - "… and N more", pointing at where every file is listed;
  - the advice once per rule, not once per file.

  An import had printed the same two lines 28 times.
- **Short paths.** Paths on finding headlines are relative to the scanned site. Full paths stay in the findings record, the JSON, the alert email and copy-paste commands.
- **Full list for callers.** `WASP_FINDINGS_OUT` lets a caller keep the full record; `wp-import.sh` uses it for the saved report.

### Tests

| Test | Cases |
|---|---|
| `test/test-links.php` | 24: the content scanner, on fixtures shaped like the real import plus the legitimate content that must not be flagged |
| `test/test-links.sh` | 38, host shell and BusyBox: a real local web server crawled; never-requested paths verified from its request log; word-list consistency; spam plumbing and notify |
| `test-updraft-import.sh` | +10: content checks on a dump with Elementor-escaped spam, the verdict, the saved report and `report` |
| `test-malware-scan.sh` | +5: grouping, relative paths, advice once per rule, "and N more", the full record |
| `test-alerts.sh` | updated for the eleventh event |

### Bringing a VM built earlier up to 10.17

As for 10.16 (that section has the full block). The staged payload copy now also brings `php-tools/`. Add the weekly line:

```sh
grep -q 'wp-links.sh spam' /etc/crontabs/root || \
  echo '40 4 * * 2 /usr/local/bin/wp-links.sh spam --notify >/dev/null 2>&1' >> /etc/crontabs/root
wp-links.sh spam
```

## 10.16 — Security alerts, and fixes from a real import

### Security alerts

WordPress and the VM now email the operator about security-relevant changes. Managed with `wasp-alerts.sh`, and under menu → Diagnostics → 9–11.

**From WordPress** (`payload/mu-plugins/07-wasp-alerts.php`):
- administrator added, promoted, demoted or deleted
- administrator sign-in from an address that account has not used in 90 days
- administrator password or email changed, or a reset requested
- application password created
- two-factor turned off or changed
- plugins and themes installed, updated, activated, deactivated, deleted or switched, and core updated
- site address, admin email, open registration or default role changed

**From the VM**, through `wasp-alerts.sh` on cron:
- **`watch-site`:** the site down for 10 minutes, its recovery, and a reminder every 6 hours in between
- **`watch-admins`:** the administrator list as the **database** holds it, so an account inserted with SQL is caught
- **`watch-integrity`:** plugin files that no longer match wordpress.org, or WASP's tools modified. This replaces the weekly `wp-plugins.sh verify`, which only logged.

How it behaves:
- **Settings.** They live in `secrets/alerts.ini`, mounted read-only into WordPress, so a wp-admin session cannot turn alerts off or redirect them. The recipient is never taken from `admin_email`.
- **Noise control.** One email per request, a quiet window per event, and a ceiling of 20 an hour with one notice when it is reached. Sign-ins are remembered per address.
- **No secrets.** No password, reset key or application-password value ever appears in an email.
- **Install.** It is set up from the operator alert email. Without one, nothing is written and `validate-wordpress.sh` warns.
- **Recipient lists.** `wp-notify.sh` now delivers to a comma-separated recipient list.

### Fixes, all found importing a real site

1. **`wp-rotate-secrets.sh smtp` printed ✔ and changed nothing.**
   - **Cause.** It edited `password=` / `AuthPass=` lines, while `smtp.ini` holds `pass_b64 =`. The site kept the old password and failed every login. The relay's brute-force guard then banned the premises' address, and every site behind it lost mail.
   - **Now.** It replaces `pass_b64`, reads the value back before claiming success, and keeps the inode. It prompts twice when no argument is given, so the password stays out of `ps` and history; the menu no longer passes it on the command line. It refuses a file without `pass_b64` and points at `wp-mail.sh setup`.
2. **`wp-mail.sh doctor` always printed `mu-plugin : MISSING`.** `MU_PLUGIN` was never defined.
3. **Mail-override plugins are now named.** `doctor` and a failed `wp-mail.sh test` list active plugins that replace the mailer with their own settings. FluentSMTP came over in an import still aimed at the old host, and the error named WASP's relay.
4. **An UpdraftPlus restore swept every `.sql` file out of the plugins.** LiteSpeed Cache's six `src/data_structure/*.sql` table definitions were moved into `db/`, which broke the plugin and stopped the import over "7 dumps". The sweep is now skipped for UpdraftPlus sets, as it already was for `.wpress`.
5. **Scanner: images.** `php_in_nonphp_extension` matched the three bytes `<?=` by chance inside JPEG data, giving 28 SUSPECT lines on customer photos. `<?=` now counts only outside JPEG, PNG, GIF, WebP, MP4/HEIC/AVIF and PDF. `<?php` counts everywhere.
6. **Scanner: core files.** `wp-malware-scan.sh full` reported 16 HIGH matches in `wp-includes` and `wp-admin` directly under "All core PHP files match the pinned image". A core file whose hash equals the pinned image's is now not reported, and the skip is stated with a count. A **modified** core file is still reported, by YARA and as CRITICAL by the core check. With no readable image, nothing is suppressed.
7. **`wasp-verify-integrity.sh` reported every VM as modified.** It checked the whole release manifest, but a VM never keeps `install.sh`, `lib/` or `hive/`, and keeps `payload/stages/` as `stages/`. It now checks what a VM keeps, under the names it keeps it as. The signature still covers the whole manifest. This had to come before emailing the result weekly.

### Tests

| Test | Cases |
|---|---|
| `test/test-alerts.php` | 15 scenarios for the mu-plugin, against a stand-in WordPress |
| `test/test-alerts.sh` | 52, host shell and BusyBox |
| `test/test-smtp-config.sh` | 24 |
| `test/test-malware-scan.sh` | 9 |
| `test/test-verify-integrity.sh` | 10 |
| `test-updraft-import.sh` | +1 |

Every new test was checked to fail against 10.15.

### Bringing a VM built earlier up to 10.16

VMs do not update their own tooling. Copy the release to the VM, then, as root:

```sh
R=/root/wasp-10.16     # the unpacked release
cp -a "$R/payload/." /etc/wp-install/payload/ && rm -rf /etc/wp-install/payload/stages /etc/wp-install/payload/install-wordpress.sh
cp -a "$R/payload/stages/." /etc/wp-install/stages/
cp "$R/MANIFEST.sha256" /etc/wp-install/; [ -f "$R/MANIFEST.sha256.minisig" ] && cp "$R/MANIFEST.sha256.minisig" /etc/wp-install/
for f in "$R"/payload/bin/*.sh; do install -m 0755 "$f" /usr/local/bin/; done
install -m 0644 "$R/payload/malware/"*.yar /etc/wp-install/malware/
install -m 0644 -o 33 -g 33 "$R/payload/mu-plugins/07-wasp-alerts.php" /home/wpuser/wp/html/wp-content/mu-plugins/
sed -i 's#^30 4 \* \* 1 /usr/local/bin/wp-plugins.sh verify .*#30 4 * * 1 /usr/local/bin/wasp-alerts.sh watch-integrity >/dev/null 2>\&1#' /etc/crontabs/root
grep -q 'wasp-alerts.sh watch-site' /etc/crontabs/root || printf '%s\n' \
  '*/5 * * * * /usr/local/bin/wasp-alerts.sh watch-site >/dev/null 2>&1' \
  '17 * * * * /usr/local/bin/wasp-alerts.sh watch-admins >/dev/null 2>&1' >> /etc/crontabs/root
wasp-alerts.sh setup you@example.com && wasp-alerts.sh test
wasp-verify-integrity.sh
```

Every tool in `/usr/local/bin` is installed from the release. That keeps them identical to the staged copies, which is what the integrity check compares.

## 10.15 — wp-admin reachable through the proxy from the LAN and overlays

### The defect

On every tenant behind the reverse proxy, wp-admin answered its own
administrator with Apache's `Forbidden — You don't have permission to access
this resource`. Internet visitors were unaffected, and the access log showed
their real addresses, so the site looked healthy.

- **Wrong directive.** WASP declared the proxy with `RemoteIPTrustedProxy`,
  which treats what the proxy reports as an *external* address and discards
  private values: `X-Forwarded-For value of 10.20.1.254 appears to be a private
  IP or nonsensical. Ignored`. Administrators reach the proxy from the LAN, or
  over NetBird masqueraded onto it, so their address is always private. Apache
  kept the proxy as the client, and `Require not ip <proxy>` refused it.
- **Declared twice.** The same directive was also written into a second file,
  mounted over `mods-enabled/remoteip.conf`. `mod_remoteip`'s proxy lists
  append, so correcting `wp-security.conf` alone changed nothing.

### The fix

- `wp-security.conf` declares `RemoteIPInternalProxy <proxy>`: one literal
  address, as before. Only a connection *from* the proxy has its
  `X-Forwarded-For` read, and the proxy overwrites that header, so accepting a
  private value does not widen who can set it. The image's danger was its
  RFC1918 ranges, which stay masked.
- The `mods-enabled/remoteip.conf` file that lib/06 stages is now a
  directive-free mask, so the proxy is declared in one place.
- **`test/check-trusted-proxy.py`, rewritten.** It refuses
  `RemoteIPTrustedProxy`, refuses any `RemoteIPInternalProxy` that is not a
  single variable, requires exactly one declaring file, and requires the mask
  to carry no directive. It replaces the 10.4 rule that forbade
  `RemoteIPInternalProxy` outright, which conflicted with the field fix.
- **`validate-wordpress.sh`** asks the running container which declarations
  Apache reads. It fails on the old form, or on anything other than exactly
  one `RemoteIPInternalProxy <proxy>`.
- **`wp-hardening.sh proxy-check`** flags the old declaration and names the
  repair.

### Repairing a VM built by 10.14 or earlier

`wp-hardening.sh remoteip-fix [--check]` performs the repair:

- **Rewrite.** It rewrites the declaration and masks the second file, both in
  place, because they are bind-mounted.
- **Test, restart, verify.** It runs `apache2ctl configtest`, restarts
  WordPress, and confirms that the live container reads exactly one
  declaration.
- **Rollback.** A failed configtest restores both files byte for byte and
  restarts nothing.
- **Refusals.** It refuses a range, a list, an unexpected declaration, or a
  file with none.
- **Already fixed.** A VM repaired by hand with the 10.14 field fix is recognised
  and left alone.

It is available in the menu under Security → 31, next to → 30
(`proxy-check`).

A VM that predates this tool can be repaired from the Proxmox host through the
guest agent:

```sh
VMID=<id>
qm guest exec $VMID -- sh -c 'printf "# masked: mod_remoteip is configured in conf-enabled/wp-security.conf\n" > /home/wpuser/wp/apache-mods/remoteip.conf'
qm guest exec $VMID -- sh -c 'f=/home/wpuser/wp/apache-conf/wp-security.conf; sed "s/^RemoteIPTrustedProxy \(.*\)$/RemoteIPInternalProxy \1/" "$f" > /tmp/ws.conf && cat /tmp/ws.conf > "$f" && rm -f /tmp/ws.conf'
qm guest exec $VMID --timeout 120 -- podman restart wordpress
qm guest exec $VMID -- podman exec wordpress grep -rn RemoteIP /etc/apache2/   # one RemoteIPInternalProxy line
```

### Telling the two 403s apart

README → *Reaching wp-admin through the proxy*:

- **A bare `403 Forbidden`** comes from the proxy. It usually means the admin
  workstation resolved the site through public DNS. The request then came back
  through the router's NAT loopback, so the proxy saw the premises' public
  address.
- **Fix it in DNS.** Use a hosts-file line, a NetBird DNS record or a
  nameserver group pointing the name at the proxy's private address. Do not
  add the public address to the allow rule.
- **A new, unimported site shows the bare 403 to everyone.** WordPress
  redirects every page to `install.php`, which is behind the admin rule.

### Tests

`test/test-remoteip-fix.sh`: 21 cases, each run under the host shell and under
BusyBox, 42 in total.

## 10.14 — UpdraftPlus as one site, one-command restore, clean-up

### UpdraftPlus sets import as one site

An UpdraftPlus backup is a `-db.gz` and several zips (`-plugins`, `-themes`,
`-uploads`, `-uploads2`…, `-others`). Each zip holds folders from *inside*
`wp-content`, so no single file is a site. Importing one meant unpacking and
re-packing by hand, outside every check `wp-import.sh` runs.

- **Any part names the set.** `extract`, `restore` and `inspect` accept any
  part, or the shared prefix, and take every part with that exact prefix
  together, into one staging set.
- **Checked before anything is unpacked.**
  - Every zip is checked for traversal, absolute paths and links; one hostile
    part refuses the whole set.
  - A set without `-db.gz` is refused, and the message names the missing file.
  - An encrypted database (`-db.gz.crypt`) is refused, with how to decrypt it
    in UpdraftPlus.
  - The space check covers the whole set.
- **Unpacking.** Parts are unpacked with `unzip -n`, so none can overwrite
  another. All uploads parts are merged. `-wpcore` and `-more` are skipped,
  and the output says so.
- **`list` and `inspect`** show which parts are present and which are missing.

### `wp-import.sh restore`: the whole import in one command

`restore` runs `extract → scan → apply`, stopping only where a person has to
decide.

- **Choosing the backup.** With nothing named, it takes the one backup in the
  inbox (an UpdraftPlus set counts as one). With two or more there, it lists
  them and asks which.
- **HIGH findings.** At a terminal it asks whether to proceed with them
  recorded as accepted; unattended, it stops and says how to continue.
- **CRITICAL findings** need a deliberate `--force`, as before.
- **Options passed through:** `--accept-findings`, `--force`,
  `--no-remediate`, `--keep-files`.
- **Menu:** Import → 6. Import → 7 lists the inbox, with UpdraftPlus sets
  shown as one backup.

### Clean-up of what an import leaves behind

The archives in the inbox and the unpacked staging set are a second and third
copy of a client's site and database.

- **After a successful import,** `apply` deletes the staging copy and the
  archives it was made from, recorded at extract in `meta/sources.txt`. It
  keeps `quarantined/` and `meta/` as evidence. `--keep-files` keeps
  everything.
- **`wp-import.sh clean <id>`** does it later. A set that was never imported
  is removed whole, with its archives.
- **`clean --all`** clears every staging set and the inbox, after a typed
  confirmation or `--yes`.
- **`clean --stale <days>`** is run daily by cron at 30 days, and logged to
  syslog as `wp-import`.
- **Menu:** Import → 8.
- **Only files inside the inbox are ever deleted,** and only those a set
  recorded as its sources; a source list pointing elsewhere is ignored.

### Tests

- **`test/test-updraft-import.sh`, 21 checks, under BusyBox too.**
  - A realistic set: database, plugins, themes, two uploads parts, others,
    wpcore.
  - The whole set from one part or from the prefix.
  - Refusals: no database, an encrypted database, one hostile part.
  - `restore` choosing the backup or refusing to guess, then importing.
  - Clean-up after import and with `--keep-files`.
  - A source outside the inbox, an abandoned set, `clean --stale`, and
    `clean --all` with no one to confirm.

## 10.13 — AppSec (light), the Hive from install.sh, and the path to it

### CrowdSec AppSec: optional request inspection, light ruleset

CrowdSec on WASP reads logs: it bans after an attempt. AppSec checks each PHP
request, body included, *before* WordPress runs, and refuses a match with a 403.

- **Off by default.** Offered at install (preset `WASP_APPSEC=light`) or with
  `wasp-appsec.sh on`. Menu: Security → 27 (status), 28 (on), 29 (off).
- **Light ruleset.** In-band virtual patches and generic rules only. No OWASP
  CRS, in band or out of band.
- **Memory warning.** Shown at install, in the menu card, in the tool and in
  the README. CrowdSec 1.8.x has an open report of AppSec memory growing
  without bound under load (crowdsecurity/crowdsec#4797; fix milestoned for
  1.8.3).
  - CrowdSec keeps its 512 MB cap.
  - A new watchdog (cron, every 5 minutes) restarts it at 448 MB, logs why,
    and reports each restart to the Hive.
  - Recommended VM size for AppSec: 2 GB / 2 vCPU. The installer says so if
    the VM is smaller.
- **The forwarder.** `payload/php-conf/wasp-appsec.php`, loaded with
  `auto_prepend_file`, implements CrowdSec's AppSec protocol.
  - It drops any `X-Crowdsec-Appsec-*` header a client sends, so a client
    cannot choose the address that is judged.
  - It never uses the container's proxy.
  - The body is forwarded up to 128 KiB. Multipart fields are forwarded
    without the files.
  - Fail-open by default; `--fail-closed` gives 503 instead.
  - Failures are logged once a minute.
- **One firewall rule.** The listener (port 7422 in the CrowdSec container)
  is reachable from the WordPress container only, by one firewall rule.
- **API key.** Made locally, or, on a VM reporting to a central LAPI, made
  there and given with `--key-file` (or pasted at install).
- **Rolls itself back.** If the listener does not come up or refuses the
  key, everything is undone.
- **`wasp-appsec.sh test`** proves that a clean request is allowed and that
  CrowdSec's test request is blocked, by the engine and through the site.
- **The mounts.** The forwarder and its `.ini` are mounted into every
  WordPress container from install. They are in `WP_EXTRA_VOLS`, so every
  path that recreates the container keeps them. On an existing VM,
  `wasp-appsec.sh on` adds them and recreates the container once.

**Found while doing this: AppSec was claimed and inert.** Every VM installed
the `crowdsecurity/appsec-wordpress` collection, and the install banner listed
"appsec-wp" among the active layers. Nothing ever configured an AppSec
listener or sent a request to one, so those rules inspected nothing. Fixed:

- **Install banner.** It now says "logs" or "logs + AppSec request
  inspection".
- **README.** The feature list says what runs.
- **Compliance notes.** Two Hive compliance notes credited AppSec. CIS 13.10
  and PCI 6.4.2 now score **partial** without AppSec and **pass** with it
  (new evidence check `appsec_inline`).

### install.sh builds a WASP Hive, and joins a VM to one

- **Role choice.** The installer's first question is now what to build: a
  WASP WordPress VM, or a WASP Hive (preset `WASP_ROLE=hive`).
  - **Questions.** The Hive takes the shared VM, disk, network and SSH-key
    questions (key-only SSH is required), plus three more: dashboard CIDRs,
    WASP VM network CIDRs, and the certificate name.
  - **Firewall.** It builds a 1 vCPU / 1 GB / 8 GB Alpine VM with the Hive's
    own ruleset from the first boot: 443 redirected to 8443, the service
    limited to the dashboard and VM networks, SSH limited.
  - **First boot.** It stages `hive/` with `install.sh` and the signed
    manifest. On first boot `install-hive.sh` verifies the signature again
    and installs. The launcher removes itself only after a successful
    install.
  - **Unsigned releases.** An unsigned release is installed `--unverified`,
    and the operator is told so.
- **`install-hive.sh` options.** New `--ssh-cidr`, `--dashboard-cidr`,
  `--ingest-cidr` (comma-separated lists) and `--pubkey`. With both a
  dashboard and an ingest list, the service port is closed to everything else
  at the firewall as well as in the service. All arguments are validated
  before anything is touched.
- **Joining at install.** A WordPress VM install asks for the line
  `hive-admin enroll` prints (preset `WASP_HIVE_ENROLL`). It joins as the
  last step of the install, and the line, which holds the token, is then
  removed from `vars.sh`.

### The path from a VM to its Hive, in the egress menu

`wasp-egress.sh hive set | test | status | refresh | remove`. Menu: Security
→ 25 (address) and 26 (test).

- **One rule, only when needed.** The report leaves from the VM host, not
  WordPress, so Squid is not involved. A Hive on 443 needs nothing; on
  another port, under `RESTRICT_EGRESS=1`, exactly one rule is added, to that
  address and port.
- **Names are pinned.** A name is resolved once and its address recorded.
  The reporter connects to that address (`curl --resolve`) and never through
  a proxy (`--noproxy '*'`).
- **`hive test`** shows the key the Hive presents and whether it matches the
  enrolled pin.
- **`wasp-fw-rule.sh` (new).** It holds the named runtime rules (`wasp:hive`,
  `wasp:appsec`):
  - applied live and persisted in `/etc/wp-install/wasp-rules.nft`, included
    from new installs and added to existing ones on first use;
  - checked with `nft -c` before they are kept;
  - output rules for management and mail ports are refused.

### Tests

- **`test/test-appsec.sh`, 39 checks, runs under BusyBox too.**
  - The real forwarder against a stand-in AppSec listener: the protocol,
    bodies, spoofing, blocking, fail-open and fail-closed, the timeout, proxy
    variables, max_body, and log throttling.
  - `wasp-fw-rule.sh`.
  - The watchdog across every unit podman prints.
  - Rollback on a refused key.
- **`test/test-hive-role.sh`, 18 checks.** The installer's Hive role, host
  side.
- **`test/test-hive-report.sh`** adds the egress path and `--resolve`.
- **`test/test-hive.py`** adds AppSec evidence and state.

**Not yet run live:**

- AppSec against a real CrowdSec engine. The rule names and the light
  configuration are checked by `wasp-appsec.sh test` on the first real VM.
- The upstream-LAPI key path.
- install.sh's Hive role on a real Proxmox host.

## 10.12 — WASP Hive, the fleet console

### WASP Hive

A read-only web console for an MSP with many WASP VMs. It runs on its own small
Alpine VM. Everything about it is in [docs/HIVE.md](docs/HIVE.md).

- **Fleet page.** One tile per VM with its state (critical, warning, stale or
  healthy), vulnerabilities by severity, malware, integrity, CrowdSec bans and
  alerts, and a compliance score per framework. Filter by client.
- **VM page.**
  - Health and versions.
  - Each known vulnerability, with its CVE.
  - Malware findings.
  - Tooling and core/plugin integrity.
  - CrowdSec mode, LAPI, bouncer and top scenarios.
  - Backups, egress open right now, and the controls switched on.
  - 30-day trends.
  - The Wazuh view, when configured.
- **Compliance page.** One framework across the fleet, controls down and VMs
  across, for CIS Controls v8, PCI DSS 4.0, the HIPAA Security Rule, SOC 2 and
  NIST CSF 2.0. 94 controls are mapped onto 27 evidence checks. Rows a VM
  cannot evidence are marked **operator** and rows that do not apply are
  marked **exempt**, each with its reason. WASP's deliberate deviations carry
  a note on the control they affect: no unattended plugin updates, an
  unencrypted VM disk, 14-day local logs. The page states that this is
  evidence mapping, not certification.
- **Wazuh, optional and read-only.** Agent status, recent file-integrity
  events and SCA results per VM, read from the manager's API with its
  certificate pinned before the password is sent. The central-logging
  controls pass only on the manager's word: a VM cannot claim them.

**How it is built not to become the fleet's weakest point**

- **Push, not pull.** A VM sends its report every 15 minutes
  (`wasp-hive-report.sh`, from cron once enrolled). The Hive never connects
  to a VM and holds no credential that could.
- **One token per VM, with one power.** The token can only replace that VM's
  own report. It is stored on the Hive as a hash, and the node is taken from
  the token, never from the report body. On the VM it is passed to curl in a
  header file, never in argv.
- **Pinned TLS.** The Hive's key is pinned on each VM at enrollment, with no
  CA involved. A changed key means reports are withheld, and that is logged
  as a pin mismatch rather than as a network error.
- **The dashboard.**
  - Sign-in needs a password (PBKDF2, 600k iterations) and a TOTP code, which
    cannot be replayed. Five failures in 15 minutes lock that address out.
  - The cookie is `HttpOnly; Secure; SameSite=Strict`.
  - A strict CSP with no inline script, plus a same-origin check on every
    POST.
  - Every value is rendered as text.
  - It has no write path: all changes go through `hive-admin` on the console.
- **Python standard library only.** No pip, npm or CDN.
- **Signed install.** `install-hive.sh` verifies the release signature and
  the `hive/` files against the signed manifest before installing.

### On every WASP VM

- **`wasp-hive-report.sh`.**
  - Commands: `enroll`, `send`, `show`, `status` and `leave`.
  - Menu: Security → 23 (status) and 24 (join a Hive).
  - It runs no scan. It reads what the scheduled jobs recorded.
- **The daily vulnerability scan saves its report**
  (`/var/cache/wp-vulns/last-report.txt`, 0600) so the Hive can show each
  finding.
- **`wp-plugins.sh verify` records when it last ran and what it found**
  (`.last-verify`). The existing Monday 04:30 run therefore supplies the
  Hive's core/plugin integrity evidence, which is never more than a week old.
- **`WASP_RELEASE` is now written to `/etc/wp-install/vars.sh`**, so a VM can
  say which release it runs.

### The manifest covers `hive/`

`MANIFEST.sha256` is now built from `install.sh`, `lib/`, `payload/` **and
`hive/`**:

- `test/check-manifest-coverage.py` checks all four;
- the recipe in [docs/SIGNING.md](docs/SIGNING.md) builds from all four;
- `install-hive.sh` refuses a release whose manifest does not list
  `hive/hive_server.py`.

### Found and fixed while building it

- The reporter's vulnerability parser used a bracket expression that BusyBox
  awk does not support, so on Alpine every severity arrived as `[HIGH]`
  instead of `HIGH`. The new BusyBox run of `test-hive-report.sh` caught it.
- A refused POST (a wrong token, or a cross-origin login) was answered
  without reading the request body. Closing a TLS socket with unread input
  sends a reset, so the client saw "connection reset" instead of the 401. The
  server now drains the body first.

### Tests

- **`test/test-hive.py`.**
  - Crypto: the RFC 6238 TOTP vector, replay and window, and passwords.
  - The compliance engine. Every check field must exist in a report, and
    every exemption needs a reason.
  - Node states.
  - The HTTP layer, against a live server: ingest limits, sessions,
    throttling, the same-origin check, security headers, and a client that
    stalls the TLS handshake.
  - The Wazuh connector, against a stand-in manager, including a wrong pin
    sending no password.
- **`test/test-hive-report.sh`.**
  - The real reporter against the real server over pinned TLS.
  - A re-keyed Hive, token rotation, and one VM posing as another.
  - A VM claiming Hive-side evidence.
  - The token never appearing on a command line.
  - Every compliance field present in a real report.
  - Runs under BusyBox too.

**Not yet run live:** `install-hive.sh` on a real Alpine VM (its parts were
each checked), and the Wazuh connector against a real manager.

## 10.11 — the first real import

Fixes from the first import of a real, compromised production site with 10.10: a
cPanel account archive of about 3 GB, holding a WordPress site that had been
backdoored for over two years. The import succeeded. Two findings were false alarms
reported at full confidence, one check could destroy every user's role, and the one
real piece of malware was reported by nothing. Each fix below has a fixture that
fails against 10.10 (`test/test-import-findings.sh`, plus new assertions in
`test/test-wpress-import.sh`), and all of it runs under BusyBox as well.

### The prefix repair could rename a key twice (reproduced on MariaDB 10.11)

After an import, `apply` renames option and user-meta keys from the source prefix to
this VM's prefix, then counts any left behind. Both statements matched with
`LIKE 0x<hex of "wp_%">`, and in `LIKE` the `_` matches any single character. So the
pattern `wp_%` also matches this VM's own `wp5c1e9a_…`. The count reported correctly
renamed keys as stranded ("Users will have no roles" about users who had them).
Worse, the `UPDATE` matched them too: a second `apply` wrote back
`wp5c1e9a_c1e9a_capabilities`, which strips every role from every user and prints
the same count either way. Every prefix this installer generates has the exposed
shape.

The predicate is now `LEFT(col, n) = 0x<hex>`: an exact byte comparison, with no
wildcard. Once a run succeeds nothing starts with the source prefix, so running it
again changes nothing. Checked on a real MariaDB: 10.10 mangled keys on the first
run and again on the second, and 10.11 leaves them correct on both.

### `scan` checked the wrong directory on a nested archive

`scan` handed the top of the staging tree to `wp-malware-scan.sh`. A cPanel archive
puts the site at `<account>/public_html/`, so every structural check looked for a
`wp-content` that was not there and printed `[ok]`. "No PHP files in
wp-content/uploads" meant "no wp-content/uploads here". `scan` now finds the site
root the same way `apply` does (shared as `_site_root`), says which one it used,
and warns when there is none. The scanner says when its target has no `wp-content`
rather than passing every check.

### `inspect` cried wolf and missed the malware

- **Directory-index guards.** Plugins put an `index.php` holding
  `<?php // Silence is golden.` in each uploads subdirectory to stop directory
  listing. Six of these were reported as "the single strongest indicator that the
  source site was compromised". `inspect` sees only names, so it now counts
  `index.php` in uploads separately and leaves the verdict to `scan`, which now
  decides by content: a guard has nothing else in it and is at most 256 bytes. An
  `index.php` with anything more in it is still CRITICAL. Any other PHP in uploads
  is reported exactly as before, now with its name.
- **Duplicator.** This was a suffix match on `installer.php`, which hit Composer's
  `…/Installers/*Installer.php` and about a hundred similar files. A Duplicator
  package is now an exact `installer.php` next to its `*archive.zip` or `.daf`, or
  the `dup-installer/` directory. An `installer.php` without one is a note.
- **Renamed PHP (new).** The malware was `mu-plugins/<name>.php.bak`: someone had
  found it and disarmed it by renaming it, which is what you do to a file you are
  afraid of. `inspect` now lists PHP renamed so it no longer runs: `.php.bak`,
  `.old`, `.orig`, `.disabled`, `.suspected`, `.quarantine`, `.txt`, `~` and similar.
  Renamed copies of `wp-config.php` are counted apart, as the old host's database
  password.
- **mu-plugins.** The count included the directory entry itself, and the message
  said "active on arrival" about a `.php.bak`. It now counts files, and names as
  loading on arrival only the top-level `*.php` that WordPress actually loads.

### Extract and apply

- **A plugin's own `installer.php` was deleted at extract.** The Duplicator
  removal matched the name anywhere in the tree, so a plugin shipping
  `includes/installer.php` arrived broken. Removal now covers only files outside
  `wp-content`, which is where Duplicator puts its installer. It also removes
  `dup-installer/`.
- **Quarantined uploads lost files.** PHP from uploads was moved into one flat
  directory, so six `*/index.php` became one, and two webshells with the same name
  became one piece of evidence. Relative paths are now kept.

### Building with an upstream CrowdSec LAPI and restricted egress

With egress restricted, port 8080 was not open, and that is where nearly every
CrowdSec LAPI listens. The agent-only install then waited about fifteen minutes and
warned about loopback bindings and credentials, when the cause was this VM's own
firewall. In upstream mode the LAPI's host and port are now allowed in the
generated ruleset, to that address only. If the LAPI is given by hostname, its port
goes into `egress-extra.nft`, exactly as `wp-hardening.sh egress-allow` would put it,
and the install says the rule could not be narrowed. Ports 80 and 443 need nothing.

`wp-hardening.sh cs-lapi`, for a LAPI added or moved after install, now checks this
VM's egress filter *before* it removes the running agent. If the LAPI's port is
closed it changes nothing and names the `egress-allow` command; opening a way out
stays the operator's decision. Its failure hint printed a literal `${host} 8080`
and now prints the LAPI's real host and port. `egress-list` shows the installer's
LAPI rule (tagged `wasp-lapi` in the ruleset).

### The proxy snippet did not survive copy and paste

`wp-hardening.sh nginx-snippet` printed `\$host`, `\$remote_addr` and `\"…\"`: the
lines were single-quoted `printf` formats, which keep the backslash. nginx reads
`\$host` as a literal string, so `Host` reached the VM with a backslash in front of
it. Stock nginx 1.24 refuses the `add_header` lines outright. All twenty lines are
fixed, and the output passes `nginx -t` and forwards the right `Host`.
`check-printf-escapes.py` stops it coming back.

Section 2 now gives the right `http_top.conf` path for both proxies, and a command
to confirm the zone was loaded. NPMplus reads `/opt/npmplus/custom_nginx/` on the
host (`/data/custom_nginx/` in the container), and it migrates
`/data/nginx/custom/` once and then deletes it, so a file put there later is never
read. The README had the same wrong path.

### Smaller

- Every `cscli machines add` hint now ends in `-f /dev/null`. Without it, on a
  LAPI host that already has credentials, cscli refuses with "credentials file
  already exists". `--force` would overwrite that host's own login.
- Stage 05 warned "logrotate config validation reported:" on every install, because
  `logrotate --debug` narrates on stderr. Only `error:` lines count now.
- `test-fail-closed.sh` extracted the remoteip block with `\$\(` in an `awk -v`
  pattern. gawk processes that escape and then fails on an unmatched `(`; mawk and
  BusyBox awk did not, so the suite passed or failed depending on which `awk` the
  host had. Bracket expressions now, which mean the same thing to all three.
- New cases in `test-fail-closed.sh`: the installer's LAPI rule (an IP gets a
  host-and-port rule, a name gets its port, 80/443, local mode and unrestricted
  egress get nothing), and `cs-lapi` refusing before it removes anything when the
  port is closed — which fails on 10.10 — and staying quiet in the four cases where
  the LAPI is reachable.

### Automated remediation

The field test found the malware by hand. This release finds that shape by itself
and cleans it up, on import and on demand on a live site.

**Detection, shared.** The new `wasp-threats.sh` holds the patterns, so the
importer, the daily scan and the clean-up cannot disagree about them. It is
read-only and also usable by hand.

- **Renamed PHP** — `.php.bak`, `.orig`, `.suspected` and so on. The scanner now
  reports these as HIGH, by name. Before, only `inspect` listed them.
- **Escape-obfuscated PHP** — a file where at least 64 escape sequences, in runs,
  make up at least 20% of the file. It is CRITICAL outside plugins and themes and
  HIGH inside them. YARA has the same rule, `wpvm_escape_density`, for the weekly
  scan.
  - The threshold was measured on about 21,000 real PHP files: WordPress core,
    WooCommerce, Yoast SEO, Elementor, Jetpack, PhpSpreadsheet, TCPDF, phpseclib
    and wp-cli. The densest legitimate file was phpseclib's DES table, at 14%. A
    stand-in built like the injector scored 48%.
  - Only escapes in runs count. Counting every escape flagged WordPress core's
    own HTML5 entity table, whose content is a quarter isolated `\x00`
    separators.
- **Foreign mu-plugins** — top-level PHP in `mu-plugins` that WASP did not
  install. These are SUSPECT, or CRITICAL if obfuscated. That closes "scan does
  not look at mu-plugins".
- **Planted accounts** — four signals, any two of which flag an account:
  - registered at exactly `00:00:00`;
  - a registration date that runs backwards against the ID;
  - a `wpadmin<random>`-style login;
  - a role stripped to `a:0:{}`.

  The dump scan now reads the users table as text and names every administrator
  and every suspect account. It used to say "17 row(s) mention administrator".
  The live database scan does the same. A customer import with midnight dates
  in ID order shows one signal per account and is not flagged.
- **cPanel account exports** are named at `inspect` instead of "unknown". Their
  shell history is surfaced at `extract`: the WordPress-related lines are
  printed, filtered because a command line can hold a password, and a root-only
  copy is kept.

**Remediation.** `wp-malware-scan.sh remediate` shows a plan. With `--apply` it
does the following:

- It quarantines the planted files with their paths: PHP in uploads that is not a
  directory-index guard, renamed PHP, obfuscated PHP outside plugins and themes,
  handler overrides in uploads, and renamed `wp-config.php` copies.
- It reinstalls every wordpress.org plugin whose files differ from the published
  copy (`wp-plugins.sh repair-modified`). The modified copy is moved aside first,
  so an added backdoor file cannot survive. If no clean copy arrives, the
  original goes back.
- It locks planted accounts instead of deleting them (`wp-plugins.sh lock-user`):
  every role is removed, the password replaced, sessions ended, and the e-mail
  changed so a reset link goes nowhere. What the account was is recorded on it,
  and `unlock-user` reverses the lock.
  - Only administrators and role-stripped accounts are locked, and never more
    than five at once. Anything else is listed "for a human".

`wp-import.sh apply` runs remediation with `--apply --yes` after every import.
Renamed and obfuscated files are also kept out before the copy. `--no-remediate`
skips both. On a live site nothing changes without `--apply`, and the daily scan
still only reports.

The test is `test/test-threats.sh`, with 50 cases. It also runs under BusyBox.
`test-import-findings.sh` grew to 28 cases.

### Egress: nothing temporary outlives an hour

- **`wasp-egress allow <domain>` is now temporary by default.** An entry opens
  for 60 minutes, or `--for N` minutes up to 60, and then closes by itself.
  `--permanent` keeps the old behaviour and is meant for theme and builder
  vendors. The permanent list should hold WordPress.org, what WASP needs, and
  those vendors. The CrowdSec LAPI is reached from the host, not through this
  list.
- **`wasp-egress fileshare open <service>`** opens Dropbox, Google Drive,
  OneDrive, WeTransfer, Box or SyncedTool for at most an hour. Each service is
  the full set of hosts its downloads redirect through.
  - `wp-import.sh fetch url` opens the right service by itself for its download
    and closes it afterwards. It uses its own tag, so it never closes something
    an operator opened.
- **The installer no longer asks about `activeit.syncedtool.com`.** It is the
  `syncedtool` service.
- **`wasp-egress temporary`** lists what is open and for how long.
  **`wasp-egress close <domain> | --all`** closes it now. There are three new
  menu entries and help cards.
- Maintenance windows are capped at 60 minutes instead of 120. A 10.10 window
  is carried over on upgrade and capped.

**Found while building it: a window did not close on time.** Expiry was checked
only when `wasp-egress` next ran. No cron job ran it, so a window that nobody
looked at again stayed open in Squid indefinitely, while its own message said
"Closes automatically. Nothing needs to remember to close it." Cron now runs
`wasp-egress expire` every minute. When nothing has expired, it touches nothing.

**Also found: `allow .com` was accepted.** The "too broad" check listed `.com`,
`.net`, `.org` and `.io` in the branch that skipped the check. A one-word typo
would have allowed every `.com` domain. These are now refused, along with any
other wildcard over a single label.

`test/test-egress-temporary.sh` has 49 cases, also run under BusyBox.

### Vulnerability scanning: both sources, scheduled, and the e-mail actually sent

**Alerts were not being sent (found while checking "sent out").**
`wp-notify.sh`, which every scheduled job reports through, built msmtp's
`--passwordeval` command for the old `smtp.php` line (`'pass' => '…'`). The relay
settings have lived in `smtp.ini` (`pass_b64 = …`) since that file replaced it, so
the command printed nothing and msmtp authenticated with an empty password. Every
alert failed: vulnerability findings, CRITICAL malware, backup failures. The
failure went to syslog as `SEND FAILED`, and the jobs that send exit 0 either way,
so nothing looked wrong.

- The password is now read from whichever file `_cfg` reads, decoded the same
  way.
- A VM still on `smtp.php` used to count as "not configured" and sent nothing at
  all. It now sends.
- If the shell does not set `HOSTNAME`, the subject now falls back to the
  system's hostname. BusyBox ash on the VMs already set it.
- `test/test-notify.sh` (9 cases) stubs msmtp to run the real password command,
  as msmtp would, against an `smtp.ini` written the way the installer writes it.
  It fails against 10.10.

**On a VM already running, update `wp-notify.sh` and then run
`wp-notify.sh --test`.**

**WPVulnerability, checked against the provider's own client.** Its open-source
client decides which entries apply, in `wpvulnerability_is_vulnerability_applicable`
and `wpvulnerability_get_vulnerabilities`. Our reading was compared with that code:

- **An entry with no version bounds does not apply** for a plugin, theme, PHP or
  MariaDB. We treated it as applying to every version, and so reported entries
  the provider itself would not. Core is the exception, because its endpoint is
  per version.
- **A refusal is retried.** A 429, a timeout or a 5xx gets three tries. The wait
  is `Retry-After` when the server sends it, read case-insensitively because
  HTTP/2 sends header names in lower case; otherwise 5 seconds, then 15. Waits
  are capped at 60 seconds. Only a 429 that survives every try stops the run
  asking. One refusal used to make the whole unattended daily scan INCOMPLETE.
  That was the last item open from the field test.
- Severity `n` (none) now maps to LOW rather than MEDIUM.

With a Wordfence token, both sources run on every scan, and a CVE reported by
both is printed once. Either source on its own is still a complete scan.

**A weekly report that is always sent.** `wp-vuln-cron.sh --digest` runs from
cron every Monday at 07:15 UTC. It contains:

- a fresh vulnerability check and the sources it used;
- when the daily vulnerability scan last ran, and whether it completed;
- the last malware scan's result;
- what egress is open temporarily.

The daily jobs stay silent on a clean day. That silence also looks exactly like
a VM whose scans or mail have stopped, so the Monday report is the fleet check.
Its subject says ATTENTION when:

- a daily scan has not run for 48 hours,
- a scan is incomplete, or
- there is a CRITICAL malware finding.

The report's own scan restores the daily scan's record afterwards, so it cannot
pose as a daily run that never happened. Menu: Security → 22 sends it now.

The schedule, unchanged except for the new report:

| When (UTC) | Job |
|---|---|
| daily 06:30 | Vulnerability scan |
| daily 03:30 | Malware quick scan |
| Sunday 03:45 | YARA |
| Monday 07:15 | Weekly report |

`test-vuln-scan.sh` grew from 44 to 70 cases, covering retry and back-off, the
range rules, the weekly report and the schedule. It also runs under BusyBox.

### Repository and documentation

- `tools/PENTEST.md` and `tools/wasp-pentest.sh` are gone from the tree. The
  harness moved to its own project in 10.5 and this file said so, but a web upload
  never deletes, so both were still on `main`.
- `docs/SIGNING.md` described `tools/wasp-sign-release.sh`, which no longer ships.
  It now gives the same steps as plain `minisign` and `sha256sum`, including the
  exact manifest recipe, how to read the embedded key out of `install.sh`, and
  what a web upload means for a signed release: the new `.minisig` goes up in the
  same commit as the files, and removals are done by hand.
- README: what `inspect` reports and why; `scan`'s site root; the exact prefix
  comparison; the guard rule in the scanner; the LAPI egress rule and the
  `cs-lapi` pre-check; a note to regenerate any proxy snippet made by 10.10 or
  earlier; the correct `http_top.conf` paths; changelog highlights for 10.5–10.11,
  which stopped at 10.4; and a "not yet addressed" line that still said host
  egress could not be restricted.
- `ARCHITECTURE.md` §7: the flow now shows the site-root step, and a new §7.3 sets
  out what `inspect` and `scan` are allowed to conclude from what they can see.
- `docs/IMPORT-DESIGN.md` no longer ends "Nothing here is implemented yet", and
  records the guard, renamed-PHP, Duplicator and cPanel lessons.
- `TODO.md` lists what the first real import found and did not fix: no
  mu-plugins check in `scan`, no YARA rule for escape density, administrators
  counted rather than named, cPanel exports not identified, and WPVulnerability
  giving up after one refusal.
- README, `ARCHITECTURE.md` §7.4, `INCIDENT-PLAYBOOK.md`, `MSP-RUNBOOK.md`,
  `SUPPORT-RUNBOOK.md`, `docs/IMPORT-FETCH.md` and `TODO.md` cover automated
  remediation and time-boxed egress. All five "still open" import items are
  closed in TODO.
- Runbooks: `MSP-RUNBOOK.md` (read the names, not only the counts),
  `SUPPORT-RUNBOOK.md` (imported users with no roles), `INCIDENT-PLAYBOOK.md`
  (a pasted snippet that fails `nginx -t`), `docs/IMPORT-FETCH.md` (the LAPI rule),
  `docs/VALIDATION.md` and `test/README.md` (the new checks).

## 10.10 — the code review

Everything found in the review of 10.9, plus what turned up while fixing it. Each
item says how it was checked. "Reproduced" means run against real WordPress 7.1.4,
real Apache or BusyBox, and tested again after the fix.

### Importing a hostile archive (reproduced)

**Tar hard links.** `wp-import.sh` looked for symlinks only. BusyBox tar follows a
hard-link target out of the extraction directory (CVE-2026-26158, with no Alpine
fix found), and `cp -a` copies that file's content. A member linked to
`/etc/wordpress/env` passed `inspect`, `extract`, `scan` and `apply` and came out
in `uploads/`, mode 644. GNU tar refuses such an archive, so no test host could show it.

**Zips were not checked at all.** Listing used `unzip -Z1`. BusyBox unzip has no
`-Z`, no stage installed Info-ZIP, and the resulting empty list skipped every
check without a word. A symlink to `wp-config.php` was then served by Apache.

Listings now refuse anything but files and directories, a zip that cannot be
listed is refused, and zips get the disk-space check. What actually landed in
staging is checked before anything touches it, and again at `apply`. A real
backup that holds hard links is refused too, and the message says how to re-pack
it. Stage 08 installs GNU tar and Info-ZIP.

`wp-import.sh` also reset the inbox to mode 750 on every run, removing the group
write that `scp -O` as the admin user depends on. It now keeps stage 08's owner
and 2770. `scan` said "structural + signatures" and ran only `structural`. It now
runs both, and counts HIGH as well as CRITICAL.

### The login lockout did not stop a login (reproduced)

The guard returned a `WP_Error` at priority 5, but core's authenticators run at 20
and do not stop for an incoming error. The right password logged in during a lock,
and guessing continued throughout. It now removes core's authenticators for that
request, so no hash is computed, and a last filter refuses again so an
authentication plugin cannot undo a lock. Attempts refused by a lock are no longer
counted, because counting them let anyone extend a lock, double it and send mail by
hammering a locked account. The username in the lockout email is now cleaned.

### MFA past the grace window is a wall (reproduced)

With only a stolen password for an unenrolled administrator past grace, the blocked
login's cookies stayed valid, because `wp_destroy_current_session()` reads
`$_COOKIE`, which is empty during a login. `?action=logout` then opened any admin
screen, and `user-edit.php` promoted another account to administrator, which got a
fresh grace window and the whole of wp-admin.

That list of open pages is gone. It was not serving its purpose either: TOTP setup
goes through REST, which was already closed, so nobody past grace could enrol.

Past grace the login is now refused after the password check and before any cookie
exists, so a wrong password reveals nothing. A session that outlives the window is
destroyed on its next wp-admin, admin-ajax or admin-post request. Recovery is from
the console: `SUPPORT-RUNBOOK.md`, *An admin hit the two-factor wall*.

### The malware scanner reported clean after finding things (reproduced)

Eight loops counted inside a pipe, which is a subshell, so the counts were lost. It
printed `[CRITICAL]`, then "critical 0" and "Nothing critical found", and exited 0.
A backdoor in an autoloaded option sent no email. Only PHP in uploads was counted.
`check-subshell-counters.py` now fails on this pattern.

New: handler overrides and symlinks in uploads are findings. The media check covers
`.jpeg`, `.webp` and `.svg`, and handles names with spaces. Scanning a staged path
no longer replaces the site's last result or sends mail about the site.

### Apache (reproduced)

**PHP ran from uploads.** `AddType application/x-httpd-php .jpg` in
`uploads/.htaccess` ran `pic.jpg`. Uploads now sets `php_admin_flag engine off`,
which `.htaccess` cannot undo. `AllowOverride None` was the first idea and was
rejected: it would silently drop the deny rules plugins keep there, such as
WooCommerce's private downloads. Deny rules there were tested and still work.

**Public AJAX returned 403 under an allowlist.** That includes WASP's own contact
form, which posts to `admin-post.php`. `admin-ajax.php` and `admin-post.php` are now
open at Apache and in the nginx snippet, and the rest of wp-admin stays closed.

**The slug could be walked past.** With no allowlist, `/wp-login.php/x` reached the
login form and logged in. Closed. `?author=` is now anchored, so `?post_author=1`
is no longer blocked.

### Secrets

**The database root password was in the WordPress container.** Any PHP on the site
could read it. WordPress and wp-cli now use `/etc/wordpress/wp.env`, which holds the
`WORDPRESS_*` values only. `update.sh` creates it on an older VM. The validator
warns if the password is still there. Read only: not run here, because there is no
podman.

**Rotating the database password took the site down.** `wp-rotate-secrets.sh db`
used `podman restart`, which keeps the old environment, while `wp-config.php` reads
the password from it. Its check used wp-cli, which reads the new file, so it passed
with the site down. It now recreates the container and checks from inside it. The
new password is kept off the host's process list. Found by reading. The new sequence
is tested with a stubbed podman, not a real one.

**After a rotation `mariadb-health-check.sh` failed.** It read the password from the
MariaDB container's environment, which rotation does not change. It now reads the
file. **Live restore could not log in.** `wasp-offsite-backup.sh` expanded
`MARIADB_ROOT_PASSWORD` on the host, where it is not set. Both read only.

`/etc/wordpress/env` is now private from the first byte.

### Downloads and config

- `mod_maxminddb` is now fixed at 1.3.0 with a hash. It was "latest", unverified,
  and compiled into Apache. 1.3.0 was test-built against Ubuntu's `apxs`. The
  rebuilt GeoIP image has not been run.
- The Lynis tarball path is gone: it was an unverified download run weekly as root.
  If Alpine cannot supply Lynis, the VM goes without it and says so.
- Trivy tries the checksum-verified install first. It was the fallback, so the pin
  was skipped whenever `edge/testing` answered.
- `vuln-sources.conf` and `cti.conf` are parsed, not sourced as root.
  `check-config-sourcing.py` now follows a path held in a variable, which is how
  both got past it.

### Egress

`.docker.io`, `ghcr.io`, `.githubusercontent.com` and the Docker CDN left the Squid
allowlist. `update.sh` runs on the host and never used it, so the only thing they
did was let a compromised site reach GitHub and registries. A plugin updater that
needs GitHub: `doas wasp-egress.sh allow raw.githubusercontent.com`.

The forward chain now drops traffic from `eth0` to the database network. The rule
was syntax-checked with `nft -c`, but has not been run.

### Not changed

- The slug can still be learned from `/wp-admin/` and `/index.php/wp-login.php` when
  there is no allowlist. Treat it as public. The allowlist is the control.
- `wasp-selftest.sh` and the restore drill keep passwords on `podman exec`
  argv, for throwaway containers with random passwords. The review listed these,
  but the code already explains why, and it is right.
- `FollowSymLinks` stays. `SymLinksIfOwnerMatch` would not help, because everything
  in the docroot has the same owner.

### Tests

`test-busybox-run.sh` runs the import and scan tools with BusyBox in place of GNU
tools, then runs the import and scan suites again the same way. It is required: the
suite fails without BusyBox. It fails 34 checks against 10.9 and passes all 56 here.
New as well:
`test-login-guard.php` (10 failures against 10.9), a rewritten MFA harness, and
regression checks in `test-fail-closed.sh`.

No build from 10.5 onward is recorded as installed on real hardware. Build one
with a reboot before relying on this.

## 10.9 — WPVulnerability on by default

Otherwise 10.8. The installer now defaults to yes, and an unset value means on, so
a VM with no Wordfence token is scanned rather than unscanned. The cost is the one
10.8 stated: the provider sees each VM's address and the name of everything it
runs. It is said at the prompt and in `vuln-sources`, and declining writes
`WPVULNERABILITY=0`, which stays off. `WPV_SKIP` keeps named slugs on the VM.

Documentation promising the plugin inventory never leaves the VM was true only of
Wordfence, and now says so. An outage of this source makes that day's scan
INCOMPLETE on every VM using it, which is the intended behaviour.

## 10.8 — a scan that could not run now says so

### Client share link in the repository

A comment in `wp-import.sh`, and two lines of this file, quoted a real download
link: share id, archive name and access token. It reached the public repository
with 10.6, and earlier client scrubs missed it because they looked for known
names and addresses, not link shapes. Replaced with placeholders.
`check-no-client-material.py` now rejects share-link shapes in any text file.
Removing it from the tree does not remove it from git history. **Revoke the link.**

### The daily scan failed silently

`wp-vuln-cron.sh` ran `vulns || true` and alerted only on findings. With no
Wordfence token (the installer allows that) or a feed that stopped downloading,
`vulns` exited with an error, no findings were possible, and the job looked
healthy. A VM could go unscanned indefinitely with nothing said.

`vulns` now exits 3 and prints one `INCOMPLETE:` line per reason when it cannot
check everything: no source, a feed that failed to refresh or is over three days
old, an unreadable feed, an inventory that could not be listed, a lookup that went
unanswered. The daily job logs and emails that. Its outcome is recorded in
`/var/cache/wp-vulns/.last-scan`, and `validate-wordpress.sh` warns on a VM with no
source, an incomplete last scan, or one over three days old.

### Sources that were never queried

`Sources:` printed Patchstack, WPScan and NVD when configured. No code ever queried
any of them; the keys were stored and the labels printed. Removed. `set-key
patchstack|wpscan` now refuses and says why, and `--nvd` says it did nothing.

### WPVulnerability, opt-in

`wp-plugins.sh vuln-source wpvulnerability on`, or at install. No token. Adds
WordPress core, PHP and MariaDB, which were not checked at all, plus an `unfixed`
flag and a notice for plugins closed on WordPress.org.

It is per-component, so the provider sees the VM's address and the name of
everything it runs, and core, PHP and MariaDB versions. That is why it is off by
default. `WPV_SKIP` in `vuln-sources.conf` keeps named slugs on the VM. Lookups run
from the VM like the Wordfence download, so nothing is added to the Squid
allowlist.

Answered, unknown and failed are kept apart. The vendor's client folds all three
into "no vulnerabilities". Here a 404 or an API error flag is an honest no-record,
normal for a commercial plugin, and anything else is INCOMPLETE, including a 200
in an unexpected shape, which a pipeline would have read as an empty list.

### Severity

Results were split on tabs, which `read` treats as whitespace, so an empty CVE
field collapsed and the CVSS score slid into it. A 9.8 with no CVE yet printed as
LOW, and the daily alert drops LOW. Fields now use a separator that holds empty
values. A record with no score is MEDIUM rather than LOW.

### Staged plugins are checked before import

`wp-import.sh scan` reads plugin and theme versions from their headers as text and
matches them before anything is installed. Serious findings count as HIGH at the
gate. A version in a header is the archive's claim, which is why the full scan
still runs after import.

### Import sources

`wasp-egress.sh import-source add <host>`, or at install, with
`activeit.syncedtool.com` offered as an option, off by default. The host is NOT
added to the allowlist: a file-sharing service is an exfiltration route, and that
list is what a compromised WordPress can reach at any hour. `wp-import.sh fetch
url` opens it in a maintenance window for that download and closes it after,
including on failure, and the window expires by itself regardless. Exact hostnames
only, because a leading dot would admit every customer of a shared platform.

### Tested, and not

`test-vuln-scan.sh` (38 cases) and `test-import-source.sh` (17). Reverting the cron
fix, the separator, the jq capture or the window close each fails them.

**Not run:** any live WPVulnerability response, because the API was unreachable and
the shape comes from the maintainer's client code and test fixture; a real
SyncedTool download, which may redirect to a storage host the window does not
cover; Squid honouring the window; anything on real hardware or under busybox.

## 10.7 — native .wpress import

`wp-import.sh` used to decline a `.wpress` and tell the operator to extract it
elsewhere. It now takes one through `inspect`, `extract`, `scan` and `apply` like
any other archive.

### The reader

`payload/lib/wasp-wpress-reader.php`. It settles the design's open question of
shell or Python with neither: PHP in the pinned wp-cli image, which every VM
already has, started with no network, a read-only root, no capabilities and an
unprivileged uid. Nothing new is installed on the VM, and a parser of hostile
binary input does not run on the host.

Every extract walks the whole archive first, so a hostile last member stops the
first write. Refused with no override: traversal in either field, including
through backslashes; absolute paths; control characters and NULs in names; a size
past the end of the file; a file used as a directory; duplicates. Truncated files,
data after the end block and checksum failures are refused as damage. Decoded
chunks are capped, which stops a decompression bomb, and total output is held to
the disk budget while writing, because a compressed archive's size is not known
until it decodes.

Reads pre-7.104 archives, the 7.104+ CRC32 layout, gzip, and password-protected
archives, with the password passed on stdin. Refuses bzip2, because the wp-cli
image has no bz2 extension, and multisite exports, because WASP is single-site.

### What a .wpress dump leaves out

Reading the format was the small part. The dump is not a normal dump, and loading
it as one produces a passing run of a broken pipeline:

- **`SERVMASK_PREFIX_` tables.** `scan`'s option-row check matched only prefixes
  beginning `wp`, so it would have matched nothing and reported "No code in option
  rows". The placeholder is now converted before anything reads the dump.
- **That check was already wrong for any custom prefix**, on every format: a site
  that had changed its prefix, as hardening guides advise, passed unchecked. Fixed
  in the pattern.
- **Blank theme and plugins.** The plugin empties `template`, `stylesheet` and
  `active_plugins` in the dump and restores them from `package.json` itself.
  Imported as-is, the site has no theme, and `apply` reported success.
- **Prefix detection** took the first table ending `options`, and
  `wp_aiowps_options` sorts ahead of `wp_options`. A `.wpress` states its prefix.
- **`*.sql` sweep.** The sweep for dumps would have pulled `schema.sql` out of any
  plugin shipping one, then refused for having several dumps. It does not run for
  `.wpress`.
- **Old addresses** in posts and builder data are rewritten with
  `wp search-replace`, in plain and JSON-escaped form, from the addresses
  `package.json` records.

`package.json` is attacker-controlled and these values reach wp-cli, where
`--exec=<php>` is code execution. Every value is held to a pattern that excludes a
leading dash, whitespace and quotes, dropped rather than repaired if it fails, and
checked again by the shell. Plugins are written as an option, not activated, so no
activation hook runs, and only those present in the extracted tree are listed.

### Defect 30 closed

`apply` now reactivates Two Factor after any import, of any format, verifies it,
and does not report success if it stayed inactive. Earlier notes said this could
not be coded because no database-load step existed. That was wrong: `apply` has
loaded databases since it was written.

### Staging id clash

Ids have one-second resolution, and every failure path removes the directory, so
a clash would have deleted the earlier, good staging set. It now refuses.

### Tested, and not

`test-wpress-reader.php` (52 cases) and `test-wpress-import.sh` (31 cases), the
second driving the real `wp-import.sh` with `podman` stubbed. Re-breaking the
prefix conversion or the scan pattern fails them.

The legacy path was checked against an archive written by the plugin's own 4.5
code. The 7.x layout, chunking and encryption were checked against a third-party
byte-for-byte builder, not a real export. **Not run: a real 7.x export; the
container itself, whose flags are asserted only as text; busybox `ash` (the tests
ran under `dash`); anything on real hardware.**

## 10.6 — the mask that unmasked itself, and one version meaning one version

### Defect 38: the 10.5 `remoteip.conf` mask did not survive the GeoIP rebuild

10.5 fixed defect 32 by masking the image's `remoteip.conf` with a read-only
bind mount, on the grounds that a mount cannot be undone by `podman rm`. True,
and it was applied to the wrong list. The mount went into `WP_VOL_ARGS`, which
only the first `podman run` in stage 06 reads. The GeoIP rebuild, the OpenRC
service and `update.sh` each build their own mount list and share only what is
in `wp-run-extra.env`, and the mask was added after that file was written.

So on any GeoIP install the mask lived from stage 06 until the rebuild further
down the same stage, and the verification ran between the two: it printed
`Image default remoteip.conf masked`, and the install finished on a container
without it. A comment beside the mount said it was "re-applied by every podman
run in this script by construction". It was the same failure as the defect it
fixed, in the fix.

Found by reading the rebuild paths while preparing a second tenant. 10.5 was
never installed on real hardware, so no VM has this.

The mount now joins `WP_EXTRA_VOLS` before `wp-run-extra.env` is written, which
is the one list all four paths read. Stage 06 verifies twice, the second time
against the container the install ends with. `validate-wordpress.sh` now asserts
it on the running container, output-based so that a failed `podman exec` cannot
read as a pass; until now only `proxy-check` looked, and only if someone ran it.
The `proxy-check` remedy names the env file, because mounting it anywhere else
repeats this defect.

`test/check-remoteip-mask.py` holds the shape: it fails against the 10.5 source
on MASK-ENV, MASK-REVERIFY and MASK-LIVE.

### The validator warned on every agent-only VM about a service that is not there

Stage 09 installs `cs-firewall-bouncer` only under `CS_ENFORCEMENT=local`. The
validator asked the same question of every VM, so every tenant behind the proxy
reported "bans are never enforced at the firewall" with a restart command for a
service that does not exist. That is a working system made to look broken, and
it was carried as an unverified open item on a live VM.

It now reads the declared topology. `upstream` passes, and warns only if a local
bouncer IS running, since that is the state that looks like enforcement and is
not. `detect-only` warns. `local` behaves as before.

### One version

10.5 set `WASP_VERSION="10.5"` beside `WASP_RELEASE="10.4"`, under a comment
saying they are the same value. The signing tool reads `WASP_RELEASE`, so the
signed trusted comment would have named the wrong build. `WASP_VERSION_NOTE`
was also still describing 10.4. `check-version-claims.py` now fails when the two
disagree.

### CrowdSec v1.8.1 for new installs

Not a security bump. The two DoS fixes in v1.8.0 are in the HTTP and Kubernetes
audit datasources, which this stack does not acquire from. It is parity: a new
VM on v1.7.8 would be the only one in the fleet on it. **Honest scope:** v1.8.1
has run in production as an agent reached by `update.sh crowdsec`; a clean first
install on v1.8.1 has not been run on hardware.

### Not verified

Everything in 10.5 and 10.6 has passed static checks only. Neither has been
installed on real hardware. The first install is the test, including a reboot.

## 10.5 — php2shell, and the pin that holds a VM on a vulnerable PHP

### CVE-2026-109618 / CVE-2026-109619

Two critical unauthenticated remote code execution flaws in PHP core, patched
upstream on 21 October 2026. Both are reachable over plain HTTP with no
credentials and execute as the web worker. Fixed releases: **8.2.35, 8.3.36,
8.4.27, 8.5.12**.

WASP ships `wordpress:7.1-php8.4-apache`, which serves through Apache with
mod_php — the configuration upstream names as highest risk, because 109618 is
reachable **before any application code runs**. No login slug, allow list,
mu-plugin or geoip rule sits in front of that.

**The pinning problem is the part worth understanding.** WASP resolves image
tags to a digest at install time. That is the right call for reproducibility
and supply-chain integrity, and it means a VM installed before 21 October
keeps running the pre-patch PHP indefinitely however many times the upstream
tag is rebuilt. The pin that protects an install from a tampered image also
holds it on a vulnerable one, and nothing in the validator would have noticed.

Three changes:

**`validate-wordpress.sh` now asserts a PHP version floor**, read from the
running container rather than inferred from the tag — a tag says what was
asked for, the binary says what is serving. Below the fixed release for its
branch it FAILs with the CVE named and points at `update.sh digest-check`,
because the digest must be re-resolved rather than merely re-pulled. An
unlisted branch WARNs rather than passing: 8.1 and older are end-of-life and
receive no upstream fix, which is not a reason to report them clean.

**`session.upload_progress.enabled = Off`** in `php-conf/security.ini`. It is
the documented trigger for 109619 and is on by default; WordPress core does
not use it. Set in the ini because `ini_set()` and `.user.ini` both run too
late to matter. The validator reports it separately from the version, because
it is the one part a site can fix without a new image.

**Two upstream mitigations are deliberately NOT applied**, recorded in the ini
so the decision is visible rather than forgotten. `memory_limit = -1` trades a
hard-to-exploit RCE for an easy denial of service against every other guest on
a shared host. `post_max_size = 8M` silently breaks WordPress media libraries,
which is a poor trade for a partial mitigation.

None of this is a fix. The fix is a patched image. These narrow the window.

### `tools/wasp-pentest.sh` moved out

The external harness is now its own project. It was never installed on the VM
— deliberately, so a compromised box does not come with a scanner already on
it — so what lived here was the source plus a pointer.

This also resolves part of defect 37 by subtraction rather than by fixing it.
The signed manifest covers `install.sh`, `lib/` and `payload/`; `tools/` sits
outside it. The pentest harness was the item that mattered in that gap:
executable code, run against live client sites, whose output decides whether
an operator believes a perimeter holds. A tampered copy that always reports
PASS is this project's characteristic defect with a signature-shaped hole in
it. Moving it elsewhere removes it from *this* trust boundary; wherever it
lives now needs its own integrity story.

`wasp-testreport.sh --perimeter` still produces its section, and it now says
plainly what this repository cannot check: that a control is **configured** is
not that it has an **effect**, and an on-box run cannot tell those apart
because the VM is almost certainly on its own admin allow list.

---

## Unreleased — WASP was publishing the administrator username

From a live client site, 2026-10-25. A credential attack arrived against a
randomly generated ten-character administrator login. The first theory was
that the pair came from the prior compromise of that client's old host. It had
not. **WASP published the username**, and this release closes that and three
other defects found while chasing it.

### Two enumeration routes were never closed, and one comment said so wrongly

`06-wasp-username-privacy.php` shut the three routes security guidance names —
the REST user listing, `?author=N`, and the login error oracle — and asserted
in a comment that oEmbed "exposes the display name rather than the login
name."

That was wrong and had never been tested. oEmbed returns `author_url`, which
is built from `user_nicename`, and `user_nicename` **defaults to
`user_login`**. The endpoint answers unauthenticated, which makes it the
standard route around exactly the REST restriction route 1 implements.

The users sitemap was not considered at all. WordPress has generated
`/wp-sitemap-users-1.xml` by default since 5.5 and submits it to search
engines on publish. On the affected site it contained one entry: the
administrator's author archive, under their login name, crawlable and indexed
for the life of the install.

Both are closed. More importantly, **`user_nicename` is now decoupled from
`user_login`**, which is the control the others lean on — every public surface
prints the nicename, so blocking surfaces one at a time loses to the next
plugin that adds a sixth. New users get an opaque slug at registration, and a
one-time migration covers users that arrived in an imported database, where
`user_register` never fires.

### Importing a client database disarmed two-factor authentication

A dump carries its own `active_plugins`, which replaces the deployment's.
Every plugin WASP installed is deactivated by that one row, **Two Factor
included**.

The mu-plugins are not listed in that option and survive, so
`03-wpvm-mfa-enforce` stayed loaded and enforcing while the plugin providing
the second factor was gone — and that file deliberately no-ops when
`Two_Factor_Core` is absent, because enforcing an unavailable requirement
would lock out every administrator.

Both behaviours are correct alone. Together the site ran with MFA enforcement
loaded, reporting nothing, and no second factor on any account, until a
validator run happened to catch it. `docs/IMPORT-DESIGN.md` now carries this
as a named step rather than a bullet in a list.

### The remoteip fix was reverted by the installer, a few hundred lines later

The image ships `conf-enabled/remoteip.conf` declaring every RFC1918 range an
internal proxy. Stage 06 removed it with `podman exec … rm` and printed a
success line.

That file lives in the image layer. The GeoIP rebuild **further down the same
script** does `podman rm -f wordpress` and re-runs it, so the removal was
undone during provisioning, by the installer, after reporting it done. Any
later recreation does the same. `proxy-check` suggested the same `rm` to
operators, with the same lifetime.

It is now masked with a read-only bind mount of an empty file, which no
rebuild can undo, and the block that used to remove it only verifies the mask.
`proxy-check` explains the lifetime difference instead of recommending a fix
that evaporates.

### `nginx-snippet` would have IP-restricted the public front end

The generated admin location was one regex, `^/(wp-admin/|wp-login\.php|slug)`
— which matches `/wp-admin/admin-ajax.php`, the endpoint the **public** front
end calls for Elementor, contact forms and most interactive plugins.

Applied as generated, every visitor loses the site's interactive elements
while every admin page keeps working, so nothing about the symptom points at
the proxy config. An exact-match `location = /wp-admin/admin-ajax.php` now
precedes it; `=` outranks a regex regardless of file order.

The same command also emitted `/boob` as its example slug in output handed to
operators, and omitted the `wp-config.php` / `readme.html` / `license.txt`
denies, the dotfile rule, `.well-known`, and the uploads no-execute rule that
`README.md` specifies — so the two sources of truth disagreed about what a
complete config was. All are now emitted.

### Container health checks never ran, and said "starting" forever

Podman schedules health checks through systemd transient timers. Alpine runs
OpenRC. On a VM inspected after six days MariaDB reported `Status: starting`,
`FailingStreak: 0`, `Log: null` — not a check that failed, one that had never
executed once. Run by hand it returned 0 immediately.

Stage 06 already knew not to block on it and used `mariadb-health-check.sh`
instead, but kept the declaration "for `podman ps` display purposes" — a
display that shows a database perpetually coming up. A cron entry now runs the
checks Alpine will not schedule, for every container that declares one.

### Not changed, and why

`wp-geoip-setup.sh` grants `Require ip 10.0.0.0/8` in its country-test
`<Location />`. That reads as over-granting and is not: since `AuthMerging
And`, reaching wp-admin still requires passing the allowlist in
`wp-security.conf`, Podman's container network lives in `10.89.0.0/16`, and
the in-container health check calls `127.0.0.1`. Narrowing it to the site
VLANs would 403 both and the install could never see WordPress as healthy. The
file now says so, so the next reader does not "fix" it.

### What worked: the CrowdSec chain, proven live

The same incident validated the detection and enforcement path end to end,
against a real attacker rather than a fixture:

```
14:39:09 UTC   02-wpvm-login-guard logs the failure, sends the alert
14:39:25 UTC   the edge bouncer denies 198.51.100.23 with 'ban'
```

Sixteen seconds, unattended. Every link that was once inert — mu-plugin
logging, acquisition reading the right filename, parser matching, scenario
firing, LAPI decision, bouncer pulling — carried the event, and the latency is
measurable rather than asserted because the alert mail timestamps detection
and the nginx log timestamps enforcement.

`test-fail-closed.sh` opens by naming this chain as the canonical control that
was "present, well-formed, and inert." That note now carries the live result
alongside it. A changelog that only accumulates defects teaches that the
system is a pile of near-misses; this one is a control with a measured
response time.

The lockout alert earned its place too. It carries a line telling the operator
that if the reported address is their reverse proxy rather than a real client,
forwarding is misconfigured and the lockout is affecting every visitor —
self-diagnosing output that distinguishes two very different situations before
anyone starts investigating. Here it correctly did not apply.

### Tests

`test/check-enumeration-routes.py` — 16 assertions covering each of the five
disclosure routes individually, the nicename control and its import migration,
and every rule the generated proxy config must carry. Verified against the
unfixed source: routes 4 and 5 and the admin-ajax location fail without these
changes.

---

## Unreleased — the installer now reads the host instead of trusting the answer

From the client-a install on pve01 (2026-10-17). Every prompt answered,
the Alpine image built and verified, the whole payload injected — then dead at
VM creation on:

```
storage 'local-vm' does not exist
```

Fifteen minutes and a full questionnaire for a one-character typo the host could
have refused at the prompt. **Three faults lined up to make that possible**, and
all three are fixed.

### The storage list printed nothing

`pvesm status` columns are `Name Type Status Total Used Available %`. The awk
filtered on `$2=="active"` — but `$2` is the **type** (`lvmthin`, `dir`) and is
never the string `active`, so the filter matched nothing and `$4` printed Total
rather than the type. The operator saw `Available storages:` followed by a blank
line.

Then the default was hardcoded `local-lvm` regardless of what the host had, and
the answer was never checked against anything.

Now: the list is correct, the default is a storage that actually exists on
**this** host, and a name that does not exist re-prompts — with a
nearest-match suggestion, because the failure being replaced was `local-vm`
for `local-lvm`, which reads as correct at a glance.

### Validation at every prompt that names something real

Predicates live in `lib/00` — inside the signed manifest. `tools/` is not
signed, so an installer that read its facts from `tools/wasp-topology.sh` would
have a verification gap; the standalone tool keeps its richer map, plan and
bundle modes, and the installer carries only what it needs to refuse a wrong
answer.

| Prompt | Now refuses or warns |
|---|---|
| Storage | a name with no active image storage — re-prompts |
| Bridge | a bridge that does not exist — re-prompts |
| VLAN tag | out of 1–4094; **a tag on a non-VLAN-aware bridge** (Proxmox accepts it and delivers the frames untagged, so the guest lands on the wrong segment with no error); a tag another guest already uses |
| Static IP | an address another guest already holds — an ARP conflict presents as intermittent loss on both hosts, not a clean failure |

The VLAN-awareness warning says what to change and that it is a live network
change worth wrapping in a revert timer, rather than just naming the condition.

### What is already on the host, shown before the questions that collide with it

VLAN tags and addresses in use are printed immediately before the network
prompts — at the point where they change an answer, not as a separate summary
at the top. Both collisions they prevent are silent: a reused tag puts two trust
boundaries on one segment and both keep working; a colliding subnet makes a
remote site invisible over an overlay, because the directly-connected route
wins.

It is read from Proxmox's guest configuration, so a VM addressed inside the
guest is invisible — stated at the prompt, because a check that silently covers
half the cases is worse than one whose limit is known. The full map and a
non-colliding proposed stack remain `tools/wasp-topology.sh --plan`.

### The interface hint was teaching the wrong answer

It printed `10.0.0.4  (subnet: 10.0.0.4/24)`. The subnet is `10.0.0.0/24`. The
operator then entered `10.0.0.4/24` at the SSH and wp-admin CIDR prompts —
which is what the installer had just told them their subnet was. nft and Apache
both normalise it, so it worked, and the summary displayed it back as though it
were a network.

It also offered the NetBird overlay address as a candidate, with a `/16` of
CGNAT presented as "your subnet". Now the real network address is computed, and
overlay, link-local and loopback are left out — a list you have to know to
ignore is not a hint.

### The one prompt that can cost you the login path printed no hints at all

Asked from Arizona, over NetBird, at the live prompt: *"what should I input,
there are no ip examples"*.

Correct — the SSH CIDR question printed nothing, while the wp-admin CIDR
question thirty lines later printed the full host interface list. Backwards:
a wrong wp-admin answer is an annoyance, a wrong SSH answer is the login path.

It is also the question whose answer is least guessable, because of a trap
nothing in the installer named. An overlay peer reaching a host that is **not**
itself a peer goes through a routed subnet advertised by one that is, and both
common overlays NAT that traffic **by default** — NetBird's `Masquerade` toggle
on a network route, Tailscale's `--snat-subnet-routes`. The VM then sees the
*routing peer's* address, never the operator's `100.x`. So the two plausible
answers are mutually exclusive and **each one locks you out if the other is
true**:

| what you allow | masquerade on | masquerade off |
|---|---|---|
| `100.64.0.0/10` only | locked out | works |
| the host's LAN only | works | locked out |

The prompt now prints the host's interfaces, lists the overlay address it
deliberately excludes from VM-address hints — same data, opposite correct
answer — detects whether an overlay-owned NAT rule exists, and where the VM
address is already known **computes** the masqueraded source rather than
describing it:

```
  ⚠ This host NATs overlay traffic (a masquerading NetBird/Tailscale route).
  ⚠   A remote peer therefore reaches the VM as 10.20.1.254 — its own 100.x
  ⚠   address is rewritten and never arrives. Allowing only the overlay
  ⚠   range would lock you out. 10.20.1.254/32 is the precise answer.
```

When no NAT rule is found it says *not detected*, which is weaker than *off*,
and says so.

**The detector was wrong on its first cut**, found by testing it against a
ruleset that plainly masqueraded and watching it report nothing. It piped
overlay-named lines into a masquerade grep, but nft puts the chain name and the
rule on different lines:

```
chain netbird-rt-nat { type nat hook postrouting priority srcnat;
  ip saddr 100.64.0.0/10 ip daddr 10.20.101.0/24 counter masquerade
```

so no single line held both and the intersection was always empty. It now
matches the block. Six behavioural tests cover it, including the two
false-positive directions (a forward-only overlay, and an ordinary NAT'd
Proxmox bridge), and the suite fails when the single-line grep is restored.

### Squid asked a resolver the firewall never opened

Two halves of one control, written from the same variable name, on opposite
sides of the disk image:

```sh
# lib/03 — Proxmox host. Opens the firewall from Squid to these and nothing else.
for _d in ${VM_DNS:-9.9.9.9 149.112.112.112}; do
      ip saddr 10.89.10.2 ip daddr ${_d} udp dport 53 accept

# payload/stages/09 — inside the VM. Writes squid.conf's resolvers.
_sq_dns="${VM_DNS:-9.9.9.9 149.112.112.112}"
```

Identical expression, identical fallback — and `lib/06` injected
`VM_STATIC_IP` but never `VM_DNS`. So the host had the value and the VM did
not, the fallback fired on one side only, and the firewall permitted the
operator's resolver while Squid asked Quad9.

Every Squid lookup went into a drop:

```
TCP_TUNNEL/503 0 CONNECT api.wordpress.org:443 HIER_NONE/- -   (30010 ms)
NONE_NONE_ABORTED/000                                          ( 3002 ms)
```

and WordPress reported *"An unexpected error occurred. Something may be wrong
with WordPress.org or this server's configuration"* — which is precisely the
symptom `squid.conf`'s own comment warns about, written after a previous
resolver failure that was *"indistinguishable from a policy denial"*.

**It only appears when the operator picks a resolver other than the default.**
Choose Quad9 and both sides agree by accident. The client-a install
chose the segment gateway — the better answer, and the one that exposed it.

Nothing in the install reported a fault. The site served, Apache was healthy,
CrowdSec was fine; only *outbound* calls failed, so it presented as a plugin
install failing rather than as a broken control.

`VM_DNS` is now injected, and the test is general rather than specific: every
`${VM_*}` a payload stage or tool reads must be something `lib/06` put there.
A payload reading a variable only the host sets is reading its own fallback,
and this is the second time that shape has cost a day — the resolver leak
above is the same lesson from the other direction.

### A comma list reached Apache, and Apache does not take commas

A regression introduced by this same release, which makes it the most
instructive one here.

`_ask_cidr` was taught to accept several ranges because the client-a
operator typed two and was rejected. The prompt was fixed. The nftables
consumers were converted with `_csv`. **The one consumer that needs the
opposite convention was not touched:**

```sh
_allow+=$'\n'"            Require ip ${ADMIN_CIDR}"
```

Apache's `Require ip` takes a **space**-separated list. A comma is a syntax
error, so `wp-security.conf` stopped parsing, Apache never started, and every
request to the VM was refused — which NPMplus reported as a 502 on a VM that
otherwise looked healthy.

**It surfaced two stages and three screens away from its cause:**

```
=== GeoIP country filtering — building mod_maxminddb image layer ===
  ⚠   GeoIP setup failed — full detail in /var/log/wp-geoip.log
```

```
ip address '100.64.0.0/10,10.20.1.0/24,10.0.0.0/24' appears to be invalid:
The specified network mask is invalid.
```

GeoIP rebuilds the Apache layer and runs a config test, so it was the first
step to *validate* the file rather than merely write it. Nothing between the
broken write and that test noticed.

`_ssv()` has existed in `lib/00` the whole time, directly below `_csv()`, with
`# ...and the reverse, for Apache's Require ip` in its own comment. Both sites
now convert explicitly. Three tests: `_ssv` behaviour, a guard at each call
site, and a negative check that **no** `Require ip ${VAR}` remains — the raw
form is the bug and it reads as correct.

**Two conventions side by side is the design that makes this easy to get
wrong.** Keeping them is still right — nftables and Apache genuinely differ —
but every new consumer of a list value is a chance to pick the wrong one, and
only a test at the call site catches it.

### The VM booted with the hypervisor's resolver, not the operator's

The most expensive of the set, and latent since the static-addressing option
was added. Two faults compounding:

**`lib/04` copies the Proxmox host's `/etc/resolv.conf` into the image** so
`apk` can resolve inside the chroot. Correct, and nothing replaced it
afterwards.

**`lib/05` wrote the operator's choice as `dns-nameservers` in
`/etc/network/interfaces`** — which is a Debian `resolvconf` extension.
**Alpine's busybox ifupdown parses that line and discards it.** No error, no
warning, `/etc/resolv.conf` never touched. The answer went into a file nothing
on the system reads.

So the VM resolved with whatever the hypervisor happened to be using, while the
installer printed the operator's choice twice:

```
✔  DNS: 10.20.101.1
✔  Static IP: 10.20.101.10/24 ... DNS: 10.20.101.1
```

On client-a the host runs NetBird, which owns that file and points it at
`100.64.0.10`. The VM has no route to `100.64.0.0/10`, and the site's own
firewall blocks `SITE_NETS → PRIVATE_NETS` — which that alias includes. Every
lookup timed out:

```
FATAL: apk failed — networking up?
```

Fifteen minutes into an unattended build, with a one-line log, on a VM whose
address, route and gateway were all provably correct.

**Latent across 96 deployments.** Before NetBird took that file over, the
host's resolver was a routable LAN address, so the leak was invisible and
harmless — the VM resolved fine, just not through the resolver anyone chose. A
host running systemd-resolved (`127.0.0.53`) would have exposed it the same
way.

`/etc/resolv.conf` is now written directly, in both addressing modes, and the
leaked copy is replaced rather than left. An unreachable resolver is refused
before the VM ships:

```
⚠ Refusing to ship this VM with an unreachable resolver: 100.64.0.10
⚠   Loopback and CGNAT/overlay addresses belong to the host that
⚠   generated them, not to this VM. It would boot, look healthy,
⚠   and fail at the first apk fetch with no mention of DNS.
```

Six behavioural tests, driven against a mounted image seeded with the exact
NetBird file: the choice lands, the leak is gone, CGNAT and loopback are both
refused, DHCP clears the host copy too, and a second resolver is not dropped.
All five relevant cases fail when the write is removed.

**Existing VMs built before this are worth checking.** They are not
necessarily broken — but their resolver is the hypervisor's, not the one
recorded at install time:

```sh
qm guest exec <vmid> -- cat /etc/resolv.conf
```

### An explicit "yes" could be discarded by the next answer, silently

From the client-a install, and the worst of the three because the
installer printed a confirmation that then became false.

The operator was asked whether to add the CGNAT overlay range, answered **y**,
and was told:

```
✔    Overlay range included — your remote source address is covered.
```

The next prompt offered a default assembled from everything answered so far —
`10.20.10.10,203.0.113.10,10.20.1.254/32,100.64.0.0/10` — and they typed two
on-site addresses. That answer **replaces** the default rather than adding to
it, so the overlay range, the SSH source and the public admin IP all went in
one keystroke, with the confirmation line still on screen above it.

Replacing is the right behaviour for an editable default. Doing it silently is
not, because this default is not a suggestion — it is the set of answers
already given, one of them an explicit yes to a separate question.

Under `upstream` enforcement the cost is not theoretical: a ban this VM
proposes is applied by the bouncer to every site behind the shared LAPI, and
the entries that vanished are precisely the remote-administration paths. The
prompt now names what went and offers it back:

```
  ⚠ Your answer replaced the default rather than adding to it.
  ⚠   These were offered and are now NOT whitelisted:
  ⚠     10.20.10.10
  ⚠     203.0.113.10
  ⚠     10.20.1.254/32
  ⚠     100.64.0.0/10   ← you answered YES to this one prompt ago
  ⚠   You chose upstream enforcement, so a ban proposed here is applied
  ⚠   by the bouncer to every site behind that LAPI — including from
  ⚠   whichever of these addresses you administer through.
    Add them back alongside what you typed? [Y/n] :
```

The existing proxy-specific check stays — its failure mode is every site at
once, which earns its own wording.

Five behavioural tests, driven with that install's exact answers. Two of them
guard the directions that make a warning worthless: declining must leave a
deliberately narrow answer untouched, and an unchanged default must raise
nothing at all.

**The first cut of those tests failed against working code.** They piped the
answer into the block — `printf '%s\n' "$2" | . "$_w0"` — and the right-hand
side of a pipe runs in its own subshell, so the block's assignment to
`CROWDSEC_WHITELIST` was discarded and every case read as "dropped silently".
A herestring fixes it. Worth recording because the false result pointed at the
code rather than the harness.

### The reverse-proxy question is now asked before the rules it governs

Same defect, different shape, found while fixing the one above: the installer
held what the operator needed and asked anyway.

The proxy address was asked **34 lines after** both address restrictions it
determines. Behind a proxy, `mod_remoteip` substitutes the real client address,
so the Layer 2 `Require ip` rules match the **client** and not the proxy — and
that sentence appeared on screen only once both answers had already been given.

Asked first now, which lets both later prompts be concrete instead of
conditional. The Layer 1 web question recommends the address itself:

```
  ➜ You named a proxy, so 10.20.10.10 is the answer here: the VM then
  ➜   answers 80/443 for the proxy alone and nothing can reach WordPress
  ➜   by addressing this VM directly.
```

and the wp-admin question names the obvious wrong answer before it is typed,
along with the failure it produces:

```
  ⚠ With the proxy at 10.20.10.10, Apache matches this against the REAL
  ⚠   client address out of X-Forwarded-For — not against the proxy.
  ⚠   So answer with where you browse FROM. Entering 10.20.10.10 here
  ⚠   would admit every visitor the proxy forwards, which is everyone.
  ➜   If the proxy does not send X-Forwarded-For, every request looks
  ➜   like it came from 10.20.10.10 and wp-admin returns 403 to you too.
  ➜   Confirm after first boot:  wp-hardening.sh proxy-check
```

The wp-admin prompt also lists the overlay address, for the same reason the SSH
prompt does: it is excluded from VM-address hints because nothing should be
assigned on an overlay interface, but this question asks where you browse from,
and for a remote operator that *is* the overlay.

The ordering is asserted structurally rather than left to review — the suite
compares the line numbers of the three prompts and fails if the proxy question
moves back below them. 98 fail-closed tests.

### The deferred MFA installer reported a clear it had not performed

Found while answering "how do I get MFA active on 500". Stage 10 defers the
Two Factor plugin install — it cannot run before the WordPress setup wizard
finishes — and records a production blocker saying so. `wasp-mfa-deferred.sh`
then installs the plugin on the first run after setup completes and removes
that blocker.

It removed nothing. The blocker stage 10 writes reads:

```
MFA was requested but the Two Factor plugin cannot be installed until
WordPress setup is completed
```

and the clear filtered on `Two Factor plugin is not active` — which is
`validate-wordpress.sh`'s failure text for a different condition entirely.
The two were never the same string.

What makes this worse than a no-op is the shape of the failure. `grep -v`
with no match emits the whole file, `[ -s ]` on that is true, and the file
is moved back over itself unchanged — down the branch that logs:

```
MFA blocker cleared; other blockers remain
```

So the plugin installs, MFA works, the log says the blocker is gone, and the
VM refuses to certify forever over a condition that was resolved minutes
after boot. A false all-clear costs more than a missing one: it sends the
operator looking at the wrong half of the system.

The clear now checks the blocker is present before claiming to have removed
it, and says plainly when it is not. The pattern lives in one variable that
the suite compares against stage 10's literal, so the two cannot drift apart
again without a test failing.

### `install-file`'s "did you mean" hint could never fire

The hint exists because a case-mismatched transfer (`Divi.zip` sent,
`divi.zip` asked for) reports "No such file" from both the transfer and the
install, which reads as a failed transfer rather than a wrong name.

Two faults in one block meant it never once reached an operator:

- it sat **below** the existence check, which returns first — so it ran only
  when the file *did* exist, which is exactly when there is nothing to hint at
- it read `$_f`, a stale global left behind by the Wordfence feed cache
  function fifty lines up, so the directory it listed was the vulnerability
  cache rather than the operator's inbox

Neither is visible from outside: the symptom is a hint that simply never
appears, which looks identical to not having written one. The block now lives
inside the failing branch and reads the path the operator supplied. Both
faults are asserted separately — one for the variable, one for reachability.

### The MFA verification command could not verify MFA

Stage 10's blocker closed with an instruction, repeated as menu item 14
("MFA / Two Factor status"):

```
Verify with: wp-plugins.sh status
```

`show_status` lists plugins with updates **available** and plugins that are
**inactive**. A successfully installed, activated, up-to-date Two Factor is
in neither list. So the documented way to confirm MFA printed nothing
whether MFA was working perfectly or absent entirely — and nothing is also
what a broken install prints.

A subcommand that does not exist fails loudly and gets found in a day. One
that exists and cannot answer the question asked is the silent kind: the
operator reads the empty output as the answer. This is the third fault in
the same feature, alongside the blocker that never cleared and the log line
that said it had.

There is now a `wp-plugins.sh mfa` subcommand that reports what was actually
being asked — whether the enforcement mu-plugin is installed, whether
enforcement is on, and whether the Two Factor plugin is active — and names
the lockout risk explicitly when enforcement is on without an active plugin.
The blocker text and menu item 14 both point at it.

Two assertions guard this. One compares every `wp-plugins.sh <sub>` the
payload *recommends to an operator* against the dispatch table, so a
recommendation can no longer name a command that does not exist. The other
pins the MFA route specifically, since `status` exists and would pass the
first check while still being the wrong answer.

### `update.sh` status printed a blank where the bouncer state belongs

```
  Firewall : 2 nft tables
  Bouncer  :
```

`rc-service cs-firewall-bouncer status` emits nothing when the service does
not exist, and the line printed that nothing. In agent-only mode — the VM
reports to a LAPI on another host and the bouncer runs there, in front of
that host's own proxy — no local bouncer is the *correct* state. The report
made the correct state indistinguishable from a broken one, and cost a
diagnostic round trip on a VM that was working.

It now names the mode: a local service's status if there is one, "agent-only,
reporting to a remote LAPI" when the credentials point off-box, and "not
installed" otherwise. The remote test reads the URL out of
`local_api_credentials.yaml` and checks it is not loopback — written with
`sed` and a plain ERE rather than the negative lookahead it wants, because
busybox grep has no PCRE and the lookahead version would have failed open
on every VM.

### A prompt with no stdin reported itself as a declined answer

```
root@pve01:~# qm guest exec 500 -- update.sh crowdsec v1.8.1
  Update CrowdSec to v1.8.1? [y/N]:    Skipped.
```

`ask_yn` was `read ans` with no EOF handling. `qm guest exec` gives the
process no stdin, so `read` returned immediately with an empty answer and
the caller printed `Skipped.` — character for character what it prints when
the operator types `n`.

So the update did not happen, and it was reported as a choice the operator
had made. They had no way to see that the question was never answerable.

The prompt now says so, and says explicitly that nothing was skipped by
choice. It still returns false, because no stdin must never mean yes.

Deliberately **not** given a `--yes` flag. One of these gates asks whether
to proceed *without a completed CVE scan*; an unattended mode that can
answer that one is a worse failure than having no unattended mode. A test
asserts no such flag appears, alongside one that runs `ask_yn` with stdin
closed and fails if it ever returns true.

### The wp-admin IP allowlist had never been enforced on a GeoIP install

**The only defect in this series with live exposure rather than bad
reporting.** Found on a client VM, 2026-10-18, by an operator who noticed
the admin slug was reachable from US cell service but blocked from a VPN in
another country, and correctly read that as "GeoIP is working, the IP
restriction is not."

`geoip.conf` wraps its country test in `<Location />`:

```apache
<Location />
    <RequireAny>
        Require ip 10.0.0.0/8
        ...
        <RequireAll>
            Require env MM_COUNTRY_CODE
            Require env AllowCountry
        </RequireAll>
    </RequireAny>
</Location>
```

Apache applies sections in a fixed order — `<Directory>`, `<DirectoryMatch>`,
`<Files>`, then `<Location>` — and `mod_authz_core`'s `AuthMerging` defaults
to `Off`, meaning a later section's authorization logic **replaces** an
earlier one's rather than combining with it.

`wp-security.conf` restricts admin with `<DirectoryMatch "...wp-admin">` and
`<Files "wp-login.php">`. Both are applied *before* this `<Location />`,
which matches every URL on the site. So the GeoIP block replaced them
outright. The only surviving control on wp-admin was the country test —
plus `Require ip 10.0.0.0/8`, which grants access to anything presenting an
RFC1918 address with no country check at all.

Two features, each correct alone, silently cancelling one of them out.

What makes this the dangerous shape rather than merely a bug: testing it
from abroad returns 403, which reads as the restriction working. It never
consulted the allowlist. The generated config, the installer's prompts and
the comments inside `wp-security.conf` all describe a control that was not
running.

`AuthMerging And` in the generated block requires both to pass, which is
what the config always claimed. Verified on the affected VM: an allowed
request became the expected 403.

Guarded structurally — any generated `<Location>`/`<LocationMatch>` carrying
`Require` directives must declare `AuthMerging And`, so the next site-wide
rule cannot reintroduce this.

### install-file reported activations that had not happened

Two installs in a row printed `✔ Activated (verified)`. Both were inactive.
Three faults stacked so the message could not come out false:

- the slug came from the **zip file name** — `elementorpro432.zip` yielded
  `elementorpro432`, where the real slug is `elementor-pro`; a plugin's
  directory name has no reliable relationship to its file name
- `|| true` discarded the resulting error
- the check asked whether *anything* was active, not whether *this* was —
  always true for a theme, and true here for plugins because another plugin
  already was

The slug now comes from diffing wp-cli's own list across the install, with
the zip's top-level directory as fallback for a re-install; the error is
kept and printed; and the verification names the slug it checked.

### install-file could not read its own input

The wp-cli container runs `--user 33:33`. A zip fetched with curl or scp is
commonly mode 600 root, so the mount succeeded and uid 33 could not read it:

```
PCLZIP_ERR_READ_OPEN_FAIL (-2) : Unable to read archive
```

which names neither permissions nor the container user, and sends the
operator back to inspect a download that was fine. The staged file is now
made readable, and when it cannot be, the message says why.

### The malware scanner reported zero findings while printing 48

```
[SUSPECT]  php_in_nonphp_extension: /…/wp-config.php
…48 lines…
  critical 0   high 0   suspicious 0   info 0
```

Two independent faults.

The findings loop was the right-hand side of a pipe, so `_crit`/`_high`/
`_susp` ran in a **subshell** and every counter increment was discarded when
the pipe closed. A genuine detection would have summarised as zero too — and
the summary is the line an operator reads.

And `wpvm_php_in_nonphp_extension` matches `<?php`. Its own meta says
"Scanned only against uploads and media paths", but it was run against the
whole tree, so it flagged every legitimate PHP file on the site including
`wp-config.php` and WASP's own mu-plugins. A scanner whose output is
entirely false positives trains the operator to ignore it, which is worse
than no scanner.

The loop now reads from a file, keeping counters in scope. Uploads-scoped
rules live in `wp-malware-uploads.yar` and are run only against
`wp-content/uploads` and `cache` — scope enforced by which paths are
scanned, not by a comment in a meta block. A test asserts stage 10 actually
installs that ruleset, since one the installer never copies is one that
silently never runs.

### A 256 MB /tmp silently blocked every security update

Found on a client VM, 2026-10-18:

```
FATAL  failed to download vulnerability DB: ... write
/tmp/getter1810505020/archive: no space left on device
✗  DEPLOYMENT_PROFILE=production requires a COMPLETED scan. Refusing to
   update on an unknown security state.
```

`--cache-dir` governs where Trivy **keeps** its vulnerability database.
It does not govern where Trivy **stages the download**, which goes through
`TMPDIR`. On Alpine `/tmp` is a tmpfs sized from RAM — 256 MB on this VM,
against 14.1 GB free on the real disk. The database is several hundred MB,
so it could never fit and never would.

The misdirection is the expensive part. The failure announces itself as a
*vulnerability database* error, so it reads as Trivy being broken or the
proxy blocking the download. `df` on `/` shows ample space. Nothing in the
message mentions `/tmp`, and nothing suggests disk at all.

And because the production profile correctly refuses to update on an
incomplete scan, the consequence was that **no security update could be
applied to the VM** — CrowdSec, WordPress, MariaDB, all blocked, by a tmpfs.

Trivy now stages through the cache directory, which is on real disk by
definition since the database has to live there anyway. The relocation is
skipped unless the directory is genuinely writable — pointing `TMPDIR` at a
path that cannot be created would break `mktemp` for the whole script, which
is a worse failure than the one being fixed. If relocation fails and `/tmp`
is under 1 GB, it says so in those terms before the scan runs, rather than
leaving an accurate-but-misleading symptom to be decoded.

Worth recording what went *right*: the production gate refused to treat
"the scanner did not run" as "the scanner found nothing". That distinction
is the whole point of the fail-closed design, and it held.

### The CrowdSec upgrade rolled back on a container that was merely starting

```
 → Stopping CrowdSec cleanly before replacement.
✗  LAPI not responding — rolling back.
```

The post-replacement health check waited `6 × 5s` — thirty seconds. A
version jump (v1.7.8 → v1.8.1) migrates config and the local database on
first start, and the entrypoint reconciles its COLLECTIONS list before the
API answers. On a modest VM that is comfortably past thirty seconds, so the
update rolled back every time on a container that was doing exactly what it
should.

The rollback itself worked correctly — the previous container was restored
and intrusion protection stayed up. But it then **destroyed the new
container**, which held the only evidence of why the upgrade failed. The
operator was left with one line, nothing to investigate, and a next attempt
that would fail identically because nothing had been learned.

The wait is now three minutes, it says what it is waiting for rather than
sitting mute, and it gives up early if the container has actually exited
rather than waiting out the full timeout on something already dead.

On failure the container's logs, `cscli lapi status` and the exit code are
appended to `/var/log/wasp-crowdsec-upgrade-failed.log` and the last twelve
lines printed, *before* the rollback removes the container.

The guard asserts the wait VALUE rather than the loop text — the count lives
in a variable now, and a test grepping for `seq 1 6` would sail straight past
someone lowering it back. The first version of that test did exactly that,
and only the negative test caught it.

### Fifteen PHP warnings per request buried a real fatal

Found while diagnosing an Elementor crash on a client VM:

```
PHP Warning: Constant WP_DEBUG already defined in
  wp-config.php(128) : eval()'d code on line 1
PHP Warning: Constant WP_DEBUG already defined in wp-config.php on line 131
… thirteen more, on every request …
```

The official image evaluates `WORDPRESS_CONFIG_EXTRA` through `eval()` at
line 128. Stage 06's repair block then injects the same defines literally at
line 131, because its presence check reads the file textually and did not
match what the image had written. Every constant ends up defined twice.

Harmless to the site, corrosive to diagnosis. `php-errors.log` reached
1.4 MB of this, and an operator hunting an actual Elementor fatal found it
forty lines up, nearly off the end of a `tail -40`. A log nobody can read is
a log nobody reads, which makes this a *reliability* defect rather than a
cosmetic one — it degrades every future incident on the VM, not this one.

The injection is now idempotent — `defined("X") || define("X", …)` — which
is more robust than trying to predict what the image did. Only `define()`
calls are rewritten; other statements in the extra (the X-Forwarded-Proto
block) pass through untouched, and the result is syntax-checked.

162 fail-closed tests.

### A client migration, and the six defects it found

All from one real import on 2026-10-20: a cPanel account backup of a
WordPress site that turned out to have been compromised since November 2024.
They are logged together because they form a chain, and the chain is the
lesson.

**`wp-import.sh fetch url` had no proxy.** It called `curl` directly, so on
any VM running the egress filtering that is this product's purpose, the
request was dropped at the firewall. A documented path that could not work
on a correctly configured install. It now routes through Squid, prints the
`wasp-egress.sh allow` line for the host it is about to contact, and on
failure points at Squid's log instead of saying only "Download failed".

**A share link ends in an access token, not a filename.** `basename` of
`.../backup/client-a.zip/<token>` gave the token, so a 653 MB archive
landed with no extension under a name matching nothing the operator had
asked for — and `inspect client-a.zip` then said "Not found" about a file
that had downloaded perfectly. The real name is now recovered from the path.

**`SCAN_PATH` was wiped before it was read.** An unconditional
`SCAN_PATH=""` erased any inherited value, so
`SCAN_PATH=/tree wp-malware-scan.sh yara` silently scanned the live site and
reported *it* clean. 33 MB of imported uploads went into production behind a
verdict that had never looked at them.

**A flag after the command was silently discarded.** The option loop breaks
at the first non-flag argument, so `wp-malware-scan.sh yara --path /staged`
dropped `--path` and scanned the default target. Same failure, second route.
A misplaced flag now refuses rather than scanning something else: reporting
"nothing critical found" about the wrong tree is the most expensive thing
this tool can do.

**The import confirmation could not tell EOF from a refusal.** `apply`
printed "Cancelled — nothing changed" on EOF — identical to what it prints
when the operator declines. Run over `qm guest exec` it cancelled silently,
and the operator continued through the follow-up steps against a database
that had never been imported.

**And the depth limits, which are the reason the rest mattered.** See the
entries below: because the pipeline could not read the archive, the work was
done by hand, and the hand-copy went around the scan gate.

Each of these is individually small. Together they moved a webshell from an
archive into a live site while four separate checks reported success.

### The import pipeline could not read a cPanel backup, and that was a security bug

A full-account backup nests the site at `<account>/public_html/`, so
`wp-content` is at depth 3 and the UpdraftPlus `-db.gz` at depth 5.
Site-root detection searched to `maxdepth 2`; dump collection to
`maxdepth 3`. Both missed.

The consequence was not "the tool reported nothing". It was that **the
operator worked around the pipeline**, because that was the only way
forward — and the hand-copy bypassed the scan gate that stands between a
staged tree and the docroot. The tree they copied in contained a webshell.

A limit that makes the sanctioned path unusable does not merely fail. It
routes the work around the control.

Detection now searches deeper and chooses by two rules, because a backup
archive is full of decoy `wp-content` directories (`updraft/`,
`plugins-old/`, `upgrade-temp-backup/`, `.trash/oldsite/`): a site root has
`wp-content` **and** `wp-includes` or `wp-config.php` beside it, and the
shallowest match wins. Verified against a tree carrying all four decoys.

**Multiple dumps are refused rather than guessed.** `ls | head -1` takes the
first *alphabetically*, so `backup_2025-08-21` beat `backup_2026-04-14` —
the oldest. Restoring a site eighteen months earlier than intended is not a
failure anyone catches quickly: it comes up, looks plausible, and is quietly
missing a year and a half.

### The prefix rewrite reported success and left the site with no roles

Same import: table names rewritten correctly, capability keys not. Every
check passed and the site had no roles at all.

```
wp-cli:  Error: Role doesn't exist: administrator
admins:  (empty)
```

`wp_capabilities`, `wp_user_level` and `wp_user_roles` are stored as
`meta_key` / `option_name` **values** carrying the prefix. The sed covering
them is correct — verified under GNU sed and busybox 1.36 — so the cause is
specific to what that backup plugin emits.

Which is the lesson: rewriting *values* by pattern-matching SQL text is
guessing at someone else's serialiser. Table names must be done in text
because they are structural; the keys need not be.

The outcome is now asserted in SQL after import, where it is exact and
format-blind, and it runs whether or not the text pass appeared to work —
because "appeared to work" is precisely the failure. Stranded keys are
reported with their consequence named, rather than a successful import of a
site nobody can log into.

### Two rules for the obfuscation family that got past YARA

The webshell used `goto`-dispatch control flow and assembled
`file_put_contents` from character indices, so the dangerous name never
appeared in the file. Nothing in the ruleset matched it. Only the structural
"PHP in uploads" check caught it, and only after it was already live.

- `wpvm_goto_dispatch_obfuscation` — more than five `goto` jumps alongside
  `$_POST`/`$_GET`/`$_REQUEST`. PHP's `goto` is vanishingly rare in
  legitimate code and essentially never appears a dozen times in one file.
- `wpvm_charindex_function_assembly` — `str_split` of a scrambled string,
  `explode` of a comma-separated offset list, and `[(int)$…]` indexing.

Both graded **critical**, verified against the real sample and against
benign controls — including one deliberately combining `str_split`,
`explode` and `$_POST` — with no false positives.

### You could not remove a domain from the egress allowlist

Found on a live VM, 2026-10-20, when a removed domain was still in the list
afterwards.

```sh
allow:  printf '%s\n' "$_dom" >> "$RUNTIME"       # append — keeps the inode
deny:   grep -v … > tmp && mv -f tmp "$RUNTIME"   # replaces the inode
```

`allowlist-runtime.txt` is bind-mounted into the Squid container as a
**single file**. `mv` creates a new inode, so the container went on reading
the old one. `deny` printed `Removed: <domain>` and `Squid reloaded`, Squid
reloaded from the stale inode, and the domain stayed permitted.

`allow` never hit this because appending preserves the inode — which is
exactly why adding a domain took effect instantly, removing one never did,
and nobody noticed for the entire life of the tool.

A revocation that reports success without performing it is worse than one
that fails loudly. The operator has no reason to check, and an egress route
they believe they closed is open.

`deny` now rewrites in place with `cat >`, preserving the inode, and then
**verifies from inside the container** — the only view that decides policy.
Checking the host file would reproduce the same blind spot.

This is the third place the bind-mounted-single-file inode trap has bitten
this project (`squid.conf`, `geoip.conf`, now the allowlist). The pattern to
remember: `sed -i` and `mv` replace the inode; `cat tmp > file` does not.

### A guidance layer on wasp-menu, for operators who have never seen it

Twenty tools behind seven menus is navigable once you know it and opaque
before that. The menu already printed every command before running it, which
teaches the commands — but not which option to pick, what it will ask, or
what a right answer looks like.

`?N` on any option now opens a card answering four questions in a fixed
order: what it does, when to use it, what it asks you, and a worked example.
`?` on its own explains what a menu is for and where to start in it. `g` at
the main menu gives a first-run walkthrough — know what you have, make
recovery real, close the admin door, prove the perimeter — which runs
nothing and just says which option to pick and why.

The examples are the point. `?12` in Security gives the `scp -O` line to get
a zip onto the VM, the exact path to type, and the fact that "does not
verify" against published checksums is the EXPECTED answer for a commercial
plugin rather than a failure. `?18` gives the `cscli machines add` command
to run on the LAPI host first, and notes the 72-character password cap that
rejects longer ones. `?5` in Backup says to take a backup before restoring
one, because restoring replaces the state you may discover you wanted.

**No TUI toolkit.** The obvious way to do this is whiptail, as the Proxmox
community scripts do, and that means `newt` and ncurses on every hardened VM
to draw boxes. This project spends its surface budget on things that defend
the site, so the cards are the same POSIX sh and ANSI the menu already used.
A test fails if `whiptail`, `dialog` or `newt` ever appears in the menu, so
that decision cannot be reversed by accident.

Two tests guard the layer itself. `check-menu-help-coverage.py` fails if any
option lacks a card — a help system covering most options teaches operators
it is unreliable and they stop opening it. And `_sel` must clear the
selection after showing a card, or a help request falls through as a menu
choice: asking for help on a destructive option would run it. The first
version of that guard grepped for the clearing line anywhere in the file and
passed with one of two branches broken, which is the defect it exists to
prevent; it now counts branches.

Writing the coverage check found eleven options with no card, including two
that a narrower first regex had hidden.

188 fail-closed tests, 71 menu options covered.

---

## Unreleased — release signing, scripted

**`tools/wasp-sign-release.sh`** and **[docs/SIGNING.md](docs/SIGNING.md)**.
Signing was documented as two commands to run by hand; the script produces
exactly what `verify_release()` checks, in the order that matters, and proves
it before publishing.

Key published at `minisign._wasp.ironveil.systems`, read out of `install.sh`
rather than hardcoded in the script, so the two cannot drift.

```
--keygen   once, ever          --dns     the TXT record to publish
(default)  sign a release      --check   prove it the way install.sh will
```

### The ordering trap, enforced rather than documented

`install.sh` is **in** the manifest, and the public key is embedded **in**
`install.sh`. So embedding the key changes `install.sh`, which changes its
hash. Embed, then hash, then sign — any other order yields a release whose
signature is valid and whose `sha256sum -c` fails on `install.sh`, which the
installer reports as *"the signature was valid … which means a shipped file was
modified after signing"*. Indistinguishable from tampering, caused by signing
in the wrong order.

The script also refuses a dirty tree, and runs `test/run-all-checks.sh` first:
a signature says the files are authentic, not that they work, and signing a
build that fails its own checks publishes the failure with a guarantee
attached.

`--check` runs all five of the installer's checks plus two it cannot: manifest
**coverage**, because a valid signature over an incomplete manifest verifies
perfectly and leaves files unsigned; and the DNS cross-check, so an
unpublished rotation is found by you rather than by a client.

### Three defects found while testing it

**A `set -e` bug in the script itself.** The trusted comment was built with
`$([ -d .git ] && printf ... )` — when `.git` is absent the substitution's last
command is the failed test, so under `set -e` the *assignment* exits 1 and the
script dies having printed one line and nothing else. It read as a hung
passphrase prompt; minisign never ran.

`check-seterr-capture.py` could not see it, because it scanned only `payload/`
and `lib/`. **`tools/` is now in its scanned set** (48 scripts, up from 45) —
those run as root on the Proxmox host under `set -euo pipefail`, which is
exactly the condition that makes an unguarded capture fatal.

A rule for the shape itself was written and then **removed**. Flagging "an
assignment whose `$( )` contains `&&` or `||` without a fallback" produced nine
false positives on correct code: `&&` inside awk *program text*, `||` from
`sed 's|^\./||'` delimiters, trailing `|| _x=0` guards the pattern cannot see,
and fallbacks that are not `true`/`:`/`echo`. Shell operators are not
distinguishable from quoted program text by a per-line regex, and a check wrong
nine times in ten gets suppressed or makes the suite permanently red. The shape
is recorded in the file for review instead, with the symptom to recognise.

**A false positive in `check-line-continuations.py`.** Its statement pattern
used `install\b`, and `\b` treats a dot as a word boundary — so it matched the
*filename* `install.sh`, which is the most-referenced path in this repo and
appears legitimately as the argument of a continued command. Now requires the
name to be the command.

---

## Unreleased — fetching a site from someone else's hosting

**[docs/IMPORT-FETCH.md](docs/IMPORT-FETCH.md)** — pulling a WordPress site off
a web designer's host, a client's old provider, or anywhere you did not build,
by object storage, URL or SFTP. It answers open question 4 of
`IMPORT-DESIGN.md` ("where does the operator put the archive?").

The thing worth reading first is which firewall is in the way, because the
common failure is adjusting the wrong one and watching the fetch keep failing:

- the **Squid allowlist** (`EGRESS_PROXY=1`) governs the **containers** —
  WordPress itself. `wp-import.sh` runs on the VM's OS, so Squid never sees a
  fetch and `wasp-egress maintenance enable` does not help.
- **host egress** (`RESTRICT_EGRESS=1`) governs the VM's own connections, and
  is the one that matters. It permits 443, so object storage and URL fetches
  work unchanged; it does **not** permit 22, so SFTP needs
  `wp-hardening.sh egress-allow 22 tcp`.

Also covered: that SFTP gets files and a WordPress site is files *plus* a
database, with what to ask for when the sender cannot run `mysqldump`; scoped
time-limited object-storage tokens so a designer gets a drop box rather than
your bucket credentials; and copy-pasteable instructions to send someone
non-technical, which ask them not to send `wp-config.php` — an emailed
`wp-config.php` is live credentials in a mailbox.

### Two documented paths that could not work

**`wp-import.sh where` recommended SFTP into the VM.** Option 2 told the
operator to point FileZilla, WinSCP or Cyberduck at the VM and drag the file
in. The installer writes `sshd_config` with no `Subsystem sftp`, so every one
of those clients connects, authenticates, and then fails to list the directory.
Its `scp` example was also missing `-O`, which release 10.3 fixed *everywhere
else* — `check-tool-availability.py` scans documents, and this was a heredoc
inside a script.

The README's import section said the same thing, plus "which is group-writable
by your admin user so SFTP works without a permissions fight" — describing a
permissions fix for a protocol the VM does not serve.

Both now say what does work, and why `-O` is required rather than stylistic.

### `check-tool-availability.py` only knew about one tool

It was written for the `rsync` defect and never generalised. `rclone` and
`openssh-client` come from the **same conditional** —
`payload/stages/08-update-tooling.sh` installs all three only for the matching
off-site backup method — so a fetch guide was exactly the document that would
reintroduce the defect, and it did: the first draft used `rclone ls` and `sftp`
with the install note further down the page.

Both are now listed. `scp` deliberately is **not**: in these documents it is
almost always run on the operator's workstation, where the VM's package set is
irrelevant, and flagging it would hit every correct example in the tree — a
check that cries wolf on the common case is one people learn to ignore.

The check also could not connect `apk add openssh-client` to `sftp`, because a
package does not always share its binary's name. The only way to satisfy it was
to write `apk add sftp`, which installs nothing — a check satisfiable only by a
wrong command. A package→binaries map fixes that, with self-test cases for all
four behaviours.

---

## Unreleased — multiple SSH keys

The installer takes as many public keys as you want: paste one, press Enter,
paste the next, blank line to finish. A path loads **every** key in the file,
so `~/.ssh/authorized_keys` is a valid single answer, and `del N` removes one
before you commit.

One key per VM is the wrong shape for how these are administered — a
workstation and a laptop, an operator and a colleague, a long-lived key and its
replacement mid-rotation. The alternatives were sharing one private key between
machines, or editing `authorized_keys` over an SSH session that the edit can
break, which is how a VM becomes console-only.

### Every key is now validated, and that is the bigger change

Supplying any key switches password authentication off for the **whole VM**, so
an unusable `authorized_keys` is not a degraded login — it is a VM with no
network access, reachable only from the Proxmox console.

The prompt has always said "NEVER paste the private half". Nothing enforced it,
which made it advice rather than a control. Refused now: a private key, a
fingerprint paste (`SHA256:…`), a truncated key — the common real failure, from
a wrapped terminal or a selection that missed the end — prose, and unknown key
types. Accepted: `ssh-ed25519`, `ssh-rsa`, `ssh-dss`, the three `ecdsa-sha2-*`
curves, `sk-*` FIDO keys, and an options prefix such as
`restrict,from="10.0.0.0/8"`, which is the way to scope one key to one source.
The same key pasted twice with different comments is de-duplicated on the key
itself.

**The private-key case is refused loudly rather than merely rejected.** It
fails three ways at once: `sshd` ignores the line so there is no login,
password auth is already off so there is no fallback, and the private half is
now on the VM's disk and in the install log. The first two are an outage; the
third means that keypair is compromised and needs regenerating, not re-pasting.

The classifier lives in `lib/00` so the two places that need it cannot
disagree, and it is asserted at three points — the prompt, the `lib/05` write
site, and `install.sh`'s contract preflight for the preset path. Same reasoning
as the TRUST-COUNT assertions: a validator that runs only at the prompt is a
validator a preset path skips.

**If nothing usable survives to the write, the build is refused.** Previously
`authorized_keys` was written as one unchecked blob; it is now written line by
line, so one bad line is dropped instead of poisoning the file, and the count
in the install log is the count actually on disk.

### A second collector that was accepting private keys

The production profile re-asks for a key when none was supplied, and had its
own read-and-assign rather than using the main prompt's path. Its loop exited
as soon as `SSH_KEYS` was merely **non-empty** — so pasting a private key
satisfied the loop, exited it, and switched password authentication off on the
strength of it. A guaranteed console-only VM holding a compromised private key,
reached by following the prompt.

Two paths collecting the same security-critical value with different rigour is
what produces that. There is one now, and a test asserts the old assignment has
not returned.

### Presets

`WASP_SSH_KEY_FILE` (a path; every key in the file) and `WASP_SSH_KEYS`
(inline, newline-separated). `install.sh` refuses a missing or unreadable file
before the build starts — silently loading nothing would mean falling back to a
password or stopping to ask, neither of which is what a runbook claiming to
preset keys says happens.

### Also

- 14 further fail-closed cases, each driven through the real classifier, and
  each confirmed to fail the suite when its guard is removed.
- A note in `test/test-fail-closed.sh` recording why the SSH "guard exists"
  assertions sit at the end of the file: `_guard` is defined there, and calling
  it earlier fails with `command not found` while the suite still reports a
  pass for everything around it. Found by doing exactly that.

---

## Unreleased — stack groundwork

Scoping work for selecting WASP, NPMplus and OPNsense at one prompt and getting
three VMs already tuned to each other. The design is in
**[docs/STACK-DESIGN.md](docs/STACK-DESIGN.md)**; what ships here is the one
piece nothing else can be built without.

### `tools/wasp-topology.sh`

Reads a Proxmox host and proposes a stack that collides with nothing on it.
Runs on the host, reads only, changes nothing.

Every value it picks is one that fails silently when wrong, which is the whole
argument for a command rather than a checklist: a VLAN tag reused by an
existing guest puts two trust boundaries on one segment and both keep working;
a colliding subnet makes a remote site invisible over an overlay because the
directly-connected route wins; a tag on a bridge that is **not** VLAN-aware is
accepted by Proxmox and delivered untagged, so the guest comes up on the wrong
segment with no error anywhere.

The addressing conventions are taken from `OPNSENSE.md` rather than invented,
so a plan and a generated firewall config cannot disagree about what a tag
means. On a clean host it reproduces the canonical layout — proxy
`10.20.10.10`, tenant `10.20.101.10`, tags 10 and 101 — which is the layout
Site B arrived at by hand. That agreement is the point.

`--plan --vars` emits the assignments alone, with **stdout as data and stderr
as narration**, so `eval "$(wasp-topology.sh --plan --vars)"` works. The first
version printed the map to stdout alongside the vars and the eval failed with
`command not found` on a line of box-drawing characters — a message naming
neither the tool nor the cause. A machine-readable mode that is not
machine-readable is the same shape as every other defect in this project.

`--collect` writes a bundle and `--from` reads one, so a topology can be
reviewed without granting hypervisor access, and so the tool is testable
without a Proxmox host. Every fact is read through one source function, because
a second collection path written for testing is a path that stops matching the
real one and then tests the wrong thing.

It refuses to overclaim: it reads Proxmox configuration and does **not** scan,
so an appliance on a VLAN with no Proxmox guest is invisible to it. That limit
prints with every plan, alongside the commands that check it.

### `test/test-topology.sh` — 30 cases, two fixtures

A segmented host modelled on a real deployment and a flat single-bridge
homelab. Three cases are regressions for defects found while writing the tool:
`pct list` and `qm list` do not share a column layout, so a fixed field index
named every container "running"; loopback appeared in "subnets in use", which
is noise in the one list an operator scans for a real collision; and the
`--vars` stdout bug above. Each was confirmed to fail the suite when
reintroduced.

### The test runner was not running its own negative tests

`test/run-all-checks.sh` invoked `test-fail-closed.sh` from **inside** the
`command -v php` block. It is a bash script with no PHP dependency, so on any
host without php the 57 negative tests silently did not run while the suite
still printed `ALL CHECKS PASSED`.

That is the exact failure this suite exists to catch, in the file that does the
catching: a control present, correct, and not running. Both shell harnesses now
run unconditionally in their own section, and a missing harness file is itself
a failure rather than a skip. The php block now says explicitly what did not
run when php is absent, instead of passing quietly.

### Findings from scoping, recorded rather than acted on

- **`ironveilsystems1/npmplus` is the same architecture as WASP** —
  `install.sh` + `lib/00`…`07` + `payload/` + `test/`, 79 files. This is a
  composition problem, not a rewrite.
- **Its CrowdSec `lapi` mode cannot serve a remote agent.** The mode exists, is
  selectable, and prints that WASP VMs should register against it — while
  `lib/03-dynamic-configs.sh` publishes the LAPI as `127.0.0.1:8080:8080`. Same
  shape as the defect 10.4 closed, in the companion repo, and it is what gates
  the whole CrowdSec topology. Its own TODO named B2 as the blocker; **B2 is
  now confirmed**, so that block is lifted.
- **OPNsense needs config generation, not install automation.** It has no
  cloud-init and its installer is interactive; `OPNSENSE.md` already specifies
  `config.xml` precisely enough to generate from, including the Filter model
  version trap and the comma-vs-space trap in `<members>`.
- **`tools/` is outside the signed manifest.** Noted in the design doc for a
  decision rather than widened quietly as part of adding a tool.

---

## 10.4 — Released 2026-10-16

**A control that was present, correct, and inert — and a production gate that
insisted on it.**

This release came out of reading a deployed topology rather than reading this
code. Ten WordPress sites on their own VLANs behind one reverse proxy, which is
the arrangement this project was built for and had never been checked against.

### The defect

A reverse proxy terminates the client connection, so every packet reaching a
WASP VM comes from the proxy. `mod_remoteip` recovers the real client address
for the access log, so CrowdSec detects correctly and bans the correct address —
at this VM's nftables, where no packet from that address ever arrives.

`cscli decisions list` shows the ban. `nft list set` shows the address. The
console shows a remediation component. The attacker is unaffected.

Every signal agreed enforcement was working. None of them was looking at
whether traffic from a banned address could reach the firewall holding the ban.

### The part that was worse

Production **required** that bouncer. The gate added earlier in this series
refused to certify a VM whose local bouncer was not running and registered — on
the correct reasoning that detection without enforcement is a different
security posture than production promises.

Behind a proxy, that made the strictest profile insist on the one configuration
that provably cannot work, and treat its presence as proof of enforcement. A
fail-closed gate on an inert control is not fail-closed; it is a gate that
cannot fail.

This is the fourth time in this project that a control turned out to be present
and correct and doing nothing, and the first time the fail-closed check was
itself the thing pointing the wrong way.

### What changed

**Enforcement is chosen, not assumed.** Give the installer a reverse proxy
address and it asks where bans are enforced, with no default, because there is
no safe one:

- `upstream` — the agent reports to a central LAPI; enforcement is that LAPI's
  bouncer, at the proxy or the edge firewall. **No local bouncer is installed**,
  and that absence is deliberate: one here would fill nftables with client
  addresses that never send this VM a packet, which the next person to read
  that set would reasonably take as evidence of blocking.
- `detect-only` — declared, recorded, and a production blocker. Honest beats a
  bouncer that appears to work.
- `local` — unchanged for direct-access installs, and a production blocker when
  a proxy is configured.

**The production gate now asks a different question.** Not "is the local
bouncer running" but "does enforcement exist on this traffic path": a local
bouncer when clients arrive directly, an authenticated upstream LAPI when they
arrive through a proxy. It also uses `block_production` rather than `err`, so it
no longer aborts mid-stage and strands the operator without stage 10's
diagnostic tooling — which this file already recorded as a lesson, from this
same stage.

**`wp-hardening.sh cs-lapi <url> <login> <password>`** moves an existing VM to a
central LAPI: re-creates the agent, confirms it authenticated, stops the local
bouncer, removes its nftables table, records the topology. It refuses a
loopback LAPI URL, and resolves the CrowdSec image from the running container
rather than falling back to a floating tag — a credential fix should not
silently discard digest pinning.

**`cs-doctor` reads the topology first.** In `upstream` mode it tests that a
decision reaches the LAPI and then says plainly what it cannot see. Steps 4 and
6 invert — a *running* local bouncer is reported as the fault in that mode. And
a new step 8 asks the question none of the others could: it counts access-log
addresses other than the proxy's, and reports a fault when a VM set to enforce
locally has never seen a request from anywhere but the proxy. Steps 1–7 can all
pass on a VM where nothing is ever blocked.

A VM built before this release has no recorded topology. `cs-doctor` says so,
infers from the configured proxy, and warns that the live test proves the
plumbing rather than the protection.

### TRUST-COUNT

`RemoteIPTrustedProxy` must name exactly one literal address. `mod_remoteip`
walks `X-Forwarded-For` from the right, popping entries while they match a
trusted proxy, so a range lets any host inside it prepend whatever client
address it likes and have Apache believe it.

That forged address is the one CrowdSec bans, the one `Require ip` checks for
wp-admin, the one the login guard counts attempts against, and the one the
contact-form rate limit keys on. One compromised neighbour on the same segment
becomes an authentication bypass, a way to get any third party banned on
demand, and a way to never be rate-limited.

The interactive prompt already rejected a CIDR. That was one input, and the
constraint is now asserted where it is relied upon: `install.sh` refuses a
range, a list or a hostname before anything is built, `lib/03` and `lib/06`
each assert it at their own write site — a guard on one of two write paths is
not a guard — and `check-trusted-proxy.py` holds it in the source tree, which
is the one failure the runtime assertions cannot catch, since they would
faithfully assert whatever weaker rule replaced them. `RemoteIPInternalProxy`,
which the upstream WordPress image ships pre-populated with every RFC1918
range, can no longer re-enter the tree.

A hostname is refused too: Apache resolves the directive once at startup, so a
name that later resolves elsewhere leaves Apache trusting an address nothing
told it about.

### Split-horizon loopback

WordPress calls its own public hostname for WP-Cron, Site Health and parts of
the REST API. With split-horizon DNS that name resolves to the proxy, so the
call leaves the VM and needs a permitted path back on 80 and 443 — which, where
each site has its own VLAN, does not exist by default. The call is dropped and
the symptom is "scheduled posts stopped working", naming neither DNS nor the
firewall.

The installer now offers a hosts entry mapping the site's name to `127.0.0.1`,
with the cost stated rather than discovered: loopback then stops exercising the
real path, so a broken proxy host or certificate no longer surfaces in Site
Health. The alternative — a firewall rule on the segment — is documented
alongside it, including that it needs an explicit sequence number to sort above
an east-west block.

### The LAPI questions, asked properly

Three things present identically from a WASP VM and have unrelated causes: an
agent that cannot reach the LAPI, an agent whose login was never registered,
and an agent pointed at a LAPI with no bouncer behind it. All three give a clean
start, a healthy service, and nothing blocked anywhere. So the installer now
asks about each rather than collecting three values and hoping.

- **It explains the agent/LAPI/bouncer split before asking for an address**,
  because "which of the three is missing" is the question an operator needs to
  be able to form, and nothing in a CrowdSec install volunteers it.
- **It tests the address from the Proxmox host.** A LAPI still on its default
  `127.0.0.1:8080` binding serves no remote agent however correct the
  credentials are — and the symptom points at credentials, so the hour goes
  into password resets. A refused connection now names the likely cause up
  front. The caveat is stated in both directions: this host is not where the VM
  will be, so a refusal is evidence rather than proof, and a success does not
  mean the VM's own segment is permitted.
- **Deferring is a first-class answer.** "The LAPI does not exist yet" is a
  normal state, not an error, and it is the state most tenants are in. The agent
  installs unconfigured, a production blocker is recorded, and one command
  finishes it later.
- **The machine login defaults to the hostname**, with the reason for one
  credential per tenant stated: a shared login makes `cscli machines list`
  useless for finding which site raised an alert, and revoking one site's access
  takes every site down with it.
- **It names what this VM will never be able to tell you** — whether a bouncer
  exists on that LAPI, and whether a decision becomes a dropped packet — with
  the commands that answer both, on the host that can.

### Never-ban lists, and the blast radius that changes

The whitelist prompt was written for a VM that enforces locally, where a false
positive locks you out of one VM. Under upstream enforcement a decision made on
a tenant is sent to the central LAPI and applied by the bouncer there to **every
site behind that proxy**, so the same mistake is a fleet-wide outage that cannot
be fixed remotely, because the path you would fix it through is also blocked.

The prompt now says that, in the mode where it is true, and the whitelist is
written in every mode — locally it stops this VM's firewall dropping you,
upstream it stops the decision being *proposed*, which is the only place it can
be stopped.

- **The proxy's own address leads the suggested set**, with the specific route
  to needing it: if `X-Forwarded-For` substitution breaks, this VM sees every
  request as coming from the proxy, and one brute-force attempt bans it. If the
  operator removes it, the installer asks once more and takes no for an answer.
- **`100.64.0.0/10` is offered separately.** Overlay addresses (NetBird,
  Tailscale, ZeroTier) are CGNAT, not RFC1918, so CrowdSec's stock whitelist
  never covers them — and remote administration is exactly where a lockout is
  expensive. Offered rather than defaulted: a `/10` is a large trust grant and
  should not be accepted by pressing Enter past a long line.
- **Why postoverflow rather than parser stage is now stated** — the bucket still
  fills and the alert still fires, so a whitelisted machine of your own that
  starts tripping scenarios is still visible. At the parser stage the events are
  discarded before any scenario sees them and the address goes dark.
- **It says what the whitelist does not cover.** The engines on the proxy and
  the firewall read their own logs and never consult this file, so either can
  ban you while this VM proposed nothing. The installer prints a ready
  postoverflow block filled in with the operator's own answers, for pasting on
  the enforcing hosts, and says to do it before enabling the bouncer there.
- `wp-hardening.sh crowdsec-whitelist add|remove` is named at the prompt, so
  the answer is visibly not permanent.

### Presets, for a fleet

`WASP_PROXY_IP`, `WASP_CS_ENFORCEMENT`, `WASP_CS_LAPI_URL`,
`WASP_CS_LAPI_LOGIN`, `WASP_CS_LAPI_PASSWORD`, `WASP_CROWDSEC_WHITELIST` and
`WASP_LOOPBACK_HOSTS` can be set in the environment, so ten tenants behind one
proxy is a loop rather than ten identical interactive sessions answered slightly
differently. The machine login is the one to vary per tenant; the whitelist is
usually identical across a proxy's whole fleet, which is why it should not
depend on remembering it ten times.

A new contract preflight in `install.sh` validates all of it **before** an
image is downloaded or a disk created. A preset typo caught in `lib/06` costs
fifteen minutes and a half-built VM; the same typo costs two seconds here. It
refuses an `upstream` declaration missing any credential rather than letting it
degrade to detect-only with a message nobody is present to read, and it echoes
the contract it was given, so an unattended run records what it was told and
not only what it did.

The whitelist is validated there for a different reason than the rest. A
malformed entry fails **nowhere** at runtime: CrowdSec loads the file, ignores
what it cannot parse, and the address the operator believes is protected is not
— discovered during a lockout, or never. The interactive prompt already
validated each entry; a preset would have skipped that. It also warns, without
refusing, when the proxy's address is absent, since an unattended run cannot be
asked at a prompt.

`WASP_`-prefixed rather than bare: a common name in the environment of a root
shell on a Proxmox host is too easy to inherit by accident, and inheriting this
one silently widens what Apache trusts.

### Also

- `check-trusted-proxy.py` — new, with its own self-test and two verified
  failure modes (a widened literal, and a removed guard).
- `check-doas-prefix.py` gained a narrow exemption for commands that name
  another host. The CrowdSec registration steps run on the LAPI host, which may
  be OPNsense with no `doas`, or a container needing `podman exec` — and the
  cheap way past the check would have been to add a `doas` that is confidently
  wrong. The line must say where it runs, which makes the escape visible.
- The loopback question is asked where `WP_DOMAIN` exists rather than beside the
  other proxy questions. Written in the topically obvious place first, where its
  own `-n "$WP_DOMAIN"` guard would have been false every time and the question
  would never have appeared while reading as though it did — the same class of
  defect as the empty `_SMTP_PORTS` expansion that produced a VM with no
  firewall at all.
- Stage 09 builds the CrowdSec container through a function taking the
  mode-specific flags, rather than `set --` before the run: the stage is
  *sourced*, so `set --` would rewrite the dispatcher's positional parameters
  for everything sourced after it. Harmless today, depending on a line in
  another file.
- `/etc/wp-install/crowdsec-topology` records the declared topology, so later
  tooling judges this VM against what it was built to do rather than
  re-deriving intent from whether a bouncer happens to be installed.

### Upgrading

No migration. Existing VMs are unaffected until re-provisioned.

- **A VM behind a proxy is almost certainly in `local-inferred` state.** Run
  `doas wp-hardening.sh cs-doctor` and read step 8. If every logged request
  came from the proxy, that VM has never blocked anything.
- Move it with `doas wp-hardening.sh cs-lapi <url> <login> <password>`, after
  registering the machine on the LAPI host.
- **A LAPI bound to `127.0.0.1:8080` serves no remote agent.** Publishing it is
  a change on that host. Until it is published, every WASP tenant runs an
  isolated engine and its bans remain no-ops.
- Whitelist your own management addresses on the enforcing engine *before*
  turning enforcement on. A false positive against your own source address
  locks you out of a remote site, and a postoverflow whitelist — not a parser
  one — still raises the alert. A whitelist on a WASP tenant governs only what
  that tenant proposes; the engines on the proxy and the firewall read their own
  logs and never consult it.
- Include `100.64.0.0/10` if you administer over an overlay. It is CGNAT, not
  RFC1918, so CrowdSec's stock whitelist does not cover it.

---

## 10.3 — Released 2026-09-05

One version number from here. `WASP_RELEASE` and `WASP_VERSION` are the same
value, and both exist only because the codebase references each.

There were two: a semantic release plus a date build stamp, on the argument —
which I made, in this file — that a single number cannot say WHICH 10.2 a VM is
running. That was reasonable and it lost to reality. **The build stamp read
`2026.08.x` through most of September**, because nothing verified it and nobody
reads a build stamp closely enough to catch it. Every changelog entry above
carries a date that is weeks wrong.

An identifier that is silently incorrect is worse than one carrying less
information: it looks precise, it gets quoted in tickets, and the error
propagates. The historical entries are left as written — rewriting them would
falsify the record — but the shape stops here. If a build stamp is wanted
again, it should be generated rather than typed.

Worth noting who caught it. Not a check, not a review — the operator, reading a
version number and observing that August had ended. That is the same way most
real defects in this project surfaced, and it is a reasonable argument for the
next check being one that compares a written date against the system clock.

**In this release**, beyond 10.2:

- `06-wasp-username-privacy.php` — the REST users endpoint, `?author=N` and
  login error messages, all of which hand an attacker a username. That matters
  more here than the usual advice suggests, because the login guard locks
  accounts by username: knowing one lets an attacker lock an administrator out
  indefinitely without approaching the password.
- A long-window counter in the login guard for slow-drip attacks. Every
  existing limit uses a 20-minute rolling window; an attacker who waits 21
  minutes is never counted at all.
- Two CrowdSec parsing defects — one caught before shipping, one that had been
  in the tree since the guard was written, both event names containing a hyphen
  that `%{WORD}` cannot match.

Operator-facing advice in `wasp-triage.sh` now cites release numbers rather
than build stamps, so it stays correct.

---

## 10.2 / 2026.08.14q — Enumeration, and the attack the rate limit cannot see

Two additions, and the first matters more here than the usual advice suggests.

**`06-wasp-username-privacy.php`.** WordPress leaks usernames three ways — the
REST users endpoint, `?author=N` redirects, and login errors that distinguish
"unknown username" from "incorrect password". Most guides rate that low: a
username still leaves the password.

On this platform it is worse, because **the login guard locks accounts by
username**. An attacker who learns an administrator's login name can lock that
administrator out repeatedly, five wrong passwords every twenty minutes,
escalating to twenty-four hours, without going near the password. That turns a
protective control into a denial-of-service against the client, and from
outside it looks like a broken site.

All three closed. The REST endpoint is restricted rather than removed, since
the block editor needs it and breaking wp-admin to hide a username is a poor
trade. Password-reset errors collapsed the same way.

**A long-window counter for slow-drip attacks.** Every existing limit counts
within a 20-minute rolling window that resets after 20 minutes of quiet, so an
attacker who stays under it is never counted at all:

    4 attempts, wait 21 minutes, 4 more    ->  288 guesses/day, no lockout ever
    1 per IP per hour across 1000 hosts    ->  24,000 guesses/day, nothing near
                                               any threshold

CrowdSec does not close it either — 6 failures in 10 minutes is a tighter
window still. Short windows are correct for stopping a burst and blind to
patience.

The new counter is 20 failures per username in 24 hours, deliberately generous:
someone who forgot their password tries three or four times and uses the reset
link. It does **not** reset on success — an attacker who finally guesses right
should not erase the thousand attempts before it.

**A parsing bug caught before it shipped, and one that already had.** The new
event was first named `drip-lockout`, and the CrowdSec grok pattern is
`%{WORD:wpvm_event}`, which does not match a hyphen — the line would have
failed to parse and been silently dropped, which is the exact class of defect
that made CrowdSec see nothing for weeks. Renamed to `lockout` with the reason
in the free-form detail.

Checking that turned up `spray-lockout`, which has the same problem and has
been in the tree since the guard was written. Every per-IP lockout it logged
was unparseable. Renamed too, with `scope=address` preserved in the detail.

That is the second time a working control was emitting events nothing could
read. Worth a check of its own — event names must match the parser that
consumes them — and that is now on the list.

---

## 10.2 / 2026.08.14p — What the contact docs left out

Asked what code goes on the send button. The answer is none — `type="submit"`
is the whole requirement — and the documentation did not say so. Form plugins
condition people to expect a shortcode or an onclick somewhere, so "nothing
goes here" needs stating rather than assuming.

Two larger omissions behind that question:

**When NOT to use it.** Divi's own Contact Form module, and the Elementor and
Beaver Builder equivalents, already handle submission through `wp_mail()` — so
they already use the VM's relay. Wiring this up alongside one gives two
handlers for one form. The README now says so plainly, and says what this IS
for: hand-written HTML, a design pasted into a Code module, a static build
brought into WordPress. Exactly the case where a page builder gives no
submission handling and the usual answer is to install a plugin.

**What the visitor sees.** The handler redirects to `/?sent=1` and the page
looks unchanged, which reads as nothing having happened. The mail sends either
way, but a form with no feedback gets submitted three times. All four status
values are now documented in a table, with a five-line snippet for a
confirmation message and the `wasp_contact_redirect` filter for a dedicated
thank-you page.

Every filter and status value named in the documentation was then verified
against the implementation — three filters, four statuses, all present. That
check took ten seconds and is the difference between documentation and a
promise, which this release has already had to correct three times.

---

## 10.2 / 2026.08.14o — Released

Tagged for GitHub. `docs/RELEASE-10.2.md` carries the notes.

An operator-experience release, and worth naming as such: almost nothing here
is a platform defect. The contact handler is new capability, and the rest is
tooling and documentation that told an operator something untrue —

- every `scp` example was unrunnable against the VM it documented
- `rsync` was recommended as "already installed" and is conditional
- `install-file` reported "No such file" for a file present under different case
- `digest-check` was reasonably read as detecting new releases, and cannot
- the missing theme update UI read as an egress fault rather than a control
- `set-destination` described a format instead of showing the answer

Each was found by someone following the instructions, and each cost real time
on a live deployment. That is a different failure class from a bug in a control,
and arguably a more expensive one: a broken control is caught by a check, while
a wrong instruction is caught by a person, mid-task, usually when something else
has already gone wrong.

Three checks now guard that class specifically — `check-tool-availability.py`
for tools the VM may not have, `check-doas-prefix.py` for commands that fail on
paste, and `check-menu-entries.py` for menu items pointing at nothing. All three
exist because the documentation was wrong before the code was.

Verified at 25 static checks, 27 fail-closed negative tests, and a commission
check passing 10 of 10 on hardware.

---

## 10.1 / 2026.08.14n — A contact handler, so a contact-form plugin is not needed

Every WordPress site needs a contact form, and the usual answer is a plugin:
tens of thousands of lines, an admin UI, a database table of submissions, and a
supply-chain dependency, to accomplish "take three fields and email them".
Those plugins are also over-represented in WordPress vulnerability disclosures,
because they accept unauthenticated input by definition and sit on millions of
sites.

`payload/mu-plugins/05-wasp-contact.php` is that job in ninety lines, using
`wp_mail()` and therefore whatever relay the VM already has. No admin screen,
no stored submissions, and being an mu-plugin it cannot be deactivated from
wp-admin.

**The rule that makes it safe is worth stating on its own: the recipient is
decided server-side and never read from the request.** A handler that emails
whatever address the form supplies is an open relay — anyone can POST to it and
have the server send mail to anybody, carrying the domain's reputation. That is
how a contact form becomes a spam cannon and a domain lands on a blocklist. The
recipient comes from `admin_email`, a `wp-config.php` constant, or a PHP
filter; nothing in `$_POST` can redirect it. Verified by grepping every
assignment to that variable.

**It works with a form it has never seen.** Field names default to
name/email/message and are filterable; anything else the form posts appears in
the email automatically, so adding `company` or `budget` to the markup needs no
code change.

Two limits are documented rather than left to be discovered:

- **No CSRF nonce**, because a nonce must be generated in PHP at render time
  and these forms usually live in page-builder HTML modules that do not execute
  PHP. The realistic threat is spam, not forgery — an attacker gains nothing by
  making you email yourself — so a honeypot and a five-minute per-address rate
  limit are the proportionate controls. A nonce IS verified when present, so a
  PHP-rendered form gets full protection by adding one.
- **The rate limit keys on `REMOTE_ADDR`**, which behind a reverse proxy is
  only the real client when mod_remoteip is working. If it is not, every
  visitor shares one bucket and one submission blocks everyone for five
  minutes. Written into the code beside the limit and into the README, because
  that failure is otherwise very hard to attribute.

Prompted by a live site where the pasted design's form posted to `/contact` — a
path that does not exist — and WordPress served its 404 page. The design was
right that the site should own its form handler; it just assumed one existed.

---

## 10.1 / 2026.08.14m — rsync is not installed, and the docs said it was

    sh: rsync: not found
    rsync: connection unexpectedly closed (0 bytes received so far) [sender]

Two releases ago the file-transfer documentation was corrected to lead with
`rsync`, described as "already installed on the VM". It is installed only when
`OFFSITE_METHOD=rsync`. An s3 or rclone install — which is most of them — does
not have it.

The failure is remote-side, so it reads as a transport problem rather than a
missing package, and the second line of the error actively points away from the
first.

**Third consecutive defect in the same paragraph.** First the missing SFTP
subsystem made every documented `scp` command unrunnable. Then `install-file`
reported "No such file" for a file present under different case. Now a
recommended tool that is not there. Each fix was correct and each introduced or
exposed the next, which is worth recording plainly: this paragraph has cost an
operator more time than any single bug in the codebase.

**`scp -O` is now primary** everywhere, because it works on every install with
nothing to add. `rsync` is documented as an option with the reason it is absent
and the one-line install, and the reason it is not installed by default: every
binary reachable over SSH is surface on a VM built to minimise that, and
`scp -O` covers the same ground.

**New check: `check-tool-availability.py`.** Commands at the start of a line in
a fenced block are checked against tools the installer does not unconditionally
install. Naming one as a primary instruction fails the build; naming it in a
block that also shows `apk add` is fine, which is how an option is expressed
rather than an assumption. Verified by restoring the rsync instruction — it
fails, naming the file and the line.

A documented command that cannot run is the same class as a printed command
with no space in it. Both fail at the moment someone is following instructions
because something has already gone wrong, and this project now has a check for
each.

---

## 10.1 / 2026.08.14l — First fully green commission check on hardware

    PASS 10   FAIL 0   SKIP 0

Every control passing on a live VM at one time: health, full validation, the
self-test suite, the egress boundary, tooling integrity, update currency, mail
delivery, wp-cli, file integrity, and CrowdSec actually blocking.

Worth stating what that is and is not. It is ten independent controls verified
on one machine in one pass — the first time in this series that has happened
without something being silently absent. It is not a claim that the platform
cannot fail; the same run reports what is still owed before the VM should be
called proven.

**That footer is the part worth keeping.** The commission check names the
off-site restore drill and MFA lockout recovery as outstanding, per VM, even
though both are demonstrated on the platform. Recovery was measured at 33
seconds — but on a different machine, with a different key, token and
destination. A green board that stopped asking would be a worse instrument than
one that keeps asking, and the distinction between "the mechanism works" and
"it works here" is the whole reason the drill exists as a recurring step.

Released as **10.1** for tagging. `docs/RELEASE-10.1.md` carries the notes: the
upstream currency check, the corrected file-transfer documentation, the
`DISALLOW_FILE_MODS` update-UI explanation, guided destination and credential
changes, the move to the IronVeil Systems organisation, and the two new checks
that keep stale branding and client material out of the tree.

Two upgrade notes, both about expectations rather than migration: `update.sh
upstream` will surface releases nobody was tracking — CrowdSec v1.8.1 against a
v1.7.8 pin, for one — and any `scp` command in an operator's own runbook needs
`-O` or should become `rsync`.

---

## 10.0 / 2026.08.14k — digest-check could never see a new release

Reported from the field: CrowdSec published a newer version and `update.sh
check` reported everything current.

Nothing was broken. `digest-check` inspects the **pinned tag** and compares its
digest — it answers *"has v1.7.8 been re-published underneath me?"*, which is
the right question for integrity and detects a supply-chain swap. It cannot
answer *"does v1.7.9 exist?"*, and never could.

An operator reading a clean report reasonably assumes both questions were
asked. That assumption is how a deliberate pin quietly becomes a stale pin, and
this platform's own weekly checklist had been asking only the first.

**New: `update.sh upstream`.** It enumerates tags from each registry and
reports anything newer than the pin, for WordPress, MariaDB and CrowdSec. It
changes nothing — digest pinning remains the mechanism, and moving version is
still deliberate.

Three details that make it usable rather than noisy:

- **The tag pattern is derived from the pin's own shape.** WordPress's
  `7.1-php8.4-apache` is compared against other `php8.4-apache` builds rather
  than every tag in the repository, so a `-fpm-alpine` variant is not reported
  as "newer".
- **Pre-release tags are excluded.** `v1.8.0-rc1` is not an upgrade to offer a
  client site.
- **`sort -V`**, so `v1.10.0` sorts above `v1.9.0` rather than below it.

`update.sh check` now states the limit of what it checked and names the command
that asks the other question, because leaving that to documentation is what
produced the gap. The weekly checklist carries both lines, each labelled with
what it detects.

And the output repeats the lesson this project has already paid for: **verify
the tag exists before pinning it.** A version number is not a tag. An earlier
release here shipped `6.9.6-php8.4-apache`, which had never been published, and
every install died fifteen minutes in on "manifest unknown".

---

## 10.0 / 2026.08.14j — Showing the answer instead of describing the format

`set-destination` said:

    Format: remote:bucket/prefix   (the part before ':' is the rclone
    remote name and normally stays as it is)

Accurate, and it requires the reader to map an abstract shape onto their own
string — at the exact moment they are changing something they cannot easily
verify, on a subsystem that has already been troublesome. An operator with
`wasp-s3:test/wasp/ctrl` who wants the bucket to be `testpress` still has to
work out which part is which and reassemble it correctly.

It now decomposes their actual value and prints the string to type:

    Current destination:  wasp-s3:test/wasp/ctrl

      which is made up of:
        remote    wasp-s3       the rclone remote — normally leave this alone
        bucket    test          your bucket at the storage provider
        prefix    wasp/ctrl     a folder path inside the bucket

      To change only the bucket to (say) 'testpress', enter:
          wasp-s3:testpress/wasp/ctrl

It also names the two failures that are indistinguishable from a typo, before
the prompt rather than after: the bucket must already exist, and the token must
be scoped to the NEW bucket — a token scoped to the old one returns 403 rather
than 404, because the provider will not confirm a bucket exists to a caller
that cannot see it. That specific confusion has already cost this project two
sessions.

**`set-credentials` names the provider's own labels** — "Access Key ID, 32 hex
characters" and "Secret Access Key, 64 hex characters" — because an operator
copying from a dashboard is matching words, not concepts. It repeats that the
value alone is wanted, which is the pasted-label defect that took two sessions
to find and is already refused by the input guard.

**The README carries the same worked example**, plus the one thing with no
command and never will have: the age recipient. Rotating it orphans every
backup already at the destination, so `wp-rotate-secrets.sh` refuses and there
is no `set-recipient`.

---

## 10.0 / 2026.08.14i — The documented scp command could not work

From an install log, three attempts to move a theme onto the VM:

    scp divi.zip irontask@10.10.30.10:/var/lib/wasp-import/incoming/
    scp: stat local "divi.zip": No such file or directory

    scp Divi.zip irontask@10.10.30.10:/var/lib/wasp-import/incoming/
    subsystem request failed on channel 0
    scp: Connection closed

    scp -O /run/media/.../Divi.zip irontask@10.10.30.10:...
    Divi.zip  100%  17MB  90.8MB/s

The second failure is the documentation's fault. OpenSSH 9 and later use the
SFTP protocol for `scp` by default, and this VM's `sshd_config` is written from
scratch by the installer with no `Subsystem sftp` line — so there is nothing for
the client to talk to. Every `scp` example in the docs was unrunnable against
the platform they document, and had been since the sshd config was written.

`subsystem request failed on channel 0` reads like a network fault, a key
problem or a permissions issue. It is none of them, and an operator who has
spent a fortnight on egress has every reason to suspect the wrong thing first.

**Corrected everywhere**, with `rsync` given as the primary — it is already
installed on the VM, needs no subsystem, shows progress and resumes a partial
transfer, and 17 MB over a flaky link is where that matters. `scp -O` is given
as the alternative with the reason attached, and a new **Getting files onto the
VM** section explains the cause once rather than repeating it at each example.

Not enabling the SFTP subsystem is recorded as a deliberate choice rather than
an oversight: it puts another binary within reach over SSH on a VM built to
minimise that, and both alternatives work without it.

**The first failure was case**, and the tooling made it worse. `install-file`
reported `No such file` for `divi.zip` when `Divi.zip` was sitting in that
directory — accurate, unhelpful, and identical to what a failed transfer looks
like. It now does a case-insensitive match and says *"Did you mean:
.../Divi.zip — filenames are case-sensitive"*, lists the directory contents when
there is no near match, and when the directory is empty says so and names the
scp flag, since that is the likeliest reason nothing arrived.

Three round trips, all avoidable, all caused by documentation and error
messages rather than by the platform.

---

## 10.0 / 2026.08.14h — The missing update section was a control, not a fault

Reported from a live VM: Divi 4.27.4 installed, 4.27.8 available, vendor licence
entered and accepted, Squid allowing `.elegantthemes.com`, information fetching
correctly — and no update section anywhere in wp-admin.

Nothing was broken. `DISALLOW_FILE_MODS` removes the **update** UI as well as
the install UI. WordPress offers no update notification, no update link and no
section, regardless of licence state or connectivity.

The documentation covered installing a commercial theme under that restriction
in detail and never mentioned updating one, so the only reasonable conclusion
available to the operator was that egress was at fault — which is precisely the
subsystem that had been troublesome for a fortnight. A correct control that
looks like a familiar bug is an expensive kind of correct.

**Documented properly.** The preferred path is `install-file` with the newer
zip, which replaces the theme in place — wp-cli reports "Removing the old
version of the theme" and settings survive, since Divi stores those in the
database. No hardening change at any point. The alternative, toggling
`file-mods` off and back, is named as the weaker option: the risk is not the
update, it is forgetting to re-enable.

**And the tooling now says it**, rather than leaving it in a document nobody
reads mid-task:

- `install-file` explains, on success, that the same command performs updates
  and that no update UI will appear.
- `wp-hardening.sh status` reports the consequence next to the flag —
  `BLOCKED (no install OR update UI in wp-admin — use wp-plugins.sh
  install-file)` — because "BLOCKED" alone tells an operator nothing about why
  a page looks broken.

Also stated, because it is a deliberate limit rather than an oversight: neither
path enables vendor auto-updates. A third party pushing code into a client site
without review is the supply-chain risk this platform exists to narrow. Updates
here happen when the operator decides.

---

## 10.0 / 2026.08.14g — Client material removed from the platform repository

`docs/CALL-NOTES-ELITEPRO.md` and `docs/CLIENT-BROCHURE.md` are gone.

Both were written during working sessions and both were useful. Neither belongs
in a repository that is cloned, forked, published, and shipped to other clients.

The call notes are the reason this matters rather than being tidy-up. They
contained a named individual, their employer, their direct phone number, their
current hosting provider, and an assessment of unpatched vulnerabilities on
their live website. That travelled inside several release tarballs. Anyone
receiving one had it, and if the repository had been public at the time, so did
everyone else.

That is a privacy problem and a professional one, and no check here would have
caught it — every existing check reads code or verifies documentation links.
None asked whether a document should exist at all.

**New check: `check-no-client-material.py`.** Filenames indicating sales,
prospect or client-specific material fail the build, along with a narrow set of
content markers for the same. Deliberately filename-led: scanning content for
personal data is a much larger problem, and a check that attempts it badly is
worse than one with a clear scope.

It produced a false positive on its first run — `check-embedded-quotes.py`
matched on "quote", where the word means shell quoting. Narrowed to
"sales-quote", with the reason recorded next to the marker list. A check that
fires on a correct file trains people to ignore it, which is the failure mode
that makes a check worse than useless.

The brochure is still worth having; it simply belongs wherever the business
keeps client documents. It was delivered as a standalone .docx and .pdf and
does not need to live in the platform tree to be used.

---

## 10.0 / 2026.08.14f — Signed releases are proven, and the record said otherwise

Minisign signing has been in production use throughout August. The validation
record listed a signed-release install as *not yet demonstrated*, and TODO still
described the mechanism as "awaiting a key". Both were wrong.

The evidence had already been in front of me, in an install log from a fresh
machine two days ago:

    Trusted comment: WASP 2026.08.22 | 2026-08-22T21:05:33Z | 71 files
    payload/bin/wasp-offsite-backup.sh: FAILED
    FATAL: a file does not match the signed manifest.
      The signature was valid, so the manifest itself is authentic —
      which means a shipped file was modified after signing.

I read that as a packaging mistake to explain, which it was, and missed that it
is also **proof the whole chain works** — a signature validating, a manifest
authenticating, and the file check refusing an install. Both halves exercised
on hardware in one run.

That refusal is the more valuable of the two results, and the record now says
so. A verification that has only ever passed has not been tested. This one has
been observed to stop an install and to explain correctly why.

The remaining evaluation finding — "this archive is not a signed Minisign
release" — is accurate about the archive and not about the platform. What
evaluators receive is a development tarball, which is precisely why it verifies
as unsigned; a production install refuses an unverified release outright. TODO
now draws that distinction rather than accepting the finding as a gap.

**Two items remain genuinely unproven**, both needing hardware rather than
code: a CrowdSec ban triggered by real external logins now that client-IP
forwarding is correct, and lockout alerting with a genuine client address
rather than the proxy.

Second correction to this document in two days, both cases of me inferring
from artefacts instead of asking. The record is only worth having if it is
right, and it is worth noting that both errors were found by the operator
reading it rather than by any check here.

---

## 10.0 / 2026.08.14e — The validation record understated the timeline

The first file in this project was written on **23 June 2026**. The record
published yesterday gave the period as 2026-08-11 to 2026-08-22 — eleven days.

That was my error, and it came from reading the CHANGELOG's own density rather
than asking. August entries are thick because that is when the platform was
being hardened against live client deployments and every defect was recorded at
the point it was found. The two months before that established the architecture
the hardening was applied to, and left far fewer entries because far less was
going wrong in a way worth writing down.

Corrected to **2026-06-23 to 2026-08-22**, with the distinction stated in the
document so the changelog's shape is not misread the same way again.

Worth noting why this mattered enough to fix rather than leave. The record
exists to support three claims — what an RFP can say, what a licence is
protecting, and what the human contribution consisted of. An understated
timeline weakens all three, and a document written to be accurate about what is
unproven should be accurate about its own dates first.

---

## 10.0 / 2026.08.14d — The validation record

**96 deploy-test-diagnose cycles on real hardware**, 2026-08-11 to 2026-08-22.
Written down now because the figures are only knowable while the work is fresh,
and they answer three separate questions at once: what an RFP response can
truthfully claim, what a licensing decision is actually protecting, and what
the human contribution to this codebase consisted of.

`docs/VALIDATION.md` records the method and, more usefully, the pattern the
method exposed. Nine defects are listed that **passed code review, syntax
checking and the entire static suite, and were broken anyway**:

- Squid omitting CONNECT — config valid, every HTTPS request denied before the
  allowlist was reached, and every deny probe "passing"
- CrowdSec reading `error.log` while PHP wrote `php-errors.log` — mu-plugin,
  parser, scenario and bouncer all correct, chain unable to fire
- An empty variable making nft reject the whole ruleset — the VM booted with no
  firewall and the install reported success
- The SMTP allow rule below the catch-all drop — both rules correct, the allow
  unreachable, mail silently stopped
- Proxy constants never reaching wp-config.php — variable passed correctly, but
  the image only writes that file on first run
- A checksum anchor declared, commented as authoritative, and never read
- Forwarding headers scoped to one nginx location — three controls degraded
  together, none reporting a fault

The pattern is consistent enough to name: **the control was present, correct,
and inert.** Positive testing proved it existed. Only hardware proved it did
nothing. That single observation is why the check suite is 16% of the
executable code and why every check in it was written after a specific defect
reached a VM.

The document also separates **proven** from **not yet proven**, deliberately.
Off-site recovery, MFA, mail delivery, the egress boundary and CrowdSec
remediation are demonstrated. A CrowdSec ban from real external logins, lockout
alerting with a genuine client address, and a signed-release install are not.
Claiming the second list would undo the value of the first.

And it records the method's own hardest lesson: diagnosis came from the running
system, not from re-reading the source. On one plugin-install failure, six
successive hypotheses reasoned from code were wrong, and the cause was
identified only from an access log showing the request never left the VM.

Linked from the README's status section and from MSP-RUNBOOK as the evidence an
RFP response can draw on.

---

## 10.0 / 2026.08.14c — Contribution terms, and what a licence can actually do

Asked to reserve the right to use improvements from forks. Worth recording why
that was written differently from how it was requested.

**MIT already permits taking improvements back from any fork that remains
MIT-licensed.** No clause is needed for that, and adding one implying otherwise
would be misleading — it would suggest the project holds a right it already had
and dress a no-op as protection.

**The real gap is the opposite of what a clause can fix.** MIT permits
derivative works to be relicensed. Someone can fork WASP, improve it, and ship
their version under proprietary or copyleft terms, and no wording added here
reaches them. A licence grants rights to others; it cannot take rights from
someone who never agreed to it. Writing a clause that appears to do so is worse
than writing nothing, because it invites a decision made on a false premise.

What IS enforceable, and is now in place:

- **`CONTRIBUTING.md`** — contributions are licensed inbound on the same MIT
  terms, to IronVeil Systems and to all recipients. Contributors keep copyright
  and grant a licence rather than assigning ownership; opening a pull request is
  the agreement. Standard inbound-equals-outbound, no separate CLA.
- **A note in `LICENSE`**, below the MIT text and clearly marked as not part of
  it. The MIT text itself is untouched: editing it would make the project no
  longer MIT, break licence detection, and create precisely the ambiguity a
  licence exists to remove.

The document states the limitation as plainly as the grant, and names the
actual mechanism if it ever matters more — **AGPL-3.0**, which does require
derivatives to be published under the same terms. That is a real trade rather
than a free upgrade: copyleft protects the commons and deters commercial
adoption, and MSPs evaluating a platform frequently rule out AGPL on sight.
Changing later would need the agreement of every contributor in the tree, which
is one reason these terms exist now rather than after the first pull request.

`CONTRIBUTING.md` also carries what actually gets merged: fixes with evidence
(install logs from real hardware have been worth more than patches in this
project), controls with a negative test proving they refuse, and comments that
explain reasoning — plus what will not, including any new `source` of an
operator-editable config, and suggested commands nobody has run.

*Not legal advice, and the file says so.*

---

## 10.0 / 2026.08.14b — The old organisation survived the move in fifteen files

Reported from a real install on a fresh machine:

    curl: (22) The requested URL returned error: 404
    install.sh is running standalone — fetching RothITguy-jitsi/alpine-vm-wordpress@main...
    No key record at minisign._wasp.rothitguy.pro — cross-check skipped.

Two failures in three lines, and both were mine. The previous release claimed
to have moved the project to IronVeil Systems. It had replaced two exact
strings — `RothITguy-jitsi/WASP` and one DNS name — and the grep that confirmed
it searched for those same two strings. Fifteen files still carried the old
name, including `REPO_OWNER` in install.sh, which is what builds the download
URL when the script runs standalone.

So a fresh install fetched from an organisation the project had left, and
looked for a signing key at a domain that no longer publishes one. The signing
lookup fails closed, which is correct and gives an operator nothing to act on.

All of it replaced. Attribution and authorship now read **IronVeil Systems
DevOps**; the licence holder, the key cross-check URL, and the CrowdSec parser
and scenario namespaces are updated. The CrowdSec rename was checked for
cross-references first — the scenario filters on `evt.Meta.log_type` rather
than the parser's name, and stage 09 refers to files rather than namespaced
identifiers, so nothing broke. Two comments recording real field incidents were
genericised rather than deleted; the lesson survives without naming a domain.

**New check: `check-stale-branding.py`.** Any superseded organisation,
repository or DNS name anywhere in the tree fails the build. It found one more
instance on its first run that the manual sweep had missed.

Lines that legitimately name the old identifier to EXPLAIN the move are
exempt — "it was previously alpine-vm-wordpress" is the opposite of drift; it
tells someone with an old clone what happened. CHANGELOG.md stays exempt as
append-only history.

**Also visible in that log, and not a defect:** four files failed manifest
verification because they were updated after the manifest was signed. The
signature was valid and the check said so precisely — *"the manifest itself is
authentic, which means a shipped file was modified after signing."* That is the
control working. Re-sign after any change.

---

## 10.0 / 2026.08.14a — Moved to IronVeil Systems

The project now lives at `github.com/ironveilsystems1/WASP`, and release
signatures are published at `minisign._wasp.ironveil.systems`.

Three things had to change together, and the third is the one that would have
broken quietly:

- **`REPO_OWNER`** in install.sh, which builds the download URL. GitHub
  redirects the old owner indefinitely, so existing clones keep working — but a
  new install should fetch from the current path rather than depend on a
  redirect that is a courtesy, not a guarantee.
- **`WASP_KEY_DNS`**, the TXT record the installer queries for the release
  public key. A stale value here fails closed under production, which is the
  right direction and an opaque way to spend an afternoon. `KEY-CUSTODY.md`
  now records the record name rather than leaving a blank to fill in.
- **Attribution** in the README licence line.

CHANGELOG history keeps the old URLs. They were correct when written, and
rewriting them would falsify the record — the same reasoning applied when the
repository was renamed from alpine-vm-wordpress.

**New seal: `docs/wasp-seal.svg`.** Built from the supplied IronVeil seal
rather than drawn alongside it, so the rings, tick marks and veil mark are the
originals. WASP is added as a second banner beneath the company one, narrower
and in the seal's own accent (#BA7517, already used on two of the tick marks) —
so the hierarchy reads correctly: IronVeil vouches for WASP, not the reverse.

The expanded name was tried first and removed. At that font size it measured
~279px against a circle only ~239px wide at that height, so it overran the ring.
A seal does not need to explain itself; the README does that.

The C2PA metadata block from the source file was stripped rather than carried
over, since it describes the provenance of the original asset and not of a
derivative.

---

## 10.0 / 2026.08.14 — One profile. The standard profile is removed.

A major version because it changes what an install means.

`standard` existed so a verification failure — an Alpine SHA-512 mismatch, a
registry blip during digest pinning, a Squid that would not start — could warn
and continue on a lab box. Reasonable in isolation. In practice it did something
worse: **every fail-closed control in this platform had two behaviours**, and
every external evaluation reported the same class of finding — "X fails open
under standard". Each one was accurate. The strictest profile was the only one
that meant what the documentation said, and the other was a foot-gun: a client
VM built on the wrong answer to a prompt looked identical and guaranteed
nothing.

**One profile means one set of guarantees**, one code path to reason about, and
a negative-test suite covering half as many cases while proving twice as much.

**An unset profile now defaults to production.** Twenty `${DEPLOYMENT_PROFILE:-standard}`
fallbacks were changed to `:-production`. Each was a place where a variable
going missing — a sourcing bug, a partial upgrade, a hand-edited vars.sh —
would have silently relaxed a control. That direction was backwards: a missing
value should tighten, not open. A negative test now asserts it.

**The cost, stated plainly.** A production install refuses to proceed
unverified, so `git clone && ./install.sh` no longer runs without a signed
release. For a development checkout:

    WASP_DEV_UNVERIFIED=1 ./install.sh

An environment variable rather than a prompt, deliberately. Nobody sets one by
accident at the end of a long day; a prompt gets answered wrong routinely, and
answering that prompt wrong was the failure mode being removed. The resulting VM
is stamped UNVERIFIED permanently and can never be certified — the honest
outcome for code whose provenance was never established.

The prompt is gone from the installer, the two-profile table in the README is
gone, and the Deployment Profiles section now documents one behaviour rather
than comparing two.

---

## 9.4 / 2026.08.13z — Trivy: one version, one anchor, one install path

The evaluation reported version drift — v0.72.0 in stage 10, v0.71.2 named in
stage 09, both behind current. There was a **third**, and it was the one that
actually ran: `update.sh` hardcoded `TRIVY_VER="v0.71.2"` on its own install
path, positioned AFTER the pinned.env lookup so it overrode whatever the
installer had recorded.

Three definitions in one tree. An operator reading any of them would have
believed it was the pinned version, and two of them would have been wrong.

**The duplication was the defect; being stale was the symptom.** Now one
assignment, in stage 10, persisted to `pinned.env` at install so `update.sh`
reads it rather than carrying a copy.

**v0.74.0, with an anchor that was fetched and hashed rather than transcribed.**
The checksums file was downloaded from the GitHub release and its SHA-256
computed here:

    bc701c3c3ee8b9acbea2c23257e41381e3854888f51281616a6ba5dc96963821

That matters because this anchor IS the verification chain — checksums file
verified against it, binary verified against the checksums file. A transcription
error fails every install closed, which is the right direction and an expensive
way to discover a typo. The bump procedure is now written beside the constant.

**And `update.sh` no longer runs an upstream install script.** It fetched
trivy's `contrib/install.sh` at a pinned commit and executed it. Commit-pinning
protects against a later change to that ref and not at all against the delivery
path — which is exactly what the March 2026 incident was. Worse, it meant which
guarantee applied depended on how Trivy happened to be installed: stage 10
verified, this path did not. Both now use the same anchor → checksums → binary
chain, refusing at every step.

Worth noting how the third definition surfaced: not from the evaluation, which
found two, and not from reading the diff. A `grep` for every version-shaped
string after the consolidation looked complete — and the third was there in the
output, on a line I had not expected to see. The check that would have caught it
does not exist yet; that belongs on the list.

---

## 9.4 / 2026.08.13y — WordPress 7.1, and production now requires egress filtering

Two MAJORs from the 13v evaluation. Several others in that report were already
fixed in 13w and 13x, which it predates.

**WordPress 7.1 "Mary Lou" (2026-08-19).** The reason to move is support, not
features: WordPress states that only the most recent version is actively
supported, so 7.0.4 will receive no future security fixes however well patched
it is today. The 7.0.4 fix was backported into 7.1 RC3, so nothing is lost.

**The tag was verified before the bump**, by the operator, with
`skopeo inspect`. That step is not ceremony. An earlier release in this series
shipped `6.9.6-php8.4-apache` — a tag that had never existed — and every
install died fifteen minutes in on "manifest unknown". I declined to bump it
blind this time for exactly that reason, and waited for the digest.

A three-day-old major on twelve client sites is a real risk, and the mitigation
already exists: `update.sh` boots the new image as a candidate on
127.0.0.1:18080 and validates it before cutting production over, so a plugin
incompatibility surfaces before a visitor sees it.

**Production now requires the egress boundary.** `EGRESS_PROXY` was optional in
every profile, including production — and a profile that refuses an unverified
release, a dead Squid, missing MFA and an unresolvable mail relay, while
shrugging at having no outbound filtering at all, is not applying a consistent
standard.

Egress control is the one thing here that acts AFTER a compromise. Everything
else raises the cost of getting in; this decides what an attacker can reach
once they have. Optional-in-production made the strictest profile quietly
weaker than its own documentation implied.

It is a blocker rather than a refusal to install, matching every other
fail-closed control: the VM still builds, so the tooling exists to fix it, and
the operator can accept the gap explicitly if they mean to. Three negative
tests plus a structural guard cover it; the suite is now 29 cases.

Still open from that evaluation, and honestly so: Trivy version drift (two
versions in the tree, both behind 0.74.0 — the duplication is the bug, and
bumping needs a checksum I could not fetch), checksum mismatch reporting but
not preventing activation, and version checks that compare docs to code rather
than code to upstream.

---

## 9.4 / 2026.08.13x — SMTP egress fails closed under production

The last fail-open path the v9.3 evaluation named, and the argument for keeping
it open was only ever half right.

When the relay could not be resolved at install, the destination pin was skipped
and the rule stayed port-only — any host on 25/465/587. The reasoning was that
silently breaking a client's password resets to close a theoretical channel is
the wrong trade to make on their behalf. That is still true for a lab install.
It is not true under production, where "any host on port 587" is a real
exfiltration path out of a boundary whose entire purpose is that no such paths
exist.

**Under production the rule is now omitted entirely** — submission is blocked
rather than unrestricted — and a PRODUCTION-BLOCKER records exactly what that
means: no password resets, no malware or backup alerts, no heartbeat. A control
that closes silently is as bad as one that opens silently, so the operator
learns at install rather than when a reset fails to arrive. `smtp-repin` already
existed and is named in the message.

**Standard profile is unchanged**, deliberately. A lab install losing mail to a
DNS blip is a worse outcome than a wide port rule on a machine that is not
serving clients, and the warning now says which behaviour production would have
applied.

**Resolution is retried three times over ~6 seconds.** Failing closed on a
transient blip would be an expensive way to be strict, and a single lookup made
that likely. The retry is the reason this trade is defensible at all.

Three negative tests cover it — closed under production, port-only under
standard, pinned when resolution succeeds — plus two structural guards that fail
if either the closure or the blocker is removed. The suite is now 25 cases.

That closes every fail-open item from the evaluation. What remains before this
stops being called a pilot is not code: it is a signed Minisign release, which
is an operator action.

---

## 9.3 / 2026.08.13v — The image trusted all of RFC1918 for X-Forwarded-For

Chasing a LAN client showing as the proxy turned up something with a wider
consequence than the symptom. The WordPress image ships an enabled
`/etc/apache2/conf-enabled/remoteip.conf`:

    RemoteIPInternalProxy 10.0.0.0/8
    RemoteIPInternalProxy 172.16.0.0/12
    RemoteIPInternalProxy 192.168.0.0/16

**Apache therefore accepts `X-Forwarded-For` from ANY private address**, not
only the proxy named in `RemoteIPTrustedProxy` — including 10.89.10.0/24, the
container network. That directive is meant to BE the allowlist; the default
silently widened it to every RFC1918 source able to reach port 80. Naming one
trusted proxy is the entire point, and this undid it.

The visible symptom was narrower and led there: a workstation at
192.168.100.148 reaching the site through a router that hairpinned it to
192.168.100.1. Both inside 192.168.0.0/16, so Apache treated the whole chain as
internal hops, discarded it, and kept the connection peer. Every LAN visitor
looked like the proxy. A phone on cell data worked, because 172.56.x.x falls
outside 172.16.0.0/12 — which is why external traffic resolved correctly and
made the fault look intermittent.

Disabled at install. WASP's own `wp-security.conf` sets `RemoteIPHeader`, so
nothing is lost, and `RemoteIPTrustedProxy` becomes the only allowlist as
intended.

`proxy-check` now reports the file if it is enabled. It lives outside anything
WASP writes, so it was invisible to every check that reads the generated
config — the same shape as the CrowdSec acquisition reading a filename nobody
had compared against the one PHP wrote.

**Worth separating for the operator's own network:** the hairpin NAT itself is
not a WASP or NPM fault. A LAN client resolving the public name goes out to the
router and comes back with the router's address as source; nginx never sees the
workstation. Split-horizon DNS fixes it properly. Without that, LAN clients will
share one apparent address regardless of any Apache setting — and since the LAN
is inside the admin CIDR anyway, that matters far less than it looks.

---

## 9.3 / 2026.08.13u — Forwarding headers belong at server level, not in a location

An operator's access log contained the whole diagnosis in two lines:

    192.168.100.101 ... "GET / HTTP/1.1"                    the proxy
    172.56.183.131  ... "GET /favicon.ico/" (ref /boob)     the real client

**mod_remoteip was working.** The module was loaded, the header name right, the
trusted proxy correct — and the substitution succeeded, for some paths.

The `proxy_set_header` lines had been placed INSIDE the admin location block.
That covers only the paths that location matches; everything else — the site
itself, assets, the REST API — went through the proxy's default config, which
forwards nothing. So Apache saw the proxy as the client for most requests.

Three controls degraded together, and none reported a fault: rate limiting
became collective (one person fumbling a password locks out every visitor,
which is exactly what happened), CrowdSec only ever saw the proxy address —
whitelisted, correctly, so it banned nobody — and GeoIP resolved one country
forever. The "CrowdSec never bans" symptom this series has been chasing was
downstream of this the whole time.

**Fixed in the generator and the README**, with the headers emitted at server
level and the reason stated at length, because this is the part people get
wrong. Both keep `$remote_addr` rather than `$proxy_add_x_forwarded_for` — the
latter appends to whatever the CLIENT sent, so a forged header arrives as
"<forged>, <real>" and correctness then depends on RemoteIPTrustedProxy being
exactly right. Replacing removes the class.

The in-location copies stay, with a note explaining why: a location block that
sets ANY `proxy_set_header` discards every inherited one, so adding a header
there later would silently drop the rest.

**`proxy-check` should have found this and did not.** It reported
"remoteip-debug.log is empty, make one request" to a VM serving traffic
continuously. It now samples the access log and counts how many recent requests
showed the proxy versus a real client — and when both are non-zero, names that
as PARTIAL COVERAGE and lists the paths still affected. A single yes/no could
not express "some paths work", which is the state people actually end up in.

---

## 9.3 / 2026.08.13t — Testing that the controls FAIL, and one slug generator

Two items closed. The first is the most valuable engineering work in this
series, and the reason is the series itself.

**`test/test-fail-closed.sh` — 20 negative tests across six controls.**

Every other check here is positive: it proves a control is present and
well-formed. None proved a control does anything when the thing it guards
actually fails. That distinction is not academic — this release series is a
catalogue of controls that were present, correct, and inert:

  * the CrowdSec chain complete and healthy while the acquisition read the
    wrong filename, so not one login failure ever reached it
  * `TRIVY_CHECKSUMS_SHA256` declared with a comment claiming it anchored the
    download, referenced by nothing
  * the nftables ruleset failing to load while the install reported success
  * the SMTP allow rule sitting after the catch-all drop, never reached

In each case the positive test passed. The compliance-testing literature names
this exactly: positive tests "indicate whether system controls are designed
effectively, but are unable to ensure that an implemented control is actually
effective at protecting an asset". The remedy is a negative control per
scenario — feed the failure, assert refusal.

Each case supplies the failure condition and asserts the closing branch, AND
asserts the opposite: that a working control does not produce a false block.
A test that only proves refusal would pass on a system that refuses everything.

**The harness closes its own weakness.** Driving the shape of a guard does not
prove the guard is still in the shipped file — delete a `block_production`
call and every logic test still passes. So six structural assertions verify
each call site exists, and that `offsite.conf` has not become sourced again.
Verified by removing both Squid guards: the suite fails, naming which.

**Single slug generator.** The rules lived in two files that run in different
shells on different machines, so they could not share a function — but they can
share a template, and now do. `payload/templates/slug-rewrite.rules` is
substituted by both. There is nothing left to diverge.

`check-slug-rewrites.py` changed shape with it. Comparing two hand-maintained
copies for agreement was the best guarantee available while they were separate;
verifying both READ one file is stronger. It now also fails if a literal
`RewriteRule` reappears in either generator — verified by reintroducing one.

That drift cost a login redirect loop that no individual check could see: every
component correct, the composition broken. The template carries that story in
its header, because the next person to consider inlining "just one rule" should
read it first.

---

## 9.3 / 2026.08.13s — Plugins verified at install, not next Monday

`wp-plugins.sh verify` already existed and ran weekly. Between an install and
that run, a tampered download sat unchecked — and an install is precisely the
moment something arrives over the network from outside this VM. Raised by the
v9.3 evaluation; the fix costs one wp-cli call.

Both install paths now verify on completion, reporting three outcomes
distinctly because they mean different things:

- **Verified** — the files match what WordPress.org published.
- **Mismatch** — reported loudly, logged to syslog at `auth.crit` for the SIEM,
  with what to check. **The install is not silently undone.** WordPress has
  already written the files, and removing them quietly would leave an operator
  wondering why a plugin they installed is absent. The information is not
  withheld; the decision is theirs.
- **No published checksums** — expected for commercial and bespoke plugins, and
  said plainly so it cannot be mistaken for a pass.

`install-file` gets the same treatment, where the answer is nearly always the
third — which is the point of running it there. A commercial theme has no
WordPress.org checksums, so the `--sha256` recorded at install is its only
integrity evidence, and those files are exactly what a SIEM's FIM should watch.
Stating that at install time is what stops an operator assuming the local-file
path carries the same guarantee as a slug install.

**One bug caught in the writing.** The mismatch message told the operator to run
`wp-plugins.sh remove <slug>` — a subcommand that does not exist. That is the
same class as the unrunnable `wasp-triage.sh--recheck-blockers` two releases
ago: a suggestion that fails the moment someone follows it, offered at the point
they are following instructions because something has gone wrong. Replaced with
commands that exist, and the removal path spelled out literally.

---

## 9.3 / 2026.08.13r — A security constant that nothing read

`TRIVY_CHECKSUMS_SHA256` was declared, with a comment beside it stating that
"the binary is then verified against that file, so this single hash anchors the
whole download". Nothing in the codebase referenced the variable. The download
was commit-pinned and otherwise unverified.

That is worse than having no anchor at all. A reader — a security reviewer, or
the author six months later — sees the constant, reads the comment, and stops
looking for the real control. Commit-pinning rules out a LATER tampering of
that ref; it does nothing about a compromise of the delivery path itself, which
is precisely what the Trivy 0.69.4 incident was.

**The chain now closes.** The fallback no longer runs an upstream install script:

    1. fetch trivy_<ver>_checksums.txt
    2. verify THAT file against the hash recorded in this repository
    3. fetch the binary tarball
    4. verify the tarball against the now-trusted checksums file

Every failure refuses to install rather than falling through. A poisoned mirror
has to match a hash held in this repository, which it cannot without also
compromising the repository — at which point an attacker has easier options
than a Trivy build.

**The README is corrected, and the residual gap named.** It previously said the
installer "isn't checksummed or signature-verified", which was true and is no
longer. What remains true is the `apk` path: Trivy from Alpine's edge/testing
is verified by apk's signing, not by this anchor — which is exactly why the
known-compromised version denylist is checked AFTER installation regardless of
how Trivy arrived.

**New check: `check-unused-security-vars.py`.** It flags any constant whose name
indicates a security control — checksum, sha256, pubkey, signature,
fingerprint, denylist — that is assigned and never read. Deliberately narrow: an
unused convenience variable is untidy, an unused security constant is a claim
the code does not honour.

Every existing check proves that code DOES something. None proved that a
declared control is actually wired in, which is why this survived. Verified
retroactively: removing the new uses reproduces the original finding exactly.

---

## 9.3 / 2026.08.13q — offsite.conf was executed, not read

The highest-value finding from the v9.3 evaluation, and it was exactly right.

`wasp-offsite-backup.sh` loaded its config with `. "$CONF"` — which **executes**
it. Every line in `/etc/wp-install/offsite.conf` ran as root, on every backup,
every night, from a nightly cron job. Anything able to write that file got root
code execution on the next tick, from a file nobody thinks of as executable.

What made it a realistic path rather than a theoretical one: that file is
written from operator input at runtime, and the documentation told people to
edit it. `pinned.env` and `vars.sh` are also sourced, but they are produced once
by the installer and touched by nobody — a materially different exposure.

**Fixed by parsing, not filtering.** The Linux kernel made this exact change for
this exact reason: *"Don't source the kernel config file in shell scripts. The
config file is not a shell script."* The commonly-suggested middle ground —
grep for NAME=VALUE lines, then source the filtered copy — was deliberately not
taken, because the Bash Hackers Wiki says of it accurately that it "doesn't
prevent all methods of code execution". A parser that cannot execute anything is
no harder to write than a filter that mostly cannot.

The loader now reads line by line, matches an explicit allowlist of five keys,
assigns by `case` rather than `eval`, and warns on anything unrecognised rather
than dropping it silently. There is no path from file contents to execution.

**Verified adversarially**, not just structurally: a config containing
`EVIL=$(touch /tmp/PWNED)` and a backtick command parses cleanly, sets the real
values correctly, and executes nothing.

**New check: `check-config-sourcing.py`.** It flags any `.` or `source` of a
`.conf/.cfg/.ini/.env` path in the tools, with the installer-generated files
exempt and the exemption's reasoning written into the check itself — including
the condition that would invalidate it. It found two more instances on its first
run that I did not know about.

That last part is the argument for the check rather than the fix. I set out to
repair one file and the check found the rest.

---

## 9.3 / 2026.08.13o — A printed command that could not be pasted

The commission check is at **9 PASS, 1 FAIL** — the file-integrity and egress
failures from the previous run are gone, and the last remaining failure is a
stale PRODUCTION-BLOCKER. Which the operator tried to clear, and could not:

    testpress:~$ wasp-triage.sh--recheck-blockers
    -sh: wasp-triage.sh--recheck-blockers: not found

They pasted exactly what was printed. I had written the remedy into the
one-line status string as `PRODUCTION-BLOCKER(run:wasp-triage.sh--recheck-blockers)`
to keep that line free of spaces for monitoring — and produced a command with
no space between the script and its flag.

**That is worse than printing nothing.** It looks authoritative, it is the
obvious next step, and it cannot work. Exactly the class this series already
has a check for: a suggestion that fails the moment someone follows it, at the
moment they are following instructions because something has gone wrong.

Fixed by putting the remedy on its own line, with the space and with `doas`.
Monitoring reads the first line; a human reads both. And
`check-doas-prefix.py` now flags any `script.sh--flag` construct in printed
output — verified by restoring the original string, which fails the build
naming file and line.

Worth noting what this cost: the blocker it points at was almost certainly
already resolved. Everything else in that run passed, including the MFA check
that wrote the blocker in the first place. The VM was one runnable command away
from a clean commission check for two runs.

---

## 9.3 / 2026.08.13n — Renamed to WASP, and a release number to quote

The repository is now **WASP** rather than `alpine-vm-wordpress`. GitHub
redirects the old name indefinitely, so existing clones and bookmarks keep
working — but `install.sh` fetches from the current name rather than relying on
a redirect that is a courtesy, not a guarantee. CHANGELOG history keeps the old
URLs: they were correct when written, and rewriting them would falsify the
record.

**Two identifiers now, deliberately.** `WASP_RELEASE=9.3` is what a human
quotes on a change ticket. `WASP_VERSION=2026.08.13n` is the build stamp that
every log line, PRODUCTION-BLOCKER and changelog entry references.

A single semantic version would lose the ability to say WHICH 9.3 a VM is
running — and this project has already lost a session to exactly that
ambiguity, arguing about a log labelled with one version while the fix under
discussion lived in another. Both now appear in the install banner and in
`vars.sh`.

**The weekly MSP checklist ships with the repository.** It had been living
outside it, stamped `2026.08.12q`, and had already drifted: it predated
`wasp-triage.sh`, `crowdsec-doctor`, `core-version`, the blocker re-check, and
the object-storage token-expiry trap that stopped a client's backups for a week.
In the repo it versions alongside the code, and the closing note says so — if a
command on the checklist does not exist on the VM being audited, that VM
predates the tooling.

It now opens with the commission check rather than duplicating it, since that
covers ten of its items in one pass. What remains is what the commission check
cannot judge: currency against upstream, client-specific policy, and evidence
that has to be gathered rather than computed.

---

## 2026.08.13n — Squid did not survive a reboot

A commission check that had passed cleanly came back after a reboot with:

    api.wordpress.org via proxy — no response
    The boundary is NOT holding.

**Squid was the only container in this stack without an OpenRC service.**
wordpress, mariadb, crowdsec and cs-firewall-bouncer all had one; Squid relied
on `podman run --restart=always`, which podman honours while its own machinery
is running but NOT across a reboot under OpenRC — there is no systemd generator
here to bring it back.

So every reboot left the firewall still redirecting WordPress to
10.89.10.2:3128 with nothing listening there. That is worse than the proxy
being absent by design: outbound requests hang until they time out, and the
failure reads as a policy problem rather than a missing service. The gap only
shows after a reboot, which is exactly the event nobody tests before handing a
VM over.

The new service deliberately declares `before wp-container` rather than
`need wp-container` — the proxy should be up before WordPress starts making
requests through it. It also verifies Squid is still running ten seconds after
start, because a Squid whose policy fails to parse exits immediately, and
reporting success for that is how a VM comes up with a firewall pointing at
nothing.

**Also: `crowdsec-doctor` was crying wolf.** It reported "NO last_pull
recorded — attackers may be detected and NOT blocked" on a VM where step 7 —
an actual injected ban reaching nftables in 8 seconds — had just passed. The
`last_pull` field is absent until the first pull is recorded and its name has
varied between CrowdSec releases, so its absence proves nothing. Now
informational, with the live test named as the authority.

That is the second check in two releases that reported a fault on a working
control. Both were mine, and both had the same shape: inferring health from a
field rather than from behaviour, when a behavioural test was sitting right
next to it.

---

## 2026.08.13m — Two files held the destination, and neither said which won

An operator changed the backup bucket. They edited `OFFSITE_DEST` in
`/etc/wp-install/vars.sh`, confirmed the edit with grep, confirmed the value
sourced correctly with `. vars.sh; echo $OFFSITE_DEST` — and `status` kept
reporting the old destination.

Nothing they did was wrong. The tool reads `/etc/wp-install/offsite.conf` and
never looks at `vars.sh`, which holds a second copy as the install-time record.
Two files carried the same setting, no documentation stated the precedence, and
editing the wrong one produced **no error, no warning, and no result** — the
worst combination available, because there is nothing to notice.

Closed three ways:

- **`set-destination`** writes both files and, before reporting success, tests
  that the new destination is actually readable. A wrong bucket or a token
  scoped to the previous one is caught immediately rather than at the next
  scheduled backup. Previous config kept as `.prev`.
- **`status` detects the mismatch** and names which file is in force, so the
  same hour cannot be lost twice.
- The precedence is stated in the code, in the README, and in the tool's own
  output.

That completes the pair — `set-credentials` was added earlier after hand-editing
`rclone.conf` introduced a pasted label prefix that took two sessions to find.
Both of those hours were spent because a config that needs changing occasionally
had no command to change it, and an editor was the only route.

The general lesson, recorded in TODO: a setting stored in two places with no
stated precedence is not a duplication problem, it is a correctness problem.

---

## 2026.08.13l — CrowdSec never saw a single login failure. It was a filename.

Reported from the field: repeated wrong passwords at the login screen produced
the application-layer 429 and **no CrowdSec ban, ever**. My first diagnosis
blamed failed 2FA attempts not firing `wp_login_failed`. That was wrong twice
over — the Two Factor plugin does fire it (upstream issue #471 concerns it
passing the wrong argument count), and the gap was not about 2FA at all.

**CrowdSec's acquisition watched `/var/log/wordpress/error.log`. PHP writes to
`php-errors.log`.** Different file. The Login Guard's events never reached
CrowdSec — not the 2FA ones, not any of them.

What makes this worth writing down is that **every component was correct**:

  * the mu-plugin logged in exactly the format the parser expected
  * the parser's grok matched that format precisely
  * the scenario was installed, valid, and correctly filtered
  * the bouncer was registered, pulling, and had its nftables set

A complete, healthy chain that could never fire, because the first link read the
wrong file. Every individual check passed. `crowdsec-doctor` — added three
releases ago specifically to prove remediation works — passed too, because it
tested each component and the test ban it injects goes in via `cscli`,
downstream of the acquisition.

Fixed: the acquisition now watches both files. And `crowdsec-doctor` gained the
check that would have caught it — whether the file PHP actually writes to
appears in the acquisition config. Component health is not chain health, and
this is the second time in this series that a diagnostic proved the pieces while
missing the join between them.

**The 2FA question is still open, and deliberately not claimed as fixed.**
Whether a wrong second factor with a correct password produces an event at all
now needs testing on hardware. It may already be covered. TODO records the
correction rather than quietly rewriting the original wrong entry, because a
diagnosis that was confidently wrong is worth keeping visible.

---

## 2026.08.13k — Documentation caught up with what is now proven

Housekeeping, but the kind that matters: the docs were still describing
off-site recovery as an open question after it had been demonstrated.

**README** now states that recovery is proven on hardware, with the date and
the measured RTO — and immediately qualifies it: the MECHANISM is proven; your
key, token and destination are not, until the drill runs on your deployment.
That distinction is the whole point of the drill existing as a recurring step
rather than a one-off note, and blurring it would be the same overclaiming this
project treats as a defect elsewhere.

**TODO** closes "Restore has never been proven end to end", which had been open
since the first entry in this log. It records what was proven and what was not,
so nobody reads the closure as broader than it is.

**MSP-RUNBOOK** gains a section on recovery time: the reference RTO, the
instruction to use the drill's own number instead because it scales with
database size and link speed, what the drill proves (the object is retrievable,
decryptable and loadable) versus what it does not (that the live site comes
back — a different and more disruptive exercise), and the note that an RTO
drifting upward over months is the early warning that a database has outgrown
its recovery window.

**README also documents `wasp-triage.sh --recheck-blockers`**, with the reason
it exists: a VM passing 53 of 53 checks while `--check` reported CRITICAL from
a resolved condition. A marker that cries wolf trains an operator to read past
the one thing designed to be unmissable.

Verified across the set: 82 internal links resolve, 20 operator tools
documented, version claims agree with the shipped image tag, spelling clean, all
code fences balanced, and all 20 static checks plus the syntax sweep and the
21-case MFA harness pass.

---

## 2026.08.13j — Off-site recovery proven. The last assumption is now evidence.

    Pulled from offsite, decrypted with the recovery key, restored, and
    verified non-empty. This is evidence, not an assumption.

    object      : wp-db-20260820-152722.sql.gz.age
    fetch       : 2s     decrypt+gzip: 19s     restore: 12s
    TOTAL (RTO) : 33s

The remote restore drill completed on hardware. An encrypted object was pulled
from Cloudflare R2, decrypted with the operator's age key, restored into an
isolated throwaway MariaDB and verified to contain 12 tables — in 33 seconds.

That was the last unproven claim in this platform. Everything else had been
demonstrated; recovery had only ever been argued for. It is now measured, with
an RTO a client can be quoted.

Alongside it, in the same run: **53 checks passed, 0 warnings, 0 failures.**
MFA enforced with the Two Factor plugin active. Mail delivered end to end and
received. CrowdSec blocking. Egress enforcing. Core at 7.0.4 matching the pinned
image. Digest pinning intact.

**The one remaining failure was a stale blocker, and that is now fixable.**
`--check` returned CRITICAL from a PRODUCTION-BLOCKER written before MFA was
installed by hand — while full validation confirmed MFA active in the same
minute. Blockers were written once and never re-tested, so a condition that had
been resolved kept reporting itself.

That matters more than a cosmetic mismatch. A stale blocker is as damaging as a
missing one: it trains an operator to read past the single thing designed to be
unmissable. `wasp-triage.sh --recheck-blockers` now re-tests each recorded
blocker against the running system, clears the ones that are genuinely resolved,
keeps the ones that are not, and removes the marker only when the file is empty.
`--check` names the command in its own output, and it is on the menu.

Worth stating plainly at this point in the series: the deferred installer always
cleared its own blocker. A manual install had no path to. The gap was not in the
control — it was in assuming the only route to a fixed state was the automated
one.

---

## 2026.08.13i — Copying what works, instead of theorising about what does not

The same run that failed the remote restore drill PASSED the local one:

    remote-restore-drill : ERROR 1045, Access denied
    wasp-selftest.sh     : [PASS] Archive restored without error
                           [PASS] siteurl present in restored data

Same dump, same throwaway MariaDB, same host, minutes apart. The local path
restores with `-p"$pw"` inline and no filtering of any kind, and it has been
working the entire time.

That disproves all three theories tried on this: MYSQL_PWD, a defaults file,
and skipping the mysql schema on the assumption the restore was invalidating
its own credentials. If any of those were the cause, the local restore would
fail too. It does not.

**The remote drill now uses the local form.** Not an improvement on it -- the
same code. The password is random, the container is unreachable from the host
network and destroyed seconds later, so argv exposure inside it is a smaller
risk than a drill that has never once completed. Three releases were spent
making that path more sophisticated than the one that worked.

**Mail: the wp-cli container could not see the relay password.** The test failed
with:

    sendmail: can't connect to remote host (127.0.0.1): Connection refused

The SMTP mu-plugin reads its credentials from `/var/www/private`, which the
WordPress container mounts and the wp-cli container did not. The plugin loads,
finds no config, returns early, and PHPMailer falls back to PHP `mail()` --
which tries a local sendmail that does not exist. Every other mail check passes,
because the relay, DNS, firewall and mu-plugin are all correct; the credential
simply was not visible to the process being asked to send. Both wp-cli callers
now mount it read-only.

Adding that comment put it between line continuations, and
`check-line-continuation.py` failed the build immediately -- the same check that
caught the same mistake three releases ago, in the same position.

---

## 2026.08.13h — ERROR 1045: the restore was invalidating its own credentials

Third attempt at this, and the first two were fixing the wrong thing.

    ERROR 1045 (28000): Access denied for user 'root'@'localhost'
                        (using password: YES)

**"using password: YES" is the tell.** A password WAS sent and rejected — by a
server that had accepted the identical credential for the readiness ping
seconds earlier. The credential was never wrong. It stopped being right
partway through the restore.

The backup is `mariadb-dump --all-databases`, which includes the **`mysql`
schema**. Restoring that into the throwaway container overwrites its own
`global_priv` table with the SOURCE system's credentials — so the connection
executing the restore invalidates itself mid-stream, and every statement after
that point fails.

That explains everything the earlier attempts could not: the object decrypts,
gzip integrity passes, the container starts, the ping authenticates, and only
the restore fails. Two releases were spent on how the password was passed —
`MYSQL_PWD`, then a defaults file — when the password was correct each time.

**Fixed by skipping the system schemas.** `mysql`, `performance_schema`,
`information_schema` and `sys` are filtered out of the stream before it reaches
the client. They are not what a drill proves: the question is whether the
SITE's data comes back, and restoring another system's user table into a
throwaway container proves nothing and breaks the restore doing it. The table
count now excludes them too, so the verification reflects restored site data
rather than the scratch server's own schema.

The awk filter is anchored on the `-- Current Database:` markers mariadb-dump
emits, and was tested against that exact output rather than assumed.

**Worth recording as a diagnostic lesson.** The error named the failure
precisely — "using password: YES" distinguishes a rejected password from a
missing one — and I read past it twice, treating it as a credential-passing
problem because that is the shape 1045 usually has. The detail that would have
settled it on the first attempt was there from the beginning.

---

## 2026.08.13g — MFA root cause: wp-config.php never received the proxy defines

Found by the one check that could distinguish the theories -- Squid's access
log showing NOTHING for an install attempt that had just failed. The request
never left the VM, so every egress explanation was wrong, including two of mine.

    doas grep -n WP_PROXY /home/wpuser/wp/html/wp-config.php
    (no output)

**`WORDPRESS_CONFIG_EXTRA` was passed correctly and ignored.** The official
WordPress image writes `wp-config.php` ONLY on first run; once the file exists
the variable has no effect. Any later recreation of the container -- and the
GeoIP rebuild does exactly that -- cannot add defines. So the proxy constants
were built correctly, passed correctly on `podman run`, and never reached the
file.

WordPress's HTTP API reads `WP_PROXY_HOST` from wp-config, not from the
environment. Without it, `plugins_api()` attempted a direct connection that the
firewall drops, and reported "An unexpected error occurred. Something may be
wrong with WordPress.org or this server's configuration" -- a message that
points at WordPress.org for what is a local configuration gap. Two sessions
went into egress theories for a proxy working perfectly.

**Now verified rather than assumed.** After WordPress is confirmed healthy, the
install checks that the defines it passed are actually present in
`wp-config.php` and injects them if not, keeping a `.pre-inject` backup and
restarting the container. Same shape as the mu-plugin repair added earlier, and
the same underlying lesson: with this image, passing a value is not the same as
the value arriving.

**The deferred MFA installer no longer hides the reason.** It logged "Install
attempt FAILED" and discarded wp-cli's output -- the one line that would have
identified this on the first run rather than the tenth. It now logs what wp-cli
actually said, and names this specific cause with the command to check it.

Adding that introduced an unguarded `_out=$(cmd); _rc=$?`, and
`check-seterr-capture.py` caught it immediately -- the check written for
exactly that trap, catching it in the act, three releases after the bug that
prompted it.

---

## 2026.08.13f — Squid was working. The check was wrong.

The operator ran `podman logs squid` and it settled two things at once:

    TCP_TUNNEL/200 CONNECT api.wordpress.org:443       allowed
    TCP_TUNNEL/200 CONNECT downloads.wordpress.org:443 the plugin downloading
    TCP_DENIED/403 example.com:443                     denied
    TCP_DENIED/403 169.254.169.254                     metadata denied
    TCP_DENIED/403 api.wordpress.org:22                non-443 CONNECT denied

Every allowed destination tunnels, every denied one is refused, cloud metadata
is blocked and CONNECT is confined to 443. **The egress boundary is doing
exactly what it was built to do**, and had been the whole time
`wasp-egress status` was reporting "Squid is NOT running".

**The status check was the fault.** It grepped `podman ps` formatted output for
an exact name. It now asks podman with a filter, and then probes the control
interface — because running is not the same as answering. When it does report
Squid down it now says how to disprove it, since a false negative here sent an
investigation after a working proxy and made every downstream failure look like
a consequence of it.

**And the FATAL in the log was the pinger, not Squid.** The pinger measures ICMP
round-trip times to choose between CACHE PEERS. There are none here — this is a
single forward proxy — so it has nothing to measure, and it cannot work anyway
because raw ICMP sockets need CAP_NET_RAW and this container runs
`--cap-drop ALL` deliberately. Squid carries on serving perfectly; the FATAL
belongs to the helper process.

Now `pinger_enable off`. The reasoning is the same one applied to the empty-ACL
warnings earlier in this series: a config whose normal state contains the word
FATAL is one where a real fatal error goes unread. That is not hypothetical
here — an operator read it exactly that way, and reasonably.

Worth stating plainly for the record: of the three failures in that commission
run, one was a broken check, one was noise from a helper that should never have
been enabled, and the third — MFA — was downstream of believing the first two.
The log also shows `CONNECT downloads.wordpress.org:443` succeeding, which is
the plugin fetch working.

---

## 2026.08.13e — The restore drill reached the database

The most significant line in this log is not a failure:

    Decrypted with the recovery key
    Archive passes gzip integrity
    Starting a throwaway MariaDB (isolated, no host port)...

The off-site object was pulled from R2, decrypted with the operator's recovery
key, and verified intact. Every part of the chain this project has been unable
to demonstrate for weeks — the token, the bucket, the encryption, the key
custody — worked. Only the final restore failed.

**ERROR 1045 on the restore, and MYSQL_PWD was the wrong mechanism.** The
readiness ping passed with the same credential moments earlier, so the container
was up and the password was right. `mariadb-admin` and the `mariadb` client
resolve credentials differently over a socket — one can satisfy unix_socket auth
where the other falls back to a password — and chasing which is which is not
worth it when an unambiguous mechanism exists. The drill now writes a
`[client]` defaults file inside the throwaway container and passes
`--defaults-extra-file`. Every MariaDB client reads it identically, the password
is in neither argv nor the environment, and it is destroyed with the container
seconds later.

**Trivy was asking a registry about an image built on the host.** The GeoIP
layer is assembled locally as `localhost/wordpress-geoip:...`, so every scan
reported "the image tag does not exist in the registry" — true, useless, and
aimed at the one image most worth scanning, because it is the only one this
project builds itself. Local images are now scanned straight from podman
storage.

**Still failing, and the cause is upstream of all of it: Squid is not running.**
`wasp-egress status` reports it plainly, and everything downstream follows —
the MFA install cannot reach wordpress.org, the egress test gets no answer, and
the deferred installer retries every ten minutes against a closed path. The
boundary is failing closed, which is correct behaviour, but the proxy being down
is not. `doas podman logs --tail 30 squid` is the next step, and it is the one
thing that has to be resolved before the MFA and egress failures mean anything.

---

## 2026.08.13d — A pasted label, and two fixes that were made but never shipped

The R2 failure was finally visible in one line of the config:

    secret_access_key = Secret Access Key: 14550d5c...

The label had been copied along with the value from the provider's panel.
rclone sent that whole string as the secret, every signature failed, and the
only symptom was `AccessDenied` on `ListBuckets` — indistinguishable from a
wrong or expired token, which is exactly where the investigation went. Two
sessions were spent on token permissions, bucket scope, and expiry, all of
which were correct throughout.

**Guarded in two places.** `set-credentials` now refuses a value containing a
space or a colon before writing it: these keys are hex, and a provider's panel
puts a label beside the value where it is easy to copy both. And `doctor` scans
an EXISTING `rclone.conf` for the same shape, because the twelve VMs already
deployed may be in that state right now and the symptom gives no hint.

**Also shipped: two fixes made last session and never packaged.** Worth naming
rather than quietly including, since the operator had to ask:

- `wasp-offsite-backup.sh set-credentials` — replacing storage credentials
  previously meant hand-editing `rclone.conf`, which is how the pasted label
  got in. It keeps the old file as `.prev`, and tests the new keys against the
  destination before declaring success rather than leaving the operator to find
  out at the next backup.
- The commission check printed the build's own VERSION NOTE as though it were a
  failure, because the note contained the word "failed". The filter now matches
  `[FAIL]` markers rather than prose.

Two things carry forward, both recorded so they are not lost:

**CrowdSec does not see failed 2FA attempts.** A correct password with a wrong
TOTP code fires no `wp_login_failed`, so the WordPress scenarios never trigger
and no ban is issued. The Two Factor plugin's own rate limiter stops the
attempt — which is why it felt handled — but an attacker holding a valid
password can grind codes without ever earning a firewall ban. The login guard
returning 429 early may also be starving CrowdSec of the events it needs.

**Credentials pasted into a support channel are compromised.** The keys, account
token and R2 token from this diagnosis should be rotated regardless of whether
the backup now works.

---

## 2026.08.13c — The off-site failure was an expired token, and nothing noticed for a week

The operator sent the R2 token screen. It reads:

    orange-butterfly-04dd | test | Object Read & Write | Aug 3, 2026 | Inactive since Aug 11, 2026

Correct permission, correct bucket, and **inactive**. The last successful upload
was `wp-db-20260811-233512.sql.gz.age`, written on 11 August. The token lapsed
the same day, and every push since returned 403.

Nothing in any WASP release caused it. The operator's reasonable suspicion --
"we added Squid or something happened a few revisions ago" -- was wrong, and so
was my own diagnosis two messages earlier: I had them checking read permissions
on a token whose permissions were never the problem. Cloudflare R2 tokens can be
created with a TTL, and an expired one returns 403 **while still displaying the
correct permissions and bucket**. There is nothing to see on the VM.

**The real defect is that it took a week to find out.** Off-site backups had
been failing since 11 August. The push error was recorded, but a recorded error
that never changes reads as one failure rather than every failure since a date,
and nothing anywhere asked the question that would have caught it: *when did
this last actually work?*

Four changes, in order of how much they matter:

- **`validate-wordpress.sh --check` now reports off-site STALENESS by age.**
  `wp-db-backup.sh` records a timestamp on each successful copy; anything older
  than two days is a warning, seven days is CRITICAL. On a daily schedule, two
  days means the last two runs failed, whatever the reason. Age is the only
  signal that survives a silent, unchanging failure -- which is precisely the
  shape an expired credential has.
- **`wasp-triage.sh` checks it too**, and checks it BEFORE the error file, so
  the twelve VMs already deployed can be swept for this in one pass.
- **`wasp-offsite-backup.sh doctor` now names the expired-token case first**,
  with the instruction to read the Status column rather than the permissions.
  If a token is inactive, no amount of checking the VM will help.
- **The setup prompt says to set the TTL to Forever**, at the moment the token
  is created, with the reason: a token with an expiry stops working on a date
  nobody has written down.

The wider lesson is one this log keeps recording from different angles. Every
control here was working. The backup ran, the error was captured, the tooling
reported honestly. What was missing was anything that asked how long a thing had
been broken -- and a failure that looks identical every day is invisible to
everything except a clock.

---

## 2026.08.13b — Proxmox notes: readable in the panel they actually appear in

Reported with a screenshot: the VM notes panel showed
"WASP ??? WordPress Alpine Sec" with the title cut off mid-word, and
"build 2026.08.12w ??" underneath.

**Two problems, both from writing for a terminal instead of a web panel.**

The replacement characters were em-dashes, middots and arrows. Whatever
encoding Proxmox applies between `qm set --description` and the web UI does not
survive them, and that is not worth fighting -- the notes are now pure ASCII,
nothing above codepoint 127.

The truncation was layout. The old notes ran to 122 characters on their longest
line, written as wide tables for a full-width terminal. The panel is narrow and
does not wrap gracefully; anything wider is simply cut. Rewritten for roughly 46
columns and stacked vertically, because Proxmox scrolls the panel down happily
and only struggles sideways. Longest line is now 34 characters.

The content was reorganised while it was being rewritten, into the order someone
actually reads it: what this is, how to get in, who is allowed in, the three
first steps, day-to-day commands, what to do when something looks wrong, and
recovery. The recovery section states plainly that off-site backups cannot be
read without the age key and points at KEY-CUSTODY.md, because the VM notes are
the one document that is guaranteed to still exist when someone is trying to
recover this machine.

It also now ends by saying the notes are generated at install and not updated
afterwards, so nobody trusts a stale line in six months' time.

**From the same run's log:** the firewall now loads cleanly -- no syntax error,
no production blocker -- which confirms the expansion-order and expanding-comment
fixes on hardware. The two remaining failures are the R2 token and the deferred
MFA install, both already diagnosable with `wasp-offsite-backup.sh doctor` and
`wasp-mfa-deferred.sh --status`.

---

## 2026.08.13a — Completing the verification pass: a CWE-377 in a root cron job

Finishing the parts of the sweep left incomplete: component currency, the full
documentation pass, and the bug classes not covered by an existing check.

**Component versions verified.** WordPress 7.0.4 is current (no 7.0.5; 7.1 due
around 19 August). CrowdSec `v1.7.8` remains the release that fixed
CVE-2026-44982 (WAF bypass) and CVE-2026-44981 (LAPI denial of service).
MariaDB `11.4` is LTS to May 2029 and its branch tag tracks patches. Two
apparently-unpinned tags were checked and are benign: `wordpress:latest` is only
read by `skopeo inspect` for a currency comparison and never run, and
`wordpress:cli` is a fallback used only when pinned.env lacks the digest.

**Documentation pass clean.** Spelling checked across every document and every
script; the single hit (`skipp`) is a deliberate partial match for
skipped/skipping. Every numeric claim matches reality — 20 tools documented, 68
menu entries, 21 MFA cases, 20 static checks.

**A real finding: the weekly GeoIP refresh.** It ran as root from a single
enormous cron line with two defects that matter for something scheduled:

  * It wrote to PREDICTABLE `/tmp` paths and untarred into one of them. A local
    user can pre-create either as a symlink and redirect a root-owned write —
    CWE-377, the class already fixed everywhere else in this codebase and
    missed here because it lived inside a cron string rather than a script.
  * The `curl` had no `--max-time`, so a hung MaxMind connection left a root
    cron job running until the next reboot.

Now a real script: `mktemp -d` with a trap, a 180-second bound, a size check on
the extracted database, and an atomic replace so a crash mid-copy cannot leave
Apache loading a half-written file. It also keeps the existing database on any
failure rather than replacing a working one with nothing.

**Two of my own mistakes, caught by the checks, in the course of fixing it.**
First, the helper was inserted INSIDE the cron heredoc — it would have been
written as literal text into `/etc/crontabs/root` rather than executed,
corrupting the root crontab. Second, once fixed, `check-setu-unset.py` reported
three false positives, and the reason was a genuine flaw in the check: it tested
for `set -u` BEFORE stripping heredocs, so a file that merely *emits* a strict
script inherited that strictness and every variable in the outer file was
reported unassigned. Heredocs are now stripped first, with a regression fixture.

Both were found because the suite ran, not because I re-read the diff. That is
the argument for the checks in one sentence.

Other classes swept and clean: no unbounded network calls remaining, no
infinite loops (the menu's `while :;` all break or return), no other predictable
temp paths, no insecure TLS flags, no secrets to world-readable locations.

---

## 2026.08.13 — Verification pass, and triage for a fleet already in production

Twelve client VMs are running builds from the 2026.08.12 series, and several of
those releases shipped defects that leave a VM running and looking healthy while
a control is silently absent. That changes what is useful: the code being clean
now does nothing for a VM deployed last week.

**Verification first. All 19 checks clean**, across doas prefixes, doc coverage,
doc links, embedded quotes, expansion order, function order, grep counts, health
probes, heredoc backticks, install conditionals, line continuations, menu
entries, parameter expansion, `set -e` captures, `set -u` variables, slug
rewrites, Squid ACLs, undefined helpers and version claims — plus `bash -n` on
48 files, `sh -n` across the payload, `php -l` on every mu-plugin, and the
21-case MFA harness.

A separate hunt for classes with no check found nothing: no insecure TLS flags
(earlier apparent hits were `-s`, not `-k`), no secrets written to world-
readable paths, no dangerous `rm -rf` on an unbounded variable, no scripts still
hiding in heredocs.

**WordPress 7.0.4 confirmed current.** No 7.0.5 exists; 7.1 is expected around
19 August. Worth passing to clients alongside the update cadence: Patchstack's
analysis of the 7.0.2 chain observed that automated research took a vulnerability
"from zero to working RCE in ten hours", and concluded that "we'll patch it
during a maintenance window" is a plan built for a threat landscape that has
already gone. That is the argument for `update.sh check` weekly rather than
quarterly, and it is a better one than any I would have written.

**New: `wasp-triage.sh`, for the VMs already out there.** "Redeploy everything"
is a week of client downtime for problems that mostly patch in place. This
checks the specific known-bad states on a RUNNING system — reading actual state
rather than the version string, because a VM may have been partly patched by
hand and the version alone will not tell you:

  1. Is there a firewall at all (nftables has tables)
  2. Can WordPress send mail (an SMTP allow rule is live)
  3. Can anything alert (wp-notify runs rather than crashing)
  4. Is the core being SERVED the one that is pinned
  5. Was MFA requested but never installed
  6. Is anything actually reaching off-site
  7. Is CrowdSec enforcing, or only detecting

Each finding names the release it came from, what it means for that client, and
the command that repairs it. Exit 2 for live exposure, 1 for something promised
but not working, 0 for clear — so it can be driven from a loop across the fleet.

MSP-RUNBOOK gains a triage section with the order to work in, worst first: no
firewall, then no mail, then no alerting, then core version. And the note that
matters on a fleet — record the output per client in the ticket, because "I
think I fixed that one" is not a record.

---

## 2026.08.12z — The deferred MFA installer could not be run, watched, or checked

Reported: MFA never installed automatically, twenty minutes of waiting produced
nothing, and there was no command to run it by hand — the install line had to be
dug out of an old log.

The install log shows the hook WAS arranged: script written, cron entry added.
So it either never fired or fired and said nothing. Three separate failures made
that impossible to tell apart, and all three are the same underlying mistake.

**It exited silently while waiting.** The hook checked whether the setup wizard
was finished and, if not, `exit 0` with no output. So an empty log meant
"waiting", "broken", or "cron never ran" — indistinguishable. It now logs every
run including the waiting ones, and records what wp-cli actually said. A
heartbeat costs one line and answers the question in one look.

**There was no way to force it.** Added `--now`: ignores the completion stamp,
prints to the terminal as well as the log, and reports what it found. And
`--status`: shows the schedule line, whether crond is running, whether the
completion stamp exists, and the last dozen log entries. Those are the three
states that look identical from outside, so the tool distinguishes them
explicitly. Both are on the Testing menu, which is the gap the operator named.

**The install assumed its own scheduling worked.** It appended to
`/etc/crontabs/root` and moved on. It now verifies the line is present, checks
that crond is actually running — a perfect crontab entry does nothing without
it, and that combination is completely silent — and prints both the forced-run
and status commands.

**And the script was invisible to every check in this repository.** It lived in
a heredoc inside stage 10, which meant no `sh -n`, no undefined-helper check, no
doas-prefix check, no menu verification. Seventy-five lines of shell that ran on
every client VM and had never been linted once. Extracted to
`payload/bin/wasp-mfa-deferred.sh` and installed like every other tool.

The extraction paid for itself immediately: the menu-entry check failed the
moment the new menu items were added (the target did not exist as a file), and
the doc-coverage check then failed because the tool was undocumented — twice,
first for being mentioned only inside a code fence. Both were real gaps that a
heredoc had been hiding. No other embedded scripts remain.

---

## 2026.08.12y — The R2 403 is a READ permission, not a wrong bucket

The operator sent a screenshot of the bucket, and it disproved the previous
release's advice cleanly. The path `test / wasp / ctrl` matches the configured
destination exactly, and an object had genuinely been written there —
`wp-db-20260811-233512.sql.gz.age`, since deleted by hand. So the bucket name,
the prefix and the upload mechanism were all fine, and sending the operator to
check the bucket name character by character was wrong.

**The failure is on `HeadObject`, which is a READ.** rclone HEADs an object
before uploading, to decide skip versus overwrite, and this tool HEADs after, to
verify the size landed. A token with **Object Write but not Object Read**
produces exactly what was observed: PutObject would succeed, HeadObject returns
403, and the transfer aborts either side of the bytes moving — with credentials
that are entirely correct. That also explains why it worked on 11 August under a
different token.

Three changes:

- `doctor` now tests **listing buckets** and **reading inside the configured
  path** as separate steps. On R2 those are different permissions, and testing
  them separately isolates a write-only token in one command instead of leaving
  the operator to guess between "wrong path" and "wrong key".
- The 403 guidance is reordered: token permission first, then bucket scope, then
  the name. The name check stays, because R2 returns 403 rather than 404 for a
  bucket a token cannot see and a typo really is indistinguishable from bad keys
  — but it is no longer presented as the likely answer.
- The setup prompt already said "Object Read & Write" and it was buried
  mid-paragraph inside advice about denying delete. It is now its own
  highlighted block stating that **Object Write alone looks sufficient and is
  not**, with the symptom named: uploads succeed, verification fails, and the
  report reads "the backup is not off-VM" while every credential is correct.

Worth recording as a diagnostic lesson rather than just a fix: the previous
advice was reasoned from the error code alone. One screenshot of the actual
bucket eliminated two of three hypotheses in a second. When a remote service is
involved, looking at the remote beats reasoning about it.

---

## 2026.08.12x — A comment expanded a variable and destroyed the ruleset

The expansion-order fix worked — the "unexpected ct" error is gone. A different
one replaced it, from the same root misunderstanding, and nft printed the
evidence directly:

    ip saddr 10.89.10.0/24 tcp dport { 25, 465, 587 } ct state new counter drop, six lines later in the chain), so

That is a firewall rule with the tail of one of my own comments welded to it. I
had written, inside the multi-line `EGRESS_PROXY_FORWARD="..."` assignment:

    # this block (as ${SMTP_RATE_LIMIT}, six lines later in the chain), so

**A `#` inside a double-quoted string is not a comment.** The shell never parses
it as one, so `${SMTP_RATE_LIMIT}` expanded — pasting an entire rule block into
the middle of explanatory prose. Two such comments existed; both did it. nft
rejected the file and the VM booted with no firewall again.

This is the THIRD time this exact class has struck: first a backtick running
`wp-mail.sh` on the Proxmox host, then this twice. Each time the mechanism is
identical and the surface looks different, because prose is not where anyone
looks for code.

**The good news, and it is real: the production blocker worked.** Last release
this same failure reported "INSTALL COMPLETED". This time it refused to certify
the VM and said plainly that everything reporting "enabled" was describing
rules not in the kernel. The fix from 2026.08.12v did its job on its first
outing.

**The check now covers variable expansion, not just backticks.** The earlier
extension scanned for backticks using a block regex, which missed these
entirely: the assignments contain escaped quotes and run to a hundred lines, so
the regex never matched them. It now tracks quote state line by line — slower
and correct — and flags `${VAR}`, `$VAR` and backticks in any comment inside a
quoted string. Verified retroactively against the exact line.

**The R2 403 diagnosis was wrong, and the operator's note is why.** They wrote
"I am copy/pasting the exact credentials that has worked before", and the
previous guidance sent them straight to the credentials. Cloudflare R2 returns
**403, not 404, for a bucket the token cannot see** — it will not confirm
whether a bucket exists to an unauthorised caller. So correct keys plus a
mistyped bucket name produce the identical error to bad keys.

`wasp-offsite-backup.sh doctor` now says so, in order: check the bucket name
character by character first, then the token's bucket scope, then Read vs
Read+Write. It also notes that a 403 on **HeadObject** specifically means the
upload may have succeeded and only the size verification was refused — so the
dashboard is worth checking before assuming nothing was written.

---

## 2026.08.12w — Proving CrowdSec actually blocks, not that it started

Reported from the console: 1 log processor, **0 remediation components**, no
active remediation visible — while the install had verified "Bouncer connected
to LAPI". Both statements can be true at once, and neither answers the question
that matters.

CrowdSec's own docs are clear about the split: the Security Engine detects and
the Local API issues decisions, but **enforcement is done by the Remediation
Component pulling those decisions and writing them to the firewall**. The
console is a dashboard reflecting what the enrolled engine last reported; it
syncs periodically and can lag. Enforcement is local. A console showing zero
components and a VM that blocks correctly is a real combination, and so is the
reverse — CrowdSec publishes a troubleshooting page for a Security Engine with
registered-but-inactive components precisely because "it appears in the console"
is not proof either.

So neither source was worth trusting, and the install's own check —
"cs-firewall-bouncer service running" — proves only that a service started.

**`wp-hardening.sh crowdsec-doctor` walks the whole chain and then tests it for
real.** Six inspections (engine running, LAPI answering, bouncer registered,
service running, last_pull recent, the crowdsec nftables set present), then the
step that actually settles it: it adds a genuine ban for `192.0.2.222`
— TEST-NET-1, RFC 5737, never routable — waits up to twenty seconds for it to
appear in `nft list ruleset`, reports how long it took, and removes it again.

If that passes, remediation works whatever the console says, and the tool says
so in those words. If it fails, the message is the one that matters: detection
may be working and nothing is being blocked.

It is on the Security menu and is now step ten of the commission check, because
"are attackers actually being blocked" belongs in the same pass as "does the
site come up".

The `last_pull` check is included specifically because CrowdSec flags
registered-but-inactive components after 24 hours — a bouncer that registered
once and never pulled again looks healthy in a service listing and enforces
nothing.

---

## 2026.08.12v — The VM had no firewall at all

The most serious defect in this series, and I introduced it two releases ago.

    /etc/nftables.nft:110:70-71: Error: syntax error, unexpected ct

`SMTP_RATE_LIMIT` is built at line 99. `_SMTP_PORTS`, `_SMTP_RATE` and
`_SMTP_BURST` were not assigned until line 290. Shell expands at assignment
time, so all three were EMPTY and the generated rule read:

    ip saddr 10.89.10.0/24 ... tcp dport  ct state new limit rate  burst  packets

nft rejected that and, correctly, **refused the entire file**. The VM came up
with no filter table: no L1 packet filter, no admin-IP restriction, no egress
boundary, nothing. `wasp-egress test` reported "the boundary is NOT holding",
which was true in the most literal sense available — there was no boundary.

This is the same ordering trap as two releases ago, from the opposite
direction. Then the consumer ran before the definition and the rule silently
vanished, breaking mail. Fixing that, I moved the definition up — above its own
dependencies. Both times the file passed `bash -n`, because both times the
shell syntax was perfectly valid and only the generated artifact was wrong.

**Worse than the bug: the install reported success.** The syntax pre-check
caught the error and printed it, then the install continued and finished with
"INSTALL COMPLETED". Every fail-closed control here blocks production —
unverified signatures, a dead Squid, MFA that cannot enrol — except the one
whose failure means there is no perimeter at all. That was an oversight, not a
decision. A ruleset that fails to check OR fails to load now writes a
PRODUCTION-BLOCKER stating plainly that everything else reporting "enabled" is
describing rules that are not in the kernel.

**New check: `check-expansion-order.py`.** It finds multi-line double-quoted
assignments — the shape used to build nftables and Apache fragments — collects
the `${VAR}` references inside them, and fails if any is assigned later in the
same file. Verified retroactively: restoring the tunables to their old position
makes it name all three variables and both line numbers.

That check is the real deliverable here. This class has now cost two releases
and produced, in turn, a site that could not send mail and a site with no
firewall — and neither was visible to `bash -n`, to the check suite, or to a
careful read. It was visible in the generated file, which is exactly what the
check now reads.

**Also in this log, and now correctly diagnosable:** the off-site push fails
with `S3 HeadObject 403 Forbidden`. That is the credentials or the bucket
policy, not the platform — and it is visible at all because of the error
surfacing added in 2026.08.12o. `wasp-offsite-backup.sh doctor` will name which
of the three causes it is.

---

## 2026.08.12u — A comment that wasn't a comment

Every install of 2026.08.12t printed, twice:

    lib/03-dynamic-configs.sh: line 162: wp-mail.sh: command not found

I introduced it in the previous release. Explaining the SMTP fix, I wrote inside
the multi-line `EGRESS_PROXY_FORWARD="..."` assignment:

    # symptom was `wp-mail.sh doctor` reporting

That is a double-quoted shell string. **A `#` inside one is not a comment** —
the shell never parses it as such; it is just text. And backticks in text are
still command substitution, so bash dutifully tried to run `wp-mail.sh` on the
PROXMOX HOST, where it has never existed.

Harmless in effect: the substitution produced an empty string and the ruleset
was built correctly. The SMTP destination pinning from that release worked, and
the log confirms it — `SMTP egress pinned to mail.ironveil.systems
(65.108.150.44)`. But an error on every single install is not something to
tolerate, and it was one small change away from being genuinely damaging: a
backtick around something that DOES exist on the host would have executed it as
root, mid-install, with no one intending it.

**The existing check should have caught this and did not.**
`check-heredoc-backticks.py` was written after this exact class bit before, but
it only inspected heredoc bodies. Quoted assignments were outside its scope, so
prose inside one was unexamined. It now scans both, reports which context it
found the backtick in, and gives the right fix for each. Verified retroactively:
restoring the line makes it fail naming the file, the line and the command.

The lesson generalises past shell. **Prose written for a human reader is exactly
where this lands**, because nobody proofreads a comment as if it were code — and
inside a quoted string, that is precisely what it is. The habit worth keeping is
to use 'single quotes' around a command name in explanatory text and reserve
backticks for markdown, where they are inert.

---

## 2026.08.12t — Deferring the boot race honestly, and writing for strangers

The boot-ordering race stays deferred at the operator's call, which is the right
decision: `wp-container` waits for MariaDB to have STARTED rather than to be
READY, and for someone running a dozen installs by hand that is a recognisable
twenty-second wait, not a fault.

**But the calculus changes now that this is public.** For a stranger who found it
on GitHub or Gitea, their first reboot shows "Error establishing a database
connection" on a site they just built, and the reasonable conclusion is that the
project is broken. That is the whole first impression, spent on a race that
resolves itself. A public project is judged by its worst thirty seconds.

So the cost of not fixing it is adoption rather than downtime — and the honest
mitigation until it IS fixed is to say so plainly, in the two places someone
would meet it:

- The completion banner now sets the expectation BEFORE the first reboot: the
  message is expected for ~30 seconds, MariaDB is still starting, reload after a
  minute, only investigate past five.
- SUPPORT-RUNBOOK's Tier 0 "website looks down" section now names that exact
  string, so nobody escalates a self-clearing condition.

Cheap, no risk to boot ordering, and it removes the "looks broken" failure
without pretending the race is gone. The TODO entry records that reasoning
rather than just the symptom.

**A "Before you use this" section in the README**, because a project serving a
dozen client sites while being publicly installable owes strangers the context
its author already has:

- Who it is built for — one MSP operator who knows the stack, which is the
  assumption behind every prompt and every default.
- What is proven on hardware versus what has a tool and a documented drill but
  needs running yourself. Off-site restore is named specifically.
- What you are taking on: this says no to things. Production disables plugin
  installs from wp-admin, blocks PHP shell functions, restricts egress, and
  refuses an unverified install. Each has a toggle and a stated reason. If you
  want a platform that gets out of your way, this is the wrong one.
- That `TODO.md` is worth reading before deciding, and that a stale entry
  claiming a closed gap is treated as a defect.
- No support commitment. MIT and public because it may be useful, not because
  there is a contract behind it.

Writing that down is not modesty. An operator who installs this expecting
something it is not will find the difference at the worst moment, and the
CHANGELOG is already a record of how much of this was learned the hard way.

---

## 2026.08.12s — Key custody written down, and a stale TODO closed

Two of the easiest remaining items, picked deliberately over the harder ones
because value-per-effort matters more than difficulty when a deadline is close.

**`docs/KEY-CUSTODY.md`.** Every secret this platform creates: where it lives,
what breaks if it is lost, and blanks to fill in per client. Pure documentation,
no code, no risk — and the highest-value item left on the list.

The reason it earns that: every other risk here is recoverable. A broken VM
rebuilds, a compromised site restores, a bad firewall re-runs. **The age backup
key is the only failure with no remedy** — lose it and every encrypted backup is
permanently unreadable, not difficult but impossible. And it is a filing problem
rather than a technical one: the private half is deliberately NOT stored on the
VM, because an attacker who reached the VM could otherwise decrypt the backups it
had just made. That design decision is precisely what makes it a custody
question.

The document draws the distinction that matters and is easy to blur: losing the
object-storage credentials means you cannot REACH the backups (a support
ticket); losing the age key means you cannot READ them (unrecoverable). It also
ends with the question worth asking out loud — if you were unavailable for a
month, could a colleague restore a client's site? If the answer depends on
something only you know, the document is not finished.

**A stale TODO closed: the heartbeat was already built.** `wp-notify.sh
--heartbeat` and `--heartbeat-url` are implemented, documented and on the cron
schedule, while TODO.md still listed external reachability as an open gap.

Worth recording as its own small lesson, because it cost marks in an external
evaluation: **a stale TODO claiming a gap you have already closed is worse than
one naming a real gap.** A reviewer reads it and marks you down for work that is
done. Verify before writing "not addressed" — the same discipline this project
applies to code claims applies to its own roadmap.

Deliberately NOT started, and worth naming so the choice is visible: TLS expiry
monitoring needs an off-box vantage point, the single slug-rewrite generator is a
refactor through the login path, and candidate DB isolation from the latest
evaluation is real design work. None of those is a good idea at this hour.

---

## 2026.08.12r — WordPress 7.0.4 (Author+ RCE), and SMTP is destination-pinned

Two independent evaluations of 2026.08.12q. Both led with the same thing, and
both were right.

**SECURITY — the default image was one release behind, again.** WordPress 7.0.4
shipped 2026-08-12, six days after 7.0.3, fixing **CVE-2026-65640** (CVSS 8.8):
an authenticated Author+ remote code execution via malicious file upload where
ImageMagick delegates to Ghostscript. ImageMagick identifies a file by its
CONTENT, not its extension; WordPress trusted the extension, so a
`holiday.png` that is really PostScript became code execution. Affects 4.7.0
through 7.0.3.

Exposure is conditional — it needs both Imagick and Ghostscript present, and an
account with `upload_files`, meaning Author or above. Neither condition makes it
skippable: WordPress backported the fix to the 4.7 branch and states that only
the most recent release is supported. Updated everywhere.

Worth drawing out, because it cuts against this platform's emphasis: **this CVE
is about the Author role, not the administrator.** Nearly everything here — the
login slug, the IP restriction, MFA, DISALLOW_FILE_MODS — protects the admin. A
client's guest contributors with upload rights are a surface this platform does
almost nothing about, and that is now noted in the code.

**SMTP egress is destination-restricted, not just rate-limited.** The top MAJOR
in both evaluations, and a gap I had written into the config myself one release
earlier while fixing the rule ordering: thirty connections an hour stops bulk
exfiltration but does nothing to stop a compromised WordPress talking to the
ATTACKER's mail server on 587. The relay is now resolved at install and the rule
pinned to its addresses.

The limits are stated rather than glossed: it resolves once, so a hosted relay
that changes IP will stop delivering until re-pinned — hence the new
`wp-hardening.sh smtp-repin`, which re-resolves and reloads with a
validate-before-load guard. And it degrades to the old port-only rule with a
WARNING when the relay cannot be resolved, because silently breaking a client's
password resets to close a theoretical channel is the wrong trade to make on
their behalf. A relay on shared infrastructure resolves to shared addresses, so
pinning buys less there — it still removes "any host on the internet".

**README advertised a WordPress version three security releases stale.** It said
`6.9.4-php8.3-apache` while the installer pinned 7.0.3 — across a login-page XSS
and an Author+ RCE. The version had been corrected in code each time and the
documentation had not. That is worse than an old number: a reader judging whether
this platform is current reads the README, not `install-wordpress.sh`.

**New check: `check-version-claims.py`** reads the tag the installer actually
pins and fails if any document states a different one, with the changelog
exempt as append-only history. It immediately found a second instance in
ARCHITECTURE.md that I would have missed by hand, which is the whole argument
for the check existing rather than a promise to be careful.

---

## 2026.08.12q — The egress proxy silently broke all outbound mail

Two findings from one line of diagnostic output the operator pointed at. The
first is the most serious functional defect in this series.

**`TCP 587: UNREACHABLE (Connection timed out)` — enabling the egress proxy
disabled email entirely.** The operator's instinct that this was egress-related
was right; it was mail rather than backups.

nftables is first-match-wins. The egress-proxy block ends with:

    ip saddr 10.89.10.0/24 counter drop

and the SMTP allow rule was expanded SIX LINES LATER in the same chain. It was
therefore never reached. Every outbound connection from the WordPress container
that was not to Squid or the resolver was dropped, including submission on 587.
Password resets, order confirmations, admin notifications, malware alerts — all
of it, silently, on every install with `EGRESS_PROXY=1`. Every other mail check
passed: config present, mu-plugin loaded, DNS resolving, credentials correct.
Only the one line that actually tried to open the socket disagreed.

Fixed by moving the SMTP rules INSIDE the egress block, ahead of its own drop.
That required moving the definition above its use as well — expanded where it
was, `${SMTP_RATE_LIMIT}` resolved to an empty string and the rule vanished,
which is the same failure wearing a different hat. Verified rendered in both
proxy-on and proxy-off states, appearing exactly once in each: expanding it
twice would duplicate the rules and halve the effective rate limit.

The honest framing is now in the config: mail cannot go through Squid, because
Squid is an HTTP proxy and speaks nothing else. Submission needs its own hole,
so the egress boundary has one outbound TCP path that is not
destination-filtered. The rate limit — 30 new connections/hour, burst 10 — is
what keeps that from being a bulk exfiltration channel: ample for a WordPress
site, useless for moving a database.

**`mu-plugin: MISSING` while another tool reported it installed.** Both check
the identical path, so they could not legitimately disagree — and the
explanation was that `validate-wordpress.sh` silently REINSTALLS it. The
WordPress image's entrypoint extracts core into the docroot when index.php is
absent, which is exactly the state when stage 06 writes these files moments
before the container's first start, and that extraction brings its own
wp-content which displaces them.

So mail worked on installs where validate happened to run first, and not
otherwise. Relying on a later tool to repair this is not a design, it is a
coincidence that happened to hold. The mu-plugins are now re-asserted
idempotently at the first moment the docroot is settled — after WordPress is
confirmed healthy — with MFA placeholder substitution repeated, and a warning
when a re-install was actually needed so the condition is visible rather than
papered over.

---

## 2026.08.12p — Squid is not the offsite problem, and now the VM can say so

The operator asked whether Squid could be blocking the off-VM backup, and
whether that path bypasses it. A fair question that nothing on the box could
answer, which is itself the defect.

**It does not go through Squid.** The egress-proxy rule matches
`ip saddr 10.89.10.0/24` in the FORWARD chain — the CONTAINER subnet. `rclone`
and `msmtp` run on the HOST as root, so they traverse the OUTPUT chain instead
and never meet that rule. The destination does not need to be in the Squid
allowlist, which is why `.r2.cloudflarestorage.com` is absent and does not need
adding. The host port filter IS enabled on this install, but 443 and 587 are
both in the permitted set, so neither is blocked there either.

So the offsite failure is a genuine rclone-level problem: credentials, bucket
name, or reachability. "It worked previously" is consistent with that — this is
a fresh VM with a freshly entered secret key, not the same configuration that
worked before, so it is a new typo rather than a regression.

**New: `wasp-offsite-backup.sh doctor`.** Answers the question in one command,
in the order it actually arises: does the proxy apply (no, with the reason), can
rclone reach and list the remote, what did the last push say, and what is
actually stored there now. When rclone fails it prints rclone's own words and
explains how to read them, because the three causes are indistinguishable from
outside and completely different to fix:

    403 / SignatureDoesNotMatch  -> the secret key is wrong or empty
    404 / NoSuchBucket           -> the bucket name is wrong
    dial tcp / timeout           -> genuinely a network problem

On the menu under Backup, and both the self-test failure and `status` now point
at it. An operator should not have to reason about which nftables chain applies
to work out why a backup is missing.

**A cosmetic SMTP bug that undermined confidence in a correct config.** The
install summary printed
`SMTP: contact@rothitguy.pro@mail.ironveil.systems:587` — a double `@`, because
the line joined `${SMTP_USER}@${SMTP_HOST}` and the username is itself an email
address. The msmtp config was correct throughout (user and host are separate
keys, and `wp-mail.sh doctor` passes every check). But a summary that looks
malformed makes an operator distrust the thing it is summarising, which is how a
working relay gets "fixed". Now reads `contact@rothitguy.pro via
mail.ironveil.systems:587`.

---

## 2026.08.12o — Local restore PROVEN on hardware; offsite push failure was being swallowed

The best run so far, and it produced the single result this project has been
working toward for weeks.

**The local restore drill passed end to end, on real hardware, with real data:**

    [PASS] Archive passes gzip integrity
    [PASS] Scratch database is running
    [PASS] Archive restored without error
    [PASS] Restored database has 12 tables
    [PASS] siteurl present in restored data: https://test.rothitguy.pro
    [PASS] Restored users table has 1 user(s)
    [PASS] Restored row counts are consistent with production (6 vs 6)
    [PASS] Scratch instance destroyed

That is a backup taken from a live site, restored into a throwaway database, and
verified to contain the actual content — 12 tables, the real siteurl, the real
user, six posts matching production. Not "the archive is valid gzip". Recovery,
demonstrated. Every previous run failed somewhere in that chain.

The MFA blocker is now the EXPECTED one: it states that the plugin cannot install
until WordPress setup is complete, that a deferred installer will handle it
within ten minutes, and that it will clear itself. Working as designed.

**The one failure was offsite, and the reason had been swallowed by a bug.**
`wp-db-backup.sh` pushes to the remote immediately after each backup. That push
failed. The block meant to report it captured the output to `"$_OFFLOG"` — a
`mktemp` path — and then read from a hardcoded `/tmp/.offsite.log`. Two
different files. So the error was captured and then read from an empty path,
logging nothing. The operator saw "Newest backup is NOT present off-VM" and
"No remote backup object found to drill" with the cause nowhere at all.

Fixed, and the reason is now persisted rather than only logged:

- The push error is written to `/etc/wp-install/offsite-last-error` (0600), so
  it survives syslog rotation and is in the same place as the complaint.
- `wasp-offsite-backup.sh status` leads with it, and lists the three usual
  causes in order of likelihood: a mistyped or empty secret access key, a
  bucket name typo, a token not scoped to write.
- `wasp-selftest.sh` prints it under the FAIL instead of only the symptom, and
  says so explicitly when no failure was recorded — because that means no push
  ever ran, which needs a different action.
- `wp-db-backup.sh` now says it on stderr too, for anyone running it by hand.

This is the fourth instance in this series of a failure being captured and then
discarded before anyone could read it. The pattern is always the same shape: the
code knows what went wrong and throws it away one line later.

---

## 2026.08.12n — File integrity: checksums here, FIM to Wazuh

Closes the last open finding from the external evaluation, and splits the work
where it belongs: WordPress.org checksums verify what WordPress.org publishes,
and a SIEM handles everything else.

**`wp-plugins.sh verify`** compares core and plugin files against published
checksums, detecting a file modified since installation — the signature of a
backdoor injected through a vulnerable plugin, which is how most WordPress
compromises persist. Weekly (Monday 04:30) and step nine of the commission
check.

**It does not trust wp-cli's exit code.** Documented behaviour, confirmed in a
report published four days ago: `wp plugin verify-checksums --all` can print
"Verified 2 of 3 plugins (1 skipped)" and still exit 0, because a plugin with
no checksum on WordPress.org is skipped rather than failed — true of every
commercial and bespoke plugin. A caller trusting the exit status sees success
while a plugin went unchecked. This project has been bitten by exactly that
shape three times now (the pipeline that masked a failed install, the report
that claimed a plugin was active, the commission check that hid its own
evidence), so the pattern was recognisable.

Three states are reported separately because they mean different things:
VERIFIED, MODIFIED (the finding), and SKIPPED (expected for Divi and anything
bespoke — not a failure, but those files are outside this control).

**The primary test is arithmetic, not phrasing.** If
`total − verified − skipped > 0`, something was checked and failed, and that is
treated as a finding even when no message matched. wp-cli's wording changes
between releases; grepping for "doesn't verify" is a useful hint and a poor
primary test. Verified against four count combinations including the exact
"2 of 3 (1 skipped)" case.

**Wazuh integration is the log format, not an agent script.** Every outcome goes
to syslog tagged `wasp-integrity` in key=value form at a severity matching its
meaning — `auth.crit` for FAIL, `auth.notice` for SKIP, `auth.info` for PASS:

    wasp_integrity result=FAIL component=core reason=checksum_mismatch
    wasp_integrity result=SKIP component=plugins reason=no_published_checksum count=2

A decoder matching `wasp_integrity` and alerting on `result=FAIL` is the whole
integration. The shape is documented as an interface so it is not casually
changed.

The SKIP line is the one worth wiring deliberately: it names the files this
control cannot cover, which is exactly where Wazuh's own FIM should point.
Checksums cover what WordPress.org publishes; FIM covers the commercial theme,
the bespoke plugin, and the uploads directory. Stating that boundary is more
useful than pretending one tool does both.

---

## 2026.08.12m — CIS gap analysis: PHP shell functions were never blocked

Checked WASP against current hardening standards rather than against my own
assumptions. The useful finding first: **CIS publishes no WordPress benchmark**
and deliberately does not — their position is that WordPress is a CMS running
on infrastructure, and if the OS, web server, PHP runtime and database are
hardened, WordPress inherits that. That is exactly the shape of this project,
which is a reassuring result: the architecture is aligned with where the
standards bodies think the work belongs, not with the plugin-shaped hardening
most WordPress advice offers.

Against CIS Level 1 items specifically, WASP already covers directory listing
disabled, TRACE/TRACK blocked, server tokens minimised, `expose_php = Off`,
`allow_url_include = Off`, restrictive file ownership, and a segmented
database. One gap was real and significant.

**`disable_functions` was not set.** PHP could call `system()`, `shell_exec()`,
`exec()` and `proc_open()`. Nearly every off-the-shelf PHP webshell — c99, r57,
WSO and the hundreds of variants dropped through a vulnerable plugin — reaches
for one of those in its first few lines. Blocking them does not stop a
determined attacker writing a bespoke shell, but it breaks the commodity ones
outright, and commodity is what actually lands on a WordPress site. This is
arguably the highest-value single line in the PHP config, and it was missing
while considerably more exotic controls were present.

Now set by default, with `proc_open`, `popen`, `pcntl_exec` and `dl` included
because they are the usual fallbacks once `system()` is gone — leaving them is
most of the way to leaving all of it.

WordPress core needs none of these. Some plugins do: image optimisers that shell
out to `jpegoptim`, backup plugins that call `mysqldump` directly, server-status
plugins. So it is a toggle, `wp-hardening.sh enable|disable php-exec`, in the
menu, with the honest framing that turning it off restores the exact capability
commodity webshells depend on — and the suggestion that a plugin needing shell
access is usually replaceable with one that does the same job in PHP.

**A bug in the toggle, caught before shipping.** The first version ran `sed`
inside the container against `/usr/local/etc/php/conf.d/security.ini`. Two
things wrong: the file is mounted there as `wp-security.ini`, and it is mounted
READ-ONLY. The toggle would have reported success while changing nothing —
the worst kind of security control, one that lies about its own state. It now
edits the host file and restarts the container, verified to round-trip.

---

## 2026.08.12l — Commercial theme installs, and a pre-review sweep

**`wp-plugins.sh install-file <zip>`** — for Divi, Elementor Pro, or a client's
bespoke plugin: anything not in the WordPress.org directory. It takes a LOCAL
file only, never a URL, because `install <slug>` exists precisely so that its
source is always the official directory over TLS and accepting a URL would
collapse that into "download and run anything". Here the trust decision is made
off-box by a human at `scp` time. `--sha256` verifies before installing;
without it the hash is recorded so what was installed can be compared later
against what the vendor shipped. Detects theme vs plugin from the archive, logs
every install, and is in `wasp-menu` → Security.

On the question of committing the .zip to a repository: don't. Divi's PHP is
GPLv2 so redistribution is lawful, but it freezes the theme at one version
while the vendor ships security fixes, adds tens of megabytes to git history
forever, does not save the licensing step (each site still needs its own vendor
API key), and puts a commercial product under your name — the GPL covers code,
not trademarks. All four documented in the code and the README.

**A disclosure bug in that feature, found and fixed before it shipped.** The
first version staged the zip in `wp-content/upgrade/` so wp-cli could reach it.
That directory is inside the web root. Only `wp-content/uploads` is protected
here, and `.zip` is blocked by the 8G ruleset — which is a TOGGLE. On a VM with
8G disabled, a commercial theme or a client's bespoke plugin was downloadable by
anyone who guessed the filename during the install window. Now the file is
mounted read-only into the wp-cli container at `/tmp`, so nothing is ever
written under the docroot.

**And a word-splitting bug in the fix.** The mount argument expands unquoted
(podman needs the flag and value as separate words), so a filename containing a
space or semicolon split into garbage arguments. Not shell injection — nothing
re-evaluates the value — but a broken mount and a baffling error. The path
charset is now constrained.

**A note for external reviewers, because this WILL be flagged.** Several
commands read `-p"$MARIADB_ROOT_PASSWORD"`, which looks like a credential on a
command line. It is not: the string is single-quoted, so the host shell never
expands it — the variable resolves inside the container from that container's
own environment, and the password never touches the host's argv. The obvious
"fix", `podman exec -e MYSQL_PWD=...`, is strictly worse: it puts the credential
in the HOST's argv where any local user can read it from `/proc`. That reasoning
is now recorded at the call site so nobody improves it into a vulnerability.

**Adding that note tripped one of this project's own checks**, which is worth
recording: the comment landed inside a line continuation, which would have
truncated the backup command. `check-line-continuation.py` caught it
immediately. A check written after an earlier bug catching a new one in the act
is the whole argument for writing them.

**Sweep results.** All 17 checks clean. Spelling checked with codespell across
every document and script — the four hits (`covert channel`, `ans`, `iif`,
`pre-emptively`) are all correct as written. No overclaiming introduced, no
world-readable secrets, no leftover TODO/FIXME in shipped code, 79 internal doc
links resolving, all mermaid diagrams balanced.

---

## 2026.08.12k — Page-builder domains are chosen, not shipped

The previous release added nine builder licence domains to the runtime
allowlist. That was backwards, and the operator caught it immediately: this
file is the list of destinations a COMPROMISED WordPress may still reach, so
shipping Elementor's licence server to a site running Divi is pure surface for
no benefit. Nine entries, eight of them useless on any given site.

They are now selected at install. The prompt only appears when the egress proxy
is enabled — without it the allowlist is not enforcing anything and the
question has no consequence — and it says plainly to pick only what the site
will actually run, with the reason: each entry is somewhere a compromised
WordPress may reach.

The shipped allowlist is back to ten entries, all of which every install
genuinely needs. The builder section remains in the file as a comment
explaining why it is empty and how to add one later, so the next person does
not assume it was an oversight.

Selections are validated before they are written: anything containing a scheme,
a path or a space is skipped with a warning, because this file feeds a
`dstdomain` ACL and one malformed line makes Squid reject the entire list —
the failure mode that cost several cycles earlier in this series. The parser
accepts commas or spaces, ignores blanks, and warns on numbers that are not on
the menu.

Also added to the pre-install requirements list, since knowing which builder a
client uses is exactly the kind of thing worth checking before starting rather
than three prompts in.

---

## 2026.08.12j — Theme upload restored, page builders allowlisted, mu-plugins explained

Post-setup feedback from the live site. Three of the four are addressed; the
fourth needs evidence I do not have.

**"I do not see the theme upload section" — that was my change.**
`DISALLOW_FILE_MODS` is set automatically under
`DEPLOYMENT_PROFILE=production` (added two releases ago on an external
evaluation's recommendation), and it removes Plugins → Add New, Appearance →
Themes → Add New, and the upload form entirely. That is the intent — a hijacked
admin session cannot install arbitrary PHP — but it also blocks an operator
uploading a commercial theme, which is a normal thing to need to do. I shipped
the restriction without a way to lift it.

Now a toggle, exactly as requested, alongside the other hardening switches:

    doas wp-hardening.sh disable file-mods    # allow uploads
    doas wp-hardening.sh enable  file-mods    # restore the block

Both are in `wasp-menu` → Security, with the "allow" direction marked
destructive so it asks for confirmation. The disable path states the trade
plainly: while it is off, anyone with an admin session — including a stolen one
— can install arbitrary PHP through the upload form. Turn it back on when the
upload is done.

**Page-builder licence domains are allowlisted.** A paid theme that installs
but cannot reach its licence server never receives updates, which for a page
builder means it silently stops getting security fixes. Verified against each
vendor's own documentation rather than guessed: Elementor activates against
`my.elementor.com` with licence/api subdomains (their docs say to allow
outbound HTTPS to it at the firewall), and Divi validates through Elegant
Themes. Added `.elementor.com` and `.elegantthemes.com` plus seven common
builders, in a clearly-marked section with the instruction to trim it — every
entry is a destination a compromised WordPress may reach, and a builder you do
not run is pure surface.

**The Must-Use Plugins descriptions are rewritten.** WordPress shows only
Plugin Name, Description, Version and Author on that screen; the rest of the
file's documentation is invisible there. Each description now stands alone,
says what the plugin does AND what breaks if the file is deleted, and is
credited to RothITguy. That last part matters more than vanity: an mu-plugin
cannot be deactivated from the UI, so the only way to remove one is to delete
the file, and anyone about to do that should know whether they are switching
off a nicety or locking themselves out. The login-slug description says
outright that deleting it does not restore /wp-login.php — Apache still blocks
that path — so it locks everyone out.

**The block-editor drag-and-drop problem is NOT diagnosed.** I checked the
candidates and ruled out the obvious ones: the standard WordPress rewrite block
is present so `/wp-json/` routes, Apache blocks only CONNECT/DEBUG/MOVE/TRACE/
TRACK so REST writes are allowed, the wp-admin IP restriction covers
admin-ajax but the operator is reaching wp-admin fine, and the MFA REST gate
only applies to unenrolled admins past grace. None of those explains it, and
guessing further would repeat the mistake that cost two cycles on the egress
issue. What would settle it is the browser console output on that page, or
`/wp-json/wp/v2/types` fetched from the VM.

---

## 2026.08.12i — Every suggested command now works when pasted

Reported from a live install. The tool printed a diagnostic to run:

    nft list ruleset | grep -A6 'wp-front egress'

Pasted, it returned `Operation not permitted (you must be root)`. Root SSH is
disabled on this platform by design, so an admin is NEVER root and every
root-requiring command needs `doas`. A suggestion that fails on paste is a
small betrayal of trust in every other suggestion the tool makes, and it lands
at the worst moment — when someone is following instructions precisely because
something has already gone wrong.

**32 commands across 9 files were missing it**, including the diagnostics
printed by `update.sh` when a container swap fails, the recovery commands in
`wp-db-backup.sh`, and the rollback instructions for WordPress, MariaDB and
CrowdSec.

**The compound case was worse than the simple one.** Five lines read like:

    doas podman rename wordpress-old wordpress && podman start wordpress

That half-works. The rename succeeds, the start fails with a permission error,
and the operator is left in a state neither they nor the message anticipated —
mid-rollback, with a renamed container and nothing running. Every segment of a
chain is now prefixed, not just the first.

**New check: `check-doas-prefix.py`.** It flags any root-requiring binary
suggested to the operator without `doas`, including after `&&`, `;` and `||`.
Getting it precise took two rounds of false positives, both worth recording:
a conditional that RUNS a command (`ask_yn "..." && { apk update; }`) is not a
suggestion, and neither is a crontab line being written for root. Both are now
regression fixtures. Verified retroactively — restoring the exact `nft` line
from the report makes it fail.

---

## 2026.08.12h — Five installer-UX corrections from operator notes

All five written down while sitting through a real install, which is the only
place most of these are visible.

**A requirements list before the first prompt.** You could get several prompts
deep before discovering you needed an account you did not have. The banner now
lists what is required, what is optional with the URL to get it, and the honest
note that every optional item can be added later but each one skipped is a
control not running. Plus a time estimate.

**The site-title prompt is gone.** It claimed to save retyping in the browser
wizard. Nothing ever applied it — WordPress asked again anyway, so it was pure
duplicate typing. The reported question was "what is the point if I have to
retype that during WordPress setup?", and there was no good answer.

**The admin-email prompt was mislabeled, not redundant.** It is not the
WordPress admin email; it is where THE VM sends its own alerts — backup
failures, malware findings, the heartbeat — and it must work when WordPress is
down, which is why it is host-side. For an MSP it is usually the operator's
address, not the client's. Relabeled and explained, since the confusion was
caused by the wording rather than the prompt existing.

**The two CrowdSec values now cross-reference each other.** The enrolment key
and the CTI key are ~380 lines apart in the prompt flow, which meant opening
the same console twice. Moving them risked breaking the flow; instead the first
prompt now says a second CrowdSec value is coming, names both console paths,
and says to copy both now. The second confirms it is the one that was
mentioned.

**The CTI quota figure was wrong, and CrowdSec's own docs are why.** The
installer said Community = 40/month. The operator's free Community account
reports 120. Checking: CrowdSec's CTI API Keys page says "Community Plan Free
Key - 40 / month", while their Premium Upgrade page lists "Community: 120 calls
/month". Both are CrowdSec's own current documentation and they contradict each
other. Default changed to 120, and the prompt now says plainly not to trust any
figure including this installer's — read it from the console, which is
authoritative for your account. It also explains why the number matters: the
budget is what stops enrichment burning a month's quota in one busy day.

**Wordfence 'both' — the reason it "kills it" is rate limiting.** Wordfence
limits by REQUEST, not bytes, so asking for two feeds in one run can get the
second refused with a 429. That was already mitigated (skip production when
scanner was refused; 60s gap otherwise), but the prompt sold 'both' as having
"no blind spot" without mentioning the cost. It now states the rate-limit
behaviour, recommends staying on scanner, and is numbered rather than requiring
a typed word.

---

## 2026.08.12g — MFA works on real hardware, and the Squid parse output is clean

**The chain closed.** On the live VM, with CONNECT added to the method
allowlist:

    Installing Two Factor (0.16.0)
    Downloading installation package from https://downloads.wordpress.org/...
    Plugin installed successfully.
    ✔  Installed two-factor
    ✔  Activated (verified)

HTTPS through the egress proxy works, the download completes, and the plugin is
active. `Activated (verified)` is the check added earlier reading the end state
rather than trusting an exit code — the second run correctly reported
`ℹ Already installed. ✔ Activated (verified)`, which is the idempotent path
working too.

That is admin MFA proven on hardware for the first time, after four releases of
chasing symptoms that all traced back to one missing word in an ACL.

**The parse output is now clean, which matters more than it sounds.** The
production fail-closed check runs `squid -k parse`, and that output carried two
warnings and an error on every single run:

- `ERROR: Directive 'dns_v4_first' is obsolete` — Squid 6 removed it. Deleted.
- `WARNING: empty ACL` for `threat-deny.txt` and `allowlist-maintenance.txt`,
  both legitimately empty on a fresh install. Seeded with
  `wasp-placeholder.invalid` (RFC 2606 reserved, can never resolve).
- `WARNING: HTTP requires the use of Via` — correct, and deliberate. `via off`
  stops Squid advertising itself to anything probing the egress path. Now
  documented in the config so nobody "fixes" it.

A config whose normal state is three complaints is a config where the fourth
one goes unnoticed. The CONNECT bug was found by reading Squid's log; that only
worked because someone was looking hard.

**Also fixed:** `podman restart squid` ended in SIGKILL every time, because
Squid's default `shutdown_lifetime` is 30 seconds and podman's stop timeout is
10. Nothing was corrupted, but SIGKILL can truncate the access log mid-line —
and the access log is what diagnosed this whole chain. Now
`shutdown_lifetime 5 seconds`.

**A bug caught before shipping:** seeding the maintenance allowlist would have
broken maintenance-mode detection, which tests for "any non-comment line" and
would have seen the placeholder and reported every VM as permanently in a
maintenance window. The detection, the expiry path and the status display now
all filter the placeholder explicitly. Both cases tested.

---

## 2026.08.12f — The actual root cause: Squid's method allowlist omitted CONNECT

The DNS fix in the previous release worked, and by working it exposed the real
problem. Squid's own access log, which the operator surfaced, named it exactly:

    TCP_DENIED/403 api.wordpress.org:443

`TCP_DENIED/403` means Squid RESOLVED the name and then refused it by policy —
so DNS was fixed, and something in the ACL chain was denying it.

**`acl allowed_methods method GET POST HEAD OPTIONS PUT` did not include
CONNECT.** Every HTTPS request through a forward proxy is a CONNECT. The
`http_access deny !allowed_methods` line sits at the top of the chain, so ALL
TLS traffic was denied there — long before the destination allowlist 60 lines
below was ever consulted. `.wordpress.org` being allowlisted was irrelevant;
nothing HTTPS ever got that far.

This single line explains the entire chain of symptoms across four releases:

  * the plugin install failing with "something may be wrong with WordPress.org"
  * `api.wordpress.org` appearing blocked despite being allowlisted
  * every deny-probe in the egress self-test "passing" — everything was denied
  * MFA never activating, because the plugin could never be fetched

CONNECT is not thereby unrestricted: `http_access deny CONNECT !SSL_ports`
immediately below confines it to port 443, which is the control that actually
matters — it prevents CONNECT being used to tunnel to arbitrary ports.

**`check-squid-acl.py` now catches this.** It parses method ACLs and their
`deny !acl` lines and fails if CONNECT is missing, because that configuration
is always wrong for a forward proxy and always silent. Verified retroactively:
restoring the original line makes it fail with the exact diagnosis.

**Also fixed, and it is my bug twice over:** the egress probe reported "no
response" while Squid's log showed a clean 403. PHP's `http://` stream wrapper
cannot perform a CONNECT tunnel, so probing an `https://` URL through a proxy
returns nothing regardless of policy. The probe now uses `http://`, which
traverses the same ACL chain (source, method, destination) — the thing under
test. That is the third time this probe has misreported, each time for a
different reason, and each time it sent the investigation somewhere useless.

---

## 2026.08.12e — MFA root cause: Squid could not resolve anything

Setup had been completed, a theme installed, and `wp-plugins.sh install
two-factor --activate` still failed. The output settled it:

    Warning: two-factor: An unexpected error occurred. Something may be wrong
    with WordPress.org or this server's configuration.
    Warning: The 'two-factor' plugin could not be found.

That is WordPress's own message, rendered through wp-cli — so wp-cli was
talking to a working WordPress, WordPress had its `WP_PROXY_HOST` constants,
and the request still could not complete. Independent confirmation that the
earlier egress failure was REAL and not the curl artifact of the previous
release.

**Squid had no working way to resolve names.** It inherited the container's
`/etc/resolv.conf`, which points at the podman gateway where aardvark-dns
listens. Aardvark resolves CONTAINER names; forwarding external names onward
depends on it being configured with upstreams and working. That link failed —
and the failure mode is genuinely nasty, because a proxy that cannot resolve
anything produces the exact same symptom as a proxy denying everything:

  * `api.wordpress.org` looked blocked by policy
  * every deny-probe "passed", because those also fail when nothing resolves
  * the egress self-test concluded "the boundary is NOT holding"
  * the plugin install blamed WordPress.org

All four of those were the same missing DNS answer wearing different clothes.
It also explains why the previous release's diagnosis stalled: I attributed the
whole thing to a missing `curl` binary, which was a real bug in the test but
not the reason the plugin failed.

**Fixed by naming the resolvers instead of inheriting them.** `squid.conf` now
carries `dns_nameservers`, substituted at provision with the servers the
operator chose at install (Quad9 by default), and the firewall opens
`10.89.10.2 → <each configured resolver>:53` — the specific addresses, not DNS
generally, so the tunnel this project deliberately closed stays closed. If the
placeholder is ever left unsubstituted, the install warns rather than shipping
a Squid that silently resolves nothing.

**Also fixed:** `update.sh status` reported "Digest pinning: enabled — 4/3
currently pinned". The denominator was hardcoded to three before Squid joined
the digest model. Arithmetic like that makes a reader distrust every other
number in the box.

---

## 2026.08.12d — Two false alarms, both in checks I added yesterday

The install completed and the fail-closed gate behaved correctly. Of the four
commission failures, **two were bugs in checks added in the last two releases**
— my own tooling reporting problems that did not exist. That is the failure
mode I have warned about repeatedly in this log, and it happened anyway.

**The core-version check read `1.2.0` and declared a mismatch.** WordPress's
`wp-includes/version.php` opens with a docblock containing `@since 1.2.0`
before it reaches `$wp_version = '7.0.3';`. My grep took the first
version-shaped string in the file. So a correctly-updated 7.0.3 site was
reported as serving 1.2.0 and failing validation — the exact opposite of the
bug the check was written to catch, and worse, because it would train an
operator to ignore a real mismatch. Now parses the `$wp_version` assignment
specifically, verified against a real version.php.

**The egress probe used `curl`, which is not in the WordPress image.** That
image is minimal — the same log says `(no netstat/ss in image)`. With curl
absent, `podman exec wordpress curl ...` produces nothing, the status comes
back empty, and the test reported `HTTP 000 — nothing answered` and
"The boundary is NOT holding" for a firewall that was working correctly.
(The `000000` in the output was a second bug in the same line: curl's
`%{http_code}` already prints `000` on failure, and my `|| echo 000` fallback
appended another.)

Replaced with a PHP probe. PHP is guaranteed present, and it is the better
test: it exercises the exact runtime and proxy path WordPress itself uses, so
a pass means the thing that matters works rather than that some tool in the
container could reach the internet.

**Not a bug: `podman logs squid` returning "no such container".** The
containers are rootful; that command was run without `doas`, so rootless
podman correctly reported an empty namespace. Squid was up throughout — the
same log shows `squid  Up 11 minutes` and a parsed policy.

The lesson is one this project keeps relearning from the other direction: a
check that fires wrongly is not a harmless false positive. It sends an
operator to investigate a working control during the week they are trying to
ship, and it erodes the trust that makes the checks useful at all. Both of
these shipped because they were verified against the CODE and not against a
real container.

---

## 2026.08.12c — `update.sh wp` never actually updated WordPress

Asked whether 7.0.3 could be digest-pinned or whether a patch was needed. The
answer to the first is yes and always was — the installer resolves the tag to a
digest with Skopeo at install time, so nothing needs hardcoding. Checking the
second uncovered something much worse.

**The official WordPress image copies core into the docroot ONLY when that
directory is empty.** On every later run it deliberately leaves it alone,
because it cannot know what you have changed there. This is documented upstream
behaviour, not a bug in the image.

WASP bind-mounts the docroot. So on any existing VM, `update.sh wp` pulled a new
digest, CVE-scanned it, booted a validation candidate, cut production over,
wrote pinned.env, printed a tick — and the site carried on serving **the
WordPress version extracted on first boot**. The image moved. WordPress did not.

The consequence is that this platform's central patching claim was false for
core, which is precisely where the CVEs that matter live. A VM would report
itself pinned to 7.0.3 while serving 7.0.2 and its pre-auth login-page XSS
(CVE-2026-64638, CVSS 8.9). Nothing anywhere would have contradicted that: the
tag was right, the digest was right, the scan was clean, and the version being
served was wrong.

**Fixed three ways.**

- `update.sh wp` now syncs core out of `/usr/src/wordpress` **inside the new
  image** after the cutover, excluding `wp-content` so themes, plugins, uploads
  and the mu-plugins survive. Taking the files from the verified image rather
  than downloading them from wordpress.org keeps the digest guarantee intact:
  what runs is what was scanned. It reports the before → after version, and
  applies any schema migration via wp-cli.
- `wp-plugins.sh core-version` reads the version out of `wp-includes/version.php`
  — the files actually being served — and compares it to the pinned tag,
  reporting a mismatch explicitly. Also on the Testing menu.
- `validate-wordpress.sh` now FAILS on that mismatch, with the honest wording:
  the site is serving the older version, so any CVE fixed in the newer release
  is still exploitable here.

The failure path matters too: if the sync cannot run, it says so on stderr and
tells the operator to verify by reading `version.php` rather than trusting the
tag. A silent partial update is what caused this.

This is the most consequential defect found in the whole series. Every other bug
broke something visibly. This one made a vulnerable system look patched.

---

## 2026.08.12b — Pre-production sweep: a live CVE on the login page, and missing credits

A full pass ahead of production: syntax, every bug class from this series, CVEs
on the shipped stack, documentation accuracy, and attribution.

**SECURITY — WordPress 7.0.2 was shipping with a known login-page CVE.**
WordPress 7.0.3 was released 2026-08-06 fixing 12 vulnerabilities, the most
serious being **CVE-2026-64638** (CVSS 8.9): a *pre-authentication reflected
XSS on the login page*, requiring no attacker privileges, which can lead to PHP
code execution via the plugin/theme editor if an administrator is phished into
clicking a crafted link.

That is precisely the surface this entire platform is built around. The custom
login slug, the wp-admin IP restriction and DISALLOW_FILE_MODS all reduce the
exposure — none of them is the fix. Updated to 7.0.3 everywhere.

Context that belongs in the record: the PREVIOUS core chain (CVE-2026-60137 /
CVE-2026-63030, fixed in 7.0.2) entered CISA's Known Exploited Vulnerabilities
catalog, with exploitation attempts observed roughly 90 minutes after
disclosure. WordPress core CVEs are weaponised in hours now. That is the
argument for running `update.sh check` weekly rather than quarterly, and it is
worth telling clients.

MariaDB `11.4`, CrowdSec `v1.7.8` and Canonical's Squid were checked and are
current; the June MariaDB Galera CVEs remain inapplicable (single-node).

**Missing attribution — fixed.** The 8G Firewall by **Jeff Starr**
(Perishable Press) is embedded verbatim in this repository and carried only a
URL, with no author credit. That is the one third-party *source* WASP ships
rather than downloads, and it was the least credited. Added inline where anyone
reading the generated `.htaccess` will see it, plus a new `NOTICE.md` crediting
every component, feed and service with its licence — container images, base
system, security tooling, crypto, mail, the Two Factor plugin, and the data
feeds including the attribution Wordfence's terms require when their data is
displayed. Linked from the README.

**Clean across the board.** All eight bug classes from this series verified
clean by their own checks; dash/bash syntax verified on every file with the
bash-only host scripts correctly separated from the dash-only payload; no
call-before-define; `rm -rf` targets all rooted in literal constants; no stale
version claims outside frozen CHANGELOG history; 18 tools documented, 56 menu
entries real, 78 doc links resolving.

---

## 2026.08.12a — Every alert path was dead. Reported from the terminal, missed by me.

Spotted by the operator in their own session output, in a line I had read past:

    testpress:~$ doas wp-db-backup.sh
    /usr/local/bin/wp-notify.sh: line 269: STATE: parameter not set

This is the most serious defect found in this series, and it is not close.

**`STATE` was referenced in six places in `wp-notify.sh` and assigned in none.**
Under `set -u` that is fatal, not a warning, so the notifier exited before
sending anything. Everything that alerts goes through it:

  * the backup-FAILED email — the alert this platform argues most strongly for,
    on the grounds that "a backup that has been failing silently for months is
    the single most common way people discover they have no backups"
  * malware scan findings
  * vulnerability scan findings
  * the heartbeat, which is the only mechanism that detects the VM being GONE
  * update and hardening alerts

A monitoring system that cannot report is worse than not having one, because
its silence is indistinguishable from all-clear. This platform had exactly that,
and it would have looked healthy right up until someone needed a backup.

Fixed: `STATE` defaults to `/var/lib/wasp-notify`, created 0700 at startup.

**This was the THIRD instance of the same bug in the same file.** The comments
above the fix record the previous two verbatim — `SECRETS_DIR: parameter not
set`, then `NOTIFY_COOLDOWN_HOURS: parameter not set`. Three times is not bad
luck, it is a missing check.

**New check: `check-setu-unset.py`.** For every script that sets `-u`, it
collects the ALL-CAPS variables referenced and the ones assigned, and reports
any reference with no assignment and no `${X:-default}`. All three historical
instances would have been caught. Verified retroactively: removing the new
`STATE=` line makes it fail naming the file and variable.

Building it took two rounds of false positives, both worth recording because
they are the reason the check is trustworthy rather than noise:

  * `$MARIADB_ROOT_PASSWORD` inside `podman exec sh -c '...'` is expanded by
    the CONTAINER, not the host shell, so single-quoted spans had to be
    excluded — six false positives on the first run.
  * Stripping those spans file-wide desynchronised on a stray apostrophe in a
    trailing comment ("don't"), leaving two real container commands looking
    like host references. Quote stripping is now line-scoped so one stray
    quote cannot poison everything after it.

The honest note: I read this log line and did not act on it. The operator did.
Every check in this suite exists because something got through, and the ones
that matter most came from someone looking at real output rather than at the
code.

---

## 2026.08.12 — All four commission failures resolved

The improved diagnostics from the previous release did their job: every failure
this time named itself, and three of the four turned out to be tooling bugs
rather than platform faults. Recorded in the order they matter.

**The egress test was probing a URL that is not a 200, and could not tell a
policy denial from a connection failure.** It requested
`https://api.wordpress.org/` with `curl -sf`. The root of that host does not
return 200, and `-f` makes curl exit nonzero on any 4xx — so an allowlisted,
perfectly reachable host looked blocked. Worse, the probe only asked "did curl
exit zero", which cannot distinguish *Squid refused this* from *Squid could not
resolve it* from *nothing answered at all*, and those need completely different
fixes.

It now captures the HTTP status and classifies: 2xx/3xx allow; **403** refused
by policy; **407** proxy auth misconfigured; **503** Squid reached but could not
resolve or connect; **000** nothing answered. On a mismatch it prints which of
those it was and what to check. The allow probe now uses
`api.wordpress.org/core/version-check/1.7/` — the endpoint WordPress itself
calls, which returns 200.

Worth stating plainly, because it was buried under a red line: **the boundary
was holding the whole time.** Every deny probe passed — not-allowlisted hosts,
cloud metadata, bare IP literals, and CONNECT to a non-443 port were all
refused. The single failure was a broken test, and it cascaded into the MFA
failure behind it.

**Backup tooling did not auto-elevate, and failed silently.** Running
`wp-db-backup.sh` as the admin user printed
`install: can't create directory '/root/wp-db-backups': Permission denied` —
blaming the filesystem for a privilege problem. Every other operator tool in
the suite already auto-elevates via doas; this one, `wasp-testreport.sh` and
`wp-geoip-setup.sh` did not. Added to all three.

Separately, the failure path emailed and syslogged but printed **nothing to the
terminal**, so an operator running it by hand got silence and exit 1. It now
prints mariadb-dump's actual stderr plus the three things worth checking, in
the order worth checking them. And `wasp-selftest.sh` no longer runs the backup
under `>/dev/null 2>&1` — that suppression is why "a backup could not be taken"
was all anyone saw.

**`validate-wordpress.sh --check` is working.** Its `FAIL (exit 2)` this run was
not a bug: it correctly reported `CRITICAL - no-backup PRODUCTION-BLOCKER`, both
of which were true. The fix from the previous release landed.

**The MFA failure was downstream of the egress test's own bug.** With
api.wordpress.org genuinely reachable, the deferred installer should now
succeed once WordPress setup is completed. A `MFA / Two Factor status` entry was
added to the Testing menu so this can be confirmed without remembering a log
path.

---

## 2026.08.11k — First commission check: 4 pass, 4 fail, and two were mine

The install completed, the fail-closed gate refused to certify with a stated
reason, and the commission check ran for the first time. That is the whole
design working. Then it found four failures, two of which were my own bugs and
one of which was a design impossibility that three previous "fixes" had been
chasing.

**`validate-wordpress.sh --check` was rejected by its own argument parser.** The
option loop hit `--check`, fell through to the default arm, printed
"Unknown option" and exited 2 — while the handler for it sat unreachable
twenty lines below, testing a `$1` the loop had already shifted away. So the
machine-readable health path, the menu's first health entry, and any external
monitor polling it were all broken, and nothing noticed because no test ever
invoked the flag. Now intercepted before the loop, with `--prom` carried
through a captured variable rather than a `$2` that no longer exists. All four
invocation paths tested.

**The Two Factor install could never have worked at provision time.** The error
changed from "plugin could not be found" to the honest one:

    Error: The site you have requested is not installed.
    Run `wp core install` to create database tables.

WordPress core is not installed during provisioning — this platform
deliberately leaves the setup wizard to the operator (STEP 1 of the completion
banner). You cannot install a plugin into a WordPress that has no database
tables. The previous two attempts moved this between stages on the theory that
it was an egress problem; that diagnosis was partly right and the fix stands
(Squid is up and reachable now, and the error changed *because* of it), but the
remaining blocker was ordering that no stage can satisfy.

Now deferred: a boot-time hook checks every ten minutes whether setup has been
completed, installs and activates Two Factor the moment it has, clears its own
production blocker, and disables itself. The operator finishes the wizard they
already had to finish, and 2FA is ready before their first login. `wp-plugins.sh`
gained an `is-site-installed` predicate for it, and its install probe now
distinguishes "setup not finished" from "cannot reach WordPress" — telling
someone to check egress when the real answer is "run the setup wizard" costs an
afternoon.

**The commission check hid the evidence it existed to surface.** It tailed six
lines, which for two of the four failures was pure summary boilerplate
("Result: FAILED — 1 issue(s)") while the line naming the actual failing probe
scrolled past above it. It now greps for failure markers, filters out the
summary lines, and keeps the complete output at
`/var/log/wasp-commission-<tool>.log`. A diagnostic that truncates away the
diagnosis is worse than no diagnostic, because it looks like it did its job.

**Two failures remain undiagnosed and I will not guess at them.** The egress
boundary test reports "The boundary is NOT holding", and `wasp-selftest.sh all`
reports 17 passed / 1 failed — both truncated to summary lines by the bug
above. The egress one matters most: it means the firewall may not be enforcing
the destination restriction and only WordPress's own proxy settings are, which
is exactly the gap the control exists to close. Both need their full output,
which the next run will now produce.

---

## 2026.08.11j — Install completes; the last failure was egress, not the plugin

A milestone worth stating plainly: **the install ran to completion.** Every tool
installed, the alias loop found them all, Squid came up with its log directory
owned 13:13 (queried from the image, as intended), the policy parsed, and the
fail-closed design did precisely its job — it refused to certify the VM, named
the reason, left a durable marker, and pointed at the tools to diagnose with,
instead of dying silently mid-build as it did two versions ago.

The one remaining blocker was real, and it was not the plugin.

**wp-cli reported "the 'two-factor' plugin could not be found", which was a
firewall decision wearing a WordPress.org error message.** Two compounding
causes:

- **Stage ordering.** The Two Factor install ran in stage 08. When
  EGRESS_PROXY=1, the nftables rules loaded in stage 06 restrict the WordPress
  network to exactly one destination: Squid at 10.89.10.2:3128. Squid does not
  start until stage 09. So every outbound request in stages 06-08 goes to a
  proxy that is not there yet. Moved to stage 10, after Squid is up and before
  the final validation, so validate-wordpress.sh reports the true end state.
- **wp-cli did not know about the proxy.** WordPress itself has WP_PROXY_HOST
  in wp-config, but wp-cli runs as a separate container process sharing the
  same network namespace, and it had no HTTP_PROXY. Even with Squid running it
  would have connected directly and been dropped — so fixing the ordering alone
  would have produced the same error for a different reason. It now reads
  EGRESS_PROXY from vars.sh and sets HTTP_PROXY/HTTPS_PROXY/NO_PROXY only when
  filtering is actually enabled.

The allowlist was already correct: `.wordpress.org` covers both
`api.wordpress.org` and `downloads.wordpress.org`. Nothing there needed
widening, which is the right outcome — the failure was a path problem, not a
policy one.

**A near-miss worth recording.** The first version of the proxy fix used
`tr -d` with nested shell quotes to strip quotes from the vars.sh value, and
dash rejected it immediately. That is the third appearance of that exact
construct in this project, and it was caught this time only because the syntax
sweep runs three parsers. Replaced with sed, and verified against both quoted
and unquoted values.

---

## 2026.08.11i — A silent `set -e` trap that cost the whole second half of the install

The slug fix worked: the log reports "Login slug mu-plugin installed (login at
/boob)", the dead `-login` suffix is gone from every banner. Then the install
stopped dead, mid-stage-08, with no error at all — and the operator was left
with `validate-wordpress.sh: not found`, `wasp-menu: not found`, no backups and
no stage 10.

**Cause: `_out=$(cmd); _rc=$?` is a trap under `set -e`.** A variable assignment
takes the exit status of its command substitution, so a failing command kills
the script AT THE ASSIGNMENT — and the `_rc=$?` on the same line, plus every bit
of judgement written to use it, never runs. The irony is that this line was
added two versions ago precisely to stop trusting a pipeline's exit status. It
replaced a bug that reported false success with a bug that reported nothing at
all.

The safe form guards the assignment: `_rc=0; _out=$(cmd) || _rc=$?`. Fixed in
all three places it had been introduced (stage 08, wp-plugins.sh,
wp-forensics.sh).

**Two ordering bugs made a single failure catastrophic.**

- The Two Factor plugin install — the one network-dependent operation in the
  stage — ran BEFORE fourteen local `install -m 0755` lines. When the network
  work failed it took every one of them with it. Local, always-succeeds work
  now runs first and anything touching the internet runs last, which is free
  and means a download problem costs one plugin instead of the entire toolset.
- The bare-name alias loop (`for _t in /usr/local/bin/*.sh`) ran near the TOP of
  the stage, when only two tools existed. It created two symlinks and reported
  "Bare-name aliases created", which is why `wasp-menu` was still not found on a
  VM whose log said the aliases were done. A loop over a directory has to run
  after the directory is populated. Moved to the end.

**New check: `check-seterr-capture.py`.** It flags the unguarded
`_out=$(cmd); _rc=$?` form anywhere in the tree, because this one passes
`sh -n`, passes review (it looks like careful error handling), and fails only at
runtime — and then fails silently. Verified retroactively: restoring the
original line makes the check fail naming the file and line number.

Three checks now exist because of failures in this series that were invisible to
every other form of testing: undefined helpers, slug-rewrite divergence, and
now this. Each was written after the bug had already cost a redeploy, which is
the honest pattern — none of them would have been thought of in advance.

---

## 2026.08.11h — The login slug redirect loop: two generators, two answers

Reported from the live VM: `https://test.rothitguy.pro/boob` returned "The page
isn't redirecting properly", and the same URL was 403 from outside the LAN while
never routing on the LAN either. The site itself loaded fine.

**Root cause: the slug rewrite is generated in two places and they disagreed.**

    lib/03-dynamic-configs.sh   ->  wp-security.conf :  ^<slug>/?$  ->  /wp-login.php
    payload/stages/04-...       ->  .htaccess        :  ^<slug>/?$  ->  /wp-admin/index.php

Whichever ruleset won, a request to `/<slug>` reached wp-admin
unauthenticated. WordPress redirected to the login page. The login-slug
mu-plugin, doing its job, rewrote that URL back to `/<slug>`. The browser
looped until it gave up.

Nothing failed. Nothing logged an error. `validate-wordpress.sh` even reported
"Login slug /boob serves the login page (HTTP 302)" — which was true, and was
the first hop of the loop. This is the failure mode where every individual
check passes and the composed system does not work.

**A dead rule made it look handled.** Stage 04 also carried
`^<slug>-login -> /wp-login.php`. That suffix was deliberately removed from the
mu-plugin some time ago (a `-login` suffix made the secret path guessable), so
nothing ever requested it. Reading the block, the login entry point appeared to
be covered; the live rule sent it elsewhere. Two other places still advertised
the dead URL too — the install message ("Login slug mu-plugin installed
(/boob-login)") and the completion banner's STEP 2 login line — so the log told
the operator to visit a URL that had not existed for several versions, while
the URL that did exist looped.

**Fixed:** the bare slug now routes to `/wp-login.php` in both generators, the
dead `-login` rule is gone, and both the install message and the completion
banner print the real login URL.

**New check: `check-slug-rewrites.py`.** It parses the rewrite rules out of both
generators and fails if they map the same slug pattern to different targets, or
if either still references the removed `-login` suffix. Verified retroactively:
restoring the divergence makes it fail with the exact mismatch named; removing
it makes it pass.

The proper fix is one generator feeding both files, and that refactor is worth
doing — it is in TODO. Until then this check makes the duplication safe by
making divergence loud instead of silent, which is the difference between a
five-minute fix and a redeploy cycle spent staring at a browser.

---

## 2026.08.11g — First install with no fatal blocker, and the bugs behind it

The install completed. Squid parsed, CrowdSec ran, stage 10 ran, the operator
menu worked. What the log then showed is a set of failures that only appear once
things get far enough to be exercised — and a fresh external evaluation
independently found the most important one.

**wp-cli was missing `--path`, so every plugin operation silently did nothing.**
`wp-plugins.sh` invoked wp-cli without `--path=/var/www/html`, which
`wp-import.sh` and `wp-rotate-secrets.sh` both had. wp-cli defaulted to a
working directory that is not the docroot, found no WordPress, printed nothing,
and exited 0. The install therefore reported "Two Factor plugin installed and
activated" for an install that never happened, and validate-wordpress.sh later
correctly reported MFA enforced with the plugin inactive. Three fixes: the
`--path`, a reachability probe (`wp core version`) that proves wp-cli can see
WordPress before anything is trusted, and activation confirmed by ASKING
(`plugin is-active`) rather than trusting the exit status of the activate call.
A claim about state should be a reading of state.

**That failure could still certify a production install.** Under production, a
requested MFA that is not actually working now writes a PRODUCTION-BLOCKER
rather than passing quietly — the external evaluation raised the same point
("Final production marker can be written without proving requested MFA is
active"), and it was right.

**Two undefined helpers reached a live VM, and the checker that exists to catch
them reported CLEAN.** `_hdr` broke the remote-restore drill's output and `_wp`
broke `wp-mail.sh test` outright. The checker had two gaps: its command-position
regex only matched calls at column zero, so anything inside a case arm or if
block — which is most calls — was never examined; and its trailing pattern
required the first argument to be quoted, so `_wp eval '...'` slipped through.
Both fixed, with regression fixtures for the indented call, the `$( )` call, and
a false positive it started producing (the English word "pass" inside a message
string). A checker that reports clean while the bug it was written for sits in
the tree is worse than no checker, because it is trusted.

**The restore drill failed on MariaDB auth.** The readiness ping succeeded and
the restore then failed with ERROR 1045 using identical nested quoting; the
difference is that the restore pipes a dump on stdin. Credentials now go through
`MYSQL_PWD` in the container environment instead of `-p` on a command line built
from nested quotes — which removes the quoting from the equation and keeps the
password out of argv as a bonus. The failure path now prints mariadb's actual
first lines and notes that a dump carrying CREATE USER/GRANT statements from the
source system is a plausible cause worth inspecting before blaming the backup.

**A duplicated allow-list display that looked like a config bug.** The validator
printed "192.168.100.0/24 203.0.113.42 192.168.100.0/24 203.0.113.42"
because the same list legitimately appears in two `<Directory>` blocks and the
display concatenated all matches. Deduplicated.

**From the evaluation, three documentation and hardening corrections:**

- The plugin installer called WordPress.org a "signed" directory. It is not.
  WordPress.org serves packages over HTTPS, which authenticates the server; the
  packages carry no signature this VM verifies. Overstating a control is worse
  than lacking it, because it stops anyone looking for the real one.
- README's Known Limitations still said no signed release manifest exists,
  contradicting the section three screens earlier that documents verifying
  against one. Corrected to the true statement: signing exists and production
  refuses unverified installs; a *development checkout* has no manifest to
  verify against. The stale backup limitation was corrected the same way, since
  both restore drills now exist.
- `DISALLOW_FILE_MODS` is now set under production. `DISALLOW_FILE_EDIT` only
  removed the code editor; an administrator — or a hijacked admin session —
  could still install a plugin from wp-admin, which is a far more direct route
  to arbitrary PHP. Verified that WP-CLI is explicitly unaffected by the
  constant (language installs are the sole documented exception), so
  `wp-plugins.sh install` still works: blocked in the UI where a stolen session
  lives, available from the console path that is logged. It also makes the site
  immune to CVE-2024-31210 by that advisory's own text.

Remaining evaluation findings — plugin checksum verification, candidate testing
against cloned data, destination-enforced immutability, cross-control semantic
tests — are real and larger, and go to TODO rather than being rushed.

---

## 2026.08.11f — Six operator-requested prompt fixes from a real install

All six came from notes written while actually sitting through the installer,
which is the only way most of these surface.

**SSH key: tell people how to make one.** The prompt asked for a public key and
assumed you had one. It now gives copy-pasteable ed25519 generation for
Linux/macOS and Windows PowerShell, explains why to name the key
(`-f ~/.ssh/wasp_ed25519`) instead of overwriting the default — a per-host key
can be revoked without breaking every other server you reach — says to set a
passphrase, warns that the file WITHOUT `.pub` must never be pasted anywhere,
and shows the resulting `ssh -i` command.

**"Additional IP for wp-admin?" now says what it is for.** It was a bare prompt
with an example address. It now explains the realistic entries — your own public
IP (with `curl -s ifconfig.me` to find it), a colleague in another office, a
static VPN exit — and notes that anything unlisted gets a 403, so a dynamic home
address is worth thinking about.

**And it accepts several.** The single-IP limit was arbitrary: Apache's
`Require ip` takes a space-separated list natively. Commas or spaces are
accepted and normalised, each address validated individually, and a CIDR entered
here gets a specific message pointing at the CIDR question above rather than a
generic rejection. The install summary shows a count instead of the list when it
would overflow the box.

**A review step for SMTP, because a typo was unrecoverable.** Reported directly:
`contact@rothitguy-pro` was entered instead of `.pro` and there was no way back
short of aborting the installer. The section now ends by showing every field
back with a number; enter a number to re-enter just that field, or press Enter
to accept. Correcting the username offers to update the From address with it,
since they normally track. The password is shown as asterisks and never echoed.
The fast path is unchanged — one Enter accepts. Verified against the exact
reported scenario.

**CrowdSec CTI quota — both numbers are right.** The report said the free key is
120/month, the installer said 40. Checking CrowdSec's documentation: a Community
plan's free key is 40/month and a Premium plan's *included* free key is 120. The
prompt now states both tiers, notes that paid keys start at 5,000 and that
unused quota does not roll over, and still asks rather than assuming.

**Deployment profile is numbered.** It required typing "standard" or
"production". Now `1` or `2`, with the consequence of each on the line; the words
still work for anyone with the muscle memory.

Note on the "back button" more generally: a true undo across a linear shell
prompt flow would mean restructuring every question into an indexed state
machine, which is a large change with real risk of its own. The review-step
pattern gets the actual benefit — recovering from a typo without losing the
whole run — in the one section with the most fields and the most typo-prone
ones. If other sections turn out to hurt the same way, the pattern is now there
to copy.

---

## 2026.08.11e — DNS resolver choice: Quad9 by default, and Cloudflare/Google dropped

Acting on an operator recommendation. The static-network prompt defaulted to
`1.1.1.1 8.8.8.8` -- fast, reliable, and the wrong default for this product.
Both are US Five-Eyes operators whose business is not DNS, and on a VM built to
minimise what leaks, every domain it ever resolves is precisely the metadata
worth not handing over by default.

**The new default is Quad9, and privacy is only half the argument.** Quad9
blocks known-malicious domains using threat intelligence, which on a WordPress
host is a genuine control rather than a nicety: a compromised plugin phoning
home to a known C2 domain fails at *resolution* -- before Squid, before
nftables, before anything in this stack is consulted. It also does not log
client IPs, validates DNSSEC, is GDPR-compliant, is run by a Swiss non-profit
(outside the Five/Nine/Fourteen Eyes arrangements), and answers from 200+
locations in 90 countries so it performs acceptably wherever the Proxmox host
sits.

The prompt is now a menu grouped by region -- global, Europe, regional -- with
the honest trade-off under each entry, and an option to enter your own.
Cloudflare and Google are not listed; the custom option accepts them and the
installer simply notes the choice rather than arguing.

**Verifying the addresses caught a bug that would have broken installs.** The
recommendation list included Mullvad, which is an excellent resolver and was
duly added to the menu. Checking its addresses before shipping them turned up
Mullvad's own documentation stating that its IPs "can only be used with DNS
resolvers that support DoH or DoT, not with DNS over UDP/53 or TCP/53".
`/etc/resolv.conf` speaks plain DNS and nothing else, so anyone choosing that
option would have got a VM with no working DNS at all -- and the listed
addresses did not match Mullvad's published ones either. Removed, along with
Applied Privacy and Wikimedia DNS for the same reason, with the disqualification
written into the code so nobody helpfully restores them. If a local DoH/DoT stub
resolver is ever added to this VM they become viable and should be revisited.

That check is the same discipline that the container-tag failure earlier in this
series taught: a plausible-looking address from a good source is still an
assumption until something authoritative confirms it.

---

## 2026.08.11d — The Squid blocker, actually identified: an overlapping ACL entry

The diagnostic capture added in the previous release did its job on the first
try, and it proved the previous release's hypothesis WRONG. That is the entry
worth writing down.

**The real cause.** Squid's own log named it exactly:

    ERROR: 'registry-1.docker.io' is a subdomain of '.docker.io'
    ERROR: You need to remove 'registry-1.docker.io' from the ACL 'runtime_allow'
    FATAL: Bungled /etc/squid/squid.conf line 102: acl runtime_allow dstdomain

`allowlist-runtime.txt` listed `.docker.io` and also `registry-1.docker.io` and
`auth.docker.io`. Squid stores dstdomain ACLs in a splay tree and refuses to
build one containing both a leading-dot parent and a subdomain of it — FATAL,
not a warning. The list read as careful and thorough to every human who looked
at it, including through several reviews.

**The cache_dir theory was wrong, and the comment saying otherwise is
corrected.** The previous release removed `cache_dir null /tmp` reasoning that
Debian/Ubuntu's squid lacks the null storeio module. Plausible, and wrong. The
removal is kept on its own merits — `cache deny all` above it already means
nothing is cached — but it is now labelled as what it is rather than as a fix
for something it did not fix. A comment that claims a false fix is how the next
person loses a day.

**A silent security regression found in the same output.** The IP deny list
listed `169.254.169.254/32` and `169.254.170.2/32` alongside `169.254.0.0/16`.
Squid warns about that, and the second line of the warning is the important one:

    WARNING: because of this '169.254.0.0/16' is ignored to keep splay tree
             searching predictable

Squid DISCARDS the broader range. Listing the specific cloud-metadata addresses
meant the rest of link-local was no longer denied by that ACL at all — being
more specific had made the control weaker, and nothing failed to say so. The
/16 alone is correct and covers every metadata endpoint in that range.

**New check: `check-squid-acl.py`.** Both failures are now caught statically
before an install: subdomain-inside-parent in dstdomain lists (fatal), and
CIDR-inside-CIDR in IP lists (silently weakening). Self-tests against the exact
two real cases plus a clean fixture. Verified retroactively — re-adding
`registry-1.docker.io` makes it fail.

**The diagnostic capture itself was improved by watching it work.**
`squid -k parse` needs a running container, and a squid with a bad policy has
already exited, so that half returned only "can only start exec sessions when
their container is running". The container's own log carried the real answer.
The log is now read first and printed first; exec output is the optional extra.

Three hardware runs, and the shape has not changed once: every bug has been a
disagreement between the code and something outside it — a registry's tag list,
a base image's uid, a shell's name resolution, and now a proxy's opinion about
what counts as a duplicate. The checks that keep catching these are the ones
that model the outside thing, and each was written only after it had already
cost a redeploy.

---

## 2026.08.11c — The in-VM log: the Squid blocker identified, and wp-cli was never working

The missing in-VM log confirmed the previous round of fixes landed: WordPress
pulled at 7.0.2 and went healthy, all four images digest-pinned via Skopeo,
MariaDB started with no spurious red, and MFA reported **active** through the
deferred verification. It also showed exactly where the install stopped, and
surfaced a class of bug that had been failing silently since it was written.

**The Squid parse failure: `cache_dir null /tmp`.** The `null` store type
requires squid to be built with the null storeio module. Alpine's build has it;
Debian/Ubuntu's typically does not (ufs, aufs, diskd, rock). When the container
was switched from `alpine + apk add squid` to Canonical's `ubuntu/squid`, that
line silently became a parse-time fatal, so squid started, rejected its own
policy, and crash-looped. The line was also redundant -- `cache deny all`
directly above it already means nothing is ever cached. Removed; squid is now
memory-only, which is what a filtering forward proxy wants and which parses on
every build.

**Squid failures now capture their own diagnosis.** The old check reported that
the policy was rejected and nothing else, which cost a full redeploy to learn
anything. It now captures the parser output, the container log, the container
state and the log-directory ownership to /var/log/wasp-squid-parse.log, and
prints the error lines inline. A fail-closed control that cannot say WHY is only
half a control.

**wp-cli has never worked.** Two separate bugs, both invisible:

- The wrapper ran `podman run … wordpress:cli plugin install two-factor`. That
  image's entrypoint execs its arguments directly unless the first starts with a
  dash, so it tried to exec a program called `plugin` and died with "plugin: not
  found". The explicit `wp` was missing. Every call site suppresses stderr and
  falls back to a friendly message, so this looked like nothing.
- Three tools and the support runbook used `podman exec wordpress wp …`. The
  official `wordpress:*-apache` image does not contain a `wp` binary at all --
  wp-cli is a separate image, which is why wp-plugins.sh has WPCLI_IMAGE. So
  `wp-import.sh`, `wp-rotate-secrets.sh` and the validate two-factor check were
  all calling a binary that was never there. Worst of these: the MFA console
  recovery procedure in SUPPORT-RUNBOOK.md, which would have failed at exactly
  the moment someone was locked out of their own site. All routed through the
  wp-cli container now.

**A false success report.** `if _wp plugin install "$_slug" 2>&1 | sed …` tests
SED's exit status, which is always 0. The install printed "✔ Installed
two-factor" on the line immediately after wp-cli had failed. Output is now
captured, the real exit status judged, then printed.

**The production digest gate did not cover Squid.** The count was hardcoded to
three, so an install that pinned four images reported "3/3 pinned". Not
cosmetic: this gate is fail-closed under production, so a Squid digest that fell
back to tag-only would have passed silently -- the egress proxy sat outside the
very guarantee the gate exists to enforce. Now counted, with the denominator
following whether egress is enabled.

Standing caveat, unchanged: `cache_dir` is a strong, specific hypothesis for the
parse failure, and the new diagnostic capture is what will confirm or refute it
on the next run. That is the honest state -- the fix is reasoned from how the
two squid builds differ, not yet from an error message that named it.

---

## 2026.08.11b — Second hardware run: the tag fix worked, three more bugs behind it

The install got much further. WordPress pulled and started
(`wordpress-geoip:7.0.2-php8.4-apache`), MariaDB and Squid both came up
digest-pinned, the operator menu ran and reported the right build. The preflight
tag check and the two corrected tags did their job. Then three more real bugs.

**Squid crash-looped because of a leftover uid from the image swap.** The log
directory was chowned to `100:101` — Alpine's squid user, from when this
container was `alpine + apk add squid`. Canonical's `ubuntu/squid` runs as
`proxy` (13:13), could not create `cache.log`, exited immediately, and
`--restart=always` turned that into a silent loop showing "Up Less than a
second" forever. The ownership is now QUERIED FROM THE IMAGE (`id -u proxy`)
with a fallback, rather than replacing one magic number with another — the
whole reason this bug existed was a hardcoded uid outliving the image it
described.

**Fail-closed aborted mid-install and left the operator with fewer tools.**
Squid's failure tripped the production fail-closed check, which called `err()`
in the middle of stage 09. The install stopped there: CrowdSec never started,
backups were never installed, and stage 10 never ran at all — so
`validate-wordpress.sh`, `wp-hardening.sh` and `wp-malware-scan.sh` were absent
from a VM whose operator now urgently needed them. Refusing to certify a broken
production install is right; aborting the build is not. Fail-closed controls
now call `block_production()`, which records the reason and lets the install
FINISH so every diagnostic tool exists, then refuses loudly at the end and
leaves a durable `/etc/wp-install/PRODUCTION-BLOCKERS` marker. `--check` reports
it as CRITICAL and the test report banners it, so a non-certified VM cannot fade
into a green dashboard.

**The test report died mid-run on an undefined helper.** `_p` was called in the
vulnerability-exceptions section; the report's helpers are
`ok/no/sk/inf/hdr/sub/run`. Two more latent instances of the same thing were
found in the UNVERIFIED banner (`warn`, which that file also does not define).

**That class now has a check.** This was its third appearance — `info` in a
stage, `_p` and `warn` in the report. Every one passed `sh -n`, because calling
an undefined command is a RUNTIME error in shell, not a syntax error: the shell
parses `_p "hello"` perfectly and only fails when the line executes. The
existing syntax sweep is structurally incapable of catching it.
`check-undefined-helpers.py` collects what each file defines (plus what stages
inherit from the entrypoint) and flags helper-shaped calls that resolve to
nothing. It keeps a deliberately narrow vocabulary rather than trying to
validate every command, so it stays signal. Verified retroactively:
re-introducing `_p` makes it fail; removing it makes it pass.

The pattern across both hardware runs is consistent. Every bug has been a
disagreement between the code and something outside it — a registry's tag list,
a base image's uid, a shell's runtime name resolution, an operator's fingers.
None were logic errors, and none were catchable by tests that only compare the
code to itself.

---

## 2026.08.11 — First hardware run: five real bugs, one of them fatal

The platform ran on real hardware for the first time. It failed. Everything
below was invisible to a check suite that had been passing for weeks, which is
the point worth recording: the checks proved the code did what the code said,
and the code said the wrong thing.

**FATAL — two container tags that do not exist.** The install died fifteen
minutes in with `manifest unknown` on
`docker.io/wordpress:6.9.6-php8.4-apache`. That tag was set during an earlier
"version audit" by reasoning from the WordPress *release* history: 6.9.6 had
shipped, PHP 8.4 was the supported line, so 6.9.6-php8.4-apache must be the
tag. It never existed. The Docker library builds a specific set of
version+variant combinations and a WordPress release number is not
automatically a Docker tag. Corrected to `7.0.2-php8.4-apache`, verified
against the official-images manifest rather than inferred.

The same mistake had been made for Squid: `ubuntu/squid:6.13-24.04_stable` was
invented from a CVE advisory that mentioned package version 6.13-1ubuntu1.2.
Canonical's actual scheme is `<squid>-<ubuntu>_<channel>` (e.g.
`6.6-24.04_edge`). Squid degraded quietly to an unpinned tag rather than
failing, which is arguably worse — the digest-pinning guarantee was silently
lost. Now `latest`, which is guaranteed to exist; the digest resolved at
install is what actually pins us, so nothing is given up.

**Preflight tag verification added, so this class fails in seconds.** The host
now checks each pinned tag against the registry before creating a VM, and
refuses to continue on a definite 404 with the offending tag named. It only
warns if the registry is unreachable — an install should not be blocked because
Docker Hub is having a bad day. Fifteen minutes of waiting for a site that was
never going to come up is now a two-second error.

**MFA verification ran against a container that did not exist yet.** Stage 06
wrote the enforcement mu-plugin and then verified it with
`podman exec wordpress php -l ...` — but WordPress is pulled and started later
in the same stage. The exec therefore always failed, and every install reported
"MFA mu-plugin failed php -l — NOT enforcing" no matter what. A check whose
failure mode is "always warn" trains people to ignore it, and this one also
silently disabled a working security control. The placeholder check (which
needs no container) stays where it was; the real `php -l` is deferred to after
WordPress is confirmed healthy.

**Tools installed as `*.sh` while every document said the bare name.** The
installer's own prompt says "Verify enforcement after install: wasp-egress
test". The operator typed exactly that and got `wasp-egress: not found`, because
the tool is `wasp-egress.sh`. Rather than rewrite every reference and have the
drift return, stage 08 now creates bare-name symlinks for all fifteen tools, so
both spellings work.

**MariaDB startup printed a wall of red for a database that was fine.** The
readiness loop called `mariadb-health-check.sh`, which is written to be run
against a database that should already be up and so reports every failed
sub-check loudly. During startup that is exactly wrong: two full blocks of
"✗ MariaDB health: ONE OR MORE CRITICAL CHECKS FAILED" scrolled past before the
third poll succeeded. Intermediate polls are now silent, with a progress note
every thirty seconds, and the captured output is shown only if the loop
genuinely runs out of attempts.

**A sixth bug was nearly introduced while fixing the fifth**: the new progress
note called `info`, which is not a defined helper in the payload. Caught by
checking the available helpers instead of assuming, then audited across every
stage for the same class. None found.

The honest lesson: the static suite, the mocks and the logic tests were all
green throughout. They were checking internal consistency, and every one of
these bugs is a disagreement between the code and the outside world — a
registry, a container lifecycle, an operator's fingers. Only running it found
them.

---

## Unreleased — Proofreading pass: two real errors, and a check so links cannot rot

A spelling and grammar pass across every document, done with tooling rather than
by eye — codespell for misspellings, aspell against a project dictionary built
from the codebase, plus scripted checks for doubled words, a/an agreement,
broken anchors and stale editorial markers.

**Spelling and grammar came back essentially clean.** Codespell's only hits were
false positives: `FO` (a Mermaid node ID for wp-forensics), `unparseable` (a
valid alternative spelling), and `pre-empts` (standard hyphenated form). The
aspell pass surfaced ~160 unknown words in the README, all of which proved to be
legitimate technical vocabulary — allowlist, cutover, docroot, rootful, skopeo,
netavark, xmlrpc and the like. `an nftables bouncer` and `apk add clamav
clamav-libunrar` were both flagged and both correct.

**Two real errors, neither of them spelling:**

- **ARCHITECTURE.md claimed "Eight views" and enumerated eight** — but a ninth
  section (the login path, added with the MFA work) had since been written. The
  intro now describes the eight diagrams accurately and notes that the ninth
  section is prose, because that layer is a sequence of decisions rather than a
  shape.
- **A broken table-of-contents link in README.md.** Renaming "Outbound Firewall
  (optional)" to "...(optional, host-service layer)" while resolving the egress
  documentation contradiction left the TOC entry pointing at the old anchor. The
  cross-reference added at the same time was correct; the TOC was not.

**An editorial wart removed.** A paragraph in the README was still labelled
"*(Superseded note:)*" and duplicated both the surrounding argument and its
install command. The one genuinely additional point (the signature database is
close to a gigabyte resident, which matters on a 4 GB VM) is folded into the
prose; the redundancy is gone.

**New check: `check-doc-links.py`.** A renamed heading silently breaks every
link to it — the markdown stays valid, the page still renders, and the failure
is discovered by a reader clicking a table-of-contents entry. Getting the anchor
rule right was the whole difficulty: a naive implementation false-positives on
every heading containing `&` or an em-dash, which would make the check noise and
get it ignored. It implements GitHub's actual rule (strip the character, keep
its surrounding spaces, spaces become hyphens — so "Malware & Integrity
Scanning" is `malware--integrity-scanning` with a double hyphen), and its
self-test asserts both that a real break is caught and that the tricky cases are
not flagged. Verified retroactively: re-introducing the TOC bug makes the check
fail, and removing it makes it pass. 77 internal links across 11 files currently
resolve.

---

## Unreleased — Menu review: a Testing section, and a check so entries cannot rot

A review pass over the menu, plus the improvement that matters most for the
stage this project is at: making validation easy to run.

**New: Testing & validation section, with a guided commission check.** Testing
capability was scattered across six menu sections, but validating a deployment
is its own task. The new section gathers all of it — health, full validation,
the self-tests, egress enforcement, tooling integrity, CVE scan, mail and wp-cli
reachability, and the offsite restore drill — and its first entry runs the
read-only ones as one sequence.

The commission check has three deliberate properties. It **does not stop at the
first failure**: a commissioning pass should tell you everything that is wrong
in one go, not make you fix-and-rerun to discover the next problem. It shows the
failing tool's last output lines inline, so a failure is actionable without
hunting. And when everything passes it **refuses to declare the VM proven** —
it names what is still owed: the offsite restore drill (which needs the recovery
key and so stays deliberate) and, if MFA is enforced, a deliberate admin lockout
to confirm console recovery. Those two are the failures that actually cost a
client their site, so they are called out rather than buried.

**New check: `check-menu-entries.py`.** A menu entry is a promise. One pointing
at a tool that does not exist, or a subcommand a tool does not accept, is
invisible to `sh -n` (syntax is fine) and to a code read (the string looks
plausible) — it surfaces when an operator picks it mid-incident. The check parses
every `run()` call site and verifies the tool exists and its dispatch really
accepts the subcommand, handling the `a|b|c)` alternation forms real dispatchers
use. All 55 entries currently verify clean.

**Its own self-test caught a bug in the checker before the checker was trusted.**
The first matcher only recognised case arms whose line ended in `)`, so a normal
`status) echo hi ;;` arm was missed and a valid entry was reported broken. The
fixture caught it immediately. This is the discipline the project keeps
returning to: a check that cannot fail is not a check, and writing the failing
fixture first is what makes the passing result mean something.

Verified by driving the menu with scripted keystrokes through a pseudo-TTY:
the commission check runs all steps, correctly reports a failing tool with its
exit code and output, continues past it, skips missing tools, and produces an
accurate PASS/FAIL/SKIP tally in both the has-failures and all-clean cases.
Version and version-note confirmed current (2026.08.10) with no stale strings
anywhere in code or docs.

---

## Unreleased — An operator menu: one front door to the tooling

`wasp-menu.sh` — a task-grouped menu over the ~20 operator tools, so no one has
to remember which flag does what. The design question was what KIND of menu
fits, and the environment answered it: pure POSIX shell, zero new packages.

Why not the obvious alternatives. A web GUI would mean a listening service, a
port, auth and TLS — a new attack surface on a VM whose entire purpose is
minimal surface. A whiptail/dialog TUI would add a package to a hardened box for
cosmetics. Neither is worth it. A plain sh menu, by contrast, runs in the
`qm terminal` console where root actually operates and CANNOT paste, works
identically over SSH, needs nothing installed, and degrades to any terminal.

What it does. Groups the tools by the task an operator has in mind — Health,
Backup, Security, Updates, Import, Diagnostics — with each entry showing its
real command. Three deliberate behaviours, chosen for a two-audience tool
(on-shift techs and engineers) without splitting into two programs:

- **Every action prints the exact command before it runs.** The menu doubles as
  a cheat-sheet: a tech learns the command by watching it, an engineer confirms
  nothing surprising happens and can skip the menu next time. Nothing here does
  anything you could not do by typing the command yourself.
- **Arguments are prompted inside the menu** (mail test address, import file
  path, new SMTP password), so the tech does not have to remember argument
  syntax, and a blank entry cancels cleanly rather than running a tool with a
  missing operand.
- **Destructive actions are marked `[!]` and require typing `yes`** — rotate,
  update, restore, purge. Everything else runs on a keystroke.

It launches the tools, it does not reimplement them; if a tool changes, its menu
entry keeps working because it just calls the tool. A top-of-menu health pulse
(`validate-wordpress.sh --check`) shows state before you act, and an `/etc/motd`
line points new operators at it on login. Installed in stage 08 alongside the
other tooling.

**Testing found and fixed two real bugs before this shipped.** First, the banner
read the build version with `tr -d` and nested shell quotes — the exact
quote-nesting anti-pattern the project's own `check-embedded-quotes.py` exists
for — which degraded into an invalid `tr` character range (`range-endpoints of
'p-i' are in reverse collating sequence order`) and blanked the version;
replaced with sed. Second, `run()` invoked tools by bare name, relying on $BIN
being in PATH, which it often is not in a bare console; it now resolves each
tool under $BIN explicitly. Both were caught by actually driving the menu with
scripted keystrokes through a pseudo-TTY and checking that the confirm-yes path
runs, confirm-no skips, non-destructive runs directly, prompted arguments pass
through, and the version displays — not by reading the code and assuming.

---

## Unreleased — Documentation brought current across the whole set

A pass over every document to close the gap between what the code now does and
what the docs described. Version bumped to 2026.08.10 with a note reflecting the
real headline (admin MFA), and the recent feature work threaded through the docs
that should mention it:

- **ARCHITECTURE.md** — MFA added to the login-path diagram as the fifth gate
  (after the login guard, gating every wp-admin request); the Day-2 tooling
  diagram updated with the tools that were missing from it (`wp-rotate-secrets`,
  `wasp-capture`, `remote-restore-drill`, `wp-plugins install`, `update.sh
  squid`); the release-trust-chain node updated to show production refusing an
  unverified install outright; and a new section 9 walking the five login layers
  in prose, with the emphasis that MFA enforcement is built around recovery.
- **INCIDENT-PLAYBOOK.md** — the post-compromise rotation step now includes
  forcing 2FA re-enrolment (a compromise may have captured or added a factor)
  and points at `wp-rotate-secrets.sh` for the infrastructure credentials.
- **MSP-RUNBOOK.md** — onboarding now includes enabling admin MFA and walking
  the client through enrolment plus printed backup codes.
- **SUPPORT-RUNBOOK.md** — already carried the console recovery procedure from
  the MFA work; unchanged this pass beyond that.
- **TODO.md** — two long-standing open items marked addressed: "no secret
  rotation" (now `wp-rotate-secrets.sh`) and "restore never proven end to end"
  (now `remote-restore-drill` — with the honest note that the tool exists but the
  real-hardware *run* is still owed and remains the highest-value action). Added
  an MFA follow-ups subsection (WebAuthn companion, runtime re-verification) as
  optional future work.
- **test/README.md** — added a section distinguishing the two test suites, since
  it previously documented only the integration harness and not
  `run-all-checks.sh` (which now carries the 21-case MFA logic test).

Verified across the set: doc-coverage clean at 17 tools, all 9 mermaid diagrams
balanced, all code fences balanced, and a stale-fact sweep confirms no document
still claims rotation is absent, restore is unproven-by-any-means, or references
the old version. The standing caveat is unchanged and stated in the docs that
matter: the platform is validated by the check suite and by construction, not
yet by a real-hardware run.

---

## Unreleased — MFA review pass: three real bugs found and fixed

A second read of the MFA work with fresh eyes, looking specifically for what a
mocked logic test cannot see — real WordPress hook timing and plugin internals.
Three genuine bugs surfaced, each of which would have either let an admin bypass
enforcement or locked one out, and all three passed the original checks.

**Bug 1 — enforcement only fired at the login moment.** The original design
gated on `wp_login` only, which has two holes: an admin already logged in when
enforcement is switched on never fires `wp_login` again until their cookie
expires (up to 14 days unprotected), and `wp_clear_auth_cookie()` at `wp_login`
races the auth cookie the login flow already queued in the same response — it
usually wins on header order, but "usually" is not a control. Fixed by adding an
`admin_init` gate that runs on EVERY wp-admin request, redirecting an unenrolled
in-scope admin past grace to the setup page. A stale session is caught on its
next click; a survived cookie never reaches an admin screen. The `wp_login`
handler stays as a second layer. Critically, the gate allows the enrollment
paths (profile, the TOTP setup AJAX/POST, logout) through — gating without that
allowance would itself be the lockout.

**Bug 2 — the REST filter deferred to a prior ALLOW.** `rest_authentication_
errors` used `if ( ! empty( $result ) ) return` — but WordPress core's
convention is that `true` on that filter means "already authenticated, allow
it". Treating a prior `true` as "someone decided, stop" meant enforcement was
skipped exactly when another handler had authenticated an unenrolled admin.
Fixed to defer only to a prior `WP_Error` (never override another control's
denial) while still applying our own check when the request was merely allowed.

**Bug 3 — "enrolled" counted enabled-but-not-configured providers.** The
enrollment check called `get_enabled_providers_for_user()` (what the user
ticked) rather than `get_available_providers_for_user()` (enabled AND
configured). A user could enable TOTP, never scan the QR, and be counted as
enrolled — then be blocked at their next fresh login with no factor that
actually works. Fixed to require a configured provider, with a defensive
fallback for unexpected plugin versions.

**Also confirmed and improved by the review:**

- The console-recovery meta keys in the runbook (`_two_factor_enabled_providers`,
  `_two_factor_provider`) were verified against the plugin source — a wrong key
  would silently no-op and leave the admin locked out. They are correct. Added
  clearing of the plugin's rate-limit keys (`_two_factor_last_login_failure`,
  `_two_factor_failed_login_attempts`) too, so a recovered account is not still
  throttled from the failed attempts that caused the lockout.
- Added `MFA_ENFORCE`/`MFA_GRACE_DAYS` to the payload's defensive-defaults block,
  so a re-provision from an older vars.sh defaults enforcement OFF (the safe
  direction) rather than leaving it undefined.

The logic-test harness grew from 13 to 21 cases, adding the enrollment-path gate
(the lockout-critical function: profile and TOTP-setup endpoints must stay
reachable, normal admin pages must not). All pass. The broader lesson is the one
this project keeps relearning: the check suite proves the code does what the
code says, and a review against the real system is what catches the code saying
the wrong thing. Mocks cannot model `wp_login` cookie timing or the difference
between a ticked and a configured provider; only reading how WordPress and the
plugin actually behave could.

---

## Unreleased — Two-factor authentication for administrators

Answering "add MFA to the admin login" — but not with any of the four identity
providers that were suggested (Kanidm, Authentik, Authelia, PocketID). Those are
SSO servers: they add MFA by making WordPress speak OIDC/forward-auth, which
means a standalone always-on identity service (Authentik needs PostgreSQL and
Redis), a second WordPress integration on top, and a new single point of
compromise — if the IdP is lost, every downstream app loses auth at once. That
is the opposite of WASP's minimal-surface design, and the wrong amount of
machinery to protect one login form. An IdP is a fleet-identity decision for
later, not a wp-admin-MFA decision now.

The right fit is the **Two Factor plugin maintained by the WordPress core
contributors** (TOTP, backup codes, passkeys via its WebAuthn companion) — the
smallest code surface, no upsell, no phone-home — plus a WASP mu-plugin for the
enforcement the plugin deliberately omits.

**What was built:**

- `wp-plugins.sh install <slug> [--activate]` — a slug-only installer from the
  already-allowlisted WordPress.org directory. Refuses URLs and ZIPs, so the
  source is always the signed directory and never an arbitrary runtime download,
  which is the thing this project otherwise avoids. Logs what it installed.
- `payload/mu-plugins/03-wpvm-mfa-enforce.php` — requires 2FA for administrators
  (`manage_options`), and is built entirely around not locking anyone out:
  a grace window (default 7 days, capped 30, held as a constant so a compromised
  session can't widen it), backup codes counting as a factor, email explicitly
  NOT sufficient for admins (it's the reset channel), and a console recovery
  path. It also closes the REST and application-password side doors so the
  second factor can't be bypassed via an API.
- Installed at provisioning: the mu-plugin in stage 06 (with placeholder
  substitution and a `php -l` gate), and the Two Factor plugin itself in stage
  08 where `wp-plugins.sh` exists to install it — ordered so a failed fetch
  cannot wall the login (the mu-plugin treats "plugin absent" as "don't enforce
  yet, show a notice").
- An install prompt (`MFA_ENFORCE`, `MFA_GRACE_DAYS`) with the lockout-safety
  explanation, and `validate-wordpress.sh` now fails loudly if enforcement is on
  while the plugin is inactive — the one state that would lock admins out.

**Composition was tested, not assumed.** The subtle risk was interaction with
the three things already on the login path: the custom slug, the brute-force
guard, and the IP restriction. They compose as sequential stages — the slug
decides where the form lives, the guard throttles the password on the
`authenticate` filter, 2FA gates the second factor on `wp_login` after a correct
password. MFA deliberately does not touch the `authenticate` filter the guard
owns; where both use `wp_login`, ordering (02 before 03) means the guard clears
failure counters on success before MFA gates, which is correct. A 13-case logic
harness (`test/test-mfa-enforcement.php`) proves the scope, enrollment (including
email-insufficient and backup-codes-sufficient), grace maths, and combined
blocking decision, and now runs in `run-all-checks.sh` alongside `php -l` of
every mu-plugin — because this session has repeatedly shown that login-path
interactions are exactly where lockout bugs hide.

The console recovery procedure is documented in SUPPORT-RUNBOOK.md as a Tier 2
action, with the reasoning that it is safe to document openly precisely because
it needs hypervisor access — an attacker with that already has more than a
login, and it must never become a network-reachable reset.

---

## Unreleased — Session capture for review, redacted and self-contained

`wasp-capture.sh` — records what you did on the VM and produces one shareable
bundle, so handing a problem over means handing over exactly what ran and
exactly what the machine saw, not a description of it.

The research question was whether an existing tool does this. Two do —
asciinema and util-linux `script` — but for a WASP VM the important finding was
a privacy one, surfaced repeatedly in the sources: a terminal transcript here
contains client IPs and hostnames, which under GDPR is personal data the moment
it leaves the machine, and public recording services (asciinema.org and the
like) are explicitly the wrong destination. So the answer is not a third-party
uploader; it is a thin wrapper around `script` (already on the VM, zero new
dependency) that redacts and bundles locally.

Most of the work was already done: `wasp-testreport.sh` is the
diagnostic-gathering half and already redacts secrets to lengths. The wrapper
adds the session transcript, an environment snapshot, and correlated
firewall/egress/CrowdSec logs, then applies a SECOND redaction pass that scrubs
BY VALUE every secret the installer knows about — reading the actual values
from vars.sh and the secrets files and replacing them with typed
`«REDACTED:NAME»` markers in both the transcript and the report. Verified
end to end: a mock report leaking an admin password and an API key came out
clean.

Modes: `start`/`stop` for an interactive session, `report` for just the VM's
current state, and `oneshot -- CMD` for a single command. The bundle is a local
tar.gz the operator attaches in a browser; it uploads nowhere, and the tool
tells the operator to skim it before sending because they are the last check.

**A quote-nesting bug caught in build, and it was the exact class the project's
own `check-embedded-quotes.py` exists for.** Two spots used
`tr -d '\"'"'"'` — a double-quote-and-single-quote strip written with nested
shell quoting — inside a `$( )` inside an `echo`. It was unparseable by dash
(the error walked down the file as each surface symptom was patched, the
signature of an unclosed quote), and unreadable regardless. Replaced with a
small `_unquote` helper that uses character variables (`_sq`, `_dq` from
`printf '\047'`/`'\042'`) so there is never a literal quote-inside-quote for a
POSIX parser to mishandle. The lesson the checker encodes held up: if a quote
construct is too tangled to read, it is usually also wrong.

---

## Unreleased — External security evaluation: 6 of 8 MAJOR findings fixed in source

An independent evaluation (2026-08-09, 91 files, 34,587 lines) rated the build
a strong controlled-pilot platform, not yet unconditionally MSP-production
certified, with 8 distinct MAJOR findings, ~98 MINOR (mostly two repeated
inherent-design observations), and 3 PASS. Six of the eight MAJORs were real
and fixable in source; they are fixed. The other two are the unsigned-build
state (expected for a development tarball) and a subset now partially closed.

**MAJOR — Squid startup/parser failure only warned.** A production site whose
egress proxy failed to start could complete installation with all WordPress
web access broken. Now fatal under `DEPLOYMENT_PROFILE=production`, matching the
existing CrowdSec-bouncer pattern: both a failed `podman run` and a failed
`squid -k parse` abort the install with the logs, while lab/standard still
warns. A running proxy with a broken policy is treated as worse than one that
did not start, because the firewall directs traffic to it and it does not
filter.

**MAJOR — DNS unrestricted from WordPress.** The egress firewall allowed UDP/TCP
53 to any destination, leaving a DNS tunnel open: a compromised WordPress could
exfiltrate by encoding data into lookups to a resolver it controls, bypassing
Squid entirely. DNS and NTP are now pinned to the wp-front gateway resolver
(where aardvark-dns listens) rather than any destination. Squid resolves
external names itself, so WordPress only needs to resolve `mariadb` and its few
direct-path names — all via the gateway. Off-network resolver attempts now hit
the logged drop.

**MAJOR — WASP_ACCEPT_UNVERIFIED reachable in production.** A signature-check
failure could be bypassed noninteractively. Under
`DEPLOYMENT_PROFILE=production` neither the `WASP_ACCEPT_UNVERIFIED` escape nor
the interactive UNVERIFIED prompt is now available — the only fix is a correctly
signed build. Any unverified install (only possible under standard/lab) persists
a durable `/etc/wp-install/UNVERIFIED` marker that `validate-wordpress.sh
--check` surfaces as a WARNING and `wasp-testreport.sh` banners at the top, so a
lab build can never be quietly mistaken for a verified one.

**MAJOR — Candidate read live data and could call out.** The update candidate
container mounts the docroot read-only and has a SELECT-only DB grant already,
but the evaluator noted it could still call external APIs, send mail or
exfiltrate. It now has two-layer egress isolation: at the firewall (on wp-front,
restricted to Squid + gateway DNS when egress is enabled) and at the
application (`WP_HTTP_BLOCK_EXTERNAL=true`, plus disabled cron, file-mods and
auto-updater — candidate-only, not production). A health-check boot needs no
external HTTP, so blocking all of it costs nothing and removes the whole class.

**MAJOR — Weekly self-test proved local restore, not remote recovery.** Verifying
the offsite object EXISTS is not proof it RESTORES — it can be truncated,
encrypted to a recipient whose key is gone, or otherwise unusable exactly when
needed. New `wasp-offsite-backup.sh remote-restore-drill` forces the full
round-trip: pull the actual remote object (never a local shortcut), decrypt it
with the recovery key, restore into a throwaway database, verify it is
non-empty, and record fetch/decrypt/restore timing as a real RTO. This directly
converts the project's weakest claim — recovery — from reasoning into evidence.

**MAJOR — README contradicted itself on egress.** Early sections described Squid
as the destination boundary; a later section still described port-only egress
as "may connect out to anything." Resolved with an explicit two-layer hierarchy:
Squid is the destination boundary for WordPress web traffic (the layer that
matters, since 443 is open at the port level either way), and the outbound
firewall is the coarser VM-wide port control for the host's own non-HTTP
services. Both sections now cross-reference and frame each other as complementary
layers rather than alternatives.

**Partially closed — vulnerability-exception governance.** The exception
mechanism was already digest-scoped with expiry (the core of the finding). Added
the missing half: `wasp-testreport.sh` now surfaces every ACTIVE (unexpired)
exception with its digest and lapse date, so weekly review sees what has been
accepted — an unreviewed exception is how one quietly becomes permanent policy.

**Expected, not a defect — unsigned build.** The evaluated tarball is an unsigned
development build (empty `WASP_PUBKEY`, no `MANIFEST.sha256`). That is the
correct state for a source drop; the signing path exists and is now
additionally enforced by the production profile above. A real MSP deployment is
built from a signed release.

The two-repeated MINOR themes — "permanent root tooling is a persistence target"
and "correct static content still needs runtime validation" — are inherent to a
root-run provisioner audited from source, not defects, and are answered by the
existing integrity manifest plus the standing caveat that none of this is proven
until it runs on hardware. That caveat is unchanged and remains the honest
headline: these fixes are validated by the check suite and by construction, not
yet by a disposable-VM drill.

---

## Unreleased — Squid folded into the update path (it was the one component left out)

The question was whether every component, Squid included, was in `update.sh`.
It was not — and the gap was worse than a missing dispatch line.

**Squid was not a pinnable image at all.** It ran `alpine:3.21` and did
`apk add squid` at container start, so its version was whatever Alpine's repo
served the moment the container booted. That cannot be digest-pinned (the
binary is not in the image), cannot be CVE-scanned before deployment, and
cannot be updated through the same mechanism as everything else — it was the
one container outside the entire digest-pinning security model, and it was the
container most defined by CVE exposure, having just had four mitigations added.

**Fixed by making Squid a real pinned image and wiring it in fully.** Now uses
Canonical's `ubuntu/squid`, whose digest represents a known Squid version, on
identical footing to WordPress, MariaDB and CrowdSec:

- Registry constant, pinned-version fallback, and `pinned.env` tag+digest.
- Digest-pinned at install (stage 02) alongside the others, guarded so it only
  pins when egress filtering is enabled.
- `do_squid_update()` following the CrowdSec pattern — candidate scan, clean
  stop, rename-to-rollback, run, policy-parse verification, and rollback on any
  failure. Simpler than CrowdSec in fact: Squid is on an isolated network with
  no persistent state, so there is no two-engines-on-one-port hazard.
- Present in `update.sh squid`, `update.sh all`, `update.sh digest-check`,
  `update.sh trivy`, `update.sh status`, `update.sh versions`, and the usage
  string. Verified every path the other three appear in.

**Research corrected a wrong assumption in the process.** The version guard and
a config comment claimed CVE-2025-62168 (the CVSS 10.0) requires Squid 7.2.
Canonical BACKPORTS that fix into the 6.x line — it is fixed in the
6.13-1ubuntu1.2 package — so a "must be >= 7.2" check would have wrongly warned
on a fully patched image. The guard now reports the version and points at
`update.sh squid` for currency rather than asserting a version floor the
Canonical image deliberately does not follow. The `email_err_data off` policy
workaround stays as defence in depth regardless.

The result: there is no longer any component that cannot be checked, scanned
and updated through one tool. That was the actual question, and the honest
answer required fixing the image model, not just adding a case to a switch.

---

## Unreleased — Version audit against upstream: WordPress and PHP floors bumped

A pass with a research lens rather than a re-read: every pinned version,
base image and external command checked against its current upstream state as
of August 2026, because that is the kind of staleness a self-review cannot see.

**Two real findings, both in the default version floors:**

- **WordPress default was 6.9.4; 6.9.6 shipped 2026-08-06.** The 6.9 branch has
  had active security releases (6.9.2/6.9.3 addressed security issues, and
  6.9.4 itself was reissued because not all fixes had applied). A fresh install
  on 6.9.4 was therefore born two maintenance releases behind on a branch that
  was actively patching. Floor moved to 6.9.6. Note this only affected first
  boot: `update.sh` already moves off the floor by digest after a CVE scan, so
  an operator who had run an update was current regardless.
- **PHP was pinned to 8.3, which entered SECURITY-ONLY support on 2025-11-23**
  (full EOL 2027-12-31). 8.4 is the recommended production line, with bug fixes
  through 2028-12-31. New installs should not start on the security-only line;
  floor moved to php8.4.

Both defaults are documented in the code as *starting floors, not the version
you end up on*, with the verification date and the upstream reasoning inline,
so the next person can see why the number is what it is rather than guessing
whether it is arbitrary.

**Four things checked and confirmed already correct — the more useful half of
an audit:**

- **MariaDB 11.4** is right and current. It is LTS with support to May 2029 —
  the longest runway of any release — and the bare `11.4` branch tag tracks
  patch releases (11.4.12 latest). The existing code comment that `11.4-lts` is
  not a real tag is accurate and was kept.
- **The June 2026 MariaDB Galera CVEs do not apply.** They affect Galera
  clustering; WASP is single-node and enables no clustering (the only `cluster`
  reference is a Proxmox VMID lookup). Verified rather than assumed.
- **CrowdSec v1.7.8** is the current latest (2026-05-11) and is already the
  correct security release — the code comment correctly identifies it as the
  CVE-2026-44982 WAF-bypass fix. No change needed.
- **`cscli dashboard`**, removed in CrowdSec 1.7, appears nowhere. No removed
  MariaDB config directives, no `docker-compose`, no deprecated container
  syntax. The `--allow-root` and `allow_url_fopen` uses are deliberate and
  documented, not leftovers.

All illustrative version strings in comments, examples and the Proxmox notes
were aligned too, so no reader is misled by a stale example even where it was
never functional. The point of that is not cosmetic: a comment showing
`6.9.4-php8.3` next to code that installs `6.9.6-php8.4` is a small lie that
costs the next reader time.

---

## Unreleased — Support runbook that supports everyone, tiered by reader

`SUPPORT-RUNBOOK.md` — the gap the project's own assessment kept naming: a
troubleshooting guide for the person who is *not* the author, so an incident
does not route to whoever wrote the system.

Structured by who is reading it, not by subsystem, because that is what decides
what a reader can safely do:

- **Tier 0 — Anyone.** A client or account manager, no command line. Deliberately
  cannot break anything: it is all looking and reporting. Covers the three real
  Tier-0 events — site looks down, cannot log in, got an alert email — with an
  emphasis on reporting the exact error rather than "it's broken", because a 502
  and a 403 send a technician to entirely different places. Includes what never
  to do: stop retrying a password before CrowdSec bans you, do not install a
  plugin to fix an outage.
- **Tier 1 — On-shift tech.** A symptom-to-action table keyed on what the client
  actually says, each row naming the first check and the likely fix. The 403
  tree gets its own walkthrough because it is the most common WASP-specific call
  and has three distinct causes. Un-banning, the console escape hatch, and an
  explicit "stop before changing something you don't understand" with what to
  hand up.
- **Tier 2 — Engineer.** The failures Tier 1 correctly does not attempt:
  container-dies-on-start, CRITICAL-after-obvious-fixes, the ordered compromise
  response (with the reminder that quarantining first destroys the timeline),
  restore, rollback, integrity verification. Ends with a "needs you
  specifically" list — the judgement calls that have no runbook entry on
  purpose, because some decisions should not be made by someone following a
  script.

Writing it did what a runbook should: it forced verification that every command
it names is real. That surfaced a genuine regression — `validate-wordpress.sh
--check`, the single most-referenced command in the runbook and the health
signal the whole fleet-monitoring story depends on, had been lost from the file
when an earlier edit aborted mid-write. Restored, with the Prometheus mode, and
re-verified. A runbook that points at a command which no longer exists is worse
than none, and the doc-vs-code check plus this pass is what caught it.

Cross-linked from the MSP runbook (the business layer), the incident playbook
(compromise response), and the README, so each points to the right companion
rather than duplicating it.

---

## Unreleased — Fleet management: a researched decision, not a build

Whether WASP needs to build a central aggregator, or use Pulse for per-VM pod
status. Researched rather than assumed, and the answer is: build almost nothing.

`docs/FLEET.md` lays it out as three separate problems, because conflating them
is how you build a monitoring product instead of running a hosting business:

- **Is the VM alive?** Pulse — one LXC on the Proxmox host, auto-discovers
  guests via the API, shows every VM's CPU/RAM/disk/up-down with console links
  and downtime alerts. The visual pod-status dashboard, free, self-hosted,
  nothing installed on the VMs. Blind to everything inside the guest, which is
  exactly the set of failures WASP catches and which never show as a red VM.
- **Is WASP healthy inside?** The seam nothing off-the-shelf covers, tiny
  because `validate-wordpress.sh --check` already emits the signal. Recommended
  start builds nothing: the existing heartbeat and `--check` fed to a hosted
  checker is complete fleet monitoring today. A read-only aggregator is a later
  option if that gets noisy — status only, never fleet credentials.
- **Is WordPress maintained?** MainWP if you want central updates and reports,
  self-hosted, carrying an explicit warning: every tool in this category holds
  a key that controls every connected site, a single point of compromise for
  the whole portfolio, in tension with WASP's no-single-owner design.

The recommendation, stated as a principle: monitor with tools that observe, not
tools that control. WASP's value is that no component owns the fleet; fleet
management should preserve that, not undo it with one dashboard holding every
key.

**`validate-wordpress.sh --check --prom`** added so the scale path is real:
the same health signal as Prometheus text with stable metric names
(`wasp_health`, `wasp_disk_percent`, `wasp_backup_age_hours`,
`wasp_container_up`), for a textfile collector or scrape endpoint.

No aggregator VM was built, deliberately — the trigger is real pain with the
zero-infrastructure option, not anticipation of it.

---

## Unreleased — Credential rotation, and a health code for monitoring

Two gaps that separate "works" from "an MSP can run a fleet of these".

**`wp-rotate-secrets.sh`** closes the sharpest one. The incident playbook said
"rotate every credential" and gave no way to do it — so the moment rotation
matters most, just after a compromise, was the moment an operator was
hand-editing several config files under pressure, hoping they caught every
copy. A missed copy is either a broken site or a credential the attacker still
holds.

The database password is the hard case because it lives in more than one
place: the container environment and the MariaDB grant. The tool changes
MariaDB first, then the environment, then restarts WordPress — an order that
keeps the site serving throughout, because MySQL does not drop the live
connection when the password changes. It verifies the new password
authenticates before committing and rolls both back if it does not. Generated
passwords are drawn from a shell- and SQL-safe alphabet, so no value can break
an env file or a SQL statement.

It refuses to rotate the age backup key, loudly. Every existing backup was
encrypted to the current key; a new key cannot read them, so rotating it
discards the backup history. That is a re-encryption workflow, not a rotation,
and pretending otherwise would lose someone their backups.

**`validate-wordpress.sh --check`** gives monitoring a number instead of a
report. One line, standard exit codes — 0 healthy, 1 degraded, 2 critical — so
Nagios, Zabbix, Checkmk or a cron poller can watch the VM without parsing
anything. It checks the four page-worthy conditions: containers up, database
answering, disk under 90%, newest backup under 26 hours. The rest of the
validator is diagnosis for humans; this is alerting for machines, and mixing
the two is why so many health checks are too chatty to alert on.

It complements the heartbeat rather than duplicating it: `--check` reports the
VM is *unhealthy*, the heartbeat's absence reports the VM is *gone*. An on-box
check cannot detect its own host being down, and an off-box heartbeat cannot
see disk usage. Both, or a blind spot.

`MSP-RUNBOOK.md` now maps both `--check` exit codes to severities, and the
decommissioning section documents rotation as tooled rather than manual.

The doc-coverage check earned its place again — it failed the build twice on
this tool, once for no documentation and once for prose that described the
behaviour without naming the command. Both are real: a tool documented only
inside a code fence is undiscoverable by anyone searching for it.

---

## Unreleased — Perimeter test wired into the report, off-box by default

`wasp-testreport.sh --perimeter <url>` runs the external harness as a section
of the full report, so one command spans interior and perimeter.

The wiring resolves a real tension rather than papering over it. The harness
lives in `tools/`, deliberately outside the deployable payload, so a
compromised VM does not contain a ready-made scanner — which means it is not on
the VM for `--perimeter` to call. Rather than auto-installing it and undoing
that, the report treats its absence as **correct**, and prints the two commands
to run it from a Kali box, including the `--ip` form that tests WEB_CIDR.

It is also honest about vantage. Even when the harness is present on the VM
(because the operator copied it there), the report states plainly that this
host is on the LAN and probably allow-listed, so admin endpoints may answer
here that an outside attacker cannot reach — and that the real access-control
test is still from off-LAN. A green perimeter section from the VM is not
allowed to imply more than it shows.

This is deliberately not folded into `test/run-all-checks.sh`, which runs at
build time in the sandbox and lints shell against no live target. A perimeter
test needs a reachable VM and makes real HTTP requests; it belongs in the
on-VM report, not the build-time linter. The two harnesses answer different
questions and are kept separate on purpose.

---

## Unreleased — External validation harness for Kali

`tools/wasp-pentest.sh` — run from a Kali box against a WASP VM you own, to
confirm the controls WASP claims actually fire from an attacker's position.
Every defensive claim becomes a probe with an expected result: admin surface
refused, XML-RPC disabled, no username enumeration, headers present at the
edge, no exposed files, rate limiting returning 429 rather than the field
bug's 503, TLS floor, and — with `--ip` — whether WEB_CIDR really restricts
direct access to the proxy.

**Deliberately a validation tool, not an attack tool**, and the line is
explicit in the code and the doc. It makes ordinary HTTP requests and checks
responses. No exploit payloads, no credential wordlists, no injection strings,
no traffic flood. The one rate-limit probe is eight spaced requests — enough to
see the limiter engage without flooding anything or risking a real lockout.
Every request identifies itself as `wasp-pentest/1.0` in the target's logs.

Confirming a control fires needs one well-formed request with a known expected
answer. The moment such a tool needs a wordlist or a CVE payload it has stopped
validating the owner's system and started being useful against systems that are
not theirs — a different tool with a different purpose, and not this one.

**Authorisation is enforced, not assumed.** The script requires the operator to
type `I OWN THIS` before sending anything, with the CFAA named. That prompt is
the boundary between security testing and an offence.

**It is honest about its vantage.** Egress filtering, CrowdSec's ban list,
backup encryption and malware scanning live inside the VM and cannot be seen
from outside; the harness says so and points at the VM's own commands rather
than pretending to cover them. And it treats *where you test from* as the
substance of the access-control test: an allow-listed address is expected to
reach wp-admin, an unauthorised one is not, and the difference between the two
runs is the control working.

Placed in `tools/`, outside the deployable payload, so it is never installed on
the VM it tests. Verified against a mock hardened endpoint: the hardened
responses pass and unhandled paths correctly fail.

---

## Unreleased — Forensic audit: CWE-377, and four Squid CVEs the config ignored

An audit against known issue classes rather than a re-read of my own comments.

**Predictable temporary files (CWE-377), eight instances.** Root-run scripts
wrote error output to fixed paths — `/tmp/.age.err`, `/tmp/.offsite.err`,
`/tmp/.nfterr`, `/tmp/.offsite.log`. Any local user can pre-create one of
those as a symlink and have root truncate whatever it points at. The
dot-prefix hid them from `ls` and from nothing else. All now `mktemp` with a
trap; the pre-existing function-local trap in `wasp-offsite-backup.sh` was
checked rather than assumed and survived.

**Four published Squid CVEs, none mitigated by the config I wrote:**

- **CVE-2025-62168, CVSS 10.0** — HTTP credentials were not redacted from
  error pages, letting a remote client harvest tokens used by backend
  applications. Fixed in Squid 7.2; `email_err_data off` is the vendor's
  workaround and is now set, with an install-time version check that says
  plainly when the running version predates the actual fix.
- **CVE-2025-54574** — heap overflow in URN handling, remote code execution,
  everything before 6.4. `http_access deny URN`.
- **CVE-2026-47729** — out-of-bounds read in the FTP gateway leaking data
  between sessions. `http_access deny FTP`.
- **CVE-2026-50012** — heap overflow via crafted cache_digest replies.
  `digest_generation off`.

Disabling unused protocol handlers is worth doing beyond these specific
issues: the next flaw in a parser this deployment never invokes is one the
configuration is already immune to.

**And the fix reproduced the exact bug its own comment warns about.** The URN
and FTP denies were first placed with the other CVE mitigations near the end
of the file — *after* `http_access allow`, where they would never be
evaluated. An allowed source requesting a `urn:` URI would have matched the
allow first and the deny would have been decorative. Caught by re-reading the
rendered order, and now enforced by a check that no specific deny follows any
allow.

**Dead code:** one orphaned function removed. Four more flagged were
cross-file false positives — `msg_ok` alone is used 67 times — verified before
deleting anything, since a per-file sweep cannot see cross-file use. No
dangling `${PAYLOAD_DIR}` references. The two remaining TODO markers are prose
inside explanatory comments, not unfinished work.

**Clean:** no secrets in host-visible argv (database passwords expand inside
the container), no `eval` on non-constant input, no TLS verification bypass,
no world-writable permissions.

---

## Unreleased — Import pipeline diagram, and a coverage check that is not fooled by a mention

Asked where the import section was in `ARCHITECTURE.md`. It was not there —
`wp-import.sh` existed only as four leaf nodes in the day-2 tooling map.

**The coverage sweep from the previous entry reported it as present**, because
grep found the string. That is the same failure as the checks which confirmed
a firewall rule was *present* rather than *effective*: presence is the easy
question and rarely the useful one, and here it produced a confident "✔" for a
multi-stage pipeline with no representation at all.

**Section 7 added: the import pipeline**, because the ordering *is* the
security property and a list of tool names cannot show ordering. The diagram
follows the archive from inbox through index-only inspection, bounded
extraction outside the docroot, file and dump scanning, the graded gate,
normalisation and re-hardening — with the refusal paths drawn rather than
described.

Sections renumbered 1–8; `3b` was a leftover from inserting the egress
boundary.

**`test/check-doc-coverage.py` added**, and written to distinguish *mentioned*
from *documented*: a tool counts only if it appears in prose outside code
fences and diagrams, not merely once as a node label. It immediately found two
more that the grep-based sweep had passed — `wasp-testreport.sh` and
`wp-notify.sh`, both operator-facing and both only ever named.

Then it caught a third case on the fix itself: the new alerts section
described what `wp-notify.sh` does without naming it outside a code fence.
Technically documented behaviour, undiscoverable by anyone searching for the
command. Fixed by naming it in the prose.

Internal helpers invoked only by cron are listed as exempt rather than
silently ignored, so the exemption is a decision someone can disagree with.

---

## Unreleased — Documentation brought level with the code

A coverage sweep rather than a tidy-up. Four things were missing entirely and
two of them mattered.

**`ARCHITECTURE.md` gains a seventh diagram: the egress boundary.** It shows
the eight-stage policy chain in evaluation order, the three paths that are
blocked (direct :80/:443, raw sockets, the database container), and states in
prose why the order is not cosmetic — a hard deny placed after the allowlist
can be overridden by a wildcard, which is how a metadata endpoint becomes
reachable.

The component diagram gains Squid; the tooling map gains `wasp-egress.sh`,
`wp-import.sh`, `wp-forensics.sh`, `wasp-testreport.sh` and the heartbeat.
Six shipped tools had no representation at all — the same drift that was
fixed once already, which suggests the check should be automated rather than
repeated by hand.

**`INCIDENT-PLAYBOOK.md` did not mention `wp-forensics.sh`** — the tool most
likely to be reached for during an actual incident. Worse, the CRITICAL
malware sequence had quarantine at step 2, before any timeline capture. That
ordering destroys the correlation: the file's mtime is the anchor for
everything around it, and once it moves the anchor becomes the quarantine
time. Timeline capture is now step 2 and quarantine step 3, with the reason
stated inline so nobody reorders it.

It also gains an egress step — a compromised site calling out is often the
clearest evidence of what the payload was *for*, and the denial log records
attempts that succeeded at nothing.

**`MSP-RUNBOOK.md` gains a client-onboarding section.** Inspect and scan
before quoting the work: a backup with a webshell in uploads and code in
autoloaded options is a cleanup engagement, not a migration, and discovering
that afterwards is how a fixed-price migration becomes unpaid incident
response.

**Two commands were documented nowhere at all: `web-allow` and `admin-rule`.**
Both are lockout recovery, which is the worst possible place for an
undocumented command — they are needed precisely when the operator cannot
reach the system to go looking. Now in the README with the reasoning, and in
the playbook's lockout table.

The sweep itself is worth keeping as a habit: a matrix of every feature
against every document, so "documented nowhere" is a result rather than
something noticed by accident.

---

## Unreleased — Egress control: Squid + firewall enforcement

Implements the WASP Egress Control Plan. The outbound firewall added earlier
restricts which **ports** WordPress may use; this restricts which
**destinations**, which matters because 443 is open either way and 443 is
where exfiltration goes.

**HTTPS is filtered without decrypting anything.** A client opening an HTTPS
connection through a proxy sends `CONNECT host:443` in plaintext before the
TLS handshake, so `dstdomain` allowlisting works with no SSL Bump, no
certificate authority on the VM, and no ability to read the traffic. TLS
interception was a stated non-goal and is not needed to get the property.

**The firewall half is the one that matters.** `WP_PROXY_HOST` is honoured
only by code that chooses to honour it — a plugin calling `fsockopen()`, or
`curl` without `CURLOPT_PROXY`, ignores it completely. Without an nftables
rule the proxy filters only well-behaved traffic, which is not the traffic
anyone is worried about. wp-front may reach `10.89.10.2:3128` and DNS/NTP;
everything else outbound is logged and dropped, and Squid alone may reach the
web.

**ACL order is the security property, not presentation.** Source, then
method/port, then hard deny, then IP literals, then threat list, then
allowlist, then maintenance, then deny all. Every deny precedes every allow —
a hard deny placed after the allowlist can be overridden by a wildcard entry,
which is how a metadata endpoint becomes reachable because somebody
allowlisted too broadly.

Cloud metadata is denied **by address**, not only by name, because the
property has to survive a request straight to `169.254.169.254` — which is
exactly what an SSRF payload does. Bare IP literals are refused outright:
there is no legitimate WordPress update that needs one, and an IP request
bypasses every name-based rule below it.

**`wasp-egress test` proves enforcement rather than reviewing configuration.**
Ten checks, and the important ones remove WordPress's proxy settings and
confirm egress *still* fails. That is what distinguishes a firewall enforcing
a boundary from an application politely observing one. It also covers a raw
`fsockopen()`, a CONNECT to port 22 on an allowlisted host, and the database
container reaching anything at all.

**Maintenance windows, no open mode.** A window needs a reason of at least ten
characters, is capped at 120 minutes, records who opened it, emails the fact,
and closes itself. Expiry is evaluated on every command rather than by a
timer, so a window cannot outlive its duration because a cron job did not run.

**Discovery never auto-promotes.** Denied destinations are reported and
classified by hand — REQUIRED, MAINTENANCE, UNNECESSARY, SUSPICIOUS. An
allowlist grown by accepting whatever asked for access is not an allowlist,
and a destination the operator cannot account for is a finding.

**A test-harness bug caught by the embedded-quote check**, and fixed as a
class rather than an instance: `_t` took its command as a string and `eval`'d
it, so every nested quote had to be escaped correctly twice — and one was not.
Rewritten to take arguments. A test harness whose own quoting can silently
change what it runs is not a test harness.

The starting allowlist is deliberately short and says what it excludes and
why: Gravatar, font CDNs and the rest of the CDN estate are common
exfiltration paths, and a site that visibly breaks without one has just told
you about a dependency you did not know it had.

---

## Unreleased — Import: the gate, normalisation and re-hardening

The destructive stages, and the ones where the safety rails matter more than
the feature.

**The gate is graded, not binary.** Refusing outright would be wrong — people
import compromised sites deliberately, in order to clean them — and
proceeding silently defeats the tool's only purpose. Unscanned refuses;
CRITICAL refuses without `--force`; HIGH refuses without `--accept-findings`;
every override is recorded with who made it.

**A backup of the current database is mandatory**, taken before anything is
replaced, and the import refuses if it fails. An import without a way back is
a replacement.

**Normalisation is where most of the safety comes from**, and it works by
discarding rather than inspecting wherever a good replacement exists. Core
comes from the pinned image; `wp-config.php`, `.htaccess` and mu-plugins are
withheld — mu-plugins especially, because they are active on arrival with no
activation step to withhold. Executable files in uploads are quarantined as
evidence rather than deleted.

**Re-hardening runs because an import undoes hardening.** `home` and `siteurl`
are rewritten for this deployment, salts regenerated — invalidating every
session the source site had, which is the point — scheduled tasks cleared, and
administrators listed with the observation that any unrecognised account is
persistence that outlives deleting the file which created it.

**A real bug found while testing, in code written minutes earlier.** The table
prefix rewrite matched single-quoted meta keys only. `wp_capabilities`,
`wp_user_level` and `wp_user_roles` are stored as meta **values** and carry the
prefix, so rewriting table names alone imports every user with no capabilities
— the classic "changed the prefix and lost admin access", presenting as a
completely successful import.

Worse, the first fix only handled single quotes: `mysqldump` emits those, but
phpMyAdmin, Adminer and several backup plugins emit double, so dumps from the
most likely sources would still have locked the operator out. Now
quote-agnostic, verified against both styles.

That is the second time in this feature that a quote-style assumption would
have produced a silent failure in exactly the case that matters. Worth
recording as a pattern rather than two coincidences: **SQL dumps are not one
format**, and any check or rewrite against them needs testing against more
than the exporter that happened to be to hand.

---

## Unreleased — Import: bounded extraction and dump scanning

Steps 2 and 3 of the import design. Together with `inspect` this answers
"what is in this backup, and is it safe" without writing anything to the live
site.

**Extraction treats the archive as hostile.** Hostile-member checks are
re-run rather than assumed — a check that only fires when the operator
remembers to run `inspect` first is not a control. Ownership and permission
bits from the archive are never honoured (`--no-same-owner`,
`--no-same-permissions`): a setuid binary or root-owned file inside a client's
backup is not something to reproduce faithfully. Disk headroom is verified
before writing, because running out mid-extract leaves a half-populated
staging directory *and* a disk too full for the live site to write its own
logs.

**Everything extracted has its execute bit removed.** The staging tree is
never served and nothing in it should run, so removing the bit costs nothing
and eliminates a class of accident — including a script or an operator
invoking something from the archive without meaning to.

Duplicator's installer is deleted at extraction rather than at import. There
is no stage at which keeping it is useful.

**The dump is scanned as a file, before it is loaded.** Loading it and then
querying it is the same error as extracting into the docroot: by the time you
look, the thing being checked for has already happened. Three checks, each
for something most import tooling ignores entirely:

- **Code in autoloaded options** — runs on every page load, invisible in the
  filesystem, survives any file-level clean.
- **Suspicious scheduled tasks** — the `cron` option re-creates files after a
  clean, which is why malware appears to "come back" and why the operator
  concludes the clean failed.
- **Administrator rows** — persistence that outlives deleting the file that
  created the account.

**A real fragility fixed during testing.** The cron pattern matched
single-quoted option names only. `mysqldump` emits single quotes, but
phpMyAdmin, Adminer and several backup plugins emit double — so the check
would have passed silently on those dumps, for the persistence mechanism most
likely to be missed. Now quote-agnostic, verified against both styles and
against a legitimate `wp_version_check` entry, which correctly does not match.

Tested end to end against a constructed infected backup: webshell in uploads,
Duplicator installer, mu-plugins, core files, a poisoned autoloaded option, a
malicious cron entry and a rogue administrator row. Every one was reported at
the right severity.

`check-grep-count.py` fired a fifth time on the same idiom, again minutes
after the check had passed.

---

## Unreleased — `wp-import.sh`: ingest and inspection

Steps 1 and 2 of `docs/IMPORT-DESIGN.md`, chosen first because they are the
only part of the import pipeline with **no destructive failure mode**.
Everything after them writes to disk; this only reads.

**Ingest reuses what is already configured.** `fetch s3` uses the same rclone
remote set up for off-VM backups — a second set of credentials for the same
bucket is a second thing to rotate and forget. Also `fetch url` with an
optional checksum, and an SFTP inbox at
`/var/lib/wasp-import/incoming`, group-writable by the admin user so a
drag-and-drop transfer does not stall on permissions. That is the most common
reason a non-technical handover gets stuck.

`fetch url` detects an HTML share page masquerading as an archive and says so.
Without that the failure surfaces three steps later as an unreadable archive,
and nobody connects it to having copied the wrong link.

**`inspect` never extracts.** Reading an index is safe; extraction is where
path traversal, symlink escapes and decompression bombs happen. Checking
against the listing means a hostile archive is refused while its contents are
still only names.

Refused outright, no override: `../` members, absolute paths, symlinks. A
backup does not need any of them, so there is no legitimate case to
accommodate.

Flagged: executable PHP in uploads (the strongest single indicator the source
was compromised), Duplicator's `installer.php`, mu-plugins (active on arrival,
no activation step to withhold), `wp-config.php` and core (both discarded at
import in favour of this VM's own), and the expansion ratio against free disk
— because running out mid-import leaves a broken site *and* no import.

Verified against real archives: a clean one passes, one with a webshell in
uploads warns, and the traversal/symlink checks fire on the listing rather
than on extracted files.

`.wpress` is detected and declined with instructions, rather than half-handled.
It is a custom binary format and a shell reader for fixed-width headers is
unpleasant enough to be worth deferring — saying so is better than a partial
implementation that fails obscurely.

---

## Unreleased — Three operational gaps closed

**WordPress now waits for MariaDB to accept connections**, not merely for its
service to have started. `need mariadb-container` satisfies OpenRC as soon as
`podman start` returns, which is 20–60s before the database is ready — a live
VM was observed at `mariadb Up 22 minutes (starting)`.

WordPress reconnects per request so this was self-healing, but the visible
symptom was "Error establishing a database connection" for the first minute
after a reboot: a message that sends people hunting a database fault that does
not exist, appearing at exactly the moment someone is checking whether the
reboot worked. Capped at 60s, then it starts anyway — a container that is up
and erroring is more diagnosable than one that never started.

**`wp-notify.sh --heartbeat` closes the only gap nothing else could.** Every
check in this project runs *on* the VM, so a VM that is off, unreachable, or
on a dead hypervisor reports nothing, and silence is indistinguishable from
health. An external dead-man's-switch inverts that: absence of a ping is the
signal, which is precisely what an on-box check cannot produce.

It verifies WordPress serves and MariaDB answers **before** pinging. A
heartbeat proving only that cron ran would report healthy through a completely
broken site — worse than none, because it converts an outage into a false
assurance.

**`wp-hardening.sh tls` checks certificate expiry from outside.** TLS
terminates at the proxy, so the VM cannot see its own certificate and an
`openssl` check against loopback would test nothing. Going to the public
endpoint also confirms the domain resolves and the proxy answers.

Warns at **14 days rather than 30**, because Let's Encrypt renews at 30 — a
warning there fires on every healthy certificate and is filtered away within a
week. At 14, automatic renewal has had its chance and has not taken it. The
failure message names the most likely cause: an ACME challenge blocked by a
dotfile deny rule, since `/.well-known/` begins with a dot.

`check-heredoc-backticks.py` caught backticks in the new init-script heredoc —
the fourth time that check has fired on the same class, and the third time in
code written minutes after running it.

---

## Unreleased — Gap analysis: disk exhaustion was the sleeper

A systematic pass rather than a summary. The most serious finding is
unglamorous.

**Nothing ever reclaimed dead container images.** Every `update.sh` left the
superseded image on disk — roughly 700 MB each, so five updates is 3.5 GB on
a 20 GB volume. The failure mode is a site that stops working months after an
update, for reasons that look nothing like an update: MariaDB refuses writes
before the disk is actually full, and none of the resulting errors mention
disk.

`update.sh` now prunes dangling images, placed carefully — **after** the
post-cutover health check passes and `wordpress-old` has been removed,
because the old image *is* the rollback path until that moment. Filtered to
`dangling=true` only, so nothing still referenced by a container or pinned in
`pinned.env` is touched; a blunt `image prune -a` would delete exactly what a
rollback needs.

**Disk usage was reported and never acted on.** `wp-hardening.sh disk` shows
what is consuming the volume and what is reclaimable; `disk-check` runs twice
daily and emails once above **80%** — not 95%, because a backup that runs out
of space leaves you with neither the space nor the backup.

**Five gaps recorded in `TODO.md` rather than left implicit:**

- **Boot ordering says "started", not "ready".** `need mariadb-container`
  waits for the service, and `podman start` returns before MariaDB accepts
  connections. A live VM showed `mariadb Up 22 minutes (starting)`. Usually
  self-healing, since WordPress reconnects per request, but the first requests
  after a reboot fail.
- **Nothing knows whether the site is reachable.** Every check runs *on* the
  VM; a VM that is off cannot report that it is off. A heartbeat to an
  external dead-man's-switch would close it — absence is precisely what an
  on-box check cannot detect.
- **No secret rotation.** The incident playbook says "rotate every credential"
  and provides no means to. After a compromise that is manual, touches several
  files that must stay in step, and is the shape of task that gets half-done.
- **TLS expiry is unmonitored.** It terminates at the proxy, so the VM cannot
  see the certificate at all; the first sign of a broken renewal is a visitor's
  browser warning.
- **Restore has not been proven end to end.** The self-test proves a *local*
  backup restores. Nobody has taken an *encrypted, off-VM* copy, decrypted it
  elsewhere, and restored it — and only that second claim is the one being
  made to a client.

---

## Unreleased — Lynis profile, quarantine timeline capture, and triage of the rest

**`lynis-custom.prf`** ships with documented exclusions. Lynis audits a
general-purpose Linux server; this is a single-purpose Alpine VM running three
containers, and several of its findings are structurally impossible here —
separate partitions on a single-qcow2 guest, GRUB on a hypervisor-booted
system, a host web server when Apache runs in a container.

Every skip carries its reason, and the file states the rule for adding to it:
a skip needs a justification that survives being read back in six months by
someone who did not write it. "Noisy" is not one. If the honest reason is "we
have not fixed it yet", it belongs in `TODO.md` as a known gap — a profile
that hides real findings makes the score say the opposite of the truth.

Time synchronisation is explicitly **not** skipped, with a note saying so,
because TLS validation and log correlation both depend on the clock and
somebody will eventually try to suppress it to tidy the report.

`wp-hardening.sh lynis [run]` reads the score and warnings, and says plainly
that the index compares against a general-purpose profile: a trend to watch,
not a target to chase, since digest pinning, the internal database network and
the signed manifest are all invisible to it.

**Quarantine now captures the timeline first.** The file's mtime is the anchor
for everything around it, and once it moves that anchor becomes the quarantine
time instead. This is the step people skip under pressure and cannot recover
afterwards.

**`wp-malware-scan.sh purge [days]`** disposes of old quarantined samples,
kept separate from quarantine deliberately: containment is a decision made in
minutes, disposal is one made after the investigation, and merging them is how
evidence leaves in the same motion as the threat. Timeline captures and the
manifest are always kept — a few kilobytes, and the only record once the files
are gone. Requires typing `PURGE`, and records the purge itself.

**Four ideas triaged in `TODO.md` with reasons rather than silence:** AIDE
(largely redundant against a pinned image and a signed manifest, and its
database is re-baselined by every nightly `apk upgrade`); `lynis_extra=auditd`
(installing a daemon nothing reads, to raise a number, is the argument against
it); LUKS (protects only against a stolen disk image, and every variant either
breaks unattended boot or keeps the key beside the data — Proxmox
storage-level encryption is the honest answer, and off-VM backups are already
age-encrypted where the data is genuinely exposed); and the header-comment
refactor (accepted in part — move historical narrative out, keep decision
rationale inline, because those comments are repeatedly what made a bug
findable).

---

## Unreleased — CTI: timeline enrichment and opt-in ban enrichment

Two additions requested after the base lookup landed, both shaped by the same
40-per-month constraint.

**`wp-forensics.sh timeline --enrich`** looks up the distinct public addresses
appearing in a timeline window. Opt-in per run rather than automatic, because
a window containing a dozen scanner IPs would otherwise spend a quarter of the
monthly budget answering a question nobody asked. Private, loopback and
container addresses are filtered out — they cost a lookup and CTI knows
nothing about them.

**`wp-hardening.sh cti-watch`** enriches new bans and emails them, off unless
enabled at install. It considers **login brute-force bans only**, never
generic `http-probing` decisions: an address that reached the login form and
failed repeatedly is targeting this site, whereas a probing ban is noise
hitting everyone and enriching those is exactly how a month's budget vanishes
in a day.

**The installer defaults ban enrichment to NO below 100 lookups/month**, says
plainly that it is likely to exhaust the budget at the free tier, and points
at the on-demand commands instead. Above that it defaults to yes. Recommending
a feature the operator's quota cannot sustain would be worse than not offering
it.

**`cti-lookup`** added as a machine-readable form sharing the same cache and
the same budget counter. A second code path with its own accounting is how a
quota gets spent twice over, so the interactive command, the timeline
enrichment and the ban watcher all go through one.

The enriched ban notice ends by pointing at
`wp-forensics.sh timeline | grep <ip>` — CTI says what an address does
globally and nothing about what it did here, and those are different
questions.

The CTI key is written to `/etc/wp-install/cti.conf` at 0600 and deliberately
**not** to `vars.sh`, which several tools source and which gets read during
troubleshooting.

---

## Unreleased — CrowdSec CTI enrichment, built around a quota that is 37x smaller than assumed

Requested from the task list, which cited the 2024 announcement: *"request
information up to 50 times a day."* Checking the current documentation first
found that figure is out of date. It is now:

> **Community Plan Free Key — 40 / month.** Unused quota does not roll over.

Roughly **1.3 lookups per day**, not 50. Building against the old number would
have exhausted a month's budget in an afternoon on a site with ordinary
scanner traffic — and the failure would have surfaced as a 429 at the moment
an address actually mattered.

So the quota is the design constraint rather than a footnote:

- **Not wired into ban notifications**, which was the obvious first use and is
  wrong at this quota. A WordPress site bans dozens of addresses a day and
  nearly all are commodity scanners; spending the month confirming that leaves
  nothing for the one that matters. It is an operator command for the address
  in a malware timeline or a repeat offender that reached the login form.
- **Cached 7 days.** CTI describes weeks of observed behaviour, so a
  same-week repeat lookup buys nothing and costs a lookup.
- **A local counter refuses at the budget** rather than letting the API
  refuse. Discovering the quota is gone during an investigation is the failure
  worth designing against; a cached answer is offered instead where one
  exists.
- `cti-key <key> <budget>` for paid tiers, so the guard scales rather than
  being hardcoded to the free figure.

Two behaviours worth calling out in the output. A **404 is informative**, not
an error: the address has not been seen attacking anyone in CrowdSec's
network — not innocence, but not a known mass-scanner either. And
**`false_positives` is surfaced prominently**, because CTI flags crawlers,
monitoring services and CDNs, and permanently banning Googlebot is a
self-inflicted outage.

The output ends by pointing at `wp-forensics.sh timeline`, because CTI
describes what an address does globally and says nothing about what it did to
this site — which is the question an operator is usually actually asking.

Parsing verified against a realistic smoke response, including the
`target_countries` percentage sort and empty-array handling for behaviours and
attack details.

`check-grep-count.py` caught a third instance of
`$(grep -c ...) || echo 0` in this new code — the same idiom, written again by
the person who wrote the check, minutes after running it.

---

## Unreleased — `wp-forensics.sh` and the MSP runbook

Two items from the operator's own task list, and the ones described in most
detail there.

**`wp-forensics.sh`** assembles a timeline from sources already on the VM:
malware findings, the quarantine manifest, file mtimes (uploads and mu-plugins
first, because a change there is almost never legitimate), login-guard events,
Apache denials, POST requests, CrowdSec decisions, and backup timestamps as
the "last known clean" anchor.

It answers what the scanner cannot — *when did this appear, and what was
happening then*. The shape that makes it worth having:

```
21:54:31  POST           203.0.113.9 /wp-content/plugins/x/upload.php 200
21:55:31  file-changed   wp-content/uploads/2026/08/shell.php
21:55:51  scan-CRITICAL  Executable PHP inside uploads
```

Four subcommands: `timeline` (with `--around <file>` for ±1h about a specific
finding, and `--json` for the governance mail), `since-backup`, `admins`, and
`entry-class` — the uploads / plugin / admin / core decision tree written out.

**Three deliberate limits, stated in the tool rather than the docs:**

- **It is not a patient-zero report.** It places events side by side and
  leaves the inference to the operator. Correlation inside a ten-minute window
  is suggestive and routinely wrong, and a tool that asserted a conclusion
  would be confidently wrong on precisely the occasions that matter.
- **It reports where its evidence runs out.** Logs rotate hourly; an intrusion
  older than retention leaves file and database timestamps but no HTTP
  context. Presenting a short window as a complete one is how an investigation
  reaches the wrong answer.
- **It only reads.** Nothing modifies, deletes or quarantines. Deciding what
  happened and acting on it are separate steps, and merging them is how
  evidence gets destroyed by someone in a hurry.

`wp-malware-scan.sh`'s CRITICAL remediation now opens with
`wp-forensics.sh timeline --around <file>` — before quarantine, because the
timeline is the thing quarantining makes harder to reconstruct.

**`MSP-RUNBOOK.md`** covers RTO/RPO with the defaults this system actually
delivers, severity levels mapped to the alerts that exist, change control,
exception review and decommissioning.

Two things it says that a template would not. The **compromise RTO is
deliberately vague**, because restoring takes minutes while establishing when
the compromise began — which decides which backup is clean — takes as long as
it takes, and a tight RTO is what pressures someone into restoring a backup
that still contains the backdoor. And the client-facing summary has a
**"cannot" column**: no guarantee against compromise, nothing detects a
backdoor written for this site, ~46% of plugin vulnerabilities have no patch
at disclosure. A client who believes they bought immunity will be angry about
the wrong thing.

Decommissioning is ordered so the last step destroys the evidence for the
earlier ones, and it keeps the stopped VM through a retention period, because
"one more thing from the old site" arrives after shutdown rather than before.

---

## Unreleased — WEB_CIDR takes a list; admin can reach the VM directly

Reported: restricting 80/443 to the proxy produced a **403 on wp-admin** while
the public site kept working, from addresses explicitly on the allow list.

The cause is the fail-closed rule added earlier. Through the proxy, Apache
only knows the client because `X-Forwarded-For` told it. When that
substitution is not happening, Apache sees the **proxy's** address — and the
rule now explicitly denies it. Before, that same condition silently allowed
everyone; now it denies everyone, including the operator. Failing closed is
right, and this is what failing closed costs when the substitution is broken
rather than merely absent.

**The operator's proposed fix was the correct one**, and better than repairing
the substitution: allow their own addresses to reach 80/443 **directly**,
alongside the proxy. A direct request has no proxy in the path, so there is
nothing to substitute and nothing to get wrong. Apache reads the real client
address off the connection.

External visitors are still funnelled through the proxy, because their
addresses are not on the list — the property that was wanted is kept.

- `WEB_CIDR` now accepts a comma-separated list, which nftables treats as an
  anonymous set in both the input and forward rules.
- The installer offers this automatically when the proxy lock is chosen,
  pre-filled from the admin CIDR and extra admin IP already given, with the
  reasoning stated: without it, every admin request depends on the proxy
  passing a header correctly, and the failure mode is a 403 on a site that
  otherwise looks completely healthy.
- `wp-hardening.sh web-list | web-allow <ip> | web-deny <ip>` manages it live.
  It edits **both** the input and forward rules — editing one leaves them
  disagreeing, and the forward rule is the one that actually decides for a
  published container port. It refuses to remove the proxy address, since
  that takes the site offline for every visitor rather than just the
  operator, and it validates with `nft -c` before applying, restoring the
  backup if the edited ruleset does not parse.

---

## Unreleased — Security headers were set on the VM and never reached the internet

An external scan of a live deployment, alongside a clean local report
(12 pass, 0 fail), showed something the VM's own checks cannot see:

```
contentSecurityPolicy : False        server: openresty
xFrameOptions         : False        strict-transport-security: max-age=63072000; preload
xContentTypeOptions   : False
referrerPolicy        : False
permissionsPolicy     : False
```

WASP sets CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy and
Permissions-Policy in Apache. **None of them reached the client.** The only
security header present was HSTS, which the proxy adds itself.

The VM was configured correctly throughout, and every local check passed —
because they all confirm the header is *configured*, and none confirms it is
*received*. Same shape as the WEB_CIDR and wp-admin failures: correct on the
box, absent in effect.

**Fixed by setting them at the edge as well**, in the generated nginx snippet
and the README reference. `proxy_hide_header` before each `add_header`,
because nginx appends rather than replaces and a duplicated header is
resolved differently by different browsers. `always`, so they are sent on
error responses too — a 403 page is still a page a browser renders.

**CSP is deliberately not duplicated at the edge.** The VM tailors it per
path: wp-admin needs `unsafe-eval` and the public site does not. One blanket
policy would either break the admin interface or weaken the public site to
match it. The README gives the command to verify it arrives instead.

**HSTS was invalid.** The scan found `max-age=63072000; preload` **without**
`includeSubDomains` — which is not merely weaker, it is rejected by the HSTS
preload list. The `preload` directive was doing nothing at all. Corrected,
with the warning that it should only be enabled once every subdomain serves
HTTPS.

**`wp-hardening.sh security-txt <contact>` added** (RFC 9116), flagged missing
by the same scan. It writes the `Expires:` field the RFC requires and everyone
forgets — a stale security.txt is worse than none, because it tells a
researcher the contact is current when it may not be.

And a trap avoided: the dotfile deny rule in the reference config
(`location ~* /\.(git|env|svn|ht)`) would have blocked `/.well-known/`,
taking security.txt and ACME challenges with it. A `^~` prefix match is now
placed above it.

Worth recording: **DNSSEC is enabled on the domain** (DNSKEY, DS and RRSIG all
present). That materially strengthens the minisign key cross-check, which
until now had to be described as corroboration because plain DNS is spoofable.

---

## Unreleased — Branding, VM notes, and a heredoc that would have run 27 commands

Logo added at `docs/wasp-logo.png` and used in the README header.

**The Proxmox VM description is now a real page**, not a one-line summary.
Proxmox renders that field as Markdown and it is the first thing anyone sees
on the VM, so it now carries the logo linked to the repository, the build
number, **the login URL for this build**, five things to do next, a command
cheat sheet, and a lockout table mapping 403 / 503 / 502 / SSH-refused to
their actual causes.

The login URL is there specifically because of the session that prompted
this: a VM served `/<slug>-login` while the operator visited `/<slug>`, and
nothing on screen said which build was installed.

**The first draft of that block was a serious bug.** It used an unquoted
heredoc containing Markdown code spans — and
`test/check-heredoc-backticks.py` reported **27 backticked commands that would
have executed on the Proxmox host** while building the VM description:
`doas validate-wordpress.sh`, `qm snapshot`, `podman logs`, and the rest. The
render confirmed it: the output was littered with "command not found".

Rewritten as a **quoted** heredoc with `@@PLACEHOLDER@@` tokens substituted by
`sed` afterwards. The document is inert; nothing in it can be interpreted.
That is the right pattern for any generated document containing shell syntax,
and it is what the earlier nftables incident should already have taught.

Worth noting the check was written after that earlier incident and has now
caught the same class twice — the second time in code written by the person
who wrote the check, minutes after running it.

**The installer intro now states who this is for and who it is not.** An MSP
or consultant where a compromise is a 2am phone call; anyone running WordPress
on their own hardware who would rather not become an incident responder. And
not: throwaway test sites, shared hosting, or anyone wanting a one-click
install with no decisions — several prompts here have consequences worth
reading, and saying so is more honest than implying it is effortless.

---

## Unreleased — Builds are identified now, and the validator probed the wrong URL

Requested after a long, avoidable diagnosis. A VM installed from an earlier
build served its login page at `/<slug>-login`; a later build moved it to the
bare `/<slug>`. Several hours went into imagined faults in mod_remoteip,
nftables chains, `limit_req` and `X-Forwarded-Proto` before anyone established
**which of the two was actually running**. The operator was simply visiting a
URL that build did not serve.

`WASP_VERSION` is now declared in `install.sh`, written to `vars.sh`, and
printed by the install banner, the validator header and the test report —
alongside a short note naming the behaviour most likely to differ. A log that
does not state its build cannot be reasoned about safely, and this project has
now proved that at cost.

**A real bug found while doing it:** `validate-wordpress.sh` still probed
`http://127.0.0.1/${WP_ADMIN_SLUG}-login`. It was never updated when the
suffix was removed. On a current build it would report a 404 for a slug that
works; on an older build it printed a URL that no longer exists. Both are
routes to an operator concluding they are locked out of a working site — and
in this case it printed the *old* URL, which was the only correct instruction
on screen while everything I was saying was wrong.

The test report now also prints the login URL derived from the installed
configuration, so the right path is in front of the operator before anything
else is interpreted.

Two stale comments referring to `/slug-login` were corrected. Remaining
`*-login` matches are filenames (`wpvm-login.yaml`,
`02-wpvm-login-guard.php`) and the literal `wp-login.php`, which are correct.

---

## Unreleased — SECURITY: WEB_CIDR permitted the entire LAN

Proven on a live VM. With `WEB_CIDR=192.168.100.101`, a curl from
`192.168.100.148`:

```
* Established connection to 192.168.100.100 (port 80) from 192.168.100.148
```

and the loaded ruleset containing, plainly:

```
ip saddr { 192.168.100.101 } tcp dport { 80, 443 } accept
```

The rule is real, loaded and readable. It matches nothing.

**Podman publishes a container port by DNAT'ing it in prerouting.** After DNAT
the destination is the container's address rather than the host's, so the
packet traverses the **FORWARD** hook — the filter **INPUT** chain never sees
it. Every `WEB_CIDR` restriction written since this feature was added has been
a no-op for the published web port, while reading as a working rule and
passing every check.

This is the third instance of the same shape: the wp-admin restriction failing
open when mod_remoteip stopped substituting, the login rate limiter counting
every visitor as one address, and now this. In all three the control was
present, correct-looking, and permissive — and in all three the automated
checks confirmed presence rather than effect.

**Fixed** by enforcing in the forward chain, placed *before* the blanket
`ip daddr 10.89.10.0/24 accept` or it would never be reached. The negated set
excludes loopback and the container networks so host-local health probes and
container-to-container traffic are unaffected; only genuinely external sources
outside `WEB_CIDR` are dropped, with rate-limited logging.

**The validator now checks the FORWARD chain specifically**, and fails with an
explanation if it finds the restriction only in `input` — because "the rule
exists somewhere in the ruleset" is precisely the evidence that made the
broken version look correct for weeks.

Worth stating plainly: this was found because the operator ran a curl, not
because anything in this repository noticed. Every static check passed
throughout.

---

## Unreleased — libmaxminddb installed with GeoIP

Reported: `geoip-test 8.8.8.8` answered *"mmdblookup is not installed, so the
address cannot be resolved"*. Fair — a diagnostic that stops to tell you to
install a diagnostic is a poor trade for 100 KB, particularly when the thing
it is diagnosing was just enabled in the same run.

`wp-geoip-setup.sh` now installs `libmaxminddb` on the host as part of
enabling GeoIP, so the test works the first time it is run. It is host-side
only and touches nothing in the containers.

`wp-hardening.sh geoip-test` also now offers to install it inline when it is
missing, for VMs that predate this.

---

## Unreleased — Backup encryption was configured and silently not applied

The most serious defect found so far, from a live test report. `vars.sh` held
a valid recipient:

```
OFFSITE_AGE_RECIPIENT='age1ug0zyaemm56h0eweg8av4tl00untqr7tw8ugmp3vze2wtmtpfecqhquh6s'
```

and the bucket listing showed four `.sql.gz` archives and no `.age`. Database
dumps — password hashes, user emails, private post content — had been going to
Cloudflare R2 **in plaintext** while the operator had explicitly asked for
encryption.

**Cause: one line in the wrong place.** `AGE_RECIPIENT="${OFFSITE_AGE_RECIPIENT:-}"`
sat at line 58; the config file it comes from is sourced at line 103. The
variable was therefore always empty, `_encrypt_for_upload` returned the
plaintext path unchanged, and every upload skipped encryption.

What made it survive: `status` reported **"Encryption : NONE"** perfectly
truthfully. That reads as *"you did not configure this"*, not as *"your
setting is being ignored"* — so the honest output actively concealed the bug.

Fixed by reading the value after the config loads, with the ordering
demonstrated in the comment so it is not reintroduced.

**Three false alarms in `wp-mail.sh status`, all in one screen:**

- `File mode: 440 root:UNKNOWN ⚠ expected 440 root:www-data`. GID 33 is
  `www-data` on Debian but has **no name on Alpine**, so `stat %G` returns
  `UNKNOWN` and a name comparison can never match. The container is Debian and
  the host is Alpine; numbers mean the same on both. Now compares `%u:%g`
  against `0:33`. `validate-wordpress.sh` got this right and passed the same
  file.
- Same fault on the directory line.
- `mu-plugin: MISSING ⚠` — `MU_PLUGIN` was **never assigned**, so the test was
  `[ -r "" ]`, always false. The validator confirmed the same file present and
  parsing two sections earlier. Now checks the real path and, beyond presence,
  whether PHP can parse it.

**`wp-notify.sh: NOTIFY_COOLDOWN_HOURS: parameter not set`** — the default was
removed by an earlier edit replacing the `_cfg()` helper, and under `set -u`
that killed `--status`: the command an operator runs to confirm notifications
work. Restored.

A status screen reporting faults that are not there is worse than one saying
nothing. It sends someone to fix working components while a real problem —
here, unencrypted backups leaving the VM — sits three sections below reported
as a non-event.

---

## Unreleased — The login-guard test was testing the wrong thing

Full report run on hardware: **12 pass, 1 fail.** The failure was in the test,
not the guard.

It POSTed to `http://127.0.0.1/wp-login.php` from inside the container and
then looked for the resulting log line. That cannot work: `wp-login.php` is
IP-restricted, the request originates from the container's own address, Apache
returns **403 before PHP runs**, and the guard never executes. So it reported

> no wpvm-login entries — guard may not be active

for a guard that was fine, and the same VM's own diagnostic had already shown
`wp-login.php -> HTTP/1.1 403 Forbidden` from inside, which is the correct
answer.

A test that must defeat one protection in order to exercise something else is
testing the wrong thing. Replaced with a direct question to WordPress —
whether the guard's functions exist and whether its `wp_login_failed` hook is
registered — which proves it is active without needing to reach a page that is
deliberately unreachable from there.

A second, separate check now reports whether any real login events have been
recorded, and says plainly that none is expected until someone reaches the
login form. Where there are none it prints the two commands that prove the
CrowdSec parser matches using a synthetic line, so the detection chain can be
verified without a working login.

**Also fixed:** the report's closing notes still told the operator to browse
`/<slug>-login`, which stopped being the login URL when the suffix was
removed. Stale instructions in a test report are worse than none — they send
someone to a 404 and cast doubt on everything else in the output.

**Still outstanding on that VM:** `remoteip-debug.log` is empty, so
`proxy-check` cannot yet say whether client addresses are being substituted
correctly. That needs one successful request through the domain, which the
redirect loop has been preventing.

---

## Unreleased — CrowdSec parser confirmed loaded; timestamp capture added

Both custom rules are live on the VM:

```
rothitguy/wpvm-login-logs         enabled,local
rothitguy/wpvm-login-bruteforce   enabled,local
```

That settles the earlier path bug — the files are somewhere the container can
read, and CrowdSec has parsed and enabled them.

**The 🔴 "parser failure" markers in `cscli explain` are correct behaviour, not
a fault**, and worth writing down because they read alarmingly. `explain` took
the last ten lines of the error log, and every one was an Apache startup
message or an authz denial — `AH00170`, `AH00163`, `AH01630`. None contains
`[wpvm-login]`, so this parser declines them, and 🔴 means "no parser claimed
this line". A parser that matched Apache's own startup noise would be the bug.

There are no login events to test against yet because the redirect loop has
prevented anyone reaching the login form.

**A real defect the same output exposed:** every line warned

> Line N is missing evt.StrTime ... will prevent your logs being processed in
> time-machine/forensic mode

The grok captured event, IP and username but not Apache's timestamp. Live
detection was unaffected — CrowdSec falls back to arrival time — but replaying
a log after an incident, which is precisely when you want it, would have had
nothing to order events by.

Fixed by capturing the leading `[%{DATA:apache_ts}]` and setting
`evt.StrTime` from it, so `s02-enrich/dateparse-enrich` can normalise it.
Verified the pattern still matches real `failed` and `lockout` lines, extracts
the timestamp, and still correctly declines Apache's own log lines.

---

## Unreleased — Three instructions were wearing a warning glyph

The operator asked to look at "the CrowdSec errors". There are none. Every
CrowdSec check in that run passed: LAPI up, bouncer key generated, service
running, bouncer connected, container up, enrolled, whitelist written, and
both post-install validation checks green.

What produced the impression was three lines printed with `warn`:

```
⚠    Untested against live traffic. Verify the parser once the VM is up:
⚠      doas podman exec crowdsec cscli explain ...
⚠      doas podman exec crowdsec cscli scenarios list | grep wpvm
```

Those are a to-do, not a failure. A warning marker on an instruction sends
someone hunting a problem that does not exist — which is precisely what
happened, in the middle of an already-long debugging session. Changed to `ok`,
and the command corrected to `cscli parsers list`, which is what actually
answers "did the parser load".

One other instance of the pattern was checked and left alone: the MaxMind
block in `lib/01` uses `msg_warn` for "GeoIP will be SKIPPED" followed by the
command to enable it later. There the warning is genuine — a control the
operator asked for is not active — and the command is part of the remedy
rather than a bare instruction.

Small, and worth fixing: this project asks operators to read a lot of install
output, and that only works if the severity markers mean what they say.

---

## Unreleased — The 502 was an infinite redirect_to loop, caused by the bare slug

From the operator's session:

```
/xlzr?redirect_to=…/xlzr?redirect_to=…/xlzr?redirect_to=… &reauth=1
502 bad gateway
```

and, decisively, *"with no custom nginx configuration still 502"* — so not the
proxy.

**Cause, and it is a consequence of removing the `-login` suffix.** With the
bare slug, the login page and the URL WordPress redirects unauthenticated
users to are **the same URL**. When `wp-login.php` decides a reauth is needed
it redirects to `wp_login_url($redirect_to)`, where `$redirect_to` is the
current `REQUEST_URI` — which already contains a `redirect_to`. Each pass
nests another copy, the URL grows exponentially, and it eventually exceeds the
proxy's header buffer. nginx then answers **502**, which looks like a backend
fault and is not one.

With `<slug>-login` this could not happen: the entry point and the login page
were different URLs, so the redirect terminated. That consequence was not
obvious when the suffix was removed, and it is recorded here rather than
quietly patched — the obscurity argument for removing it still holds, but it
had a cost that needed paying separately.

**Fixed in the slug mu-plugin**, two independent ways:

- `login_init` at priority 1 replaces a `redirect_to` that points back at the
  login page with `admin_url()`. Being sent to the login form *after* logging
  in is meaningless, so nothing is lost. Triggers on the login slug,
  `wp-login.php`, any already-nested `redirect_to`, or a value over 512
  characters — the last being a catch-all for whatever else might produce this
  shape.
- A `wp_redirect` filter at priority 200 refuses to emit any location
  containing more than one `redirect_to`, stripping the query entirely.

Verified against six shapes: normal and deep admin targets are preserved;
login-slug, `wp-login.php`, already-nested and absurd-length values are
replaced.

---

## Unreleased — Self-test passes 18/18 on hardware; xmlrpc status was lying

`wasp-selftest.sh all` on a real VM: **18 passed, 0 failed.**

Both guarantees are now proven against real data rather than reasoned about:

- **Backup restore** — 12 tables restored into a throwaway instance, `siteurl`
  present, users and posts intact, and row counts consistent with production
  (4 vs 4), so a silently shrinking backup would have shown.
- **Off-VM copy** — *"Newest backup is also present off-VM, same size."*
- **Candidate DB isolation** — INSERT, UPDATE, DELETE, CREATE and DROP all
  correctly denied, and the account cannot reach the production database.

Quietly the most significant line is `Table prefix: wpebd2cd_`. That is the
randomised per-install prefix, read from inside the container — confirming the
fix for expanding container variables on the host, which had left four
features inert while reporting success.

**`wp-hardening.sh status` was under-reporting xmlrpc.** It grepped for
`xmlrpc.php.*Require all denied` on a single line, but the directive spans
three:

```apache
<Files "xmlrpc.php">
    Require all denied
</Files>
```

So it printed `OPEN` for a file that had been blocked since install. A status
check that under-reports protection is worse than none — it prompts an
operator to "fix" something already correct, and in this case appended a
redundant second block. Replaced with a multi-line-aware check, verified
against configs with and without the directive.

**Two smaller fixes from the same session:**

- `wasp-selftest.sh` now takes a backup when none exists instead of reporting
  FAIL. The observed sequence was: first run fails, operator takes a backup,
  re-run passes 18/18 — a FAIL for "you have not done the prerequisite" is
  noise that teaches people to skim the output.
- `wasp-testreport.sh` is now shipped in `payload/bin/` and installed to
  `/usr/local/bin`. It had been delivered as a standalone file, so the VM
  answered `command not found`.

`check-grep-count.py` caught a `$(grep -c ...) || echo 0` in
`wasp-testreport.sh` — written before that check existed. The check found it
the first time the file entered the tree.

---

## Unreleased — A shipped file was unsigned, and the manifest design caused it

Raised as the most urgent defect in a fifth evaluation:
`payload/mariadb-conf/wp.cnf` is not in the signed manifest.

Correct, and the file is not the interesting part. The manifest selected files
by **extension allowlist** — `*.sh`, `*.php`, `*.yar`, `*.yaml`, `*.conf`,
`*.ini`, `*.tmpl`, `*.cron` — and `.cnf` was not among them. An allowlist
inverts the failure mode: anything it does not name is silently unsigned, and
nothing complains. A modified MariaDB config could weaken the database — bind
address, `local-infile`, TLS settings — while every signature check passed.

The selection is now **everything under `install.sh`, `lib/` and `payload/`**
with no extension filter, because that is exactly the set `install.sh`
executes or copies onto the VM. Documentation lives outside those paths, so
nothing needed excluding; the filter added risk for no benefit.

**`test/check-manifest-coverage.py` added.** It re-derives the shipped set and
fails if a manifest exists that does not cover all of it, and also flags stale
entries for files that no longer exist. Verified against a tree reproducing
the exact gap. It runs automatically, since `run-all-checks.sh` discovers
`test/check-*.py`.

**`INCIDENT-PLAYBOOK.md` added**, also from that evaluation. Written for the
person on call rather than someone holding the whole system in their head:
what each alert means, what to do first, and what **not** to do — several of
the tempting moves (deleting the malicious file, updating to "clean" it,
restoring immediately) destroy the evidence of the entry point, and a restored
site with the original vulnerability is compromised again within days.

It includes a **RACI**, expressed as roles so it survives someone leaving.
Two separations are deliberate and stated: a vulnerability exception is the
operator's to make and governance's to own, because the system can enforce the
record but not that a conversation happened; and taking a site offline is the
site owner's call, because the commercial consequence is theirs. Agreeing that
threshold in advance is the point — 02:00 is the wrong time to discover nobody
can authorise it.

---

## Unreleased — The 503 was my nginx rate limit, and it was mine twice over

Resolved from the VM's own output. `wp-login.php` returns **403** when queried
from inside the container, `apache2ctl configtest` says **Syntax OK**, and
there is no 503 anywhere in the error log. Apache never emitted one. The
`Require not ip` rule was innocent, as was every other thing suspected on the
VM side.

**`limit_req` returns HTTP 503 by default**, and the snippet applied
`rate=6r/m burst=3` to a location matching
`^/(wp-admin/|wp-login\.php|SLUG)` — which matches every asset the login page
loads: `login.min.css`, `load-styles.php`, `load-scripts.php`, the logo, the
spinner. A single page load is a dozen or more requests against a six-per-
minute budget. It exhausted itself, and everything after got 503. The front
page kept working because it did not match the location, which is exactly the
reported symptom.

Two separate errors in one snippet:

- **Scope.** Rate limiting an admin path counts static assets. Fixed with a
  `map $request_method` so the zone keys on POST only — an empty key is not
  rate limited, so GETs pass freely and only the actual login submission is
  counted, which is the thing worth limiting.
- **Status.** `limit_req_status 429` was present in the location block but
  commented out along with the rate limit in the previous fix, leaving the
  default. A rate-limited client should be told to slow down, not that the
  service is broken — and a 503 sent an operator hunting a backend outage that
  did not exist.

The rate limit is now uncommented by default, because it is safe once
POST-scoped.

**Also added:** a triage step that settles nginx-versus-VM in one command, by
querying `wp-login.php` from inside the container. A 403 there is the *correct*
answer — the request comes from an address not in the allow list — and proves
the VM is healthy.

Worth recording: three guesses preceded this (the proxy IP, the zone ordering,
the strict authz rule), all plausible, all wrong. One command run on the
affected machine settled it. The diagnostic should have come first.

---

## Unreleased — 503 narrowed to wp-login.php; live rule toggle added

More detail from the operator changed the diagnosis: the site loads,
`/wp-admin/install.php` works, and only the custom slug and the login page
return 503 — on the LAN and off it.

That rules out most of what was suspected. Apache is running. The IP
restriction is passing, or `install.php` would fail too, since it sits inside
the same `<DirectoryMatch>`. What the two failing paths share is that both end
at **wp-login.php**: the slug rewrites to it, and `/wp-admin/` redirects to it
when not logged in. `install.php` does neither.

Nothing in the generated config emits 503 explicitly, so it is coming from
Apache's authorization layer or from PHP — and the honest position is that it
cannot be determined from the source alone. Guessing again would be the second
wrong guess this session, after a fix keyed to `DEPLOYMENT_PROFILE` that could
never have fired.

**`wp-hardening.sh admin-rule [show|strict|simple]` added** so the question can
be answered in one command instead of a reinstall. It switches the
wp-admin/wp-login authorization between the fail-closed form (which uses
`Require not ip`) and the plain allow-list, live, keeping a timestamped backup.
If `simple` clears the 503, the `Require not ip` construct is the cause on this
Apache build and can be replaced with something equivalent. If it does not, the
cause is elsewhere and the strict rule is exonerated.

`simple` states plainly that it restores the fail-OPEN behaviour and is for
isolating a fault, not for living in.

**Documentation:** a full Nginx Proxy Manager reference section, since
"recommended settings" had only existed as generated output. It covers the
ordering constraint that caused the earlier 503 (zone file first, restart,
confirm, then the location block), the admin-path restriction at the edge,
`X-Forwarded-For $remote_addr` rather than NPM's appending default, denials for
`wp-config.php`/dotfiles/executable uploads, which NPM toggles matter and why,
and a 503 triage sequence that starts by saying 503 is not the IP restriction.

---

## Unreleased — The nginx snippet could 503 the entire host

Reported: blocked from the admin path on cellular *and* getting **503 on the
LAN**. The 503 is the part that matters — a `Require` denial returns 403, so
this was never the IP restriction. 503 is nginx reporting it could not reach
the backend, or that its own configuration failed to load.

The Apache side checks out: `<RequireAll>` containing `Require not ip` plus a
nested `<RequireAny>` is valid 2.4 syntax, and renders correctly for both the
`wp-admin` and `wp-login.php` blocks.

**The snippet I generated had an ordering trap.** It printed the `location`
block as section 1 and the `limit_req_zone` definition as section 2. Anyone
following it top to bottom pastes a server block naming a zone that does not
exist yet — and nginx refuses to load that block entirely, so NPM answers 503
for the **whole host**, not just the admin path. The site goes down.

Three changes so a partial application cannot do that:

- The zone file is now **section 1** and the location block **section 2**,
  with an explicit instruction to restart NPM and confirm the site still loads
  in between.
- The `limit_req` lines are **commented out by default**, with the reason
  inline. Uncommenting them is a deliberate step taken after the zone exists.
- A "If you get 503 after applying this" section states plainly that 503 is
  not the IP restriction, and says to clear the Advanced tab first and reapply
  one piece at a time.

Worth recording as a general point: a configuration snippet with a
cross-file dependency is a snippet that will be applied wrongly. Printing the
dependency second made that near-certain, and the failure mode was the whole
site rather than the feature.

---

## Unreleased — Container variables expanded on the host: four features were inert

From a real VM session. Several failures with one root cause, and it is the
most consequential bug class in this project so far because everything
affected reported success.

**`MARIADB_ROOT_PASSWORD` only exists inside the mariadb container.** The
original scripts knew this — `wp-db-backup.sh` and `mariadb-health-check.sh`
single-quote the command so the container's shell expands it. Every script I
added since expanded it on the host, where it is empty, producing
`mariadb -p""`.

That fails as **"no rows"**, not "access denied". So:

- `wasp-selftest.sh` reported *"siteurl missing from the restored options
  table"* and *"restored users table is empty"* against a restore that was
  perfectly fine
- `wp-malware-scan.sh`'s database layer returned clean on every run without
  ever querying anything
- `update.sh`'s read-only candidate account was never created — the feature
  guarded itself on a variable that is always empty, so it silently did nothing
- the Trivy exception CVE capture returned nothing

Four features that appeared to work and did not. Fixed with a shared `_mdb`
helper that runs the query inside the container, plus the same pattern applied
in `update.sh`.

**The table prefix was also wrong.** Installs generate `wp<hex>_`, randomised
per install; the new code defaulted to `wp_`, which matches no table. Now read
from the container.

**`wp-notify.sh` was entirely broken:** `SECRETS_DIR: parameter not set`. The
`_cfg()` helper was copied from `wp-mail.sh` complete with a reference to a
variable only that script defines. Every notification path failed — so none of
the email alerting worked. A one-line default, and a reminder that copying a
helper between scripts copies its assumptions too.

**`note: not found`** in `validate-wordpress.sh`: the function was defined at
line 711 and called at 687. Shell resolves a function name when the call
executes, so `bash -n` accepts it and it fails at runtime. Moved up beside the
other reporters.

**`test/check-function-order.py` added** for that last class. Its first version
used indentation as a proxy for nesting and reported four false positives —
calls inside function bodies, which are resolved when that function runs and
are therefore fine. Rewritten to track brace depth and consider only true
top-level calls. Verified it still catches the real shape while passing the
clean tree.

---

## Unreleased — Exception governance: closing the loop, not adding a workflow

The operator's read was right — approval belongs out of band, and a
request-and-approve workflow built into an installer would add ceremony
without adding oversight while being trusted as though it were real. So no
workflow was added. Three gaps that stopped the existing design working as a
review process were closed instead.

**1. The record said a decision happened, not what was decided.** The log and
the email carried the image, the reason and the expiry, but not *which
vulnerabilities* were accepted — so a reviewer could not judge whether the
reason still applied, which is the only question a review asks. Trivy is now
re-run in JSON to enumerate the accepted CVEs (cheap, the cache is warm), and
they go into both the log line and the email body.

**2. The log was write-only.** Nothing read it back. A governance process that
records decisions and never surfaces them is a filing cabinet.
`wp-hardening.sh exceptions` now lists every exception with its status —
active, expiring within 14 days, or expired — with the CVEs, the reason, who
accepted it and when.

**3. Expiry happened silently.** An exception lapsed and nobody knew until an
update was blocked by it, which is the worst moment to be re-arguing a
decision. A weekly job now emails 14 days ahead, and stays silent otherwise —
including about entries that have *already* lapsed, which are not news.

Verified the date classification against real dates: an exception 80 days out
reads active, one 7 days out reads expiring, one from April reads expired, and
the cron would email about exactly one of the three.

The remaining gap is recorded in `TODO.md` rather than papered over: nothing
here can verify that the stated justification was genuinely discussed with
anyone. That is a property of the process around this system, not of the
system.

---

## Unreleased — Reverted on-VM key generation; documented it properly instead

Generating the age keypair on the VM was convenient and it weakened the one
property that made public-key mode worth choosing: that this host holds only
the public half and cannot read what it sends. Even generating into a shell
variable rather than a file, the secret existed on the VM and on its terminal.
Reverted at the operator's call, which was the right one.

`init` now prompts for the public key and **refuses** an `AGE-SECRET-KEY` —
refuses, not warns — because accepting one would discard the property silently
while appearing to work perfectly.

**Everything else from that change is kept.** SSH key generation stays on the
VM: a key made where it is used and never transmitted has no window in which
it existed elsewhere, and only the public half travels. `restore` stays in
full — fetch, decrypt with a key supplied for that one operation, verify gzip
integrity, and either write to a file or replace the live database behind a
pre-restore backup and a typed `REPLACE`.

**Key creation is now documented per platform**, since "generate it on your
own machine" is only actionable if the reader knows how on theirs: Debian,
Ubuntu, Fedora, RHEL, Arch, openSUSE, Alpine, immutable Fedora variants via
Homebrew, macOS via Homebrew or MacPorts, Windows 11 via winget or Scoop, and
Windows Server via the release zip — including the TLS 1.2 line older Server
builds need before `Invoke-WebRequest` will reach GitHub.

Each section says where to read the public key back out if the terminal has
scrolled, states that the private key belongs in a **third** location — not the
VM, not the backup bucket, since an attacker may hold both — and ends with the
decrypt test to run before relying on any of it.

**A structural error was introduced and caught during the revert:** removing
the generation block also removed a `case`/`esac` and a closing `fi`, leaving
the function unparseable. `sh -n` failed immediately, which is the one class of
bug it reliably catches.

---

## Unreleased — `wasp-offsite-backup.sh init` and `restore`

**`init`** sets up transport and encryption in one pass: generates the SSH key
on the VM, prints the `authorized_keys` line to install remotely, generates an
age keypair, pins the destination host key, and writes the config.

The `authorized_keys` line it prints includes the
`command="rrsync -no-del ...",restrict` prefix, with an explanation of why —
without it the key can run anything, and anyone who takes root on the VM can
delete every backup it ever sent. That prefix is the difference between a copy
that survives a compromise and one that only survives a disk failure, and it
is the part an operator is most likely to omit when following instructions
from memory.

**On generating the age key here at all.** The security property of
public-key mode is that this VM holds only the public half and cannot read
what it sends. Generating the keypair on the VM puts the private half here,
however briefly, which is a real weakening of that. It is done as carefully as
the convenience allows: `age-keygen` writes to a shell variable rather than a
file, so the secret never touches this VM's disk — it exists in process memory
and on the terminal. The operator must type `SAVED` before it is dropped, and
the caveat that a logged terminal captures it is stated rather than glossed.
Pasting a key generated elsewhere remains available and remains stronger.

**`restore`** closes the loop the encryption opened. The VM cannot decrypt on
its own, so the private key is supplied for that one operation: read into a
variable with echo off, written to a temp directory only for the duration of
the `age -d` call, removed immediately. `--key-file` covers the
non-interactive case.

Two safeguards on `--to-database`, which replaces the live database:

- **A backup of the current state is taken first, unprompted**, and the
  restore refuses to proceed if that fails. Restoring the wrong archive is
  recoverable only while the thing being overwritten still exists.
- Typing `REPLACE` is required, after the pre-restore backup has succeeded.

Gzip integrity is checked after decryption and before anything is loaded, so a
wrong key or a truncated download fails without touching the database.

---

## Unreleased — ARCHITECTURE.md brought current (it had drifted badly)

Asked directly: had the diagrams been updated? They had not, and the gap was
worse than a missing box. Signing, off-VM backup, the self-test, the notifier
and the integrity checker were all absent — the evaluation's *"signing
architecture is not fully represented"* was understated.

Documentation that describes a system as it was two weeks ago is worse than
none: a reader trusts it, and it is confidently wrong.

**New: section 3, the release trust chain.** Signing had been implemented but
never *drawn*, so a reader could not see where trust starts or stops. The
diagram now shows the secret key never leaving the maintainer's machine, the
public half published under separate credentials at the registrar, the
embedded key in `install.sh`, both verification gates and what each refusal
does — and says in prose that a first-time user fetching `install.sh` and the
release from the same repository is still trusting that repository. Signing
makes a swap *detectable*, not impossible. Where it stops is stated as plainly
as where it starts.

**Component diagram** gains the backup path and the off-VM destination,
annotated `append-only recommended` since that is what separates protection
from loss and protection from malice.

**Update diagram** gains the temporary SELECT-only database account, so the
candidate step no longer implies it runs against production data unrestricted.

**Tooling map** gains `wasp-offsite-backup.sh`, `wasp-selftest.sh`,
`wasp-verify-integrity.sh` and `wp-notify.sh`, each with the property worth
knowing — that the VM cannot decrypt what it uploads, that the restore proof
uses a real restore, that notification is host-side so it survives WordPress
being down.

Validated after every edit: subgraph/`end` pairing, every `style` target
resolving to a declared node, balanced fences. One error was introduced and
caught this way — an inserted `end` closed the VM subgraph early, leaving the
backup nodes outside it, which would have rendered as a detached fragment
rather than failing visibly.

---

## Unreleased — Signature verification fails closed; lockout no longer punishes shared NAT

A fourth evaluation, against a day-old archive. Several of its findings were
already closed (executable PHP SMTP config, informal Trivy exceptions,
read-only candidate account). Two were not, and both were right.

**Critical — signature enforcement was fail-open.** Its wording is the useful
part: *"the strongest production control dependent on an operator remembering
an environment variable."* That is exactly backwards from how everything else
here behaves.

The first attempt at a fix keyed the decision off
`DEPLOYMENT_PROFILE=production`, matching Alpine's SHA-512 check, digest
pinning, the CrowdSec bouncer and the sysctls. **That would never have
fired**: verification runs at install.sh line 295, during the self-bootstrap,
and the profile is not chosen until lib/01 at line 1262. Verification has to
happen before anything is sourced, which is precisely why it cannot consult an
answer collected afterwards.

So the default is now to **refuse**, and proceeding requires typing
`UNVERIFIED`. A warning that scrolls past is not a decision; a prompt that will
not accept Enter is. Non-interactive runs abort outright — an unattended
install cannot meaningfully consent to executing unverified code as root —
unless `WASP_ACCEPT_UNVERIFIED=1` is set deliberately.

**High — IP-only lockout punished shared NAT.** Also correct, and worse than
it sounds: under carrier-grade NAT a mobile visitor sharing an address is the
normal case, not an edge case, so an attacker could lock out every legitimate
user of an office or carrier network by failing five logins.

Lockouts are now scoped to **IP and username together**, so hammering `admin`
cannot lock out `editor` from the same address. A second, much looser
address-wide tier (6× the per-account threshold) still catches username
spraying, which a per-pair limit alone would never trip. Two thresholds, two
purposes: the tight one protects an account, the loose one catches spraying.

**Also:** the DNS key cross-check now reports whether the answer was
**DNSSEC-validated**, by checking dig's AD flag, instead of implying that a
match means more than it does. Without validation the lookup is spoofable on
the network path, and the output now says so rather than printing an
unqualified tick.

Still open from that review and tracked in `TODO.md`: destination-restricted
egress, off-VM *restore* proof (as distinct from off-VM backup, which now
exists), authoritative verification from outside the guest, and formal key
rotation procedure.

---

## Unreleased — README signing section rewritten for readers, not maintainers

The signing documentation had drifted into being maintainer notes in a
public README: how to generate a key, how to run the signing tool, what DNS
record to create, where to back up the secret key. None of that is anything a
reader of this project can act on, and the tool itself is no longer shipped —
so it described a workflow using a file that is not in the repository.

Rewritten as **"Verifying What You Run"**, answering the questions a reader
actually has:

- **Why this exists at all** — `install.sh` executes code as root on a
  hypervisor, and every `curl | bash` installer asks for trust it gives no way
  to check.
- **What happens automatically**, including that a missing `minisign` says the
  signature was *not* checked rather than quietly reporting success.
- **How to check independently** — the DNS lookup and the two commands to
  verify a release by hand.
- **What it proves and what it does not.** Signing does not bootstrap trust
  for someone fetching `install.sh` and the release from the same place; it
  makes a substitution *detectable*. Tamper-evidence, not prevention — stated
  rather than implied.
- **`wasp-verify-integrity.sh`**, which is the more useful half, with its own
  limit named: an attacker with root can edit the checker too.

**Also fixed:** the proxy-hardening section had been inserted *inside* the
signing section, so `nginx-snippet` appeared under a heading about release
signatures. Moved out. And the table-of-contents anchor still pointed at the
old heading — checked every internal link afterwards, all 48 headings resolve.

---

## Unreleased — The login slug no longer contains the word "login"

Reported by the operator: `/edith-login` does not hide a login page from
anything scanning for `*login*`.

Correct, and it defeated the only thing a slug is for. The suffix existed to
separate the login path from wp-admin, but subpaths do that just as well and
leak nothing:

```
/edith        -> wp-login.php
/edith/       -> wp-login.php
/edith/foo    -> wp-admin/foo
/wp-login.php -> 403
```

**The same reasoning applies to the slug itself**, so the installer now
rejects anything containing `login`, `admin`, `auth`, `signin`, `panel`,
`dashboard` or `wp-`, checked as a substring rather than an exact match. A
slug like `siteadmin` or `mylogin42` is found by the same wordlist that finds
`wp-login.php`; choosing one is worse than choosing none, because it feels
like protection.

**A pre-existing bug found while adding that:** the reserved-path check
cleared the slug and carried on. The operator asked for a slug, was told it
was ignored, and the install completed with the default path — no re-prompt,
no second chance. The prompt is now a loop, so any rejection asks again. It
had never been one.

Also caught before shipping: the first version of the rejection used
`continue` with no enclosing loop. `bash -n` accepts that, and the effect
would have been to fall through with an empty slug — the exact behaviour being
fixed.

---

## Unreleased — `wp-hardening.sh nginx-snippet`

Generates reverse-proxy configuration from this VM's real values — admin CIDR,
extra allowed IP, login slug, VM address — rather than documenting a template
to transcribe. A snippet copied by hand with one value wrong is worse than
none, because it looks configured.

Three things it does that the VM cannot do for itself:

- **Restricts the admin paths at nginx.** Apache only knows the client address
  because a header told it; nginx is the edge, so `$remote_addr` *is* the
  client. There is no substitution step to fail silently. Both layers are kept
  — they fail independently, which is the point of having two.
- **Replaces `X-Forwarded-For` instead of appending.** NPM defaults to
  `$proxy_add_x_forwarded_for`, which appends to whatever the client sent, so a
  forged header arrives as `<forged>, <real>`. mod_remoteip should still choose
  correctly, but only while `RemoteIPTrustedProxy` is exactly right. Replacing
  removes the class rather than relying on the walk being correct.
- **Rate-limits logins at the edge**, before a request costs a WordPress
  bootstrap. This is the only control in the whole system that holds when
  everything downstream is misconfigured, because it never touches
  `X-Forwarded-For`.

The output ends by stating what it does **not** fix: the login guard, CrowdSec
and GeoIP still identify clients from the header, so they still depend on
mod_remoteip working. The snippet makes that header trustworthy; it does not
remove the dependency.

**Caught by an existing check while writing it.**
`test/check-param-expansion.py` flagged
`/${_slug:-wp-login.php}${_slug:+-login}` in the new code. That instance is
actually correct — `:-` supplies the default, `:+` adds a suffix — but it is
the same shape as a bug fixed two entries earlier, and confirming it requires
reasoning about expansion semantics. Rewritten as an explicit `if`. A checker
firing on a correct-but-confusing construct is doing its job; suppressing it
would have been the wrong response.

---

## Unreleased — `$(grep -c ...) || echo 0` produced "0\\n0" in five places

Caught by testing the remoteip detection I had just written, against data I
made up:

```
bash: line 9: [: too many arguments
```

`grep -c` always prints a count and exits 1 *only when that count is zero*.
So `n=$(grep -c pattern file || echo 0)` yields the string `"0\n0"` on
no-match, and every arithmetic test on it dies — at exactly the moment the
count is zero, which is usually the healthy case. The bug hides until
something is working.

Five instances, all written the same way, because the wrong idiom reads
naturally. Fixed to `n=$(grep -c ...) || n=0`, which assigns on failure
instead of appending. Added `test/check-grep-count.py`; `sh -n` passes the
broken form, since it is valid shell that only misbehaves at runtime.

**Also hardened the same check while there.** It matched
`interpreted=<ip> ` with a trailing space, which is present in the current log
format — meaning a format change would silently turn the check into "always
passes". Now anchored with `( |$)`, which also stops `192.168.100.11` matching
`192.168.100.112`. Verified against both cases.

---

## Unreleased — The same root cause silently defeats three more controls

Asked by the operator after the wp-admin fix: does a mod_remoteip failure
affect the login guard and CrowdSec too? It does, and the login-guard case is
worse than the one already fixed.

**One root cause, four symptoms.** Everything that identifies a client keys off
the address mod_remoteip is responsible for substituting:

| Control | What a failure does |
|---|---|
| wp-admin restriction | allowed everyone (fixed in the previous entry — now fails closed) |
| **Login rate limiting** | every visitor shares one counter. **Five failed logins from anyone locks out every user.** An attacker does not need to guess a password to take the site down; they need to guess wrong, five times |
| **CrowdSec** | bans the proxy at nftables — a site-wide outage for every visitor. Or, if the proxy is whitelisted (which the installer suggests), detects nothing at all |
| **GeoIP** | sees an RFC1918 address, which the local-IP exemption allows, so country filtering does nothing |

Each of these looks like it is working. None of them reports anything.

**Neither failing open nor failing closed is right for the rate limiter.**
Without a client identity, per-client limiting is not possible; locking
everyone out *is* the denial of service. So the limiter keeps working — some
limit beats none — and the condition is now logged on every occurrence as
`REMOTEIP-BROKEN`, with the specific consequence spelled out, so it is
discoverable rather than invisible.

**`validate-wordpress.sh` now checks the root cause once, explicitly**, rather
than leaving four separate oddities to be correlated: it reads
`remoteip-debug.log`, counts requests where `peer` and `interpreted` are both
the proxy, and fails with the full list of what that breaks. It also fails if
the login guard has ever logged `REMOTEIP-BROKEN`.

The general lesson worth recording: four controls depended on one mechanism,
and nothing verified that mechanism was working. Layered defences that share
an unchecked dependency are not four layers.

---

## Unreleased — SECURITY: wp-admin restriction could fail OPEN

Found by the operator testing from a phone on cellular data: the login page
was reachable from an address in no allow list. That should have been a 403.

**Cause.** With a reverse proxy in front, every request arrives from the
proxy's address, and `mod_remoteip` is what substitutes the real client. If it
does not apply — module absent, header not sent, or the connection arriving
from an address other than the declared `RemoteIPTrustedProxy` — Apache
evaluates the rules against the **proxy's** address.

And a proxy on the LAN is normally inside the operator's own admin CIDR.
Here, `192.168.100.112` sits inside `192.168.100.0/24`. So the failure did not
deny everyone, which would have been noticed within minutes. It **allowed
everyone**, and looked exactly like a working configuration.

That is the worst shape a security control can fail in: silently, in the
permissive direction, while continuing to report success. Every other check in
this project passed throughout — because they verify the rule is *present*,
not that it *excludes* anything.

**Fixed** by emitting `Require not ip <proxy>` inside a `RequireAll` whenever a
proxy is configured. When `mod_remoteip` works, the client is the real
visitor, never the proxy, so this passes and the allow-list decides as
intended. When it fails, the client *is* the proxy, this fails, and the
request is denied. The control now breaks toward locked-out instead of
wide-open.

Consequence, documented at the prompt: WordPress can no longer be administered
from a shell on the proxy host itself. That is a fair trade for the
restriction meaning what it claims.

**Also added, because the fix should not be the only thing standing between
this and a repeat:**

- The installer detects when the proxy address falls inside the admin CIDR and
  explains why that combination is dangerous, rather than leaving it as an
  implicit property of two separately-sensible answers.
- `wp-hardening.sh proxy-check` now greps the live config for the deny rule and
  reports its absence directly, instead of leaving the operator to infer it —
  and tells them the test that actually proves it: browse the login page from
  a phone on mobile data and expect 403.

Worth recording plainly: this shipped through four security evaluations and
every automated check in the repository. It took someone opening the site on
their phone. Configuration-dependent failures like this one — where two
individually correct answers combine badly — are not something static analysis
finds.

---

## Unreleased — Off-VM backups can be encrypted (age, public-key mode)

Flagged as a consideration when off-VM backup was designed and not implemented
then. It matters more than usual here: a WordPress dump carries every user's
password hash, email and real name, private and draft post content, and
whatever plugins wrote into `wp_options` — API keys, form submissions, order
records. Unencrypted in third-party object storage, the provider has all of
it, and so does anyone who reaches the bucket.

**age in public-key mode, and the mode is the point.** The VM holds only the
recipient (public) key, so it can encrypt backups and cannot read them — not
the ones it sends, and not the ones already at the destination. An attacker
with root on this VM can create backups but decrypt none of them. That
composes with the append-only destination: they can neither read what is
stored nor delete it.

The installer rejects an `AGE-SECRET-KEY` if one is pasted by mistake and
explains why, since putting the private half on the VM would discard the whole
property while appearing to work.

**Two deliberate limits, both stated at the prompt rather than in docs alone:**

- **The local backup stays unencrypted.** It never leaves the host, and
  keeping it readable is what lets `wasp-selftest.sh` prove a restore actually
  works. Encrypting the copy that leaves your control while keeping the one
  that does not preserves both properties; encrypting both would trade a
  working restore proof for protection the VM boundary already provides.
- **Losing the private key destroys every encrypted backup.** An encrypted
  backup nobody can decrypt is not a backup. That warning is in red at the
  prompt, and `restore-help` exists to make testing a decrypt an obvious thing
  to do before it is needed rather than during an incident.

If `age` cannot be installed, the upload **refuses** rather than sending
plaintext. A silent downgrade from "encrypted offsite backup" to "the entire
database in someone else's bucket" is not an acceptable failure.

Verification accounts for the ciphertext: the `.age` artifact is what gets
uploaded and what the remote size is compared against, since comparing a
remote ciphertext to a local plaintext would mismatch every time.

---

## Unreleased — Off-VM backup, and the web restriction made usable

**Off-VM backup, optional at install:** `scp`, `rsync` or `rclone` (S3, B2,
Wasabi, ~40 providers). Pushed after each *verified* nightly backup — after
verification and rotation deliberately, since a copy of a backup that failed
its own checks is not worth sending, and a push failure must not stop a good
local backup being kept. The remote copy's **size is read back and compared**
rather than trusting the transport's exit status; a silently truncated upload
looks fine until a restore. `wasp-selftest.sh` now also fails if the newest
backup is missing remotely.

The point given most prominence is not the transport. This VM must hold a
credential that can reach the destination, so an attacker with root here can
reach it too — encrypting a site and then wiping its backups is the standard
pattern, not an exotic one. Off-VM copying protects against disk failure and
losing the VM; **append-only** destinations are what protect against malice.
The installer asks whether the destination is append-only and `status` reports
which protection is actually in place, because claiming the stronger one
without having it is worse than claiming neither. `prune` failing against a
correctly append-only destination is documented as correct rather than as a
fault to fix by granting delete rights.

Credentials are root-owned `0400`; WordPress runs as uid 33 and cannot read
them, so a web-application compromise alone does not reach the backup
destination. The destination's SSH host key is captured at install from the
Proxmox host so the VM can use `StrictHostKeyChecking=yes` — for a backup
target, `accept-new` would let a MITM silently receive every database dump.

**"Restrict Web (80/443) to a CIDR?" — the operator's reasoning was right.**
Pointing it at the reverse proxy's address is the best answer to that
question, not a misunderstanding: it stops anyone reaching the site by its IP
and bypassing the proxy, which also bypasses TLS termination, the proxy's own
rules, and the `X-Forwarded-For` header this VM depends on to see real client
addresses.

The problem was ordering. The question is asked before the proxy IP is known,
so answering it well required knowing that address in advance. The installer
now offers to narrow 80/443 to the proxy immediately after collecting it, and
states both consequences plainly: the VM's IP can no longer be browsed
directly for testing, and if the proxy's address ever changes the site goes
dark silently at the packet level with no error page — which the operator had
just experienced from the other direction with a NAT forward.

---

## Unreleased — Vulnerability exception governance, and Trivy pinned

**Trivy pinned to v0.72.0, anchored by checksum, with a denylist.**
Researching the current release surfaced why this item mattered more than it
looked: Trivy's distribution was compromised **twice** in 2026 — a repository
takeover on 28 February, then on 19 March a credential stealer injected into
`trivy-action` and `setup-trivy` and **a malicious binary published as
v0.69.4 for about three hours**. On 22 March the `aquasec/trivy` 0.69.5 and
0.69.6 Docker Hub images were also found to contain the attacker's C2 domain.

A version pin alone would not have saved anyone who happened to pin 0.69.4.
The release's own `checksums.txt` is now anchored by a SHA-256 recorded in the
stage file, out of band from the download, and the binary is verified against
that. A denylist additionally refuses 0.69.4/0.69.5/0.69.6 **whichever path
installed them**, including apk — a distribution package built from a poisoned
upstream carries the same code. Bumps are manual by design; a stale pinned
hash fails closed, which is the right direction to fail.

**Vulnerability exceptions are now recorded rather than clicked through.**
The y/N override became a written justification, and the operator's design was
extended in two ways that cost nothing at the prompt:

- **Digest-scoped.** The exception records the exact image digest and is only
  honoured for that digest. Accepting a finding on one image must not silently
  carry to the next, which has a different set of vulnerabilities. A blanket
  "yes" that outlives its subject is how exceptions become policy by accident.
- **Expiring**, 90 days by default, capped at 365. Without expiry the first
  person to type a reason decides forever.

An unexpired exception for the same digest is honoured without re-asking —
re-prompting for a decision already recorded is how people learn to type
anything to get past a prompt. An expired one says so and must be re-argued.
Justifications under 15 characters are refused: a low bar that stops "ok" and
"asdf", not someone determined.

The record is an append-only root-owned log, and the email is explicitly a
**copy** — mail can fail, and an audit trail that depends on delivery is not
an audit trail. Notices route to a separate governance address collected at
install, with a warning if it matches the admin address, because a record only
the decision-maker receives is a diary rather than oversight.

---

## Unreleased — Release-signing tool removed from the distribution

`wasp-sign-release.sh` is no longer shipped. It only ever runs on the machine
holding the secret key, so including it in every deployment added attack
surface without adding any capability there — a script present on hundreds of
VMs that none of them can use.

Nothing depended on it: the manifest it builds covers `install.sh`, `lib/` and
`payload/`, and `tools/` was never part of the signed set, so removing it
changes no hash and invalidates no signature.

**Verification is unaffected and is what users actually need.** The README now
documents how to check a release independently rather than how to sign one:

```sh
dig +short TXT minisign._wasp.rothitguy.pro   # key, from a source that is not this repo
minisign -Vm MANIFEST.sha256 -P "RW..."       # signature
sha256sum -c MANIFEST.sha256                  # every file against it
```

One reference in `wasp-verify-integrity.sh` pointed at the tool by path when
explaining why integrity checking was unavailable; it now describes what a
signed release contains instead of naming a file that is not there. Earlier
changelog entries still mention the tool, which is correct — they record what
happened at the time.

Worth noting for later: since the tool now lives only on the maintainer's
machine, improvements made here will not reach it. If the signing format or
the manifest's file selection ever changes, that copy needs updating by hand
or `install.sh` will reject its output.

---

## Unreleased — install.sh cross-checks the signing key against DNS

The embedded public key answers "was this release signed by the key in this
file?" — but not "is the key in this file the project's key?" `install.sh` now
also looks up a TXT record (`minisign._wasp.<domain>` by default) and compares.

The reason a second location helps at all is **different credentials**, not a
different URL. A Gist or a GitHub Pages site on the same account falls to
precisely the compromise this is meant to expose; a DNS record lives at the
registrar, which is a separate login entirely. That reasoning is in the code
comment, the signing tool's output and the README, because "publish it
somewhere else" without it invites the useless version.

**Stated as corroboration, not a root of trust.** Plain DNS is spoofable on
the network path, so this catches a repository compromise that swapped both
the release and the embedded key, and catches nothing against an attacker who
also controls the resolver. DNSSEC strengthens it. That caveat is in the
script rather than only the docs.

Failure handling is deliberately graded: no key, no record, or no `dig`
skips with a note — an absent record has many innocent causes and failing on
it would be noise. A genuine **mismatch** warns loudly with both values and
requires confirmation, and is fatal under `WASP_REQUIRE_SIGNATURE=1`. It is
not fatal by default because a legitimate key rotation would otherwise brick
every stale checkout, and the signature check immediately after is the control
that actually decides authenticity.

`wasp-sign-release.sh --init` now prints the exact TXT record to publish and
the `dig` command to confirm it, so the fingerprint does not end up published
only in the repository it is meant to vouch for.

TXT parsing verified against `dig` output (including a zone with other TXT
records present) and `host` output.

---

## Unreleased — Release signing with minisign

The signed-manifest item has been the largest open blocker since the
repository was first split, and it was stuck on the wrong thing: I framed it
as needing GPG, and GPG's keyring and trust model made the bootstrap awkward
enough that it stayed unimplemented.

minisign removes that. `minisign -Vm file -P <base64-key>` takes the public
key **on the command line** — no keyring, no trust database, nothing to
distribute but one line of text — so the key can be embedded directly in
`install.sh`, the file a user fetches first.

- `tools/wasp-sign-release.sh` builds a SHA-256 manifest of every file
  `install.sh` executes and signs it. Documentation is deliberately excluded:
  signing it would mean a README typo invalidates the release, which trains
  people to ignore failures.
- The signature carries a **trusted comment** with version and timestamp.
  minisign's own documentation recommends this specifically to prevent
  downgrade attacks — a bare signature cannot distinguish a current release
  from a correctly-signed older one.
- `install.sh` verifies the signature, then the hashes, before sourcing
  anything. Failure modes are distinguished rather than collapsed: an invalid
  signature or a hash mismatch is always fatal; a missing key, missing
  manifest or absent minisign warns and is fatal only under
  `WASP_REQUIRE_SIGNATURE=1`. Notably, a missing minisign is **not** silently
  downgraded to hash-only checking — hashes from an unverified manifest catch
  corruption, not tampering, and calling that "verified" would be worse than
  reporting nothing.
- `wasp-verify-integrity.sh` re-checks the installed tooling on the VM.

That last one is the more valuable half. Verifying a release at install
catches a tampered download, which is a one-off risk. Verifying the installed
files catches an attacker with root on the VM editing `update.sh` or the
malware scanner to disable a control — invisible to every other check here,
because every other check trusts the scripts it is running. Its limit is
stated in the script: an attacker with root can edit the checker too, so it
catches malware that ignores the integrity check rather than one that
anticipates it.

**The honest scope is documented in three places** rather than only the
commit message: signing does not bootstrap trust for a first-time user
fetching `install.sh` and the release from the same repository. It makes
tampering evident to anyone who recorded the fingerprint, and it forces an
attacker to need the secret key rather than write access.

Verified the chain end to end: an edited file fails `sha256sum -c`; an
attacker who also rewrites the manifest defeats the hashes but not the
signature, so `install.sh` aborts before it ever reads them.

---

## Unreleased — SMTP credentials are no longer an executable PHP file

A third-party evaluation raised, as High: *"Setup writes executable PHP secret
config — quoting defects or replacement can become code execution."* Correct,
and worth acting on rather than defending.

`smtp.php` returned a PHP array and was `include()`d, which made the
credentials file **code**. The escaping that wrote it was careful — it was
tested against passwords containing quotes and backslashes — but careful
escaping is a mitigation, and a data format is a fix. Two ways it could have
bitten: a defect in the escaper turning a crafted password into a statement,
and any future write access to the file becoming immediate RCE rather than a
wrong password.

Now written as `smtp.ini` and parsed with `parse_ini_file(..., INI_SCANNER_RAW)`
— values are taken literally, with no interpretation of quotes, constants or
types. Nothing in it can execute. The password is base64-encoded so that
quotes, semicolons, `=` and whitespace cannot interact with INI parsing at
all; that is **encoding for robustness, not secrecy**, and the file's
permissions remain what protects it. Verified a password containing
`;`, `"`, `=`, `'` and `\` round-trips byte-exact.

Existing VMs keep working: the mu-plugin still reads a legacy `smtp.php` if
present, logs that it did so, and `wp-mail.sh setup` rewrites as INI and
deletes the old file. `validate-wordpress.sh` warns while an executable
config remains.

**On the rest of that evaluation:** it reviewed a build predating
`wasp-selftest.sh` and the read-only candidate account, so two of its six
stated blockers — live-database candidate testing, and restore proof — were
already closed. Off-VM restore, the signed manifest and formal vulnerability
exceptions remain open and are tracked in `TODO.md` with their blockers named.
Destination-restricted egress is a genuine gap and is discussed there rather
than silently ignored: allowlisting destinations for HTTPS is brittle against
CDNs and registries with rotating addresses, which is why it is not simply
switched on.

---

## Unreleased — Rate-limit handling, silent test failure, and an unexplained prompt

A clean run: 15/15 at install, 47 passed / 1 warning / 0 failed after. Three
things the log and the operator's own note exposed.

**1. "Restrict Web (80/443) to a CIDR?" had no explanation** — reported
directly: *"not well explained during install but ssh is."* Correct, and the
omission was mine: the SSH prompt got a reasoning block and its neighbour did
not, which is worse than neither having one because it implies the unexplained
question is the unimportant one.

It now says plainly that **almost every site should leave this blank** — a
public website that answers only one network is not a public website, and
visitors, search engines and uptime monitors are dropped at the packet level
with no error page. It names the two cases where it is right (an internal or
staging site; a proxied site restricted to the proxy's own address, which
stops anyone bypassing the proxy), distinguishes it from the wp-admin
restriction asked separately, and notes that leaving it blank is not "no
protection" — CrowdSec, the 8G firewall, the admin IP rules and the login
limiter all still apply.

**2. Wordfence rate limiting was being made worse by the code.** The
diagnostic showed `scanner -> HTTP 206` (a successful range request) and
`production -> HTTP 429`, then `vulns` seconds later hit 429 on *scanner* too:
the limit counts requests, and a 1 KB range request spends one.

Two faults. `Retry-After` was ignored in favour of a guessed 20 seconds — the
server states the wait and the client was overriding it. And when scanner was
refused, the code went on to request the 100 MB production feed anyway, which
could not succeed and only deepened the limit; the log shows two 429s and two
pointless waits back to back. Now: `Retry-After` is honoured (capped at 300s,
45s default), production is skipped entirely when scanner was refused, and the
gap between the two feeds is 60s rather than the 5s I picked without evidence.

**3. `wp-notify.sh --test` failed silently.** The field log shows it returning
straight to the prompt with no output, which reads like success. It used
`send_mail ... && echo "sent"`, so a failure printed nothing. It now reports
the failure, shows msmtp's own error, and exits non-zero. A test command that
is silent when it fails is worse than not having one.

---

## Unreleased — `vulns` aborted on a rate limit and hid its own commands

From the field:

```
wordpress:~$ wp-plugins.sh vulns
  Fetching Wordfence Intelligence v3 scanner feed…
  Fetching Wordfence Intelligence v3 production feed…
  ⚠ Rate limited by Wordfence (HTTP 429).
wordpress:~$
```

Three separate faults, all introduced with the feed-choice feature.

**1. A failure on the second feed discarded the first.** With
`WORDFENCE_FEED=both`, `_wf_refresh` returned non-zero if *either* fetch
failed, so the whole scan aborted — despite the scanner feed having
downloaded successfully seconds earlier. The most useful feed was in the
cache and went unused. It now succeeds if **either** feed is available, and
only fails when neither is.

**2. `both` all but guaranteed the rate limit.** Two large downloads fired
back to back, the second being 100 MB+. Adding the option without considering
request rate made the default experience for anyone choosing it a 429 on
first run. There is now a pause between the two fetches, and a 429 waits 20
seconds and retries once — a burst limit generally clears, and giving up
immediately meant `both` users effectively never received the production
feed. The install prompt now says this outright rather than letting the
operator choose blind.

**3. The usage text listed none of the vulnerability commands.** Running
`wp-plugins.sh --nvd` printed help showing only `status`, `check`, `list`,
`doctor`, `update-plugins`, `update-themes`, `update-core` — while the
paragraph underneath it explained that ~91% of WordPress vulnerabilities live
in plugins. The headline feature was undiscoverable from its own help.
`vulns`, `vulns --nvd`, `vuln-sources`, `vuln-refresh` and `set-key` are now
listed.

Failure messaging also names the specific remedy: switch to a single feed with
the exact `sed` command, rather than leaving the operator to work out that
`both` was the cause.

---

## Unreleased — `${V:+X}${V:-Y}` is not if/else (and it leaked a secret)

The install summary printed:

```
  Admin slug:        /edith (custom)edith
```

`${V:+X}${V:-Y}` reads like a ternary and is not. When `V` is set and
non-empty, `:+` yields `X` **and** `:-` yields *the value of V*, so both halves
expand and the variable is appended to the "true" branch. When `V` is empty
only the second half expands and the line reads perfectly — which is why it
survived every run until someone actually used the feature.

The same line also displayed `/edith` while the URL genuinely served is
`/edith-login`. The slug itself worked correctly throughout; validation
confirmed it serves HTTP 302 and that the default path 403s.

**A check for the pattern found a second instance**, and that one was not
cosmetic:

```
"${CROWDSEC_ENROLL_KEY:+key provided (auto-enrol)}${CROWDSEC_ENROLL_KEY:-manual (after install)}"
```

Supplying a CrowdSec enrolment key would have printed **the key itself** into
the install summary and the log. It never surfaced because that field was left
blank in every test run — the only branch that reads correctly.

Both fixed with explicit tests.

**`test/check-param-expansion.py` added**, and it needed fixing before it was
worth having. The first version located the closing brace with `[^}]*`, which
breaks the moment the true-branch contains a nested `${...}` — exactly the
shape of the shipped bug. It reported CLEAN on its own test case while
correctly flagging the CrowdSec line, which has no nesting. Rewritten to
collect every `${VAR:+` / `${VAR:-` on a line and flag any variable used with
both operators; no brace-matching, so nesting cannot defeat it. Verified
against both real instances and a synthetic one.

`bash -n` passes all of these. They are valid shell doing precisely what they
were told.

---

## Unreleased — SMTP credentials unreadable by PHP (directory traversal)

The backtick fix worked — that error is gone from the install log. The
remaining failure was mail, and the symptoms looked contradictory:

- `wp-mail.sh doctor` reported the config present and correct
- the mu-plugin *was* loaded (its own handler logged the failure)
- yet PHPMailer reported `Could not instantiate mail function`, which is the
  **mail()** transport error, and sendmail then tried 127.0.0.1 and was refused

**Cause: the credentials directory was `root:root 0700`.** The file inside was
`0400` owned by uid 33 and looked correct, but www-data could not **traverse**
the directory, so `is_readable()` returned false, `wpvm_smtp_config()` returned
false, the `phpmailer_init` hook returned early, and PHPMailer stayed on
`mail()`. `doctor` disagreed because it runs as root via doas — the two were
reading with different privileges and reaching different answers.

A directory mode defeating a correct file mode is exactly the kind of failure
that points nowhere near its cause.

**Fixed:** directory `root:33 0750`, file `root:33 0440`. The PHP worker can
traverse and read; nothing else on the system can. The file is root-owned
rather than owned by uid 33 deliberately — a compromised PHP process must be
able to *read* the relay credentials to send mail, but now cannot rewrite
them to point at a server it controls.

**Three checks added**, because inferring from modes is what missed it:

- the credential **directory** mode and ownership, not just the file's;
- an end-to-end test — `podman exec --user 33 wordpress test -r ...` — which
  asks PHP, as the user it actually runs as, whether it can read the file;
- `wp-mail.sh test` now resolves the relay hostname before sending, so a
  typo'd host reports "does not resolve" instead of surfacing PHPMailer's
  "Could not instantiate mail function" and pointing at the mail system.

That last one matters for this log specifically: the relay was entered as
`mail.ironmail.systems`, which does not resolve. Both faults were present at
once, and each masked the other.

**Also:** the closing summary and README now suggest
`tail -800 /var/log/wp-install.log` rather than `tail -f`, so the whole
install is visible rather than only what arrives after you start watching.

---

## Unreleased — Backticks in an unquoted heredoc executed nft on the HOST

From a real install log:

```
Error: syntax error, unexpected newline, expecting string or last
add element
           ^
```

**Cause.** The generated nftables ruleset is built with
`NFT_CONF=$(cat << NFTEOF ...)` — an **unquoted** heredoc, because it has to
substitute the operator's CIDRs. A comment inside that body read:

```
# so wp-hardening.sh can open one live with `nft add element` -- no
```

The shell expands an unquoted heredoc body, so those backticks were command
substitution. Every install ran `nft add element` **on the Proxmox host**,
printed nftables' syntax error into the install log, and wrote the comment
out with the text replaced by empty output.

Nothing downstream broke, which is the uncomfortable part: it executed an
unintended command on the hypervisor and produced a scary error in the middle
of an otherwise-clean run, and the install carried on regardless.

**This is precisely the failure mode `scan-heredocs.py` existed to catch**,
and it was retired earlier in this project on the grounds that no heredoc
still wrote an executable script body. That reasoning was true and beside the
point: the hazard is the unquoted heredoc, not what its output is later used
for. A config heredoc expands its body exactly the same way.

**Fixed**, and the capability is restored as
`test/check-heredoc-backticks.py`, which finds backticks in any unquoted
heredoc across the repo. Verified three ways: it flags a known-bad file;
`bash -n` passes that same file cleanly; and the shell demonstrably
substitutes the command when the delimiter is unquoted and leaves it literal
when quoted.

Shell comments *outside* heredocs are unaffected — the shell does not expand
comments — so the other backticks in the file were checked and are safe.

---

## Unreleased — Production feed and ClamAV both offered at install

Two things that were hardcoded decisions are now operator choices, each with
its actual reasoning stated at the prompt.

**Wordfence feed: scanner / production / both.** The honest framing here is
not "production is better but heavy" — the feeds contain different things.
Scanner carries vulnerabilities that are still under research and therefore
absent from production, so it detects **more** and **earlier**; production
carries fully analysed records with CVSS vectors, references and patched
versions, which is better for deciding what to do and for client-facing
evidence, but a record only lands once analysis completes.

So production is optional for a **security** reason before a resource one:
using it alone narrows detection. A freshly disclosed plugin flaw is the one
most likely to be under active exploitation, and that is precisely the record
production does not have yet. `both` is offered as the combination with no
blind spot, costing disk and parse time rather than accuracy.

Implemented by splitting the fetch into a per-feed helper; the matcher reads
every cached feed file, so `both` needs no special case downstream and
duplicate findings collapse naturally.

**ClamAV: asked at install, default no.** The memory cost was the reason
given previously, and it was the least interesting one. ClamAV is a
general-purpose signature scanner built largely for email attachments, and
its coverage of obfuscated PHP webshells is weak next to the YARA rules
already installed, which target exactly that shape of threat. It
false-positives on some minified JavaScript, and a WordPress tree is full of
minified plugin assets — triage noise is how a scanner stops being read. Its
signatures also need refreshing, and a stale AV database is worse than none
because it looks like coverage.

Where it does earn its place, and the prompt says so: sites accepting visitor
file uploads, non-PHP payloads such as dropped ELF binaries that the YARA
rules do not target, and compliance regimes that simply require an AV
product. Answering yes installs it, fetches signatures during the install
rather than letting the first scan discover an empty database, and schedules
a weekly scan — weekly rather than daily because a full pass takes minutes
and the layers that matter most for WordPress already run daily.

---

## Unreleased — Wordfence API v3 (v2 is retired and the code pointed at it)

Reported by the operator, and correct: the integration was written against
Wordfence Intelligence **v2**, which required no authentication. v2 has since
been retired in favour of **v3**, which requires a token generated under
Integrations in a free Wordfence account and sent in the `Authorization`
header.

This mattered more than a version bump. Code pointing at a retired endpoint
does not announce itself — the daily scan would have failed quietly and the
site would have looked monitored while nothing was being checked. Worth
recording that my original research returned the v2 documentation and I
treated it as current; the operator's correction is what caught it.

**Changed:**

- Endpoint moved to `/api/intelligence/v3/vulnerabilities/scanner`, with
  `Authorization: Bearer <token>`.
- The token is prompted for at install, immediately after the CrowdSec
  enrolment key — the same shape of question, in the same part of the run.
- Persisted to `/etc/wp-install/vuln-sources.conf` (0600), the single file the
  vulnerability code reads, rather than left only in `vars.sh` which several
  tools source for unrelated reasons.
- `wp-plugins.sh set-key wordfence <token>` added for configuring it later.

**Failure paths are explicit rather than silent**, since a vulnerability
scanner that stops working quietly is worse than one that was never
installed. Verified across the matrix: no token with no cache fails with
signup instructions; no token with a cache warns and uses it; HTTP 401/403
reports a rejected token; 429 reports rate limiting; each falls back to the
cached feed when one exists and says how old it is.

**Scanner feed rather than Production, now documented as a decision.**
Production carries the fully analysed records and is well over 100 MB — a
poor thing to hand `jq` on a 4 GB VM also running WordPress and MariaDB.
Scanner is the minimal detection format, which is exactly the fields this
matching uses, and it additionally carries newly discovered vulnerabilities
not yet fully analysed. Smaller and earlier.

The privacy property is unchanged: the token authenticates the download, it
does not report what you run. The feed is still fetched whole and matched on
the VM.

---

## Unreleased — Email alerts from scheduled scans (`wp-notify.sh`)

Scans logged to syslog, which nobody reads on a VM they are not currently
looking at. They now email, through the relay already configured for
WordPress.

**One shared sender**, not a snippet copied into each job. This project has
been bitten repeatedly by the same logic living in several places and
drifting; the container run command alone turned out to exist in five.

**Host-side via msmtp rather than `wp_mail()`.** Reusing the WordPress mail
path would be the tidier reuse and was the first instinct. It is wrong here:
these alerts fire when something is broken, and "WordPress or MariaDB is
down" is simultaneously the moment an alert matters most and the moment
`wp_mail()` cannot run. Credentials are read from the same `smtp.php` the
mu-plugin uses — no second config file — and reach msmtp through
`--passwordeval` rather than the argument list, where `ps` would show the
relay password to any local account.

**Deduplicated by body content, 24h default.** A daily scan that emails the
same unpatched plugin every morning becomes a filter rule inside a week, and
then the finding that matters arrives unread. Hashing the *body* rather than
the subject matters: a subject like "3 findings" is identical two days running
even when the findings changed completely, and deduplicating on that would
suppress a genuinely new alert. Verified: identical findings suppressed,
changed findings sent immediately.

**Two deliberate exceptions:**

- **Malware emails on CRITICAL only.** HIGH includes a world-writable file —
  worth fixing, not worth an email at 03:30. Sending those daily is precisely
  how the CRITICAL mail stops being read.
- **Backup failure sends every time, no cooldown.** A repeated failure is the
  thing you most need to keep hearing about, and the error text will be
  identical each night, so content-dedup would silence it after the first.
  A backup failing silently for months is the most common way people find out
  they have no backups, at the worst possible moment.

Nothing changes if no relay is configured: every job still logs to syslog as
before, and `wp-notify.sh` exits cleanly rather than erroring.

---

## Unreleased — Vulnerability scan cron: scan once, not twice

The daily vulnerability scan was wired as the obvious inline cron form:

```
wp-plugins.sh vulns | grep -q FINDING && wp-plugins.sh vulns | logger
```

That runs the **entire scan twice** — two `podman run` starts of the wp-cli
container, and one `jq` invocation per installed plugin, doubled. On a site
with 30 plugins that is 120 jq calls to answer a question 60 could answer,
every day, forever.

Replaced with `wp-vuln-cron.sh`: runs once, captures the output, decides from
that. It logs a one-line summary plus the CRITICAL and HIGH findings
individually, and stays completely silent when there is nothing to report — a
daily job that says "nothing found" every day teaches the operator to ignore
it, and an ignored alert is worse than no alert because it manufactures the
feeling of monitoring.

**Also fixed while there:** colour escapes are now emitted only when stdout is
a terminal. These tools are read by humans *and* piped to `logger` by cron,
and raw `\033[31m` sequences in syslog are unreadable and break grep. Applies
to every path in `wp-plugins.sh`, not just the cron one.

Daily rather than weekly is deliberate and worth stating: Wordfence adds
dozens of records per week and disclosure-to-exploitation for WordPress
plugins is often measured in hours, so a weekly scan can leave a
known-exploited plugin live for six days.

---

## Unreleased — ARCHITECTURE.md (Mermaid diagrams)

Four diagrams, in a separate file rather than one unreadable chart in the
README, rendering natively on GitHub:

1. **Components and trust boundaries** — makes the structural point visible:
   MariaDB on a Podman `--internal` network with no host port and no route
   out, so a compromised WordPress cannot reach past it.
2. **What a request passes through** — layered by cost. A packet dropped at
   nftables is free; a request reaching PHP has already bought a WordPress
   bootstrap and a database query. That ordering explains why brute-force
   protection escalates *down* to the firewall instead of living in PHP.
3. **Install flow** — the two phases, split by the reboot the kernel switch
   requires.
4. **Update: candidate, cutover, rollback** — including the branch where
   `wordpress-old` is renamed back, and the GeoIP rebuild that follows a
   successful cutover.

Plus a tooling map showing which layer each script covers.

**One diagram type was swapped before shipping.** The tooling map was written
as a Mermaid `mindmap`, which is the fussiest diagram type in Mermaid and
whose documented syntax does not include quoted strings — and it could not be
rendered here to confirm. Replaced with a `graph`, whose behaviour is
predictable. Choosing the diagram type that can be reasoned about beats the
one that looks tidier and might not render.

Validated: fences balanced, every `subgraph` has a matching `end`, and every
`style` target resolves to a declared node. The first pass of that check
produced false positives because its node-declaration regex only matched
line-start declarations, missing nodes declared as arrow targets — fixed, and
worth noting since a checker that cries wolf is how real problems get waved
through.

---

## Unreleased — Plugin vulnerability scanning (`wp-plugins.sh vulns`)

`wp-plugins.sh status` answered "what is out of date". It now also answers
"what is actually vulnerable", matching installed plugins and themes against
known-vulnerable version ranges.

**Wordfence Intelligence is the default source**, and the reason is as much
privacy as cost. Wordfence publishes the complete database as a bulk feed with
no API key, free for commercial use. It is downloaded once, cached, and
matched **locally** — so the site's plugin inventory never leaves the VM. A
per-plugin API, by contrast, tells the provider your exact attack surface.
That is why Patchstack and WPScan are opt-in rather than default: they are
per-slug lookups, which is a fair trade for coverage but should be a decision
rather than a default nobody noticed.

NVD is available via `vulns --nvd` and framed honestly: keyword matching only,
5 requests per 30 seconds without a key, and WordPress plugin entries there
are sparse and noisy because plugin names are ordinary words. Useful as a
prompt to investigate, never as a verdict.

Keys are stored in `/etc/wp-install/vuln-sources.conf` at 0600.

**Verified before shipping:** the version comparator handles the shapes
WordPress plugins actually use (`1.2`, `1.2.3`, `203.0.113.4`) including
`1.10 > 1.9`, which naive string comparison gets wrong; and the range-matching
logic was simulated against a realistic feed structure covering inclusive
upper bound, inclusive lower bound, one patch above, well below, and a slug
with no records — all eight cases correct. The jq expression's *syntax* is
unverified, since jq is not available in this environment; its logic is what
was tested.

**Two honesty requirements built into the output.** A clean result states that
it means no *disclosed* vulnerability in that feed — around 46% of plugin
vulnerabilities have no patch at disclosure, and an unaudited plugin has no
CVEs by definition. And the Wordfence feed's licence requires that MITRE
copyright claims be displayed for MITRE-sourced records, so that attribution
is printed with every scan rather than buried in documentation.

---

## Unreleased — CrowdSec whitelist (and a path bug that would have silently disabled detection)

Login rate limiting made a lockout hazard concrete enough to need addressing:
CrowdSec bans at nftables, so a ban drops **SSH as well as HTTP**. Five
mistyped admin passwords and the operator is locked out of the VM, recoverable
only from the Proxmox console.

The installer now asks for never-ban addresses, pre-filled from answers
already given — reverse proxy and admin IP. The proxy is flagged in red,
because banning it takes the site down for **every visitor at once**: all
traffic arrives from it.

Managed afterwards with `wp-hardening.sh crowdsec-whitelist [list|add|remove]`,
which also shows currently-banned addresses, and surfaced by
`validate-wordpress.sh` — "am I about to lock myself out" should be answered
by the validator rather than discovered the hard way.

**Written as a postoverflow whitelist, not a parser whitelist.** A
parser-stage whitelist drops the events before any scenario sees them, so a
whitelisted address becomes invisible. At the postoverflow stage the bucket
still fills and the alert is still raised — only the ban is suppressed. If the
operator's own workstation is compromised and starts brute-forcing, it shows
up in `cscli alerts list` instead of having silent free rein. Both goals were
achievable; the parser stage would have quietly traded one for the other.

**Path bug fixed, introduced in the previous entry.** Only
`/opt/crowdsec/config` is mounted into the container (as `/etc/crowdsec`).
The login parser and scenario were being written to `/opt/crowdsec/parsers`
and `/opt/crowdsec/scenarios` — paths the container cannot see. CrowdSec would
have started cleanly, loaded neither, and brute-force detection would simply
never have fired, with nothing anywhere to indicate why. Found by checking the
container's actual mounts before adding the whitelist rather than assuming the
directory layout.

Verified: generated whitelist YAML parses, and the `add` path keeps `ip:` and
`cidr:` lists separate — CrowdSec validates that shape and silently ignores
the entire file if a CIDR appears under `ip:`.

---

## Unreleased — Login rate limiting (replaces Limit Login Attempts)

Two layers, because the application layer alone is the weaker half.

**`02-wpvm-login-guard.php`** — progressive lockout (5 failures → 15 min,
doubling per subsequent lockout, capped at 24 h). A fixed penalty is a rate an
attacker plans around; doubling makes sustained guessing against one address
pointless while a mistyped password still costs only the base wait. Hooked at
`authenticate` priority 5, ahead of `wp_authenticate_username_password`, so a
locked-out request never reaches bcrypt verification — deliberately expensive,
and most of the CPU this layer can save.

It also closes WordPress's **username-enumeration leak**: core distinguishes
"Unknown username" from "the password you entered is incorrect", confirming
which accounts exist and turning a guess at two unknowns into a guess at one.
Both now return identical text.

**CrowdSec parser + scenario** — the guard logs every outcome in a fixed
format and CrowdSec now reads it, banning the source at nftables. CrowdSec
could already see Apache access logs, but a failed and a successful login are
both a `POST /wp-login.php` there, indistinguishable without inspecting the
response body. The gap was never the bouncer; it was that **WordPress does not
log failed logins at all**.

**Decisions worth recording:**

- **`REMOTE_ADDR`, never `X-Forwarded-For`, in PHP.** mod_remoteip has already
  corrected `REMOTE_ADDR`, and only for the single proxy IP declared trusted.
  Reading the header in PHP would accept it from anyone — an attacker sends a
  fresh forged address per attempt and never accumulates a count. That is the
  most common way application-layer login limiters are defeated.
- **The parser reads the guard's `ip=` field, not Apache's `[client ...]`.**
  Behind a proxy the connection address is the proxy, and banning it would
  take the site offline for every visitor.
- **`blocked` events are not counted toward the ban.** The application layer
  already refused those, so counting them would double-count one attacker and
  fire on far fewer real guesses than intended.
- **A successful login clears the counter but not the escalation history**,
  so an attacker who guesses right once cannot reset their own penalty ladder.

Verified: the grok pattern matches all four event shapes wrapped in Apache's
error-log prefix, and the scenario filter selects the intended two. The
CrowdSec side is **untested against live traffic** — stage 09 prints the
`cscli explain` command to validate it on the VM.

---

## Unreleased — `wp-hardening.sh geoip-test`

GeoIP-enabled cutover and rollback both verified on hardware: the swap
happened, the forced failure triggered a revert, and GeoIP was then rebuilt on
the restored image with `mod_maxminddb` loading again. Full cycle clean.

That exposed a gap in what could be checked afterwards. `validate-wordpress.sh`
only confirms the module is **loaded** — which says nothing about whether the
database resolves addresses correctly, or whether the allow/block list does
what the operator believes it does.

`wp-hardening.sh geoip-test [ip]` now checks the parts that are checkable:
module live in the running Apache, database present **and fresh** (GeoLite2 is
republished weekly and allocations move — a stale database misclassifies real
visitors, which presents as random 403s rather than as an out-of-date file),
the policy read from the live `geoip.conf` rather than from `vars.sh`, and how
a given address resolves along with the verdict it would receive.

**It states plainly what it cannot do.** Every request originating on the VM
comes from a private address, and private addresses are exempt by design, so
an in-VM test will always be allowed regardless of policy. Reporting that as
"GeoIP works" would be worse than not testing at all. The command says so and
gives the two real end-to-end tests: curl from a host in a blocked country, or
curl from the trusted reverse proxy with a forged `X-Forwarded-For` — noting
that only the configured proxy IP is trusted for that header, so it cannot be
faked from elsewhere.

---

## Unreleased — ROLLBACK PROVEN. Every install-time path now verified.

The fault-injection test ran on real hardware and the rollback branch worked:

```
✔  Candidate healthy — swapping production to the new image now
   [rollback-test] forcing post-cutover health FAILURE for 'wordpress'
✗  Health check failed — rolling back…
✗  Rolled back to 6.9.4-php8.3-apache.
✔  'wordpress' container is running
✔  Image rolled back to the original: localhost/wordpress-geoip:6.9.4-php8.3-apache
✔  No leftover 'wordpress-old' container
✔  Site passes the real health check (HTTP + PHP + DB)
```

Worth noting what that last part demonstrates beyond the branch itself: the
restored image is the **GeoIP-built** one, so rollback returned the VM to its
actual prior state rather than to the upstream base image. And the retry loop
is visible in the log — the forced failure was hit six times before update.sh
gave up and reverted, which is the intended behaviour for a container that
might simply be slow to come up.

`TODO.md` has carried candidate/cutover/rollback coverage as deferred since
the repository was first split, on the grounds that it needed real hardware
and a deliberately broken image. Both halves are now proven: cutover in both
directions, and rollback by fault injection. **Every install-time and
update-time path in this project has now executed successfully at least
once.**

**One bug in the test script itself**, found by reading its own output: the
verdict printed `\033[32mROLLBACK WORKS.\033[0m` literally. `say()` used
`printf '%s'`, which does not interpret escapes. Changed to `%b`. Cosmetic,
but the summary line is the one thing an operator reads, and it should not
look broken at the exact moment it reports success.

---

## Unreleased — README voice

The README read as a specification: accurate, thorough, and anonymous. Added
the part that was missing — a first-person **"Why I built this"** section
before the table of contents, and a signed footer.

It opens on the three failures that motivated the project, in the order they
actually happen: a plugin four versions behind that nobody was watching while
the host and container were both patched; a nightly backup that had been an
empty file for a year because no one ever restored one; and an update that
broke a site at a bad hour with no way back. Then the distinction that the
whole design follows from — every one-click installer solves *"get WordPress
running"* and none solve *"still be running, still be yours, in six months."*

Written in first person and kept specific, because a README that says
"enterprise-grade security" tells a reader nothing, while "the backup was an
empty file and had been for a year" tells them exactly which problem this
exists to solve. Personality here is not decoration — it is the part that
explains *why* the opinionated defaults are what they are.

The closing paragraph restates the project's stance: every control states its
limits at the prompt rather than in documentation, because a control you
over-trust is worse than one whose edges you know.

Footer invites issues and pull requests, and says that a report of something
this gets wrong is the most useful thing to send — which, given how many of
this project's real bugs were found by running it rather than reading it, is
straightforwardly true.

---

## Unreleased — Closing line on the introduction

A one-line summary now sits below the signature, in the installer and at the
top of the README:

> "~91% of WordPress vulnerabilities live in plugins — where most hardening
> never looks. This one does."

Two deliberate choices in the wording. It says **"looks there too"** rather
than "scans your plugins for CVEs": `wp-plugins.sh` surfaces what is out of
date through the WordPress.org update API, which is the practical remediation
path, but it is not a CVE-matching scanner. Overstating that in the one line
people will remember would be precisely the behaviour the rest of this
installer refuses to engage in.

And the figure carries its source (Patchstack, *State of WordPress Security in
2026*) rather than floating as an unattributed statistic. A security tool
quoting a number at you without saying where it came from is asking for trust
it has not earned.

---

## Unreleased — Introduction before the first prompt

The installer opened straight onto "VM ID [101]:" with a three-line banner.
It now leads with a short explanation of what is actually different here,
shown once before anything is asked, ending **by RothITguy**.

The constraint applied while writing it: every claim has to be checkable
against the finished VM. So it names the specific mechanisms — MariaDB on an
`--internal` network with no host port and no egress; a CVE-scanned,
health-checked candidate container validated while production keeps serving,
with automatic rollback; digests rather than tags, so what was scanned is what
runs; backups whose exit status, completion marker and archive are all
verified before anything is rotated away; ~45 post-install checks that print
the command to fix each failure; and plugin CVE visibility, which is where
~91% of WordPress vulnerabilities live and which container scanning does not
reach.

It also states what this is **not** — not a managed service, not a substitute
for off-box backups, not protection against someone specifically targeting
you. "It raises the floor considerably and is honest about the ceiling."

That last paragraph is the point of the whole thing. An installer that lists
only its strengths sets someone up to over-trust it, and this project has
spent the last several rounds fixing exactly that failure mode at the level of
individual prompts. Doing it in the introduction and not at the top would have
been inconsistent.

A single Enter keypress separates it from the first prompt, so it is read
rather than scrolled past.

---

## Unreleased — Security reasoning on every relevant prompt, attributed

Extended the "state the bound of the control" principle across the installer.
Nine prompts now carry a signed *"What this does and does not buy you"* block,
rendered by shared `_sec_head` / `_sec_note` helpers so the format and the
attribution stay consistent:

- **Root password** — root SSH is disabled unconditionally, so this is a
  console-only credential. That is deliberate (a recovery path independent of
  the network, SSH, and whether the admin account was created), but it means
  the password is only as meaningful as the Proxmox login that can open that
  console. Hypervisor-tier secret, not a throwaway. Placed *before* the retry
  loop, or it would reprint on every mistyped confirmation.
- **Network mode** — framed as a security decision, not just networking:
  SSH and wp-admin restrictions, reverse-proxy trust, and any external rule
  naming this VM are all keyed to its address. A DHCP lease change moves the
  host out from under all of them silently.
- **SSH source restriction** — the highest-value control here, because it
  removes the host from internet-wide brute-forcing entirely rather than
  surviving it; and it trusts the network, so a compromised workstation
  inside the allowed range is unaffected by it.
- **Custom wp-admin slug** — named as obscurity, and defended as worth having
  on its own terms (bots only try `/wp-login.php`, so they get a 403 before
  PHP runs). Then what it does not stop: a leaked reset email, a plugin that
  prints the login URL, the REST API. A filter, not a secret.
- **CrowdSec enrolment** — states plainly that signals about attacks on this
  VM leave it, alongside the real gain (a shared blocklist of addresses
  already attacking others), so it is a decision rather than an unnoticed
  default.
- **Digest pinning** — guarantees **identity, not safety**. A pinned image
  with a critical CVE stays pinned to that vulnerable image; pinning is what
  makes Trivy's verdict meaningful, not a substitute for it.
- Plus the egress firewall and GeoIP blocks from the previous entry.

Each block is signed **— RothITguy**, making clear these are the project
author's considered judgements rather than generic vendor boilerplate. The
signature is applied once per reasoning block via a helper rather than
sprinkled through the output, so it reads as authorship rather than noise.

---

## Unreleased — Security prompts state their own limits

The egress caveat existed but was structurally backwards: the concrete,
memorable examples (a reverse shell on 4444, IRC on 6667) were attached to the
**benefit**, while the limitation was abstract and sat above a paragraph of
reassurance about opening ports later. That is how a control gets
over-trusted — the vivid part sells it and the bound gets skimmed.

Reordered so the limitation is as concrete as the benefit and appears
immediately before the question, with nothing between it and the prompt.

**Applied the same standard to GeoIP**, which had no limitation statement at
all. It now says plainly that country filtering is very effective against
bulk opportunistic traffic — which is most of what hits a WordPress site —
and is defeated in seconds by a VPN, proxy or Tor exit in an allowed country.
A noise filter, not a boundary. It also warns that legitimate visitors
travelling or on a VPN will be blocked, and confirms that LAN and loopback are
exempt so it cannot lock the operator out of wp-admin.

The principle: if the honest bound on a security control is worth writing in
the README, it is worth putting in front of the person choosing whether to
rely on it.

---

## Unreleased — Optional outbound (egress) firewall

`TODO.md` has carried egress restriction as deferred, on the grounds that
host-level egress rules are brittle against legitimate update paths and the
network edge is the better layer. That reasoning holds for a *default*; it
does not hold for an informed opt-in, which is what this adds.

**Off by default.** Answering no leaves behaviour exactly as before — only the
hypervisor management plane is blocked. Answering yes allows 53, 123, 67/68,
80, 443 and the mail ports, and drops everything else with rate-limited
logging.

Each allowed port has a named consumer, so the list describes this system's
actual dependencies rather than a guess: DNS and NTP (chrony — TLS validation
and log correlation depend on it), apk repositories, container registries,
WordPress and plugin update APIs, CrowdSec CAPI, MaxMind, the Trivy
vulnerability database, and SMTP.

**Stated honestly in the prompt and the README:** 443 must stay open, so this
is not containment against a determined attacker. It removes the easy
options — C2 on an odd port, a reverse shell on 4444, IRC on 6667, bulk
exfiltration over a random high port.

**Two ordering hazards handled, both of which fail silently if you get them
wrong:**

- The `forward` chain now accepts traffic *toward* the container subnets
  before any egress allowlist is consulted. WordPress reaches MariaDB across
  wp-front/wp-db, and a "restrict what containers may send" rule placed above
  that would sever the database connection while looking like a hardening win.
- The `output` chain accepts `ct state established,related` and loopback
  before anything can drop. Without it the reply packets of an *inbound* SSH
  session count as new egress and get dropped — locking the operator out of a
  VM that is otherwise fine.

**Runtime management** via `wp-hardening.sh egress-list|egress-allow|egress-deny`.
Added ports live in nftables named sets, so a change applies to the running
ruleset immediately — no regeneration, and no window where the firewall is
absent — and is persisted to `/etc/wp-install/egress-extra.nft`, which the
main ruleset includes. That file is created empty at install because nftables
treats a missing include as fatal, and a fatal ruleset error means the VM
boots with **no firewall at all** — much worse than the feature not working.

---

## Unreleased — Rollback fault-injection test (`test/vm-rollback-test.sh`)

The post-cutover rollback branch is the last significant path in this project
that has never executed. It cannot be reached with a normal image, because it
requires a candidate that PASSES validation and then a production container
that FAILS it — from the same image.

So it is now tested by fault injection rather than by contriving a broken
image. `wp-health-check.sh` is temporarily replaced with a wrapper that passes
through for the candidate and fails for the container named `wordpress`. The
two calls are distinguishable by their first argument (`wordpress-candidate`
vs `wordpress`), so everything up to the cutover behaves exactly as in
production and only the post-cutover verdict is forced. The real rename,
restore and restart code then runs — this is a genuine test of that branch,
not a simulation of it.

Verified before shipping: the wrapper passes for `wordpress-candidate` and
fails for `wordpress`; a non-zero result there reaches the
`Health check failed — rolling back…` branch; and that branch does
`podman rm -f wordpress` before `podman rename wordpress-old wordpress`, so
the rename cannot collide with the container it is replacing.

One refinement to the checks while writing it: `check-line-continuations.py`
flagged a line in the new script that was a *comment* ending in a backslash,
followed by another comment — help text wrapping a long example command. A
trailing backslash on a comment line is not a continuation, so that was a
false positive in the checker, now fixed. Confirmed it still catches the
genuine bug by re-injecting it.

The script restores the real health check on every exit path including
`Ctrl-C` (trap, not just the happy path), refuses to run if a stale
`wordpress-old` already exists, auto-derives a target tag that differs from
the running one, and requires typing `rollback-test` to proceed. On failure it
prints the manual recovery sequence and the `qm rollback` fallback, and says
plainly that a Proxmox snapshot is the real safety net — the script cannot
undo a broken rollback, and finding out whether one exists is the point.

---

## Unreleased — Cutover proven end to end; wp-cli wrappers had no DB access

**The candidate/cutover path works, in both directions.**

```
✔  Candidate healthy (HTTP + PHP + DB confirmed) — swapping production to the new image now
✔  WordPress base image updated to 6.9.4-php8.4-apache
...
✔  WordPress base image updated to 6.9.4-php8.3-apache
```

That was the last major unexercised path in the project. `TODO.md` has carried
it as deferred since the beginning because it needed real hardware. It is now
proven forwards and back: candidate start, validation, rename to
`wordpress-old`, new container up, post-cutover validation, old container
removed.

**Separately: both wp-cli wrappers could not reach the database.**

`wp-mail.sh test` reported:

```
Error: Error establishing a database connection.
```

That is not a mail failure -- wp-cli never got as far as SMTP. The official
WordPress image uses `wp-config-docker.php`, which reads `DB_NAME`, `DB_USER`
and `DB_PASSWORD` from the **environment**. The wp-cli container mounted the
same html directory but was given none of those variables, so it loaded a
wp-config that resolved to nothing. `wp-plugins.sh` had the identical defect
and would have failed identically on first use.

Both now pass `--env-file /etc/wordpress/env` and
`-e WORDPRESS_DB_HOST=mariadb:3306` -- the same env-file the real container
uses, so they cannot drift.

Confirmed by the operator receiving a real message from the VM: `wp_mail()`
inside the container was working the whole time, which is exactly what this
diagnosis predicts. The relay credentials were never the problem.

**Error attribution fixed too.** `wp-mail.sh` reported a database failure
under "Credentials, TLS, DNS or reachability" -- pointing at the mail server
when the mail server was fine. A database error is now named as one, with an
explicit note that the relay was never contacted.

**Cosmetic:** `podman rename`/`stop` echo the container name, so cutover
printed a bare `wordpress-old` three times into the operator's output, looking
like a warning. Suppressed on stdout; stderr and exit status (which the
surrounding `if !` depends on) are untouched.

**Worth recording:** while making the above fix, the comment explaining it was
inserted inside a `podman run` line-continuation -- the exact mistake that
broke the installer two rounds ago. `test/check-line-continuations.py` caught
it before it shipped. That is the first time one of these checks has stopped a
regression rather than explained one after the fact.

---

## Unreleased — Candidate health check probed the wrong port

The cutover test got further than ever: the candidate started, and PHP, DNS
and the database all passed inside it. Only HTTP failed, with `none` -- no
response at all rather than an error code. Production was never touched.

**Cause: a port-namespace mistake.** The candidate publishes
`-p 127.0.0.1:18080:80`, so 18080 is the **host** side and Apache listens on
**80** inside the container. `wp-health-check.sh` does `podman exec` and
probes `127.0.0.1` *from within* that namespace, where nothing is bound to
18080 -- so a genuinely healthy candidate reported no HTTP response. The
other three checks passed precisely because none of them involve the port.

Two ports with the same name in different namespaces, one variable. The
host-side wget fallback a few lines below is correct to use 18080; the
`podman exec` probe never was.

**Fixed:** the candidate probe passes 80, like every other call site
(`WEB_CHECK_PORT=80` elsewhere -- this was the only defect). This was the
last unexercised bug in the never-before-run candidate path.

**Diagnosis improved.** `Unexpected HTTP response: none` said nothing useful.
A no-response result is now reported distinctly from a real HTTP error code,
states that the probe runs inside the container and the port must therefore
be the in-container one, and prints the sockets actually listening in there.
The argument is documented at the point it is read.

**Check added** (`test/check-healthcheck-ports.py`): every
`wp-health-check.sh` invocation must pass `80` or `WEB_CHECK_PORT`. Verified
by re-injecting the bug. (Its first version matched an `ok "..."` status
message that merely named the script and read an em dash as a port -- caught
and tightened to absolute-path invocations before shipping.)

---

## Unreleased — A nonexistent image tag is now reported as such

A cutover test targeted `6.9.3-php8.3-apache`, which does not exist on Docker
Hub. **The system behaved correctly** -- Skopeo could not resolve it, Trivy
could not find it, `DEPLOYMENT_PROFILE=production` refused to proceed on an
unknown security state, and production was never touched. The fail-closed
path worked.

The *diagnosis* was the problem. The operator was told:

> Scanner-side failures (DB download, registry timeout, corrupt cache) look
> like this — treat as unknown security state. [...] Investigate the scanner
> failure above and retry.

None of which applied. Trivy emits four errors for a missing tag and three
are irrelevant noise (no docker socket, no containerd socket, no podman
socket); the real one -- `MANIFEST_UNKNOWN` -- is last and easily missed. So
a mistyped version sent the operator to debug a scanner that was working
fine.

**Fixed in two places:**

- `scan_image` now recognises `MANIFEST_UNKNOWN`/`unknown tag` and says the
  tag does not exist, with the command to list the tags that do -- instead of
  reporting an unknown security state.
- More usefully, `_check_component` catches it **first**. Skopeo is the
  earliest thing to touch the registry, so the condition is detectable
  minutes before the pull and scan that would fail for the same reason. This
  required actually capturing Skopeo's stderr, which was previously sent to
  `/dev/null` -- so the distinction between "no such tag" (fatal) and "lookup
  failed" (transient, tag comparison is a reasonable fallback) was not
  available at all.

All three callers now stop on that condition; previously the return value was
discarded and execution fell through to the pull and scan regardless.
`_check_component` also got an explicit `return 0`, since its exit status is
now load-bearing rather than incidental.

---

## Unreleased — Clean install; `wp-mail.sh test` argument bug fixed

**A fully clean run.** Install-time validation `15 checks passed, 0 failed`,
post-install `Passed: 47  Warnings: 0  Failed: 0`. Every failure mode found in
the field so far -- the lost `cp`, the broken `podman run`, the missing
libmaxminddb, the `<RequireAll>` context, the GeoIP local-address 403, the
empty-User-Agent 403, the apostrophe, the conditionally-gated mu-plugin -- is
resolved on real hardware.

The only failure came from `--send-test-mail`, and it was mine:

```
Error: Too many positional arguments: contact@rothitguy.pro
```

`wp eval` takes exactly one positional (the code) and has no `$argv`
passthrough -- that is `wp eval-file`. I passed the recipient as a second
argument, so wp-cli rejected the call and the send never reached the relay.
The failure therefore looked like a mail problem when `wp-mail.sh doctor`
showed the whole path healthy: DNS resolving, TCP 587 reachable, credentials
present, mount read-only.

**Fixed** by passing the address through the container environment instead:
nothing to quote wrongly, and the address never becomes part of the PHP source,
so an unusual character in it cannot alter the code being evaluated. The
address is also validated before it reaches either the argument list or the
environment.

**Also:** `wp-mail.sh doctor` printed the mount as `/var/www/private:false`,
where `false` is the read-write flag -- so the correct state read like a
failure. It now says `mounted READ-ONLY (correct)`. And `mail` was missing
from the validator's "Sections:" hint.

---

## Unreleased — First real `update.sh` run: candidate could not start

`update.sh` had never been exercised on hardware -- `TODO.md` has carried
"full candidate/cutover/rollback coverage" as deferred precisely because it
needed a real VM. The first run found a latent bug in the candidate path.

```
(13)Permission denied: AH00091: apache2: could not open error log file
    /var/log/apache2/error.log
```

**Cause.** The candidate mounted `/var/log/apache2` as a bare `--tmpfs`,
which is root-owned. Apache in this image runs as **www-data**, not root --
which is exactly why the candidate must be granted `NET_BIND_SERVICE` to bind
:80 in the first place -- so it could not create `error.log` and refused to
start. Production has always worked because it bind-mounts
`/home/wpuser/wp/logs`, which stage 04 chowns to `33:33`. The candidate never
mirrored that.

**Fixed** by giving the candidate its own `logs-candidate` directory, owned
`33:33`, cleared before each run -- the same arrangement production has been
proving correct since the beginning, rather than a second mechanism with
different ownership semantics.

**A second reason this was hard to find, now also fixed.** A tmpfs is
destroyed with its container, so `podman rm -f` on the failed candidate
deleted the one log that explained the failure. The bind mount survives, and
the failure path now prints both `podman logs` and the candidate Apache
`error.log` inline instead of discarding them.

Everything downstream in that run -- "PHP did not execute", "mariadb hostname
does not resolve", "DB check did not run" -- was the health check probing a
container that had already exited, not four separate faults.

**Correct behavior worth noting:** production was never touched. The
candidate/cutover design did its job; only the candidate itself was broken.

---

## Unreleased — GeoIP working end to end; SMTP mu-plugin install fixed

**GeoIP now works completely.** From the field log: `Smoke test passed -
Apache loads mod_maxminddb in the new image`, then `WordPress responding and
healthy with GeoIP active`. Every fix in the chain landed -- libmaxminddb
carried into the final image, the build-time `ldd` gate, `<RequireAll>` inside
`<Location />`, the RFC1918/loopback exemption, and full mount parity in the
smoke test.

**Install validation is clean:** `15 checks passed, 0 failed`. Post-install:
`43 passed, 0 warnings, 1 failed`.

**That one failure was the new mail section catching a real bug of mine.**
`SMTP mu-plugin is missing` -- because I had installed it inside
`if [ -n "$WP_ADMIN_SLUG" ]`, which is where the *other* mu-plugin lives and
where `MU_DIR` is defined. With no custom slug (the default) that block is
skipped entirely, so mail transport was never installed and `wp_mail()` fell
back to PHP `mail()` with no sendmail present -- failing silently, which is
the precise thing this feature exists to prevent.

Fixed: its own unconditional block with its own directory variable, plus a
post-install verification, since assuming is what failed. It installs even
with no relay configured -- the mu-plugin returns early without its config
file, so `wp-mail.sh setup` can enable mail later with no container rebuild.

**Check added** (`test/check-install-conditionals.py`): flags any
must-always-install payload file sitting inside a conditional. Verified by
re-introducing the exact bug -- it reports it. Also added
`test/run-all-checks.sh` to run every static check and both syntax sweeps in
one command, with a note in its header that these are necessary and not
sufficient.

---

## Unreleased — Smoke test mount parity, mail validation, plugin CVE answer

**The health check passes.** `HTTP response: 302`, `ALL CRITICAL CHECKS
PASSED`. The User-Agent root cause is closed.

**The smoke test did its job.** It rejected a bad GeoIP image and left the
running container untouched -- "the site is still up and still serving" --
which is exactly the systemic gap it was added to close.

**But the failure it reported was its own.** `Invalid command 'Header'` is
mod_headers not being enabled, because the smoke test mounted
`wp-security.conf` without `headers.load`. The comment above that block said
the test "must mount EVERY file the real container will mount", and then
hand-maintained a second list anyway -- twice now (first geoip.conf, then
headers.load). Fixed structurally: one `GEOIP_VOL_ARGS` list is built once
and used by both the smoke test and the real run, including the conditional
`remoteip.conf`, so they cannot drift.

**New: `validate-wordpress.sh` mail section.** Runs on every validation:
relay configured, credential file `0400`/uid 33, file outside the docroot,
mu-plugin present, mount read-only, firewall rate limit live. A real delivery
is opt-in via `--send-test-mail <addr>` -- a command people run repeatedly
should not mail a person every time -- and it goes through `wp_mail()`
itself, since testing the relay another way proves the relay works while
saying nothing about whether WordPress can use it.

---

## Unreleased — REGRESSION FIX 3: an apostrophe broke the health check

The User-Agent fix was correct; the comment I wrote explaining it was not.

```
/usr/local/bin/wp-health-check.sh: line 54: //: Permission denied
```

The PHP probe is passed to the interpreter as a **single-quoted shell
string**. I put the explanation inside that block, and the prose contained
`PHP's` and `site's`. Each apostrophe terminates the string; everything after
it is handed to the shell, which then tried to execute `//` as a command. The
probe never ran, so HTTP reported `none` on every retry.

`sh -n` passed it. The file remained valid shell -- just a completely
different program from the intended one. (A different apostrophe placement
*can* produce a syntax error, so this is not reliably caught either way,
which is the point.)

**Fixed** by moving all prose into shell `#` comments above the block, where
apostrophes are harmless -- the file already contains "server's" and "can't"
there safely. The PHP block now holds only PHP.

**Check added** (`test/check-embedded-quotes.py`): finds single-quoted
embedded code blocks (`php -r`, `perl -e`, `awk`, `python -c`) and reports
any that get terminated mid-prose by an apostrophe. It understands the
deliberate `'"$VAR"'` splice idiom and does not flag it, and it blanks shell
comment lines first so a comment that merely *describes* the pattern is not
mistaken for one (which it was, on the first attempt -- caught and fixed
before shipping this time).

Verified by re-injecting the exact bug: the checker reports it.

---

## Unreleased — MaxMind credential prompt no longer degrades silently

Answering `y` to GeoIP and then getting `GeoIP: disabled` in the summary, with
no `/var/log/wp-geoip.log` to explain it, was a UX failure rather than a bug:
the License Key had come back empty, so `GEOIP_ENABLED=0` and
`wp-geoip-setup.sh` was never run.

Why that was easy to miss: the License Key prompt is a no-echo read, so a
paste that failed to register looks identical to typing it correctly. The old
code printed one warning and continued straight into the digest-pinning
explainer, which pushed it off screen within a second.

Now it re-prompts rather than degrading silently -- the same pattern the
production profile already uses for a missing SSH key -- says specifically
*which* field was empty and that the key prompt does not echo, links the
MaxMind page, and requires an explicit `n` to continue without GeoIP. On
success it confirms what was captured (account ID, and the key's **length**
only, never its value) so a bad paste is visible immediately. The skip path
now also points at `wp-geoip-setup.sh`, which can enable GeoIP later with no
reinstall.

---

## Unreleased — ROOT CAUSE of the persistent 403: the WAF blocked our own probe

The install now completes: 14 of 15 post-install checks pass, the container
is up, port 80 listens, and the validator's own HTTP check reports a non-error
response. The single remaining failure was the 403 that has appeared in every
field log since the beginning — and the contradiction in this run is what
isolated it, since GeoIP was disabled, so GeoIP was not the cause.

**The 8G firewall this project installs contains, deliberately:**

```apache
RewriteCond %{HTTP_USER_AGENT} ^$ [NC]
RewriteRule .* - [F,L]
```

That 403s any request with an empty `User-Agent`, which is a sound rule --
it is a common scanner signature. But `wp-health-check.sh` probes the site
with PHP's HTTP stream wrapper, which sends the `user_agent` ini value, and
that is **empty by default** in the official WordPress image.

So the site's own WAF had been blocking the installer's own health check on
every request, for the entire life of this project. It explains the exact
signature seen every time: PHP passes, DNS passes, the database query
passes, and HTTP returns 403 through all 24 retries while the container is
demonstrably healthy.

**Fixed** by having the probes identify themselves (`User-Agent:
wp-health-check/1.0`) rather than by weakening the rule. This is also better
practice independently: health probes are now distinguishable in the access
log instead of looking like anonymous scanner traffic.

Applied to every in-container probe, not just the one that surfaced:
`wp-health-check.sh`, `validate-wordpress.sh`, `update.sh` (three candidate
and cutover probes) and `wp-geoip-setup.sh`. The BusyBox `wget` probes send a
UA of their own today, so they were not failing -- they are set explicitly so
a future BusyBox change cannot reintroduce this silently.

Verified that the chosen string matches none of the six 8G user-agent
patterns, and restricted it to `[A-Za-z0-9./_-]` so it cannot trip a future
rule either.

---

## Unreleased — GeoIP config context + local-address exemption

The libmaxminddb fix worked: the build's new `ldd` gate passed, the module
loaded, and Apache got past `LoadModule`. It then failed on the next thing:

```
AH00526: Syntax error on line 10 of /etc/apache2/conf-enabled/geoip.conf:
<RequireAll not allowed here
```

**Two bugs, the second of which would have surfaced the moment the first was
fixed.**

1. **`<RequireAll>` in the wrong context.** It is an authorization container
   and Apache permits it only in *directory* context (`<Directory>`,
   `<Location>`, `<Files>`, `.htaccess`). `geoip.conf` is written into
   `conf-enabled/`, which is *server* context, so Apache rejected it and
   refused to start — taking the whole site down, not merely disabling
   country filtering. Now wrapped in `<Location />`, which is valid context
   and matches every URL including ones with no filesystem mapping.

2. **Private and loopback addresses have no country.** GeoLite2 has no entry
   for RFC1918 or `127.0.0.1`, so `Require env MM_COUNTRY_CODE` can never
   succeed for them. With `whitelist: US` that meant the in-container health
   check (127.0.0.1) would 403 forever — the install could never see
   WordPress as healthy — **and the operator's own LAN access to wp-admin
   would have been blocked**. Local and RFC1918 ranges are now exempted via
   `<RequireAny>`. This does not weaken filtering for real visitors: where a
   reverse proxy is in front, `mod_remoteip` has already substituted the real
   client address from `X-Forwarded-For` before authorization runs.

**Why the smoke test added last round did not catch this.** It mounted only
`maxminddb.load` — so it validated that the *module* loads, and reported
"Syntax OK", while the file that was actually broken was never mounted. A
smoke test that does not mount what the real container mounts is testing a
different container. It now mounts `geoip.conf`, `wp-security.conf` and the
GeoIP database directory as well.

**Check added:** an Apache container-nesting validator that renders
`geoip.conf` for both whitelist and blocklist modes and fails if
`<RequireAll>`/`<RequireAny>` appears outside directory context, or if any
container is unbalanced. Verified against the original broken form — it flags
it correctly.

---

## Unreleased — REGRESSION FIX 2: broke the WordPress run command

The GeoIP fix from the previous round shipped with a bug of mine that stopped
the installer dead:

```
Error: requires at least 1 arg(s), only received 0
```

**Cause.** To stop stage 06 and `wp-geoip-setup.sh` from drifting apart, I
made stage 06 record the container config to a file. I inserted that write
*into the middle of the multi-line `podman run` command* — after
`-e WORDPRESS_DEBUG="" \`. A trailing backslash continues onto the next line,
and the next line was a comment, so `#` swallowed the remainder of the
logical line: the image argument was never passed. Podman received flags and
no image and refused, and `set -e` ended the install.

**Both `bash -n` and `sh -n` passed on this**, because it is perfectly valid
shell. It is only semantically wrong. Syntax checking cannot catch this class
of error, and I had been treating a clean syntax sweep as sufficient evidence.

**Fixed:** the record is written before the run command begins.

**Two checks added** (`test/check-line-continuations.py`, and a semantic pass):

- **Line-continuation integrity** — a line ending in `\` must not be followed
  by a comment (which truncates the command) or by a bare statement (which
  splits it). Verified by re-injecting the exact bug into a copy: the check
  catches it while `sh -n` still reports the broken file as fine.
- **Every `podman run` must end with an image argument** — joins each
  invocation across its continuations and checks the final token.

**The second check immediately found a third instance of the same drift.**
The `wp-container` OpenRC service — the thing that starts WordPress on
*every boot* — was a third place constructing the container, with its own
hardcoded config and volume list. A site address or SMTP relay configured at
install would have worked until the first reboot and then silently vanished.
It now sources the same record, so all three paths share one definition. The
historical literal survives only as a fallback for a service file written
before this change.

---

## Unreleased — GeoIP root cause: missing runtime library

The GeoIP build log identified it precisely. `mod_maxminddb.so` is linked
against libmaxminddb (`-lmaxminddb` in the link line). The builder stage gets
`libmaxminddb0` as a dependency of `libmaxminddb-dev` — the apt output lists
it under *"The following NEW packages will be installed"*, proving the base
image does not have it. But the final stage starts fresh from that base image
and copied **only the module**. The result was a `.so` with an unsatisfiable
runtime dependency: `LoadModule`'s `dlopen()` failed with
`libmaxminddb.so.0: cannot open shared object file`, Apache refused to start,
and the container exited instantly — after the working container had already
been destroyed.

The build *succeeded*. That is what made it quiet: a green build producing an
image that cannot start.

**Three fixes, at three different depths:**

1. **The bug** — the builder now stages `libmaxminddb.so.0*` into `/tmp/deps`
   and the final image copies it to `/usr/local/lib` (on Debian's default
   `ld.so` path) then runs `ldconfig`.
2. **The check that was missing** — the build now runs `ldd` on the module and
   *fails the build* if anything is unresolved. A structurally broken image
   can no longer be produced at all.
3. **The systemic gap** — `wp-geoip-setup.sh` destroyed the running container
   before proving the replacement worked. Every other risky swap here
   validates a candidate first (update.sh's loopback-candidate pattern); this
   one didn't. It now runs `apache2ctl configtest` against the new image in a
   throwaway container **before** `podman rm -f`, and aborts with the site
   still running if that fails.

**Also fixed: remediation commands that send you down a blind alley.** The
validator prints `podman logs --tail 50 wordpress` as the fix-it command. Run
from the admin account — which is non-root by design — that invokes *rootless*
Podman against an empty container store, so it reports subuid warnings and no
logs, while the real rootful container sits untouched. Every such command now
says `doas podman`. (This is precisely what happened when diagnosing this
failure: the output looked like a Podman configuration problem and said
nothing at all about WordPress.)

---

## Unreleased — GeoIP rebuild fixes (from a second real deployment)

A second field install got much further — the previous regression is fixed and
the installer ran end to end — but finished with WordPress `exited` and
`mod_maxminddb is not loaded`. Three separate problems, one of them mine.

**1. My bug: enabling GeoIP silently reverted two features.**
`wp-geoip-setup.sh` rebuilds the WordPress container from scratch with its
own hardcoded env and volume list. I added the site-address config
(`WP_HOME`/`WP_SITEURL`/proxy scheme handling) and the SMTP credential mount
to stage 06 without mirroring them there, so the moment GeoIP ran, both were
discarded — outbound mail would have stopped working with no error anywhere.

Fixed by removing the duplication rather than adding to it: stage 06 records
the wp-config extras and extra mounts once to
`/etc/wp-install/wp-run-extra.env` (0600), and `wp-geoip-setup.sh` sources
that file. Two paths, one definition, so they cannot drift again. Verified
the record round-trips byte-identically, including PHP `$_SERVER` references
and embedded quotes.

**2. GeoIP reported success while leaving the site down.** Its health loop
failed all 12 attempts, printed a warning, then fell through to `exit 0` —
and stage 06 tests that exit status, so the installer announced "GeoIP
filtering active" while the container it had just rebuilt was failing to
start. It now exits non-zero on an unhealthy rebuild and prints the specific
diagnostic and recovery commands (including how to restore a working site
without GeoIP). No automatic rollback: reconstructing the pre-GeoIP run
command is exactly the duplication that caused problem 1.

**3. Production profile now fails closed on inactive GeoIP.** Consistent with
image verification, digest pinning, the CrowdSec bouncer and sysctls — a
requested control that did not take effect is a failed production install.
Country filtering silently inactive means every request is allowed through,
which is the false sense of protection that profile exists to prevent. Stage
06 also now reports explicitly when the container is not running after the
rebuild, rather than describing it as a missing feature.

**Corrected one of my own diagnoses:** I initially suspected the
`/etc/init.d/wp-container` image was left stale because `wp-geoip-setup.sh`
patches it before stage 07 creates it. On reading the code, stage 06 already
re-reads the effective image from the running container, so the service is
written correctly. No change made — recorded here because it was wrong.

**Not yet diagnosed:** *why* `mod_maxminddb` fails to load. That needs
`podman logs --tail 50 wordpress` and `/var/log/wp-geoip.log` from the failed
VM. Also unexplained: `/` returned HTTP 403 to the in-container health check
for 23 consecutive retries *before* GeoIP ran, while PHP, DNS and the
database all passed — the container was healthy and something in the Apache
config was refusing that specific request.

---



WordPress could not send mail on this VM, and did so silently. The official
container has no `sendmail`, so PHP `mail()` had nothing to hand a message
to; `wp_mail()` returned without a visible error and the UI reported success.
Password resets, notifications, contact forms and WooCommerce receipts were
all being dropped with nothing in any log. No security evaluation caught it,
because it isn't a vulnerability — it's a functional gap that only shows up
when someone needs a password reset.

**Direct-to-relay rather than relaying through the Proxmox host.** PVE's
Postfix is `loopback-only` by default, so using it would have meant binding
it to the bridge and adding the guest to `mynetworks` — reopening a
guest→host capability immediately after adding a rule to block this VM from
the hypervisor's management plane, and creating something a PVE upgrade can
silently revert. A dedicated per-site app password keeps blast radius to one
revocable credential and leaves hypervisor alerting untouched.

- **Interactive prompts** with an explanation of *why* mail fails silently,
  why a dedicated credential matters, and what the port choices mean. Blank
  skips, with a warning naming the consequence.
- **`payload/mu-plugins/01-wpvm-smtp.php`** hooks `phpmailer_init`. Sets a
  10s timeout instead of PHPMailer's 300s default (an unreachable relay
  otherwise hangs registration and password-reset requests for five minutes
  each), sets the envelope sender for SPF alignment, and forces
  `wp_mail_from`/`_from_name` so WordPress stops sending as the usually
  unauthorized `wordpress@<domain>` — which under DMARC `reject` is the same
  silent-drop failure. Certificate verification is left on and deliberately
  not exposed as a toggle.
- **Credentials outside the docroot**: `0400`, uid 33, mounted read-only at
  `/var/www/private/`. Not a container env var, since `podman inspect`
  prints those. Values are escaped for PHP single-quoted context, so an app
  password containing a quote or backslash survives intact.
- **`payload/bin/wp-mail.sh`** — `status`, `test <addr>`, `setup`, `doctor`,
  `log`. `test` goes through `wp_mail()` itself rather than swaks or
  `openssl s_client`: testing the relay another way would prove the relay
  works while saying nothing about whether WordPress can use it.
- **nftables rate limit** on outbound submission (30 new connections/hour,
  burst 10, throttled logging). Stated honestly in the docs as a
  connection-level throttle and tripwire, not a per-message cap.
- **Harness section 9** verifies configuration, file mode/ownership,
  docroot exclusion, mu-plugin presence, read-only mount, and the live
  firewall rule — without sending a live message, since that is a side
  effect a default test run should not have.

---

## Unreleased — REGRESSION FIX: installer was broken by the monolith split

**This one was mine, and it broke the installer outright.** A real deployment
failed at:

```
chmod: cannot access '/tmp/tmp.XXXXXXXX/install-wordpress.sh': No such file or directory
```

**Cause.** In the monolith, `install-wordpress.sh` was *generated* in place by a
~5,880-line quoted heredoc spanning original lines 2294–8175. The split
replaced that heredoc with a `cp` from `payload/`. But `lib/03` ends at
original line 2293 and `lib/04` begins at 8176, so the heredoc's opening line
landed in the **gap between two output files** — and the split tooling only
emitted a replacement when it encountered the opener *inside* the range it was
currently building. The `cp` was dropped silently. The `chmod +x` that had sat
on the far side of the heredoc survived into `lib/04` and pointed at a file
nothing ever created.

**Why the original verification missed it.** The post-split check proved that
every non-replaced line of the original was present, in order, byte-identical —
and that was true, which is exactly why it was misleading. It verified *nothing
was lost from the original*. It never verified *everything intended to be added
was actually added*. Those are different claims, and only the first was tested.

**Fixed:** the copy is restored at the top of `lib/04`, now with an explicit
readable-source check so a missing or half-fetched `payload/` fails with a
sentence naming the cause instead of an error about a temp path.

**Checks added, so this class of bug can't recur silently:**

- **Producer-before-consumer** for host-side artifacts: every `${TMPDIR}/…`
  path must be created by some earlier line than the one that reads,
  `chmod`s, or copies it. Run against all eight `lib/` files in sourcing
  order; this is precisely the check that would have caught the failure.
- **Payload reference resolution**: every `${PAYLOAD_DIR}/…` referenced by any
  stage must resolve to a file that exists (21 references, all resolving).
- **No orphaned tooling**: every script in `payload/bin/` must be installed by
  some stage.

All three pass. Worth stating plainly: the split's line-preservation proof was
sound and still shipped a broken installer, because it answered a narrower
question than the one that mattered.

---

## Unreleased — WordPress plugin/theme update visibility (`wp-plugins.sh`)

A gap found by looking at what the project *doesn't* cover rather than
auditing what it does — and none of the three security evaluations caught it,
because each reviewed the code as written rather than its coverage.

Everything here defended the **container**: digest-pinned images, Trivy
scanning, fail-closed production gates, `update.sh` for image swaps. But
`trivy image` scans the image's OS packages and PHP libraries, and plugins and
themes aren't in the image — they're in the mounted `wp-content` volume,
installed after deployment. Nothing scanned them, nothing reported them going
stale, and a container-image update only ever updated WordPress **core**.

The proportions make that lopsided. Per Patchstack's *State of WordPress
Security in 2026*, of 11,334 vulnerabilities disclosed in 2025 roughly **91%
were in plugins and 9% in themes — core accounted for about six**. Around 43%
require no authentication, and disclosure-to-exploitation is often measured in
hours. So the existing hardening comprehensively addressed the ~6 while the
~11,300 had no coverage at all.

**New: `payload/bin/wp-plugins.sh`**

- `status` — core, plugin, and theme updates available, plus inactive plugins
  (whose code is still on disk and still reachable, a routine entry point).
- `check` — the cron entry point. Silent when everything is current, so a
  weekly job doesn't become noise; reports via syslog with the specific plugin
  names when something is pending.
- `update-plugins` / `update-themes` — explicit, optionally per-slug.
- `update-core` — warns first that `update.sh wp` is the preferred path on
  this VM (pinned, Trivy-scanned image with the candidate/cutover and rollback
  machinery) and that writing core into the volume diverges from the image.
- `doctor` — image, volume, container state, wp-cli self-check, DB reachability.

Wired into stage 08 with a weekly cron report (Mondays 07:00 UTC).

**Design decisions worth stating explicitly:**

- **Reports, never auto-updates.** ~46% of disclosed plugin vulnerabilities
  have no patch at disclosure, so blanket updating cannot close that window;
  plugin auto-update has itself been a supply-chain delivery mechanism; and an
  unattended update that breaks a live site does so unobserved. This matches
  the existing container-layer posture, where cron runs `podman auto-update
  --dry-run` rather than an actual swap.
- **Uses the official `wordpress:cli` image, digest-pinned** alongside the
  other three. Downloading `wp-cli.phar` at runtime would have been simpler
  and would have added precisely the unverified supply-chain dependency this
  project refuses elsewhere (see the Trivy installer checksum item in
  `TODO.md`).
- **Shares the running container's network namespace**
  (`--network container:wordpress`) rather than re-attaching `wp-front` and
  `wp-db` by hand, so it resolves `mariadb` and reaches api.wordpress.org
  exactly as WordPress does, with no duplicated network wiring to drift out of
  sync.
- **Runs as uid 33 (www-data)**, so anything written into the shared volume
  lands with the ownership WordPress expects rather than root-owned files
  WordPress then can't modify.
- **Non-fatal image pull at install.** A registry hiccup shouldn't fail an
  otherwise-good install; the tool degrades to a clear error naming the pull
  command.

---

## Unreleased — WordPress site address configured at install time

An independent improvement rather than an audit response. Previously the
installer configured the infrastructure thoroughly but left WordPress itself
unconfigured: the VM came up, and whoever first browsed to it completed the
setup wizard, at which point **the VM's raw IP became the site's permanent
identity** — written into `wp_options.siteurl`/`.home`, and from there into
permalinks, emails, password-reset links, and serialized plugin/theme option
arrays. Moving to the real domain afterwards then needs a `wp-cli
search-replace` (a plain SQL find-and-replace corrupts serialized data,
because it doesn't fix the embedded string lengths).

**New prompts** (all optional; blank keeps the previous IP-based behavior, so
a lab VM is unaffected):

- **Site domain** — validated as an RFC 1123 hostname. Accepts a pasted
  `https://example.com/` and strips it back to the hostname, but rejects an
  internal-space typo like `exa mple.com` rather than silently deploying under
  a domain nobody typed.
- **Scheme** — defaults to `https` when a reverse proxy IP was given (the
  common NPM/Caddy/nginx arrangement) and `http` otherwise, since nothing in
  this VM terminates TLS on its own.
- **Site title** and **admin email**, asked only when a domain is set.

**What this generates**, in `wp-config.php` via `WORDPRESS_CONFIG_EXTRA`:

- `WP_HOME` **and** `WP_SITEURL`, always both. Setting only `WP_HOME` is a
  known misconfiguration, not merely an incomplete one: `WP_SITEURL` then
  still resolves from the stale database value, which
  `wp-login.php?action=logout&redirect_to=…` can be used to disclose
  (typically the raw VM IP). Because constants take precedence over the
  database, the site is also now portable — changing domains is a config edit
  and a restart, not a data migration.
- **`X-Forwarded-Proto` handling, but only when a trusted proxy is
  configured.** With TLS terminated upstream, PHP sees plain HTTP and
  `is_ssl()` returns false, producing the classic infinite redirect loop.
  WordPress core has declined to fix this for over a decade (Trac #15733) and
  its own documentation says to handle it in `wp-config.php`. The catch is
  that `X-Forwarded-Proto` is an ordinary request header — anything that can
  reach port 80 directly can set it — so trusting it unconditionally would
  let a direct caller assert "this was HTTPS" and defeat `FORCE_SSL_ADMIN` for
  their own session. It is therefore gated on `PROXY_IP`, the same trust
  signal `mod_remoteip` already uses for `X-Forwarded-For`. The leftmost value
  of the header is used, since a multi-hop request yields a comma-separated
  list whose first entry is the original client's scheme.
- **`FORCE_SSL_ADMIN`** alongside that — but deliberately *not* when `https`
  was chosen with no proxy configured, where forcing SSL on an admin panel
  with no working HTTPS path in front of it would lock the operator out of
  `wp-admin` rather than protect anything. That combination warns instead.

Verified that setting `WP_HOME` doesn't break the install's own gate: the
loopback health check accepts 301/302 (it deliberately doesn't follow offsite
redirects), and its PHP-execution and database checks are independent of the
HTTP status, so a redirect to the configured domain still passes.

---

## Unreleased — Third-party evaluation round (hash-verified, 46 files)

An independent file-by-file security evaluation published a SHA-256 for every
file; all of them matched this repository exactly, confirming the review ran
against current code. Its overall verdict — *"strong security engineering
foundation; not yet ready for an unattended production certification gate"* —
is recorded as-is in `TODO.md` rather than softened. Two findings were cases
where a fix from the previous round was real but didn't go far enough.

**Fixed:**

- **SSH host-key verification in the test harness is now a gate, not a
  warning.** The previous round added a guest-agent cross-check but proceeded
  regardless of its result. A verified key now gets `StrictHostKeyChecking=yes`
  against a `known_hosts` holding only that key — which additionally closes a
  TOCTOU window `accept-new` never covered — and an unverified or mismatched
  key skips the SSH section instead, with `--allow-unverified-sshid` as an
  explicit lab opt-out.
- **Host-side execution context hardened before any privileged work**
  (`lib/00-preflight.sh`): fixed `PATH` (blocks lookalike-binary substitution
  for `qm`/`qemu-nbd`/`curl`/etc.), `umask 027`, `LC_ALL=C`, and a refusal to
  source or copy from a group/world-writable checkout.
- **Production profile now requires an SSH key**, re-prompting until one is
  given, instead of silently permitting password auth on the admin account —
  mirroring the existing digest-pinning force-enable directly above it.
- **`AllowAgentForwarding no` and `AllowUsers <admin>`** added to the generated
  sshd config. (The evaluation also listed TCP/X11/tunnel forwarding, but those
  were already disabled — only these two were genuinely missing.)
- **Scheduled-job overlap protection**: `wp-cron-run.sh` and `wp-db-backup.sh`
  each take a `mkdir`-based lock — matching `update.sh`'s existing convention
  rather than adding a second locking style — with stale-lock detection via
  recorded PID plus `kill -0`, and non-zero exits logged via `logger` rather
  than passing silently.
- **Kernel hardening sysctls are now verified, not assumed.** Applying
  `99-hardening.conf` discarded both sysctl's output and its exit status, then
  printed "Sysctls applied" unconditionally — so a key this kernel rejects
  reported success anyway. Every key is now parsed from the file (not a
  hardcoded list that could drift) and read back to confirm the value actually
  took effect; production fails closed on a mismatch, standard warns and lists
  exactly which keys didn't apply.
- **Assurance language tightened** in `README.md` and `test/README.md`, per the
  finding that phrases like "verified backups" can read more strongly than
  what's implemented. Backups are now described as integrity-checked on
  creation, explicitly *not* restore-proven; `ssh-keyscan` is named as
  unauthenticated discovery rather than verification.

**Still open — signed release manifest (High, raised against four files).**
Nothing cryptographically proves that `lib/` and `payload/` are the published
bytes before they run as root. The permission check added here narrows the
window but is a weaker claim and isn't presented as equivalent. This is
deferred rather than fixed because a signing key generated in a build sandbox
and committed beside the code it signs would verify the repository against
itself — the same trust circularity already documented in README's "Verifying
what you run." `TODO.md` records the concrete implementation plan for when a
real out-of-band signing key exists.

**Deliberately not changed:** renaming `standard` → `lab` and defaulting to
`production`. Defensible, but it silently breaks existing automation and
documentation; appropriate for a major version boundary with a migration note,
not a patch round.

---

## Unreleased — Forensic audit fixes + curl-based single-command install

An independent security evaluation was run against the just-restructured
repository. Every claim in it was checked directly against the code before
acting on it — four of its Critical/High findings turned out to be
re-discoveries of items this project already had tracked in `TODO.md` as
deliberately deferred (candidate DB isolation, off-VM backup gate, Trivy
findings override, Trivy installer checksum); those are noted as
corroborated, not re-explained here. What follows is what was actually new
and has been fixed, plus one bug found independently of either audit. Full
detail, including what's still open and why, is in `TODO.md`'s
"Independent re-audit" section.

**Fixed:**

- **Root SSH login no longer re-enables itself.** It used to fall back to
  enabling root over SSH if creating the dedicated admin account failed.
  Console access (`qm terminal <vmid>`) already covers that recovery case
  — the root password is set unconditionally specifically for it — so the
  fallback was trading a working recovery path for a worse one it didn't
  need. Root SSH now stays disabled unconditionally, in
  `lib/04-nbd-mount-and-chroot.sh` and `lib/05-ssh-and-network-inject.sh`.
- **The CrowdSec firewall bouncer failing no longer passes silently in
  production mode.** CrowdSec's engine only *detects* and decides bans;
  the bouncer is what *enforces* them via nftables. A bouncer that never
  starts used to just print a warning and continue — meaning a "clean"
  install could have detection with no enforcement behind it, in every
  deployment profile. `DEPLOYMENT_PROFILE=production` now fails closed
  here, matching the pattern already used for Alpine image verification
  and digest pinning elsewhere in this same install.
  (`payload/stages/09-crowdsec-and-backup.sh`)
- **The `uploads-php` debug escape hatch now expires automatically.**
  Temporarily allowing PHP execution in `wp-content/uploads` (via
  `wp-hardening.sh enable uploads-php`) had no time limit — exactly the
  kind of thing that gets left open and forgotten, in exactly the
  directory an attacker who can upload a file would want PHP to run in.
  It now writes a timestamp marker on open, and a new cron entry
  (`wp-hardening.sh check-expiry`, every 15 min) auto re-blocks it after
  one hour if it hasn't been closed manually.
- **CrowdSec's IPv6 setting was internally contradictory** —
  `disable_ipv6: false` alongside `nftables.ipv6.enabled: false`. This
  deployment's firewall has no IPv6 rules at all; the bouncer config now
  says `disable_ipv6: true` to match, instead of implying IPv6 decisions
  were being enforced when they never were.
- **CSP's `unsafe-eval` no longer applies site-wide.** It's genuinely
  needed for the WordPress block editor in `/wp-admin/`, not for most
  themes' public-facing pages. Scoped to a `<LocationMatch>` for
  `/wp-admin/` and `/wp-login.php` (this also correctly covers requests
  arriving through the custom admin slug, which are internally rewritten
  to those real paths before Apache serves them); the site-wide default
  keeps `unsafe-inline` (far more commonly needed) but drops `unsafe-eval`.
- **The integration test harness's SSH host-key trust was pure
  network-path TOFU.** `ssh-keyscan` + `accept-new` can't detect a MITM on
  the *first* connection, only a *later* key change — and the harness's
  own prior comment already named the right fix without building it.
  It now cross-checks the network-observed key fingerprint against one
  fetched via the Proxmox guest agent (a genuinely separate channel from
  the network path SSH uses), falling back to the original TOFU behavior
  with a loud warning if the agent doesn't answer.
- **`README.md` linked to a `LICENSE` file that didn't exist.** Added
  (MIT, matching what was already claimed).
- **A real bug, found independently of either audit:** `install-wordpress.sh`'s
  `DEPLOYMENT_PROFILE=production` digest-pinning fail-closed path called
  `msg_error`, a host-side-only function that was never in scope inside
  the VM's own install process. Checked empirically — `set -e` still
  caught the resulting "command not found" and aborted the install, so
  this was never a silent bypass — but the operator got a bare error
  instead of the detailed, actionable message the code was written to
  show them. Added a real VM-side `err()` helper and fixed the call site.
- Added brief rationale comments for two already-reasonable, already-safe
  tradeoffs the audit flagged without full context: MariaDB's
  `innodb_flush_log_at_trx_commit=2` (durability/throughput tradeoff,
  appropriate for this project's target of a single self-hosted site) and
  the existing PHP/logrotate settings (already documented at point of use).

**New: single-command install, no `git` required.**
`install.sh` can now be fetched and run entirely on its own:

```bash
curl -fsSL -O https://raw.githubusercontent.com/RothITguy-jitsi/alpine-vm-wordpress/refs/heads/main/install.sh
chmod +x install.sh
./install.sh
```

Proxmox doesn't ship `git`, and the goal was to avoid installing it just to
fetch a script. `install.sh` now detects whether it's running from a full
checkout (sibling `lib/`/`payload/` present) or standalone, and if
standalone, fetches the rest of the repository itself as a
GitHub-generated tarball — a plain HTTPS download, not a `git clone` — into
a temp directory that the existing `cleanup()` trap removes when the run
ends, success or failure alike. A full `git clone` still works exactly as
before and skips this step entirely, since it already has everything
`install.sh` needs sitting right next to it. See README's
["Verifying what you run"](README.md#verifying-what-you-run) for the trust
model this implies (the same one every single-file `curl | bash` installer
has) and how to pin a specific commit instead of always fetching `main`.

---

## Unreleased — Repository restructuring (split from the monolithic script)

This release contains **no functional or behavioral changes** to the
installer. It is a pure reorganization of `create-wordpress-vm-v8-1.sh`
(previously a single 8,694-line file) into a GitHub/Gitea-ready repository
of small, purpose-scoped files, done so the project can be published and
maintained as normal source rather than one script. Every change below is
mechanical: content was moved, not rewritten, and was verified line-for-line
against the original before and after the split (see `test/` for the
harness used to confirm the generated VM is unchanged).

**What changed:**

- **Host-side provisioning** (the part that runs on the Proxmox host) is now
  `install.sh` plus `lib/*.sh`, sourced in numbered order — preflight and
  validation, Alpine image handling, dynamic config-block generation, disk
  build, VM creation — instead of one top-to-bottom script.
- **The in-VM installer** (previously built by writing an ~5,880-line quoted
  heredoc to a temp file) is now `payload/install-wordpress.sh`, a thin
  dispatcher that sources 10 numbered stage files from `payload/stages/`.
  Its two-phase, reboot-driven install sequence (kernel switch, then
  containers) is unchanged.
- **Every script that used to be generated on the fly via a heredoc** —
  `update.sh`, `validate-wordpress.sh`, `wp-hardening.sh`,
  `wp-health-check.sh`, `mariadb-health-check.sh`, `wp-geoip-setup.sh`,
  `wp-db-backup.sh`, `wp-cron-run.sh`, the CrowdSec OpenRC service, and
  every static config file (sysctl, PHP, MariaDB, logrotate, the mu-plugin,
  the CrowdSec `acquis.yaml`, the cron schedule) — is now a real, standalone
  file under `payload/`. The host/VM side copies it into place instead of
  regenerating it from a heredoc.
- **Two heredocs that generate OpenRC/config files with a couple of
  install-time values baked in** (the `mariadb-container` service, the
  CrowdSec firewall-bouncer config) were converted to plain template files
  under `payload/templates/` with `__TOKEN__` placeholders, substituted with
  `sed` at the same point in the install where the heredoc used to run. This
  removes the backslash-escaping those two heredocs needed (to stop `$(...)`
  and backticks meant for the *target* file from being evaluated immediately
  by the *writing* shell) in favor of a template that is just... valid shell,
  readable and shellcheck-able on its own. Every other value-bearing heredoc
  (credentials, nftables rules, Apache CIDR blocks, `vars.sh`, the
  `wp-container` service — which bakes in more than two values, some
  multi-line) was left exactly as it was: still the right tool for content
  that has to carry real secrets or multi-line values at generation time.
- **`scan-heredocs.py` has been removed.** It existed to catch exactly one
  bug shape: a heredoc meant to write a literal, executable script body
  (`cat > .../some-script.sh << DELIM`) left with an *unquoted* delimiter, so
  `` ` `` / `$(...)` inside that body got evaluated immediately by the
  writing shell instead of staying literal for the script to interpret later
  (the bugs the tool's own docstring cites: #70 and #71). That failure mode
  requires a heredoc whose body is destined to become an executable script
  file. After this split, no such heredoc exists anywhere in the
  repository — every one of those bodies is now a plain file. The scanner
  has nothing left to check; keeping it would mean shipping a tool that can
  only ever print "no errors" against this codebase. The two remaining
  templated files use `sed` substitution, not heredoc generation, so they
  are outside the scanner's problem space too. (Its general "flag a stray
  backtick in any unquoted heredoc" info-level check was never a hard gate
  for the value-bearing heredocs that remain — see the tool's own docstring
  — so nothing that used to be caught is now unguarded.)
- `README.md` gained a repository-structure and requirements section;
  architecture notes that were living in the script's header comment
  (rootful container design) moved there too, since they describe a
  standing design decision, not a dated change.
- `test-wordpress-vm.sh` and `test-harness-README.md` moved into `test/`.

No prompts, defaults, generated file contents, permissions, package
versions, or ordering of operations changed. If you diff what lands on a
freshly-provisioned VM against a v8-1 install, it should be identical.

---

## v8-1 — ChatGPT-evaluation fixes

CHATGPT-EVALUATION FIXES. Five verified fixes from a static forensic review; each was confirmed against the actual code before changing, and the changed logic was mock-tested. All changes are tagged "v8-1" in comments at their sites.

1. [HIGH] validate-wordpress.sh used BusyBox-incompatible GNU wget options (--max-redirect/--tries/--timeout) — the exact bug already fixed in wp-health-check.sh but missed here, so the validator produced false HTTP/security failures on Alpine. Replaced with the same PHP-from-container probe the health checker uses. (v8 eval finding 16)

2. [HIGH] 'update.sh upgrade' could exit 0 even when a component upgrade failed — each failure was swallowed by '|| echo' and do_upgrade returned the last command's status, so cron/monitoring saw success on a partial failure. It now aggregates per-component results, prints a summary, and returns non-zero if any accepted upgrade failed. (v8 eval finding 10)

3. [HIGH] MariaDB LTS logic assumed every future major.3 (13.3, 14.3, …) is LTS and still labelled 10.6 as LTS after its 2026-07-06 community EOL. Replaced the inference with explicit maintained supported/EOL allowlists; version discovery now shows supported/EOL/rolling state and warns loudly when the pinned line is EOL. (v8 eval findings 7 & 8)

4. [MED] The guided MariaDB upgrade inferred the next step from sorted numbers. It now offers only a DOCUMENTED single-step LTS transition (10.6→10.11→11.4→11.8→12.3) and refuses to infer a path from an unrecognized/rolling source. (v8 eval finding 9)

5. [MED] DB backups gzipped straight to the final filename, so a crash mid-gzip could leave a truncated wp-db-*.sql.gz that looks complete. The scheduled backup now stages to a hidden temp file and publishes with an atomic rename; both dumps gained --quick --hex-blob. (v8 eval finding 19)


**COMPANION TOOL**: scan-heredocs.py (ships alongside) implements the heredoc command-substitution scanner the notes referred to but hadn't shipped as identifiable code — run it before provisioning. (v8 eval finding 22)

DELIBERATELY DEFERRED (documented, not silently dropped): production HIGH/CRITICAL Trivy findings remain overridable via prompt rather than a root-owned digest-scoped approval file (finding 14 — adds an interactive flow that can't be tested without real hardware); candidate WordPress still uses the live production DB (finding 17 — the integration harness this was gated on now exists, but the read-only-DB-account step still needs real-HW validation); no off-VM backup gate before a major DB upgrade (finding 18 — environment-specific); egress stays open (finding 20 — enforce at the network edge); Trivy installer lacks a pinned checksum (finding 15 — needs a maintained SHA); CrowdSec enrol key still appears briefly in argv (finding 21 — depends on cscli's stdin support). _ver_cmp treating a non-numeric field as 0 (finding 4) is left as-is: it fails SAFE (malformed sorts lowest) and upstream grep filtering means malformed tags never reach it.

## v8 — Version discovery + production fail-closed toggles

VERSION DISCOVERY + PRODUCTION FAIL-CLOSED TOGGLES. This release adds the future enhancements tracked in the TODO. The headline feature answers a question the tool couldn't previously answer: not "has the tag I'm pinned to been rebuilt?" (that's digest-check) but "has a newer VERSION been published?" — e.g. you're pinned to WordPress 6.9.4 and 6.9.5 ships with a security fix. You need to SEE that and CHOOSE to move the pins across all components. That's what version discovery does.

- **A.** VERSION DISCOVERY (update.sh versions) [new, fully tested] A read-only report that queries the registry (Skopeo list-tags + jq) and shows, per component, the pinned version vs the newest published release, with the exact command to move to it. It is deliberately separate from digest-check: digest-check tracks same-version rebuilds; this tracks new versions. Filtering is release-aware — WordPress excludes beta/RC/cli and non-matching PHP/server variants; CrowdSec takes stable vX.Y.Z only. Version comparison is a pure-POSIX numeric dotted compare (_ver_cmp), so 6.9.10 correctly ranks above 6.9.9 and 6.10 above 6.9 — no reliance on `sort -V`, which BusyBox sort may lack.

- **B.** MARIADB IS LTS-AWARE [new] CRITICAL nuance the research surfaced: for MariaDB, a higher version number does NOT mean more support. Rolling releases (11.5/11.6/11.7, 12.0/12.1/12.2, …) reach EOL SOONER than the LTS they follow — MariaDB 12.2 hit EOL while 10.11 LTS is supported into 2028. A production database must track LTS lines only. So version discovery for MariaDB reports and offers ONLY LTS lines (10.6, 10.11, 11.4, 11.8, and the .3 release of each major from 12 on — 12.3, 13.3, …), recommends the NEXT LTS as the safe one-step move, and never offers a rolling release.

- **C.** GUIDED CROSS-COMPONENT UPGRADE (update.sh upgrade) [new, tested] Walks all three components and, for each that has a newer release, offers to move the pin — then runs the ORDINARY update path for that component (do_wp_update / do_db_update / do_cs_update). So a version bump inherits every existing safety property unchanged: the candidate is proven on a loopback-only throwaway container first, the new digest is pinned, a failure rolls back to the current version, and the GeoIP mod_maxminddb layer is rebuilt on the new base if GeoIP was active. MariaDB is offered the next LTS only. Each component is confirmed separately.

- **D.** PRODUCTION FAIL-CLOSED: FIREWALL DEPENDENCY [new, tested] Addresses the audit's fail-closed suggestion without giving up the reason the soft dependency existed. Under the standard profile the container services keep "use nftables" (soft — a firewall hiccup can't strand the DB; availability first). Under DEPLOYMENT_PROFILE=production they switch to "need nftables" (hard — if the firewall fails to start, MariaDB does not start, and because wp-container needs mariadb-container and crowdsec needs wp-container, the whole publicly-exposed stack stays down rather than run unprotected). Gated on the profile the installer already sourced.

- **E.** PRODUCTION FAIL-CLOSED: TRIVY REQUIRED [new, tested] The two "skippable" gaps in the CVE scan are closed under production. If Trivy isn't available, or a scan doesn't COMPLETE (DB download failure, registry timeout, corrupt cache — an unknown security state, not a clean result), the standard profile still prompts/skips so a lab install isn't blocked, but production REFUSES the update outright. A genuine findings result (HIGH/CRITICAL) keeps the operator prompt in both profiles, since that's an informed judgement call (the new version may fix a different critical CVE). This gates version upgrades too — upgrading in production requires a completed scan of the target image.

- **F.** CANDIDATE DATABASE ISOLATION IN PRODUCTION [DEFERRED — with reasoning] The remaining TODO item — clone/isolate the DB so a write-on-init plugin in a new WordPress image can't touch production during candidate validation — is NOT shipped here, deliberately. It is the one enhancement that cannot be validated without exercising live container + MariaDB + network orchestration on real hardware, and the entire v7-16 round was a lesson in what happens when orchestration ships unvalidated (four of that round's seven bugs passed every syntax check and only failed on real hardware). Shipping ~100 lines of untested clone logic with production blast radius (orphaned containers, disk exhaustion, or an isolation gap that lets the candidate reach live data) would repeat exactly that mistake. The TODO documents two concrete designs (a temporary read-only DB user as the simpler first step; a full dump-and-restore clone as the stronger one) to implement once the integration-test harness — the standing top recommendation — exists to prove it end-to-end. The current candidate mitigations from v7-13 remain in place: production docroot mounted read-only, throwaway tmpfs logs, WP_ENVIRONMENT_TYPE=staging.

## v7-16 — Post-install field-bug sweep

POST-INSTALL FIELD-BUG SWEEP. The v7-15 DNS fix worked (the field install reached the containers, updates run cleanly, 3/3 digests verify), but running v7-15 surfaced a fresh batch of bugs — including one I introduced in v7-15 that broke the install-complete state, and one I introduced in v7-14. Plus the actionable items from an independent ChatGPT audit of v7-15.

70. [CRITICAL, self-inflicted in v7-15] BACKTICKS IN COMMENTS INSIDE UNQUOTED HEREDOCS were executed as command substitution. My v7-15 DNS comment in the NFT_CONF heredoc (opened with `<< NFTEOF`, which MUST be unquoted so ${SSH_RULE}/${WEB_RULE} expand) contained `policy drop`, `netavark`, `drop` in backticks, and the mariadb-container OpenRC service heredoc (`<< ORCSVC_DB`, also unquoted) had `flush ruleset`, `netavark`, `use`, `need` in backticks. The shell ran each backticked phrase as a command both when the outer script wrote the installer AND when the installer wrote /etc/nftables.nft and /etc/init.d/mariadb-container, spraying "policy: command not found", "netavark: command not found", "flush: command not found", etc. through the install (visible in the field log at generated lines 1806 and 2090). The rules themselves still landed, but the noise was alarming and the command-substitution could in principle have injected output. FIX: removed every backtick from comments inside unquoted heredocs (plain words / double quotes instead), and added a scanner to the validation pass that greps every unquoted heredoc body for backticks so this class can't recur.

71. [CRITICAL, self-inflicted in v7-14] WORDPRESS HTTP HEALTH CHECK ALWAYS FAILED with "Unexpected HTTP response: none", blocking the install-complete state through all 24 retries even though PHP, DNS, and the DB query all passed. My v7-14 hardening used GNU wget long options — --max-redirect, --tries, --timeout — but Alpine's wget is BusyBox wget, which supports none of them; it rejected the unrecognized option and printed nothing parseable, so awk extracted an empty string every time. (The separate post-install validator check PASSED because it uses PHP from inside the container, which is why "Port 80 listening" and "WordPress HTTP response" were green while the health check was red.) FIX: do the request from inside the container with PHP (always present in the WP image), using follow_location=0 to pin to the server's own first response — exactly what --max-redirect=0 was reaching for, but in a way that works here — and ignore_errors=true so 3xx/4xx are captured, not thrown. This is the same method the post-install validator already uses successfully.

72. [MEDIUM] `update.sh status` printed "column: not found". The status table was piped through `column -t`, but `column` (util-linux) isn't on stock Alpine, and the `|| true` didn't suppress the shell's "not found". FIX: use podman's own `table` format directive (native column alignment, no external tool), re-indented with sed.

73. [MEDIUM] GeoIP GeoLite2 download failed with "HTTP 302". MaxMind's download endpoint 302-redirects to a pre-signed CDN URL, and the initial-download curl lacked -L (the weekly refresh cron already had -fsSL). Without -L curl wrote the redirect body instead of the database and the 200 check failed on 302. FIX: added -L so curl follows to the CDN (credentials are correctly not resent across the redirect since the CDN URL is pre-signed).

74. [MEDIUM] The helper scripts (validate-wordpress.sh, update.sh, wp-hardening.sh) hard-failed for the unprivileged admin. Run over SSH as wpadmin — the only session where copy/paste works, since the root console via `qm terminal` can't paste — validate-wordpress.sh died with "can't open /etc/wp-install/vars.sh: Permission denied", and the others printed "Run as root". FIX: all three now auto-elevate via doas (re-exec `doas "$0" "$@"`), so they "just work" over SSH: doas prompts for the admin password once (permit persist :wheel), then everything runs as root with output in the copyable SSH session. --help/--list skip elevation. Also switched the vars.sh source guard from -f to -r so a non-readable file degrades cleanly.

75. [MEDIUM] The validator reported two FALSE failures that traced back to #74 AND to values simply not being where it looked. (a) "No wp-admin IP restriction configured" even when one was set — it gated on ${ADMIN_CIDR}, which was never written to vars.sh, so it was always empty. FIX: check the Apache config's `Require ip` block directly (the actual enforcement) as the source of truth, and also write ADMIN_CIDR/ALLOWED_ADMIN_IP/PROXY_IP/SSH_CIDR/WEB_CIDR to vars.sh for display. (b) "Digest pinning: 0/3 pinned" while `update.sh` correctly showed 3/3 — the digests live in pinned.env, not vars.sh, and the validator never sourced pinned.env. FIX: source it too (readable now that #74 runs the validator as root). Also downgraded the fresh-install backup checks ("directory does not exist" / "no backups yet") from FAIL to WARN, since a VM minutes old hasn't reached its first scheduled 02:00 backup — a genuinely broken backup system still fails via the >48h staleness check once a backup exists.

76. [DOC] Clarified the version-bump model in `update.sh` status output. A user expected `update.sh all` to offer a new WordPress major (7.0.2) and was confused when it didn't. That's deliberate: `all` and `digest-check` track newer DIGESTS under the tag you're already on (e.g. a same-version security rebuild), and never jump major versions on their own, so an unattended update can't swap in a new major. To move versions you name it: `update.sh wp <version>`. The status output now spells this out. From the v7-15 audit, also applied: DHCP input rules scoped to the gateway destination (matching the DNS rules' precision) rather than any host-local address. NOT changed, same reasoning as prior rounds: Trivy skippable and candidate-DB-in-standard-profile remain the documented tradeoffs (the audit's own fix is "make it configurable" — a feature, not a defect); `use nftables` (vs `need`) is kept so a firewall hiccup doesn't strand the DB, with fail-closed left as a future production-profile toggle.

## v7-15 — Install-failure fix + audit response

INSTALL-FAILURE FIX + AUDIT RESPONSE. This version fixes the reason a v7-14 install failed in the field (WordPress could not reach MariaDB) plus the actionable findings from an independent ChatGPT audit of v7-14. The install-failure fix is the important one — it would recur on every install until patched.

64. [CRITICAL] WORDPRESS COULD NOT RESOLVE THE 'mariadb' HOSTNAME — the install failed here, retrying DNS 24 times and giving up. MariaDB itself was fully healthy (its own in-container healthcheck passed every gate), but WordPress on the wp-db network kept reporting "mariadb hostname does not resolve (Aardvark DNS / wp-db network issue)". Root cause: aardvark-dns (Podman's DNS) runs ON THE HOST, bound to each network's GATEWAY IP (10.89.20.1, 10.89.10.1) on port 53. A container's DNS query goes to that gateway — a host-local address — so the packet traverses the nftables INPUT hook, not the forward hook. The input chain had `policy drop` and no rule permitting the container subnets to reach the gateway on 53, so every lookup was silently dropped. (MariaDB worked because talking to itself over localhost needs no DNS.) Netavark adds its own accept in a separate table, but an nftables `drop` verdict in ANY base chain on a hook is final, so the filter chain's drop policy overrode it. FIX: explicit input-chain accepts for udp+tcp port 53 from both container subnets to their gateways, plus DHCP (67). Also fixed a related boot hazard: /etc/nftables.nft does `flush ruleset`, which wipes netavark's table (container NAT + DNS); the mariadb/wp/crowdsec OpenRC services now order `after nftables` + `use nftables` so the firewall loads first and netavark lays its table on top without being flushed later.

65. [MEDIUM] logrotate config failed to validate on the VM (v7-14 bug of my own): `copytruncate` and `create` were in the same stanza, and per the logrotate man page `create` has no effect with copytruncate — the combination is rejected/ignored inconsistently across versions. Removed the pointless `create`. Validation now checks OUR file specifically (a tiny wrapper `include`) instead of the whole /etc/logrotate.conf tree (which pulls in distro fragments we don't control), and surfaces the actual error text instead of a generic "did not validate".

66. [MEDIUM, audit #4] logrotate ran once daily, which made `maxsize 50M` cosmetic — a traffic spike could grow a log to gigabytes before the cap was ever evaluated. Now runs HOURLY (the `daily` directive still limits low-volume rotation to once a day); the size cap is now real.

67. [MEDIUM, audit #14] scheduled + in-flight backups omitted stored routines, events, and triggers — a restore would rebuild tables but silently drop the logic operating on them. Added --routines --events --triggers --single-transaction to both mariadb-dump calls. The daily backup filename now includes the time (not just the date) so a manual backup on the same day doesn't overwrite the scheduled one.

68. [MEDIUM, audit #2] the Skopeo JSON fallback parser relied on the manifest "Digest" appearing before the LayersData array in field order — not a stable contract. It now uses jq (`.Digest // empty`, extracted by key) with the ordering-based grep kept only as a last resort if jq is absent. jq is installed alongside aardvark-dns.

69. [HIGH, audit #13] SSH_CIDR / WEB_CIDR / ADMIN_CIDR / ALLOWED_ADMIN_IP / PROXY_IP were inserted verbatim into nftables and Apache config. A malformed value could break the firewall load (leaving the host unprotected) or Apache startup (leaving the site down), or slip a stray token into a security rule. All five are now validated at prompt time (CIDR fields accept IPv4 or IPv4/prefix; single-IP fields reject CIDR and lists), re-prompting on bad input. Defence in depth: the generated ruleset is `nft -c` syntax-checked before it's applied, and if the check fails the ruleset is NOT loaded (rather than half-loading and leaving the firewall broken). Also added to validate-wordpress.sh: an explicit container-DNS resolution check (the #64 failure, with the exact firewall rule to inspect as its remedy), a check that the input chain carries the port-53 accepts, and consistency with the logrotate validation fix. NOT changed, with reasoning (audit findings that are deliberate tradeoffs, not defects): Trivy remains skippable and the candidate still uses the production DB in `standard` profile — both are the same documented cost/benefit calls from v7-13; the audit's own remediation for each is "make it configurable / use for production profile", a feature request rather than a bug. The residual candidate-DB risk is already documented inline in do_wp_update().

## v7-5d — Baseline sweep (older v2-v7-1 notes retired)

Older per-version notes (v2 through v7-1) have been removed from this header — those bugs are long fixed and stable, and kept growing into a changelog nobody was reading; this starts fresh. Every fix below was diagnosed from a real install log, not speculation.

**CUSTOM WP-ADMIN SLUG** — was completely non-functional, no error anywhere:

1. [CRITICAL] The slug's RewriteRules lived bare in wp-security.conf, which loads in Apache's main-server context — but the <VirtualHost> that actually serves every request never inherits main-server rewrite rules without an explicit `RewriteOptions Inherit` (never set). Dead config: no error, nothing in any log, slug just silently never fired.

2. mod_rewrite has a SECOND, independent non-inheritance boundary between a <Directory> block and a .htaccess file at the same path. Fixed by placing the same rules directly in .htaccess — the same per-directory ruleset that already makes permalinks and the 8G firewall work — ahead of the WordPress-managed BEGIN/END block, with the <Directory> copy kept as free defense-in-depth.

3. The author=N enumeration block had the identical bug; fixed the same way.


**GEOIP COUNTRY FILTERING** — was silently never applying, even with valid MaxMind credentials:

4. [CRITICAL] The mod_maxminddb build container ran on Podman's default bridge subnet, which the wp-net-only nftables forward rule silently dropped — no internet access during build, apt-get/curl failed, `podman build` failed, and every downstream step (geoip.conf, the compiled module, the mmdb database) never ran, with nothing surfaced as an error. Fixed with --network host for that one build step.

5. [CRITICAL] A bare `make` (no `make install`) never installs the compiled module into /usr/lib/apache2/modules — confirmed directly from a real build log where make succeeded but the module stayed in the build tree at .libs/mod_maxminddb.so. Fixed by searching recursively under the build directory instead of a hardcoded (and wrong) install path, with a hard failure if it's still not found instead of a confusing error two steps later.

6. GeoIP setup is now its own standalone, idempotent script — /usr/local/bin/wp-geoip-setup.sh — so a bad credential or a transient network issue can be fixed and retried on a live VM with one command: no reboot, no re-running the full installer.

7. `update.sh wp` used to silently destroy GeoIP on every WordPress update (pulled the bare upstream image with no knowledge of the custom GeoIP image or its mounts). Now re-invokes wp-geoip-setup.sh automatically after a successful base-image update.


**SHA256 DIGEST PINNING** — new:

8. WordPress/MariaDB/CrowdSec are pinned to the exact digest resolved at install time, not just the tag — resolved dynamically via `podman pull` + `podman inspect`, never hardcoded (a hardcoded digest goes stale the moment a registry rebuilds an image under the same tag). Toggle at the install prompt, or via USE_DIGEST_PINNING in /etc/wp-install/vars.sh afterward.

9. Podman's support for combined tag+digest references varies across versions (older releases hard-reject it; some newer ones accept it but drop the local tag) — tested directly against this host's Podman rather than assumed, with a safe digest-only fallback either way.

10. Pull and digest-resolution each retry up to 3 attempts before falling back to an unpinned reference. Every outcome — success or fallback — is logged with the real podman error text to /var/log/wp-digest-pinning.log, and a pin-count summary ("Digest pinning: 3/3 pinned") is shown at install and in `update.sh check`.

11. `update.sh digest-check` finds and offers to move to a newer digest published under the SAME tag (e.g. a same-version security rebuild), which a tag-only version comparison would never catch.

12. [CRITICAL, since fixed] An earlier iteration of this feature corrupted every pinned image reference: ok()/warn() print to stdout, and `$(...)` command substitution captures a function's ENTIRE stdout, not just its final `echo` — so the human-readable status line was landing inside the variable itself. Fixed by routing every in-function diagnostic to stderr.


ALPINE IMAGE INTEGRITY:

13. The downloaded Alpine cloud image is now verified against a freshly fetched .sha512 (Alpine publishes SHA-512 for cloud/ qcow2 images, not SHA-256 — confirmed directly against the CDN), fetched fresh every run rather than a hash hardcoded against a version selector that floats across point releases.


RELIABILITY FIXES:

14. `update.sh wp`/`all` always failed: "-p ${WP_PORT}:80" was one single quoted shell argument instead of two, so podman's flag parser tried to read " 80" (stray leading space included) as the port number.

15. CrowdSec's firewall bouncer routinely came up crashed on first start (a real race against LAPI still initializing) — now retries up to 5 times, both in the one-time installer AND baked into crowdsec-container's own OpenRC service, so every future reboot is covered too (an earlier fix only helped the very first boot).

16. Uploads were frequently not writable right after install, and stayed that way across a reboot. Two causes: (a) a single blind chown raced the entrypoint's own file creation, and (b) wp-content/uploads may not exist at all until the first real media operation, which makes a write-test fail exactly like a permissions problem that no amount of chown can fix. Fixed with a wait-for-entrypoint retry loop plus an unconditional mkdir -p before every writability check (install-time, inline validation, and validate-wordpress.sh).

17. WP_DEBUG validation always showed "?": WORDPRESS_CONFIG_EXTRA never actually defined WP_DEBUG, and PHP 8.3 throws a fatal error referencing an undefined constant (older PHP just warned) — this also silently broke wp-hardening.sh's enable/disable debug toggle, whose sed pattern had nothing to match. WP_DEBUG is now explicitly defined, and both checks are defensive either way.

18. CrowdSec bumped v1.7.6 → v1.7.8, patching a disclosed WAF-bypass CVE in the AppSec datasource that directly affects the crowdsecurity/appsec-wordpress collection this script enables.


SECURITY HEADER CLEANUP:

19. Removed the X-XSS-Protection header (wp-security.conf generator and the no-CIDR fallback config) — the browser-side reflected-XSS filter it configured is gone from every current browser (Chrome/Edge dropped their XSS Auditor in 2019; Firefox/Safari never implemented it), so the header did nothing on any current browser, and on older browsers that DID honor it, the filter itself was a known attack surface. CSP — already set immediately below it in both places — is the control that actually does this job.


**NETWORK SEGMENTATION** — v7-6:

20. [CRITICAL] MariaDB and WordPress previously shared one flat network (wp-net, 10.89.1.0/24) with no --internal flag. "No host port" kept MariaDB safe from inbound scans, but the network itself still had a route to the internet — MariaDB could reach out, and a compromised WordPress container had direct L2 access to the database's entire subnet. Replaced with a real two-network split: wp-front (10.89.10.0/24) — WordPress only. Has egress (needed for plugin/theme installs, WP-Cron remote requests, update checks). This is also where the published host port (-p 80:80/8080:80) and any reverse-proxy (NPM) traffic lands. wp-db (10.89.20.0/24, --internal) — WordPress + MariaDB only. Podman/netavark never configures a route out of an --internal network, so MariaDB (and this leg of WordPress) has NO path to the internet at all, regardless of nftables state. WordPress joins both (wp-front primary, wp-db via `podman network connect` after the container starts); MariaDB joins only wp-db. nftables' forward chain now allow-lists both subnets instead of one.

21. [BUG FIX] update.sh's do_wp_update/do_db_update rename the running container to *-old (not stop it) and keep it alive until the new one passes its health check, so a fixed --ip on the new container collides with the -old one still holding that same address on the same network — the new `podman run`/`network connect` fails outright and the update always rolls back. do_db_update already omitted --ip for MariaDB for this exact reason; do_wp_update did NOT (it kept a fixed IP against the old single wp-net address, 1.3, which had the identical latent bug pre-dating this network split). Both update paths now leave IP assignment to netavark on both networks; only the create-time paths (install, GeoIP rebuild, OpenRC recreate-if-missing) use fixed IPs, since none of those have an -old container coexisting to conflict with.

## v7-6d — Rootless removed

ROOTLESS REMOVED:

22. ROOTLESS PODMAN REMOVED. This script now provisions rootful Podman ONLY — the rootless deployment path (wpuser-owned containers, the port-8080 + nftables-redirect story, pasta source-IP forwarding, the generated run-mariadb.sh/run-wordpress.sh/run-crowdsec.sh launcher scripts, and every ROOTLESS_MODE branch in the installer, update.sh, wp-hardening.sh, validate-wordpress.sh, wp-geoip-setup.sh, and the three OpenRC service scripts) has been deleted rather than kept as a second, less-tested path running alongside the wp-front/wp-db network split introduced in v7-6. Rootful was already this script's battle-tested recommended default; removing the alternative removes an entire class of dispatch-related bugs (see 23 below) instead of continuing to carry them through an increasingly complex two-network topology.

23. [SECURITY] PRUN dispatch wrapper fixed. The old PRUN() had a rootless branch that re-flattened every argument through `su -s /bin/sh wpuser -c "podman $*"` — "$*" joins all arguments into a single string on IFS, discarding the argument boundaries "$@" would have preserved, and that string is then RE-PARSED by the inner `sh -c`. Any argument containing shell metacharacters (spaces, quotes, `;`, `$()`) would be reinterpreted rather than passed through intact — and this script's own WORDPRESS_CONFIG_EXTRA value ('define("WP_DEBUG",false);define(...);...') is exactly that kind of argument. With rootless gone, PRUN is now a trivial `podman "$@"` in every script that defines it — "$@" always preserves argument boundaries, so this failure mode is gone entirely, not just avoided in the common case.

24. Added validate_image_tag()/validate_digest_ref() to update.sh. The VER argument to `update.sh wp|db|crowdsec [VER]` previously flowed straight into an image reference with no validation of its own — relying entirely on podman's own parser to reject anything malformed. Both functions now run before that argument is used for anything, giving a clear error message instead of a delayed, cryptic podman failure.

## v7-6f — Skopeo + pinned state

SKOPEO + PINNED STATE:

25. SKOPEO-BASED DIGEST RESOLUTION. Resolving "what digest does this tag point to right now" used to mean pulling the FULL image (150-200+ MB each for WordPress/MariaDB) just to ask Podman what it downloaded — both at install time and on every `update.sh check`. Skopeo's `inspect docker://ref` asks the registry's manifest endpoint directly (a few KB, no layer data), so both the installer's digest-pinning step and update.sh now know the digest before anything is pulled. A `podman pull` still happens, but only once, for the exact `repo@sha256:digest` reference that's actually going to be pinned or run — never as a separate discovery step. update.sh's read-only `check`/`status` path (the default when it's run with no argument) is now a genuinely read-only Skopeo manifest query — no pulls at all. Skopeo missing or a lookup failing is never fatal: every call site falls back to the pre-v7-6f pull-then-inspect method on its own.

26. PINNED STATE EXTERNALIZED to /etc/wp-install/pinned.env. Previously "what tag/digest is currently pinned" had to be re-derived by sed-parsing it back out of the running container's own `{{.Config.Image}}` string, and update.sh kept itself current by rewriting its own PINNED_WP_VER/PINNED_DB_VER/PINNED_CS_VER constants on disk (`sed -i` against /usr/local/bin/update.sh itself) after every successful update. Both patterns are gone: pinned.env is now the single source of truth, written by the installer at install time and kept current by update.sh's `_save_pinned()` after every successful wp/db/crowdsec update — update.sh no longer self-modifies at all. If pinned.env doesn't exist yet (a VM upgraded from a pre-v7-6f update.sh), it's bootstrapped on first run from whatever's currently running.

27. DIGEST-ONLY REFERENCES, ALWAYS. Item 9's runtime test for whether the local Podman accepts a combined `repo:tag@sha256:digest` reference is gone — every pinned reference is now the universally-supported digest-only form (`repo@sha256:digest`), with the tag tracked separately in pinned.env instead of inside the reference itself. wp-geoip-setup.sh's tag-derivation logic, which used to special-case "tag+digest present" vs. "digest-only" based on that now-removed test, was updated to read the tag from pinned.env directly instead — unchanged, the old heuristic would have silently degraded to its short-digest-fragment fallback on every single run (digest-only was no longer the exception, it's now the rule), producing GeoIP image tags like `wordpress-geoip:a1b2c3d4e5f6` instead of a readable version.

28. OpenRC recreate-fallback paths (wp-container, mariadb-container) now also consult pinned.env before falling back to their install-time-baked WP_IMAGE/DB_IMAGE. Necessary consequence of 26: since update.sh no longer rewrites those baked-in values on disk, leaving this unaddressed would mean the recreate-if-missing path (the branch that only fires if a container is ever removed outside of update.sh) could silently drift back to whatever was pinned at install time. WordPress skips this override when a local GeoIP image is already in play, since pinned.env's WP_DIGEST tracks the upstream image, not the locally-built GeoIP layer.

## v7-6k — Dedicated admin account

DEDICATED ADMIN ACCOUNT:

29. [SECURITY] Root SSH login is now disabled unconditionally (PermitRootLogin no) regardless of whether an SSH key was supplied — closing remaining_tasks.txt item 5 ("SSH still allows root + password login when no key is given... no dedicated non-root admin account is created either way"). A dedicated admin account (name prompted, default wpadmin) is created in the wheel group, with doas configured (`permit persist :wheel` in /etc/doas.d/doas.conf, per Alpine's own documented pattern — doas prompts for the ACCOUNT'S OWN password, not root's, so it authenticates independently of however that account itself logs in). If an SSH key was supplied, it's placed on the admin account (not root) and password auth is disabled server-wide; if not, the admin account gets an operator-chosen password (prompted/ confirmed the same way the VM's root console password already is) and THAT is what SSH accepts — never a root password over SSH, key or no key. Root keeps its console password unconditionally (`qm terminal`/noVNC access is unrelated to and unaffected by any of this).

30. Account creation needs adduser/addgroup writing into the target filesystem's own passwd/group/shadow, and doas needs apk + network — both require a live chroot, exactly like the QEMU Guest Agent pre-install already did. Rather than mount and unmount /proc and /dev twice for two separate chroot calls, both now share one: the combined chroot runs immediately after the root password is set, and /proc and /dev stay bind-mounted through the rest of injection (nothing written in between cares whether they're mounted), torn down once at the very end instead of twice.

31. Safety fallback: adduser inside a chroot is a simple, local, network-independent operation and should essentially never fail — but if it somehow does, the script does NOT silently leave the VM unreachable over SSH. It verifies the account actually exists (grep against the target's own /etc/passwd, not the chroot's exit code, since a later doas/network failure in the same chroot must not be misread as "account missing") and, only on genuine failure, falls back to the pre-v7-6k behavior (root SSH, key or password per what was supplied) with a loud warning in the install log and in both summary banners — a degraded fallback, not a silent one.

32. SSH_KEYS and the admin password are deliberately never interpolated into the chroot's `sh -c` string at all (unlike the sanitized, regex-constrained ADMIN_USER, which is safe to interpolate) — operator-pasted key content or a chosen password could contain anything. Both are written host-side via plain redirection or a shadow sed, after the chroot exits, the exact same mechanism root's own password and key already used before this change — never passed through a shell for re-interpretation.

33. doas installation inside the pre-boot chroot depends on the PROXMOX HOST reaching Alpine's CDN at provisioning time — normally fine (the QEMU Guest Agent pre-install already relies on the same path), but as a redundant safety net Stage 1 of the installer also attempts `apk add doas` (idempotent, no-op if already present) once the VM has its own guaranteed-working network, closing the one plausible network-dependent gap in an otherwise network-independent setup.

34. Auto-generated vs. operator-chosen admin passwords are handled the same way root's own password already is: an operator-typed password (no-key path, actually used for SSH) is never written to disk in plaintext — they typed it, they know it. An auto-generated one (key-provided path, used only by doas — nobody types or needs to remember it) IS written, to /root/.wp-admin-credentials (chmod 600), the same treatment already given to the openssl-rand DB passwords in /root/.wp-credentials, and for the identical reason: without writing it down it would be permanently unusable.

## v7-6k — Two parallel production-readiness passes merged

TWO PARALLEL PRODUCTION-SAFETY REVIEWS MERGED INTO ONE:

35. [PRODUCTION SAFETY] Strengthened MariaDB health checks. wp-health-check.sh (v7-6g) closed the shallow-check gap for WordPress, but every MariaDB readiness gate — the install-time wait loop (before either container exists yet) and update.sh's do_db_update() rollback decision — was still a bare `mariadbd-admin ping`, which proves only that the server accepts TCP and that root authenticates. It proves nothing about InnoDB actually being usable or about whether WordPress's OWN database/user (MARIADB_DATABASE/ MARIADB_USER, not root) can run a query — the same shallow-success/ broken-application blind spot the old WordPress `wget -qO-` check had. New /usr/local/bin/mariadb-health-check.sh adds a root query, the exact wordpress-credential query, and an InnoDB-initialized check, and is wired into the install-time wait loop, do_db_update(), and both validate-wordpress.sh and the post-install validation suite — mirroring wp-health-check.sh's role for WordPress. Falls back to the old ping-only check automatically if the script is somehow missing (e.g. a VM recreated from an older installer).

36. [PRODUCTION SAFETY] Container-swap error handling. Every "swap in a replacement container" path in update.sh (do_wp_update/do_db_update/ do_cs_update) previously suppressed the result of `podman rename` with `2>/dev/null || true` on the forward swap, and discarded the result of both `podman rename` and `podman start` the same way on every rollback swap. Concretely, in do_wp_update(): if `podman rename wordpress wordpress-old` silently failed, "wordpress" kept its name, so the following `podman run -d --name wordpress` failed too (a name collision) — a failure that WAS checked, so control fell into the "container start failed — rolled back" branch, whose first line was `podman rm -f wordpress`: deleting the still-good, still-running ORIGINAL container in the mistaken belief it was cleaning up a failed new attempt. One suppressed error could cascade into deleting a healthy production container. New require_clean_container_state() preflights every rename's own preconditions (missing source container; a stale *-old container left over from a previous crashed/interrupted update) before attempting it, across WordPress, MariaDB, and CrowdSec. Every rename+start pair — forward swap and rollback swap alike — is now checked directly instead of discarding its result, with a loud "ROLLBACK FAILED" message plus manual-recovery commands printed if a rollback itself doesn't work, since that's the one moment silence is most dangerous: the site, database, or CrowdSec is down right now and nobody has been told. A leftover *-old container after a SUCCESSFUL update is also now flagged (it would otherwise silently block the next update's preflight check).

37. [PRODUCTION SAFETY] update.sh update lock. Nothing previously stopped two update.sh invocations from running at once — an admin running `update.sh wp` while a cron-triggered `update.sh digest-check` is already mid-run, say. That could race two processes renaming the same container to *-old, or writing /etc/wp-install/pinned.env at the same time, or overlapping MariaDB dumps against the same data directory. A plain mkdir-based lock at /run/lock/wordpress-update.lock closes this — mkdir is atomic on every storage backend this script runs on, so only one invocation can ever hold it. The holder's PID is recorded inside the lock so a stale lock left by a crashed update (OOM-killed, VM rebooted mid-update) is detected via `kill -0` and cleared automatically. Only the state-changing subcommands (os/wp/db/crowdsec/all/digest-check) take the lock — check/status/ trivy stay lock-free since they're read-only and meant to stay safe to run anytime, including while an update is in progress.

## v7-7 — Merge of the two v7-6k passes

MERGE OF THE TWO PARALLEL v7-6k LINES ABOVE INTO ONE SCRIPT:

38. The dedicated-admin-account line (items 29-34) and the production-safety line (items 35-37) were developed in parallel off the same v7-6j baseline and touch different, non-overlapping parts of the script — host-side provisioning/SSH/chroot injection vs. update.sh and its health-check scripts — so reconciling them was a straight union of both feature sets rather than a resolution of competing designs. Every item above (29-37) is present and active in this version.

39. do_db_update()/do_cs_update() now keep BOTH styles of require_clean_container_state() check that existed separately across the two parallel lines: the EARLY fail-fast call (before any backup, pull, or container is stopped — dropped in the production-safety line's rewrite of item 36) AND the check immediately before the actual rename (added by that same rewrite as tighter defense-in-depth right at the point of use). Keeping both is strictly safer than either alone and costs almost nothing (one extra `podman container exists` call): the early check avoids a wasted backup + pull + a brief unnecessary WordPress/MariaDB stop/start cycle when the update was going to be refused anyway (a stale *-old container from a previous crashed run, most commonly), while the later check still catches state that changed during that window — an operator manually intervening mid-update, for instance. At the time this note was written, do_wp_update() was unaffected: neither parallel line above had more than one check site for it, since nothing destructive happened before its single rename point. Item 40 below changes that.

## v7-7 — WordPress update cutover merged in

WORDPRESS UPDATE CUTOVER MERGED IN:

40. [CRITICAL] A third line of work, developed in parallel off the same v7-6f baseline as the two lines merged into v7-7 above (items 29-37), had never been folded in until now: a candidate/cutover rewrite of update.sh's do_wp_update() that fixes a structural bug making `update.sh wp` — and so `update.sh all` / `update.sh digest-check`, which both call it — unable to ever actually complete a WordPress update. Before this merge, do_wp_update() renamed the running "wordpress" container to wordpress-old — a rename, not a stop — and immediately tried to `podman run` a brand-new container ALSO publishing -p 80:80. wordpress-old was still running and still holding host port 80 at that exact moment (renaming a container never stops it or releases its published ports), so the new container's own port publish failed every time — not an occasional race, a structural guarantee. That `podman run` sat inside an `if ...; then`, so the failure was caught, but only after the fact: control fell into the existing rollback branch, renamed wordpress-old back to "wordpress" (which had never actually stopped serving traffic under its temporary name), and reported a plain "Container start failed — rolled back" with nothing distinguishing this from a genuine one-off failure. Item 36's container-swap error-handling rewrite (the production-safety line) fixed how this failure was reported and rolled back — every rename/start result checked, loud "ROLLBACK FAILED" messages if even the rollback failed — but never touched the underlying port-80 collision itself, since neither parallel line was aware of the other's changes to this function. (The dedicated-admin-account line was a straight ancestor of neither; this candidate/cutover rewrite was developed on a separate branch off v7-6f, alongside — not as part of — the two lines items 29-39 describe.) Net effect prior to this merge: `update.sh wp` would ask, Trivy-scan, and pull a new WordPress image, then reliably fail to deploy it and roll back (safely and loudly, thanks to item 36 — but roll back regardless), every single time. FIX: candidate/cutover. The freshly pulled image now starts first as a throwaway "wordpress-candidate" container published ONLY to 127.0.0.1:18080 (WP_CANDIDATE_PORT) — loopback-only, so it can never collide with production's 0.0.0.0:80 and is never reachable from outside the VM. It runs against the same volumes, env file, and wp-front/wp-db networks as production, so the check is real rather than a synthetic smoke test, and it must pass the same wp-health-check.sh validation (HTTP + PHP execution + mariadb DNS + a real WordPress-credential query) used at every other health-check call site in this script. Production is not touched while this runs — if the candidate never starts, or starts but fails validation, the update aborts here with nothing changed. Only once the candidate proves the new image actually works is require_clean_container_state() consulted again and "wordpress" renamed to wordpress-old and explicitly STOPPED — freeing host port 80 for real, not just freeing the name — and only then is the real "wordpress" container created against port 80 and health-checked a second time, with every rename/start result checked and a loud "ROLLBACK FAILED" report if even the rollback doesn't work, exactly per item 36's existing standard for MariaDB and CrowdSec. An early require_clean_container_state() check was also added before the pull/candidate sequence even begins — item 39's reasoning for MariaDB/CrowdSec (avoid wasting work on an update that was going to be refused anyway) now applies to WordPress too, since the candidate step means substantial work happens before the rename point for the first time. A short downtime window during the final cutover itself is unavoidable — host port 80 can only ever be held by one container at a time on a single Apache-on-:80 VM, with no second reverse-proxy layer in front of it — but it's now short and high-confidence, since the image was already proven to work before production was ever stopped. Needs 127.0.0.1:18080 free on the VM; change WP_CANDIDATE_PORT in update.sh if that port is already in use for something else.

## v7-9 — MariaDB update path

MARIADB UPDATE PATH HARDENED (do_db_update() only; MariaDB's own recreate-if-missing OpenRC fallback and the daily backup cron are untouched by this entry):

41. [CRITICAL] Three related gaps in do_db_update() — a backup step that could report success on a failed dump, a container-only rollback that left the actual data directory unprotected, and no check that WordPress could really use the new database before the rollback path was deleted — are fixed together, since all three share one root cause: nothing in this function actually verified the state it was trusting before discarding the only way back. (a) BACKUP VERIFICATION. The pre-update dump used to be `podman exec mariadb ... mariadb-dump ... | gzip > file` inside an `if ...; then`. In a pipeline, a shell's exit status is the LAST command's (gzip) — gzip happily exits 0 compressing whatever bytes it received, including zero bytes from a mariadb-dump that failed outright (bad auth, dropped connection, disk full on the container side). The `if` could therefore report a successful backup for a truncated or entirely empty one. Fixed by never piping straight into gzip: mariadb-dump now writes to a plain .sql file first (so its OWN exit code, not gzip's, is what gets checked, with stderr captured separately for diagnostics), the result is checked for non-zero size AND mariadb-dump's own trailing "-- Dump completed on ..." marker — the same structural signal most production mysqldump/mariadb-dump backup scripts use to detect a truncated run — and only THEN is it compressed, with the resulting .gz verified via `gzip -t` before the backup is considered good. Any failure at any stage aborts the update before anything is stopped, with the raw dump's stderr printed for diagnosis. (b) DATA-DIRECTORY SNAPSHOT. The replacement MariaDB container always mounted the exact same bind-mount (/home/wpuser/wp/mysql) as the one being replaced, with no volume-level rollback point — only the logical dump from (a) existed, which is slow to restore under pressure, and if a new engine version mutates on-disk structures on startup (an InnoDB redo-log/system-table upgrade, for instance) even while ultimately failing to become healthy, "renaming the container back" does NOT undo whatever it already wrote to that directory. Fixed with a real filesystem-level snapshot: once MariaDB is confirmed stopped (and after a disk-space preflight sized off the live data directory, so a too-full disk aborts loudly with zero downtime instead of leaving services stopped), /home/wpuser/wp/mysql is copied wholesale to /home/wpuser/wp/mysql-preupdate-snapshot BEFORE the new image ever touches the real data directory. Every rollback path now restores from this snapshot (via same-filesystem `mv`, not a second slow copy) before the old container is ever restarted against that directory — and refuses to start it at all if the restored directory doesn't look like a real MariaDB data directory afterward (guarding against the official image's own behavior of silently initializing a brand-new EMPTY database against a missing/empty /var/lib/mysql, which would make catastrophic data loss look exactly like a clean, healthy rollback). The failed update's own data is kept alongside (timestamped) rather than deleted, in case it's ever needed for forensics. The snapshot itself is only removed once an update is confirmed fully healthy — see (c). (c) WORDPRESS-LEVEL HEALTH GATE. mariadb-health-check.sh passing used to be the ONLY gate before mariadb-old was deleted — proving MariaDB itself is healthy, but not that WordPress, the actual application, can use it (a schema-level incompatibility a generic SELECT 1 wouldn't catch, for instance). The old code also restarted WordPress with `|| true`, silently swallowing its own failure. WordPress is now validated with the same wp-health-check.sh depth (HTTP + PHP execution + DB name resolution + a real WordPress-credential query) used at every other health-check site in this script, and mariadb-old plus the pre-update snapshot are ONLY removed once that passes. If WordPress fails to restart, or restarts but can't actually use the new database, this now triggers the exact same full rollback as an unhealthy MariaDB — restoring the data-directory snapshot from (b) and restoring the old container from mariadb-old — instead of silently leaving a broken combination in place with the rollback container already gone. All three failure paths (MariaDB itself unhealthy, the new container failing to start at all, and WordPress failing to reconnect) now share one _db_rollback() helper instead of three separately-maintained copies, closing off the kind of drift between near-identical call sites that item 7/36 already had to fix once for this same function's rename/start error handling. Empirically confirmed (not assumed) that every bare call into this helper needs an explicit `|| true` guard: update.sh runs under `set -e`, and a function returning non-zero as a plain statement aborts the whole script immediately — which would have skipped the rest of do_db_update() AND, from do_digest_check()/`update.sh all`, prevented CrowdSec from ever being checked after a MariaDB failure. NOT changed by this entry (tracked separately): mariadb-upgrade's own exit status is still unchecked (open finding #5); the daily backup cron job has the identical pipe-to-gzip pattern as (a) above and was intentionally left as-is, since this entry is scoped to do_db_update() only.

## v7-10 — MariaDB-upgrade exit code fix

MARIADB-UPGRADE EXIT STATUS CHECKED (closes open finding #5, the last remaining gap v7-9 left in do_db_update() itself):

42. [HIGH] mariadb-upgrade's own exit status used to be discarded with a bare `|| true` — the one step in do_db_update() v7-9 explicitly left unhardened (see that entry's own closing note, just above). DB_READY passing right before this step only proves the new server accepts connections and InnoDB is initialized (mariadb-health-check.sh); it says nothing about mariadb-upgrade's own result, since that command hasn't run yet at that point. A non-zero exit means mariadb-upgrade hit something it couldn't reconcile on its own — an unrepairable table, a permission problem, a dropped connection mid-run — and continuing past that silently risked handing WordPress a database that only LOOKED ready. FIX: the exit status is now checked directly. Combined stdout+stderr is captured to a variable rather than a temp file (mariadb-upgrade prints even on a clean run — "already upgraded"-style lines — so this is captured purely for diagnostics on failure, never used as the pass/fail signal itself) and printed only if the command actually failed. That failure now routes through the same _db_rollback() helper item 41 built for this function's other failure paths, instead of being swallowed. The WordPress-reconnect health gate immediately after this step (item 41c) is unchanged and still runs either way: mariadb-upgrade's own exit code isn't necessarily exhaustive, so a schema issue that slips past it but goes on to break a real WordPress query is still caught there, same safety net as before this patch. Still open (unchanged by this entry — see Remaining_todo.docx): #3 (stale mariadb hosts mapping), #8-#10 (state-file integrity), #11 (MaxMind credentials in process args), #12-#15 (Alpine/digest/Trivy verification fail open), #16 (permissive WP HTTP check), #17 (nftables egress policy still accept), and the daily backup cron's pipe-to-gzip pattern noted above. Related, but NOT fixed by this entry — spotted while empirically verifying (not assuming) that item 42's new failure path behaves the same as do_db_update()'s existing ones once it returns: both do_digest_check() and the `all` dispatch call do_wp_update / do_db_update / do_cs_update as unguarded bare statements, no `|| true`, no surrounding if. Confirmed directly (a minimal repro under both dash and bash) that update.sh's own `set -e` aborts the entire process the moment any one of those returns non-zero, before the next call in the sequence ever runs — so a MariaDB failure (this entry's new check included, but equally every do_db_update()/ do_wp_update() failure path that already existed before this patch) can still silently skip the CrowdSec check in `digest-check`/`all`, the exact outcome item 41's own comment says guarding _db_rollback() was meant to prevent. Guarding _db_rollback() only gets do_db_update() itself to its own `return 1` cleanly — it does not, by itself, stop that `return 1` from aborting the *caller's* sequence in turn. Not folded into item 42 because it isn't specific to mariadb-upgrade or to do_db_update() — it's a dispatch-level gap that would need do_digest_check()/`all` to track and continue past a per-component failure (e.g. `do_db_update ... || _fail=1`) and report the aggregate result at the end, which is a distinct piece of work.

## v7-11 — Stale MariaDB /etc/hosts entry fix

STALE MARIADB /etc/hosts ENTRY REMOVED, DISCOVERY MADE EXPLICIT (closes open finding #3, the item Remaining_todo.docx named as the next, cheapest, most contained step):

43. [HIGH] `--add-host "mariadb:10.89.20.2"` is removed from every place this script creates a WordPress container — initial install, the GeoIP rebuild in wp-geoip-setup.sh, wp-container's OpenRC recreate-if-missing fallback, and both the throwaway validation candidate and the real cutover container inside do_wp_update() (five call sites, matching the audit's own count). It was never doing the job its own comment claimed: WORDPRESS_DB_HOST=mariadb:3306 already resolves "mariadb" via aardvark-dns on wp-db, which — unlike a static /etc/hosts line — always reflects whichever address a container named "mariadb" currently holds. The static entry was redundant with that at best; at worst, actively wrong, because glibc's default /etc/nsswitch.conf order is `hosts: files dns` — /etc/hosts is checked FIRST, and a match there is used outright, with DNS never consulted at all for that name once one exists there. CONCRETE FAILURE THIS CAUSED: do_db_update()'s replacement MariaDB deliberately gets no fixed --ip — its own comment explains why: "mariadb-old still holds its wp-db address until removed". Since mariadb-old isn't removed until the very end of a SUCCESSFUL update, the new "mariadb" container is not free to reuse .2 for the entire window that matters, and lands on some other address on essentially every real run. WordPress itself is never recreated by a database update (do_db_update() only stops/starts it), so the /etc/hosts baked into WordPress at its own last creation kept saying mariadb=10.89.20.2 — which by then pointed at nothing, since the OLD MariaDB at .2 had already been cleanly stopped earlier in the same update. Because `files` pre-empts `dns`, the exact WordPress-level health gate item 41c added specifically to decide whether to keep an update or roll it back (wp-health-check.sh's real mysqli SELECT 1 against WORDPRESS_DB_HOST) would try .2, fail to connect, and report unhealthy — meaning that gate would fail and trigger a full rollback on what should have been a healthy update, essentially every time, not just in some rare edge case.

44. [MEDIUM] `--network-alias mariadb` is added to all three places this script ever creates a MariaDB container — initial install, the mariadb-container OpenRC recreate-if-missing fallback, and (most importantly) do_db_update()'s replacement container, the one place that deliberately has no fixed --ip. This directly closes the audit's separate observation that "no --network-alias was added." Functionally this is close to a no-op — Podman/aardvark-dns already registers a container's own --name as a resolvable record for other containers on the same network, which is the exact mechanism item 43 above now relies on exclusively — but making it an explicit, visible flag on every MariaDB creation is worth doing anyway: it's self-documenting (a reader doesn't need to know Podman's implicit name-registration behavior to see that this container is meant to be discoverable as "mariadb" regardless of its address), and it's cheap insurance against any future Podman/netavark change to that implicit behavior. WHAT THIS DOES NOT CHANGE: neither item above touches the network segmentation itself in any way. wp-db is still created with --internal (netavark configures no route out of it, full stop, independent of nftables state); MariaDB still has no published host port; the nftables forward chain still only allow-lists the wp-front (10.89.10.0/24) and wp-db (10.89.20.0/24) subnets with a default-drop policy otherwise. aardvark-dns for wp-db runs scoped to that network's own gateway (10.89.20.1) and only answers queries from containers already attached to wp-db — it cannot be reached from wp-front, from the host's external interface, or from the internet, so relying on it exclusively for "mariadb" resolution introduces no new path across the wp-front/wp-db boundary and no new attack surface. The only thing that changed is HOW WordPress looks up MariaDB's current address inside a boundary that was already closed — never whether that boundary itself holds. Two comments that referenced the removed --add-host entry are updated to match: do_db_update()'s "No --ip here either" note, and update.sh's own opening INTEGRATION NOTES block. Still open (unchanged by this entry — see Remaining_todo.docx): #8-#10 (state-file integrity), #11 (MaxMind credentials in process args), #12-#15 (Alpine/digest/Trivy verification fail open), #16 (permissive WP HTTP check), #17 (nftables egress policy still accept), the daily backup cron's pipe-to-gzip pattern, and the do_digest_check()/`all` dispatch gap noted in the v7-10 entry above (still not folded in here either — it isn't specific to this finding any more than it was specific to mariadb-upgrade).

## v7-12 — State-file integrity + hardening toggles

STATE-FILE INTEGRITY + CREDENTIAL EXPOSURE CLOSED (closes open findings #8, #9, #10, #11 — the grouping Remaining_todo.docx named as the next, cheapest, most contained step once v7-11 closed #3):

45. [MED/HIGH] #8 — pinned.env written non-atomically. Both places this script writes /etc/wp-install/pinned.env — the installer's own first write, and update.sh's _save_pinned(), called after every successful wp/db/crowdsec update — used a direct `cat > pinned.env << EOF`, which truncates the target the instant the shell opens it, before a single byte of the heredoc body is written. Anything reading pinned.env in that window (a crash mid-write; wp-geoip-setup.sh reads this file independently of update.sh's own update-lock, which only guards state-changing update.sh subcommands against each other, not an unrelated reader) could see a truncated or empty file — not the old value and not the new one. FIX: both call sites now write to pinned.env.tmp.$$ in the same directory, chmod it, then `mv -f` it into place — mv within one directory is a single rename(2), POSIX-atomic, so a reader always sees either the complete old file or the complete new one.

46. [MED/HIGH] #9 — pinned.env sourced without validating loaded values. The operator-supplied [VER] argument to `update.sh wp|db|crowdsec [VER]` has gone through validate_image_tag()/validate_digest_ref() since v7-6d (item 24) before it's used in an image reference — but WP_TAG/WP_DIGEST/DB_TAG/DB_DIGEST/CS_TAG/CS_DIGEST, loaded from pinned.env by a plain `. /etc/wp-install/pinned.env`, took a completely separate, unvalidated path into the exact same kind of reference. Not expected to ever fire against a pinned.env this version of update.sh wrote itself (see item 45 immediately above), but is a real gap against a pinned.env inherited from an older update.sh, a manual edit, or a file that predates item 45's atomic-write fix. FIX: every value pinned.env supplies is now run through the same two validators immediately after sourcing; anything that fails is discarded (reset to empty) rather than trusted, which the rest of the script already treats as "not pinned yet" and falls back to the PINNED_*_VER constants or a fresh resolve — never reaching a pull/run with an unvalidated string.

47. [HIGH] #10 — vars.sh serialized with no escaping. Every value written into /etc/wp-install/vars.sh — including free-text operator input (CrowdSec enrolment key, GeoIP country lists, MaxMind Account ID and License Key) — went through plain "${VAR}" interpolation into an otherwise-unquoted heredoc. A value containing a literal double-quote, backtick, or $(...) would break out of its VAR="..." assignment the moment vars.sh is next sourced — which happens as root, during Stage 2 on first boot, and on every later run of update.sh, wp-hardening.sh, and wp-geoip-setup.sh, all of which source this same file. FIX: new host-side _vars_q() wraps every value in single quotes, escaping any embedded single quote as '\'' (close quote, escaped literal quote, reopen quote) — plain POSIX single-quote escaping, applied uniformly to every field in the heredoc rather than a per-field judgment call about which ones "need" it. Deliberately NOT bash's own `printf %q`: %q can emit $'...' ANSI-C-quoted output for some inputs, which BusyBox ash (/bin/sh on the Alpine VM, and what update.sh / wp-hardening.sh / wp-geoip-setup.sh all source vars.sh under) does not reliably parse — using %q here could have silently broken the very file it was meant to make safer. Single-quote escaping is valid POSIX syntax in every Bourne-family shell without exception.

48. [HIGH] #11 — MaxMind credentials in cron/process args. Both places this script invoked curl against MaxMind's download API — inside wp-geoip-setup.sh, and the weekly refresh line that script writes into /etc/crontabs/root — passed the license key directly as `curl -u "$MAXMIND_ACCOUNT_ID:$MAXMIND_LICENSE_KEY"`. A command's argv is visible to anything on the VM that can read /proc/<pid>/cmdline (or run `ps aux`) for as long as that command runs, and the cron line itself sat in /etc/crontabs/root with the credentials spelled out in plain text — readable by root only, but also re-exposed in argv every single Wednesday when cron actually ran it. FIX: wp-geoip-setup.sh now writes those credentials once, at the top of its own run, into /etc/wp-install/.maxmind-netrc (chmod 600, root-owned — the same protection level /etc/wordpress/env and /root/.wp-credentials already get elsewhere in this script) and passes --netrc-file to curl instead of -u, both in its own download and in the cron line it generates. The credentials themselves never appear on a command line again — only a file path does. Rewritten on every wp-geoip-setup.sh run, so an updated vars.sh — the script's own documented way to fix a bad MaxMind credential — is always picked up.

49. [LOW] Discovered while implementing item 48: wp-geoip-setup.sh invoked curl for the GeoLite2 download without this script ever installing it anywhere on the Alpine VM itself (curl only appears pre-installed inside the transient, Debian-based apt-get build container used to compile mod_maxminddb — a completely different context). --netrc-file (item 48) isn't available in wget, the tool this script does reliably ensure is present, so this could no longer be sidestepped by switching tools. wp-geoip-setup.sh now installs curl itself before it's first needed (idempotent — a no-op if it's already present some other way), keeping this script genuinely standalone/rerunnable per its own header rather than silently depending on curl having arrived via some other path. Still open (unchanged by this entry — see Remaining_todo.docx): #12-#15 (Alpine/digest/Trivy verification fail open), #16 (permissive WP HTTP check), #17 (nftables egress policy still accept), the daily backup cron's pipe-to-gzip pattern, and the do_digest_check()/`all` dispatch gap noted in the v7-10 entry above. Two related items were spotted but are NOT fixed by this entry, since neither is one of the 18 and both are meaningfully larger in scope than this patch: (a) ADMIN_CIDR / ALLOWED_ADMIN_IP / PROXY_IP / SSH_CIDR / WEB_CIDR flow into the Apache and nftables config heredocs the same way vars.sh's fields used to — but those are config files, not shell scripts that later get sourced and executed, so this is a config-injection question, not the command-injection question item 47 closes, and would need its own review of what nftables/Apache syntax actually needs escaping; (b) the CrowdSec console enrolment key is passed as a `podman exec` argument (`cscli console enroll ... "$CROWDSEC_ENROLL_KEY"`), which is visible in argv for the one-time enrolment call the same way the MaxMind key used to be — unlike curl, it's not established here whether cscli has an equivalent file-based credential input, so this is noted rather than guessed at.

## v7-13 — Dispatch aggregation + backup cron + DEPLOYMENT_PROFILE

DISPATCH AGGREGATION + BACKUP CRON + TRIVY SUPPLY CHAIN + CANDIDATE ISOLATION + DEPLOYMENT PROFILE. Addresses an independent audit (ChatGPT's forensic review of v7-11 that landed after v7-12 shipped) — several of its findings duplicate items already fixed in v7-12 (state-file integrity #10, vars.sh escaping #11, MaxMind credential exposure #12 — closed by v7-12 items 45-49). The rest are addressed here or documented with explicit reasoning:

50. [HIGH] `update.sh all` and `update.sh digest-check` stopped at the first failing component (audit finding #5+#6). This dispatch-level gap was noted in v7-10 and again in v7-12's "related but not one of the 18" — folded in here now that the audit reraised it as HIGH. update.sh runs under set -e, so a WordPress registry blip during `digest-check` silently skipped the MariaDB and CrowdSec digest checks entirely — the operator saw a WordPress error and no information at all about the other two components. FIX: both dispatch paths now capture per-component return codes via `|| rc=$?` (which set -e does not treat as an error, per bash's own documented errexit exceptions), run every component regardless of prior failures, and print a per-component OK/FAILED summary at the end. Aggregate return status stays nonzero if any component failed, so cron and any calling script see the whole-run status they expect.

51. [HIGH] Daily MariaDB backup cron used the same unsafe pipe-to-gzip pattern that v7-9 fixed inside do_db_update() (audit finding #7). Noted in v7-9 as "related but not one of the 18" and still open. Same failure mode: cron's default shell has no pipefail, so a `mariadb-dump` failure gets masked by gzip's exit-0 on empty input, producing a valid, empty, unrestorable .sql.gz that then rotates out yesterday's real good backup. FIX: new /usr/local/bin/wp-db-backup.sh reuses do_db_update()'s three-gate pattern — write raw .sql first (so mariadb-dump's own exit status is what's checked), confirm dump-completed marker present, gzip -t verify the archive — and rotates old backups ONLY after all three gates pass. A failed backup leaves yesterday's good archive untouched.

52. [MEDIUM] WordPress HTTP health check accepted every status code other than 500 and 000 (audit finding #15). Which quietly waved through 401/403/404/429/502/503/504 — the exact list of "something is actually broken" codes a WordPress front page should never legitimately return on GET /. FIX: replaced with an explicit allowlist (200, 301, 302) applied identically at both call sites inside wp-health-check.sh. Any other code is now a real failure signal, not silently accepted.

53. [MEDIUM/HIGH] scan_image() collapsed real vulnerability findings and scanner-side failures into the same "vulnerabilities detected" prompt (audit finding #14). Trivy's own convention is exit 0 = clean, exit 10 = findings, anything else = scanner problem — the old code used --exit-code 1 and swallowed stderr, so a DB download failure, registry timeout, or corrupt cache all looked like "review CVEs" to the operator. FIX: --exit-code 10 for findings, explicit case on the return code, and stderr captured to a temp file surfaced only when the scan itself fails — operators now see "scan did not complete" distinctly from "HIGH/ CRITICAL detected", and can choose to proceed or abort with full information about why.

54. [MEDIUM/HIGH] Trivy install.sh was fetched from the mutable `main` branch and executed as root (audit finding #13). This is the exact supply chain surface that produced the real Trivy v0.69.4 compromise (StepSecurity's writeup: malicious release exfiltrating RSA-encrypted C2 traffic to scan.aquasecurtiy.org, backdoor tpcp-docs repos created on every runner's GitHub account). FIX: both install sites (Stage 2 installer and update.sh's setup_trivy()) now fetch install.sh from a specific commit hash — the same commit aquasecurity's OWN setup-trivy Action pins to (PR #28, "Pin Trivy install script checkout to a specific commit"). raw.githubusercontent.com serves files by commit hash content-addressably, so a compromise of the trivy repo's main branch cannot change what this URL returns. Documented in-place that TRIVY_VER and TRIVY_INSTALL_COMMIT should be updated together after auditing any change to install.sh.

55. [HIGH] WordPress candidate container mounted PRODUCTION's writable docroot and logs (audit finding #3 — a NEW finding not in the original 18). The candidate exists to prove a new image works BEFORE production is touched, but it did so with `-v /home/wpuser/wp/html:/var/www/html` (production docroot, writable), `-v /home/wpuser/wp/logs:/var/log/apache2` (production access logs), and `-v .../wp/htaccess/.htaccess:...:rw` — meaning a plugin write-on-init code path in the candidate could pollute the live docroot BEFORE the candidate was even declared healthy, and candidate failure could leave orphaned files behind that outlived the throwaway container. FIX: three mount-surface changes, none of which break the health check itself: • /home/wpuser/wp/html mounted :ro. Candidate can serve every file production serves but cannot write to any of them. A new-image plugin that writes on init will EACCES — which is the CORRECT signal, since that behavior would corrupt production either way; catching it against a throwaway is far cheaper than catching it live. • /var/log/apache2 mounted as a tmpfs (candidate's own throwaway logs — vanishes with the container). • .htaccess :rw mount dropped entirely. The health check doesn't hit any URL that requires .htaccess rewrites, and this was the last :rw mount into production storage. WP_ENVIRONMENT_TYPE=staging also set as a hint to well-behaved plugins to skip write-on-init side effects. RESIDUAL RISK (audit finding #4 — deliberately NOT fixed): the candidate still authenticates to the LIVE production database with production credentials. The audit's suggested full fix (spin up a temporary MariaDB, restore the daily dump into it, create temporary WP credentials, run the candidate against that copy, tear everything down) would double disk usage during every update, add minutes-per-GB of dump restore time to every image refresh, and introduce a new class of failure modes that themselves need careful rollback handling. That trade-off doesn't make sense for THIS script's purpose. Concretely, the candidate's DB interactions are bounded: getent hosts mariadb, PHP mysqli connect, SELECT 1, plus whatever a GET / for an anonymous user triggers with DISABLE_WP_CRON=true, WP_ENVIRONMENT_TYPE=staging, and now a read-only docroot. WordPress schema migrations are triggered by wp-admin/upgrade.php loaded WHILE authenticated, not by anonymous requests, so a version-mismatched candidate cannot silently migrate the live DB. Documented in-place; operators who need full DB isolation for their compliance regime can bolt on a dump/restore wrapper, but the base script does not pay that cost.

56. [HIGH] Alpine SHA-512 verification and container digest pinning both failed OPEN by design (audit findings #8+#9 — same as original #12+#13 in Remaining_todo.docx). Both were correct defaults for a homelab install: an admin diagnosing a bad Alpine mirror or a temporary registry outage doesn't want the script to abort mid-provision. But they left MSP-graded operators with no way to INSIST on those verifications succeeding — no toggle that turns "warn and continue" into "abort". FIX: new DEPLOYMENT_PROFILE choice at install prompt time, one of {standard, production}: • standard (default) — behavior IDENTICAL to v7-12. Warnings are loud, failures don't abort. Chosen so every existing install and repeat run behaves the same. • production — verification failure is fatal. Missing sha512sum on the Proxmox host, unfetchable/malformed .sha512 sidecar, anything less than 3/3 container images pinned to a real @sha256: digest — any of these aborts the install with a clear operator-facing message. Also implies USE_DIGEST_PINNING=1 (the two answers can't sensibly be contradictory). Persisted into vars.sh so update.sh and later scripts see the choice. Deliberately implemented as a per-install prompt, not a hardcoded policy: the tradeoff between "always run" and "refuse to run under unverified state" is genuinely operator-context-dependent, and the audit itself flagged the absence of exactly this toggle as the correct fix rather than picking one side. Still open (unchanged by this entry — see Remaining_todo.docx): #17 (nftables output policy still accept — audit finding #16; deliberately not touched here, see next-step reasoning in the TODO doc), the daily backup cron's related concerns beyond the immediate fix, the CrowdSec enrolment-key argv exposure noted in v7-12, and the Apache/nftables config-injection surface noted in v7-12. The audit ALSO recommended post-install DNS validation as a defense-in-depth safety net against v7-11's #3 fix (finding #1+#2 remediation) — deliberately not added here because that validation would fire during the wp-front bring-up sequence before the candidate check runs, at a point where the fix would be to re-do the container recreation this script's own health check would already catch and diagnose.

## v7-14 — Field-bug sweep: custom slug + validator rewrite

**FIELD-BUG SWEEP**: custom slug made functional, unbounded log growth fixed, Skopeo digest resolution fixed, candidate fidelity restored, health check hardened, validation tooling rewritten for self-service diagnosis. This pass was a review for real bugs rather than an external audit response; each item below is a defect that would (or did) bite an operator in the field.

57. [CRITICAL] Skopeo digest resolution returned a MULTI-LINE value and silently broke both digest pinning and `update.sh check`. `skopeo inspect` emits a top-level manifest "Digest" AND a "LayersData" array where every element also has a "Digest" field; the old unbounded grep returned the manifest digest followed by every layer digest, one per line. Two silent consequences: (a) _pin_digest() built "${repo}@${multiline}", an invalid reference podman rejected on all 3 retries before falling through to a full tag pull — so the entire "resolve cheaply via Skopeo without pulling" design never actually took effect and every install did full pulls; (b) worse, show_check_summary() and do_digest_check() compare that value against the single-line stored digest, which can never match — so EVERY `update.sh check` reported "NEWER DIGEST AVAILABLE" for all three components on every run forever, and `digest-check` re-pulled and re-deployed everything each time even when nothing had changed. FIX: both copies of _skopeo_digest() now ask Skopeo for exactly the one field via `--format '{{.Digest}}'` (no JSON parsing, so LayersData cannot contaminate it), fall back to a head-1'd grep for older Skopeo builds, and validate the result is exactly one well-formed sha256 line before returning — failing closed to a tag pull if anything is off rather than building garbage.

58. [CRITICAL] THE CUSTOM LOGIN SLUG WAS COSMETIC AND, WORSE, COULD LOCK YOU OUT. Two layers: (a) the install printed "direct /wp-admin access will return 403", but the DirectoryMatch that produces that 403 is only emitted when ADMIN_CIDR/ALLOWED_ADMIN_IP is set — with a slug alone, /wp-login.php stayed wide open right beside the slug, so credential-stuffing bots that only ever try the default path were completely unaffected; (b) even as a pure alias the slug leaked immediately, because WordPress generates its own login URLs from site_url('wp-login.php', 'login_post') in the login form action and in every auth redirect. FIX, in three parts: the slug rewrite now tags the request with an Apache env marker (E=WPVM_SLUG:1) and a following rule rejects any /wp-login.php request WITHOUT that marker (install.php and setup-config.php exempted so first-run setup is never locked out); a must-use plugin (mu-plugins load unconditionally and can't be disabled from the admin UI) rewrites WordPress's own generated login URLs to the slug, WITHOUT which the new block would make login impossible — this is almost certainly the "slug didn't work" symptom from earlier versions, now made correct rather than merely decorative; and the install validates the placeholder was substituted and runs `php -l` on the plugin, removing it rather than leaving a site-wide fatal if it doesn't parse. Slugs colliding with a real WordPress path (wp-content, wp-json, etc.) are now rejected at prompt time.

59. [HIGH] LOGS GREW WITHOUT BOUND AND EVENTUALLY FILLED THE DISK. Nothing in any prior version rotated anything. Four writers appended forever to the same VM disk: access.log, error.log, remoteip-debug.log, and CrowdSec's logs. When the disk fills the failure is nasty and non-obvious — MariaDB can corrupt its data directory mid-write, the backup script fails, Apache stops serving, and the first symptom is "the site is down" with no clue a log file is the cause. FIX: logrotate installed with copytruncate (MANDATORY here — Apache runs in a container holding an open fd on the bind-mounted log, so a rename-based rotate would leave it writing to the unlinked inode forever while the new file stayed empty), both a daily and a 50M size trigger, 14 days retained, plus an explicit cron entry rather than relying on Alpine's periodic dir surviving this script's own crontab edits, plus an install-time `logrotate --debug` validation. Podman's own container logs (MariaDB and CrowdSec are chatty on stdout, and that stream grows independently of the Apache files) are separately capped at 50MB each via a containers.conf.d drop-in.

60. [MEDIUM] remoteip-debug.log wrote a SECOND line per request unconditionally — including on the majority of installs with no reverse proxy, where the peer-vs-interpreted comparison it exists to verify is identical by definition and proves nothing. That doubled total log volume (and, before item 59, the rate the disk filled) to answer a question nobody asked. FIX: emitted only when PROXY_IP is actually set, in both the host-generated config and the fallback.

61. [MEDIUM] v7-13 REGRESSION: dropping the candidate's .htaccess mount entirely (to close a write path the audit flagged) meant the candidate ran with NO .htaccess at all — no 8G firewall, no slug rules, no permalink rules — so it was no longer validating the configuration production actually serves, defeating the point of a candidate. FIX: mount it :ro instead, which keeps the config realistic while still closing the write path into production storage.

62. [MEDIUM] The HTTP health check followed redirects offsite and had no timeout. `tail -1` graded the FINAL redirect hop, so a canonical redirect to the real site domain (behind Cloudflare, say) returning 403 would fail a health check that has nothing to do with container health — and during an update that means a spurious rollback. FIX: --max-redirect=0 pins the check to this server's own first response, --timeout=10 stops a half-open socket hanging an entire update, and `head -1` takes the right status line.

63. [FEATURE] validate-wordpress.sh REWRITTEN for self-service diagnosis. The old version reported WHAT failed but never HOW to fix it, and most checks only confirmed a container was in state "running" — which says nothing about whether the site works. The new version runs LIVE functional tests (real HTTP fetches pinned to this server, a real DB query through WordPress's own credentials, a real gzip+completion-marker check on the newest backup, a live Skopeo digest resolution that would have caught item 57), attaches a concrete copy-paste remediation command to every single failure and reprints them all in one block at the end, separates FAIL (broken) from WARN (works but will bite later — disk filling, backup aging), and can be scoped to one area (--section security) while debugging instead of all-or-nothing. Installed also as `wp-validate`. It explicitly tests the slug end-to-end (slug path serves, default path 403s, mu-plugin present and parses) and correctly reports "can't verify from this host" rather than a false failure when ADMIN_CIDR excludes the VM's own address.
