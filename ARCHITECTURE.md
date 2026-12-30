# WASP — Architecture

The diagrams move: each lights up one step at a time, and says it in words underneath. They are
described in `tools/diagrams.py` and drawn by `tools/draw.py`, and a test fails if one is edited by
hand. Eleven views, because one would be unreadable: what exists, what a request passes through,
where trust comes from, what may leave, how it gets built, how it changes safely, how another
site's content gets in, what maintains it afterwards, how many sites are watched, what a hacked
plugin can write to, and how a paid plugin reaches a site. Section 9 walks the login path in
prose, since that one is a sequence of decisions rather than a shape.

---

## Subsystems

WASP ships as one signed release, but it is five subsystems with separate
jobs. They are a way to read the tree and to review a change, not a file
layout: every VM installs its tools at fixed paths (`/usr/local/bin/…`) that
the upgrade map and each VM's integrity check depend on, so nothing moves
on disk. `test/check-subsystem-map.py` fails when a shipped component is in
no row below, or in two.

| Subsystem | Responsibility | Components |
|---|---|---|
| **WASP Core** | Provisioning and lifecycle: build the VM, run it, update it, upgrade its tooling, check it is healthy | `install.sh`, `lib/00-preflight.sh`, `lib/01-interactive-setup.sh`, `lib/02-image-and-disk.sh`, `lib/03-dynamic-configs.sh`, `lib/04-nbd-mount-and-chroot.sh`, `lib/05-ssh-and-network-inject.sh`, `lib/06-vars-and-payload-inject.sh`, `lib/07-vm-create-and-start.sh`, `lib/alpine-image.sh`, `lib/proxmox-backup.sh`, `lib/logo.sh`, `payload/install-wordpress.sh`, `stages/01-health-checks.sh`, `stages/02-kernel-and-runtime.sh`, `stages/03-wordpress-user-and-secrets.sh`, `stages/05-logging.sh`, `stages/06-containers-mariadb-wordpress.sh`, `stages/07-openrc-services.sh`, `stages/08-update-tooling.sh`, `update.sh`, `wasp-upgrade.sh`, `wasp-os-upgrade.sh`, `wasp-pve-notes.sh`, `wasp-menu.sh`, `wp-cron-run.sh`, `wp-health-check.sh`, `wasp-wp-run.sh`, `wasp-wp.sh`, `mariadb-health-check.sh`, `validate-wordpress.sh`, `wasp-testreport.sh`, `wasp-capture.sh`, `wasp-triage.sh`, `wp-mail.sh`, `wp-notify.sh`, `01-wpvm-smtp.php`, `05-wasp-contact.php`, `wp-downloads.sh`, `10-wasp-site.php`, `wasp-site.sh`, `11-wasp-seo.php`, `wasp-seo.sh`, `12-wasp-staging.php`, `wasp-staging.sh`, `13-wasp-starter.php`, `wasp-outside.sh` |
| **WASP Security** | Hardening, detection and remediation: keep attackers out, contain a compromised site, notice change, clean up | `stages/04-apache-hardening.sh`, `stages/09-crowdsec-and-backup.sh`, `stages/10-security-tooling-and-validation.sh`, `wp-hardening.sh`, `wasp-egress.sh`, `wasp-squid-image.sh`, `wasp-fw-rule.sh`, `wasp-appsec.sh`, `wp-geoip-setup.sh`, `wp-plugins.sh`, `wp-vuln-cron.sh`, `wp-malware-scan.sh`, `wasp-code-lock.sh`, `wasp-attack-map.sh`, `wasp-host-scan.sh`, `wasp-threats.sh`, `wasp-known-good.sh`, `wasp-alerts.sh`, `wasp-temp-access.sh`, `wasp-mfa-deferred.sh`, `wasp-users.sh`, `wp-rotate-secrets.sh`, `wp-links.sh`, `wp-forensics.sh`, `00-wpvm-login-slug.php`, `02-wpvm-login-guard.php`, `03-wpvm-mfa-enforce.php`, `06-wasp-username-privacy.php`, `07-wasp-alerts.php`, `08-wasp-csp-report.php`, `09-wasp-events.php`, `wasp-event.sh`, `wasp-content-scan.php`, `wasp-content-clean.php` |
| **WASP Recovery** | Backup, restore and integrity: copies that restore, proven by drills, and tooling that is what was signed | `wp-db-backup.sh`, `wasp-offsite-backup.sh`, `wasp-fsfreeze-hook.sh`, `wasp-selftest.sh`, `wasp-verify-integrity.sh` |
| **WASP Import** | Site migration and inspection: get another site's backup in, or pull a live site through the WASP Site Transfer plugin, and say what is in it before it goes live | `wp-import.sh`, `wasp-wpress-reader.php`, `wasp-transfer.php`, `wasp-transfer.zip` |
| **WASP Hive** | Fleet monitoring and reporting: each VM's report to the read-only fleet console. The console itself is a separate project since 10.51 (WASP-Hive, its own repository and installer) | `wasp-hive-report.sh`, `wasp-library.sh` |

