# WordPress VM — Integration Test Harness

`test-wordpress-vm.sh` runs on the **Proxmox VE host** and asserts, end-to-end, that a provisioned WordPress VM actually works — the runtime-only class of failure that `dash -n` and `bash -n` cannot see. Four of the v7-16 round's seven bugs were exactly that: they passed every syntax check and only surfaced on real hardware. This harness runs the thing and checks the results.

## Two test suites, different jobs

This repository has two independent test entry points, and it is worth knowing
which does what:

- **`test/run-all-checks.sh`** — static and unit checks that need no VM. It runs
  `bash -n`/`sh -n` across every script, the auto-discovered `check-*.py` suite
  (each of which self-tests against its own fixture — including
  `check-menu-entries.py`, which verifies every `wasp-menu` entry maps to a tool
  that exists and a subcommand that tool actually accepts), and — when PHP is present
  — `php -l` on every mu-plugin, the .wpress suites (`test-wpress-reader.php` and
  `test-wpress-import.sh`), `test/test-mfa-enforcement.php`, the harness for the
  MFA decision and the wall (scope, enrollment, grace maths, sessions), and
  `test/test-login-guard.php`, which drives the lockout through a filter chain
  shaped like core's. `test/test-import-findings.sh` builds archives shaped
  like a real cPanel export and like the true positives (a Duplicator package,
  a webshell in uploads, a webshell named `index.php`) and asserts what
  `inspect`, `extract` and `scan` say about each, and that `apply` keeps the
  named files out. `test/test-threats.sh` drives the detection helper, the
  scanner's new checks and `remediate` end to end — plan, refusal without
  `--apply`, quarantine with paths kept, plugin reinstall with the original put
  back on failure, and account locking limited to privileged accounts and
  never a batch. `test/test-egress-temporary.sh` proves nothing temporary on
  the egress allowlist outlives an hour, with no one running a command.
  `test/test-mail-wordpress.sh` proves, on real WordPress, that WASP's alerts
  take the operator relay and the site's mail the client's server (Microsoft
  365 through Graph, or SMTP), and that a failing client path still delivers
  through the relay. It needs the same WASP_TEST_WP and WASP_TEST_WPCLI.
  `test/test-egress-reconcile.sh` proves an upgrade adds the egress WordPress
  and the commercial plugins installed on the VM need, and only adds: nothing
  for an uninstalled plugin, never what `deny` removed, never a parent beside
  a narrower entry, written in place.
  `test/test-embeds.sh` drives `wp-hardening.sh embeds` against WASP's own
  header file, with Apache and the live header stood in, under the host shell
  and BusyBox: both header lines rewritten together and in place, a refused
  configtest restored, a hand edit adopted, report-only mode, and the report
  grouping what browsers blocked; `test/test-csp-report.php` covers the
  mu-plugin that receives those reports (both report formats, nothing logged
  that a visitor sent beyond the blocked host and the page's path, the hourly
  ceiling). `test/test-malware-accept.sh` runs the real scanner: an accepted
  file is shown and not counted, one changed byte reports it again, a copy
  under another name and a scan of another tree are not accepted.
  `test/test-tls-check.sh` makes a throwaway CA and serves real TLS on local
  ports: a good chain on both names, a missing intermediate, a certificate
  without www, one expiring, a site that does not answer, and the address
  taken from DNS rather than the hosts file. `test/test-offsite-hypervisor.sh`
  covers recording offsite copies as the hypervisor's, and the weekly report.
  `test/test-boot-wait.sh` covers `mariadb-health-check.sh --wait` and the
  service that runs it at boot, new and as the 10.28 upgrade step rewrites an
  older one.
  `test/test-headers.sh` drives `wp-hardening.sh headers` and the 10.29
  upgrade step against WASP's own header file under the host shell and
  BusyBox: the managed block placed, rewritten in place and checked live, each
  setting adding exactly its lines, a refused configtest or damaged block
  changing nothing, and `embeds` and `headers` leaving each other's lines
  alone. `test/check-no-signing-tool.py` fails if the release-signing tool,
  which stays with the key, is anywhere in the repository. The CISA exploited
  list is covered in `test/test-vuln-scan.sh`.
  `test/test-users-wordpress.sh` runs `wasp-users.sh` against a real
  WordPress with WASP's login guard and MFA enforcement mu-plugins and, with
  `WASP_TEST_TWOFACTOR`, the real Two Factor plugin (10.33). It checks the
  result in the database: a temporary password that really signs in and ends
  the sessions; a reset link WordPress accepts; the reset email, and the
  offer of a link when it cannot send; lockouts cleared by the login guard's
  own keys, found from its log lines; the setup time from now; and a lost-device
  reset that leaves the enforcement plugin agreeing there is no factor. It also
  checks that a name containing PHP is treated as a name, and that on a terminal
  a wrong login typed back changes nothing.
  Two Factor 0.17.0 needs WordPress 7.0 or later: point `WASP_TEST_WP` at a
  7.x checkout (CI clones 7.2); given an older one, the test says so.
  `test/test-downloads-wordpress.sh` (10.37) runs the contact handler's
  downloads in real WordPress served by PHP's web server: the lead email, the
  signed link and the file it serves, every way of changing the link, the
  file-name rules even with a valid signature, the folder's .htaccess, the
  honeypot, both rate limits, the lead email off or failing, the `return`
  path, and the plain enquiry as before. PHP's web server ignores .htaccess,
  so that Apache refuses a direct request is `wp-downloads.sh check`'s job,
  covered by `test/test-downloads-tool.sh` (host shell and BusyBox).
  `test/test-alpine-image.sh` (10.43) checks the disk image `install.sh`
  now builds from Alpine's packages: the options `lib/alpine-image.sh`
  passes the vendored `alpine-make-vm-image` (qcow2 at the VM's size, the
  branch, an HTTPS mirror, linux-lts, BIOS, a serial console, the packages),
  `lib/02` against a stand-in tool (a failed build stops with the log's end
  and leaves no image), a bad branch never reaching the tool, `lib/04`
  reading the exact release from the image, and the vendored file matching
  its recorded sha256. Since 10.44 it also checks that the builder gets
  WASP's own copy of Alpine's keys (and that copy matches the script's), that
  only tested branches and `https://` mirrors pass, the build record written
  from a stand-in image root, and that the exit handler deletes a left work
  image. `test/ci-boot-alpine-image.sh` is CI's `base-image` job, not part of
  this suite: it needs root, the network, nbd, QEMU and ssh. It builds the
  real image with the same functions, writes the build record, boots it on
  the hardware Proxmox gives a WASP VM (i440fx with SeaBIOS, virtio-scsi,
  virtio NIC, serial console) to a login on linux-lts, then logs in over SSH
  and checks the release, the services, and that the record lists exactly
  what apk has installed.
  `test/test-firewall-reload.sh` (10.42) loads the ruleset `lib/03`
  generates, for a WordPress VM and for a Hive, into a private network
  namespace (`unshare -n`) that already holds stand-ins for Podman's
  (netavark), iptables-nft's and the CrowdSec bouncer's tables, reloads it,
  and checks those tables and the bouncer's ban survive and WASP's own rules
  are replaced rather than doubled. It also shows the old `flush ruleset`
  file removing them, and runs the 10.42 upgrade step on old files (host
  shell and BusyBox): rewritten, the previous file kept, 0600 kept, a second
  run a no-op, a result `nft -c` refuses put back. Skipped without root,
  nft and a network namespace.
  `test/test-wp-run.sh` (10.45) checks `wasp-wp-run.sh`, the one definition
  of the WordPress container: the mounts for the stock image, a proxy, the
  GeoIP image and GeoIP's files beside the stock image; `--no-ip`; podman's
  failure shown and returned. It renders the service stage 07 writes and runs
  its `start()` against a stand-in podman, then does the same with the 10.44
  service as a proxied GeoIP VM had it (`test/fixtures/wp-container-10.44.service`):
  the old one fails as the field did and reports success, the 10.45 upgrade
  step rewrites it, and the result creates the container with every mount
  and tells OpenRC when podman fails. The same step moves an installer-left
  `wp-config.php.pre-inject` out of the web root and rewrites a v1
  `registries.conf`. It fails if any other script grows its own
  `podman run --name wordpress`.
  `test/test-field-fixes.sh` (10.45) runs the first-boot launcher with a
  stand-in installer (it returns at once, holds a lock, does not start twice,
  does not start after the install), extracts the banner's address logic and
  runs it against a stand-in `ip`, sets up alerts with a relay login on the
  site's own domain and elsewhere, and checks the bounded clock sync and
  stage 10's port and bouncer checks.
  `test/test-proxmox-backup.sh` (10.45) reads backup jobs from a stand-in
  `pvesh` holding them as Proxmox VE returns them, adds a VM and reads the job
  back, leaves "every VM", pool and excluded jobs alone and says so, maps
  schedules to how late a backup may be, and runs the installer's question
  with scripted answers and presets. Needs Perl with JSON::PP, as every
  Proxmox host has.
  `test/test-update-wp-e2e.sh` (10.41) runs the real `update.sh wp`, from its
  own command line through the candidate, both health checks and the cutover,
  inside a private mount namespace (`unshare -m`) so the system paths it uses
  are scratch copies. MariaDB, `wp-health-check.sh`, PHP and the shell (host,
  then BusyBox) are real; podman is a small state machine whose `exec` runs
  the container's command here with that container's environment, and whose
  candidate reaches MariaDB from a different address than production's
  container. It covers the good path and every way the candidate's read-only
  account can fail closed, a failed candidate, Ctrl-C, TERM, `kill -9` of the
  update and of its parent, a drop that cannot be confirmed, the daily sweep,
  and the override. It needs root, `unshare`, `mariadbd` and PHP with mysqli;
  it changes nothing outside its own temporary directory.
  `test/test-seo-wordpress.sh` (10.39) runs `11-wasp-seo.php` in real
  WordPress with pretty permalinks (PHP's web server and a router stand in for
  Apache's rewrite), with what Yoast, Rank Math, All in One SEO and SEOPress
  store put there their way: carried titles and descriptions with their
  placeholders, escaping, sharing tags, JSON-LD parsed back, noindex and the
  sitemap, attachment and old-sitemap redirects, the editor's box and its
  save, nothing while an SEO plugin is active, `switch` and the redirect
  import, and the check. `test/test-seo-tool.sh` covers `wasp-seo.sh` under
  the host shell and BusyBox and, where apache2 is installed, serves the
  generated redirect block through a real Apache inside a virtual host.
  `test/test-starter-wordpress.sh` (10.86) installs WordPress the way a new VM
  does, with only WASP Starter there, and checks the welcome page, all ten
  designs, who may preview and choose one, what stays out of search engines,
  the pages and menu of a design, the federal tax dates, the contact form block with this and another theme, the fallback, and
  `wp-plugins.sh shipped-themes`.
  `test/test-zap.sh` (10.87) puts such a site behind WASP's own Apache header
  file and has ZAP walk it, passive scan only. High, or a Medium that
  `test/zap-accepted.txt` does not explain, fails; `test/zap-verdict.py` decides,
  and is tested first. The scan is then run without the security header and must
  fail. In CI in a job of its own; by hand with `WASP_TEST_ZAP=<unpacked ZAP>`.
  `test/test-site-wordpress.sh` (10.38) runs `10-wasp-site.php` in real
  WordPress, its settings written by the real `wasp-site.sh`: comments off
  (the post, the form, `wp-comments-post.php`, the comment feed, pingbacks,
  editor support; the comment still in the database, and back with comments
  on), WebP uploads (JPEG and PNG shown as WebP with WebP copies, the
  original kept, smaller; JPEG again when off), the maintenance page (503,
  `Retry-After`, escaped message, nothing loaded from elsewhere, login, REST
  and admin-post open, a signed-in editor seeing the site, preview for
  editors only) and the Umami tag (on public pages, not for editors unless
  asked, nothing printed from a hand-edited setting). It needs php-gd.
  `test/test-site-tool.sh` covers the tool itself under the host shell and
  BusyBox, with the security-header tool stood in. Set
  `WASP_TEST_KEEP_PAGE=<file>` to keep the maintenance page and look at it.
  `test/test-triage-core.sh` checks `wasp-triage.sh`'s WordPress floor as a
  version comparison (10.36: the list it replaced called 7.2 vulnerable).
  `test/test-trivy-refresh.sh` drives `update.sh`'s Trivy install with the
  download stood in: an older copy WASP installed is replaced and verified, a
  failed refresh keeps the working copy, apk's copy is left alone, and the
  10.36 upgrade hook moves the version and its anchor together.
  **PHP 8.5 (10.47).** Production images run PHP 8.5 from 10.36. CI's
  real-WordPress job runs inside the WordPress image itself
  (`wordpress:7.2-php8.5-apache`, the tag a VM pulls), and again in the
  php8.4 and php8.3 images: 8.4 is what VMs built before 10.36 keep until
  `update.sh wp` moves them. `test/test-php-compat.sh` lints every PHP file a
  release ships and runs every PHP test (`test/*.php`) with all error levels
  on, and fails on any deprecation, warning or notice from WASP's own code;
  `php -l` alone passes a file that is deprecated but still parses.
  It also lints the PHP inside the shell scripts (`php -r`, `wp eval`, the
  PHP heredoc), which `test/extract-embedded-php.py` cuts out: that is where
  the first 8.5 deprecation was, a plain read of `$http_response_header`,
  which 8.5 reports while compiling, before `error_reporting(0)` inside the
  block runs. `WASP_TEST_PHP_EXPECT=8.5` fails a run that got another PHP.
  CI also records every deprecation, warning and notice raised while the
  real-WordPress tests run: `test/php-error-recorder.php`, loaded with
  `auto_prepend_file` from an ini file in the PHP's own scan directory (so a
  process started with `env -i` loads it too), writes them to the file named
  by the ini value `wasp_ci.error_log` and changes nothing else; moving PHP's
  `error_log` instead took away the output several tests read.
  `test-php-compat.sh --log FILE` checks the file: WASP's files, `php -r`
  code and code its tools pass to `wp eval` fail it, WordPress's and
  wp-cli's own are listed and counted. To do the same locally, put a PHP 8.5
  first on `PATH` (built from `php-src`, tag `php-8.5.14`, or the php-builder
  project's Ubuntu build), give it the CI's three ini lines (and, to match
  the image, its `error-logging.ini` settings), and run `test/run-all-checks.sh`
  (10.47: all passed on PHP 8.5.14, nothing raised by WASP's code once the
  seven reads were changed).
  `test/test-link-destinations.sh` drives `wp-links.sh destinations` (10.34)
  under the host shell and BusyBox with the content scanner, `nslookup` (as
  BusyBox prints it) and the Hive's verdicts stood in: adult and malware told
  apart, a domain that no longer exists, a firewall answering DNS itself
  reported as "not usable" and never as clean, a parking or sale service's
  nameservers (10.35: the path a registrar's own auction takes), the finding's
  page, words, date and fix, one SIEM event per new domain, the weekly mail, and `clean --links`
  vouching for flagged domains only. The Hive side of the link check is tested
  in WASP-Hive (`test-linkcheck.py`) since 10.51.
  `test/test-menu-guided.py` drives the real `wasp-menu.sh` on a
  pseudo-terminal against stand-in tools, under the host shell and BusyBox:
  `g` opens the first step, a letter runs that check's command, the result is
  recorded and shown (passed, or failed with its exit code), a declined `[!]`
  check neither runs nor records, an unknown letter says so, and Enter walks
  every step to the summary (10.32).
  `test/test-siem-events.sh` checks the security event log a SIEM reads
  (10.31), under the host shell and BusyBox: `wasp-event.sh` writing one valid
  JSON object per line from hostile input (quotes, newlines, escape codes,
  long and multibyte values), `srcip` only ever an address, reserved fields
  that an extra field cannot overwrite, and never failing its caller;
  `wp-notify.sh` copying every alert with no relay configured, severity by
  tag; `wp-hardening.sh siem-allow` opening 1514-1515 to one address only
  through the real `wasp-fw-rule.sh`, refusing networks, names and loopback,
  `siem-deny` and `siem-status`, and each change recorded with its result;
  and `wp-plugins.sh update-plugins` bracketed by start and end events that
  name each version change, a failed update included.
  `test/test-siem-events.php` does the same for the WordPress half
  (`09-wasp-events.php`) and checks `07-wasp-alerts.php` copies every change,
  emailed or not. The lockout event is checked in `test-login-guard.php`,
  malware and acceptance events in `test-malware-accept.sh`, exploited
  findings in `test-vuln-scan.sh`, and the import window in
  `test-import-separate-db.sh`.
  `test/test-import-separate-db.sh` drives the real `wp-import.sh` with a
  host-style `site.tar.gz` and `site.sql.gz`, under the host shell and
  BusyBox: `add-db`, `restore --db`, pairing the two in the inbox, the
  archive's own dump set aside, the refusals (a tar as the dump, a gzip that
  is not SQL, a missing file), and Wordfence, WPS Hide Login and Limit Login
  Attempts set aside, kept out of `active_plugins` and, for Wordfence, its
  tables dropped; `--keep-plugin` keeps one.
  `test/test-notify.sh` runs the real `--passwordeval` command against a real
  `smtp.ini`, so it checks the password the relay would actually receive.
  `test/test-hive-report.sh` runs the real VM reporter against the real WASP
  Hive server over pinned TLS: a re-keyed Hive, a rotated token, and one VM
  posing as another. Since 10.51 the server is in the WASP-Hive repository:
  set `WASP_TEST_HIVE=<a WASP-Hive checkout>`, or the test says SKIPPED
  (WASP-Hive's CI runs the same file against public WASP). It needs `python3`,
  `openssl`, `curl` and `jq`. `test/test-appsec.sh` runs the real AppSec
  forwarder (PHP's built-in server) against a stand-in AppSec listener, and
  drives `wasp-fw-rule.sh` and the `wasp-appsec.sh` watchdog and rollback
  with stubs; it needs `php` with the curl extension.
  `test/test-updraft-import.sh` takes a realistic multi-part UpdraftPlus set
  through `restore` and checks the clean-up afterwards.
  `test/test-remoteip-fix.sh` runs `wp-hardening.sh remoteip-fix` against files
  shaped like a 10.14 VM, under the host shell and under BusyBox: the rewrite
  keeps each file's inode (they are bind-mounted), a failed configtest restores
  both byte for byte, and a range or an unexpected declaration is refused.
  `test/test-alerts.sh` covers the security alerts: `test/test-alerts.php`
  drives the 07-wasp-alerts.php mu-plugin against a stand-in WordPress (every
  event class, one email per request, the hourly ceiling, no secret in any
  email, no header injection), and the shell half drives `wasp-alerts.sh`
  settings and its three watches. `test/test-smtp-config.sh` proves
  `wp-rotate-secrets.sh smtp` really stores the password and `wp-mail.sh
  doctor` reports the SMTP mu-plugin and override plugins truthfully.
  `test/test-malware-scan.sh` runs the real scanner and rules: core files
  identical to the pinned image and chance `<?=` bytes in images are not
  findings, while a modified core file and `<?php` in an image still are.
  `test/test-verify-integrity.sh` builds a VM-shaped tree from the checkout and
  checks the tooling integrity check reports clean when clean and names each
  kind of change.
  `test/test-links.sh` covers `wp-links.sh`: `test/test-links.php` drives
  the content scanner with fixtures shaped like a real spam import (and the
  legitimate content that must not be flagged), and the shell half crawls a
  real local web server, checking from its request log which paths were never
  requested. `test/test-links-clean.php` runs `wp-links.sh clean`'s cleaner
  against a stand-in WordPress: only named widgets, titles and posts that also
  test as spam change, posts go to the Trash, clean revisions stay.
  `test/test-upgrade.sh` builds a VM filesystem at an older release and runs
  `wasp-upgrade.sh` against it: refused releases (unsigned, wrong key, changed
  after signing, unlisted files, `../` paths), the plan, an edited tool
  blocking it, the mu-plugins keeping the VM's own settings, cron reconciled,
  a second run changing nothing, and rollback restoring exactly what was there.
  `test/test-upgrade-from-old.sh` (10.48) upgrades a VM laid out as an OLD
  release's installer left it, with that VM's own upgrade tool, which is what
  runs in the field. `WASP_TEST_FROM` names the old release tree (SKIPPED
  without it); CI takes 10.26 from the repository's history (commit e2b900f),
  so it needs a full clone. It found the emptied crontab (10.48).
  `test/test-logo.sh` (10.48) checks the installer's seal: the plain title
  wherever it cannot be drawn, 256 and 24-bit colours, 79 columns, the links.
  `test/check-awk-two-file.py` (10.48) refuses awk's `NR == FNR` idiom.
  `test/test-os-upgrade.sh` (10.49) runs `wasp-os-upgrade.sh` against
  stand-ins for apk, Podman, OpenRC and nft: check changing nothing, the
  repositories rewritten (comments, blanks and an edge line kept, an unknown
  line refused), the order (cron and the site stopped, WordPress before
  MariaDB, BoltDB migrated before apk), every failure path, and the check after
  the reboot. `test/test-pve-notes.sh` (10.49) runs the printed Proxmox notes
  command against stand-ins for pvesh and qm with the host's perl.
  `test/test-transfer-wordpress.sh` (10.50) runs the WASP Site Transfer plugin
  on REAL WordPress and MariaDB and pulls it with the real `wp-import.sh`:
  short steps and small parts, files and dump compared with the source, the
  refusals, the resume and the clean-up (needs WASP_TEST_WP, WASP_TEST_WPCLI,
  mariadbd, jq). `test/check-transfer-zip.py` keeps the plugin's zip equal to
  its source. `test/test-ssh-kex.sh` and `test/test-schema1.sh` (10.50) check
  the post-quantum SSH step and the refusal of Schema 1 image manifests.
  `test/test-php-floor.sh` and `test/test-trivy-gate.sh` (10.49) check the PHP
  warnings in `validate-wordpress.sh` and that `update.sh` asks for an
  exception only for HIGH/CRITICAL findings with a fix released.
  `test/test-links-wordpress.sh` runs the scan and `clean --links` against
  REAL WordPress and MariaDB, seeded the way each builder and theme stores
  spam (classic, blocks, Divi, WPBakery, Beaver, Elementor, a site-editor
  footer, the Customizer, a widget, a menu); with `WASP_TEST_ELEMENTOR` it
  goes through Elementor's own save. It needs `WASP_TEST_WP` (a WordPress
  checkout) and `WASP_TEST_WPCLI` (wp-cli.phar), and says SKIPPED without them:
  run it before every release that touches the content tools.
  `test/test-links-wordpress.sh` checks that the scan's count of spam revisions
  equals what `clean --revisions` would delete (they once used two tests).
  `test/check-busybox-compat.py` fails on GNU-only forms that break quietly on
  Alpine: relative dates for `date`/`touch`, and regex repeat counts over 255.
  The local BusyBox pass cannot see these when that BusyBox is built against
  glibc; the Alpine CI job can.
  `test/check-subsystem-map.py` fails when a shipped component is in no
  subsystem of ARCHITECTURE.md's map, in two, or no longer ships.
  The same suite runs in CI (`.github/workflows/checks.yml`) on every push:
  on Ubuntu as root with BusyBox, in an Alpine container, and against real
  WordPress 6.9.12 without Elementor; the Elementor pass stays a manual step.
  `test/test-remoteip-fix.sh` also covers a VM provisioned before 10.6: the
  image's own remoteip.conf live and no mask in wp-run-extra.env (found on a
  10.4 VM upgraded to 10.20).
  `test/check-tool-self-edit.py` fails when a script edits a signed tool in
  place (GeoIP setup's old edit of update.sh blocked every GeoIP VM's upgrade).
  `test/check-upgrade-map.py` fails when a stage installs a file the upgrade
  map does not cover, or a tool no stage installs.
  The suite finishes with
  `test/test-busybox-run.sh`, which runs the import and scan tools with BusyBox
  applets in place of GNU tools, as they run on the VM. That run is required: without BusyBox the suite fails, because
  a skipped run is how two critical import bugs passed every test here. Install
  busybox-static or set `BUSYBOX=/path/to/busybox`. Run this on every change; it
  is fast and catches the class of bug that has repeatedly bitten this project.
- **`test/test-wordpress-vm.sh`** (documented below) — the integration harness
  that runs against a real provisioned VM and checks live behaviour.

The rest of this document describes the integration harness.

## Requirements

- Runs on the Proxmox VE host (needs `qm`).
- `jq` on the host (`apt install jq`) — it parses `qm guest exec` output. The harness refuses to run without it.
- The VM's QEMU guest agent, which the provisioning script installs. All core checks go through `qm guest exec` (runs as root in the guest); no SSH or VM network reachability is needed for the core suite.

## Quick start

Run these from the repository root (so `install.sh`'s sibling `lib/` and
`payload/` directories are where it expects them).

Test a VM you have already provisioned (the common case):

```sh
./test/test-wordpress-vm.sh --target 900
```

The default suite is **non-destructive except for one operation**: it runs the real backup script (section 7), which creates a backup archive, reads the database, and applies the backup's own rotation policy. That is a state-changing operation and it runs in *every* mode. Use a maintenance window if that matters on a live VM.

Add the rollback-safety check, which *does* trigger a (failing) update attempt — throwaway VMs only:

```sh
./test/test-wordpress-vm.sh --target 900 --destructive
```

`--destructive` adds only the bad-update rollback test (section 8). It does **not** control the backup check, which always runs.

Write machine-readable results as well (now includes a metadata block — see below):

```sh
./test/test-wordpress-vm.sh --target 900 --json results.json
```

Treat skipped checks as failure, for use as a release gate:

```sh
./test/test-wordpress-vm.sh --target 900 --strict
```

Provision a fresh VM, then test it, then tear it down:

```sh
./test/test-wordpress-vm.sh --emit-answers-template > answers.txt   # then edit it
./test/test-wordpress-vm.sh --provision --script ./install.sh \
                       --answers answers.txt --vmid 900
```

**Exit code:** `0` all passed (skips allowed unless `--strict`), `1` one or more failed (or, under `--strict`, any skipped), `2` harness/usage error — including a requested `--json` file that could not be written.

## What it checks

Each assertion maps to a specific past bug or a v8 feature, so a regression in any of them turns the suite red. **Every normal assertion now requires the guest command to succeed before its output is judged** — a command that fails to run can no longer pass by producing empty output.

1. **Install completed & containers up** — the `wp-install.done` marker exists, all three containers run, and the install log is free of the v7-16 bug-70 command-substitution spray.
2. **Container DNS** — the WordPress container resolves `mariadb` through aardvark-dns, and the nftables input chain contains the *four specific* DNS accepts (both backend subnets, udp **and** tcp) rather than merely four matching lines. The direct regression test for the v7-15 field-critical fix.
3. **WordPress HTTP health** — the health checker is run once; its **exit status** is the primary verdict, and the output is then checked for a real HTTP status (not `none`, the v7-16 BusyBox-wget fix) and a working DB query.
4. **Validator correctness** — digest pinning isn't falsely reported as `0/3`, and a configured wp-admin restriction isn't falsely reported missing (the two v7-16 false-failure fixes).
5. **Helper accessibility** — doas is configured for `wheel`, the admin account is in `wheel`, the helper runs as the unprivileged admin (the v7-16 doas fix), and a non-interactive `doas -n` elevation probe confirms the elevation path (SKIP if the policy requires a password, which is a valid choice).
6. **Update & version features (v8)** — `update.sh status` runs; version discovery is captured once and reported honestly (SKIP if the registry was unreachable, rather than passing on the report shell); and the firewall service dependency is checked in the OpenRC `depend()` block specifically — `need nftables` under production (and *not* a bare `use`), `use nftables` under standard.
7. **Backup integrity** — a backup runs, exists, passes `gzip -t`, and carries the dump completion marker. (Structural integrity of the archive — not a full restore; see limitations.)
8. **Rollback safety** (`--destructive`) — a nonexistent update target must **exit non-zero** (be rejected), production is left running on its original image, no orphaned `wordpress-old`/`wordpress-candidate` container remains, and the update lock is released. The invalid target is derived from the VM's current variant, so it does not rot.
9. **Outbound email configuration** — verifies the relay is configured, the credential file is `0400`/uid 33 and lives outside the web root, the SMTP mu-plugin is installed, its mount is read-only, and the nftables submission rate limit is in the live ruleset. Deliberately does **not** send a live message: every other check is contained to the VM, and a real email leaves it. Use `wp-mail.sh test <addr>` for that, deliberately. Skips cleanly when no relay is configured.

10. **wpadmin SSH + doas** (optional, `--ssh-host`) — verifies elevation over a real SSH session, with the key file validated.

   On host-key trust, stated precisely: `ssh-keyscan` is **unauthenticated discovery**, not verification — it learns whatever key answers on the network, which is exactly the path an attacker would need to control for this to matter. So the scanned key is cross-checked against the host keys reported by the guest through `qm guest exec`, which travels over QEMU's guest-agent channel rather than the network. On a match, the connection uses `StrictHostKeyChecking=yes` against a `known_hosts` containing only that verified key. On a mismatch, or if the agent can't be reached, this section is **skipped** rather than run over an unverified key — pass `--allow-unverified-sshid` to accept plain network TOFU anyway, which is reasonable for a throwaway lab VM and is not a production trust path.

## JSON output

With `--json`, results are written **atomically** (temp file in the target directory, then rename) and a failure to write is fatal (exit 2) — a requested evidence file never silently disappears. The document includes a `metadata` object: start/finish timestamps, VMID, deployment profile, mode flags, `sha256` of the harness, Alpine/Podman versions, and the three image digests — enough to tie a passing report to a specific build. A symlink or non-regular target path is refused. Install-timeout failures also write a JSON record before exiting.

`provisioner_sha256` identifies the exact provisioning code that ran. Since the provisioner is no longer one file, this now covers `install.sh` plus every file under its sibling `lib/` and `payload/` directories (hashed by path *relative* to `install.sh`, so it's identical across clones regardless of where the repo was checked out) — `provisioner_layout` records which mode was used (`install.sh+lib+payload`, or `single-file` if `--script` was pointed at a standalone script with no `lib/`/`payload/` siblings).

## Note: `scan-heredocs.py` has been retired

Earlier revisions shipped a companion static check, `scan-heredocs.py`: the
provisioning script used to write `install-wordpress.sh` as one large
heredoc, which in turn wrote eight helper scripts, all *also* as heredocs.
A helper body that had to be literal but was left with an unquoted
delimiter would have its `$(...)`/backticks execute at build time instead
of staying literal for the helper to interpret later — the exact shape of
two shipped bugs the scanner's own docstring cited, which `bash -n` cannot
see.

That failure mode required a heredoc whose body was destined to become an
executable script file. This repository no longer has any of those: every
helper script that used to be generated that way is now a real file under
`payload/`, copied into place rather than regenerated from a heredoc (see
`CHANGELOG.md`). With the pattern gone, the scanner has nothing left to
check, so it was removed rather than kept as a tool that can only ever
report "no errors." A useful side effect of the split: `bash -n`/`sh -n`
against each small file in `lib/`, `payload/stages/`, and `payload/bin/`
now catches far more than it could against one 8,694-line file, since a
syntax error in what's now a 100-300 line file no longer hides inside
thousands of surrounding lines. The functional checks below remain the
runtime gate this static checking can't replace.

## Honest limitations

- It needs a real Proxmox host and a real (or provisionable) VM. There is no substitute environment — that is the point.
- `--provision` feeds the *interactive* provisioning script an answers file on stdin, so the answer order must match the current prompt sequence. The template is now comment-free on its value lines (an inline `# ...` after a value would be sent to the installer verbatim); still, run the installer once interactively to learn the exact remaining prompts and adjust.
- **Backup integrity is structural, not a restore test.** It proves the archive is complete and decompresses with the dump marker — not that the SQL restores, or that users/grants/routines/triggers come back. A true restore test needs a disposable MariaDB container to load into; that is deferred.
- The rollback assertion proves a bad target fails *safely* and leaves no half-swapped state — not the full candidate-health-then-cutover-then-rollback path, which needs a purpose-built image that pulls but fails validation from a test registry. Deferred.
- The `--ssh-host` doas check still records a SKIP (not a FAIL) when elevation would need a password or auth otherwise fails, because ssh's merged output cannot cleanly separate an expected password-required policy from a genuine auth failure. Treat a SKIP here as "verify the operator path manually," or gate the whole run with `--strict`.

## Looking at a site from outside

`outside-check.py` is not part of the suite: it is pointed at a real site, from a
workstation, by someone who runs that site.

    python3 test/outside-check.py https://site.example --authorized
    python3 test/outside-check.py https://test.example --connect 192.0.2.10 --insecure --authorized

It asks plain questions and changes nothing. CrowdSec may still ban the address
it comes from. `test-outside-check.sh` runs it against a tight and a leaky
stand-in. `test-candidate-view.sh` and `test-import-critical-paths.sh` (10.57)
cover the update candidate's view of the database and backdoors in each format.
