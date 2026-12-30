# Commands, files and jobs

*Part of the reference behind the [WASP manual](../manual/README.md).*

## The operator menu

Everything below is a command-line tool, and there are around twenty of them. You do not have to remember which flag does what — `wasp-menu.sh` is a task-grouped menu over all of them:

```sh
wasp-menu.sh          # or just: wasp-menu
```

The first screen says how the site is (answering, last backup, attackers blocked, disk) and asks **what you want to do**, in plain words: check it, help someone sign in, back up, update, something is wrong, is it safe, change the website, connections. After a check it says what the answer means. `f` finds any tool by a word, and `a`, **All tools**, has every option grouped as Health, Backup, Security, Updates, Import, Diagnostics, Testing, Users, Site options and Search engines.

![The first screen of the menu](../assets/screens/home.svg)

Every action **shows the exact command before it runs**, so it doubles as a cheat-sheet. Anything that changes something is marked `[!]` and needs the word `yes`; Enter leaves things as they are. For someone who has never used a server there is a [training chapter](../manual/17-training.md) that teaches the menu lesson by lesson.

**If you have never used it before**, press `g` on the first screen. It walks
you through what to check first on a new VM, in order, one step a screen: know
what you have, make recovery real, close the admin door, prove the perimeter,
look hard at a site you did not build, then the commission check. Each screen
says why the step matters and lists its checks. Press a check's letter to run
it there and then, and Enter for the next step. The result is kept and shown
against the check next time (`✔`, or `✗` with its exit code), so coming back
with `g` shows where the VM stands. Nothing runs until you pick it, and a check
marked `[!]` still asks for `yes`. The last screen counts what passed and
failed.

**For any individual option, type `?N`** — for example `?12` in the Security
menu. Every option has a card answering the same four questions in the same
order:

```
  WHAT IT DOES          what actually happens when you press it
  WHEN TO USE IT        and, often, when not to
  WHAT IT ASKS YOU      every prompt you will see, before you see it
  EXAMPLE               a worked example of a correct answer
```

So `?12` in Security tells you to `scp -O` the file to
`/var/lib/wasp-import/incoming/` first, what to type at the path prompt, and
that "does not verify" against published checksums is the *expected* answer
for a commercial plugin rather than a failure. Typing `?` on its own explains
what the whole menu is for and where to start in it.

The cards exist because what a new operator lacks is not arrow keys — it is
knowing which option to pick, what it will ask, and what a right answer looks
like. A test asserts every option has one, because a help system that covers
most options teaches people it is unreliable and they stop opening it.

It is deliberately plain: pure POSIX shell, no extra packages, and it works in the `qm terminal` console (where you cannot paste) exactly as it does over SSH. It is not a web interface — that would mean a listening service and a new attack surface, which is the opposite of what this VM is for. It launches the tools; it does not replace them, so anything the menu does you can still do by typing the command yourself.

### Commissioning a VM: one guided pass

The Testing section exists because validating a deployment is its own task that
otherwise spans six other menus. Its first entry runs the whole read-only suite
in the order that makes sense — does it work, is it hardened, can it recover:

```
wasp-menu → c
```

It runs health, full validation, the self-tests, egress enforcement, tooling
integrity, outstanding updates, the mail path and wp-cli reachability, then
prints a `PASS / FAIL / SKIP` tally. **It does not stop at the first failure** —
a commissioning pass should tell you everything that is wrong in one go, rather
than making you fix one thing and re-run to find the next. Nothing in it changes
the site.

When everything passes it deliberately does *not* declare the VM proven. It
tells you what is still owed:

- **The offsite restore drill** (option 13) — it needs your recovery key and
  pulls a real encrypted object, so it stays a separate, deliberate step. Until
  it has run **on this VM**, offsite recovery is an assumption rather than
  evidence. The mechanism is proven; your key, token and destination are not,
  until the drill says so. It prints an RTO — record it against the client's
  RPO target.
- **The MFA lockout test**, if enforcement is on — deliberately lock out a test
  admin and confirm the console recovery brings them back.

Those two are the tests whose failure actually costs a client their site, which
is why they are called out rather than buried.

## Automated Jobs