Two edges cross subsystems on purpose. Stage 09 installs CrowdSec
(Security) and the backup schedule (Recovery) in one pass, because both need
the same cron and log plumbing; it is listed once, under Security. The
content scanner (`wasp-content-scan.php`) is Security's, and Import calls it
to check a site's content before it goes live.

---

## 1. Components and trust boundaries

The important structural fact is that **MariaDB has no route to the
internet and no host port**. It sits on a Podman `--internal` network, so a
compromised WordPress cannot reach past it and the database is not exposed
even if a firewall rule is wrong.

<!-- diagram:components -->
<img src="docs/diagrams/components.svg" alt="Components and trust boundaries. A visitor arrives through your reverse proxy and the firewall. WordPress asks the database, over a network of their own. The database has no way to the internet, whatever the firewall says. WordPress may only leave through Squid, to addresses on its list. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans. Each night a backup is made and checked; the off-site copy needs a key the VM does not have." width="100%">

<details><summary>The same in words</summary>

1. A visitor arrives through your reverse proxy and the firewall.
2. WordPress asks the database, over a network of their own.
3. The database has no way to the internet, whatever the firewall says.
4. WordPress may only leave through Squid, to addresses on its list.
5. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans.
6. Each night a backup is made and checked; the off-site copy needs a key the VM does not have.

</details>
<!-- /diagram -->

---

## 2. What a request passes through

Each layer is cheaper than the one after it. A packet dropped at nftables
costs nothing; a request that reaches PHP has already cost a WordPress
bootstrap and a database query. That ordering is the whole point — it is why
brute-force protection escalates from the application layer down to the
firewall rather than living only in PHP.

<!-- diagram:request -->
<img src="docs/diagrams/request.svg" alt="What a request passes through. The firewall drops what it can before anything runs. The visitor&#x27;s real address is restored, and known attacks are refused. An attack inside a form is refused before WordPress starts. Only now does WordPress run. A sign-in meets the lockout, then two-factor. Failures reach CrowdSec, and it bans the address. From then on the attacker costs nothing." width="100%">

<details><summary>The same in words</summary>

1. The firewall drops what it can before anything runs.
2. The visitor's real address is restored, and known attacks are refused.
3. An attack inside a form is refused before WordPress starts.
4. Only now does WordPress run.
5. A sign-in meets the lockout, then two-factor.
6. Failures reach CrowdSec, and it bans the address.
7. From then on the attacker costs nothing.

</details>
<!-- /diagram -->

---

## 3. Release trust chain

The evaluation that prompted this section put it well: signing was implemented
but not *represented*, so a reader could not see where trust starts or where it
stops. It stops in a specific place, and the diagram says so.

<!-- diagram:release -->
<img src="docs/diagrams/release.svg" alt="Where trust comes from. The maintainer signs a list of every file&#x27;s hash. The same public key is in DNS, under other credentials. The installer checks the signature, then every file. Missing, wrong or cannot be checked: it stops. The VM keeps the key, and accepts upgrades signed with no other. Every week it checks its own tools against the signed list." width="100%">

<details><summary>The same in words</summary>

1. The maintainer signs a list of every file's hash.
2. The same public key is in DNS, under other credentials.
3. The installer checks the signature, then every file.
4. Missing, wrong or cannot be checked: it stops.
5. The VM keeps the key, and accepts upgrades signed with no other.
6. Every week it checks its own tools against the signed list.

</details>
<!-- /diagram -->

**Where trust actually starts.** A first-time user fetching `install.sh` and
the release from the same repository is trusting that repository — an attacker
who could swap the tarball could swap the embedded key too. Signing does not
change that. What it changes is that the swap becomes **detectable**: the key
would have to change, and the DNS record is held under separate credentials.

**Where it stops.** The DNS cross-check is spoofable without DNSSEC.
`wasp-verify-integrity.sh` runs on the VM, so an attacker with root there can
edit it. Neither is a root of trust; both make tampering evident.

---

## 4. Egress boundary

The ingress side of this system is deliberately public. The egress side is
not. Two independent controls, and the second is the one that makes the first
mean anything.

<!-- diagram:egress -->
<img src="docs/diagrams/egress.svg" alt="What may leave. Code that ignores the proxy is stopped by the firewall. Everything else has to ask Squid. What is never allowed is checked first, so no later rule can undo it. On the list: it goes through. Not on it: refused, and written down for you to look at. Mail goes to your mail server&#x27;s address, and no other. The database cannot reach anything." width="100%">

<details><summary>The same in words</summary>

1. Code that ignores the proxy is stopped by the firewall.
2. Everything else has to ask Squid.
3. What is never allowed is checked first, so no later rule can undo it.
4. On the list: it goes through.
5. Not on it: refused, and written down for you to look at.
6. Mail goes to your mail server's address, and no other.
7. The database cannot reach anything.

</details>
<!-- /diagram -->

