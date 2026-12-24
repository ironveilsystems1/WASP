# WASP — status and open work

*As of 10.64 (2026-12-24).*

Everything WASP claims sits in one of three evidence categories. They are kept
apart because they are different promises: a mechanism proven once on hardware
is not proof that a given client's copy works, and a feature that passes its
tests has not yet met a real VM.

| Category | Means |
|---|---|
| **Proven on hardware** | Run on real Proxmox hosts and VMs, with the result recorded |
| **Proven in automated tests** | Passes `test/run-all-checks.sh` (host shell and BusyBox), not yet run on a real VM |
| **Awaiting client-environment validation** | Proven as a mechanism; each deployment must show it works with its own keys, network and accounts, and keep showing it |

Then what is open, and what was decided against, with the reason. The history
behind every entry (the reviews, field findings and decisions, in order) is
kept unchanged in [`docs/history/TODO-HISTORY.md`](docs/history/TODO-HISTORY.md).
What changed in each release is in [`CHANGELOG.md`](CHANGELOG.md).

## Proven on hardware

| Capability | Evidence |
|---|---|
| Signed releases: the signature is checked before any file is read, then every file against the signed manifest | In production since August 2026. A correct release verifies; a release with a file altered after signing is refused, naming the file. The 10.20 fleet upgrade (2026-11-15) verified on three VMs against each VM's pinned key |
| Encrypted offsite backup restores on another machine | `remote-restore-drill`, 2026-08-20: object pulled from Cloudflare R2, decrypted with the operator's age key, restored into a throwaway MariaDB, 12 tables verified, RTO 33 s for a 977 KB archive. Proves the mechanism; see the per-client drill below |
| WordPress image update: candidate, cutover, rollback | Cutover in both directions (6.9.4-php8.3 ↔ php8.4); rollback by fault injection (`test/vm-rollback-test.sh`): forced post-cutover failure, automatic restore, site healthy, nothing left behind |
| Tooling upgrade (`wasp-upgrade.sh`) | 2026-11-15: three VMs at 10.4, 10.10 and 10.14 brought to 10.20, each verified, planned, backed up, hooks run, tools matching the manifest after |
| A VM on 10.26 tooling upgraded by its own tool, root's crontab kept whole (10.48) | 2026-12-20, a client VM (built 10.4, tooling 10.26) upgraded from GitHub to the signed 10.48: the 10.48 step put back 23 shipped and 10 earlier cron lines, its doubled jobs once each; `validate-wordpress.sh` 59 pass, 2 expected warnings. `test/test-upgrade-from-old.sh` runs the same path from 10.26 in CI |
| A live site pulled from a shared host by a VM with egress filtering (10.50, 10.52) | 2026-12-21, a throwaway clone of a client VM on 10.51 pulled a client's live site (WordPress 7.2, PHP 8.2, 124 tables, 31,410 files, 1.1 GB) through the egress proxy: 5 parts plus the dump, every SHA-256 matching, the export deleted on the old host afterwards. The host's ModSecurity refused the first attempt; 10.52's fix got past it. `restore` staged and scanned it, and `apply` on 10.54 brought the site up. That import copied in a plugin backdoor its scan had named, which 10.55 fixed. Next: the same pull and import on a VM built with 10.56 |
| wp-admin through the reverse proxy from LAN and overlay addresses (`RemoteIPInternalProxy`, 10.15) | Fixed by hand on two field VMs before 10.15 shipped; on a third, provisioned at 10.4, the image's own `remoteip.conf` was masked by hand on 2026-11-15 and Apache confirmed loading one declaration (`apache2ctl -D DUMP_INCLUDES`) |
| Site import of a real compromised site | First real import in 10.11; what it found was fixed and is in `CHANGELOG.md` 10.11. The UpdraftPlus restore fixes in 10.16 came from a real import |
| Content spam found and removed with evidence | 2026-11-15, a client site: 8 links in 3 pages and 4 Elementor widgets removed by `wp-links.sh clean --links`, a spam title restored, 104 spam revisions and 6 IndexNow entries removed, evidence and a database backup saved first each time. The same run exposed the false spam count fixed in 10.23 |
| Login events reach CrowdSec | Field fault found 2026-08-20 (acquisition watched the wrong log file), fixed; `crowdsec-doctor` checks the file PHP writes is acquired |
| PHP patched against CVE-2026-109618 / 109619 | 2026-11-15: all three production VMs on PHP 8.4.27 with `session.upload_progress` off; `validate-wordpress.sh` checks both |
| A VM built from Alpine 3.25's packages (10.43–10.44) | 2026-12-12, a client site on tispve: the image built (73 packages) and booted under SeaBIOS, the guest agent answered in 5 s, Podman 6.2 and every container came up. The faults that install found (registries format, `/etc` modes, the clock sync, the service's rebuild, stage 10's checks, the import's false alarms) are 10.45's fixes, proven in tests and still to be seen on the next install |
| An UpdraftPlus import of a site with donations and forms | 2026-12-13, the same VM: five-part set, 20,042 files, prefix rewritten, the WPForms `.htaccess` and an installer-left `wp-config.php.pre-inject` quarantined, unused and closed plugins moved out, Contact Form 7 and TablePress updated through `wp-plugins.sh`. The spam "in content" was five Akismet-caught comments (10.45 now says so) |
| A VM built from the published release and tested end to end (10.60, with 10.61's fixes) | 2026-12-23, VM 950 on tispve, Proxmox 9.3, 24 other guests: `install.sh` from GitHub, no country filter. It found the faults in `CHANGELOG.md` 10.61. After them: `validate-wordpress.sh` 52 pass; `wasp-selftest.sh` 18/18 (backup restored, candidate account isolated); egress test and no direct route out of WordPress or MariaDB; login, xmlrpc, `.git`, uploads, traversal and XSS refused from outside, ports 22 and 80 only, SSH on mlkem768x25519; `early` chain present, `tls` not loaded, MPTCP off; a planted webshell found; all tables surviving a firewall reload and a CrowdSec ban reaching nftables |
| Updates on that VM | WordPress PHP 8.5 to 8.4 and back through the candidate, `test/vm-rollback-test.sh` in between, no container left behind; `wasp-host-scan.sh` in 17 s with findings; a Proxmox Backup Server backup with the database frozen for under a second; a reboot with every container back |
| Database password rotation | On that VM. The first left the site down; the cause was found (10.61) and, with a job deliberately holding the container, the fixed one changed the password with the site and CrowdSec up |
| 10.61 installed from GitHub, and 10.60 upgraded to it | 2026-12-24, VMs 951 and 950 on tispve. New VM, no country filter, a root password starting with `-`: all ten stages, every tool, all scheduled jobs, blocker supervised, Trivy database present, password not in the log. On it: backup, self-test, password rotation with a job holding the container, CrowdSec live ban, AppSec on, tested through the site, and off, temporary access granted and ended without a country filter, egress test, host scan. The upgrade: signature checked, two hand-edited tools refused until put back, blocker moved under supervision and restarted after a kill. The menu run on the VM, in colour |
| Every outside account, entered in the installer (10.62) | 2026-12-24, VM 952 on tispve. Mail: test message, test alert and real alerts (two-factor installed and switched on) in the inbox. MaxMind, US only: an American address 200; German, Chinese and Russian ones 403; the LAN 200. CrowdSec enrolled in the console, CTI lookup answered, Wordfence feed fetched. Off-site: database encrypted with a post-quantum age key (1,960 characters), sent to R2, fetched back, decrypted and restored, 12 tables, 16 s (with 10.63's fix). The Wordfence check: 144 s with 10.62, 21 s with 10.63, same output. Full check 63 passed, 1 warning, 0 failed |
| Two Wordfence tokens, and a Wazuh server (10.63) | 2026-12-24, VM 953 on tispve. Tokens typed in the installer: both feeds fetched in 4 s with no wait, the second by its own token; scan of both 38 s, 2.6 GB memory free. An old Contact Form 7 was found with its fixes. Wazuh 4.14.12, with outbound traffic restricted: agent connected through `siem-allow`; file changes, the vulnerable plugin, a refused wp-admin visit, a dropped connection and an event written 14 s after boot all arrived |

## Proven in automated tests, not yet on hardware

| Capability | Test | What would prove it on hardware |
|---|---|---|
| Two-factor enforcement and lockout recovery | `test/test-mfa-enforcement.php` | Lock a test administrator out deliberately and bring them back through the console |
| The CrowdSec key hidden during install (10.58) | `test/test-one-profile.sh`: the shipped code, watched by an account with no rights | The next install that is given a key: "CrowdSec enrolled", and `grep hidepid /proc/mounts` empty afterwards |
| The candidate's filtered view (10.57) | `test/test-candidate-view.sh` (real WordPress), `test/test-update-wp-e2e.sh` | One real `update.sh wp` on a VM: the "filtered view" line, and no `wp_cand_` database left |
| Candidate update runs on a SELECT-only database account | `wasp-selftest.sh candidate-isolation` | Run it on a VM and keep the output with the VM's records |
| CrowdSec AppSec request inspection (10.13) | `test/test-appsec.sh` | Proven through the site on 2026-12-24 (VM 951). Still: its memory recorded over a week; the upstream-LAPI key path, which has never run |
| WASP Hive: moved to its own repository, WASP-Hive, with its own installer (10.51) | Its tests went with it (server, link check, installer). Here: `test/test-hive-report.sh` runs this repository's reporter against a WASP-Hive checkout (`WASP_TEST_HIVE`), and WASP-Hive's CI runs the same file against public WASP | WASP-Hive's own TODO: its installer and `install-hive.sh` on a real Proxmox host and Alpine VM |
| `.wpress` archives in the 7.x format | `test/test-wpress-reader.php` (the plugin's 4.5 archiver and a third-party 7.x builder) | A real 7.x export |
| Getting someone back in: `wasp-users.sh` (passwords three ways, unlock, two-factor time and reset) (10.33) | `test/test-users-wordpress.sh` (real WordPress, the login guard and MFA enforcement mu-plugins, the Two Factor plugin) | On a field VM: a real locked-out client unlocked, a reset link received and used, a lost-phone reset and re-enrolment, behind the custom login slug |
| Backed up by Proxmox, each backup seen through the guest agent (10.33) | `test/test-offsite-hypervisor.sh` (the agent and its hook stood in), `test/test-hive-report.sh` | `wasp-offsite-backup.sh proxmox` on a field VM, a real PBS backup recorded by the hook (this needs qemu-ga to read `/etc/qemu/qemu-ga.conf` on Alpine, which is not yet proven on hardware), `verify` passing, and a late job caught |
| Search engines without an SEO plugin (10.39) | `test/test-seo-wordpress.sh` on real WordPress (each plugin's data stored as it stores it), `test/test-seo-tool.sh` (the redirect block served by a real Apache 2.4), Hive tests | On a field VM: `switch` on a real Yoast or Rank Math site with its listings watched for a month; the redirect block in the production image's Apache through NPMplus; the JSON-LD through Google's Rich Results Test; a hidden site emailed by the daily check |
| Site options: comments off, WebP, the maintenance page, Umami statistics (10.38) | `test/test-site-wordpress.sh` on real WordPress (PHP's web server, the real `wasp-site.sh`), `test/test-site-tool.sh` | On a VM: the 503 page through NPMplus and, where used, Cloudflare (which must not cache it); WebP from the production image's PHP; a real Umami server and Umami Cloud counting a visit with WASP's security header enforced; an import with comments, and an upgraded VM left unchanged |
| Downloads behind a form (10.37) | `test/test-downloads-wordpress.sh` on real WordPress (PHP's web server), `test/test-downloads-tool.sh` | A real site moved off Gravity Forms: `wp-downloads.sh check` getting 403 from Apache on a VM, the lead email through the relay, the download through NPMplus and, where used, Cloudflare |
| 10.36 versions: WordPress 7.2 on PHP 8.5, CrowdSec v1.8.3, Trivy v0.77.0 | PHP tests and real-WordPress tests on 7.2 under PHP 8.5.13; `test/test-trivy-refresh.sh`, `test/test-triage-core.sh` | A new VM built on 10.36 end to end (image pull, GeoIP rebuild on PHP 8.5, AppSec on CrowdSec v1.8.3); one existing VM moved with `update.sh upgrade` and `update.sh wp 7.2-php8.5-apache`; a Trivy refresh on a real VM |
| Where links to other sites lead now: `wp-links.sh destinations`, the Hive's `LINKCHECK` (10.34) | `test/test-link-destinations.sh` (DNS as BusyBox prints it, an intercepted resolver), WASP-Hive's `test-linkcheck.py` (DoH and RDAP in their documented shapes, pages from a real local server), `test/test-hive-report.sh` | A Hive with internet access checking a real fleet: real DoH and RDAP answers, a real parked and a real re-registered domain caught, and the family filter's test name blocked through a field site's firewall (a firewall that answers DNS itself must show "not usable"); 10.35: a real GoDaddy-held domain followed through expiry (hold, redemption, its registrar RDAP expiry) and a real auctioned one caught by its nameservers or registry change |
| Security events for a SIEM: one JSON line per event in `wasp-events.log`, update windows, alerts copied without the relay (10.31) | `test/test-siem-events.sh` (host shell and BusyBox), `test/test-siem-events.php`, and event checks in `test-login-guard.php`, `test-malware-accept.sh`, `test-vuln-scan.sh` and `test-import-separate-db.sh` | A field VM's events read by a real Wazuh agent and manager: `wasp-event.sh test` arriving, a real lockout with its `srcip`, and a plugin update's file changes matched to its `update` window |
| `wp-hardening.sh siem-allow`: tcp/1514-1515 to one manager address only (10.31) | `test/test-siem-events.sh` (nft stood in, the real `wasp-fw-rule.sh`) | On a field VM with `RESTRICT_EGRESS=1`: the agent connecting, and the same ports to any other address still dropped |
| Imports from two files, a files archive and a separate `.sql.gz` (10.30) | `test/test-import-separate-db.sh` (podman, wp-cli and the database stood in) | A real host's two-file export imported on a field VM, the site coming up with its content |
| Wordfence, login-hiding plugins and login limiters not imported (10.30) | `test/test-import-separate-db.sh` | An import of a site that ran them: the site and its login working, `active_plugins` without them, Wordfence's tables gone |
| Findings marked when CISA lists them as exploited in the wild, leading the scan, the daily mail, the weekly report and the Hive (10.29) | `test/test-vuln-scan.sh` (the list stood in), `test/test-hive-report.sh` | The real catalog downloaded on a field VM, and one real finding on it |
| Opener isolation and hotlink protection (10.29) | `test/test-headers.sh` (WASP's own header file, Apache and the live headers stood in), including the 10.29 upgrade step | The upgrade step on a field VM; a PayPal or Google sign-in popup still working with COOP on; an image on another domain refused with hotlink protection on |
| A release manifest that covers `hive/`, signed and checked by the release-signing tool (10.29; the tool and its test are kept with the key, not here) | `check-manifest-coverage.py` and the signature job on main here; the tool's own test (real minisign, a throwaway key) where it is kept | The 10.29 release signed with it, CI's signature job green, and `install-hive.sh` accepting it |
| Security-header exceptions for embeds, with a report-only mode (10.28) | `test/test-embeds.sh` (WASP's own header file, Apache and the live header stood in), `test/test-csp-report.php` | On a field VM whose footer map and reCAPTCHA were fixed by hand: `embeds status` adopts the edit, `embeds report` shows nothing blocked, and `validate-wordpress.sh` passes |
| Accepting a reviewed file in the malware scan (10.28) | `test/test-malware-accept.sh` (structural and YARA passes) | The first accepted file on a field VM, and the daily mail quiet until it changes |
| The vulnerability scan using an older answer when WPVulnerability is busy, refreshing at most 15 per run, and saying whether the update on offer fixes a finding (10.28) | `test/test-vuln-scan.sh` | A week of daily scans on a VM with 30+ plugins and no INCOMPLETE mail from a rate limit |
| HTTPS checked for both names, the chain and reachability (10.28) | `test/test-tls-check.sh` (a throwaway CA and real TLS on local ports) | The daily check on a field VM with `LOOPBACK_HOSTS`, and on one whose VLAN cannot reach the public address (`TLS_CHECK_ADDR`) |
| WordPress waits at boot until it could connect (10.28) | `test/test-boot-wait.sh`, including the upgrade step on an older service | A reboot of a field VM, with no "Error establishing a database connection" while MariaDB starts |
| Offsite copies recorded as the hypervisor's (10.28) | `test/test-offsite-hypervisor.sh` | A Proxmox-backed VM's next backups and weekly report |
| The site's mail through the client's own Microsoft 365 or SMTP server, WASP's alerts on the relay (10.27) | `test/test-mail-wordpress.sh` (real WordPress, two STARTTLS SMTP servers, Microsoft's endpoints stood in), `test/test-smtp-config.sh` | A client's real Microsoft 365 tenant: the app scoped to one mailbox, a form enquiry in their inbox and the mailbox's Sent Items, an alert still from the relay |
| `wasp-egress reconcile` adding a VM's missing egress on upgrade (10.26) | `test/test-egress-reconcile.sh`, `test/test-upgrade.sh` | The next upgrade of a field VM running Ultimate Addons for Elementor: `support.brainstormforce.com` added, its denials stop |
| `remoteip-fix` repairing a VM provisioned before 10.6 (10.21) | `test/test-remoteip-fix.sh` | The same repair ran by hand on a field VM; the tool's own run waits for the next such VM |
| A failed second factor with a correct password reaches CrowdSec | None: needs a real Two Factor plugin | Fail a second factor on a VM and look for the event |
| WASP's PHP checked on the PHP production runs (10.47): the real-WordPress CI job inside `wordpress:7.2-php8.5-apache`, `-php8.4-` and `-php8.3-`; every shipped PHP file and PHP test with all error levels on (`test/test-php-compat.sh`); every PHP deprecation, warning and notice raised during the WordPress tests recorded and checked | The whole suite under PHP 8.5.14 built from `php-src`, with the image's error settings and the recorder: nothing raised by WASP's code once seven reads of `$http_response_header` were changed; the checks shown to fail on a deprecation `php -l` passes, on that read inside a `php -r` block, and on a log line from a WASP file | Its first run in GitHub's job containers (the images' Debian packages, MariaDB started by the tests, the php8.3 tag) |
| The installer's seal (10.48) | `test/test-logo.sh`: drawn and plain, 256 and 24-bit colours, 79 columns | Seen in the Proxmox web shell (xterm.js) and over SSH |

## Awaiting client-environment validation

Each of these is proven as a mechanism. What has to be shown again, per client,
is that it works with that client's keys, accounts and network, so each is a
recurring item on `docs/WEEKLY-CHECKLIST.md` and the client's record, not a box
ticked once.

| Check | How | When |
|---|---|---|
| Post-quantum SSH on existing VMs (10.50) | The step checks with `sshd -t` and reloads | `test/test-ssh-kex.sh`; next: `ssh -v` from a current client to an upgraded VM shows `kex: algorithm: mlkem768x25519-sha256` |
| This client's offsite backups restore (their key, token and bucket) | `wasp-offsite-backup.sh remote-restore-drill` | Monthly |
| The newest local backup restores | `wasp-selftest.sh restore-test` | Weekly, from cron |
| WordPress cannot reach anything not on its allowlist, even round the proxy | `wasp-egress test` | At onboarding and after any allowlist change |
| Security alerts reach the operator | `wasp-alerts.sh test` | At onboarding and after any mail change |
| An outside heartbeat is configured, so a dead VM is noticed | `validate-wordpress.sh --check` | At onboarding |
| Every administrator is enrolled in two-factor | wp-admin → Users, each administrator's two-factor status (`validate-wordpress.sh` checks only that enforcement is on and working) | At onboarding, then monthly |
| Someone other than the operator could restore this client | `docs/KEY-CUSTODY.md`, filled in | At onboarding, then yearly |

## Open

| Item | Why it matters | State |
|---|---|---|
| Google Workspace through the Gmail API | SMTP with an app password works, but Google's servers change addresses and drift out of the firewall pin (the relay takes the mail meanwhile) | Considered: a service account with domain-wide delegation, over HTTPS like Microsoft 365 |
| What an update candidate can still read | 10.57 gives it a filtered view of the database; the docroot (with the salts) and a secret under an innocent name stay readable, it has production's way out, and a schema upgrade is not tested | An opt-in mode: a masked dump in a throwaway MariaDB on a network with no way out, which could also run the upgrade |
| AppSec watchdog margin | A workaround for crowdsecurity/crowdsec#4797 | CrowdSec 1.8.3 shipped (10.36 pins it). No commit from 1.8.1 to 1.8.3 names #4797; Coraza 3.8.0 (in 1.8.2) changes the engine the growth was traced to. Keep the watchdog until a week of CrowdSec memory on a busy 1.8.3 VM stays flat |
| Elementor pass of the real-WordPress test is manual | CI runs `test-links-wordpress.sh` without Elementor (19 cases; 20 with) | Run it with `WASP_TEST_ELEMENTOR` before a release that touches the content tools |
| Existing VMs on Alpine 3.24 need moving to 3.25 in place | 3.24's community repository (Podman, crun, skopeo, the firewall bouncer) lost support when 3.25 came out | 10.49: `wasp-os-upgrade.sh` (check, apply with a Proxmox snapshot as the way back, BoltDB migrated first, a check after the reboot), `test/test-os-upgrade.sh`; proven 2026-12-20 on a full clone of a 10.4-built client VM (3.25.1, kernel 7.3.10, Podman 6.2.1, after-reboot check ok, validate clean apart from the test's emptied crontab). Next: the client VM itself, after a snapshot; then the same move each May/June and November/December, with a Hive warning when a VM's branch has lost community support |
| The Trivy database pre-seed failed on the first 3.25 install | Image scans wait for the first refresh instead of running at install | 10.56 tries three times and logs the reason. Next: read `/var/log/wp-install.log` on the next install |
| The 10.45 fixes on a real install | The container rebuild, the backup-job question and the background first boot are proven against stand-ins | The next install, then `wp-rotate-secrets.sh db` on it (the rebuild path) and a first Proxmox backup seen by `wasp-offsite-backup.sh verify` |
| VMs older than 10.45 still carry the doubled backslash until upgraded | A database password rotation or a removed container takes the site down | The 10.45 upgrade step rewrites the service; until then, `doas grep -c 'htaccess:rw\\\\$' /etc/init.d/wp-container` (1 means affected) before rotating |
| The malware scan misses about three samples in ten | 53 of 76 WordPress infections from 2023 to 2026 and 135 of 184 other webshells found (10.59), none of them used to write a rule. 76 is few. The other layers are not measured | More recent WordPress infections to score against, kept unread; then the same for the database and structural checks |
| The proxy settings on a real NPM and NPMplus | `nginx-snippet` (10.59) is run in a real nginx laid out like each, not in the products themselves | Print and paste it on a live NPMplus, then the five checks it lists |
| No outside security audit, and one person publishes | The IronVeil Systems team works on WASP; one of them signs and posts each release. If that person is away, nothing can be released | A second person who can sign, with a key of their own; a review by someone outside the team, with a scope (the import, the update candidate and the egress boundary first) |
| VMs built without Squid | `validate-wordpress.sh` fails them from 10.58; the firewall rules that make it a boundary come from the installer | Rebuild and import. A way to add it to a running VM would need the rules made on the VM, and the site's own list first (`wasp-egress discovery` needs Squid) |
| Speed figures from a real VM | 10.58 measured on a test machine, without Apache, Squid or Podman | Run a scan and an import of known size on a WASP VM and record them beside the others in `docs/MEASUREMENTS.md` |

## Not planned

Decided, with the reason, so a "no" stays a decision rather than something that
fell off the list. The full reasoning for each is in the history file.

| Proposal | Decision |
|---|---|
| A `standard` or `lab` profile, or an install without Squid | Decided 2026-12-22. Two sets of behaviour meant every strict control had a lax twin, and a VM could not be told from one built the other way. `WASP_DEV_UNVERIFIED=1` is the only escape, and marks the VM for good |
| AIDE or Tripwire file integrity | Redundant here: core is compared with the pinned image, tooling with the signed manifest, content by the scanners. Host `/etc` and `/usr` change on every nightly `apk upgrade`. Reconsider if a client's regime names host FIM |
| A `lynis_extra=auditd+aide` profile flag | Adds a daemon to raise a score nothing reads. A client regime that names auditd is a documented deviation per client |
| LUKS inside the guest | Unattended boot needs the key present, so it protects only a stolen disk image. Proxmox storage-level encryption covers that without breaking reboots; offsite backups are already age-encrypted |
| An approval workflow for vulnerability exceptions | Belongs in the operator's own process. What WASP records makes an approval reviewable: written, digest-scoped, expiring, attributed, in an append-only log |
| `allow_url_fopen = Off` | Breaks many payment gateways and plugin APIs; `allow_url_include` is already off, and the egress allowlist is the stronger control |
| A full dump-and-restore copy for every candidate update, by default | Minutes per gigabyte on every update. As an opt-in mode it is an open item above |
| SMTP pinning that fails closed on DNS failure | Would silently break a client's password resets; it warns instead. Worth revisiting for `production` |
| Enforcing two-factor after the Two Factor plugin is removed | Would lock every administrator out of a working site; enforcement steps aside and warns |
| Rootless Podman everywhere | Tried and removed in v7-6d for reliability. A hybrid root and rootless design is being planned separately; this entry changes if it lands |