| Schedule (UTC) | Job | What it does |
|---|---|---|
| Every 5 min | `wp-cron-run.sh` | Runs `wp-cron.php` inside the container — replaces unreliable page-load-triggered WP-Cron |
| Hourly, at :17 | `logrotate` | Enforces the 50M size cap in practice (a once-daily check would let a spike grow a log to gigabytes first); rotates Apache logs (14-day retention), CrowdSec logs (7-day), and this script's own install/GeoIP/digest-pinning logs (8-week) |
| Daily, 02:00 | `wp-db-backup.sh` | Verified `mariadb-dump --all-databases` (incl. routines/events/triggers) → gzip, integrity-checked at every stage → `/root/wp-db-backups/`, 7-day retention |
| Daily, 03:00 | Alpine security updates | `wasp-host-scan.sh patch`: installs them, logs how many, emails if it fails two nights running |
| Daily, 05:20 | The VM under the site | `wasp-host-scan.sh --notify`: updates waiting, a kernel waiting for a restart, known flaws in Alpine, Podman and the running images. Emails what is new |
| Daily, 06:35 | The site from outside | `wasp-outside.sh`: what sites like web-check.xyz would say. [More](outside-check.md) |
| Weekly, Mon 06:25 | `security.txt` | Another year on its end date, when less than 60 days are left |
| Weekly, Sun 04:00 | `podman auto-update --dry-run` | Logged only — nothing is applied automatically |
| Weekly, Wed 06:00 | GeoLite2-Country refresh | Only scheduled if GeoIP filtering is enabled; credentials via `--netrc-file` |
| Weekly, Sat 05:00 | Lynis audit | Writes `/var/log/lynis-report.dat` — hardening index for compliance evidence |

---

## File and Directory Reference

| Path | Contents |
|---|---|
| `/root/.wp-credentials` | MariaDB root/WordPress passwords, table prefix (`chmod 600`) |
| `/root/.wp-admin-credentials` | The SSH admin account's `doas` password — only written when an SSH key was supplied (`chmod 600`) |
| `/etc/wordpress/env` | Env-file for the MariaDB container, including the root password (`chmod 600`) |
| `/etc/wordpress/wp.env` | Env-file for WordPress and wp-cli: the `WORDPRESS_*` values only, derived from `env` (`chmod 600`) |
| `/etc/wp-install/vars.sh` | Installer-time choices — slug, GeoIP, network mode, admin user, digest pinning — sourced by every management script |
| `/etc/wp-install/pinned.env` | Currently-pinned tag + digest per component; authoritative for `update.sh`; written atomically |
| `/etc/wp-install/.maxmind-netrc` | MaxMind credentials for `curl --netrc-file` (`chmod 600`) — never on a command line |
| `/etc/logrotate.d/wordpress-vm` | Log rotation rules for Apache logs, CrowdSec logs, and this script's own logs |
| `/home/wpuser/wp/html` | WordPress files (bind-mount, UID 33 / `www-data`) |
| `/home/wpuser/wp/html/wp-content/mu-plugins/00-wpvm-login-slug.php` | Must-use plugin that rewrites WordPress's own generated login links to the custom slug (only present if a slug was configured) |
| `/home/wpuser/wp/mysql` | MariaDB data directory (bind-mount, UID 999) |
| `/home/wpuser/wp/mysql-preupdate-snapshot` | Transient filesystem-level MariaDB snapshot, created during `update.sh db` and removed once the update is confirmed healthy |
| `/home/wpuser/wp/logs` | Apache access + `remoteip-debug` logs, read by CrowdSec |
| `/home/wpuser/wp/htaccess/.htaccess` | 8G Firewall + slug + author-enum rules, mounted read-write (read-only while the code is locked) |
| `/etc/wp-install/library.pub` | The key that packages from a WASP Hive must be signed with (`wasp-library.sh key`) |
| `/var/lib/wasp-library/` | The version each install from the Hive replaced, for `wasp-library.sh undo`; `versions`, the newest this VM had of each; `failed-…`, what was taken out again |
| `/etc/wp-install/code-lock` | Whether the site's code is locked, and which folders stay writable (`wasp-code-lock.sh`) |
| `/home/wpuser/wp/apache-conf/wp-security.conf` | Generated Apache security config |
| `/var/log/wp-install.log` | Full first-boot install log |
| `/var/log/wp-digest-pinning.log` | Exact pull/resolve errors for anything that fell back to tag-only |
| `/var/log/wp-geoip.log` | GeoIP (re)install log |
| `/var/log/lynis-report.dat`, `/var/log/lynis.log` | Weekly Lynis audit output |
| `/root/wp-db-backups/` | Daily gzipped, integrity-verified MariaDB dumps, 7-day retention (`chmod 700`) |