**Why the order is not cosmetic.** Every deny precedes every allow. A hard
deny placed after the allowlist could be overridden by a wildcard entry —
which is how a cloud metadata endpoint becomes reachable because somebody
allowlisted too broadly. Metadata is denied by **address**, not only by name,
because the property has to survive a request made straight to
`169.254.169.254`, which is exactly what an SSRF payload does.

**Why HTTPS can be filtered without decrypting it.** A client opening an
HTTPS connection through a proxy sends `CONNECT host:443` in plaintext before
the TLS handshake. `dstdomain` matches on that. No SSL Bump, no certificate
authority on the VM, and no ability to read the traffic — only to see where it
is going.

**Why the firewall half is load-bearing.** `WP_PROXY_HOST` is honoured only by
code that chooses to honour it. A plugin calling `fsockopen()`, or `curl`
without `CURLOPT_PROXY`, ignores it entirely. Without the nftables rule the
proxy filters well-behaved traffic only — which is not the traffic anyone is
worried about. `wasp-egress test` proves this by removing WordPress's proxy
configuration and confirming egress *still* fails.

**What it does not do.** This limits *where* traffic goes, not what it
carries. An approved destination that is itself compromised remains reachable.

---

## 5. Install flow

Two phases, split by a reboot: the kernel switch has to happen before
containers exist.

<!-- diagram:install -->
<img src="docs/diagrams/install.svg" alt="How a VM is built. You answer the questions; nothing is created until you say yes. The disk is built and filled before the VM first starts. First boot: updated, then restarted on the new kernel. The firewall is up before any container is. Bans, scans, backups and alerts. It tests itself, and says what is not right yet." width="100%">

<details><summary>The same in words</summary>

1. You answer the questions; nothing is created until you say yes.
2. The disk is built and filled before the VM first starts.
3. First boot: updated, then restarted on the new kernel.
4. The firewall is up before any container is.
5. Bans, scans, backups and alerts.
6. It tests itself, and says what is not right yet.

</details>
<!-- /diagram -->

---

## 6. Update: candidate, cutover, rollback

Production keeps serving throughout the risky part. The old container is not
destroyed until the new one has proven itself — it *is* the rollback artifact.

<!-- diagram:update -->
<img src="docs/diagrams/update.svg" alt="How WordPress is updated. The new image is scanned; a scan that cannot finish stops the update. It starts beside the live site, and visitors notice nothing. It can read the site&#x27;s content, change nothing, and see no passwords. If it does not work, it is removed and the site was never touched. If it does, they change places. Something wrong after all? The old one goes back by itself. Healthy: the old one is removed." width="100%">

<details><summary>The same in words</summary>

1. The new image is scanned; a scan that cannot finish stops the update.
2. It starts beside the live site, and visitors notice nothing.
3. It can read the site's content, change nothing, and see no passwords.
4. If it does not work, it is removed and the site was never touched.
5. If it does, they change places.
6. Something wrong after all? The old one goes back by itself.
7. Healthy: the old one is removed.

</details>
<!-- /diagram -->

### 6.1 A replacement container must inherit the deployment's shape

The cutover above replaces a container by name. Everything that made the
original container what it is — its environment, its topology — has to be
reproduced, and anything the update hardcodes instead is a bug that only
appears on deployments shaped differently from the author's.

CrowdSec is the live example. It runs in one of two topologies:

- **local LAPI** — the engine and its API both on this VM
- **agent-only** — the agent reports to a LAPI on another host, created with
  `-e DISABLE_LOCAL_API=true -e LOCAL_API_URL=http://<host>:8080/`

`update.sh` hardcoded the first. On an agent-only install the replacement
came up as a full local API node, re-registered itself against `127.0.0.1`,
and the health check waited for a LAPI that was never going to answer. The
update could not succeed at any timeout — while reporting `LAPI not
responding`, which reads as *the remote LAPI is down* rather than *this
container was built wrong*.

`do_cs_update` now reads `DISABLE_LOCAL_API`, `LOCAL_API_URL` and
`DISABLE_AGENT` off the running container and carries them forward, and the
suite enumerates every such variable the installer can set, failing if one is
not inherited. The general rule: **read the shape off what is running, do not
assume it.**

Two related properties of this path, both learned the same way:

**The health-check wait must allow for first-start work.** A version change
migrates config and the local database before the API answers. Thirty seconds
was not enough, so the update rolled back on containers that were merely
starting. It is three minutes now, and it gives up early if the container has
actually exited.

**The rollback must not destroy the evidence.** It removed the failed
container immediately, taking with it the only record of why. The logs,
`cscli lapi status` and the exit code are now written to
`/var/log/wasp-crowdsec-upgrade-failed.log` before the container goes.

### 6.1a The WordPress container has one definition (10.45)

The WordPress container is created in four situations: the install (stage 06),
the `wp-container` service when no container exists (a reboot after one was
removed, a database password rotation), `wp-geoip-setup.sh` when it swaps in
the GeoIP image, and `update.sh` at cutover. Until 10.45 each had its own
`podman run`, kept in step by hand and by `wp-run-extra.env`, and they drifted.
The first 10.44 install found two of the results in one afternoon: the
service's line, written by a heredoc, ended early on every VM with a reverse
proxy (the remoteip mount brought a doubled backslash), its output went to
`/dev/null` and OpenRC was told it had worked; once fixed by hand, the rebuilt
container had the GeoIP image without GeoIP's mounts, so country filtering was
silently off.