---

## Repository Structure

`install.sh` is a thin entry point. It sources `lib/*.sh` in numbered order to
build and inject the VM, and copies `payload/` onto the VM disk for the
in-VM installer to use on first boot. Nothing here is meant to be run out
of order or in isolation — each numbered file depends on variables and
functions earlier files set up, same as it would in one unsplit script.

Run standalone (the curl one-liner in [Quick Start](install.md#quick-start)) with no
`lib/`/`payload/` next to it, `install.sh` fetches them itself — a
GitHub-generated tarball of this repo, into a temp directory removed when
the run finishes. Run from a full clone, it finds them right next to itself
and skips that step. Either way this is what actually gets used:

```
.
├── install.sh                 # entry point — run this
├── lib/                       # host-side (runs on the Proxmox host), sourced in order
│   ├── 00-preflight.sh          # colors/logging, VMID lookup, the Alpine branch, cleanup trap
│   ├── 01-interactive-setup.sh  # every prompt (networking, SSH, firewall, GeoIP, ...)
│   ├── 02-image-and-disk.sh     # storage type + builds the Alpine disk image (alpine-image.sh)
│   ├── 03-dynamic-configs.sh    # builds nftables/Apache config blocks that need your answers baked in
│   ├── 04-nbd-mount-and-chroot.sh    # mounts the disk image, creates the admin account
│   ├── 05-ssh-and-network-inject.sh  # SSH hardening, credentials, nftables.nft, network config
│   ├── 06-vars-and-payload-inject.sh # vars.sh, stages payload/ onto the disk, first-boot launcher
│   ├── 07-vm-create-and-start.sh     # qm create/importdisk/start, waits for an IP, prints the summary
│   ├── alpine-image.sh          # builds the VM's disk image from Alpine's packages (10.43)
│   ├── logo.sh                  # the WASP seal and wordmark the installer opens with (10.48)
│   └── vendor/                  # alpine-make-vm-image, pinned and unchanged (see its README)
├── payload/                    # copied onto the VM disk; the in-VM installer reads from here
│   ├── install-wordpress.sh     # in-VM installer entry point (Stage 2 dispatcher)
│   ├── stages/                  # install-wordpress.sh's own numbered stages (01-10)
│   ├── bin/                     # update.sh, validate-wordpress.sh, wp-hardening.sh, and the rest
│   │                             #   of the day-2 tooling — see Day-2 Operations below
│   ├── templates/                # the 2 files needing install-time values, as __TOKEN__ templates
│   ├── init.d/, cron/, apache-conf/, php-conf/, mariadb-conf/,
│   │   apache-mods/, mu-plugins/, crowdsec/, etc/    # static config files, copied verbatim
├── test/
│   ├── test-wordpress-vm.sh     # integration test harness (see test/README.md)
│   └── README.md
├── .github/workflows/checks.yml # CI: the full suite, real WordPress in the production PHP images, Alpine, the release signature (never signs)
├── ARCHITECTURE.md             # the five subsystems; Mermaid diagrams: components, request flow, install, updates
├── INCIDENT-PLAYBOOK.md        # what to do when a scan finds something; RACI
├── MSP-RUNBOOK.md              # SLA, RTO/RPO, change control, decommissioning
├── CHANGELOG.md                # what changed and why, including this restructuring
├── TODO.md                     # status by evidence: proven on hardware, in tests, per client; open; not planned
├── docs/history/TODO-HISTORY.md # the TODO through 10.21: reviews, field findings, decisions, in order
├── LICENSE                     # MIT
└── README.md                   # this file
```

None of this changes what ends up on the VM — every path in
[File and Directory Reference](#file-and-directory-reference) below, every
prompt, and every default is identical to before the split. See
`CHANGELOG.md` if you want the mechanical details of how the split was
done and verified.

---

## Features

**Provisioning**
- Builds the VM's disk image from Alpine's package repositories (10.43) with the vendored [`alpine-make-vm-image`](../../lib/vendor/README.md): Alpine 3.25 by default (`WASP_ALPINE_BRANCH=v3.24` for one install builds the previous release), the `linux-lts` kernel, extlinux for BIOS boot, a serial console, ext4 at the VM's full disk size. Every package is verified against Alpine's signing keys as apk installs it; a refused one stops the build before any VM exists. See [The base image](install.md#the-base-image).
- Files are injected directly into the disk image via `qemu-nbd`; no cloud-init is installed.
- Two-stage first-boot installer, fully logged, idempotent enough to resume from `/var/lib/wp-install-stage` if the VM reboots mid-install.
- DHCP or static IPv4 addressing, chosen interactively; auto-detects the next free Proxmox VMID and the right disk options for your storage backend (`nfs`/`dir`/`btrfs`/block).
- Every CIDR/IP prompt (SSH, Web, `wp-admin` CIDR, the extra allowed IP, the reverse-proxy IP) is format-validated at input time, re-prompting on anything malformed, instead of letting a typo reach a security-critical config file.

**Runtime**
- Rootful Podman only — the rootless code path was deliberately removed (see [Known Limitations](limits-and-questions.md#known-limitations)).
- Every container runs `--cap-drop ALL` plus only the specific capabilities it needs, and `--security-opt no-new-privileges:true`.
- WP-Cron is disabled in favor of a real system cron job every 5 minutes — the standard fix for "WP-Cron only fires on page load."
- MariaDB's InnoDB buffer pool is capped (256M) so a busy site can't starve WordPress and CrowdSec of memory on a 4 GB VM.
- The host firewall explicitly permits container-to-gateway DNS (port 53) and DHCP on both container subnets — closing a real-world failure mode where WordPress could never resolve the `mariadb` hostname even though MariaDB itself was fully healthy.
- Podman's own container log files (stdout/stderr) are capped at 50 MB each via a `containers.conf.d` drop-in, independent of the Apache log rotation below — MariaDB and CrowdSec are both chatty on stdout and can otherwise grow unbounded in container storage.

**Security**
- nftables default-deny host firewall, generated with your CIDR choices baked in at install time and syntax-checked (`nft -c`) before it's ever loaded. A reload replaces WASP's own `table inet filter` in one transaction and leaves every other table alone: Podman's container networking and the CrowdSec bouncer's ban set (10.42; earlier files began with `flush ruleset`, which removed them too). Reload with `doas nft -f /etc/nftables.nft`, not `rc-service nftables restart`: stopping the service flushes every table.
- Apache-level IP restriction on `/wp-admin` and `wp-login.php`, independent of the network firewall and reverse-proxy-aware via `mod_remoteip`.
- Optional custom `/wp-admin` slug — and it's a real boundary, not a cosmetic one: the default `/wp-login.php` returns `403` unless the request actually came through the slug's rewrite, and a must-use plugin keeps WordPress's own generated login/logout/redirect URLs pointed at the slug so the feature can't lock you out of your own site.
- The [8G Firewall](https://perishablepress.com/8g-firewall/) v1.4 `.htaccess` ruleset (query-string, request-URI, user-agent, method, and referrer filtering), placed ahead of WordPress's own rewrite block.
- [CrowdSec](https://www.crowdsec.net/) with the `apache2`, `wordpress`, `linux`, `sshd` and `http-cve` collections reading the logs, enforced via a native nftables bouncer or upstream at the proxy. Optional **AppSec request inspection** (light ruleset; see [Request inspection](crowdsec.md#request-inspection-crowdsec-appsec-optional)). The `appsec-wordpress` rules are installed on every VM, but they inspect requests only when AppSec is on.
- Optional MaxMind GeoLite2 country allow/block-listing at the Apache module level, before PHP ever runs. Credentials are protected via a `--netrc-file`, never on a command line (see [GeoIP Country Filtering](install.md#geoip-country-filtering)).
- A dedicated non-root SSH admin account (`wheel` + `doas`); root SSH login is disabled unconditionally in the normal path.
- Kernel hardening sysctls (`kptr_restrict`, `dmesg_restrict`, `yama.ptrace_scope`, `unprivileged_bpf_disabled`, the `fs.protected_*` family, and more).
- SHA256 digest pinning for all three images, resolved via Skopeo manifest queries rather than full pulls, and validated as a single well-formed digest before use.
- [Trivy](https://github.com/aquasecurity/trivy) HIGH/CRITICAL CVE scanning gates every `update.sh` image swap. The fallback installer is fetched from a specific, audited commit hash rather than a mutable branch, and a scanner failure is reported distinctly from an actual CVE finding rather than the two being conflated.
- [Lynis](https://cisofy.com/lynis/) runs a weekly OS hardening audit for compliance evidence.
- A failed image or digest verification stops the install; nothing turns it into a warning.

**WordPress hardening**
- `DISALLOW_FILE_EDIT`, capped post revisions, minor-only auto-updates, tuned memory limits, `WP_DEBUG` off by default.
- A randomized `wp<6 hex chars>_` table prefix rather than the well-known `wp_` default.
- `wp-config.php`, `readme.html`, `license.txt`, and backup/dotfile patterns blocked at the Apache layer.
- PHP execution blocked inside `wp-content/uploads` — the single highest-impact rule against an uploaded webshell.
- `?author=N` user-enumeration blocked; `xmlrpc.php` blocked by default (toggle-able).
- Security headers via `mod_headers`: CSP, `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy`.

**Day-2 tooling**
- **`wp-mail.sh`** — outbound email status, live test send, reconfiguration, and diagnostics. See [Outbound Email](email.md#outbound-email).
- **`wasp-outside.sh`** — The site as an outside checker sees it: headers, certificate, `security.txt`, and the domain's DNS and mail records, with what to do about each. Runs daily; `check` asks now. [More](outside-check.md)
- **`wp-plugins.sh`** — WordPress-level update visibility: plugins, themes, and core. This covers a different layer than `update.sh`, and the difference matters. `update.sh` and Trivy cover the **container image** (OS packages, PHP, WordPress core). Plugins and themes live in the mounted `wp-content` volume, so an image update never touches them — and per Patchstack's *State of WordPress Security in 2026*, of the 11,334 vulnerabilities disclosed in 2025, roughly **91% were in plugins and 9% in themes, with about six in core**. `wp-plugins.sh status` shows what's out of date (including inactive plugins, whose code is still on disk and still reachable); a weekly cron reports pending updates via syslog. It **never auto-updates** — see [Known Limitations](limits-and-questions.md#known-limitations) for why that's deliberate. Runs the official `wordpress:cli` image, digest-pinned like the other three.
- `update.sh` — per-component updates, Trivy pre-scan, an exclusive lock, and a candidate/cutover pattern for WordPress so production never loses port 80 mid-update. `all` and `digest-check` now run every component regardless of an earlier one failing, and print a per-component OK/FAILED summary at the end instead of stopping silently partway through.
- `wp-hardening.sh` — toggle 8G Firewall / xmlrpc / uploads-PHP-execution / `WP_DEBUG`, callable remotely via `qm guest exec`.
- `validate-wordpress.sh` (also `wp-validate`) — live functional checks across every layer, scoped to one area with `--section`, with a concrete copy-paste remediation command attached to every failure.
- `wp-geoip-setup.sh` — a rerunnable, idempotent GeoIP (re)installer.
- `wp-db-backup.sh` — the daily MariaDB backup, verified end-to-end (raw dump → completion-marker check → gzip integrity check → rotate-only-on-success) instead of trusting a piped `gzip`'s own exit code.
- `wp-health-check.sh` / `mariadb-health-check.sh` — the real functional health checks that gate every install-time wait loop and every `update.sh` rollback decision, available as standalone scripts you can run by hand.
- Daily verified MariaDB backups (7-day retention), weekly `podman auto-update --dry-run`, weekly Lynis audit, hourly log rotation.

---

## Security Model

| Layer | Component | Enforces |
|---|---|---|
| L1 | nftables | Default-deny host firewall, syntax-checked before load; SSH/Web CIDR restriction; forward chain scoped to `wp-front`/`wp-db` only; explicit accepts for container-to-gateway DNS + DHCP |
| L2 | Apache | `ADMIN_CIDR`/extra-IP restriction on wp-admin & wp-login.php, a functionally-enforced custom slug (default path 403s, mu-plugin keeps WordPress's own links on the slug), 8G Firewall WAF, security headers, sensitive-file blocks |
| L3 | CrowdSec | Behavioral/signature banning — brute force, WAF-bypass CVEs, WordPress-specific attacks — enforced via an nftables bouncer |
| L4 | Podman | `--cap-drop ALL` + minimal capability grants, `no-new-privileges`, per-container network isolation, resource limits |
| L5 | Kernel | `rp_filter`, `syncookies`, `dmesg_restrict`, `ptrace_scope`, `fs.protected_*`, disabled unprivileged BPF, and more |
| L6 | SSH | Root login disabled, dedicated `wheel`+`doas` admin account, key-only auth when a key is supplied, restricted ciphers/KEX/MACs; post-quantum key exchange first (`mlkem768x25519-sha256`, then `sntrup761x25519`; curve25519 for clients with neither), on existing VMs from upgrade step 10.50 after `sshd -t` accepts it |

---