So the list now lives in one script, `wasp-wp-run.sh`, and all four call it.
It mounts the base set (docroot, logs, `wp-security.conf`, `security.ini`,
`headers.load`, the 8G `.htaccess`), what the install recorded in
`/etc/wp-install/wp-run-extra.env`, `remoteip.conf` when a proxy was configured,
and GeoIP's three mounts only for a `localhost/wordpress-geoip` image — the
stock image has no `mod_maxminddb`, and loading it there stops Apache. It shows
podman's error and returns podman's status. `--print` and `--print-mounts` say
what it would do; `wp-geoip-setup.sh` smoke-tests its image with the same
mounts. `test/test-wp-run.sh` runs the 10.44 service as it was written on a
proxied GeoIP VM, shows it failing the way the field did, applies the 10.45
upgrade step, and checks the rewritten service creates the container with
every mount and reports a failure; it also fails if any other script grows its
own `podman run --name wordpress`.

### 6.2 Trivy stages through the cache directory, not `/tmp`

`--cache-dir` governs where the vulnerability database is **kept**; `TMPDIR`
governs where it is **staged** during download. On Alpine `/tmp` is a tmpfs
sized from RAM — commonly 256 MB — against gigabytes free on the real disk.
The database does not fit, every download fails, and the error names the
*vulnerability database* rather than the disk.

Because WASP correctly refuses to update on an incomplete
scan, this silently blocks **every** security update on the VM. `update.sh`
therefore points `TMPDIR` at `${TRIVY_CACHE_DIR}/tmp`, which is on real disk
by definition, and says so explicitly if it cannot.

---

## 7. Site import

The ordering *is* the security property. Every stage exists to keep untrusted
content away from anything that executes it until it has been examined.

<!-- diagram:import -->
<img src="docs/diagrams/import.svg" alt="How a site is brought in. Its list of files is read first; a dangerous path ends it there. It is unpacked away from the website, where nothing can run. Files and database are both scanned before either is used. What is certainly malware is kept out, and kept as evidence. You read the verdict and decide. What is there now is backed up, then the site comes in. Every protection goes back on, and it is all checked again." width="100%">

<details><summary>The same in words</summary>

1. Its list of files is read first; a dangerous path ends it there.
2. It is unpacked away from the website, where nothing can run.
3. Files and database are both scanned before either is used.
4. What is certainly malware is kept out, and kept as evidence.
5. You read the verdict and decide.
6. What is there now is backed up, then the site comes in.
7. Every protection goes back on, and it is all checked again.

</details>
<!-- /diagram -->

### 7.1 Nested archives, and why the depth limits were a security bug

A cPanel/WHM full-account backup does not look like a site archive. The
WordPress install sits at `<account>/public_html/`, surrounded by `.trash/`,
`.conf/`, mail and the panel's own state — and `wp-content` itself contains
`updraft/`, `plugins-old/` and `upgrade-temp-backup/`, each with their own
nested `wp-content`.

Site-root detection searched to `maxdepth 2`; the real `wp-content` was at
depth 3. Dump collection searched to `maxdepth 3`; the UpdraftPlus `-db.gz`
was at depth 5. Both missed, on an archive shape that is extremely common.

That is not a cosmetic limitation. **An operator who cannot use the pipeline
works around it** — extracting and copying by hand, which bypasses the scan
gate that stands between a staged tree and the docroot. On a real import that
detour carried a webshell into a live site. The depth limits did not fail to
find a file; they routed a compromised tree around the control designed to
catch it.

Detection now searches deeper and chooses by two rules, because a backup
archive is full of decoys:

1. A site root has `wp-content` **and** `wp-includes` or `wp-config.php`
   beside it. A backup folder inside `wp-content` has neither.
2. Prefer the **shallowest** match — the real site is always closer to the
   archive root than a backup buried inside it.

Multiple dumps are refused rather than guessed. A retention set holds several
dated backups, and `ls | head -1` takes the first *alphabetically*, which for
`backup_2025-…` against `backup_2026-…` is the **oldest**. Restoring a site a
year earlier than intended is not a failure anyone notices quickly: it comes
up, looks plausible, and is quietly missing a year.

### 7.2 Prefix keys are settled in SQL, not in dump text

Table names must be rewritten in the dump text — they are structural. The
capability **keys** must not be.

`wp_capabilities`, `wp_user_level` and `wp_user_roles` are stored as
`meta_key` and `option_name` *values* carrying the prefix. A text rewrite of
those is pattern-matching someone else's serialiser, and it fails per-format:
on a real import the table names were rewritten correctly and the keys were
not, so the import reported success and the site had no roles at all —
`Role doesn't exist: administrator`, and an empty administrator list. The
regex was correct under both GNU and busybox sed; the dump simply did not
have the shape it assumed.

So the outcome is asserted in SQL after import, where it is exact and
format-blind, and it runs whether or not the text pass appeared to work —
because "appeared to work" is exactly what went wrong.

**Exact means exact.** Until 10.11 that SQL matched with `LIKE 'wp_%'`, and in
`LIKE` the `_` matches any single character — so the source prefix `wp_`, as a
pattern, also matched this VM's own `wp5c1e9a_`. The check reported correctly
renamed keys as stranded, and because the `UPDATE` shared the predicate, a
second `apply` renamed them again, to `wp5c1e9a_c1e9a_capabilities`: every user
lost every role, and the count printed the same number either way. The
comparison is now `LEFT(key, n) = 0x<prefix bytes>`. It has no wildcard to get
wrong, and after one successful run nothing starts with the source prefix, so
running it again changes nothing. The general lesson: a SQL pattern built from
data is a pattern, whatever it was meant to be.

### 7.3 What `inspect` and `scan` are allowed to conclude

The first real compromised archive (10.10, a cPanel export) produced two false
alarms at full confidence and missed the one real piece of malware. Each
failure was a check that reached further than its evidence:

- **`inspect` sees names, so it judges names only.** It called six
  `uploads/*/index.php` "the single strongest indicator that the source site
  was compromised". They were WordPress's own directory-index guards. Whether
  an `index.php` is a guard is a question about content, so `inspect` now
  counts them apart and leaves the verdict to `scan`, which reads them.
- **A finding needs its whole signature.** "Duplicator" was a suffix match on
  `installer.php`, which matched Composer's `Installer.php` a hundred times. A
  Duplicator package is the installer *and* its archive.
- **A check that found nothing to check must not pass.** `scan` was pointed at
  the top of the staging tree. For a nested archive every structural check
  looked for `wp-content` one level too high, found none, and printed `[ok]`.
  `scan` now uses the same site-root rule as `apply` (§7.1), and the scanner
  says when its target has no `wp-content`.
- **The malware was renamed, not hidden.** `mu-plugins/<name>.php.bak` — a
  hex-obfuscated injector that someone had found and disarmed by renaming.
  YARA had no literal to match and no structural check looked at mu-plugins.
  Nothing builds or ships a `.php.bak`, so `inspect` now lists PHP renamed so
  it no longer runs, by name.

### 7.4 Remediation removes the known shapes, and stops there

The same release turned those detections into automated clean-up
(`wp-malware-scan.sh remediate`, run by `wp-import.sh apply`). It is bounded
on purpose, and each bound is a failure it would otherwise cause:

- **It moves, it never deletes.** Every file goes to quarantine with its path,
  after a timeline is captured. Evidence of the way in matters more than the
  file, and a false positive must be undoable with one `mv`.
- **A plugin is replaced, not patched.** A modified wordpress.org plugin is
  moved aside and reinstalled at the version it claims, so a backdoor added
  beside the real files cannot survive. With no published copy (commercial,
  bespoke) there is nothing trustworthy to restore from, so it is left for a
  human. If the clean copy cannot be fetched, the original goes back.
- **An account is locked, not deleted.** Deleting loses the evidence and,
  unless posts are reassigned, content. Locking removes every role, replaces
  the password, ends sessions and changes the e-mail address — because the
  attacker controls the real one and would otherwise reset the password.
- **Only privileged accounts, and never a batch.** Two signals on a
  subscriber are more often a bulk import than a backdoor, and more than five
  matching accounts at once is a data artefact. Both go to a human.
- **Nothing outside the shapes seen on real sites.** Database options holding
  code, themes, and a backdoor written for one site are reported, not
  touched. Remediation removes what was found; finding the way in is
  `wp-forensics.sh entry-class`, and skipping it means doing this again.

What is still open is in [TODO.md](TODO.md#open); how the import pipeline got here is in [docs/history/TODO-HISTORY.md](docs/history/TODO-HISTORY.md#import-pipeline--open-after-the-first-real-import).

**Nothing is reachable by the web server, or executed by anything, until it
has been scanned.** The natural implementation — extract into the document
root, then scan — leaves a webshell live and serving for as long as the scan
takes, on a site being imported *because* it is suspected compromised.

**The dump is scanned as a file.** Loading it and then querying it is the same
mistake in a different place: by the time you look, the thing you were
checking for has already happened.

**Normalisation discards rather than inspects**, wherever a good replacement
exists. Core comes from the digest-pinned image, so comparing is strictly
worse than replacing. `wp-config.php` carries the source site's credentials
and salts. Top-level mu-plugins are active on arrival with no activation step
to withhold. Each is thrown away rather than examined, which removes the entire
question.

**The gate is graded, not binary.** Refusing outright would be useless —
people import compromised sites deliberately, in order to clean them — and
proceeding silently would defeat the tool. So findings are surfaced, overrides
are explicit, and every one is recorded with who made it.

**Re-hardening is not optional.** An import carries the source site's URLs,
users, salts and scheduled tasks. Regenerating salts invalidates every session
the previous operator had, which is the point.

One trap handled explicitly: this VM uses a randomised table prefix, and
rewriting *table names alone* is the classic "changed the prefix and lost
admin access" — `wp_capabilities`, `wp_user_level` and `wp_user_roles` are
stored as meta **values** and carry the prefix too. Miss them and every user
imports with no capabilities, presented as a successful import.

---

## 8. Day-2 tooling

Each tool covers a layer the others do not. The split matters: `update.sh`
and Trivy see the **container image**, while plugins and themes live in a
mounted volume that an image update never touches — which is where roughly
91% of WordPress vulnerabilities are.

<!-- diagram:watching -->
<img src="docs/diagrams/watching.svg" alt="What is watched, and how often. Is it up? Did somebody become an administrator? Planted files, changed files, malware. Known flaws, from the plugins down to the kernel and Podman. The backup is restored, not assumed. You hear what is new, once, and a report every Monday. If the VM itself dies, someone outside notices." width="100%">

<details><summary>The same in words</summary>

1. Is it up? Did somebody become an administrator?
2. Planted files, changed files, malware.
3. Known flaws, from the plugins down to the kernel and Podman.
4. The backup is restored, not assumed.
5. You hear what is new, once, and a report every Monday.
6. If the VM itself dies, someone outside notices.

</details>
<!-- /diagram -->

### 8.1 A detector that cannot be wrong is not a detector

Two properties the day-2 tools are held to, both added after they were found
missing on a live VM.

**A rule runs only where it is valid.** `wpvm_php_in_nonphp_extension`
matches `<?php`, which is high signal inside `wp-content/uploads` and pure
noise anywhere else. Run against the whole tree it flagged 48 legitimate
files including `wp-config.php` and the project's own mu-plugins. Scope is
now enforced by *which paths are scanned* — uploads-scoped rules live in
`wp-malware-uploads.yar` and are only ever pointed at uploads and cache —
rather than by a comment in the rule's `meta` block, which the scanner never
reads. A scanner whose output is entirely false positives trains the operator
to ignore it, which is worse than having no scanner. The same goes for cost
(10.53): `wpvm_large_encoded_blob` has no fixed text for YARA to search for, so
it lives in `wp-malware-php.yar` and is handed the list of PHP files only --
over a whole 1.1 GB site it ran for more than half an hour.

**A verdict must be capable of being negative.** The same scan summarised
those 48 findings as `suspicious 0`, because the findings loop sat on the
right-hand side of a pipe and its counters incremented in a subshell. A real
detection would have summarised as zero too. Related: `install-file` printed
`✔ Activated (verified)` for two plugins that were not active, because it
asked whether *anything* was active rather than whether *that* was. When a
check can only ever pass, it is decoration — and worse than nothing, because
it is read as evidence.

**Time-boxed access expires without anyone remembering.** "Let the developer
in for a couple of days" is a routine request with a routinely permanent
outcome, because removing the entry is a separate task nobody is assigned.
`wasp-temp-access.sh` schedules the revocation at the moment the grant is
made, as a cron entry the revoke path removes, and writes both admin
authorization layers (see 9.1) so an out-of-country contractor does not hit a
403 that looks like the grant failing.

## 9. The login path, layer by layer

The login-flow diagram in section 2 shows five gates before WordPress serves an
admin request. They are deliberately ordered cheapest-first, and each rests on a
different assumption failing, so defeating one does not defeat the next:

1. **nftables** drops a banned or out-of-CIDR source for zero cost — no PHP, no
   database. Under a distributed attack this is what keeps the box up.
2. **mod_remoteip** restores the real client IP, but only from the one proxy
   address declared trusted, so every IP-based decision below it is made on a
   value an attacker cannot forge per-request.
3. **The 8G firewall, GeoIP and wp-admin IP restriction** (still before PHP)
   reject scanners, disallowed countries, and admin access from unapproved
   networks. The 8G rules live in `.htaccess`; the GeoIP and IP-restriction
   gates are Apache `conf-enabled` fragments, and they interact in a way that
   is not obvious — see 9.1, which exists because getting it wrong silently
   disables the IP restriction entirely.
4. **The login guard** (`02-wpvm-login-guard.php`) throttles password guessing
   on the `authenticate` filter and removes WordPress's username-enumeration
   leak, and feeds every outcome to CrowdSec for banning at layer 1.
5. **MFA enforcement** (`03-wpvm-mfa-enforce.php`, optional) is the layer that
   assumes the password itself was phished or reused. It requires administrators
   to hold a *configured* second factor and gates every wp-admin request — not
   just the login moment — so a stale session or a survived cookie cannot walk
   past it. It closes the REST and application-password channels for unenrolled
   admins too, so the second factor cannot be bypassed by switching protocols.

The critical design property of layer 5 is that **enforcement is built around
recovery**: a grace window before blocking, backup codes as a valid factor,
email excluded for admins (it is the reset channel), and a console-only reset
for total loss. Enforcement without a recovery path is not a security control,
it is a way to lock yourself out of your own estate. The reset is safe to
document precisely because it needs hypervisor access, which is strictly more
than a WordPress login — see SUPPORT-RUNBOOK.md.

The plugin machinery itself is the WordPress core team's Two Factor plugin,
installed through `wp-plugins.sh` from the WordPress.org directory. The
enforcement lives in a separate mu-plugin so the plugin can update freely and so
the enforcement cannot be switched off from the admin panel an intruder would
reach first.

### 9.1 Why the two admin gates must be written together

Admin access is decided by **two** Apache authorization blocks in different
files, and they do not combine the way reading either one suggests:

| File | Block | Asserts |
|---|---|---|
| `wp-security.conf` | `<DirectoryMatch "…wp-admin">`, `<Files "wp-login.php">` | the IP allowlist |
| `geoip.conf` | `<Location />` | the country test, on **every** URL |

Apache applies configuration sections in a fixed order:

```
<Directory>  →  <DirectoryMatch>  →  <Files>  →  <Location>
```

`<Location>` is applied **last**. And `mod_authz_core`'s `AuthMerging`
defaults to `Off`, which means a later section's authorization logic
**replaces** an earlier section's rather than combining with it.

So a site-wide `<Location />` carrying `Require` directives silently discards
the wp-admin allowlist. That is not a hypothetical: it shipped, and on a live
client VM the admin IP restriction had never once been consulted. The only
surviving control was the country test — plus the RFC1918 exemptions inside
it, which granted access to anything presenting a private address with no
country check at all.

The failure has the worst possible shape. Testing from a disallowed country
returns 403, which reads as the restriction working. Only testing from an
**allowed country but a disallowed address** reveals it, and that is not the
test anyone thinks to run.

`wp-geoip-setup.sh` therefore emits `AuthMerging And` inside that block, and
`test-fail-closed.sh` fails if any generated `<Location>`/`<LocationMatch>`
carrying `Require` directives omits it.

Two consequences worth holding on to:

**Granting access means writing both files.** A contractor outside the
permitted country added only to the allowlist still gets a 403, and it looks
exactly like the grant failing. `wasp-temp-access.sh` writes both, which is
most of why it exists.

**The exemption lists are deliberately different.** The country block exempts
loopback, RFC1918 and `100.64.0.0/10` — CGNAT, where NetBird and Tailscale
live — because none of those have a country in GeoLite2 and would otherwise
be denied outright. That is permissive by design: it only satisfies the
country layer. The allowlist layer is where breadth actually grants admin,
and it should name specific addresses. `100.64.0.0/10` in the *allowlist*
means every peer on the overlay reaches wp-admin, which is rarely intended.

---

### 9.2 AppSec: the one inspection that runs before WordPress, and its price

AppSec is off unless `wasp-appsec.sh on` (or the installer) switched it on.
When it is on, the PHP forwarder runs first in every PHP request. It sends
the request to CrowdSec's AppSec listener: the method, URI, headers, the body
up to 128 KiB, and the client address mod_remoteip resolved. A 403 from the
listener ends the request there. The listener runs inside the CrowdSec
container (host network, port 7422), and one nftables rule (`wasp:appsec`)
admits only the WordPress container to it.

Three properties are deliberate:

- **Light rules only.** It loads virtual patches and generic rules in band.
  The OWASP CRS is not loaded, in band or out of band.
- **Fail-open by default.** A CrowdSec that is restarting must not take the
  site down. `--fail-closed` exists for sites that would rather be down.
- **A watchdog below the cap.** CrowdSec 1.8.x has an open report of AppSec
  memory growing without bound (crowdsecurity/crowdsec#4797). The container
  keeps its 512 MB cap, and `wasp-appsec.sh watchdog` restarts it at 448 MB
  rather than letting the kernel kill it mid-request. The restart and its
  reason are logged and reported to the Hive.

---

## 10. WASP Hive: watching a fleet without holding it

The fleet console is a separate Alpine VM. The arrows are the whole design.
Every connection between a site and the Hive is opened by the site, and none by
the Hive. It connects out for two optional things only: a read-only question to a Wazuh
manager, and the front pages of the sites your sites link to (`LINKCHECK`).

<!-- diagram:hive -->
<img src="docs/diagrams/hive.svg" alt="Many sites on one page. Each site sends its own report, over a connection it opens. New attacks follow every two minutes, and are kept for a year. The Hive compares each site with what it should be. Your team sees every site on one page. A site that goes quiet is shown as stale, not as healthy. It holds no key to any site: break in, and you still cannot change one." width="100%">

<details><summary>The same in words</summary>

1. Each site sends its own report, over a connection it opens.
2. New attacks follow every two minutes, and are kept for a year.
3. The Hive compares each site with what it should be.
4. Your team sees every site on one page.
5. A site that goes quiet is shown as stale, not as healthy.
6. It holds no key to any site: break in, and you still cannot change one.

</details>
<!-- /diagram -->

**What each part may conclude.** A report is the VM's account of itself.
`wasp-hive-report.sh` assembles it only from what the scheduled jobs already
recorded, plus a live health line and CrowdSec counts. The Hive treats the
report as data:

- it checks the shape;
- it takes the node name from the token, not the body;
- it renders every value as text.

Evidence that must not come from the VM is held by the Hive under a
reserved `_hive` key, which ingest strips from every report. At present that
is whether Wazuh sees an active agent. A compromised VM can still report
itself clean. Two signals it cannot fake from the inside are the Wazuh view
and a report that stops arriving (**stale** after 45 minutes).

**Why push.** A poller needs a credential for every VM it polls, and that
would make the Hive the one machine whose compromise reaches the whole
fleet. With push, the worst a compromised Hive can do is show wrong numbers.
See [docs/FLEET.md](docs/FLEET.md) for the principle and
[docs/HIVE.md](docs/HIVE.md) for the VM side (the Hive's own guide is in
WASP-Hive).

**How the report gets out.** The reporter runs on the VM host, so the
WordPress egress proxy (Squid) is not in the path. Under `RESTRICT_EGRESS=1`
the host's output chain already allows tcp/443. A Hive on another port gets
one rule, `wasp:hive`, added by `wasp-egress.sh hive set`. The rule is to
that address and port only, and is inserted above the egress list's final
drop. A name is resolved once and the address pinned (`curl --resolve`), so
the rule and the connection cannot disagree.
`wasp-fw-rule.sh` holds both runtime rules, this one and `wasp:appsec`:
applied live, persisted in `/etc/wp-install/wasp-rules.nft`, and checked
with `nft -c` before they are kept.

**Building the Hive.** Since 10.51 the Hive is its own project, WASP-Hive,
with its own repository, releases and Proxmox installer (until 10.50 it was a
role of this one). This repository keeps the VM side: the reporter, the
egress path and the join step at install. The reporter is tested end to end
against WASP-Hive's server (`test/test-hive-report.sh`, the same file in both
repositories).

**Why a pinned key.** The VMs and the Hive share a management VLAN, not a
public name. Pinning the Hive's public key on each VM authenticates the Hive
without a CA. A changed key is treated as an attack until shown otherwise:
the report is withheld and the mismatch is logged by name.

---

*Diagrams describe the system as built. If one disagrees with the code, the
code is right and the diagram is a bug — please report it.*

— **IronVeil Systems DevOps**

---

## 11. The code lock

WordPress runs every plugin as one user, and that user owns the site's files. One plugin with a
hole can therefore write into all the others, and what it leaves there outlives its own removal.
The lock mounts the site's code read-only into the running container (`wasp-code-lock.sh`, 10.78).
It is off until somebody switches it on, because a site with a plugin that rewrites its own files
has to be looked at first: `wasp-code-lock.sh check` says what it would miss.

<!-- diagram:lock -->
<img src="docs/diagrams/lock.svg" alt="The code lock. One plugin has a hole, and somebody uses it. Unlocked, it could write itself into every other plugin and stay. Locked, the site&#x27;s own code is read-only for it. Uploads stay writable, and Apache runs no PHP there. Your updates still work: they run apart, with no plugin loaded. The database stays open to it. That is what the scans and alerts watch." width="100%">

<details><summary>The same in words</summary>

1. One plugin has a hole, and somebody uses it.
2. Unlocked, it could write itself into every other plugin and stay.
3. Locked, the site's own code is read-only for it.
4. Uploads stay writable, and Apache runs no PHP there.
5. Your updates still work: they run apart, with no plugin loaded.
6. The database stays open to it. That is what the scans and alerts watch.

</details>
<!-- /diagram -->

Updates by WASP's own tools go through a separate container that may write and loads no plugin
or theme. What the lock does not stop is a hacked plugin that keeps running: it still has the
database. [How to use it](docs/reference/plugins-and-themes.md#locked-code-a-hacked-plugin-cannot-change-the-others).

---

## 12. The library: a paid plugin's way to a site

A server whose files every site installs is worth breaking into. So the Hive only stores the
file, and the site decides. The signature is made on a person's own computer, with a key neither
the Hive nor any site has, and each VM checks it against the public half it was given on its own
console. For a file without a signature somebody has to type its SHA-256.

<!-- diagram:library -->
<img src="docs/diagrams/library.svg" alt="A paid plugin&#x27;s way to a site. You download it from the vendor, and sign it on your own computer. The Hive takes it only with a new code from your authenticator. The site asks for it. The Hive cannot push anything to a site. The site checks your signature itself. Changed on the way, or on the Hive: refused. Then the malware rules, and only then is it installed." width="100%">

<details><summary>The same in words</summary>

1. You download it from the vendor, and sign it on your own computer.
2. The Hive takes it only with a new code from your authenticator.
3. The site asks for it. The Hive cannot push anything to a site.
4. The site checks your signature itself.
5. Changed on the way, or on the Hive: refused.
6. Then the malware rules, and only then is it installed.

</details>
<!-- /diagram -->

`wasp-library.sh` refuses an older version than the site has, a package whose folder is not the
name it was offered under, and one the malware rules match. The exchange is one step: if it stops
halfway or the site does not answer afterwards, what was live is live again.
