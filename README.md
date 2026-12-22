<div align="center">
  <img src="docs/wasp-seal.svg" alt="IronVeil Systems — WASP" width="200">

  **Secure · Harden · Protect · Monitor**

  *Hardened WordPress provisioning for Proxmox VE.*
</div>

# WASP — WordPress Alpine Security Platform

A small, git-cloneable repository (`install.sh` plus `lib/` and `payload/`) that turns a bare Proxmox VE host into a fully provisioned, network-segmented WordPress VM — Alpine Linux, rootful Podman, MariaDB, and CrowdSec — with layered firewalling, SHA256 image digest pinning, optional GeoIP filtering, structurally-verified automated backups (see [Known Limitations](#known-limitations) for exactly what "verified" covers), and a full day-2 update/rollback/self-diagnosis toolchain baked in.

> **"~91% of WordPress vulnerabilities live in plugins — where most hardening never looks. This one does."**
> — IronVeil Systems DevOps *(figure: Patchstack, State of WordPress Security in 2026)*

No Ansible, no Terraform, no cloud-init dependency, nothing beyond what a Proxmox host already has. Answer around 16 interactive prompts and roughly 15 minutes later — most of it unattended — you have a WordPress site sitting behind its own firewall, intrusion-prevention engine, vulnerability scanner, and nightly database backups that are integrity-checked on creation.

A note on how to read that sentence, and this README generally: "integrity-checked" means each backup's dump completion marker and gzip archive are verified before old backups are rotated — it does **not** mean that backup has been test-restored, or that a copy exists off this VM. Both are separate mechanisms: a weekly restore test into a throwaway database, and encrypted offsite copies with a restore drill (proven on real hardware on 2026-08-20). Neither says anything about *your* VM until it has run there with your key and destination (`TODO.md`, "Awaiting client-environment validation"). The same care applies elsewhere: the WordPress update "candidate" is isolated at the HTTP and filesystem level and reaches the database only through a temporary read-only account bound to its own address, on a filtered view without password hashes, sessions, form entries or orders (10.57), and if that cannot be made the update stops; it can still read the site's files; CrowdSec provides firewall-level enforcement of ban decisions, not WAF request inspection; and rootful containers are contained primarily by the VM boundary rather than by the container runtime. Each of those is spelled out where it comes up below.

| | |
|---|---|
| **Host** | Proxmox VE (anything with `qm`, `pvesm`, `pvesh`) |
| **Guest OS** | Alpine Linux 3.25, built for each VM from Alpine's own signed packages (10.43; [The base image](#the-base-image)). `WASP_ALPINE_BRANCH=v3.24` builds the previous release for one install |
| **Container runtime** | Podman, **rootful only** |
| **Stack** | WordPress `7.2-php8.5-apache` · MariaDB `11.4` · CrowdSec `v1.8.3` · Trivy `v0.77.0` |
| **Default sizing** | 2 vCPU · 4096 MB RAM · 20G disk (edit `CORES`/`RAM`/`DISK` in `lib/00-preflight.sh` to change) |
| **Networking** | Two segmented Podman networks — `wp-front` (egress + published port) and `wp-db` (`--internal`, no egress) |
| **Deployment profile** | `production` — the only one. Verification failures are fatal; Squid, MFA, egress filtering and a resolvable relay are all required |
| **Setup time** | ~15 minutes, mostly unattended after the prompts |
| **CLI flags** | None — `install.sh` itself is fully interactive (the management scripts it installs are not — see [Day-2 Operations](#day-2-operations)) |

---

## Credits

WASP is a provisioner: most of what it installs is other people's work. Every component, feed and service it uses is credited in [NOTICE.md](NOTICE.md), with licences.

One deserves naming here: the **8G Firewall** by **Jeff Starr** ([Perishable Press](https://perishablepress.com/8g-firewall/)) is the only third-party source embedded directly in this repository, because it has to exist before WordPress serves its first request.

## Why I built this

I kept standing up WordPress for people and watching the same three failures, in the same order:

1. **A plugin was four versions behind** and something walked in through it. Nobody was looking at plugins — the host was patched, the container was scanned, and the actual door was wide open.
2. **The "backup" was an empty file.** It had been running nightly for a year. Nobody had ever restored one, and the cron job had been failing silently since the second week.
3. **An update broke the site**, at a bad hour, with no way back except a snapshot somebody hoped existed.

Every one-click installer I tried solved *"get WordPress running."* None of them solved *"still be running, still be yours, in six months."*

So this one is opinionated about the boring things, because the boring things are what actually fail: the database shouldn't be reachable from anywhere, an update should have to prove itself on a throwaway container before it touches production, and a backup nobody has checked is not a backup.

It's also honest about where it stops. Every control here states its own limits at the prompt, not buried in documentation — because a control you over-trust is worse than one whose edges you know. If a setting is noise reduction rather than a boundary, it says so before you rely on it.

— **IronVeil Systems DevOps**

---

## Table of Contents

- [Why I built this](#why-i-built-this)
- [Naming and versions](#naming-and-versions)
- [Before you use this](#before-you-use-this)
- [What This Is](#what-this-is)
- [Planning the network before you build](#planning-the-network-before-you-build)
- [Managing a fleet, and WASP Hive](#managing-a-fleet)
- [Stack design: WASP + NPMplus + OPNsense](docs/STACK-DESIGN.md)
- [Request inspection: CrowdSec AppSec (optional)](#request-inspection-crowdsec-appsec-optional)
- [Egress control (Squid)](#egress-control-squid)
- [Checking the whole VM](#checking-the-whole-vm-at-once)
- [Alerts](#alerts)
- [Security alerts](#security-alerts)
- [Choosing a DNS resolver](#choosing-a-dns-resolver)
- [The operator menu](#the-operator-menu)
- [File integrity: WordPress checksums](#file-integrity-wordpress-checksums)
- [Username privacy and slow-drip attacks](#username-privacy-and-slow-drip-attacks)
- [Contact forms](#contact-forms)
- [Site options: comments, WebP, a maintenance page, statistics](#site-options-comments-webp-a-maintenance-page-statistics-1038)
- [Search engines without an SEO plugin](#search-engines-without-an-seo-plugin-1039)
- [PHP process-execution functions](#php-process-execution-functions)
- [Commercial themes and plugins](#commercial-themes-and-plugins)
- [Capturing a session for review](#capturing-a-session-for-review)
- [Testing it from the outside](#testing-it-from-the-outside)
- [Multiple SSH keys](#multiple-ssh-keys)
- [Rotating credentials](#rotating-credentials)
- [Monitoring from outside](#monitoring-from-outside)
- [If you are locked out](#if-you-are-locked-out)
- [Knowing it is still there](#knowing-it-is-still-there)
- [Threat Intelligence](#threat-intelligence-crowdsec-cti)
- [Incident Playbook](INCIDENT-PLAYBOOK.md), the [support runbook](SUPPORT-RUNBOOK.md)
- [MSP Runbook](MSP-RUNBOOK.md)
- [Signing a release](docs/SIGNING.md)
- [Security events for a SIEM](#security-events-for-a-siem), and the full contract: [docs/SIEM.md](docs/SIEM.md)
- [Fetching a site from someone else's hosting](docs/IMPORT-FETCH.md)
- [Import design](docs/IMPORT-DESIGN.md)
- [Fleet management](docs/FLEET.md)
- [Architecture Diagrams](ARCHITECTURE.md)
- [Repository Structure](#repository-structure)
- [Architecture](#architecture)
- [Features](#features)
- [Requirements](#requirements)
- [Quick Start](#quick-start)
  - [Verifying what you run](#verifying-what-you-run)
- [Login Protection](#login-protection)
  - [Two-factor authentication for administrators](#two-factor-authentication-for-administrators)
- [Plugin Vulnerability Scanning](#plugin-vulnerability-scanning)
- [Verifying What You Run](#verifying-what-you-run-minisign)
- [Vulnerability Exceptions](#vulnerability-exceptions)
- [Behind a reverse proxy](#behind-a-reverse-proxy) — **read this before fronting a site**
  - [The enforcement gap](#the-enforcement-gap)
  - [Never-ban lists behind a proxy](#never-ban-lists-and-why-they-matter-more-behind-a-proxy)
  - [The trusted proxy must be exactly one address](#the-trusted-proxy-must-be-exactly-one-address)
  - [Reaching wp-admin through the proxy](#reaching-wp-admin-through-the-proxy)
  - [WP-Cron and the loopback path](#wp-cron-and-the-loopback-path)
  - [Rolling out a fleet](#rolling-out-a-fleet)
- [Split-horizon DNS (Technitium)](#split-horizon-dns-technitium--so-lan-clients-get-a-real-ip)
- [Nginx Proxy Manager settings](#nginx-proxy-manager--recommended-configuration)
- [Off-VM Backup](#off-vm-backup)
  - [Creating the encryption key](#creating-the-encryption-key)
- [Self-Test](#self-test-proving-the-guarantees-hold)
- [Upgrading WASP on a VM](#upgrading-wasp-on-a-vm)
- [Spam links and broken links](#spam-links-and-broken-links)
- [Malware & Integrity Scanning](#malware--integrity-scanning)
- [Outbound Firewall (optional, host-service layer)](#outbound-firewall-optional-host-service-layer)
- [Outbound Email](#outbound-email)
- [WordPress Site Address](#wordpress-site-address)
- [Interactive Setup Walkthrough](#interactive-setup-walkthrough)
- [What Gets Created](#what-gets-created)
- [Security Model](#security-model)
- [Day-2 Operations](#day-2-operations)
- [GeoIP Country Filtering](#geoip-country-filtering)
- [SHA256 Digest Pinning](#sha256-digest-pinning)
- [Deployment Profiles](#deployment-profiles)
- [Automated Jobs](#automated-jobs)
- [File and Directory Reference](#file-and-directory-reference)
- [FAQ](#faq)
- [Troubleshooting](#troubleshooting)
- [Known Limitations](#known-limitations)
- [Changelog Highlights](#changelog-highlights)
- [Credits](#credits)
- [License](#license)

---

## Naming and versions

The project is **WASP** — WordPress Alpine Security Platform. It was previously
`alpine-vm-wordpress`; GitHub redirects the old repository name indefinitely, so
existing clones keep working, but new installs should use the current URL rather
than rely on a redirect that is a courtesy and not a guarantee.

**There is one version number.** `WASP_RELEASE` and `WASP_VERSION` carry the
same value — currently `10.57` — and both exist only because the codebase
references each. It appears in the install banner and in
`/etc/wp-install/vars.sh`, and it is what you quote on a change ticket.

There used to be two: a release plus a date build stamp like `2026.08.13n`, on
the argument that a single number cannot say *which* 10.2 a VM is running. That
argument was mine, it was reasonable, and it lost to reality — the build stamp
read `2026.08.x` through most of September, because nothing verified it and
nobody reads a build stamp closely enough to notice. An identifier that is
silently wrong is worse than one carrying less information: it looks precise, it
gets quoted in tickets, and the error propagates.

If a build stamp is wanted again, it should be generated rather than typed.

## Before you use this

This runs in production, but it is worth being honest about what that means.

**Who it is built for.** An MSP running a small number of client WordPress sites
on Proxmox, where one person does the installs and knows the stack. That is the
context every design decision was made in: prompts assume you understand the
trade being offered, and the tooling assumes an operator rather than an
automated pipeline.

**Current state.** In use across roughly a dozen client sites, after two months of development and 96 deploy-test-diagnose cycles on real hardware — see [docs/VALIDATION.md](docs/VALIDATION.md) for what that testing found and what remains unproven. Admin MFA,
egress filtering, checksum verification, core updates and local restore are all
proven on real hardware — including **off-site restore**, demonstrated end to
end on 2026-08-20: an encrypted object pulled from object storage, decrypted
with the recovery key, restored into an isolated database and verified
non-empty, with a measured RTO of 33 seconds. Run the drill yourself on YOUR
deployment before depending on it; the claim here is that the mechanism works,
not that your key and destination do. The `CHANGELOG.md` is deliberately a
post-mortem log rather than a feature list — if you want to know how much of
this was learned the hard way, read it.

**What you are taking on.** This is a security-first provisioner, which means it
says no to things. Under `DEPLOYMENT_PROFILE=production` it disables plugin
installs from wp-admin, blocks PHP shell functions, restricts egress to an
allowlist, and refuses to complete an install whose signature does not verify.
Every one of those has a documented toggle and a stated reason. If you want a
platform that gets out of your way, this is the wrong one.

**Read `TODO.md` before deciding.** It sorts every capability by the evidence
behind it: proven on hardware, proven in automated tests only, or proven as a
mechanism that each deployment must show again with its own keys. Then it lists
what is not done, including things that will be visible to you — a brief
database error on the first reboot, for one. Nothing there is hidden, and a stale entry claiming a gap that is actually
closed is treated as a defect in its own right.

**No support commitment.** It is MIT-licensed and public because it may be
useful, not because there is a support contract behind it. Issues and patches
are welcome; a response is not guaranteed.

## What This Is

Run `install.sh` on a Proxmox VE host as root. It will:

1. **Ask you a series of prompts** — VM sizing lives in `lib/00-preflight.sh` as variables (not a prompt); networking, SSH access, firewall CIDRs (format-validated, re-prompting on a bad value), a custom `wp-admin` URL, CrowdSec enrolment, GeoIP filtering, image-digest pinning, and a deployment profile are all configured interactively.
2. **Build the VM's disk image** from Alpine's own package repositories (Alpine 3.25 by default), with every package checked against Alpine's signing keys as it is installed (10.43; see [The base image](#the-base-image)).
3. **Inject a two-stage installer** straight into the disk image via `qemu-nbd` — no cloud-init involved (none is installed).
4. **Create and start the VM** in Proxmox, then wait for it to come up and report its IP.
5. **Let the VM finish provisioning itself** on first boot:
   - *Stage 1* — expand the root filesystem if needed, apply Alpine updates, and check the kernel is `linux-lts` (a built image already is, so no reboot; an older VM switches and reboots once).
   - *Stage 2* — install Podman, create the two segmented container networks, stand up MariaDB → WordPress → CrowdSec, generate a syntax-checked nftables ruleset, configure hourly log rotation, install Trivy and Lynis, write out the `update.sh` / `wp-hardening.sh` / `validate-wordpress.sh` / `wp-db-backup.sh` management scripts, and run a full post-install validation suite.

Everything is logged to `/var/log/wp-install.log` on the guest, viewable in real time via `qm terminal <VMID>`.

### The base image

Since 10.43, `install.sh` builds each VM's disk instead of downloading Alpine's
prebuilt cloud image. Alpine published no x86_64 BIOS cloud image after 3.24.1
(3.24.4 and 3.25 boot with Limine only), so earlier releases could only start
VMs on 3.24, and 3.24's community repository, where Podman, crun, skopeo and the
CrowdSec firewall bouncer live, stopped getting fixes when 3.25 came out.

The build uses [`alpine-make-vm-image`](lib/vendor/README.md), Alpine's own tool,
kept in `lib/vendor/` at a pinned commit and covered by the signed manifest, so
nothing is fetched and run as a script at install time. `lib/alpine-image.sh`
holds the one set of options install.sh and CI both use:

| | |
|---|---|
| Release | Alpine 3.25 (`WASP_ALPINE_BRANCH` overrides it for one install) |
| Kernel | `linux-lts`, so first boot does not need to switch kernels and reboot |
| Boot | extlinux, BIOS (Proxmox's default SeaBIOS); serial console on ttyS0 |
| Disk | ext4 written straight to the disk at the VM's full size, no partition table |
| Added packages | openssh, chrony, qemu-guest-agent, doas, e2fsprogs, busybox-openrc, ca-certificates |
| Not included | cloud-init (WASP never used it) |

**What is verified.** apk checks every package against Alpine's signing keys as
it installs it: the keys in `lib/vendor/alpine-keys/`, passed to the builder
explicitly so a build host's own `/etc/apk/keys` is never used (10.44). On a Proxmox host,
which has no apk, the script first downloads a static apk from Alpine's GitLab
and checks it against the SHA-256 pinned in the script. Before 10.43 the image
was checked against a SHA-512 downloaded from the same server as the image.

**What the host needs.** `qemu-img`, `qemu-nbd`, `rsync`, `sfdisk` and
`mkfs.ext4`, all on a stock Proxmox host and checked before anything is built,
and HTTPS to `dl-cdn.alpinelinux.org` (needed before 10.43 too) and
`gitlab.alpinelinux.org` (the static apk). A build takes a minute or two; a
failed one stops before any VM is created and shows the end of its log.

**What is accepted as an override (10.44).** `WASP_ALPINE_BRANCH` must name a
release WASP has been tested on (3.25 or 3.24); the mirror still serves older
branches that no longer get fixes, and they are refused. `WASP_ALPINE_MIRROR`
must be an `https://` URL: signatures stop altered packages, and HTTPS also
stops anyone on the path serving an older, still validly signed index.

**Verified is not reproducible.** Signatures prove each package is Alpine's.
They do not make two builds the same: a week later the branch has newer point
releases, and every build has its own filesystem UUID and timestamps. So each
VM keeps a record of what its disk was built from instead,
`/etc/wp-install/base-image.txt` (10.44): the exact release and branch, the
mirror and repositories, every package with its version, the builder's commit
and checksum, its options, the signing keys' checksums, and the image's
checksum as it left the builder. First boot then upgrades packages; `apk info
-v` shows what runs now, and the record shows where it started.

**Interrupted builds.** The builder unmounts and disconnects its own nbd
device on Ctrl-C or failure, and the installer's exit handler deletes the work
image in `/tmp` whenever the install did not finish (10.44).

**Existing VMs** stay on the release they were built with. Moving a 3.24 VM to
3.25 in place is a separate upgrade step, not yet released (`TODO.md`).

---

## Importing an existing site

**The short version.** Put the backup in the inbox, then run one command:

```sh
scp -O backup_* admin@your-vm:/var/lib/wasp-import/incoming/   # e.g. every file of an UpdraftPlus backup
doas wp-import.sh restore                                       # or: menu → Import → 6
```

`restore` runs every step below in order: inspect, extract, scan, import,
then clean up. It stops only where a person has to decide: findings, and the
`IMPORT` confirmation. With nothing named, it takes the one backup in the
inbox. An UpdraftPlus set counts as one backup however many files it has. With
two or more backups there, it lists them and asks which. Once the site is
live, the archives and the staging copy are deleted (see *Cleaning up*). The
sections below are the same pipeline one step at a time.

### Pulling a live site (10.50)

When the old site is still online and you can install a plugin on it, nothing
has to be downloaded, uploaded or unpacked by hand:

```sh
doas wp-import.sh plugin                                   # where the plugin's zip is; copy it to your workstation
# on the old site: Plugins > Add New > Upload Plugin, activate, Tools > WASP Transfer > Create a transfer code
doas wp-import.sh pull https://old-site.example --restore  # paste the code when asked; or menu → Import → 9
```

- **The WASP Site Transfer plugin** (`payload/lib/wasp-transfer.php`, shipped
  as `wasp-transfer.zip`) does nothing until the old site's administrator
  creates a code. The code lasts 24 hours and one transfer, only its SHA-256 is
  stored, it is compared in constant time, and ten wrong codes lock it. It
  travels in a request header, never in a URL, and `pull` asks for it without
  echoing it (or reads `WASP_TRANSFER_CODE`). Plain HTTP is refused on both
  sides unless chosen (`--insecure-http` here, a checkbox there).
- **The old host is never asked for more than a few seconds at a time.** The
  VM asks the plugin to build an export in steps: the database in batches of
  500 rows into one gzip stream, then a list of the files, then a tar of them
  cut into 256 MB parts, then a SHA-256 for every part. A step that is cut off
  is resumed by the next request, and running `pull` again after an
  interruption resumes the export rather than starting over.
- **The VM checks everything it receives.** Each part is downloaded with
  resume and compared with the SHA-256 in the plugin's manifest; a part that
  does not match is discarded. Downloads are served only by name from that
  manifest.
- **What is left out:** links, caches, other backup plugins' folders, files
  over 2 GB, unreadable files. Each one is named in the output.
- **Afterwards** the plugin deletes its export directory (a 128-bit random
  name, refused to the web by `.htaccess` and `web.config`) and forgets the
  code. Deactivating the plugin does the same. `--keep-remote` leaves both.
- **The result** is the pair `restore` already takes:
  `<host>-<time>-files.tar.gz` and `<host>-<time>-db.sql.gz` in the inbox.
  `--restore` runs `restore` on it straight away, with the same scan, findings
  and `IMPORT` confirmation as any other backup.
- **Egress.** With egress filtering on, the old site's host is opened in the
  proxy for this pull only (60 minutes, renewed while it runs) and closed at
  the end.
- **Web host firewalls** (10.52). Shared hosts often run a firewall such as
  ModSecurity in front of WordPress, and its core rules refuse a POST that has
  no body. The pull notices that refusal (an HTML 403 from the web server, not
  JSON from the plugin), switches to sending an empty body and repeats the
  request, which never reached WordPress. `--host-firewall` sends the body from
  the first request. A host that refuses even then is named as the cause, with
  what to ask it to allow; the code is not used up.

`test/test-transfer-wordpress.sh` runs the real plugin on real WordPress and
MariaDB and pulls it with the real `wp-import.sh`: hundreds of parts, every
file byte for byte, the dump imported back (quotes, Unicode, NUL bytes in a
BLOB), the refusals, the resume and the clean-up.

### Files and database in two files

Many hosts and control panels export a site as two files: the files as
`site.tar.gz` (or `.zip`) and the database as `site.sql.gz` (or `.sql`).
`restore` takes both (10.30):

```sh
doas wp-import.sh restore site.tar.gz --db site.sql.gz
doas wp-import.sh restore              # with just those two in the inbox: paired, and said
doas wp-import.sh add-db <id> site.sql.gz   # a set already extracted without its database
```

- The dump is checked before anything is unpacked. It must be a readable
  gzip or plain `.sql`, must not be a tar archive, and its first megabyte must
  read as SQL (`CREATE TABLE`, `INSERT INTO`, a mysqldump or phpMyAdmin
  header). A dump with no options table is warned about, since the site's
  settings would be missing.
- The dump's own "Dump completed on" date and the file's date are shown,
  because restoring an older dump silently reverts the site to that day.
- If the archive held dumps of its own, they are set aside in
  `meta/archive-dumps/`. The one named with `--db` is the one used, and the
  several-dumps refusal does not fire.
- A dump added with `add-db` makes the set unscanned again: `apply` refuses
  until `scan` has read it.
- Both files leave the inbox after a successful import, as one backup does.
- `extract` and `inspect` say when an archive holds no dump, and print the
  `--db` command.

Two archives and one dump in the inbox are not guessed between: name them.

### Plugins WASP replaces are not imported

An import leaves these out (10.30), because WASP already does their job, and
imported they work against it:

| Plugin | Slugs | What covers it on WASP |
|---|---|---|
| Wordfence | `wordfence` | The malware and vulnerability scans, CrowdSec (with optional AppSec) and the login guard. Its firewall needs an `auto_prepend_file` in the `.user.ini` an import withholds, and its scanner reports the same files the WASP scans do. |
| Login-hiding plugins | `wps-hide-login`, `rename-wp-login`, `hide-my-wp`, `wp-hide-security-enhancer` | WASP's own login address (`WP_ADMIN_SLUG`), reachable only from the admin networks. A second login rewrite fights it. |
| Login limiters | `limit-login-attempts-reloaded`, `limit-login-attempts` | The login guard and CrowdSec, which already limit and ban failed logins. |

At extract they are set aside in the staging set's `withheld/`, not deleted,
and the reason is printed. They are not scanned and not copied. After the
database is imported they are taken out of `active_plugins`, and Wordfence's
own tables (its live traffic and scan records, which can be hundreds of MB) are
dropped by name, never by pattern. `inspect` names them too. To import one
anyway: `--keep-plugin <slug>` on `extract` or `restore`.

### UpdraftPlus backups

UpdraftPlus splits a backup into several files that share a name:

- `backup_<date>_<site>_<id>-db.gz`, the database;
- `-plugins.zip`, `-themes.zip`, `-uploads.zip` (large sites add
  `-uploads2.zip` and so on) and `-others.zip`.

Each zip holds the folders that live *inside* `wp-content`, so none of them is
a site on its own. WASP treats them as one:

- **Any part names the whole set.** `inspect`, `extract` and `restore` accept
  any one of the files, or the shared prefix, and take every part together into
  one staging set. `list` and `inspect` show which parts are present.
- **Checked as a set, before anything is unpacked.** Every zip gets the same
  hostile-member checks as any archive, and one bad part refuses the whole set.
  A set without its `-db.gz` is refused, and the message names the missing
  file. So is an encrypted database (`-db.gz.crypt`), with how to decrypt it
  in UpdraftPlus.
- **Imported like any other site.** Plugins, themes and uploads are imported,
  with all uploads parts merged, and the database is imported with the old
  address rewritten. `-others` and `-mu-plugins` are scanned and not
  imported, as for any archive. `-wpcore` and `-more` are not part of
  `wp-content` and are skipped.

Before 10.14 this meant unpacking the zips and re-packing them by hand, outside
every check this tool runs.

### Getting the backup onto the VM

```sh
wp-import.sh where          # prints these instructions, filled in for your VM
```

Everything lands in `/var/lib/wasp-import/incoming`, which is group-writable by your admin user.

For pulling a site off a web designer's or a client's old hosting — by object storage, by URL, or over SFTP from their host — see **[docs/IMPORT-FETCH.md](docs/IMPORT-FETCH.md)**. It covers which of WASP's two egress controls is actually in your way, what to ask a non-technical sender for, and the failure table.

**Object storage — easiest if you already set up off-VM backups.** The same credentials work; nothing new to configure:

```sh
wp-import.sh fetch s3 my-bucket/handover/backup.zip
```

**`scp -O` from your workstation** — the `-O` is required, not stylistic:

```sh
scp -O backup.zip admin@your-vm:/var/lib/wasp-import/incoming/
```

Same SSH key you use for the terminal — password auth is disabled.

**A GUI SFTP client cannot put a file here.** FileZilla, WinSCP and Cyberduck all speak SFTP, and this VM's `sshd_config` is written with no `Subsystem sftp` — so they connect, authenticate, and then fail to list the directory. That absence is also why `scp` needs `-O`: OpenSSH 9+ uses SFTP for `scp` by default, and there is no sftp-server here to answer. Use `scp -O`, object storage, or a URL.

**Direct link** — Dropbox, Drive, WeTransfer:

```sh
wp-import.sh fetch url 'https://.../backup.zip' [sha256]
```

Use the *download* link, not the share page. A share page downloads an HTML file that looks like a backup and isn't one — `fetch` detects that and tells you, rather than letting it fail confusingly three steps later.

### Seeing what's in it

```sh
wp-import.sh list
wp-import.sh inspect backup.zip
```

**`inspect` extracts nothing.** It reads the archive index, which is safe; extraction is where path traversal, symlink escapes and decompression bombs happen. Those are checked against the listing, so a hostile archive is refused before any of its contents exist on disk.

It reports:

- **Path traversal, absolute paths, symlinks** → refused outright, no override. Nothing legitimate needs them.
- **Executable PHP in uploads** → the strongest single indicator the source site was compromised, listed by name. WordPress's directory-index guards (`uploads/<dir>/index.php` holding `<?php // Silence is golden.`) are counted apart: `inspect` sees only names, so it leaves their verdict to `scan`, which reads them
- **PHP renamed so it no longer runs** → `.php.bak`, `.old`, `.orig`, `.disabled`, `.suspected`, `.quarantine`, `.txt`, `~` and similar, listed by name. This is what someone does to a file they found and were afraid of; no build tool or plugin produces it. Renamed copies of `wp-config.php` are counted apart — they hold the old host's database password
- **A Duplicator package** → an exact `installer.php` beside its `*archive.zip` (or `.daf`), or a `dup-installer/` directory. It's a documented takeover vector and is never executed. Composer's `…/Installers/Installer.php` and a plugin's own `installer.php` are not Duplicator and are not flagged
- **mu-plugins** → top-level `*.php` loads on arrival, with no activation step to withhold. Anything else in the directory (a `.php.bak`, a subdirectory) is counted separately, because WordPress does not load it
- **A cPanel account export** → named as one (it used to be "unknown"); only `public_html/` is imported. Its shell history is pointed out, because on the first field test `.bash_history` dated the previous clean-up to the minute and named the file that cleaner had renamed
- **Expansion ratio and disk headroom** → checked before anything writes, because running out mid-import leaves a broken site *and* no import

Safe to run on a backup you don't trust — which is rather the point.

### Staging and scanning

```sh
wp-import.sh extract backup.tar.gz    # to staging, outside the docroot
wp-import.sh scan                      # files, the dump, and the content
wp-import.sh report                    # the saved scan, every file named
wp-import.sh staged                    # what's currently staged
```

**The scan ends in a verdict a person can act on** (10.17):
- **A headline:** `ACTION NEEDED`, `REVIEW BEFORE IMPORTING` or `CLEAN`, with the counts.
- **One line per kind of finding, in words:** for example "5 × PHP files where only images and documents belong (uploads)". Each line says what happens to it, such as "quarantined at import, not copied into the site" or "remove after import: wp-links.sh spam".
- **The next commands, in order.**

Since 10.18 the scan also lists **application passwords** the site brings, by account and name, for review. They reach the REST API without the login page or two-factor, and changing an account's password does not revoke them, so rotating every password after a compromise leaves them working. After import, `wp-forensics.sh app-passwords` lists them with when each was last used, and `app-passwords revoke <user id>` removes them.

Signature matches are grouped by rule: what the rule means, how many files, and the first eight by path relative to the site. Until 10.17 the same match printed one line per file, 28 identical pairs in one real import. The whole scan is saved as plain text beside the staged set, with every file's full path, and `wp-import.sh report` shows it.

Links are refused. A backup needs files and directories, nothing else, so a symlink, hard link or device in an archive stops it at `inspect` and again at `extract`, and whatever actually landed in staging is checked before anything touches it. Zips need Info-ZIP to be listed, and the installer adds it. A zip that cannot be listed is refused rather than extracted unchecked.

Extraction is bounded rather than trusting: hostile members are re-checked (a check that only runs when someone remembers `inspect` isn't a control), ownership and permission bits from the archive are never honoured, disk headroom is verified *before* writing, and **everything extracted has its execute bit removed**. Duplicator's installer is deleted at extraction, not at import — there's no stage where keeping it is useful. That removal covers `installer.php`, `installer-backup.php` and `dup-installer/` **outside `wp-content`** only: Duplicator never writes inside it, and a plugin's own `includes/installer.php` deleted by name is a broken plugin nobody is told about.

**`scan` checks the site, wherever it sits in the archive.** A cPanel account export puts WordPress at `<account>/public_html/`. `scan` finds the site root the same way `apply` does (the shallowest `wp-content` beside `wp-includes` or `wp-config.php`), says which one it used, and points the file scanner there. If there is no site root it says so: a structural check pointed at a directory without `wp-content` has nothing to look at, and must not print `[ok]`.

**Shell history is surfaced at extract.** If the archive holds a `.bash_history`, `extract` prints the lines that touched WordPress — a plugin deactivated, a file renamed, a security plugin switched off — and keeps a root-only copy with the staging set. Nothing in it is run. It is printed filtered rather than whole because a command line can hold a password.

**The dump is scanned as a file, before it is ever loaded.** That's the point of the exercise: loading it and then querying is the same mistake as extracting into the docroot — by the time you look, the thing you were checking for has already happened.

It looks for three things most import tooling ignores:

| Finding | Why it matters |
|---|---|
| **Code in autoloaded options** | Runs on every page load, invisible in the filesystem, survives any file-level clean |
| **Suspicious scheduled tasks** | Re-creates files after you clean them — this is why malware appears to "come back" |
| **Accounts, by name** | Every administrator is listed with login, e-mail and registration date, and any account with two or more signs of having been planted is named as a finding (below). Persistence that outlives deleting the file that created it |

Patterns are quote-agnostic: `mysqldump` emits single quotes, phpMyAdmin and several backup plugins emit double. A pattern matching one style silently passes dumps produced by the other.

**What a planted account looks like.** The backdoor on the first field test was `wpadmin<random>`, registered at exactly `00:00:00`, dated *before* the owner's own account although its ID came after (IDs only go up, so a registration date that runs backwards against the ID was written by hand), and stripped to `a:0:{}` instead of deleted. Each of those has an innocent explanation on its own; an account showing **two or more** is reported as planted. A customer import with every date at midnight shows one signal per account and is not flagged.

### Importing

```sh
wp-import.sh apply [id] [--accept-findings] [--force] [--no-remediate] [--keep-files]
```

Gated on the scan. Never scanned → refuses. CRITICAL → refuses without `--force`. HIGH → refuses without `--accept-findings`. Every override is recorded with who made it.

Refusing outright would be wrong — people import compromised sites *deliberately*, to clean them. Proceeding silently would defeat the tool. So the gate is graded and the decision is written down.

**A backup of the current database is taken first, mandatorily**, and the import refuses if that fails. An import without a way back is a replacement.

**What is deliberately not imported:**

| | Why |
|---|---|
| WordPress core | Comes from the pinned image — a digest-verified copy already exists |
| `wp-config.php` | Old credentials, old salts, often security-weakening defines |
| `.htaccess` | Handler injection lives here |
| mu-plugins | **Active on arrival** — no activation step to withhold |
| Executable files in uploads | Quarantined as evidence, not deleted, with their paths kept (two webshells with the same name stay two pieces of evidence) |

**Then it cleans up what the scan found — automatically** (skip with `--no-remediate`):

| What | Done |
|---|---|
| PHP renamed so it does not run (`.php.bak`, `.php.suspected`, …) | Kept out of the import, set aside with its path |
| Escape-obfuscated PHP outside plugins and themes | Kept out of the import, set aside with its path |
| A wordpress.org plugin whose files differ from its published copy | Reinstalled at the same version from wordpress.org; the modified copy quarantined. An added backdoor file cannot survive, because the plugin is replaced, not overwritten |
| An administrator or role-stripped account with two or more planted-account signals | **Locked, not deleted**: every role removed, the password replaced with one nobody knows, every session ended, and the e-mail changed so a reset link goes nowhere (the attacker controls the real address). What it was is recorded on the account |
| Commercial plugins, themes, a suspicious subscriber, more than five suspect accounts at once | Reported for a human. There is no published copy to restore a commercial plugin from, and a batch of look-alike accounts is a data import, not a backdoor |

This is `wp-malware-scan.sh remediate --apply` (see [Malware & Integrity Scanning](#malware--integrity-scanning)), run without asking because an import of a site to be cleaned is the case it exists for.

**Then it re-hardens**, because an import undoes hardening: `home`/`siteurl` rewritten for this deployment, salts regenerated (invalidating every session the source site had), scheduled tasks cleared, and administrators listed for review — any you don't recognise is a backdoor that survives deleting the file that created it.

**One trap handled explicitly.** This VM uses a randomised table prefix, so an imported dump needs rewriting. Rewriting *table names alone* is the classic "changed the prefix and lost admin access" — `wp_capabilities`, `wp_user_level` and `wp_user_roles` are stored as meta **values** and carry the prefix too. Miss them and every user imports with no capabilities, presented as a successful import. The rewrite is also quote-agnostic, because `mysqldump` emits single quotes and phpMyAdmin emits double.

After loading, any option or user-meta **key** still carrying the source prefix is renamed and then counted. Both compare the first bytes exactly — `LEFT(key, n) = 0x…` — and never with `LIKE`, where `_` matches any character: the pattern `wp_%` also matches this VM's own `wp5c1e9a_…`, so the count reported correctly renamed keys as stranded, and a second `apply` renamed them again to `wp5c1e9a_c1e9a_capabilities`. With an exact comparison, running `apply` again changes nothing.

**Design and remaining stages: [docs/IMPORT-DESIGN.md](docs/IMPORT-DESIGN.md).** The central rule, and why the design came before the code: nothing from the archive is reachable by the web server, or executed by anything, until it has been scanned. The obvious implementation — extract into the document root, then scan — leaves a webshell live and serving for as long as the scan takes, on a site you're importing *because* you suspect it's compromised.


### Cleaning up

An import leaves a full copy of a client's site and database twice: the archives in the inbox, and the unpacked staging set. Neither is needed once the site is live, and both are what nobody should find on the disk later.

- **After a successful import**, `apply` (and so `restore`) deletes:
  - the staging copy;
  - **the archives it was made from**, every part of an UpdraftPlus set included.

  It keeps the small part that is evidence: `quarantined/` (files withheld from the import) and `meta/` (what was staged, shell-history copies, the source list). `--keep-files` keeps everything.
- **`wp-import.sh clean <id>`** does the same later. A set that was extracted and never imported is removed whole, with its archives.
- **`wp-import.sh clean --all`** clears every staging set and the inbox. It asks first; `--yes` skips the question.
- **A daily job** runs `clean --stale 30 --yes`. Anything left in the inbox or in staging for 30 days is removed and logged to syslog as `wp-import`.
- **Only the inbox is touched.** Only files the set recorded as its sources are deleted, and only if they are inside the inbox. A source list pointing anywhere else is ignored.

## Planning the network before you build

Before provisioning anything onto a host you did not set up yesterday, read it:

```sh
tools/wasp-topology.sh              # the map, and what is wrong with it
tools/wasp-topology.sh --plan       # plus a proposed stack that collides with nothing
```

It runs on the Proxmox host, reads only, and reports the bridges — **and
whether each is VLAN-aware** — every guest with its bridge, tag and address,
the subnets and VLAN tags already in use, and storage. Then it proposes
addresses, tags and VM IDs for a WASP / NPMplus / OPNsense stack that avoid all
of it.

Every value it picks is one that fails silently when wrong, which is the
argument for a command rather than a checklist:

- a VLAN tag reused by an existing guest puts two trust boundaries on one
  segment, and both keep working
- a subnet colliding with another site makes that site invisible over an
  overlay, because the directly-connected route wins
- a tag on a bridge that is **not** VLAN-aware is accepted by Proxmox and
  delivered untagged, so the guest comes up on the wrong segment with no error
  anywhere

The addressing follows the conventions in
[docs/STACK-DESIGN.md](docs/STACK-DESIGN.md) rather than inventing its own, so
the plan and a generated firewall config cannot disagree about what a tag
means: one VLAN per trust boundary, the third octet *is* the tag, a distinct
second octet per site, `.1` gateway and `.10`–`.49` for static servers.

`--plan --vars` emits the assignments alone, so the values reach an install
rather than being retyped:

```sh
eval "$(tools/wasp-topology.sh --plan --vars)"
```

**It reads Proxmox configuration — it does not scan the network.** An appliance
on a VLAN with no Proxmox guest on it is invisible to it, so it prints the two
commands that check a proposed address really is free before you use it.

`--collect DIR` writes a bundle and `--from DIR` reads one back, so a topology
can be reviewed without granting hypervisor access. The bundle contains guest
configuration, which can include cloud-init credentials — the tool says so when
it writes one.

## Managing a fleet

**[docs/FLEET.md](docs/FLEET.md)** splits fleet management into three separate problems: is the VM alive, is WASP healthy inside it, and is WordPress maintained. Existing tools answer the first and third. For the second, WASP now ships its own console, **WASP Hive** (below), and the per-VM signals still work with any monitor you already run.

The short version: **[Pulse](https://github.com/rcourtman/Pulse)** on the Proxmox host gives you a single visual dashboard of every WASP VM — CPU, RAM, disk, up/down, links to each console — deployed as one LXC that auto-discovers guests via the Proxmox API. That answers "is the VM alive" for the whole fleet, free, with nothing installed on the VMs themselves.

What Pulse cannot see is what WASP guarantees *inside* the VM — backups encrypting, CrowdSec banning, egress holding. That signal already exists per VM:

```sh
validate-wordpress.sh --check          # exit 0/1/2, one line — for any monitor
validate-wordpress.sh --check --prom   # Prometheus text, for Grafana at scale
wp-notify.sh --heartbeat               # absence = the VM is gone
```

Feed those to a hosted checker (healthchecks.io, Uptime Kuma) with one check per VM and you have fleet-wide up/down monitoring with no central server to run.

### WASP Hive — one page for the whole fleet

![WASP Hive fleet view](docs/hive-fleet.png)

When a red/green per VM is not enough, **WASP Hive** shows what is behind it, for every VM on one page:

- health;
- known vulnerabilities, with CVEs;
- malware findings;
- file integrity, for WASP's own tooling and for core and plugins;
- CrowdSec bans, alerts and top scenarios;
- backups;
- what egress is open right now;
- which controls are on.

Trends cover 30 days. A compliance view maps that evidence onto **CIS Controls v8, PCI DSS 4.0, the HIPAA Security Rule, SOC 2 and NIST CSF 2.0**. It states, beside each control, what a WASP VM cannot show (the MSP's processes) and what does not apply to one (physical security, stored card data under the supported payment scope), with the reason. It is evidence mapping, not certification, and the page says so. If you run **Wazuh**, the Hive also shows each VM's agent status, file-integrity events and SCA benchmark results, read from the manager.

It is built to hold status and never the keys:

- **No connection to the VMs.** Each VM *pushes* a report every 15 minutes over TLS pinned to the Hive's own key. The Hive never connects to a VM and holds no credential that could.
- **One token, one power.** Each VM's token can only replace that VM's own report.
- **Read-only dashboard.** It needs a password and an authenticator code. Every change (enrolling a VM, adding a user) is made with `hive-admin` on the Hive's console.
- **No dependencies.** The server is Python's standard library only.

**The Hive is its own project (since 10.51).** WASP-Hive has its own repository,
releases and Proxmox installer; until 10.50 it was built by this installer
(`WASP_ROLE=hive`, now refused with a pointer). Its installer asks the VM,
network and SSH-key questions, who may open the dashboard, which networks the
WASP VMs are on, the certificate name and the Proxmox backup job, and builds a
1 vCPU / 1 GB / 8 GB Alpine VM that verifies and installs the Hive on first
boot. Then, on the Hive:

```sh
doas hive-admin user-add alice                          # password + authenticator
doas hive-admin enroll wp-acme-www --client "Acme"      # prints a line to run on that VM
```

This repository keeps the VM side: `wasp-hive-report.sh`, `wasp-egress.sh hive`
and the join step below ([docs/HIVE.md](docs/HIVE.md)).

**Join at install.** When building a WASP VM, the installer asks for that line. It can also be preset as `WASP_HIVE_ENROLL` for a scripted rollout. The VM joins the Hive as the last step of its install, and the line, which holds the token, is then removed from `vars.sh`.

**The path from a VM to its Hive** is set in the egress part of the menu (Security → 25), or with `wasp-egress.sh hive set <address>`:

- **Who sends.** The report goes from the VM itself, not from WordPress, so Squid is not involved.
- **What is opened.** A Hive on 443 needs nothing opened. On another port, with egress restricted, exactly one rule is added, to that address and port.
- **Names.** A name is resolved once and that address is used. A DNS change cannot redirect the report.
- **Checking it.** `wasp-egress.sh hive test` shows the key the Hive presents next to the pin the VM trusts.

Setup, the security model, what each VM reports, the Wazuh connector and the full compliance mapping with every exemption: **[docs/HIVE.md](docs/HIVE.md)**. On a VM, `wasp-hive-report.sh` does the reporting (`status`, `show`, `enroll`, `leave`; menu → Security → 23 and 24). It runs from cron only once the VM is enrolled.

**The one caution:** WordPress-agency tools like MainWP centralise plugin updates and client reports, but they work by holding a key that controls every connected site — a single point of compromise for the whole portfolio, in direct tension with WASP's design. If you adopt one, protect its dashboard harder than any single client site. The monitoring layers above avoid this entirely because they observe rather than control, and that is the principle to keep: **monitor with tools that watch, not tools that hold the keys.**

## Running this for clients

**[MSP-RUNBOOK.md](MSP-RUNBOOK.md)** — RTO/RPO with the defaults this system actually delivers, severity levels mapped to the alerts that fire, change control, exception review and a decommissioning order that keeps evidence until last.

Templates with defaults, not promises made on your behalf. The compromise RTO is deliberately vague and should stay that way in a contract: restoring takes minutes, but establishing *when* the compromise started — which decides which backup is clean — takes as long as it takes, and a tight RTO is what pressures someone into restoring a backup that still contains the backdoor.

## Threat intelligence (CrowdSec CTI)

Turns *"an IP was banned"* into *"this is a Dutch-hosted HTTP scanner that has been brute-forcing WordPress across five countries since June."*

```sh
wp-hardening.sh cti-key <key>       # once
wp-hardening.sh cti 45.148.10.62
wp-hardening.sh cti --status        # quota used this month
```

```
  Reputation   : malicious
  Network      : Techoff Srv Limited (NL)
  Noise score  : 8 / 10   (10 = hits everyone constantly)
  Behaviours   : HTTP Scan, HTTP Bruteforce
  Top attacks  : crowdsecurity/http-probing, crowdsecurity/http-bf-wordpress_bf
  Targets      : US 34%, DE 18%, FR 11%, GB 9%, NL 5%
```

### Three ways to use it

| | Cost | When |
|---|---|---|
| **On demand** — `wp-hardening.sh cti <ip>` | 1 lookup | An address you're actually investigating |
| **Timeline enrichment** — `wp-forensics.sh timeline --around <file> --enrich` | 1 per distinct public IP in the window | After a malware finding, to see what the addresses around it are known for |
| **Automatic ban enrichment** — opt-in at install | 1 per new login-guard ban | Only sensible with a purchased key |

Timeline enrichment skips private and container addresses — they cost quota and CTI knows nothing about them.

**Automatic enrichment covers login brute-force bans only**, never generic `http-probing` ones. An address that reached your login form and failed repeatedly is targeting *this* site; a probing ban is background noise hitting everyone, and enriching those is how a month's budget disappears in a day.

The installer defaults this to **no** below 100 lookups/month and warns if you enable it anyway.

### The quota is the design constraint

The free Community key allows **40 lookups per month** — not per day. Unused quota doesn't roll over. Older blog posts and documentation say 50/day; that figure is out of date, and building against it would burn a month's budget in an afternoon.

So this is **deliberately not wired into ban notifications.** A WordPress site bans dozens of addresses a day and nearly all are commodity scanners — spending the entire monthly budget confirming that would leave nothing for the address that actually matters. It's an operator command for when one does: the IP in a malware timeline, or a repeat offender that reached the login form.

- Answers cached **7 days** — CTI describes weeks of behaviour, so a same-week repeat buys nothing and costs quota
- A local counter **refuses** at the budget rather than exhausting it silently; discovering the quota is gone at the moment an address matters is the failure worth avoiding
- Paid key? `wp-hardening.sh cti-key <key> 5000`

**A 404 is informative, not a failure.** It means the address hasn't been seen attacking anyone in CrowdSec's network — not innocence, but not a known mass-scanner either.

**Check `false_positives` before acting.** CTI flags crawlers, monitoring services and CDNs. Permanently banning Googlebot is a self-inflicted outage.

CTI describes what an address does **globally**. For what it did to *your* site, `wp-forensics.sh timeline` is the tool.

## Request inspection: CrowdSec AppSec (optional)

By default CrowdSec on WASP reads **logs**. It sees an exploit attempt after Apache has served it, and bans the address so the *next* request is dropped. **AppSec** moves the check in front of the application: every PHP request, body included, is shown to CrowdSec's AppSec component *before WordPress runs*. If a rule matches, the request gets a 403. The difference is banning the scanner after its exploit attempt versus refusing the attempt itself.

It is **off by default** and offered at install (or later with `wasp-appsec.sh on`, menu → Security → 28), because it costs memory and CPU.

**Light ruleset only.** WASP loads in-band rules only:

- CrowdSec's virtual patches (`crowdsecurity/appsec-virtual-patching`), one targeted rule per known plugin or core CVE;
- the generic rules (`crowdsecurity/appsec-generic-rules`).

The **OWASP Core Rule Set is not loaded**, in band or out of band. The configuration is `payload/crowdsec/appsec/wasp-appsec-light.yaml`.

> **Memory: read this before switching it on.** CrowdSec 1.8.x has an **open report of AppSec memory growing without bound under load**: [crowdsecurity/crowdsec#4797](https://github.com/crowdsecurity/crowdsec/issues/4797). The cause is the coraza transformation cache. The reporter saw ~2.5 GB with the CRS out of band; the fix is milestoned for 1.8.3. The light ruleset runs far fewer transformations, but the same code is in the path. So:
>
> - **The cap.** The CrowdSec container stays capped at **512 MB**, as it always has been.
> - **The watchdog.** It runs every 5 minutes and restarts CrowdSec at **448 MB**, before the kernel kills it. Each restart is logged with the reason and counted on the WASP Hive.
> - **During a restart (~15 s):** requests pass **uninspected** (fail-open, the default) and log detection pauses.
> - **Recommended:** **2 GB RAM and 2 vCPU** for a VM running AppSec. The installer says so if the VM is smaller.
>
> **CPU:** one extra local HTTP round trip per PHP request, typically 1–5 ms, never more than the 200 ms timeout. Under a flood that is CPU the site does not get.

**What is inspected, and what is not:**

- **PHP requests only.** Static files never reach PHP. On a WordPress site, every endpoint an attacker can exploit is PHP.
- **Bodies up to 128 KiB** (`--max-body`, at most 1 MiB). A larger request is still checked by URI, arguments and headers, but its body is not forwarded. This is logged.
- **Multipart uploads.** The form fields are forwarded; the uploaded files are not. PHP never runs from uploads on WASP, and that is the control that covers an uploaded file.
- **Rule results.** A match on a rule that asks for a captcha or challenge gets a plain 403: there is no captcha page on this path.

**How it is wired:**

1. **The forwarder.** `payload/php-conf/wasp-appsec.php` is mounted into the WordPress container and loaded with `auto_prepend_file`, before any WordPress or plugin code. It follows CrowdSec's AppSec protocol: the original method, URI, host, user agent and HTTP version in `X-Crowdsec-Appsec-*` headers, the client address as mod_remoteip resolved it, the original headers and the body. A client cannot choose the address AppSec judges, because any `X-Crowdsec-Appsec-*` header it sends is dropped. The forwarder never uses the container's egress proxy settings.
2. **The listener.** It runs inside the CrowdSec container on port 7422. The only client allowed to reach it is the WordPress container (10.89.10.3 → 10.89.10.1), by one firewall rule (`wasp:appsec`, managed by `wasp-fw-rule.sh`). Every request must also carry a bouncer API key.
3. **The API key.** On a VM with a local LAPI, `wasp-appsec.sh on` makes the key itself. On a VM that reports to a **central LAPI** (upstream mode, the usual setup behind a reverse proxy), AppSec checks the key against that LAPI, so the key is made there:

   ```sh
   cscli bouncers add <vm>-appsec                    # on the LAPI host
   doas wasp-appsec.sh on --key-file /root/appsec.key   # on the VM
   ```

   At install, the same key can be pasted when AppSec is chosen. The key sits in the secrets directory WordPress can read, because PHP has to send it. A bouncer key reads the decision list and changes nothing, so a compromised site that takes it learns which addresses are banned and nothing more.
4. **It checks itself, and rolls itself back.** If the listener does not come up, or refuses the key, everything is undone: the listener config, the firewall rule and the forwarder. CrowdSec is then restarted as it was. Once it is on, `wasp-appsec.sh test` proves three things:
   - the engine allows a clean request;
   - the engine blocks CrowdSec's own test URI;
   - the same test request **through the site** gets a 403, which is the end-to-end check.

**If AppSec cannot be reached** (CrowdSec restarting or stopped), requests pass uninspected by default and the failure is logged once a minute. `--fail-closed` refuses them with a 503 instead. Choose fail-closed only if the site would rather be down than uninspected.

**One conflict to know about.** A plugin firewall that sets its own `auto_prepend_file` (Wordfence's "extended protection", for example, through `.htaccess` or `.user.ini`) replaces this forwarder for the site's requests. `wasp-appsec.sh status` detects it. Keep one of the two.

```sh
doas wasp-appsec.sh status          # on/off, listener, memory vs threshold, restarts
doas wasp-appsec.sh on              # local LAPI;  add --key-file F on an upstream VM
doas wasp-appsec.sh test            # engine allows clean, blocks test; site blocks test
doas wasp-appsec.sh off
```

**The firewall rule it adds is managed by `wasp-fw-rule.sh`.** The same
tool holds the one rule `wasp-egress.sh hive set` may add for a WASP Hive on
a port other than 443. Each rule is named (`wasp:appsec`, `wasp:hive`),
applied to the running ruleset, and persisted in
`/etc/wp-install/wasp-rules.nft`, which `/etc/nftables.nft` includes. It is
checked with `nft -c` before it is kept, so a rule that does not load is
never left for the next boot. `wasp-fw-rule.sh list` shows both, live and on
disk. Output rules are inserted above the restricted egress list's final
drop, so `wasp-fw-rule.sh` refuses Proxmox management and mail ports outright.

> **Before 10.13 AppSec was claimed and not running.** Every WASP VM installed the `crowdsecurity/appsec-wordpress` collection. Nothing had ever configured an AppSec listener, or anything to send requests to one, so those rules inspected nothing. The install banner nevertheless listed "appsec-wp" among the active layers. The banner and this README now say what runs. The compliance view (WASP Hive) scores application-layer filtering as **partial** without AppSec and **pass** with it.

## Moving an existing VM to 10.36's versions

`wasp-upgrade.sh apply` installs the new tools and leaves the site's software
alone: a VM's WordPress, PHP, MariaDB and CrowdSec versions are recorded in
`/etc/wp-install/pinned.env`, and only the operator changes them. The upgrade
prints what this VM is behind on. Each step is checked by `update.sh` (Trivy
scan of the new image, a health check on a loopback port, the old container
kept for rollback):

```sh
doas update.sh upgrade                    # WordPress 7.2 on the PHP line the VM already runs
doas update.sh wp 7.2-php8.5-apache       # PHP 8.4 -> 8.5: test the site's plugins first
doas update.sh crowdsec v1.8.3
```

**PHP 8.4 leaves active support on 31 December 2026** and gets security fixes
only until the end of 2028. WordPress documents full support for PHP 8.5, and
WASP's own code runs clean on it. A site with old or abandoned plugins is the
one to try on a copy first: `wp-plugins.sh` lists them.

**Trivy** needs nothing: the upgrade records 10.36's version and its anchor,
and the next `update.sh` run replaces a Trivy that WASP installed through the
same verified download (checksums file checked against the anchor, binary
against the checksums file). A refresh that cannot finish keeps the working
copy. A Trivy from apk is left to apk.

## Egress control (Squid)

This is the **destination** boundary for WordPress's web traffic — the fine-grained layer. There is also a coarser VM-wide [outbound firewall](#outbound-firewall-optional-host-service-layer) that restricts *ports* for the host's own services; the two are complementary layers, not alternatives. This section is the one that matters most, because 443 is open at the port level either way, and 443 is where exfiltration goes — so filtering by destination is what actually contains a compromised WordPress.

```sh
wasp-egress status                      # mode, allowlist, what is open temporarily, recent denials
wasp-egress test                        # PROVE the boundary holds
wasp-egress discovery                   # what got blocked, for classification
wasp-egress allow <domain>              # open for 60 minutes, then closed automatically
wasp-egress allow <domain> --for 15     # …for 15
wasp-egress allow <domain> --permanent  # theme and builder vendors only
                                        # (and the Wordfence plugin's noc1.wordfence.com,
                                        #  where the site runs Wordfence: discovery names it)
wasp-egress reconcile [--check]         # add what WordPress and the commercial plugins
                                        # installed here need, if missing (every upgrade runs it)
wasp-egress fileshare open dropbox      # a file-sharing service, 60 minutes at most
wasp-egress temporary                   # everything open temporarily, and for how long
wasp-egress close <domain> | --all      # close temporary entries now
wasp-egress maintenance enable --duration 45 --reason "..." --host api.example.com
```

**Nothing reaches the outside permanently unless you said `--permanent`.** The permanent list should hold WordPress.org, what WASP itself needs (Wordfence, CrowdSec, MaxMind, Alpine), and the theme or builder vendors the site updates from — nothing else. Every other entry is temporary: an `allow` without `--permanent`, a file-sharing service, a maintenance window, the host of an import download. Each closes by itself after **60 minutes at most**, and that does not depend on anyone running a command: cron runs `wasp-egress expire` every minute. (Before 10.11 a window's expiry was only checked when `wasp-egress` was next run, so a window nobody looked at again stayed open in Squid.) The CrowdSec LAPI is not on this list at all: the agent reaches it from the host, through the [outbound firewall](#outbound-firewall-optional-host-service-layer).

### File-sharing services

| Service | Hosts opened together |
|---|---|
| `dropbox` | `.dropbox.com`, `.dropboxusercontent.com` |
| `gdrive` | `.drive.google.com`, `.usercontent.google.com` |
| `onedrive` | `onedrive.live.com`, `1drv.ms`, `.1drv.com`, `api.onedrive.com`, `.microsoftpersonalcontent.com`, `.sharepoint.com` |
| `wetransfer` | `.wetransfer.com`, `.wetransfer.net`, `we.tl` |
| `box` | `.box.com`, `.box.net`, `.boxcloud.com`, `.boxcdn.net` |
| `syncedtool` | `activeit.syncedtool.com` |

A service opens as the whole set because a share link redirects: Dropbox hands the file over from `*.dropboxusercontent.com`, Drive from `drive.usercontent.google.com`. Opening only the host in the link fails at the redirect. MEGA is not offered: its files are decrypted in the browser, so no command-line download can fetch one.

```sh
doas wasp-egress.sh fileshare list
doas wasp-egress.sh fileshare open dropbox gdrive --for 30
doas wasp-egress.sh fileshare close
```

**`wp-import.sh fetch url` needs none of this.** Given a link on any of these services it opens that service for its own download, under its own tag, and closes it when the download ends or fails — without touching anything an operator opened for the same host. A file host that is not on the list can be named once with `wasp-egress import-source add <host>`; it is then opened the same way, one download at a time.

The installer used to ask whether to allow `activeit.syncedtool.com`. It no longer asks: SyncedTool is one of the services above, opened when it is needed and closed after.

### Two controls, and both are load-bearing

**Squid decides where traffic may go** — by destination name, read from the plaintext `CONNECT host:443` line. No TLS interception, no certificate authority on the VM, nothing decrypted.

**nftables decides WordPress cannot go round it.** This is the half that matters. WordPress's `WP_PROXY_HOST` is honoured only by code that chooses to honour it — a plugin calling `fsockopen()`, or `curl` without `CURLOPT_PROXY`, ignores it entirely. Without the firewall rule, the proxy filters only well-behaved traffic, which is not the traffic anyone is worried about.

| Scenario | Outcome |
|---|---|
| Core update to an allowlisted host | allowed |
| Plugin calls an unlisted API | denied by Squid, logged |
| Plugin uses `fsockopen()` direct | **denied by nftables** |
| SSRF to `169.254.169.254` | denied — hard deny, matched by IP |
| SSRF to a bare IP address | denied — IP literals are refused |
| `CONNECT` to an allowlisted host on port 22 | denied — tunnels aren't HTTPS |
| Squid stopped | **all web egress denied** — fails closed |
| WordPress proxy config removed | **still denied** — the firewall enforces it |

That last row is the test that distinguishes a boundary from a convention, which is why `wasp-egress test` checks it explicitly.

### The cost is real

Plugins calling unlisted services **will break** — payment gateways, mapping, fonts, licence checks. They break visibly and the log names what was blocked, but they break.

```sh
wasp-egress discovery     # what this site actually tried to reach
```

Denied destinations are **never promoted automatically**. Classify each as REQUIRED, MAINTENANCE, UNNECESSARY or SUSPICIOUS — a destination you cannot account for is a finding, not an allowlist entry. An allowlist grown by accepting whatever asked is not an allowlist.

### Egress the VM needs

A VM upgraded from an older release, or a site that gained a commercial plugin after it was built, can lack an entry it needs, and nothing says so: the plugin installs, then silently never updates or checks its licence. On one field site Ultimate Addons for Elementor was denied `support.brainstormforce.com` 134 times in a week.

`wasp-egress reconcile` adds what is missing, and only that. `wasp-upgrade.sh apply` runs it every time, and `check` lists what it would add. It adds:

- WordPress's own update servers, `.wordpress.org` and `.w.org`;
- for each commercial plugin or theme **installed** here (its directory exists), the server its licence and updates come from:

| Installed | Allowed |
|---|---|
| Elementor Pro (`elementor-pro`) | `.elementor.com` |
| Ultimate Addons for Elementor (`ultimate-elementor`), Astra Pro (`astra-addon`) | `support.brainstormforce.com` |
| Wordfence (`wordfence`) | `noc1.wordfence.com` |
| WPVulnerability (`wpvulnerability`) | `www.wpvulnerability.net` |
| Divi, Extra, Divi Builder | `.elegantthemes.com` |
| WPBakery (`js_composer`) | `.wpbakery.com` |
| Beaver Builder (`bb-plugin`, `bb-theme`) | `.beaverbuilder.com` |
| Kadence Pro (`kadence-pro`, `kadence-blocks-pro`) | `.kadencewp.com` |
| GeneratePress Premium (`gp-premium`) | `.generatepress.com` |

It never removes anything. It never puts back an entry you took out with `wasp-egress deny`; `allow --permanent` restores one. It does not list a parent such as `.wordpress.org` beside narrower entries such as `api.wordpress.org`, which Squid refuses as a whole file; it says so instead. Each addition goes into the file with the date and the plugin that needs it, and `discovery` names a denied host an installed plugin needs, with the command. Free plugins and themes update from wordpress.org and need nothing more; WASP's own tools (vulnerability feeds, CrowdSec, GeoIP, packages) run on the host, not through this proxy.

### Maintenance windows, not an open mode

There is no permanent "allow everything". A window takes a reason of at least ten characters, is capped at **60 minutes** (it was 120), records who opened it, emails the fact, and **closes itself** — every minute from cron, and on every command. A window opened on 10.10 is carried over on upgrade and capped the same way.

### Keeping it current

Squid is a pinned, digest-verified image on the same footing as WordPress, MariaDB and CrowdSec — not an `apk add` at container start, which could not be version-checked. It updates through the same path:

```sh
update.sh squid           # digest check, CVE scan, guided update, rollback on failure
update.sh all             # includes Squid when egress is enabled
```

Canonical maintains the image and backports Squid CVE fixes into it, so a filtering proxy does not silently age on the one axis — vulnerabilities — that its whole purpose depends on.

### What it does not do

Filters **where** traffic goes, not what it carries. An approved destination that is itself compromised remains reachable, and data can still leave through an allowed host. That's the boundary of this control, and TLS interception — which would change it — is deliberately not implemented.

## Checking the whole VM at once

```sh
wasp-testreport.sh                    # ~14 sections, one pass
wasp-testreport.sh --all you@example.com
```

`validate-wordpress.sh` answers "is anything broken" in about fifty checks, each with the command to fix it. `wasp-testreport.sh` is the wider pass: baseline, configuration as installed, firewall counters, client-IP handling, GeoIP, CrowdSec, login guard, mail, vulnerability scanning, malware scanning, integrity, backups, self-test and scheduling — captured to one file you can read or send on.

Secrets are reduced to lengths rather than values. Skim it before sending anyway; if something slipped through a redaction, that's a bug worth reporting.

Add `--with-mail` to actually deliver a test message and `--with-restore` to run the full restore proof, which starts a throwaway database and takes a few minutes.

## Alerts

```sh
wp-notify.sh --status
wp-notify.sh --test
```

`wp-notify.sh` sends alerts **host-side via msmtp**, deliberately not through WordPress. The alerts that matter most — the site is down, the database will not start, a backup failed — are exactly the situations where WordPress cannot send anything. A notification system that depends on the thing it reports on is not one.

Identical alerts are deduplicated over 24 hours so a recurring fault doesn't become noise, with two exceptions that always send: backup failure and self-test failure. Both are silent-until-it-matters problems, and suppressing a repeat is how they stay unnoticed for months.

`wp-notify.sh` sends governance notices to a separate address, warned about at install if it matches the admin address — a record only the decision-maker receives is a diary, not oversight.

## Security alerts

```sh
wasp-alerts.sh status                  # what is emailed, and to whom
wasp-alerts.sh test                    # a real alert, sent through WordPress
wasp-alerts.sh off code_change         # one event off (on to turn it back)
wasp-alerts.sh to you@example.com,ops@example.com
```

Every other alert on this page comes from the host: scans, backups, disk, TLS. They see files and logs. What they cannot see is a change made **through WordPress by someone with a valid session**: a stolen administrator password, a developer's reused credential, or a plugin flaw that grants a role. Those look exactly like normal use and leave no file behind. They are usually the first step of everything that follows. Only the operator can tell normal use from an intrusion, so since 10.16 the operator is told at the moment it happens.

**WordPress emails you when:**

| Event (`alerts.ini` key) | Emailed when |
|---|---|
| `admin_role` | an account becomes an administrator, loses administrator rights, or an administrator is deleted |
| `admin_login` | an administrator's password is accepted from an address that account has not used in 90 days (`login-mode all`: every sign-in) |
| `admin_credentials` | an administrator's password or email changes, or a password reset is requested for one |
| `app_password` | an application password is created. It signs in to the REST API without the login page or two-factor. |
| `mfa_change` | two-factor is turned off, set up or changed for an administrator |
| `code_change` | a plugin or theme is installed, updated, activated, deactivated, deleted or switched, or core is updated |
| `settings_change` | the site address, admin email, open registration or default role changes. `default_role = administrator` is flagged **DANGER**. |
| `content_spam` | a page, any builder's page data, a theme or Customizer setting, a menu item or a sidebar widget is **saved** with a link to a gambling, pharmacy or adult site (10.18; any builder and theme since 10.19). The email names the page, each Elementor widget or builder's data, and the `wp-links.sh clean --links` command that removes them, and says who saved it. Only links are judged, never wording alone. One email per page per day while the spam stays. The weekly scan (`wp-links.sh spam --notify`) uses the same switch. |

**The VM emails you when:**

| Event | Emailed when |
|---|---|
| `site_down` | the health check fails twice in a row (10 minutes), with its output; again when the site recovers, with how long it was down; a reminder every 6 hours in between. Not while `update.sh` holds its lock. |
| `admin_db` | the administrators **in the database** change. This reads the table directly, so it also sees an account inserted with SQL, which passes through no WordPress hook. Hourly. |
| `integrity` | plugin files no longer match wordpress.org, or WASP's own tools differ from the signed release. Weekly. Both checks existed before but only logged. |
| `link_destinations` | a link on the site now leads to an adult or malware domain, a domain that no longer exists, or (with a WASP Hive checking links) a gambling, pharmacy or parked page or a domain registered again since the page linked to it. Daily (`wp-links.sh destinations --notify`, 10.34); the same list at most weekly, a new domain at once. |

Each email says what happened, to which account, who did it and from which address, and what to run if it was not you. No password, reset key or application-password value is ever included.

**Why the settings are not in wp-admin.** They live in `/home/wpuser/wp/secrets/alerts.ini`, which WordPress reads read-only at `/var/www/private/alerts.ini`. An intruder with an administrator session cannot switch alerts off or redirect them, and those are the first two things one would try. For the same reason the recipient never comes from WordPress's `admin_email` option: changing that option is itself one of the events.

**Noise control.**
- Several changes in one request arrive as **one** email; updating ten plugins is one message.
- An identical event is not repeated within its quiet window.
- WordPress alerts have a ceiling of `max_per_hour` (20). When it is reached, one notice says so.
- An administrator's sign-ins are remembered per address, so day-to-day sign-ins from your usual places are silent.
- If one event is noise for a site, for example `code_change` where a developer updates plugins daily, turn just that one off.

**What is not emailed.** Changes made with WASP's own tools on the VM run wp-cli in a container that does not mount the private directory. That is you at the console, so it is not reported back to you. `wasp-wp` (wp-cli by hand, 10.45) does mount it, so what you change with it is emailed like any other change: a hand edit is the kind worth a record.

Alerts are set up at install from the **operator alert email**, and the install summary says who will get them (10.45). With no address given, the mail relay's login is used, unless it is an address on the site's own domain: that is the site's sending mailbox, not the operator, and on the first 10.44 install every alert went to the client's domain that way. With neither, nothing is written and `validate-wordpress.sh` warns. Set it up later with `doas wasp-alerts.sh setup you@example.com`, or change it with `doas wasp-alerts.sh to you@example.com`. The menu has them under Diagnostics → 9–11.

## Choosing a DNS resolver

At install, a static-IP setup asks which resolver the VM should use. The default is **Quad9** (`9.9.9.9` / `149.112.112.112`), and the reason is not only privacy:

- It **blocks known-malicious domains** using threat intelligence. On a WordPress host that is a real control — a compromised plugin phoning home to a known C2 domain fails at *resolution*, before Squid and before nftables ever see the traffic.
- No client-IP logging, GDPR-compliant, DNSSEC-validating, and a Swiss-based non-profit, so it sits outside the Five/Nine/Fourteen Eyes arrangements.
- 200+ locations across 90 countries, so it performs acceptably wherever the Proxmox host is.

The prompt offers alternatives grouped by region (global, Europe, regional) with the trade-off for each, plus an option to enter your own.

**`1.1.1.1` and `8.8.8.8` are deliberately not offered.** Both are fast and reliable, and both are US Five-Eyes operators whose business is not DNS. Every domain this VM ever resolves is exactly the metadata worth not handing over by default. If you need them, the custom option accepts them and the installer notes the choice rather than arguing with you.

**Some good resolvers cannot be offered here at all.** `/etc/resolv.conf` needs plain DNS on port 53, and Mullvad, Applied Privacy and Wikimedia DNS are DoH/DoT-only — Mullvad's own documentation is explicit that its addresses do not answer on UDP/TCP 53. Listing one of them would produce a VM with no working DNS. That exclusion is recorded in the code so nobody helpfully adds them back.

## The operator menu

Everything below is a command-line tool, and there are around twenty of them. You do not have to remember which flag does what — `wasp-menu.sh` is a task-grouped menu over all of them:

```sh
wasp-menu.sh          # or just: wasp-menu
```

It groups the tooling by what you actually came to do — Health, Backup, Security, Updates, Import, Diagnostics, **Testing & validation**, Users, Site options and Search engines — and every action **shows the exact command before it runs**, so it doubles as a cheat-sheet: a new tech learns the commands by watching, and an engineer can confirm nothing surprising happens and skip the menu next time. Destructive actions (rotate, update, restore, purge) are marked `[!]` and require typing `yes`.

**If you have never used it before**, press `g` at the main menu. It walks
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
wasp-menu → 7) Testing & validation → 1) Commission check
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

## Security events for a SIEM

`wasp-event.sh` writes one JSON object per line to
`/home/wpuser/wp/logs/wasp-events.log`. Every security event WASP has is
there, with stable field names: scan results, findings on CISA's exploited
list, sign-in lockouts, administrators and settings changed inside WordPress,
updates, backups, certificate problems, configuration changes, and every alert
email. Prose in an email or syslog changes between releases, and a SIEM rule
that matches a sentence breaks when the sentence is reworded. These fields do
not change within schema v1.

- **A SIEM reads it with no decoder.** For Wazuh, a `localfile` with
  `log_format json`; rules match `wasp.type` and `wasp.severity`. The folder is
  the one an agent already mounts for the Apache logs, and it is rotated with
  them.
- **The client address is top-level `srcip`** on events that have one, such as
  a lockout or an administrator added, so GeoIP enrichment and active response
  work unchanged.
- **Updates explain file changes.** `wp-plugins.sh update-plugins`,
  `wasp-upgrade.sh apply`, `wp-import.sh apply` and `update.sh` write `update`
  events at the start and at the end, however the end comes. The end event
  lists what changed (`elementor:3.20.0>3.21.1`), so a file-integrity alert that
  follows can be matched to the update instead of muted. A change with no
  update around it is the one to look at.
- **An alert reaches the SIEM without the mail relay.** `wp-notify.sh` writes
  its event before it checks the relay and before it de-duplicates.
- **It never fails its caller.** A missing folder or a full disk drops the
  event and the backup or scan carries on. `WASP_EVENTS=0` in `vars.sh` turns it
  off.

`wasp-event.sh test` writes a `siem.test` event with a unique id, the quickest
proof that the file, the agent and its connection all work. `wasp-event.sh
status` and `wasp-event.sh show` read it on the VM.

The agent reaches its manager on tcp/1514-1515, which the Squid proxy does not
carry. `wp-hardening.sh siem-allow <manager IP>` allows those ports to that one
address and nothing else, as a named firewall rule that is live at once and
kept across reboots. `egress-allow 1514` would open the port to every address.
`siem-status` checks the rule, the manager and the agent; `siem-deny` removes it.
Menu: Security, 42 to 44.

Every event type and field, the other logs on a VM, and what a Wazuh
integration should and should not rely on are in **[docs/SIEM.md](docs/SIEM.md)**.

## Username privacy and slow-drip attacks

### Why enumeration matters more here

WordPress leaks usernames three ways, and most guides rate that low severity —
knowing a username still leaves the password.

On this platform it is worse, because **the login guard locks accounts by
username**. An attacker who learns a real administrator's login name can lock
that administrator out repeatedly — five wrong passwords every twenty minutes,
escalating to twenty-four hours — without going near the password. That turns a
protective control into a denial-of-service against your client, and from the
outside it is indistinguishable from a broken site.

`06-wasp-username-privacy.php` closes all three routes:

| Route | Was | Now |
|---|---|---|
| `/wp-json/wp/v2/users` | Lists every author to anyone | Requires `list_users` |
| `/?author=1` | Redirects to `/author/<username>/` | 404 |
| Login errors | "unknown username" vs "incorrect password" | One message for both |

Password-reset errors are collapsed the same way, since *"there is no account
with that address"* confirms which addresses are registered.

The REST endpoint is **restricted, not removed** — an authenticated editor
still gets it, because the block editor needs it. Breaking wp-admin to hide a
username would be a poor trade.

### Slow-drip attacks

The rate limits count within a **20-minute rolling window** that resets after
20 minutes of quiet. An attacker who stays under it is never counted:

```
4 attempts, wait 21 minutes, 4 more, indefinitely
  → 288 guesses per username per day, no lockout, ever

1 attempt per IP per hour across a 1000-host botnet
  → 24,000 guesses per day, no IP or username near a threshold
```

CrowdSec does not close this either — its scenario counts 6 failures in 10
minutes, a tighter window still. **Short windows are correct for stopping a
burst and blind to patience.**

So there is a second counter with a long window and a high threshold:

| | Fast counter | Drip counter |
|---|---|---|
| Window | 20 minutes | 24 hours |
| Threshold | 5 per username | 20 per username |
| Lockout | 15 min, escalating | 1 hour |
| Question it answers | "Is someone hammering this account now?" | "Has this account accumulated more failures in a day than any real person would?" |

They do not replace each other. **20 failures in 24 hours is deliberately
generous** — someone who has forgotten their password tries three or four
times and uses the reset link. Reaching 20 means an attack, or an integration
retrying with stale credentials, and both are worth knowing about.

The drip counter is **not reset on success**, deliberately. An attacker who
finally guesses right should not erase the thousand attempts that preceded it.

Tune per site if needed, in `wp-config.php`:

```php
define('WPVM_LOGIN_DRIP_MAX', 20);      // failures before the long lockout
define('WPVM_LOGIN_DRIP_WINDOW', 86400);
define('WPVM_LOGIN_DRIP_LOCK', 3600);
```

### What this does not solve

Credential stuffing with **valid** credentials from a breach. No rate limit
helps when the first attempt succeeds — that is what MFA is for, and why it is
enforced for administrators rather than offered.

## Contact forms

A contact handler ships as an mu-plugin. It takes a form POST, emails it
through the site's mail path (the relay, or the client's own server: see
[the site's mail through the client's own server](#the-sites-mail-through-the-clients-own-server)),
and stores nothing.

**It is here so you do not install a contact-form plugin.** The usual options
are tens of thousands of lines, an admin UI, a database table of submissions
and a supply-chain dependency, to accomplish "take three fields and email
them". They are also over-represented in WordPress vulnerability disclosures,
because they accept unauthenticated input by definition and sit on millions of
sites. This is ninety lines with no admin screen, and being an mu-plugin it
cannot be deactivated from wp-admin.

### Using it with any form

Three things, whatever markup you are using — a page-builder HTML module, a
theme template, hand-written HTML:

```html
<form method="post" action="/wp-admin/admin-post.php">
  <input type="hidden" name="action" value="wasp_contact">

  <!-- honeypot: bots fill it, people never see it -->
  <input type="text" name="website" tabindex="-1" autocomplete="off"
         style="position:absolute;left:-9999px" aria-hidden="true">

  <input name="name">
  <input name="email" type="email">
  <textarea name="message"></textarea>
  <button type="submit">Send</button>
</form>
```

**Nothing goes on the button.** A submit button needs no code, no JavaScript
and no handler attribute — `type="submit"` is the whole requirement. The
`<form>` element carries the configuration; the button only triggers it. This
is worth stating because form plugins condition people to expect a shortcode or
an onclick somewhere, and there is nothing to add here.

Three things do the work: the **action URL** points at WordPress's handler
entry point, the **hidden `action` field** selects which handler runs
(`wasp_contact`), and the **honeypot** catches bots.

### When NOT to use this

**If you are using your page builder's own contact module, do not use this.**
Divi's Contact Form module, and the equivalents in Elementor and Beaver
Builder, already handle submission and already send through `wp_mail()` — so
they already use this VM's relay without any of the above. Wiring both up would
give you two handlers for one form.

This handler is for **hand-written HTML forms**: a design pasted into a Code
module, a custom theme template, a static build brought into WordPress. That is
exactly the case where a page builder gives you no submission handling and the
usual answer is to install a plugin.

### What happens after Send

The browser posts to `admin-post.php`, WordPress dispatches on the `action`
value, the handler validates and emails, then redirects back to the site root
with a status parameter:

| Redirect | Meaning |
|---|---|
| `/?sent=1` | Delivered, or a bot hit the honeypot |
| `/?sent=invalid` | A required field was missing or the email was malformed |
| `/?sent=slow` | Rate limited — same address within five minutes (a download form: ten an hour) |
| `/?sent=error` | `wp_mail()` failed; check the relay and the log |

**The visitor sees no confirmation unless you add one.** They land back on the
homepage and the page looks unchanged, which reads as nothing having happened.
The mail sends either way, but a form that gives no feedback gets submitted
three times. Somewhere on the page:

```html
<div id="sent-ok" style="display:none">Thanks — we will reply shortly.</div>
<script>
  if (location.search.indexOf('sent=1') > -1) {
    document.getElementById('sent-ok').style.display = 'block';
  }
</script>
```

Or send it somewhere else: a dedicated thank-you page is better for conversion
tracking and needs no JavaScript. From the form itself (10.37), a path on this
site; another host, `//host` or a full URL is ignored and the home page used:

```html
<input type="hidden" name="return" value="/thank-you/">
```

Or for every form, in PHP:

```php
add_filter('wasp_contact_redirect', function () {
    return home_url('/thank-you/');
});
```

**Extra fields need no code change.** Anything the form posts beyond the known
three appears in the email automatically, so adding `company` or `budget` to
the markup is all that is required.

If your field names differ — a form you did not write, or a translated theme:

```php
add_filter('wasp_contact_fields', function ($f) {
    return array('name' => 'your_name', 'email' => 'your_email',
                 'message' => 'enquiry');
});
```

To send somewhere other than the site's admin address, in `wp-config.php`:

```php
define('WASP_CONTACT_TO', 'sales@example.com');
```

### The rule that makes it safe

**The recipient is decided server-side and never read from the request.**

A handler that emails whatever address the form supplies is an open relay:
anyone can POST to it and have your server send mail to anybody, carrying your
domain's reputation. That is how a contact form becomes a spam cannon and a
domain lands on a blocklist. Here the recipient comes from `admin_email`, a
constant in `wp-config.php`, or a PHP filter — all of which need server access.
Nothing in `$_POST` can redirect mail.

### What it deliberately does not do

**No CSRF nonce**, because a nonce must be generated in PHP at render time and
these forms often live in page-builder HTML modules that do not execute PHP.
The realistic threat to a contact form is spam, not forgery — an attacker gains
nothing by making you email yourself — so a honeypot and a five-minute
per-address rate limit are the proportionate controls.

If your form *is* rendered by PHP, add `wp_nonce_field('wasp_contact')` to it.
The handler verifies a nonce when one is present, so that strengthens the form
with no change here.

**No storage.** Emailed, never written to the database. Nothing to breach,
nothing to export under a subject access request, no admin screen to secure.

**No file uploads.** An unauthenticated upload endpoint is a materially
different risk from an unauthenticated text endpoint.

### Downloads behind a form (10.37)

The job Gravity Forms and similar plugins are often installed for: a visitor
leaves their name and email and gets a brochure, a guide or a price list in
return. The contact handler does it with one more field in the form.

```sh
doas wp-downloads.sh add /tmp/brochure-2026.pdf   # offer a file, print the form
doas wp-downloads.sh list                         # what is offered
doas wp-downloads.sh form brochure-2026.pdf       # the form again
doas wp-downloads.sh check                        # prove it cannot be had without the form
doas wp-downloads.sh remove brochure-2026.pdf
```

```html
<form method="post" action="/wp-admin/admin-post.php">
  <input type="hidden" name="action" value="wasp_contact">
  <input type="hidden" name="download" value="brochure-2026.pdf">
  <input type="text" name="website" tabindex="-1" autocomplete="off"
         style="position:absolute;left:-9999px" aria-hidden="true">
  <label>Name <input name="name" required></label>
  <label>Email <input name="email" type="email" required></label>
  <button type="submit">Download</button>
</form>
```

**What happens.**

- The lead is emailed to the site's contact address, as an enquiry is,
  subject `Download: brochure-2026.pdf by <name>`. Any other field (company,
  role, a message) comes with it.
- The visitor is sent straight to a link that serves the file. The browser
  saves it and they stay on the page.
- A message is optional on such a form; name and a real email address are
  required.

**Where the files live.** `wp-content/wasp-downloads/`, put there by
`wp-downloads.sh add`.

- Its `.htaccess` refuses every direct request, so a file there has no public
  address. It cannot be found, guessed or passed around; it is had only
  through the form.
- The handler refuses to hand anything out while that `.htaccess` is missing.
- `wp-downloads.sh check` asks Apache for a file directly, as a stranger
  would, and expects 403.

**The link.**

- Signed with the site's own secret over the file name and an expiry, so
  neither can be changed.
- Stops working after an hour (`define('WASP_DOWNLOAD_TTL', 7200);` in
  `wp-config.php` for two).
- An expired link sends the visitor back with `?download=expired`, to fill
  the form again.

**The rules on the file.**

- A plain name of letters, digits, `.`, `_` and `-`.
- A document, archive, media or image type: `pdf zip docx doc xlsx xls pptx
  ppt odt ods odp epub txt csv rtf mp3 m4a mp4 png jpg jpeg gif webp`.
- A regular file in that folder: no paths, no symlinks, never `.php`. The
  signature does not change this.
- `wp-downloads.sh add ... --as <name>` renames a file on the way in.

**Not emailed to the visitor.** Sending the link to the address typed into
the form would let anyone make the site mail anybody: the open relay the rule
above exists to prevent. The link is given on screen instead.

**Limits.**

- Ten downloads an hour per address. This is counted apart from the
  five-minute enquiry limit, so taking two brochures is fine.
- `define('WASP_DOWNLOAD_NOTIFY', false);` stops the lead email. The file is
  still served.
- If the relay is down the visitor still gets the file; the lead is logged
  as `lead=FAILED`.

**Moving from Gravity Forms.**

1. Find the files the old form handed out. They are usually in the Media
   Library, which means they were public all along at
   `wp-content/uploads/...`.
2. Copy each one up and offer it with `wp-downloads.sh add`.
3. Replace the Gravity Forms form on the page with the snippet it prints.
4. Delete the old copy from the Media Library (`add` reminds you), then
   deactivate Gravity Forms.

Gravity Forms keeps every entry in the database; WASP keeps none: your mailbox
is the record. If the old entries matter, export them from Gravity Forms
before it goes.

| Redirect | Meaning |
|---|---|
| link to the file | Delivered |
| `?sent=invalid` | Name or email missing, or the form names a file that is not offered |
| `?download=expired` | The link is over an hour old: fill the form again |
| `?download=invalid` | The link was changed |
| `?download=missing` | The file was removed, or the folder is open to direct requests (see the log) |

### If it stops working

Every send and failure is logged with the `[wasp-contact]` tag (downloads:
`[wasp-download]`, each link issued and each file served), so the absence of
those lines is itself the signal:

```sh
doas grep -E 'wasp-contact|wasp-download' /home/wpuser/wp/logs/php-errors.log | tail
doas wp-mail.sh doctor          # the relay itself
```

One failure mode worth knowing: the rate limit keys on `REMOTE_ADDR`. Behind a
reverse proxy that is only the real client if `mod_remoteip` is working — check
with `wp-hardening.sh proxy-check`. If it is not, every visitor shares one
bucket and a single submission blocks everyone for five minutes.

## Site options: comments, WebP, a maintenance page, statistics (10.38)

Four things a WordPress site usually gets from four plugins (Disable Comments,
an image converter, a maintenance-mode plugin, an analytics plugin): four
admin screens, four update streams, four entries in the vulnerability
databases, for what comes to a few filters. WASP does them with one
mu-plugin, `10-wasp-site.php`, and one tool on the VM, `wasp-site.sh`.

```sh
doas wasp-site.sh status                       # all four, as they are now
doas wasp-site.sh comments off                 # or: comments on
doas wasp-site.sh webp on                      # or: webp off
doas wasp-site.sh maintenance on --message "New menu Friday. Back at noon." --until 2h
doas wasp-site.sh maintenance off
doas wasp-site.sh maintenance preview          # the address that shows it to you
doas wasp-site.sh analytics umami https://stats.example.com/script.js 94db1cb1-74f4-4a40-ad6c-962362670409
doas wasp-site.sh analytics off
```

The menu has them all under **9) Site options**, each with a help card.

**Where the settings live.** `/home/wpuser/wp/secrets/site.ini`, mounted
read-only into WordPress and written only by `wasp-site.sh`. Not in the
database and not in wp-admin, for the same reason as the alert settings:
someone with a stolen administrator password cannot reopen comments to spam,
take the site down, or point the statistics tag at a script of their own.
A change takes effect on the next page load.

**What a site starts with.**

| | New install | Import (`wp-import.sh`) | Upgraded from an earlier WASP |
|---|---|---|---|
| Comments | off (the installer asks; Enter keeps them off) | off | as before (on) |
| WebP | on | on | as before (off) |
| Maintenance | off | off | off |
| Umami | if given at install | none | none (the menu offers it after an upgrade) |

An upgrade writes no settings: with no `site.ini` the plugin leaves WordPress
exactly as it was. The upgrade prints the choices, and the main menu shows
**New: 9) Site options** until something is set. An import, or a second one,
never changes a setting already made on that VM.

### Comments off

Most business sites never use comments, and the comment form is how most spam
reaches WordPress. Off:

- closes comments and pingbacks on every page and post, whatever each one's
  own Discussion setting says;
- hides the comments that exist and shows the count as 0. They stay in the
  database: `comments on` brings them back;
- removes the comment form, the comment feed (404), the pingback methods from
  XML-RPC and the `X-Pingback` header;
- removes the Comments menu, the admin-bar bubble and the Discussion box in
  the editor, and the Recent Comments widget;
- refuses anything posted to `wp-comments-post.php` (403), and the REST API
  refuses too, because both ask whether comments are open.

An import that had comments says how many approved ones are now hidden.

### WebP

From the next upload, JPEG and PNG images are saved as WebP, along with every
resized copy WordPress makes: the images pages actually show, usually a
quarter to a third smaller at the same quality. The file as uploaded is kept
beside them; WordPress records it as the image's original (the Media Library
links to it as "Original image"), so nothing is lost.

- Done on the VM by the image library already in the WordPress image (GD or
  Imagick). No outside service, nothing through the egress proxy.
- If the site's PHP cannot write WebP, uploads stay JPEG/PNG and nothing
  breaks. `webp on` asks WordPress and says which.
- Images already in the Media Library are not converted.

### The maintenance page

A self-contained page: the site's name, your message, when it will be back,
two turning gears and a drifting colour field. It loads nothing from
anywhere (no fonts, scripts or images), so it works under WASP's security
header and with nothing else on the site working, and it holds still for a
visitor whose system asks for reduced motion.

- It answers **503 with `Retry-After`**, which tells search engines the outage
  is temporary, `noindex`, and not cached.
- **Anyone signed in who can edit the site sees the real site**, with "Maintenance
  page is ON" in the admin bar, so the work goes on. The login page, wp-admin,
  forms (`admin-post`), `admin-ajax`, cron and the REST API keep working.
- `--message` is plain text, up to 300 characters, shown exactly as typed.
- `--until` takes `90m`, `2h`, `1d` or a time on the VM's clock (`"2026-12-12
  12:00"`). It sets the "Expected back" line and `Retry-After`. The page
  **does not switch itself off** when that time passes; `maintenance off`
  does, and checks the site answers normally again.
- `maintenance preview` gives `https://<site>/?wasp-maintenance=preview`,
  which shows the page to someone signed in as an editor, whether or not it
  is on. Nobody else can call it up.

### Visitor statistics with Umami

[Umami](https://umami.is) counts visits, pages, referrers and devices without
cookies or personal data, from your own Umami server or Umami Cloud, so it
needs no cookie banner. It replaces Google Analytics, Jetpack Stats,
MonsterInsights and Site Kit: plugins, cookies and someone else's server.

- Give the tracker script URL and the website ID (in Umami: Settings >
  Websites > Edit > Tracking code). `--host-url` if Umami collects at a
  different address than the script's.
- **Why the security header and not egress.** The visitor's browser fetches
  the tracker from Umami and reports to it directly; the VM never talks to
  Umami. So `wasp-site.sh` adds the Umami server to WASP's security header
  (`script-src` and `connect-src`, through `wp-hardening.sh embeds`), restarts
  WordPress once, and records what it added. `analytics off`, or moving to
  another Umami server, takes exactly that back out.
- Umami Cloud's tracker has reported to `api-gateway.umami.dev` rather than
  `cloud.umami.is`, so that is allowed with it. If the dashboard stays empty,
  `doas wp-hardening.sh embeds report` names whatever the browser blocked.
- People signed in to edit the site are not counted (`--track-editors` counts
  them). The maintenance page carries no tracker.
- Only an https URL of plain characters and a UUID are accepted, by the tool
  and again by the plugin, so a setting edited by hand cannot put anything
  else into the page.

Set at install (the installer asks), from the menu (Site options 9), after an
upgrade (the menu offers it when a site has none), or with the command above.

## Search engines without an SEO plugin (10.39)

Most of an SEO plugin is a writing aid: readability scores, keyword
traffic lights, upsells. The part a site needs to be found is small, and
WordPress already does some of it: the sitemap (`/wp-sitemap.xml`), the
canonical link, the `<title>`, the sitemap line in `robots.txt`. WASP adds
the rest with one mu-plugin, `11-wasp-seo.php`, and one tool, `wasp-seo.sh`:

| What | Where it is set |
|---|---|
| A title and description per page | Each page's **Search & sharing** box in the editor (content: editors set it) |
| How a shared link looks (Open Graph, X cards) | Automatic: the page's title, description and featured image; `share-image` for pages without one |
| The business for Google (JSON-LD on the front page) | `wasp-seo.sh business set`: name, type, phone, address, hours, logo, profiles |
| Article details on posts (JSON-LD) | Automatic |
| Keep a page out of search results | The box's checkbox; also leaves the sitemap |
| Thin pages | Attachment pages lead to the file; date archives are `noindex` |
| Redirects | `wasp-seo.sh redirect add`, answered by Apache before WordPress starts |
| Is the site findable | `wasp-seo.sh check`, every morning; a hidden site is emailed |

Menu: **10) Search engines**.

### Moving a site that had Yoast, Rank Math, All in One SEO or SEOPress

When a site drops its SEO plugin, every custom title and description it had
usually goes with it, and its search listings change a few weeks later.
WASP reads what those plugins left in the database instead:

- titles and descriptions from each one's own fields (All in One SEO's
  table, and its older post fields, too);
- their placeholders expanded: `%%title%% %%sep%% %%sitename%%` (Yoast and
  SEOPress), `%title% %sep%` (Rank Math), `#post_title #separator_sa
  #site_title` (All in One SEO), with the separator the old plugin used;
- "noindex" per page, the front page's title and description, and category
  titles and descriptions;
- the redirects in Redirection, Rank Math and Yoast Premium.

Nothing is copied or rewritten, so nothing is lost if you change your mind.
A title written in WASP's box wins over the carried one; the box shows the
carried text as its placeholder, so an editor can see where it comes from.

**While one of those plugins is active, WASP does nothing at all**, so a
page never carries two sets of tags. To hand over:

```sh
doas wasp-seo.sh check     # names the plugin, counts what is carried over
doas wasp-seo.sh switch    # its redirects to Apache, then it (and Redirection) deactivated
```

`switch` deactivates and never deletes: the plugin's data and settings stay,
and reactivating it puts things back. Redirects that are patterns (regular
expressions, "contains") cannot be carried over exactly; it lists them for
you to set by hand.

Old sitemap addresses that were submitted to Search Console
(`sitemap_index.xml`, `post-sitemap.xml` and the like) answer with a 301 to
`/wp-sitemap.xml`, so nothing needs resubmitting.

### The check

```sh
doas wasp-seo.sh check
```

- **Search engines discouraged.** WordPress's "Discourage search engines from
  indexing this site" (Settings > Reading) left on: the usual result of moving
  a site from a staging copy, and it quietly takes a site out of Google. Exit
  code 2, emailed by the daily run, a `seo.indexing` event for the SIEM, and a
  warning on the WASP Hive. `wasp-seo.sh indexing on` fixes it.
- An SEO plugin still in charge, and the way over.
- The sitemap answering, and the old sitemap addresses leading to it.
- Pages without a description (Google then writes its own from the page),
  titles shared by more than one page, pages kept out on purpose.
- No front page description; no business details.
- Redirects still in an old plugin's tables; WASP's redirects not live in
  Apache.

An import (`wp-import.sh`) runs it at the end.

### Business details

```sh
doas wasp-seo.sh business set     # at a terminal: asks each field, Enter keeps, - clears
doas wasp-seo.sh business set --name "Corner Bakery" --type Bakery --phone "+1 555 010 0100" \
  --street "12 Main St" --city Springfield --region IL --postcode 62701 --country US \
  --hours "Mo-Fr 07:00-18:00" --hours "Sa 08:00-14:00" \
  --profile https://www.facebook.com/cornerbakery.example
```

Written as schema.org JSON-LD on the front page, the way Google reads a local
business. `--type` is a schema.org type: `Organization` (the default),
`LocalBusiness`, or a kind of one (`Restaurant`, `Dentist`, `LegalService`,
`AccountingService`, `Church`, `Store`...). Every field is checked before
anything is saved; free text is stored base64, so any punctuation is safe; the
JSON is encoded so no field can close the script tag. Check the result with
Google's Rich Results Test.

### Redirects

```sh
doas wasp-seo.sh redirect add /services/catering-menu /catering/
doas wasp-seo.sh redirect add /old-page https://other-site.example/page --code 302
doas wasp-seo.sh redirect gone /discontinued-product     # 410: gone for good
doas wasp-seo.sh redirect list
doas wasp-seo.sh redirect remove /services/catering-menu
```

- Answered by **Apache, before WordPress starts**: a block of
  `wp-security.conf` this tool owns (`RedirectMatch`), written in place,
  checked with `apache2ctl -t` and put back if Apache refuses it, then a
  graceful reload. The list itself is `/etc/wp-install/seo-redirects`.
- An old path matches in any capitalisation, with or without a trailing slash;
  a query string is carried on to the new address. A longer path
  (`/old-page/more`) is not caught.
- A path on this site can be given as its full address; it is reduced to the
  path. WordPress's own addresses (`/wp-admin`, `/wp-login.php`, `/wp-json`,
  `/wp-content`...), the login slug, query strings and anything but plain
  path characters are refused, and so is a target that could break out of
  Apache's quotes.
- A redirect that would loop (a to b, b to a) is refused; a chain (a to b,
  b to c) is warned about.

### What is left out, on purpose

- **Readability and keyword scoring.** A writer's aid, not something the
  site needs to run.
- **IndexNow.** Google does not use it, spam cleanups keep finding its log
  full, and the sitemap covers the rest.
- **Search Console verification tags.** Verify with a DNS TXT record: no
  plugin, no tag, and it covers every address of the domain.

## PHP process-execution functions

`disable_functions` blocks `system()`, `shell_exec()`, `exec()`, `proc_open()`
and their usual fallbacks. It is the single highest-value line in the PHP
config, and it is on by default.

Nearly every off-the-shelf PHP webshell — c99, r57, WSO and the hundreds of
variants dropped through a vulnerable plugin — calls one of these within its
first few lines. Blocking them does not stop someone writing a bespoke shell,
but it breaks the commodity ones outright, and commodity is what actually lands
on a WordPress site.

**WordPress core needs none of them.** What can need them: image-optimisation
plugins that shell out to `jpegoptim`, some backup plugins that call `mysqldump`
or `tar` directly, and a few server-status plugins. If one of those fails with
"call to undefined function", this is why.

```sh
doas wp-hardening.sh status                # see the current state
doas wp-hardening.sh disable php-exec      # allow them (reduces hardening)
doas wp-hardening.sh enable  php-exec      # block them again
```

Before turning it off, it is worth asking whether the plugin that needs shell
access is worth the exposure — usually there is an alternative that does the
same job in PHP.

## Changing the backup destination or credentials

Both have commands. Neither needs an editor:

```sh
doas wasp-offsite-backup.sh set-destination     # remote:bucket/prefix
doas wasp-offsite-backup.sh set-credentials     # access key + secret
```

Each keeps the previous config as `.prev`, and **tests the new value against
the destination before reporting success** — so a wrong bucket or a token
scoped to the previous one is caught immediately rather than at the next
scheduled backup.

### Worked example — changing the bucket on Cloudflare R2

Say the current destination is `wasp-s3:test/wasp/ctrl` and the bucket is
moving to `testpress`. `set-destination` shows you the parts before it asks:

```
Current destination:  wasp-s3:test/wasp/ctrl

  which is made up of:
    remote    wasp-s3       the rclone remote — normally leave this alone
    bucket    test          your bucket at the storage provider
    prefix    wasp/ctrl     a folder path inside the bucket; nothing depends on it

  To change only the bucket to (say) 'testpress', enter:
      wasp-s3:testpress/wasp/ctrl
```

So the answer is `wasp-s3:testpress/wasp/ctrl`. The remote name stays; only the
bucket changes. The prefix is an arbitrary folder path — keep it or change it,
nothing reads meaning into it.

**Two things fail identically to a typo, and both are worth checking first:**

- **The bucket must already exist.** Object storage will not create it on first
  write.
- **The API token must be scoped to the NEW bucket.** A token scoped to the old
  one returns **403, not 404** — the provider will not confirm a bucket exists
  to a caller that cannot see it, so it is indistinguishable from wrong
  credentials. This has cost real time; check the token's bucket scope before
  concluding the keys are wrong.

Then confirm:

```sh
doas wasp-offsite-backup.sh doctor    # tests listing and reading separately
doas wp-db-backup.sh                  # forces a real push
```

`doctor` reports listing and reading as separate results deliberately. If it can
list buckets but not read inside the new one, that is token scope — not the
path and not the keys.

### The one thing with no command

**The age encryption recipient.** Rotating it makes every backup already at the
destination unreadable with the new key; the old ones need the old key,
permanently. `wp-rotate-secrets.sh` refuses to touch it for that reason, and
there is deliberately no `set-recipient`.

If you genuinely need to change it, `wasp-offsite-backup.sh init` re-runs the
whole setup — and file the old private key regardless of what else changes, or
everything already sent is orphaned. See [KEY-CUSTODY.md](docs/KEY-CUSTODY.md).

## When a blocker no longer applies

A PRODUCTION-BLOCKER is written when a fail-closed control does not pass at
install, and `validate-wordpress.sh --check` reports CRITICAL while the marker
exists. Blockers are not re-tested on their own, so once you fix the underlying
condition the marker keeps reporting it.

```sh
doas wasp-triage.sh --recheck-blockers
```

That re-tests each recorded blocker against the running system, clears the ones
genuinely resolved, keeps the ones that are not, and removes the marker only
when the file is empty. It is on the Testing menu, and `--check` names it in its
own output.

This exists because a stale blocker is as damaging as a missing one. Seen on a
real VM: full validation passed 53 of 53 with MFA enforced and active, while
`--check` still reported CRITICAL from a blocker written before the plugin was
installed by hand. A marker that cries wolf trains an operator to read past the
one thing designed to be unmissable.

## Commercial themes and plugins

Two things are needed for a paid theme like Divi or Elementor Pro: getting it
installed, and letting it reach its licence server so it keeps receiving
security fixes.

### Getting files onto the VM

**`scp` without `-O` will fail against this VM.** You get:

```
subsystem request failed on channel 0
scp: Connection closed
```

That is not a network fault, a key problem or a permissions issue, and it looks
like all three. OpenSSH 9 and later use the SFTP protocol for `scp` by default.
This VM's `sshd_config` is written from scratch by the installer and declares no
`Subsystem sftp`, so there is no `sftp-server` for the client to talk to.

**Use `scp -O`.** It works on every install with nothing to add:

```sh
scp -O local-file.zip admin@your-vm:/var/lib/wasp-import/incoming/
scp -O -r local-directory/ admin@your-vm:/var/lib/wasp-import/incoming/name/
```

`-O` forces the original SCP protocol, which needs no subsystem. OpenSSH
considers that protocol outdated, and it is nonetheless the option that works
here without installing anything.

**`rsync` is NOT installed by default.** It is added only when the off-site
backup method is `rsync`; an `s3` or `rclone` install does not have it, and
the failure is remote-side and easy to misread:

```
sh: rsync: not found
rsync: connection unexpectedly closed (0 bytes received so far) [sender]
```

That says the VM has no `rsync`, not that anything is wrong with the transfer.
If you want it — worth it for large or repeated transfers, since it shows
progress and resumes:

```sh
doas apk add rsync                       # on the VM, once
rsync -avP local-file.zip admin@your-vm:/var/lib/wasp-import/incoming/
```

It is not installed by default deliberately: every additional binary reachable
over SSH is surface on a VM built to minimise that, and `scp -O` covers the
same ground. Adding it is a reasonable choice, not a fix for something broken.

**Two things that cost a real operator a round trip each**, worth stating
because neither produces a helpful error:

- **Filenames are case-sensitive at both ends.** `divi.zip` and `Divi.zip` are
  different files. `scp` reports `stat local "divi.zip": No such file or
  directory`, and `install-file` reports `No such file` for the same reason —
  correct, and easy to read as the transfer having failed.
- **Use an absolute local path** when the shell's working directory is not
  obvious, particularly on removable media.

If you would rather have the SFTP subsystem enabled, that is a deliberate
choice rather than an oversight: it adds another binary reachable over SSH on a
VM built to minimise exactly that. `rsync` and `scp -O` both work without it.

### Installing one

Under `DEPLOYMENT_PROFILE=production`, `DISALLOW_FILE_MODS` is set, which
removes **Plugins → Add New**, **Appearance → Themes → Add New** and the upload
form from wp-admin entirely. That is deliberate — a hijacked admin session
cannot install arbitrary PHP — but you still need a way to install a legitimate
theme. Two options:

```sh
# Preferred: install from a file, no hardening change at all
scp -O divi.zip admin@your-vm:/var/lib/wasp-import/incoming/
# -O is required — see "Getting files onto the VM" for why
doas wp-plugins.sh install-file /var/lib/wasp-import/incoming/divi.zip --activate

# Or lift the restriction, upload in wp-admin, then put it back
doas wp-hardening.sh disable file-mods
doas wp-hardening.sh enable  file-mods
```

Both are in `wasp-menu` → Security. The first is preferred because it never
lowers the hardening: `wp-cli` is explicitly unaffected by `DISALLOW_FILE_MODS`
(WordPress documents language installs as the sole exception), so the console
path keeps working while the admin UI stays closed.

### Updating one

`DISALLOW_FILE_MODS` removes the **update** UI as well as the install UI. A
commercial theme with a newer version available will show no update section, no
"update now" link, and no notification — even when the licence is entered
correctly and the vendor's servers are reachable.

That is the control working, and it is easy to misread as an egress problem.
Reported from a live VM: Divi 4.27.4 installed, 4.27.8 available, licence
accepted, Squid allowing `.elegantthemes.com`, information fetching correctly —
and no update section anywhere. Nothing was broken.

**Preferred: install the new version over the old one.** No hardening change:

```sh
# download the new zip from the vendor, then
# scp -O works on every install. rsync is only present when the off-site
# backup method is rsync; see "Getting files onto the VM".
scp -O Divi-4.27.8.zip admin@your-vm:/var/lib/wasp-import/incoming/

# scp also works, but ONLY with -O. Without it you get:
#     subsystem request failed on channel 0
#     scp: Connection closed
# OpenSSH 9 and later use SFTP for scp by default, and this VM's sshd_config is
# written from scratch without a Subsystem line — so there is no sftp-server to
# answer. -O forces the original SCP protocol, which does not need it.
scp -O Divi-4.27.8.zip admin@your-vm:/var/lib/wasp-import/incoming/
doas wp-plugins.sh install-file /var/lib/wasp-import/incoming/Divi-4.27.8.zip
```

`install-file` replaces an existing theme in place — wp-cli reports *"Removing
the old version of the theme"* and keeps your settings, since Divi stores those
in the database rather than in the theme directory.

**Or lift the restriction, update in wp-admin, and put it back:**

```sh
doas wp-hardening.sh disable file-mods
#   update in Appearance → Themes, then immediately:
doas wp-hardening.sh enable  file-mods
doas wp-hardening.sh status          # confirm it went back
```

The second path is what most people reach for and it is the weaker of the two.
It opens arbitrary PHP installation for as long as it is left off, and the risk
is not the update — it is forgetting to re-enable. `wp-hardening.sh status`
reports the current state, and the weekly checklist asks about it for exactly
this reason.

**Neither path lets the vendor auto-update.** That is intentional. Automatic
theme updates mean a third party can push code into a client site without
anyone reviewing it, which is the supply-chain risk this platform exists to
narrow. Updates here are deliberate, and they happen when you decide.

`install-file` takes a **local file only** — never a URL. That is not
awkwardness for its own sake: `wp-plugins.sh install <slug>` exists precisely
because its source is always the official directory over TLS, and accepting an
arbitrary URL would collapse that into "download and run anything". Here the
trust decision is made off-box by a human at `scp` time. Pass `--sha256 <hash>`
and it verifies before installing; without one it records the hash it saw, so
what was installed can be compared later against what the vendor shipped.

**Do not commit the .zip to your repository.** It freezes the theme at one
version while the vendor keeps shipping fixes, adds tens of megabytes to git
history forever, does not save the licensing step (each site still needs its own
vendor API key), and redistributes a commercial product under your name — the
GPL covers the code, not the trademark. Keep it in your own asset store and
copy it per install.

### Letting it update

A paid theme that cannot reach its licence server installs fine and then never
updates, which for a page builder means it silently stops receiving security
fixes. The installer asks which builder you use and allows only that one through
the egress proxy. To add another later:

```sh
doas wasp-egress.sh allow .elegantthemes.com --permanent    # Divi
doas wasp-egress.sh allow .elementor.com --permanent        # Elementor
doas wasp-egress.sh discovery                               # what the site actually reaches
doas wasp-egress.sh reconcile                               # what the plugins installed here need
```

Without `--permanent` an `allow` closes again within the hour, which is right
for a one-off and wrong for a vendor the site updates from.

Nothing is allowed that you did not ask for. Every entry is a destination a
compromised WordPress may reach, so a builder you do not run is pure surface.

## Letting an outside developer in, briefly

A web developer who needs wp-admin for a few days is a routine request with a
routinely permanent outcome: the IP goes into the allowlist, the work
finishes, and the entry stays — because removing it is a separate task nobody
is assigned and nothing reminds anyone of. Allowlists accrete, and every
stale entry is a way into wp-admin that no longer has an owner.

```sh
doas wasp-temp-access.sh grant webdev 2 203.0.113.10 198.51.100.7
doas wasp-temp-access.sh list            # what is open, and when it closes
doas wasp-temp-access.sh revoke webdev   # close it early
```

The grant and its revocation are created by the same command. The expiry is
scheduled the moment access opens and does not depend on anyone remembering.

It writes **both** admin layers, which is the part that catches people out.
Admin is gated by the IP allowlist *and* by the GeoIP country test, and those
combine rather than override (see ARCHITECTURE.md §9.1). A developer outside
your permitted country added only to the allowlist still gets a 403, and it
looks exactly like the grant failing. It also refuses windows longer than 30
days and CIDRs wider than /16, config-tests before reloading Apache, and
rolls the grant back if the public site stops answering.

An IP exemption is not a login. They still need a WordPress account, with the
least role that does the job, and if MFA is enforced it applies to them. The
expiry closes the door; it does not take back the key — delete the account
when the engagement ends.

## Capturing a session for review

When something needs a second pair of eyes — a failed install, a control misbehaving, "did this do what I think" — the most useful thing to hand over is exactly what you ran and exactly what the machine saw. `wasp-capture.sh` records that and bundles it into one file you can attach in a browser.

```sh
wasp-capture.sh start debugging-403     # opens a recorded shell; do your work
exit                                     # leave the recorded shell
wasp-capture.sh stop                     # gathers diagnostics, bundles, redacts

wasp-capture.sh report                   # no session — just the VM's current state
wasp-capture.sh oneshot -- wasp-egress test   # record a single command
```

The bundle contains an environment snapshot, the full `wasp-testreport.sh` diagnostic, your session transcript, and recent firewall/egress/CrowdSec log lines — each **redacted by value** for every secret the installer knows about (passwords, API keys, the age recipient, any private key you pasted), replaced with `«REDACTED:NAME»` markers.

It wraps `script` (already on the VM — no new dependency), not asciinema, and **uploads nowhere**: the bundle is a local file you decide where to send. That matters because a raw transcript on a WASP VM contains client IPs and hostnames, which under GDPR is personal data the moment it leaves the machine — public recording services are the wrong place for it. Redaction is automatic, but skim the bundle before sending: you are the last check.

```sh
scp -O admin@your-vm:/var/tmp/wasp-capture-\*.tar.gz .
```

## Testing it from the outside

Everything in this repository checks that a control is **configured**. Nothing in it can check that the control has an **effect**, and that distinction is where every defect found on a live WASP install has lived.

The reason is structural, not an oversight. The VM is on the LAN and is almost certainly on its own admin allow list, so admin endpoints answer when it asks — the same endpoints an outside client is refused. An on-box check cannot tell those two situations apart, so a green report is not a tested perimeter.

The external harness that did this moved out of this repository in 10.5 and is now a separate project. It was never installed on the VM by design: a compromised box should not come with a scanner already on it.

```sh
wasp-testreport.sh --perimeter https://your-site.example
```

still produces a perimeter section, which now tells you what to run and why it has to run from elsewhere.

**Where you run it from is the whole point.** From an allow-listed address wp-admin answers, which is correct and proves nothing. From anywhere else it must be refused. The difference between those two runs *is* the access control, demonstrated rather than asserted — and running only the first is how a site ships with an admin surface open to the internet and a full set of passing checks.

## Multiple SSH keys

The installer takes as many public keys as you want. Paste one, press Enter,
paste the next; a blank line finishes. A path loads **every** key in the file,
so `~/.ssh/authorized_keys` is a valid single answer, and `del N` removes one
before you commit to it.

```
  Key or file path (blank = use a password instead) : ssh-ed25519 AAAA… work@laptop
  ✔  [1] 256 SHA256:Hq3f… work@laptop (ED25519)
  Another key or path (blank = done, 'del N' removes one) : ~/.ssh/id_ed25519.pub
  ✔  [2] 256 SHA256:9kPx… admin@workstation (ED25519)
  Another key or path (blank = done, 'del N' removes one) :

  2 key(s) will be installed for the admin account:
    1. 256 SHA256:Hq3f… work@laptop (ED25519)
    2. 256 SHA256:9kPx… admin@workstation (ED25519)
```

One key per VM is the wrong shape for how these are actually administered — a
workstation and a laptop, an operator and a colleague, a long-lived key and its
replacement during a rotation. The alternatives were sharing one private key
between machines, or editing `authorized_keys` over an SSH session that the
edit can break.

Any of the installed keys can log in and **each is equally privileged.** There
is no per-key restriction unless you add an options prefix yourself, which is
accepted:

```
restrict,from="10.0.0.0/8" ssh-ed25519 AAAA… jumpbox-only
```

### Every key is validated, and here is why

Supplying any key switches password authentication **off for the whole VM**. So
an unusable `authorized_keys` is not a degraded login — it is a VM with no
network access at all, reachable only from the Proxmox console. The installer
therefore refuses what cannot work rather than writing it:

| Pasted | Result |
|---|---|
| a **private** key | refused, loudly — see below |
| a fingerprint (`SHA256:…`) | refused; it identifies a key, it cannot authenticate one |
| a truncated key | refused; `sshd` would silently ignore the line |
| prose, or an unknown type | refused |
| the same key twice, different comments | de-duplicated on the key itself |

**The private-key case is the one worth refusing loudly.** It fails three ways
at once: `sshd` ignores the line so there is no login, password auth is already
off so there is no fallback, and the private half is now on the VM's disk and
in the install log. The first two are an outage; the third means that keypair
is compromised and needs regenerating, not re-pasting.

The prompt always said "never paste the private half". That was advice. It is
now a control, asserted in three places — the prompt, the point in `lib/05`
where `authorized_keys` is written, and `install.sh`'s contract preflight for
the preset path. If nothing usable survives to the write, the build is
**refused** rather than producing a VM only the console can rescue.

### Presets, for a fleet

```sh
export WASP_SSH_KEY_FILE=~/.ssh/wasp_authorized_keys   # every key in the file
# or, inline, newline-separated:
export WASP_SSH_KEYS='ssh-ed25519 AAAA… work@laptop
ssh-ed25519 AAAA… home@desktop'

sudo -E ./install.sh
```

The same keys belong on every tenant behind one proxy, and retyping them ten
times is how key nine ends up subtly different from key one. `install.sh`
refuses a missing or unreadable file before the build starts — silently loading
nothing would mean falling back to a password, or stopping to ask, neither of
which is what a runbook claiming to preset keys says happens.

### Adding a key later

The installer sets the initial set; afterwards it is an ordinary
`authorized_keys` file:

```sh
doas -u <admin> tee -a /home/<admin>/.ssh/authorized_keys
# paste the new key, then Ctrl-D
```

Append, never overwrite, and keep the session you are editing from open until
you have proved the new key works from a **second** terminal. An overwritten
`authorized_keys` plus a closed session is the Proxmox console.

## Rotating credentials

The incident playbook says to rotate everything after a compromise. This does it, across every place each secret is stored — a database password lives in the container environment *and* the MariaDB grant, and missing one copy means either a broken site or a credential the attacker still holds.

```sh
wp-rotate-secrets.sh status           # what can be rotated, and the right order
wp-rotate-secrets.sh salts            # instant, logs everyone out (stolen cookies die)
wp-rotate-secrets.sh db               # kept in sync across env + MariaDB, verified, rolls back on failure
wp-rotate-secrets.sh smtp           # prompts; after you change it at the relay
wp-rotate-secrets.sh all              # salts + db
```

`wp-rotate-secrets.sh` changes MariaDB first, then the environment, then restarts WordPress — an order that keeps the site serving throughout, because MySQL doesn't drop the live connection when the password changes. It verifies the new password authenticates *before* committing and restores the old one if it doesn't.

**It will not rotate the age backup key**, and says so loudly: every existing backup was encrypted to the current key, so a new one makes your whole history unreadable. That needs a re-encryption workflow, not a rotation.

## Monitoring from outside

```sh
validate-wordpress.sh --check
# OK - containers up, db answering, disk 27%, backup fresh   (exit 0)
```

One line, standard exit codes — 0 healthy, 1 degraded, 2 critical — so Nagios, Zabbix, Checkmk or a plain cron poller can watch the VM without parsing anything. It checks the four things worth paging on: containers up, database answering, disk under 90%, newest backup under 26 hours. The full report is for humans; this is for a machine that only needs a number.

Pair it with the [heartbeat](#knowing-it-is-still-there) — this tells an external monitor the VM is *unhealthy*; the heartbeat's absence tells it the VM is *gone*. Different failures, both worth catching.

## If you are locked out

The two commands most worth knowing before you need them. Both keep a
timestamped backup and validate before applying.

```sh
wp-hardening.sh web-list                    # who may reach ports 80/443
wp-hardening.sh web-allow 192.168.1.50      # add a direct path for yourself
wp-hardening.sh admin-rule show             # the wp-admin authorization rule
wp-hardening.sh admin-rule simple           # temporarily relax it to isolate a fault
```

**`web-allow` is the one that solves the common case.** Restricting 80/443 to the reverse proxy alone means every admin request depends on the proxy passing `X-Forwarded-For` correctly. When that breaks you get a **403 on a site that otherwise looks completely healthy** — and no obvious cause, because nothing is wrong with WordPress.

Allowing your own address to reach the VM **directly** removes that dependency entirely: a direct request has no proxy in the path, so there is nothing to substitute and nothing to get wrong. External visitors still have to come through the proxy, because their addresses are not on the list.

It edits both the input and forward rules — editing one leaves them disagreeing, and the forward rule is the one that actually decides for a published container port. It refuses to remove the proxy's own address, since that takes the site offline for everyone rather than just you.

**`admin-rule simple`** temporarily drops the fail-closed `Require not ip <proxy>` clause, to establish whether that rule is the cause of a 403. It says plainly that it restores fail-**open** behaviour and is for isolating a fault, not for living in. `admin-rule strict` puts it back.

Console access via `qm terminal <VMID>` on the Proxmox host always works — root SSH is disabled, the console is not, and that is deliberate.

## Knowing it is still there

Every other check in this project runs **on** the VM — so a VM that is powered
off, unreachable, or on a dead hypervisor reports nothing at all. Silence and
health look identical.

```sh
wp-notify.sh --heartbeat-url https://hc-ping.com/<uuid>
wp-notify.sh --heartbeat        # test it now
```

Pings an external dead-man's-switch every 10 minutes — [healthchecks.io](https://healthchecks.io) is free, Uptime Kuma works, anything that alerts on **absence** does. The absence of a ping is the signal, which is precisely what an on-box check cannot produce.

It verifies WordPress actually serves and MariaDB answers **before** pinging. A heartbeat that only proved cron was running would report healthy through a completely broken site — worse than none, because it converts a real outage into a false assurance.

Set the check's period to 15 minutes with a 30-minute grace, so two consecutive misses alert rather than one slow run.

### Certificate expiry

```sh
doas wp-hardening.sh tls              # the site's domain and www
doas wp-hardening.sh tls shop.example.com    # one name only
```

TLS terminates at the proxy, so the VM cannot see its own certificate — this checks the public endpoint, which also confirms the domain resolves and the proxy answers.

It checks what a browser checks, for **both names**, the bare domain and `www` (or the bare domain when the site's address is `www`):

- **days left**: warned at **14**, not 30. Let's Encrypt renews at 30, so warning there fires on every healthy certificate and gets ignored within a week. At 14, automatic renewal has had time to run and hasn't;
- **the chain**: a proxy serving the certificate without its intermediate is refused by many browsers however far off its expiry is;
- **the name**: a certificate that does not cover `www`, or a `www` host on the proxy with its own lapsed certificate, fails for everyone who types www. Until 10.28 only the bare name was checked; a missing `www` on a client's certificate was found by the link checker, not by this;
- **reachability**: the daily check (09:00) used to exit with no alert when it could not connect, on the one path whose job is alerting. It now tries again 30 s later, then mails.

A `www` with no DNS record is skipped, and says so; the site's own name with none is a problem. One mail covers every name, at most once in 72 hours.

The address comes from DNS, not `/etc/hosts`. The loopback entry the installer can write so WP-Cron keeps working (`LOOPBACK_HOSTS`) pointed this check at the VM itself, which has no certificate, so it failed every day in silence. Where the VM's VLAN cannot reach the public address, point the check at the proxy's inside address: `TLS_CHECK_ADDR=10.x.x.x` in `vars.sh` (SNI still names the site). `TLS_CHECK_NAMES` overrides the list of names. Menu: Health, 6.

### After a reboot

`wp-container` waits before starting WordPress until **WordPress could connect**: its own database user, its own database, and a query that InnoDB answers. The check is `mariadb-health-check.sh --wait`, for up to 120 s (`WASP_DB_WAIT`), then WordPress starts anyway so a real fault shows as one. The wait it replaced asked whether root's `ping` answered, which happens before InnoDB is ready and before WordPress's user can log in. That gap is when a rebooted site said "Error establishing a database connection". A VM built before 10.28 gets the wait from its upgrade step. Menu: Health, 7 runs the same wait by hand.

## When something reports a finding

**[INCIDENT-PLAYBOOK.md](INCIDENT-PLAYBOOK.md)** — what each alert actually means, what to do first, and what *not* to do. Several of the tempting wrong moves destroy the evidence needed to stop a repeat.

Covers CRITICAL malware findings, vulnerability findings, backup failures, integrity failures and being locked out — plus a RACI so it's settled in advance who decides to take a site offline. At 02:00 is the wrong time to discover nobody can authorise it.

---

## Architecture

Four diagrams — components and trust boundaries, what a request passes through, the install flow, and the update/rollback path — are in **[ARCHITECTURE.md](ARCHITECTURE.md)**. They render on GitHub.

The one structural fact worth stating here: **MariaDB has no route to the internet and no host port.** It sits on a Podman `--internal` network, so a compromised WordPress cannot reach past it, and the database stays unexposed even if a firewall rule is wrong.

---

## Repository Structure

`install.sh` is a thin entry point. It sources `lib/*.sh` in numbered order to
build and inject the VM, and copies `payload/` onto the VM disk for the
in-VM installer to use on first boot. Nothing here is meant to be run out
of order or in isolation — each numbered file depends on variables and
functions earlier files set up, same as it would in one unsplit script.

Run standalone (the curl one-liner in [Quick Start](#quick-start)) with no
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

## Architecture

```mermaid
flowchart TB
    client(["Client browser"])

    subgraph host["Proxmox VE host"]
        nft["nftables — L1<br/>SSH + Web CIDR filtering"]

        subgraph vm["Alpine Linux VM — rootful Podman"]
            subgraph frontnet["wp-front · 10.89.10.0/24"]
                wp["wordpress container<br/>Apache + PHP 8.3<br/>--cap-drop ALL"]
            end

            subgraph dbnet["wp-db · 10.89.20.0/24<br/>--internal, no egress"]
                wp2["wordpress<br/>(second network leg)"]
                db["mariadb container<br/>--cap-drop ALL"]
            end

            cs["crowdsec container<br/>--network host<br/>LAPI on 127.0.0.1:8080"]
        end
    end

    client -->|"80 / 443"| nft
    nft --> wp
    wp === wp2
    wp2 -->|"3306, via aardvark-dns"| db
    wp -.->|"access.log"| cs
    cs -.->|"bans pushed via cs-firewall-bouncer"| nft
```

The key design decision is the **network split**. Earlier versions put WordPress and MariaDB on one flat network with a route to the internet — "no host port" kept MariaDB safe from *inbound* scans, but a compromised WordPress container still had a clear L2 path to the database subnet, which itself could still reach out. `wp-db` is created with `--internal`, so Podman/netavark never configures a route out of it at all, regardless of nftables state — MariaDB (and WordPress's second leg) has no egress, full stop. `mariadb` is also given an explicit `--network-alias` on `wp-db`, so DNS resolution of the hostname `mariadb` doesn't depend on it happening to be the container's `--name`.

One consequence of running container-to-container DNS over a bridge gateway is worth calling out explicitly, because it caused a real install failure in the field: Podman's DNS resolver (aardvark-dns) runs *on the host*, bound to each network's gateway IP. A container's DNS query is therefore a packet hitting the host's own input chain, not the forward chain — so the host firewall has to explicitly permit it, or WordPress can never resolve `mariadb` even though MariaDB itself is perfectly healthy. The generated nftables ruleset now carries that accept rule (and the equivalent for DHCP) for both subnets, and it's syntax-checked with `nft -c` before it's ever loaded, so a malformed rule can't half-load and leave the firewall broken.

The other standing design decision is **rootful, not rootless, Podman** (see [Known Limitations](#known-limitations) for why rootless was removed). Every container still gets `--cap-drop ALL` plus only what it specifically needs: MariaDB adds back 5 capabilities and is isolated to `wp-db` (`--internal`, no host port, no egress); WordPress adds back 6, including `NET_BIND_SERVICE` — needed because Apache binds port 80 inside the container's own network namespace even with `-p 80:80` (Podman's host-side port publish and Apache's in-netns bind are separate things); CrowdSec runs `--network host` with minimal capabilities and `--read-only`, because it needs the host network namespace to see syslog and write nftables rules directly.

---

## Features

**Provisioning**
- Builds the VM's disk image from Alpine's package repositories (10.43) with the vendored [`alpine-make-vm-image`](lib/vendor/README.md): Alpine 3.25 by default (`WASP_ALPINE_BRANCH=v3.24` for one install builds the previous release), the `linux-lts` kernel, extlinux for BIOS boot, a serial console, ext4 at the VM's full disk size. Every package is verified against Alpine's signing keys as apk installs it; a refused one stops the build before any VM exists. See [The base image](#the-base-image).
- Files are injected directly into the disk image via `qemu-nbd`; no cloud-init is installed.
- Two-stage first-boot installer, fully logged, idempotent enough to resume from `/var/lib/wp-install-stage` if the VM reboots mid-install.
- DHCP or static IPv4 addressing, chosen interactively; auto-detects the next free Proxmox VMID and the right disk options for your storage backend (`nfs`/`dir`/`btrfs`/block).
- Every CIDR/IP prompt (SSH, Web, `wp-admin` CIDR, the extra allowed IP, the reverse-proxy IP) is format-validated at input time, re-prompting on anything malformed, instead of letting a typo reach a security-critical config file.

**Runtime**
- Rootful Podman only — the rootless code path was deliberately removed (see [Known Limitations](#known-limitations)).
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
- [CrowdSec](https://www.crowdsec.net/) with the `apache2`, `wordpress`, `linux`, `sshd` and `http-cve` collections reading the logs, enforced via a native nftables bouncer or upstream at the proxy. Optional **AppSec request inspection** (light ruleset; see [Request inspection](#request-inspection-crowdsec-appsec-optional)). The `appsec-wordpress` rules are installed on every VM, but they inspect requests only when AppSec is on.
- Optional MaxMind GeoLite2 country allow/block-listing at the Apache module level, before PHP ever runs. Credentials are protected via a `--netrc-file`, never on a command line (see [GeoIP Country Filtering](#geoip-country-filtering)).
- A dedicated non-root SSH admin account (`wheel` + `doas`); root SSH login is disabled unconditionally in the normal path.
- Kernel hardening sysctls (`kptr_restrict`, `dmesg_restrict`, `yama.ptrace_scope`, `unprivileged_bpf_disabled`, the `fs.protected_*` family, and more).
- SHA256 digest pinning for all three images, resolved via Skopeo manifest queries rather than full pulls, and validated as a single well-formed digest before use.
- [Trivy](https://github.com/aquasecurity/trivy) HIGH/CRITICAL CVE scanning gates every `update.sh` image swap. The fallback installer is fetched from a specific, audited commit hash rather than a mutable branch, and a scanner failure is reported distinctly from an actual CVE finding rather than the two being conflated.
- [Lynis](https://cisofy.com/lynis/) runs a weekly OS hardening audit for compliance evidence.
- A `standard`/`production` [deployment profile](#deployment-profiles) toggle controls whether a failed image/digest verification is a warning or a hard install-time abort.

**WordPress hardening**
- `DISALLOW_FILE_EDIT`, capped post revisions, minor-only auto-updates, tuned memory limits, `WP_DEBUG` off by default.
- A randomized `wp<6 hex chars>_` table prefix rather than the well-known `wp_` default.
- `wp-config.php`, `readme.html`, `license.txt`, and backup/dotfile patterns blocked at the Apache layer.
- PHP execution blocked inside `wp-content/uploads` — the single highest-impact rule against an uploaded webshell.
- `?author=N` user-enumeration blocked; `xmlrpc.php` blocked by default (toggle-able).
- Security headers via `mod_headers`: CSP, `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy`.

**Day-2 tooling**
- **`wp-mail.sh`** — outbound email status, live test send, reconfiguration, and diagnostics. See [Outbound Email](#outbound-email).
- **`wp-plugins.sh`** — WordPress-level update visibility: plugins, themes, and core. This covers a different layer than `update.sh`, and the difference matters. `update.sh` and Trivy cover the **container image** (OS packages, PHP, WordPress core). Plugins and themes live in the mounted `wp-content` volume, so an image update never touches them — and per Patchstack's *State of WordPress Security in 2026*, of the 11,334 vulnerabilities disclosed in 2025, roughly **91% were in plugins and 9% in themes, with about six in core**. `wp-plugins.sh status` shows what's out of date (including inactive plugins, whose code is still on disk and still reachable); a weekly cron reports pending updates via syslog. It **never auto-updates** — see [Known Limitations](#known-limitations) for why that's deliberate. Runs the official `wordpress:cli` image, digest-pinned like the other three.
- `update.sh` — per-component updates, Trivy pre-scan, an exclusive lock, and a candidate/cutover pattern for WordPress so production never loses port 80 mid-update. `all` and `digest-check` now run every component regardless of an earlier one failing, and print a per-component OK/FAILED summary at the end instead of stopping silently partway through.
- `wp-hardening.sh` — toggle 8G Firewall / xmlrpc / uploads-PHP-execution / `WP_DEBUG`, callable remotely via `qm guest exec`.
- `validate-wordpress.sh` (also `wp-validate`) — live functional checks across every layer, scoped to one area with `--section`, with a concrete copy-paste remediation command attached to every failure.
- `wp-geoip-setup.sh` — a rerunnable, idempotent GeoIP (re)installer.
- `wp-db-backup.sh` — the daily MariaDB backup, verified end-to-end (raw dump → completion-marker check → gzip integrity check → rotate-only-on-success) instead of trusting a piped `gzip`'s own exit code.
- `wp-health-check.sh` / `mariadb-health-check.sh` — the real functional health checks that gate every install-time wait loop and every `update.sh` rollback decision, available as standalone scripts you can run by hand.
- Daily verified MariaDB backups (7-day retention), weekly `podman auto-update --dry-run`, weekly Lynis audit, hourly log rotation.

---

## Requirements

- A Proxmox VE host you can reach as **root** (SSH, or the Proxmox web shell / `qm terminal`).
- `git`, to clone this repository.
- `qm`, `pvesm`, `pvesh` — ship with Proxmox VE.
- `qemu-nbd`, `qemu-img` — `apt install qemu-utils` if missing.
- `openssl`, `curl`.
- Outbound internet access from the Proxmox host (Alpine's CDN) and from the guest during Stage 2 (Docker Hub for images, Alpine repos, GitHub at a pinned commit for the Trivy fallback installer, and MaxMind if GeoIP filtering is enabled).
- A storage target with `images` content enabled (default offered: `local-lvm`).
- A bridge interface (default offered: `vmbr0`), optionally a VLAN tag.
- *(Optional)* a free [MaxMind](https://www.maxmind.com/en/geolite2/signup) account if you want GeoIP filtering.
- *(Optional)* a [CrowdSec Console](https://app.crowdsec.net/) enrolment key if you want the engine auto-enrolled.

---

## Quick Start

On your Proxmox host, as root — either the web UI (select your node → **Shell**) or SSH. Proxmox doesn't ship `git`, so the default path doesn't need it:

```bash
curl -fsSL -O https://raw.githubusercontent.com/ironveilsystems1/WASP/refs/heads/main/install.sh
chmod +x install.sh
./install.sh
```

`install.sh` notices it's on its own (no sibling `lib/`/`payload/`) and fetches the rest of the repository itself — a GitHub-generated tarball, not a `git clone`, so no `git` install is required on the host. That copy lives in a temp directory for the life of the install and is removed automatically when it finishes, same as every other temp file this creates. See [Verifying what you run](#verifying-what-you-run) below for the trust model and how to pin a specific commit instead of always fetching the latest `main`.

If you already have `git`, or want the full commit history for your own review, cloning works exactly the same way and skips the self-fetch entirely:

```bash
git clone https://github.com/ironveilsystems1/WASP.git
cd WASP
./install.sh
```

Either way, there are no command-line flags — everything is prompted for interactively, with sensible defaults shown in brackets that you can accept by pressing Enter. Resource sizing (2 vCPU / 4096 MB / 20G by default) is set in `lib/00-preflight.sh` in `CORES`, `RAM`, and `DISK` if you want different defaults before running it.

### Verifying what you run

The one-liner above downloads over HTTPS, which rules out tampering in transit, from whichever ref `install.sh` is told to fetch — `main` by default, i.e. whatever is on that branch right now. That's the right default for "always get the latest fixes," but it means a future compromise of this repo would be fetched by every install run from that point on, with nothing in the script itself to catch it — the same trust model as any other single-file `curl | bash` installer (Docker's, rustup's, Homebrew's all work the same way). No checksum published in this repo could change that, since a checksum sitting next to the code it's meant to verify only checks the repo against itself.

If you want a fixed, reviewable reference instead of "whatever `main` is today," pin to a specific commit SHA from this repo's own history:

```bash
WPVM_REPO_REF=<40-char-commit-sha> ./install.sh
```

(if you `sudo`'d into root rather than already being root, use `sudo -E` so the environment variable survives)

---

## Login Protection

The login page moves to a slug of your choosing. **The bare slug is the login URL** — `/kestrel`, not `/kestrel-login`.

```
/kestrel            -> the login page
/kestrel/foo        -> wp-admin/foo
/wp-login.php       -> 403
```

A `-login` suffix would defeat the point: anything scanning for paths matching `*login*` finds it in the same pass that finds `wp-login.php`. For the same reason the installer **rejects** slugs containing `login`, `admin`, `auth`, `signin`, `panel`, `dashboard` or `wp-` and asks again — a slug drawn from the wordlist that finds the default path hides it from nobody.



Replaces Limit Login Attempts and similar plugins, in two layers.

**Layer 1 — `02-wpvm-login-guard.php` (mu-plugin).** Progressive lockout: 5 failures in 20 minutes locks the address for 15 minutes, and each subsequent lockout doubles, capped at 24 hours. A fixed penalty is just a rate an attacker plans around — 5 guesses every quarter hour, forever. Doubling makes sustained guessing pointless while a legitimate mistyped password still costs only the base wait.

It also **removes WordPress's username-enumeration leak**: core distinguishes "Unknown username" from "the password you entered is incorrect", which confirms which accounts exist. Both now return identical text.

Tunable from `wp-config.php` without editing the file:

| Constant | Default |
|---|---|
| `WPVM_LOGIN_MAX_ATTEMPTS` | 5 |
| `WPVM_LOGIN_LOCKOUT_SECS` | 900 (15 min) |
| `WPVM_LOGIN_WINDOW_SECS` | 1200 (20 min) |
| `WPVM_LOGIN_MAX_LOCKOUT` | 86400 (24 h) |

### Not banning yourself

CrowdSec bans at **nftables**, which drops every packet from an address — SSH included. Mistype an admin password five times from your workstation and you lose access to the VM entirely, recoverable only from the Proxmox console.

The installer asks for a whitelist and pre-fills it with your reverse proxy and admin IP. **The proxy matters most**: if it's ever banned, the site goes down for every visitor simultaneously, because all traffic arrives from it.

```sh
wp-hardening.sh crowdsec-whitelist list          # whitelist + current bans
wp-hardening.sh crowdsec-whitelist add 203.0.113.4
wp-hardening.sh crowdsec-whitelist remove 203.0.113.4
doas podman exec crowdsec cscli decisions delete --ip 203.0.113.4   # unban without whitelisting
```

Written as a **postoverflow** whitelist, not a parser one. A parser-stage whitelist discards events before they reach a scenario, making whitelisted addresses completely invisible. At the postoverflow stage the alert is still raised and only the ban is suppressed — so if your own workstation is compromised and starts brute-forcing, it appears in `cscli alerts list` rather than having silent free rein. Not locking yourself out and not blinding yourself are both achievable; the parser stage would have traded the second for the first.

Prefer single addresses to ranges. Whitelisting a `/24` trusts every device on it, including the laptop that eventually gets malware.

**Layer 2 — CrowdSec.** The guard logs every outcome in a fixed format; a parser and scenario ship with the VM so CrowdSec reads them and bans the source **at nftables**. That difference matters: layer 1 still pays for a full WordPress bootstrap on every blocked attempt — PHP started, database queried, CPU spent. Under a distributed attack that cost *is* the attack. Layer 2 drops the packet before any of it happens.

```sh
doas podman exec crowdsec cscli decisions list        # who is banned
doas podman exec crowdsec cscli alerts list           # what triggered it
doas podman exec crowdsec cscli decisions delete --ip 203.0.113.4
```

**Why a mu-plugin and not a plugin:** a plugin is another update surface, another CVE surface, and can be switched off from an admin panel an intruder would reach immediately. mu-plugins can't be deactivated from wp-admin and survive core updates.

**`X-Forwarded-For` is deliberately not read in PHP.** `REMOTE_ADDR` is used, because mod_remoteip has already corrected it and only for the one proxy IP you declared trusted. Reading the header directly would accept it from anyone — letting an attacker send a fresh forged address per attempt and never accumulate a count. That's the most common way application-layer login limiters get defeated.

**On XML-RPC:** `xmlrpc.php`'s `system.multicall` allows hundreds of password attempts in a single request, which is how brute-force protection is usually bypassed. This VM blocks it in Apache already — check with `wp-hardening.sh status`.

### Two-factor authentication for administrators

The slug hides the login and the guard slows down guessing, but both still rest on a password. A phished or reused admin password defeats them — which is how most WordPress takeovers actually happen. Optionally (prompted at install), administrator accounts are **required** to have a second factor.

This uses the **Two Factor plugin maintained by the WordPress core contributors** — TOTP, backup codes, and passkeys via its WebAuthn companion — for the actual machinery, and a small WASP mu-plugin (`03-wpvm-mfa-enforce.php`) for the enforcement the plugin deliberately leaves out. Administrators (anyone with `manage_options`) must enrol; everyone else is untouched.

It is built so that **nobody is stranded**, because enforcement without a recovery path is how a lost phone becomes a rebuild. Past the grace window an unenrolled administrator hits a wall from the network, on purpose: no session, no wp-admin, no admin-ajax, no admin-post, no REST. The way back is the console:

- **A grace window.** A new or newly-promoted admin is steered to enrol with an admin notice counting down the days, not blocked on their first login. The window is set at install (default 7 days, capped at 30) and held as a constant so a compromised session cannot widen it.
- **Backup codes count as a factor.** An admin with TOTP plus printed backup codes can get back in from any device — the property that makes requiring 2FA safe. Email-as-second-factor is deliberately *not* sufficient for admins, because the email inbox is usually also the password-reset channel, which would collapse both factors into one.
- **A console recovery path.** If every factor is lost, `wasp-users.sh mfa-reset <login>` resets 2FA for that one user from the VM (below, and the support runbook). It needs root on the VM — an attacker with that already has more than a login — so it is a safe override, never a network-reachable one.

**It closes the side doors, not just the front one.** A second factor on the browser login is meaningless if an admin can authenticate through an API that skips it. XML-RPC is already blocked; the mu-plugin additionally refuses REST-API and application-password authentication for an unenrolled admin past grace, so the enforcement can't be walked around a different channel.

### Getting someone back in

`wasp-users.sh` handles "I can't get in" for any account. Before 10.33 this meant a page of wp-cli in the support runbook: user meta keys deleted by name, a different set for each case, and no way to see which case it was. Now the tool reads the account and shows what is keeping them out, then fixes that.

```sh
wasp-users.sh list                 # administrators: two-factor set up, days left, who is blocked
wasp-users.sh show bob             # one account: two-factor, sessions, any lockout and from where
wasp-users.sh password bob         # emailed reset link, a link for you to send, or a temporary password
wasp-users.sh unlock bob           # the sign-in limit's lockout, and Two Factor's wrong-code delay
wasp-users.sh mfa-grace bob [days] # time to set up two-factor, from now (default the usual window, up to 30)
wasp-users.sh mfa-reset bob        # lost device: authenticator, secret and backup codes removed, a fresh window
wasp-users.sh add jo jo@example.com [--role editor]   # a new account, and a one-time link to set its password
```

- **Name the account any way.** It can be a login, an email address or a user ID. Leave it out to pick from a list. Part of a name lists the matches rather than "not found".
- **Three ways to reset a password.**
  - The emailed link is WordPress's own, so they choose the new password.
  - A link you send them yourself is for when the email is not arriving.
  - A temporary password is shown to you once. It has no `0`, `O`, `1` or `l`, so it can be read out over the phone, and setting it signs out every session they had.
- **It finishes the job.** After a password reset it checks for anything else that would still keep them out: a lockout, which it offers to clear, or a two-factor setup time that ended, which it offers to extend. It also clears the state the Two Factor plugin leaves when it resets a password itself after too many wrong codes.
- **It asks first, for an administrator.** It shows the account and asks you to type the login back. This prompts you to confirm who is asking, since each of these is the one step between a stolen password and a working admin session. Scripts pass `--yes`.
- **A new account without a password anyone knows (10.45).** `add` makes the account — an administrator unless you give `--role` — with a random password, and shows you a one-time link for the person to set their own. It refuses a login WordPress would rewrite, a login or email already in use, and a role that does not exist, and asks you to type the login back first. The link, like the login page, answers only from the admin network.
- **It leaves a record, but not the secret.** Every change goes to syslog (`wasp-users`) and the security event log (`account.created`, `account.password_reset`, `account.unlock`, `account.mfa_grace`, `account.mfa_reset`). Neither ever holds the password or the link.

### wp-cli by hand: `wasp-wp`

For anything the tools do not cover, `wasp-wp` (10.45) is wp-cli against this site:

```sh
doas wasp-wp plugin list --fields=name,status,version
doas wasp-wp comment delete $(doas wasp-wp comment list --status=spam --format=ids) --force
doas wasp-wp search-replace http://example.com https://example.com --skip-columns=guid --dry-run
```

wp-cli is not in the WordPress image; it runs in its own container, sharing the site's network and environment, as the web server's user, with WASP's settings mounted read-only so its must-use plugins behave as they do for the site. Before 10.45 this was a podman line pasted from the support runbook into a root shell, and lost again at every `exit`. Each run is recorded in the security event log (`config.change`, `command=wp-cli`) with the command and subcommand only, never the arguments: `user create` carries a password and `db query` carries data. Updates still go through `wp-plugins.sh`, which checks and records them, and accounts through `wasp-users.sh`.

It needs root on the VM, so none of this is reachable from the network. Menu: 8, Users.

### If MFA does not install by itself

The Two Factor plugin cannot be installed during provisioning: WordPress core
has no database tables until you finish the setup wizard, so there is nothing
to install into. A scheduled hook watches for that and installs it within ten
minutes of setup completing, then clears its own production blocker.

When it does not, these answer why and fix it:

```sh
doas wasp-mfa-deferred.sh --status   # is it scheduled? is crond up? what has it logged?
doas wasp-mfa-deferred.sh --now      # force it, printing what it finds
```

Both are on the Testing menu. `wasp-mfa-deferred.sh --status` exists because the
failure mode is silence: a hook that is not scheduled, a crond that is not running, and a hook
that is simply still waiting all look identical from outside. It reports the
schedule line, whether crond is running, and the last dozen log entries, so the
three are distinguishable in one command.

`wasp-mfa-deferred.sh` now logs every run, including the waiting ones, to
`/var/log/wasp-mfa-deferred.log`. An empty log
used to be indistinguishable from cron never firing at all — which is precisely
the situation that made this necessary.

**How it composes with the rest of this section:** the slug decides *where* the login lives, the guard throttles the *password* attempt on the `authenticate` filter, and 2FA runs *after* a correct password on the login-completion flow. They are sequential stages of one login, not competitors for one hook — verified with a logic-test harness (`test/test-mfa-enforcement.php`, 21 cases) that runs in the check suite, because this exact kind of interaction is where the subtle lockout bugs live.

```sh
wp-plugins.sh install two-factor --activate   # what the installer runs for you
# then, as each admin: log in → profile → enable authenticator → PRINT backup codes
```

---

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

Change it later: `wp-plugins.sh set-key wordfence <token>` then edit `WORDFENCE_FEED` in `/etc/wp-install/vuln-sources.conf`.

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
| **Security alerts** | administrators, sign-ins, credentials, two-factor, plugins, key settings, site down, planted admins, modified files. See [Security alerts](#security-alerts) |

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
doas wp-vuln-cron.sh --digest           # send it now (also menu: Security → 22)
doas wp-vuln-cron.sh --digest --print   # just print it
```

```sh
doas grep wp-vulns /var/log/messages       # what the scan found
doas wp-plugins.sh vulns                   # run it now
```

Clean output means *no disclosed vulnerability in that feed* — not that the site is safe. Around 46% of plugin vulnerabilities have no patch when disclosed, and a plugin nobody has audited has no CVEs by definition.

*Vulnerability data from Wordfence Intelligence; records sourced from MITRE remain © MITRE Corporation. Vulnerability data from WPVulnerability.*

---

## Verifying What You Run (minisign)

`install.sh` fetches and executes code as root on your hypervisor. Every
`curl | bash` installer asks you to trust that the bytes arriving are the
bytes the author published — and normally there is no way to check.

WASP releases are signed, so there is.

### What happens automatically

Nothing to configure. `install.sh` verifies before it sources a single line:

```
  ✔ Embedded key matches the one published at minisign._wasp.ironveil.systems
Verifying release signature…
Verifying file hashes against the signed manifest…
  All files match the signed manifest.
```

A bad signature or a changed file aborts the install. If you want it to refuse
to run on anything unsigned:

```sh
WASP_REQUIRE_SIGNATURE=1 ./install.sh
```

That needs `minisign` on the Proxmox host — `apt install minisign`. Without it
the install continues but says clearly that the signature was **not** checked,
rather than quietly reporting success.

### Checking it yourself

The key is published somewhere the repository is not, so you can confirm it
without taking this repo's word for it:

```sh
dig +short TXT minisign._wasp.ironveil.systems
```

That should match the `WASP_PUBKEY` line in `install.sh`. If it doesn't, stop:
either the key was rotated and your copy is stale, or your copy did not come
from this project.

To verify a release by hand:

```sh
minisign -Vm MANIFEST.sha256 -P "$(dig +short TXT minisign._wasp.ironveil.systems | tr -d '"')"
sha256sum -c MANIFEST.sha256
```

### What this proves — and what it doesn't

It proves the files about to run are byte-identical to what the key holder
signed. A tampered file that hasn't been re-signed fails, so an attacker needs
the **secret key**, not merely write access to the repository.

It does **not** bootstrap trust on its own. If you fetch `install.sh` and the
release from the same place, you are still trusting that place — someone who
could swap the tarball could swap the embedded key too. What signing changes is
that the swap becomes **detectable**: the key would have to change, and anyone
who recorded the fingerprint — or checks DNS, held under different credentials
— sees it.

Tamper-evidence, not prevention. Worth having; not the same as a trusted supply
chain, and this README would rather say so than imply otherwise.

The DNS cross-check is corroboration for the same reason: plain DNS is
spoofable on the network path, so it catches a repository compromise and not an
attacker who also controls your resolver.

### Checking the VM later

```sh
wasp-verify-integrity.sh
```

The more useful half. Verifying a download is a one-off; verifying the
**installed** files catches an attacker with root on the VM editing
`update.sh` or the malware scanner to disable a control. Those edits are
invisible to every other check here, because every other check trusts the
scripts it is running.

Its limit is stated in the script: an attacker with root can edit the checker
too. It catches malware that ignores integrity checking — most of it — not one
that anticipates it. For an authoritative answer, mount the disk from the
Proxmox host and compare from there.

---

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
layer. The production profile **refused to certify a VM whose local bouncer was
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
With [restricted egress](#outbound-firewall-optional-host-service-layer), it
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

### Nginx Proxy Manager — recommended configuration

Generate it filled in with your own values:

```sh
wp-hardening.sh nginx-snippet
```

**Generated by 10.10 or earlier? Generate it again.** Those builds printed `\$host`, `\$remote_addr` and `\"…\"` with a backslash in front. nginx takes `\$host` as literal text, so the VM received a `Host` header with a backslash in it, and stock nginx refuses the `add_header` lines outright. Search the Advanced tab of each proxy host for a backslash before `$` or `"`. The output from 10.11 on passes `nginx -t` as printed.

What follows is the reference version. **Apply section A first, restart NPM, confirm the site still loads, then do section B.** A server block naming a `limit_req` zone that doesn't exist yet fails to load, and NPM answers **503 for the entire host** — the whole site, not just the admin path.

#### A. NPM host → `http_top.conf`

The path depends on which NPM you run:

| | File |
|---|---|
| **NPMplus** | `/opt/npmplus/custom_nginx/http_top.conf` on the host (`/data/custom_nginx/` inside the container) |
| **Nginx Proxy Manager** | `/data/nginx/custom/http_top.conf` inside the container |

NPMplus migrates `/data/nginx/custom/` once and then deletes it, so a file created there afterwards is never read and nothing says so. Create the file if it isn't there, restart the container, then confirm it was loaded:

```sh
nginx -T 2>/dev/null | grep 'zone=wplogin'   # inside the NPM container
```

It must print the `limit_req_zone` line. If it prints nothing, section B will not load.

```nginx
# POST only. An empty key is not rate limited, so every GET — the CSS, JS
# and images the login page pulls — passes freely.
map $request_method $wplogin_limit_key {
    POST    $binary_remote_addr;
    default "";
}
limit_req_zone $wplogin_limit_key zone=wplogin:10m rate=6r/m;
```

`limit_req_zone` lives in nginx's `http` block, which the Advanced tab cannot reach — that's why it needs its own file.

> **Why the `map`, and not just `$binary_remote_addr`.** `limit_req` returns **503 by default**, and a location matching `^/(wp-admin/|wp-login\.php|SLUG)` matches every asset the login page loads — a dozen or more requests. Keyed on the address alone, a 6-per-minute budget is spent by the page loading *itself*, and everything after gets 503 while the front page keeps working. Keying on POST counts only the actual login submission, which is the thing worth limiting.

#### B. Proxy host → Edit → **Advanced** tab → Custom Nginx Configuration

```nginx
# ── Client IP forwarding — SERVER LEVEL, outside every location block ────────
#
# PUT THESE FIRST, AND NOT INSIDE A LOCATION. This is the single most commonly
# mis-placed part of this configuration, and it was wrong on a real deployment
# for weeks before anyone noticed.
#
# Setting them inside the admin location only covers the paths that location
# matches. Everything else — the site itself, assets, the REST API — uses NPM's
# default proxy config, which does not forward the client address. Apache then
# sees the PROXY as the client for those requests.
#
# The symptom is an access log where /YOUR-SLUG shows a real client IP while /
# shows 192.168.x.x, and three controls degrade together while none of them
# reports a fault:
#
#   * rate limiting becomes collective — one person fumbling a password locks
#     out every visitor, because they all share one apparent address
#   * CrowdSec only ever sees the proxy, which is whitelisted (correctly, since
#     banning it would cut off everyone), so it bans nobody
#   * GeoIP resolves one country, forever
#
# Directives here inherit into every location that does not override them.
proxy_set_header Host              $host;
proxy_set_header X-Real-IP         $remote_addr;

# REPLACE, not append. NPM's default is $proxy_add_x_forwarded_for, which
# appends to whatever the CLIENT sent — so a forged header arrives as
# "<forged>, <real>". mod_remoteip should still pick the right one, but only if
# RemoteIPInternalProxy is exactly right. Replacing it states the truth and
# removes the class of bug entirely.
proxy_set_header X-Forwarded-For   $remote_addr;
proxy_set_header X-Forwarded-Proto $scheme;

# Admin paths, restricted at the EDGE.
# nginx is the edge, so $remote_addr IS the client — there is no header to
# trust and no substitution step that can fail silently. Apache enforces the
# same restriction independently; two layers that fail in different ways.
location ~* ^/(wp-admin/|wp-login\.php|YOUR-SLUG) {
    allow 192.168.100.0/24;      # your LAN
    allow 203.0.113.10;          # your public IP
    deny all;

    # Safe now that the zone keys on POST — assets are never counted.
    # Requires the map + zone from section A to exist first.
    limit_req zone=wplogin burst=5 nodelay;
    limit_req_status 429;   # not the default 503

    proxy_pass http://VM-IP:80;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_read_timeout 120s;
}

# Blocked in Apache too; stopping it here saves the round trip.
location = /xmlrpc.php { deny all; }

# Never serve these, whatever WordPress or a plugin thinks.
location ~* ^/(wp-config\.php|readme\.html|license\.txt)$ { deny all; }
# .well-known FIRST — the dotfile rule below would otherwise block
# security.txt and ACME challenges, since the path begins with a dot.
# ^~ makes this a prefix match that wins over the regex.
location ^~ /.well-known/ { proxy_pass http://VM-IP:80; }
location ~* /\.(git|env|svn|ht) { deny all; }

# Security headers at the edge. The VM sets these in Apache, but an external
# scan of a live deployment found NONE of them reaching the internet — only
# HSTS, which the proxy adds itself. Headers that protect the visitor are
# worth nothing if they die at the proxy.
#
# proxy_hide_header first: without it nginx APPENDS rather than replaces and
# the client gets the header twice.
proxy_hide_header X-Frame-Options;
proxy_hide_header X-Content-Type-Options;
proxy_hide_header Referrer-Policy;
proxy_hide_header Permissions-Policy;
add_header X-Frame-Options        "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
add_header Referrer-Policy        "strict-origin-when-cross-origin" always;
add_header Permissions-Policy     "camera=(), microphone=(), geolocation=(), payment=()" always;

# includeSubDomains matters: "max-age=...; preload" WITHOUT it is invalid for
# the HSTS preload list, so the preload directive does nothing. Only enable
# once every subdomain serves HTTPS.
add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;

# Uploads should never execute.
location ~* ^/wp-content/uploads/.*\.(php|phtml|phar|php[0-9])$ { deny all; }
```

**On `X-Forwarded-For $remote_addr`** — NPM defaults to `$proxy_add_x_forwarded_for`, which *appends* to whatever the client sent, so a forged header arrives as `<forged>, <real>`. mod_remoteip should still choose correctly, but only while `RemoteIPInternalProxy` is exactly right. Replacing states the truth and removes the class.

#### Verify the headers actually arrive

Setting a header on the VM is not the same as a visitor receiving it. Check from outside:

```sh
curl -sI https://your-domain/ | grep -iE 'x-frame|x-content-type|referrer|permissions|strict-transport|content-security'
```

An external scan of a live WASP deployment found **none** of the Apache-set headers reaching the internet — only HSTS, added by the proxy. The VM was configured correctly the whole time; the headers were lost in between. That is why they are set at the edge above as well.

**CSP is deliberately not set at the edge.** The VM tailors it per path — wp-admin needs `unsafe-eval`, the public site does not — and one blanket policy would either break the admin interface or weaken the public site to match it. Verify it's arriving rather than duplicating it.

#### Maps, reCAPTCHA and fonts: what the security header allows

WASP's Content-Security-Policy lets a page load scripts, frames, styles and fonts from the site itself and nowhere else. An imported site that embeds a Google map, reCAPTCHA or Google Fonts then breaks without a word: on one field site the footer map vanished and every enquiry failed with "The Captcha field cannot be blank". Each outside service is a setting, kept in `/etc/wp-install/embeds`, so the header can be rebuilt from it and an upgrade leaves it alone.

```sh
doas wp-hardening.sh embeds status                 # what is allowed; does the live header match?
doas wp-hardening.sh embeds allow google-maps recaptcha
doas wp-hardening.sh embeds deny youtube
doas wp-hardening.sh embeds add frame-src https://player.vimeo.com   # anything else
doas wp-hardening.sh embeds mode report            # block nothing, report everything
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

**Not sure what a site needs?** `embeds mode report` sends the policy as `Content-Security-Policy-Report-Only`. Nothing is blocked, and each page view that would have been blocked sends a report to the `08-wasp-csp-report.php` mu-plugin. That logs one line per report: the directive, the blocked origin (scheme and host only) and the page's path. It logs no visitor address, no query string and none of the code sample a browser may send, at most 300 lines an hour. `embeds report` groups those lines by host, names the service to allow, or prints the exact `embeds add` line. Browse the site, read the report, allow what it names, then `embeds mode enforce`. The enforcing header carries the same report address, so a later blocked embed shows up there as well.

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

Each change rewrites only that block, in place, and keeps the previous file. Apache must accept it or the old file goes back. Then WordPress restarts and the live headers are read back. `embeds` leaves the block alone, and `headers` leaves the CSP lines alone. New builds have the block with opener isolation on; the 10.29 upgrade step adds it to older VMs. `validate-wordpress.sh` checks the live headers against the settings. Menu: Security, 40 and 41.

#### `security.txt`

```sh
wp-hardening.sh security-txt security@yourdomain.com
```

[RFC 9116](https://www.rfc-editor.org/rfc/rfc9116). One small file telling a researcher who finds something where to send it. Without one they give up, post publicly, or email WHOIS — none of which is how you want to learn about a vulnerability in a client's site.

It writes `Expires:`, which the RFC requires and everyone forgets. A stale `security.txt` is worse than none: it tells a researcher the contact is current when it may not be. Re-run it annually.

#### Also worth enabling on the proxy host

| Setting | Why |
|---|---|
| **Block Common Exploits** | Cheap, catches obvious probes before they reach the VM |
| **Websockets Support** | Only if a plugin needs it — off otherwise |
| **Force SSL** + **HTTP/2** + **HSTS** | The VM sets `FORCE_SSL_ADMIN` when a proxy is configured; without Force SSL you get redirect loops |
| **Cache Assets** | Optional. Don't enable it if a plugin serves dynamic content from `/wp-content/` |

#### If you get 503 after applying any of this

**503 is not the IP restriction** — that returns 403. It means one of three things:

1. **`limit_req` is rejecting you.** This is the common one, and its default status *is* 503. If the zone keys on the client address rather than POST, loading the login page exhausts the budget on its own assets. Use the `map` in section A and set `limit_req_status 429` so a rate limit is at least distinguishable from an outage.
2. nginx's config failed to load — usually a `limit_req` zone that doesn't exist yet.
3. nginx genuinely can't reach the backend.

To tell 1 from 2 and 3, ask the VM directly — this bypasses nginx entirely:

```sh
doas podman exec wordpress php -r '
$c=stream_context_create(["http"=>["timeout"=>8,"ignore_errors"=>true]]);
@file_get_contents("http://127.0.0.1/wp-login.php",false,$c);
echo ($http_response_header[0]??"none")."\n";'
```

**403 or 200 from inside means the VM is fine and the 503 is nginx.** A 403 there is correct — the request comes from an address that isn't in your allow list.

1. Clear the Advanced tab, save, confirm the site returns
2. Reapply **one block at a time**, restarting NPM between each
3. The usual cause is a `limit_req` zone that doesn't exist yet

If the site is still 503 with an empty Advanced tab, the problem is on the VM:

```sh
doas podman ps -a --format '{{.Names}} {{.Status}}'
doas podman exec wordpress apache2ctl configtest
doas podman logs --tail 40 wordpress
```

### Hardening at the proxy

```sh
wp-hardening.sh nginx-snippet
```

Prints Nginx Proxy Manager config filled in with this VM's actual admin CIDR, allowed IP, login slug and address — generated rather than documented, because a snippet transcribed by hand with one value wrong is worse than none: it looks configured.

**Why restricting at nginx beats the Apache rule.** Apache only knows the client IP because a *header* told it. nginx is the edge — `$remote_addr` **is** the client. No header to trust, no substitution step to fail silently. Keep both; two layers that fail independently.

It also sets `X-Forwarded-For $remote_addr` rather than NPM's default `$proxy_add_x_forwarded_for`, which **appends** to whatever the client sent — so a forged header arrives as `<forged>, <real>`. mod_remoteip should still pick correctly, but only if `RemoteIPInternalProxy` is exactly right. Replacing states the truth and removes the class.

And an edge rate limit (6/min per real IP) that costs no WordPress bootstrap — the one control here that holds even if everything downstream is misconfigured, since it never touches `X-Forwarded-For`.

**What it doesn't fix:** the login guard, CrowdSec and GeoIP still identify clients from `X-Forwarded-For`, so they still depend on mod_remoteip. The snippet makes that header trustworthy; it doesn't remove the dependency. That's stated in the output too.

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
| **Image digest** | The exception applies to *that image only*. A different image has different vulnerabilities; a blanket "yes" outliving its subject is how exceptions become policy by accident |
| **The CVE list** | So a reviewer can tell whether the reason still applies — the only question a review actually asks |
| **Who accepted it** | |
| **Expiry** (90 days default) | Without it, the first person to type a reason decides forever |

An unexpired exception for the same digest is honoured without re-asking — re-prompting for a recorded decision is how people learn to type anything to get past a prompt. An expired one says so and must be re-argued.

**The log is the record; the email is a copy.** Mail fails, and an audit trail that depends on delivery isn't one. `/var/log/wasp-vuln-exceptions.log` is append-only and root-owned.

Notices go to the governance address collected at install — with a warning if it matches the admin address, since a record only the decision-maker receives is a diary rather than oversight. The email now carries **the actual CVEs accepted**, so it's reviewable without SSHing in.

A weekly job (Monday 08:00 UTC) emails when an exception lapses within 14 days — enough notice to re-argue it before an update is blocked by it. Silent otherwise.

---

## Off-VM Backup

Optional at install. Nightly backups are written to the VM's own disk, which covers a bad update or a dropped table — and nothing else.

| Method | Use when |
|---|---|
| `scp` | Simplest. An SSH key and a remote path. |
| `rsync` | Same transport, resumes interrupted transfers. Better over a slow link. |
| `rclone` | S3, B2, Wasabi and ~40 other providers, plus SFTP. Object storage. |

```sh
wasp-offsite-backup.sh test      # prove the destination works, end to end
wasp-offsite-backup.sh verify    # is the newest local backup actually there?
wasp-offsite-backup.sh list
wasp-offsite-backup.sh status
```

Sent automatically after each verified nightly backup, and `wasp-selftest.sh` checks the newest backup exists remotely at the right size.

### Backed up by the hypervisor instead

A VM that Proxmox copies off-host — a Proxmox Backup Server, a vzdump job to other storage — has its offsite copies, and sends nothing itself. Until 10.28 every backup on such a VM reported "Off-VM backup copy FAILED" and mailed it with no cooldown. Record where the copies are made:

```sh
doas wasp-offsite-backup.sh hypervisor "Proxmox Backup Server on the backup host, nightly, 30 days"
doas wasp-offsite-backup.sh hypervisor          # show it
doas wasp-offsite-backup.sh hypervisor off      # undo
```

Backups then log that there is nothing to send, without a failure or a mail. `status`, the weekly report, `wasp-triage.sh` and `wasp-selftest.sh` say where the copies are made, and the WASP Hive receives `offsite_hypervisor`. It is your statement: nothing on the VM can see those copies, so the Hive's compliance view still counts the offsite checks as unmet, and proving the copies restore is a test at the hypervisor. A VM that also sends its own copies keeps doing so, and a failure there is still reported. Menu: Backup, 10.

### Backed up by Proxmox, and checked

**At install (10.45).** The installer lists this host's backup jobs (Datacenter > Backup) and asks which one should copy the new VM. It adds the VM to that job once the VM exists — appended to the job's VM list, then read back — and the VM records the job at the end of its install, so its checks show each backup from the first night. A job that backs up every VM already covers it; one that selects by pool, or excludes the VM, is left alone and you are told what to change. Saying no is allowed and shown in the summary: the VM then has only its own nightly dump, on its own disk. Presettable for a scripted rollout: `WASP_PVE_BACKUP_JOB=<job id>|none` and `WASP_PVE_BACKUP_OFFSITE=yes|no`. A job that names weekdays (`sat 02:00`, `mon..fri`) is allowed eight days between backups before the VM calls it late, a daily one 36 hours. On the first 10.44 install the VM ran with no backup but its own dump until someone remembered the job.

For a VM built before 10.45, or one moved into a job later, use `proxmox` instead of `hypervisor`. Every check then tests each backup instead of trusting a note (since 10.33):

```sh
doas wasp-offsite-backup.sh proxmox                      # asks: where, off-site or not, daily or weekly
doas wasp-offsite-backup.sh proxmox "PBS pbs01, datastore wasp" --offsite yes --daily
doas wasp-offsite-backup.sh verify                       # when Proxmox last backed this VM up
doas wasp-offsite-backup.sh proxmox drill "restored to VM 9001, validate passed"
```

**How the VM sees a backup.** A Proxmox backup of a VM with the QEMU guest agent freezes the guest's filesystems for a moment, so the copy is consistent. The agent runs a hook just before the freeze and just after the thaw. `proxmox` points it at `wasp-fsfreeze-hook.sh`, which writes the time down. That time is what the checks test:

- `verify` and `status` pass when the last backup is within the job's interval, and fail when it is late or has never been seen.
- `validate-wordpress.sh` (both `--check` and the full run), the self-test, `wasp-triage.sh`, the weekly report and the WASP Hive all report the last backup, and flag one that is late.
- The database dumps in `/root/wp-db-backups` are on the disk Proxmox copies, so every backup carries them. `wp-db-backup.sh` keeps making and verifying them each night, because they are what you restore a database from without restoring the whole VM.

**Off-site, as you recorded it.** The VM cannot see where PBS keeps the copy. It reports what you said: kept away from the Proxmox host (another site, a PBS sync job or a remote), or not. A copy on the same host is reported as a backup that survives losing the VM, but not losing the host. The Hive's off-VM backup checks pass only for a copy recorded as off the host.

**Restore drills happen at Proxmox.** `remote-restore-drill` lists the steps: restore to a spare VM ID on a network that goes nowhere, run `validate-wordpress.sh` on its console, then destroy it. Afterwards, `proxmox drill "<what you did>"` records the test, and it counts for 90 days.

**On Proxmox:**

- The QEMU guest agent must be on, with "Freeze/thaw guest filesystems on backup" ticked. WASP creates its VMs with the agent on.
- A backup job must include the VM.
- `doctor` checks the agent, its hook and the backups seen. It cannot check the Proxmox settings themselves.

A guest-agent snapshot also freezes the filesystem, so the check reads "backup or snapshot".

If the agent already runs a freeze hook of your own, such as a database flush, `proxmox` keeps it and tells you how to call WASP's from it.

Menu: Backup, 11 and 12.

### Creating the encryption key

**Do this on your own machine, not the VM.** The VM must only ever hold the
public half — that's what makes a root compromise there unable to read your
backups. `wasp-offsite-backup.sh init` refuses a private key if you paste one
by mistake.

<details>
<summary><b>Linux</b></summary>

| Distribution | Install |
|---|---|
| Debian 12+ / Ubuntu 22.04+ | `sudo apt install age` |
| Fedora / RHEL / Rocky | `sudo dnf install age` |
| Arch / Manjaro | `sudo pacman -S age` |
| openSUSE | `sudo zypper install age` |
| Alpine | `sudo apk add age` |
| Bazzite / Silverblue (immutable) | `brew install age` — avoids `rpm-ostree` and a reboot |

If your distribution's `age` is missing or old, the release binary always works:

```sh
curl -LO https://github.com/FiloSottile/age/releases/latest/download/age-v1.2.1-linux-amd64.tar.gz
tar xzf age-v1.2.1-linux-amd64.tar.gz
sudo install -m755 age/age age/age-keygen /usr/local/bin/
```

Check the [releases page](https://github.com/FiloSottile/age/releases) for the current version — the filename above will go stale.

</details>

<details>
<summary><b>macOS</b></summary>

```sh
brew install age
```

Or MacPorts: `sudo port install age`

No Homebrew? Use the darwin build from the [releases page](https://github.com/FiloSottile/age/releases) — `arm64` for Apple Silicon, `amd64` for Intel.

</details>

<details>
<summary><b>Windows 11</b></summary>

```powershell
winget install FiloSottile.age
```

Or with Scoop: `scoop install age`

If neither is available, download `age-vX.Y.Z-windows-amd64.zip` from the [releases page](https://github.com/FiloSottile/age/releases), extract it, and run the commands from that folder — or add it to `PATH`.

**Close and reopen PowerShell** after installing, or `age-keygen` won't be found.

</details>

<details>
<summary><b>Windows Server</b></summary>

`winget` isn't present on most Server installations, so use the release binary:

```powershell
$v = "v1.2.1"   # check the releases page for the current version
Invoke-WebRequest -Uri "https://github.com/FiloSottile/age/releases/download/$v/age-$v-windows-amd64.zip" -OutFile age.zip
Expand-Archive age.zip -DestinationPath C:\age
cd C:\age\age
.\age-keygen.exe -o wasp-backup-key.txt
```

If `Invoke-WebRequest` fails on an older Server with a TLS error:

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
```

</details>

#### Generate it

Same command everywhere (`.\age-keygen.exe` on Windows):

```sh
age-keygen -o wasp-backup-key.txt
```

It prints one line to the terminal:

```
Public key: age1ql3z7hjy54pw3hyww5ayyfg7zqgvc7w3j2elw8zmrj2kg5sfn9aqmcac8p
```

**That `age1...` string is what you paste** when `init` asks. It's also in the
file, on the `# public key:` line, if the terminal has scrolled:

```sh
grep 'public key' wasp-backup-key.txt          # Linux/macOS
Select-String 'public key' wasp-backup-key.txt # PowerShell
```

#### Then look after the file

`wasp-backup-key.txt` contains the `AGE-SECRET-KEY-...` line. **That never goes
on the VM or in the backup bucket** — an attacker may already hold both, and
putting it in either defeats the point entirely.

A password manager is fine. So is an encrypted USB stick kept somewhere else.
What matters is that it's a third location.

Lose it and every encrypted backup is unreadable, permanently. There is no
recovery path; that's what encryption means.

#### Prove it works before you rely on it

```sh
# on the VM, after your first backup
wasp-offsite-backup.sh restore --list
wasp-offsite-backup.sh restore --file <name>.age --to-file /tmp/check.sql.gz
```

Paste the private key when prompted (input is hidden). It decrypts, verifies
gzip integrity, and writes the file — touching nothing else.

Do this **once, now**. An encrypted backup whose key is lost or mistyped isn't
a backup, and an incident is the worst possible time to find that out.

### Setup

```sh
wasp-offsite-backup.sh init
```

Generates the SSH key **on the VM** (never transmitted, only the public half travels), prints the exact `authorized_keys` line to install on the backup host — **with the `command="rrsync -no-del ..."` prefix**, because that's what makes the key append-only — generates an age keypair, pins the destination's host key, and writes the config.

### Restore

```sh
wasp-offsite-backup.sh restore --list
wasp-offsite-backup.sh restore --file <name> --to-file /tmp/check.sql.gz
wasp-offsite-backup.sh restore --file <name> --to-database
```

Fetches from the destination if it isn't local, prompts for the private key (hidden input) or takes `--key-file`, decrypts in a temp directory, and verifies gzip integrity before doing anything with it.

`--to-database` **replaces the live database**. It takes a backup of the current state first — unprompted, and refuses to proceed if that fails — then requires typing `REPLACE`. Restoring the wrong archive is only recoverable if what you overwrote still exists.

**Do a `--to-file` restore now, before you need one.** An encrypted backup whose key is lost or wrong is not a backup, and finding that out during an incident is the worst possible time.

### Encryption

Optional, using [age](https://age-encryption.org) in **public-key mode** — and that mode is the point, not a detail.

The VM holds only the **public** key. It can encrypt backups and **cannot read them** — not the ones it sends, not the ones already stored. An attacker with root here can create backups but not decrypt any of them.

Combined with an append-only destination: they can neither read what's there nor delete it.

```sh
# On your workstation, NOT the VM:
age-keygen -o wasp-backup-key.txt
# Paste the "Public key: age1..." line at the installer prompt.
```

The installer rejects a private key if you paste one by mistake — putting `AGE-SECRET-KEY` on the VM would defeat the entire property.

> **The cost is real.** Lose the private key and every encrypted backup is gone permanently. An encrypted backup nobody can decrypt is not a backup. Keep the key somewhere that is neither this VM nor the storage bucket — an attacker may already hold both. **Test a decrypt now**, not during an incident: `wasp-offsite-backup.sh restore-help`.

**The local backup stays unencrypted deliberately.** It never leaves the host, it's already behind the VM boundary, and keeping it readable is what allows `wasp-selftest.sh` to prove a restore actually works. Encrypting the copy that leaves your control while keeping the one that doesn't is what preserves both properties.

If `age` can't be installed, the backup script **refuses to upload** rather than falling back to plaintext. A silent downgrade from "encrypted offsite backup" to "the whole database in someone else's bucket" isn't an acceptable failure mode.

### The part that matters more than the transport

This VM must hold a credential that can reach the destination — so **an attacker with root here can reach it too**. Copying backups off the VM protects against disk failure and losing the VM. On its own it does *not* protect against ransomware, because encrypting the site and then wiping the backups is the standard pattern.

What closes that gap is making the destination **append-only** — the key can add backups but not delete or overwrite them:

```sh
# SSH: in the remote authorized_keys
command="rrsync -no-del /srv/backups/wasp",restrict ssh-ed25519 AAAA...

# S3: IAM policy grants s3:PutObject + s3:ListBucket, denies s3:DeleteObject
#     Bucket has Versioning + Object Lock enabled
```

The installer asks whether you've done this, and `status` reports which kind of protection you actually have. Answering honestly matters more than answering yes — `prune` will *fail* against a properly append-only destination, and that failure is correct rather than something to fix by granting delete rights.

**Credentials** live in `/etc/wp-install/`, root-owned `0400`. WordPress runs as uid 33 and cannot read them, so a web-application compromise alone doesn't reach the backup destination. Only a root compromise does.

**Host keys are pinned at install** from the Proxmox host, so the VM uses `StrictHostKeyChecking=yes`. For a backup target, `accept-new` would let a MITM silently receive every database dump.

---

## Self-Test: proving the guarantees hold

Two things this system claims are usually only *assumed*. `wasp-selftest.sh` proves them against real data.

```sh
wasp-selftest.sh restore-test          # restore the newest backup, verify the data
wasp-selftest.sh candidate-isolation   # prove the read-only account refuses writes
wasp-selftest.sh all
```

**Backup restore proof.** `wp-db-backup.sh` checks the dump completed, its marker is present, and the gzip is intact — all *structural*. It proves a well-formed file exists, not that it restores. This starts a **throwaway MariaDB** on an isolated network with no host port, restores the newest archive into it, and verifies the schema, `siteurl`, users and row counts are actually there — then destroys it. It also compares row counts against production, so a silently shrinking backup is visible.

**Candidate DB isolation.** `update.sh` runs the update candidate under a temporary **SELECT-only** database account, bound to the candidate's own address, proven from inside the candidate (a read succeeds, a write is refused) before it is checked, and dropped on every exit path. Any write the candidate attempts fails at the database rather than landing in production. It fails closed (10.40): if the account cannot be made, bound or proven, the update stops. Since 10.41 the account is also shown to be refused from production's container, the docroot is checked for production's login before the candidate starts, a drop is confirmed (exit 5 and an event if it cannot be), and accounts left by a run that was killed outright are swept by the next run and daily. `test/test-update-wp-e2e.sh` runs the real `update.sh wp`, end to end, against a real MariaDB, through every one of those cases, Ctrl-C and `kill -9` included.

That's only worth something if the grant really refuses writes — so this creates the same kind of account against a scratch database and tries `INSERT`, `UPDATE`, `DELETE`, `CREATE` and `DROP`, requiring each to be denied, and confirms the account cannot reach the production database at all. A test that assumes its own mechanism works isn't a test.

**What read-only isolation does *not* do:** it cannot test the migration. A read-only candidate can't run schema upgrades, so it proves *"the new image boots and can read this database"*, not *"upgrading this database will succeed"*. Proving the latter needs the dump-restore path — which is what `restore-test` exercises, on its own schedule, rather than adding minutes to every update. `update.sh wp <tag> --candidate-production-login` gives the candidate production's own login instead, for one run, for a plugin that genuinely needs write access to boot: confirmed at a terminal, announced, and sent as an event. It is a command-line option of that run only, so no profile or config file can make it stick (10.40's `CANDIDATE_DB_READONLY` is no longer read).

Runs weekly (Sunday 05:30 UTC) and emails **only on failure** — a guarantee that stops holding is worth interrupting someone for.

---

## Upgrading WASP on a VM

```sh
wasp-upgrade.sh check                                  # fetch the newest release, verify it, show what would change
wasp-upgrade.sh apply                                  # the same, then back up, change, check
wasp-upgrade.sh check wasp-10.18-2026-11-14.tar.gz    # or a release already on the VM
wasp-upgrade.sh status                                 # version, history, backups
wasp-upgrade.sh rollback                               # undo the last upgrade
```

**From an old VM (10.26 and earlier).** The tool that runs is the one the VM already has, and every one up to 10.47 could empty root's crontab when an upgrade retired no cron line. Upgrade such a VM to 10.48 or later, never to an older release: 10.48's own upgrade step runs at the end of the same `apply` and puts the lines back. Take a Proxmox snapshot first; afterwards `doas crontab -l` should list `wp-db-backup.sh`. `test/test-upgrade-from-old.sh` runs this path from 10.26.

**Where the release comes from.** With no release named, `check` and `apply` download the newest from the project's `main` branch. Set `WASP_RELEASE_URL` in `/etc/wp-install/vars.sh` to use another https source, such as your own mirror. Where it came from decides nothing: a downloaded release is verified exactly like a file you copied over, against the key pinned on the VM, and refused the same way. `apply` downloads again and shows its plan before the `UPGRADE` prompt, so what you confirm is what gets applied. To apply exactly the release you checked, name the file `check` saved: `/var/lib/wasp-upgrade/fetched/latest.tar.gz`.

A VM does not update its own tooling: a new release reaches it only when you bring it. Until 10.18 each release's CHANGELOG carried a block of commands to paste, and every release added to it. Pasted by hand across a fleet, that drifts: a step skipped on one VM, a cron line appended twice on another. Nothing checked that the release being pasted was the one that was signed. `wasp-upgrade.sh` does the same work the same way every time.

- **Verified first.** The signature on `MANIFEST.sha256` is checked against the key **pinned on this VM** when it was built (`/etc/wp-install/release.pub`), never a key the release brings with it. Then every file is checked against the manifest, and a file the manifest does not list is refused. An unsigned release is refused unless you pass `--unsigned`. A tarball holding absolute or `../` paths, or links, is not used.
- **Planned before anything changes.** `check` lists:
  - which tools, WordPress mu-plugins, rules and cron lines change, with line counts (`--diff` shows the lines);
  - each version's upgrade steps (for example the 10.15 proxy repair) that will run;
  - egress this VM needs and lacks: WordPress's update servers, and the licence server of each commercial plugin or theme installed here (`+ egress support.brainstormforce.com  (Ultimate Addons for Elementor …)`). `apply` adds them with `wasp-egress reconcile`; see [Egress the VM needs](#egress-the-vm-needs);
  - build-time configuration that changed upstream: Apache, PHP, MariaDB, CrowdSec, Squid, init scripts. Those hold this VM's own values, so they are reported and **never replaced**; the CHANGELOG says whether one needs action.
- **An edited tool stops it.** A tool or mu-plugin that differs from what was installed blocks the upgrade. A script that runs as root on a schedule and was changed on the VM is evidence, not something to overwrite; look at it, then `--force` if you choose to.
- **Your settings are kept.** The mu-plugins are rendered with the values this VM already runs with: its login slug, and its two-factor enforcement and grace period. Each is checked by PHP inside the wordpress container before it is installed. A cron job you moved to another time is left where you put it, and so are lines you added yourself.
- **Safe to repeat.** A second `apply` changes nothing.
- **Reversible.** Everything it touches is backed up first, to `/var/lib/wasp-upgrade/backups/`; the newest five are kept. `rollback` restores the last one exactly and removes what the upgrade added, except egress entries: those stay (the allowlist is read by Squid through its inode, and a rollback does not narrow what the site needs), and rollback lists them with how to remove one. Every upgrade and rollback is recorded (`status`).

**What it does not do:** rebuild the VM, change containers or images (`update.sh` does that), or rewrite configuration that holds this VM's own values. What it may change is listed in `payload/upgrade/files.map`, read from the new release. `test/check-upgrade-map.py` fails if a stage installs a file that the map does not cover.

### Moving to the next Alpine release

```sh
doas wasp-os-upgrade.sh check      # what 3.25 would change; changes nothing
doas wasp-os-upgrade.sh apply      # after a Proxmox snapshot: back up, stop the site, upgrade
doas wasp-os-upgrade.sh status     # release, kernel, the last after-reboot check
```

Alpine supports a release's community repository only until the next release. Podman, crun, netavark, skopeo and the CrowdSec firewall bouncer come from it, so a VM left on 3.24 after 3.25 (released 3 December 2026) gets no more fixes for the runtime that holds the site. `update.sh os` upgrades packages within a release; `wasp-os-upgrade.sh` moves the release, the way Alpine documents it: the repositories point at the new branch, then `apk upgrade --available`. `validate-wordpress.sh` warns while a VM is on 3.24.

- **`check` changes nothing.** It reads 3.25's package lists through a temporary repositories file and simulates the upgrade, so a conflict (a package installed from edge, say) shows before anything stops. A repositories line it does not understand stops it, and is named: a guess about a repository is how a VM ends up with two releases mixed.
- **Podman's database.** Podman 6 (3.25) no longer reads BoltDB. A VM still on it would come up with no containers. Podman 5.8 migrates on its own at boot, but that path has a known race, so `apply` migrates first with `podman system migrate --migrate-db`, everything stopped, and checks every container is still there.
- **The way back is a snapshot.** `apply` prints the `qm snapshot` command for this VM and asks for the word `UPGRADE`. Half an OS upgrade is not something to unpick by hand, so the tool does not try. A failure before the repositories change puts everything back; a failure in `apk upgrade` leaves the site stopped and says to run it again or restore the snapshot. It will not reboot without a kernel and initramfs in `/boot`.
- **Checked after the reboot.** A one-time `/etc/local.d` script waits for the site, then checks the release, that the kernel running is the one installed, Podman's database, the containers, the firewall tables and `wp-health-check.sh`. It records the result (`status`), emails it, sends an event, and removes itself.

`test/test-os-upgrade.sh` runs every path against stand-ins for apk, Podman and OpenRC, under the host shell and BusyBox.

### The Proxmox notes

The installer writes each VM's notes on the Proxmox host: build, Alpine release and install date. Nothing changed them afterwards, so an upgraded VM still showed the build it was installed with. The VM cannot change them itself: it holds no Proxmox credential, by design. `wasp-pve-notes.sh` prints one command to run on the host, as root. It reads the notes with `pvesh`, sets the `**Build**` line and the Alpine release, adds or replaces one `**Upgraded**` line, and writes them back with `qm set`. Every other line is kept, the operator's own notes included, and nothing is written if the notes cannot be read. A VM installed from 10.49 records its Proxmox ID; an older one names it: `wasp-pve-notes.sh 500`.

**A VM built before 10.18** has no `wasp-upgrade.sh` yet. Run it from the release once; it installs itself:

```sh
scp -O wasp-10.18-2026-11-14.tar.gz <admin>@<vm>:/tmp/
doas tar xzf /tmp/wasp-10.18-2026-11-14.tar.gz -C /root
doas sh /root/wasp-10.18/payload/bin/wasp-upgrade.sh apply /tmp/wasp-10.18-2026-11-14.tar.gz
```

If the VM has no `minisign`, it is installed with `apk add minisign`. Menu: Updates → 23–26; at 23 and 24 press Enter for the newest release.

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

It also runs weekly from cron and emails you only when it finds something. Since 10.18 a spam link is also emailed **as it is saved**, naming the page and the widget; since 10.19 whichever builder, theme setting or widget it is saved into (`content_spam` in [Security alerts](#security-alerts)).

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

### Where your links lead (10.34)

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
by the domain's name: "stmarys-church" is a fine name. Studies of school sites
put this at one in four.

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
(`link_destinations` in [Security alerts](#security-alerts)), at most weekly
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

Nothing here detects a backdoor written specifically for your site. Clean output is evidence, not proof.

---

## Outbound Firewall (optional, host-service layer)

WASP has **two independent egress layers**, and it's worth being clear about which does what, because they operate at different levels:

| Layer | Scope | Controls | Covered in |
|---|---|---|---|
| **Squid egress proxy** | WordPress container's web traffic | *Destinations* — which hosts WordPress may reach, by name | [Egress control (Squid)](#egress-control-squid) |
| **Outbound firewall** (this section) | The whole VM's non-HTTP services | *Ports* — which ports any VM service may use | here |
| Management-plane block | Proxmox admin ports | Always blocked, separately | always on |

When the Squid proxy is enabled (`EGRESS_PROXY=1`), **it** is the authoritative boundary for WordPress web egress — by destination, not just port — and the firewall rules restrict WordPress to reaching Squid and the internal resolver only. This section's port-level control is the coarser, VM-wide layer for everything that *isn't* WordPress web traffic: the host's own `apk` updates, NTP, DHCP, outbound mail. The two are complementary, not alternatives — think of Squid as the fine-grained control for the container that matters most, and this as the blunt backstop for the rest of the VM.

By default the VM may connect **out** to anything on non-management ports. At install you can opt into restricting that host-service egress to the ports the system actually needs:

| Port | Why it must stay open |
|---|---|
| 53 | DNS — everything else depends on it |
| 123 | NTP (chrony). Without it TLS validation and log correlation drift |
| 67/68 | DHCP, when not statically addressed |
| 80 | Alpine `apk` repositories, redirect-to-HTTPS |
| 443 | Container registries, WordPress + plugin update APIs, CrowdSec, MaxMind, Trivy DB |
| 25/465/587 | Outbound mail (already connection-rate-limited) |

Everything else is dropped and logged (`nft-egress-drop`).

**What this is and isn't.** 443 has to stay open — nothing here works without it — so this is *not* containment against a determined attacker, who will simply use 443. It removes the easy options: C2 on an odd port, a reverse shell on 4444, IRC botnet traffic on 6667, bulk exfiltration over a random high port. Worth having, not worth over-trusting.

Manage it afterwards without a reinstall:

```sh
wp-hardening.sh egress-list                  # mode, allowed ports, recent drops
wp-hardening.sh egress-allow 8443            # open a port (live + persisted)
wp-hardening.sh egress-allow 1194 udp
wp-hardening.sh egress-deny  8443            # close it again
```

Added ports live in nftables named sets, so a change takes effect immediately with no ruleset reload, and persists via `/etc/wp-install/egress-extra.nft`.

**An upstream CrowdSec LAPI is allowed for you.** A LAPI almost always listens on 8080, which is not on the list above. With a central LAPI configured at install, the ruleset allows tcp to that LAPI's address and port only, and `egress-list` shows it. If the LAPI URL names a host rather than an IP address, nftables cannot hold it, so its port is added to `egress-extra.nft` exactly as `egress-allow` would, and the installer says it could not be narrowed. `wp-hardening.sh cs-lapi`, run later, checks this filter *before* it changes anything and names the `egress-allow` command if the port is closed — otherwise the agent fails looking exactly like a wrong password.

If you answer **no** at the prompt, behaviour is unchanged from before: outbound is open apart from the hypervisor management plane.

---

## Outbound Email

**WordPress cannot send mail without this, and it fails silently.** The official WordPress container has no `sendmail` binary, so PHP's `mail()` has nothing to hand a message to. `wp_mail()` returns without a visible error and the admin UI reports success. Password resets, new-user notifications, comment alerts, contact-form submissions and WooCommerce receipts all vanish. The usual way people discover this is a locked-out administrator whose reset email never arrives.

The installer asks for an SMTP relay (optional — blank keeps the previous behavior). Afterwards, manage it on the VM with `wp-mail.sh`:

```sh
wp-mail.sh status                    # what's configured (password redacted)
wp-mail.sh test you@example.com      # send a real message, report the result
wp-mail.sh setup                     # (re)configure interactively
wp-mail.sh doctor                    # DNS, port reachability, mount, mu-plugin
wp-mail.sh log                       # recent wp_mail failures
```

`setup` records the new relay's host and re-pins the firewall to it. Until 10.27 it changed the settings and left the firewall on the old relay, so mail to a new relay was dropped.

**Use a dedicated mailbox or app password for each site.** The credential is stored on the VM, so if the site is ever compromised you want to revoke exactly one credential without disturbing anything else that sends mail.

How it's handled:

| | |
|---|---|
| **Credential location** | `/home/wpuser/wp/secrets/smtp.ini`, mode `0440` `root:www-data`, directory `0750`, mounted **read-only** at `/var/www/private/` — outside the web root, so no URL maps to it even if PHP execution breaks. Not a container env var either, since `podman inspect` prints those. |
| **Transport** | A mu-plugin (`01-wpvm-smtp.php`) hooking `phpmailer_init`. WordPress bundles PHPMailer with SMTP support, so no third-party plugin is needed. mu-plugins can't be deactivated from wp-admin and survive core updates. |
| **Format** | **INI, not PHP.** The config was previously a `.php` file returning an array — meaning the credentials file was *code*: it got `include()`d, so a flaw in the escaping that wrote it, or any future write access, became code execution rather than a bad password. INI is data; the worst a malformed value can do is fail to parse. The password is base64-encoded so quotes, semicolons and `=` cannot interact with INI parsing — encoding for robustness, **not** secrecy. |
| **TLS** | Certificate verification stays on and is not exposed as a toggle. The usual reason to disable it is a self-signed cert, and accepting those hands the relay password to anyone on-path. |
| **Timeout** | 10s, not PHPMailer's 300s default — otherwise an unreachable relay hangs user-visible requests like registration for five minutes each. |
| **From address** | Set explicitly, including the envelope sender. WordPress otherwise sends as `wordpress@<domain>`, which is usually not SPF-authorized — and under a DMARC policy of `quarantine`/`reject` that means silent non-delivery, the same invisible failure again. |
| **Rate limit** | nftables caps outbound submission at 30 new connections/hour (burst 10), logging `nft-smtp-ratelimit`. A compromised site spamming through an authenticated relay damages your sending domain's reputation, and that outlasts the compromise. Enforced at the packet layer because the application layer is what the attacker already controls. |

One honest limitation: the rate limit bounds *connections*, not messages — one SMTP connection can carry many recipients. It's a meaningful throttle and a good tripwire, not a hard per-message cap. Pair it with a per-account sending limit on the relay.

**Changing the relay password.** Change it at the relay first, then run `doas wp-rotate-secrets.sh smtp`. It prompts for the password twice, stores it, and reads it back before claiming success. Run `wp-mail.sh test` afterwards: the relay is the only judge of a password. Through 10.15 this command printed ✔ and changed nothing. That left the site on the old password, failing every login until the relay's brute-force guard banned the sending address, and **every site behind that address** lost mail. `wp-mail.sh setup` re-enters everything and has always worked.

### The site's mail through the client's own server

**Two paths, decided per message.** The relay given at install is the **operator's**: WASP's security alerts, lockout notices, backup and heartbeat mail always go through it, so a client changing their mailbox can never silence an alert. The site's **own** mail is everything else WordPress sends: contact forms (MetForm, Contact Form 7, WPForms, Elementor, WASP's own handler), password resets, notifications. It goes through the relay too, until `wp-mail.sh client setup` gives it the client's own server. Then enquiries come from the client's mailbox, land in their inbox as their own mail, and pass their filters.

| Message | Path |
|---|---|
| WASP security alerts (`X-WASP-Alert`), lockout notices (`X-WASP-Mail: operator`), `wp-mail.sh test` | Operator relay, always |
| Host-side mail: backups, heartbeat, malware and vulnerability reports | Operator relay, always (sent from the host, not WordPress) |
| Everything else WordPress sends | The client's server when set up, otherwise the relay |

```sh
wp-mail.sh client                        # where the site's mail goes, secret expiry, recent failures
wp-mail.sh client setup                  # Microsoft 365 (Graph) or SMTP
wp-mail.sh client test office@client.com
wp-mail.sh client off                    # back to the relay; the old settings kept beside it
```

The settings live in `/home/wpuser/wp/secrets/client-mail.ini`, `0440` `root:www-data`, beside the relay's and read the same way: data, not code, the secret base64-encoded for parsing, not secrecy. Menu: Diagnostics, 13 to 15.

**Two transports.**

| | Microsoft 365 (`m365`) | SMTP (`smtp`) |
|---|---|---|
| For | Microsoft 365 | Google Workspace (app password), other hosts; Microsoft 365 while its tenant allows SMTP AUTH |
| How | Microsoft Graph `sendMail`, signed in as an app the client's tenant registered (client credentials) | Authenticated submission on 587 (STARTTLS) or 465 (TLS). Port 25 is refused: it is server-to-server delivery, not submission |
| Leaves through | HTTPS through the egress proxy, to `login.microsoftonline.com` and `graph.microsoft.com`; `client setup` adds them with `wasp-egress.sh reconcile` | The SMTP firewall pin; `client setup` re-pins it to cover the relay and the client's server |
| Credential | Tenant, application ID, a client secret (up to 24 months) | Mailbox and password or app password |

**Why Graph for Microsoft 365.** Microsoft turns password-based SMTP AUTH off by default at the end of December 2026 and will set a date in 2027 for removing it altogether ([MC786329](https://mc.merill.net/message/MC786329)). Graph does not use it, needs no SMTP egress, and its sending addresses never drift out of the firewall pin the way a large provider's SMTP servers do.

**When the client's path fails** (an expired secret, a changed password, Microsoft refusing, a message over Graph's 4 MB request limit), the same message goes through the operator relay instead, From the relay's address, Reply-To still the visitor. `wp_mail()` still succeeds, so the form shows no error and the visitor does not resubmit. The reason is logged; `wp-mail.sh client` lists recent ones and `validate-wordpress.sh` warns. An expired secret is flagged 30 days ahead.

#### Microsoft 365 for the site's mail

The client's Microsoft 365 admin does this once per site, about ten minutes. Use a dedicated mailbox such as `forms@clientdomain.com` (a shared mailbox needs no licence).

1. **Register the app.** Microsoft Entra admin center, App registrations, New registration: name it `<site> website mail`, single tenant, no redirect URI. Copy the **Application (client) ID** and **Directory (tenant) ID**.
2. **Create a secret.** Certificates & secrets, New client secret, up to 24 months. Copy its **Value** (shown once) and note the expiry date.
3. **Let it send as that one mailbox, and no other.** An Entra `Mail.Send` application permission lets the app send as **every** mailbox in the tenant, so scope it in Exchange instead ([Role Based Access Control for Applications in Exchange Online](https://learn.microsoft.com/Exchange/permissions-exo/application-rbac)). The IDs come from **Enterprise applications**, not App registrations:

   ```powershell
   Connect-ExchangeOnline
   New-ServicePrincipal -AppId <Application ID> -ObjectId <Enterprise application Object ID> -DisplayName "<site> website mail"
   New-ManagementScope -Name "<site> website mail" -RecipientRestrictionFilter "PrimarySmtpAddress -eq 'forms@clientdomain.com'"
   New-ManagementRoleAssignment -App <Application ID> -Role "Application Mail.Send" -CustomResourceScope "<site> website mail"
   Test-ServicePrincipalAuthorization -Identity "<site> website mail" -Resource forms@clientdomain.com
   ```

   `InScope` should be `True` for that mailbox and `False` for any other. Do **not** also grant `Mail.Send` under API permissions: Microsoft adds the two together, and the tenant-wide grant undoes the scope. A new assignment can take 30 minutes to 2 hours to apply to live traffic.
4. **On the VM:** `doas wp-mail.sh client setup`, choose 1, enter the tenant, application ID, secret value, its expiry and the mailbox; then `doas wp-mail.sh client test <an address at the client>`. A copy in the mailbox's Sent Items confirms Microsoft sent it.

**Google Workspace:** turn on 2-Step Verification for a dedicated mailbox, create an app password, then `client setup`, choose 2: `smtp.gmail.com`, `587`, the mailbox and the app password. Google's servers change addresses; if the firewall pin drifts, the relay takes the mail until `doas wp-hardening.sh smtp-repin` runs.

**Imported sites bring their own mail plugin.** FluentSMTP, WP Mail SMTP, Post SMTP and the like replace WordPress's mailer with their **own** stored relay and password. An imported copy still points at the old host. WASP's firewall only allows the configured relay, so every send fails with `Could not connect to SMTP host`, and the message names WASP's relay because that is what the test prints. `wp-mail.sh doctor` lists any such active plugin (`overrides :`), and a failed `wp-mail.sh test` names it. Deactivate and delete it: WASP's mu-plugin does the job, and the plugin is holding the old host's password.

---

## WordPress Site Address

Set the site's real domain during install and WordPress is configured with it
from first boot. This matters more than it looks: WordPress writes its
canonical URL into the **database** the first time setup completes, so if that
first visit is to the VM's IP, the IP becomes the site's identity — in
permalinks, in emails, in password-reset links, and inside serialized plugin
and theme options where a plain SQL find-and-replace will corrupt the data.

The installer asks for:

| Prompt | Notes |
|---|---|
| **Site domain** | e.g. `example.com`. Blank = use the VM's IP (fine for a lab VM). Pasting `https://example.com/` works — it's stripped back to the hostname. |
| **Scheme** | Defaults to `https` if you gave a reverse proxy IP, `http` otherwise. |
| **Site title** | Defaults to the domain. |
| **Admin email** | For recovery and notifications. Optional. |

Giving a domain sets both `WP_HOME` and `WP_SITEURL` as constants in
`wp-config.php`. Because constants take precedence over the database copy,
changing domains later is a config edit and a container restart rather than a
database migration.

**If you're behind a reverse proxy terminating TLS** (Nginx Proxy Manager,
Caddy, nginx — the usual setup), also give the proxy's IP at the
`mod_remoteip` prompt. That's what makes the installer trust
`X-Forwarded-Proto` and set `FORCE_SSL_ADMIN`, which is what prevents the
classic "too many redirects" loop where WordPress wants HTTPS, redirects, and
the proxy forwards the next request as HTTP again. Without a proxy IP the
header is deliberately **not** trusted, because any caller able to reach port
80 directly could forge it.

---

## Interactive Setup Walkthrough

In order, the script asks about:

1. **VM ID** — auto-suggested from `pvesh get /cluster/nextid`.
2. **Root password** (for local/console access — this is *not* used for SSH; see step 7).
3. **Hostname**, **storage target**, **bridge**, and an optional **VLAN tag**.
4. **Network mode** — DHCP, or static IPv4 (address, prefix, gateway, DNS servers).
5. **SSH public keys** — paste one, press Enter, paste another; blank line when done. A path loads every key in the file, so `~/.ssh/authorized_keys` works as a single answer. `del N` removes one before you commit. Leave blank to use a password instead. See [Multiple SSH keys](#multiple-ssh-keys) for what is validated and why.
6. **Admin account username** (default `wpadmin`) — this becomes the `wheel`+`doas` account; if you supplied a key, its `doas` password is auto-generated and password SSH login is disabled entirely. If you left the key blank, you're prompted for a password for this account instead.
7. **Firewall CIDRs** — restrict SSH (22) and/or Web (80/443) at the packet level (blank = open to any source). Each value is validated as it's entered; an invalid CIDR or IP re-prompts instead of being silently accepted.
8. **Apache-level `wp-admin` restriction** — a CIDR and/or a single extra IP allowed to reach `/wp-admin` and `wp-login.php`, independent of the nftables rule above. Also validated at input time.
9. **Reverse proxy IP** — if set, `mod_remoteip` is configured so Apache trusts `X-Forwarded-For` from that address only.
10. **Custom `wp-admin` slug** — blank keeps the default `/wp-admin` path. Sanitized to lowercase alphanumeric+hyphen, and rejected (with a re-prompt) if it collides with a real WordPress path (`wp-content`, `wp-login`, `xmlrpc`, etc.).
11. **CrowdSec Console enrolment key** — optional, masked input.
12. **GeoIP filtering** — enable/disable; if enabled, MaxMind Account ID + License Key, then a whitelist *or* blocklist of ISO country codes.
13. **SHA256 digest pinning** — on by default.
14. **Deployment profile** — not asked. There is one profile, `production`; see [Deployment Profiles](#deployment-profiles).
15. A full **summary screen**, then a final `Proceed? [Y/n]`.

---

## What Gets Created

**The VM** (via `qm create`): `--cpu host`, `virtio-scsi-single`, serial console (`--vga serial0 --serial0 socket`), QEMU guest agent enabled with `fstrim_cloned_disks=1`, `--onboot 1` with `--startup order=3,up=30`, tablet device disabled (`--tablet 0`), boots from `scsi0`.

**Containers**

| Container | Image | Network(s) | Published port | Notable flags |
|---|---|---|---|---|
| `wordpress` | `wordpress:7.2-php8.5-apache` (or a locally-built `wordpress-geoip:*` layer if GeoIP is enabled) | `wp-front` (primary) + `wp-db` | `80:80` | `--cap-drop ALL --cap-add NET_BIND_SERVICE,SETUID,SETGID,CHOWN,DAC_OVERRIDE,FOWNER`, 768 MB memory cap, 200 PID limit |
| `mariadb` | `mariadb:11.4` | `wp-db` only | none | `--cap-drop ALL --cap-add SETUID,SETGID,CHOWN,DAC_OVERRIDE,FOWNER`, 512 MB memory cap, InnoDB buffer pool capped at 256M, explicit `--network-alias mariadb` |
| `crowdsec` | `crowdsecurity/crowdsec:v1.8.3` | host network | LAPI locked to `127.0.0.1:8080` | `--read-only --cap-drop ALL --cap-add DAC_OVERRIDE,SETUID,SETGID,CHOWN`, 512 MB memory cap |

**Networks**

| Network | Subnet | `--internal`? | Members | Purpose |
|---|---|---|---|---|
| `wp-front` | `10.89.10.0/24` | No | WordPress | Egress (plugin/theme installs, WP-Cron remote requests, update checks) + the published host port |
| `wp-db` | `10.89.20.0/24` | Yes | WordPress, MariaDB | Database traffic only — no route to the internet, ever, regardless of nftables state |

If digest pinning is enabled, all three images above are actually pulled and run by `repo@sha256:<digest>` reference, not by floating tag — see [SHA256 Digest Pinning](#sha256-digest-pinning).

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

## Day-2 Operations

### `update.sh`

```
update.sh [check|status|os|wp [VER]|db [VER]|crowdsec [VER]|digest-check|all|trivy]
```

Aliases: `cs` for `crowdsec`, `digest` or `pin` for `digest-check`, `scan` for `trivy`.

- **Image manifests in Docker Schema 1 are refused** (10.50, CVE-2026-111361: their digest comes from an unverified signature header, so a registry could serve other layers under a trusted digest). Every image WASP runs is Schema 2 or OCI; a Schema 1 answer stops the update, and the install, with nothing pulled, and is never a tag-only fallback.
- **`check` / `status` / *(no args)*** — read-only. Skopeo manifest queries only, no pulls, no prompts. Shows what's running, what's pinned, and whether the registry has anything newer.
- **`os`** — Alpine `apk upgrade`.
- **`wp [VER]`** — pulls the new WordPress image, boots it as a throwaway `wordpress-candidate` on `127.0.0.1:18080` with a read-only mount of production's files, connected to the *live* production database only through a temporary SELECT-only account bound to the candidate's own address (made for the run, proven from inside the candidate to read and be refused a write, dropped on every way out; see [Self-Test](#self-test-proving-the-guarantees-hold) and [Known Limitations](#known-limitations)) — it can read production data but cannot change it — and health-checks it there. If the account cannot be made, bound or proven, or the docroot holds production's login, the update stops with production untouched. Production is only stopped and swapped over once the candidate proves out — if it doesn't, production was never touched.
- **`db [VER]`** — takes a verified `mariadb-dump` backup (own exit status checked, completion marker confirmed, gzip integrity-checked), snapshots the data directory at the filesystem level, stops WordPress, stops MariaDB cleanly (verified stopped, not just renamed), swaps the image, checks `mariadb-upgrade`'s own exit status, re-verifies with a credentialed query + InnoDB check, restarts WordPress and confirms *it* can use the new database too — and only then discards the pre-update container and snapshot.
- **`crowdsec [VER]`** (alias `cs`) — same stop → verify-stopped → swap pattern; confirms LAPI comes back up and restarts the firewall bouncer.
- **`digest-check`** (aliases `digest`, `pin`) — refreshes any component whose tag was rebuilt under the same version (e.g. a same-version security rebuild). Runs all three components regardless of an earlier one failing, and prints a per-component OK/FAILED summary.
- **`all`** — runs everything above in sequence; each step still asks before making a change; same per-component summary behavior as `digest-check`.
- **`trivy`** (alias `scan`) — CVE-scans whatever images are actually running right now.

Every state-changing subcommand takes an exclusive lock at `/run/lock/wordpress-update.lock` (stale-PID-aware) so two invocations can never race each other. Read-only subcommands (`check`/`status`/`trivy`) stay lock-free and are safe to run anytime, including mid-update.

### `wp-hardening.sh`

```
wp-hardening.sh [status|enable <feature>|disable <feature>|restart-wp|trivy-scan|lynis]
```

Features: `8g`, `xmlrpc`, `uploads-php`, `debug`. Can be run remotely from the Proxmox host itself:

```bash
qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status
```

### `validate-wordpress.sh`

```
validate-wordpress.sh                    # run everything
validate-wordpress.sh --section web      # just one section (-s)
validate-wordpress.sh --list             # list section names (-l)
validate-wordpress.sh --quiet            # only print failures/warnings (-q)
validate-wordpress.sh --quick            # skip slow checks (network, backups)
validate-wordpress.sh --help             # usage (-h)
```

Also installed as `wp-validate`. Sections: `containers`, `database`, `web`, `security`, `updates`, `logs`, `backups`. Runs live functional tests — real HTTP fetches, a real DB query through WordPress's own credentials, a real gzip integrity check on the newest backup, a live Skopeo digest resolution, an end-to-end test of the custom login slug (including checking that the default path 403s and that the mu-plugin is present and parses), a direct check that the nftables input chain carries the container-DNS accept rules — rather than just checking that containers are in state "running." Every failure prints a concrete, copy-paste remediation command, and separates **FAIL** (something is broken) from **WARN** (works now, will bite you later). Exit codes: `0` = all passed, `1` = one or more failures, `2` = warnings only, no failures.

### `wp-geoip-setup.sh`

Rerunnable and idempotent. If GeoIP setup fails at install time (bad MaxMind credentials, a transient network blip), fix `/etc/wp-install/vars.sh` and re-run this one script — no reboot, no re-running the whole installer.

### `wp-db-backup.sh`

```
wp-db-backup.sh
```

Called nightly by cron (02:00 UTC); safe to run by hand too. Writes a raw `.sql` dump first — so `mariadb-dump`'s own exit code is what gets checked, not gzip's — confirms the dump actually reached its own `Dump completed` marker, gzips and `gzip -t` verifies the resulting archive, and only *then* rotates backups older than 7 days. A failed run leaves yesterday's good backup untouched and logs the failure via `logger -t wp-db-backup`. Dumps include `--routines --events --triggers --single-transaction`, so stored procedures, triggers, and scheduled events survive a restore, not just table data.

### `wp-health-check.sh` / `mariadb-health-check.sh`

```
wp-health-check.sh [container] [port]
mariadb-health-check.sh [container]
```

The same real functional checks that gate every install-time wait loop and every `update.sh` rollback decision, exposed as standalone scripts you can run by hand. `wp-health-check.sh` checks HTTP response (an explicit `200`/`301`/`302` allow-list, pinned to this server's own first response), PHP execution inside the container, MariaDB DNS resolution, and a real WordPress-credentialed `SELECT 1`. `mariadb-health-check.sh` checks a root ping, a root `SELECT 1`, the exact WordPress-credentialed query, and InnoDB initialization.

---

## GeoIP Country Filtering

Optional, off by default. When enabled:

- MaxMind's free **GeoLite2-Country** database is used via the `mod_maxminddb` Apache module, compiled from source in a multi-stage build (the build step runs with `--network host` so it can reach the internet, then is discarded) so it survives future WordPress image updates without persistence hacks.
- Choose **whitelist** mode (only listed countries can reach the site) or **blocklist** mode (everyone *except* listed countries).
- Filtering happens at the Apache layer, before WordPress or PHP ever runs.
- MaxMind credentials are written once to a root-owned, `chmod 600` netrc file (`/etc/wp-install/.maxmind-netrc`) and passed to `curl` via `--netrc-file` — never spelled out on a command line or in the weekly refresh's cron entry, where they'd otherwise be visible to anything reading `/proc/<pid>/cmdline` or `ps aux` for the duration of the request.
- The database refreshes automatically every Wednesday at 06:00 UTC.
- If it fails at install time, re-run `/usr/local/bin/wp-geoip-setup.sh` after fixing your credentials — check `/var/log/wp-geoip.log` for the exact failure.

---

## SHA256 Digest Pinning

On by default, togglable at the install prompt or afterward via `USE_DIGEST_PINNING` in `/etc/wp-install/vars.sh`. Forced on unconditionally under the `production` [deployment profile](#deployment-profiles).

- Digests are resolved with **Skopeo** (`skopeo inspect docker://...`), which asks the registry's manifest endpoint directly — a few KB, no image pulled just to check. The result is validated as a single well-formed `sha256:` line (preferring Skopeo's own `--format`, falling back to `jq`, with a raw grep kept only as a last resort for very old Skopeo builds) before it's trusted — an earlier version could return every layer digest alongside the manifest digest, which silently broke both pinning and `update.sh check`.
- A `podman pull` still happens, but only once, against the exact `repo@sha256:<digest>` reference that's actually going to run.
- The currently-pinned tag + digest per component is tracked in `/etc/wp-install/pinned.env`, written atomically (temp file + rename) and re-validated every time it's sourced back in — `update.sh` treats it as the single source of truth.
- `update.sh digest-check` finds and offers to move to a newer digest published under the *same* tag — the case a plain version comparison would never catch (e.g. a same-version security rebuild).
- If Skopeo is unavailable or a lookup fails, pinning falls back to the older pull-then-inspect method automatically for that one image; under `standard` profile this is a warning, under `production` it aborts the install (see below).

---

## Deployment Profiles

There is one profile: **production**. The `standard` profile has been removed.

It existed so a verification failure — an Alpine SHA-512 mismatch, a registry
blip during digest pinning, a Squid that would not start — could warn and
continue on a lab box. In practice it did something worse: **every fail-closed
control had two behaviours**, and every external evaluation of this platform
reported the same class of finding, *"X fails open under standard"*. Each one
was accurate. The strictest profile was the only one that meant what the
documentation said, and the other was a foot-gun — a client VM built on the
wrong answer to a prompt looked identical and guaranteed nothing.

One profile means one set of guarantees, one code path, and a negative-test
suite that covers half as many cases while proving twice as much. An unset
`DEPLOYMENT_PROFILE` now defaults to production, so a variable that goes
missing tightens rather than relaxes.

Under production:

- A failed signature or digest verification is **fatal**, with no bypass.
- Squid, admin MFA, egress filtering and a resolvable mail relay are all
  required. A VM that cannot satisfy them still builds — so the diagnostic
  tooling exists — but is not certified, and says so.
- `DISALLOW_FILE_MODS` and PHP shell-function blocking are on.

**Development checkouts.** A production install refuses to proceed unverified,
so `git clone && ./install.sh` will not run without a signed release. For a
development VM:

```sh
WASP_DEV_UNVERIFIED=1 ./install.sh
```

An environment variable rather than a prompt, deliberately — nobody sets one by
accident at the end of a long day, whereas a prompt gets answered wrong
routinely. The resulting VM is stamped UNVERIFIED permanently and can never be
certified, which is the honest outcome for code whose provenance was never
established.

## Automated Jobs

| Schedule (UTC) | Job | What it does |
|---|---|---|
| Every 5 min | `wp-cron-run.sh` | Runs `wp-cron.php` inside the container — replaces unreliable page-load-triggered WP-Cron |
| Hourly, at :17 | `logrotate` | Enforces the 50M size cap in practice (a once-daily check would let a spike grow a log to gigabytes first); rotates Apache logs (14-day retention), CrowdSec logs (7-day), and this script's own install/GeoIP/digest-pinning logs (8-week) |
| Daily, 02:00 | `wp-db-backup.sh` | Verified `mariadb-dump --all-databases` (incl. routines/events/triggers) → gzip, integrity-checked at every stage → `/root/wp-db-backups/`, 7-day retention |
| Daily, 03:00 | Alpine security updates | `apk update && apk upgrade` |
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
| `/etc/wp-install/vars.sh` | Installer-time choices — slug, GeoIP, network mode, admin user, digest-pinning toggle, deployment profile — sourced by every management script |
| `/etc/wp-install/pinned.env` | Currently-pinned tag + digest per component; authoritative for `update.sh`; written atomically |
| `/etc/wp-install/.maxmind-netrc` | MaxMind credentials for `curl --netrc-file` (`chmod 600`) — never on a command line |
| `/etc/logrotate.d/wordpress-vm` | Log rotation rules for Apache logs, CrowdSec logs, and this script's own logs |
| `/home/wpuser/wp/html` | WordPress files (bind-mount, UID 33 / `www-data`) |
| `/home/wpuser/wp/html/wp-content/mu-plugins/00-wpvm-login-slug.php` | Must-use plugin that rewrites WordPress's own generated login links to the custom slug (only present if a slug was configured) |
| `/home/wpuser/wp/mysql` | MariaDB data directory (bind-mount, UID 999) |
| `/home/wpuser/wp/mysql-preupdate-snapshot` | Transient filesystem-level MariaDB snapshot, created during `update.sh db` and removed once the update is confirmed healthy |
| `/home/wpuser/wp/logs` | Apache access + `remoteip-debug` logs, read by CrowdSec |
| `/home/wpuser/wp/htaccess/.htaccess` | 8G Firewall + slug + author-enum rules, mounted read-write |
| `/home/wpuser/wp/apache-conf/wp-security.conf` | Generated Apache security config |
| `/var/log/wp-install.log` | Full first-boot install log |
| `/var/log/wp-digest-pinning.log` | Exact pull/resolve errors for anything that fell back to tag-only |
| `/var/log/wp-geoip.log` | GeoIP (re)install log |
| `/var/log/lynis-report.dat`, `/var/log/lynis.log` | Weekly Lynis audit output |
| `/root/wp-db-backups/` | Daily gzipped, integrity-verified MariaDB dumps, 7-day retention (`chmod 700`) |

---

## FAQ

**Does this work on a non-Proxmox hypervisor?**
No — it's built directly on `qm`, `pvesm`, and `pvesh`.

**Is CrowdSec optional?**
No, the engine is always installed. Only Console *enrolment* (the key prompt) is optional.

**Can I skip GeoIP or digest pinning?**
Yes, both are opt-in/opt-out at the relevant prompt.

**What's the difference between the `standard` and `production` deployment profiles?**
Whether a failed image/digest verification is a warning (`standard`, default) or a hard install-time abort (`production`). See [Deployment Profiles](#deployment-profiles) — it doesn't change anything about the finished VM's runtime security.

**Can I run more than one WordPress site per VM?**
Not by design — it's one install per VM, which is what keeps the network-segmentation and capability model simple and auditable.

**How do I resize the VM after it's created?**
Use normal Proxmox tooling (`qm set`, disk resize). The script's `CORES`/`RAM`/`DISK` variables only control the *initial* size.

**Can I point this at an Alpine VM I already have?**
No — the script builds the VM from a freshly downloaded Alpine cloud image and owns the whole disk-injection process.

---

## Troubleshooting

- **During first boot:** `qm terminal <VMID>`, then `tail -800 /var/log/wp-install.log`.
- **Container status/logs:** `podman ps`, `podman logs wordpress`, `podman logs mariadb`, `podman logs crowdsec`.
- **Something's broken and you don't know where to start:** `validate-wordpress.sh` (or `wp-validate`) for a full sweep, or `--section <name>` to isolate one area — every failure line comes with a copy-paste fix.
- **Security feature status:** `wp-hardening.sh status`.
- **"mariadb hostname does not resolve" / Aardvark DNS errors in the install log:** `nft list chain inet filter input | grep 'dport 53'` — if that's empty, the host firewall predates the fix that permits container-to-gateway DNS; re-provision, or add the accept rules by hand (`validate-wordpress.sh --section security` checks this directly).
- **GeoIP failed:** fix `/etc/wp-install/vars.sh`, re-run `/usr/local/bin/wp-geoip-setup.sh`, check `/var/log/wp-geoip.log`.
- **Digest pinning partially failed:** check `/var/log/wp-digest-pinning.log` for the real pull/inspect error behind any component that fell back to tag-only.
- **An `update.sh` run seems stuck:** check for a stale lock at `/run/lock/wordpress-update.lock` — it's cleared automatically if the holding PID is dead, or remove it by hand if you're certain nothing is running.
- **A `db` update rolled back:** the update log names the exact health gate that failed. `/home/wpuser/wp/mysql-preupdate-snapshot` and a timestamped `*.failed-*` directory may still be present alongside it if a rollback didn't fully clean up — inspect before deleting anything.

---

## Known Limitations

This project has been through several rounds of independent security review and real-world field fixes. In the interest of setting accurate expectations before you point it at a client's production site, here's an honest breakdown of what's already solid, what's a deliberate tradeoff rather than an oversight, and what genuinely isn't addressed yet. **`TODO.md`** tracks the currently-open items in more detail, including why each is deferred rather than dropped.

**On plugin updates being reported rather than applied automatically.** `wp-plugins.sh` deliberately reports and stops. Auto-updating plugins unattended looks like the safer default and mostly isn't: roughly 46% of disclosed plugin vulnerabilities had no patch available at disclosure, so blanket updating can't close that window anyway; plugin auto-update has itself been the delivery mechanism in real supply-chain incidents, where legitimate directory plugins pushed malicious updates to sites that trusted them; and an unattended update that breaks a live site breaks it with nobody watching. The same reasoning is already applied one layer down — the container-image cron runs `podman auto-update --dry-run`, never an actual unattended swap. Visibility plus a human decision is the intended posture, not an unfinished feature.

**Already addressed**
- WordPress updates use a candidate/cutover pattern — a freshly pulled image is booted read-only against production's real data and database on a loopback-only port and health-checked *before* production is touched, closing what used to be a guaranteed port-80 collision on every `update.sh wp`.
- MariaDB updates verify the pre-update dump itself (own exit status, a completion-marker check, and a `gzip -t` integrity check — not a piped `gzip`'s exit code), take a filesystem-level snapshot of the data directory before anything is touched, check `mariadb-upgrade`'s own exit status, and re-verify that WordPress itself can use the new database — not just that MariaDB is healthy — before the rollback path is ever discarded.
- Container rename/rollback failures are no longer swallowed — every rename/start in the update path is checked, and a failed rollback prints an explicit "ROLLBACK FAILED" with manual-recovery commands instead of silently claiming success.
- `update.sh all` and `update.sh digest-check` run every component regardless of an earlier failure and print a per-component summary, instead of silently stopping partway through.
- A dedicated non-root SSH account exists; root SSH login is disabled unconditionally in the normal path, with a `wheel`+`doas` admin account instead.
- Update operations are serialized behind an exclusive lock, and both MariaDB and CrowdSec are fully stopped — and verified stopped — before a replacement container is started against the same data/state.
- The static `--add-host mariadb:...` entry that used to coexist with (and could shadow) DNS-based resolution has been removed entirely; MariaDB discovery is DNS-only now, backed by an explicit `--network-alias`.
- Secrets no longer land in cron lines or process arguments: MaxMind credentials go through a `--netrc-file`, and every value written into a sourced shell file (`vars.sh`) is single-quote-escaped rather than interpolated raw.
- `/etc/wp-install/pinned.env` is written atomically (temp file + rename) and every value is re-validated after being sourced back in.
- The Trivy fallback installer is fetched from a specific, audited commit hash rather than a mutable branch, and a scanner failure is now reported distinctly from an actual CVE finding via Trivy's own exit-code convention.
- The WordPress HTTP health check now allow-lists only `200`/`301`/`302`, pins to this server's own first response instead of following an offsite redirect, and times out instead of hanging indefinitely.
- The custom `/wp-admin` login slug is a real boundary now, not a cosmetic one — the default `/wp-login.php` is blocked server-side unless the request came through the slug's rewrite, and a must-use plugin keeps WordPress's own generated login links pointed at the slug.
- Logs (Apache, CrowdSec, and the installer's own) are rotated hourly with a real, enforced size cap; Podman's own container log files are separately capped.
- A host firewall rule that silently dropped every container-to-container DNS lookup — the exact cause of a real "mariadb hostname does not resolve" install failure — has been fixed, and the generated nftables ruleset is syntax-checked before it's ever loaded.
- Digest resolution via Skopeo is validated as a single well-formed digest before use (a previous version could return every layer digest alongside the manifest digest and silently break both pinning and `update.sh check`).
- **CrowdSec bans behind a reverse proxy are enforced where the packets are, not where the log is.** The local bouncer bans the real client address at a firewall no packet from that address passes through: the decision is written, nftables holds it, the console shows a remediation component, and the attacker is unaffected. Worse, the production profile used to *require* that bouncer — insisting on the one configuration that cannot work behind a proxy and reading its presence as proof. Enforcement is now chosen at install (`upstream`, `detect-only`, `local`), the production gate asks whether enforcement exists on this traffic path rather than whether a local service is running, and `cs-doctor` checks whether a local ban can match real traffic at all. See [Behind a reverse proxy](#behind-a-reverse-proxy).
- **The trusted proxy (`RemoteIPInternalProxy`) cannot be widened to a range.** A CIDR lets any host inside it forge the client address in `X-Forwarded-For` — the address CrowdSec bans, wp-admin allows, and the login guard counts against. Refused by `install.sh` before the build starts, asserted again at both places that write the directive, and held in the source tree by `check-trusted-proxy.py`.

**Deliberate design tradeoffs (documented, not defects)**
- Trivy CVE scanning can be waved through by the operator on a HIGH/CRITICAL finding, or on a scanner failure — by design, so a scanner outage or an accepted risk doesn't block an otherwise-wanted update.
- **The WordPress update candidate reads the *live* production database.** What it gets:
  - **Write isolation, and it fails closed.** A temporary **SELECT-only** account, bound to the candidate's own address on the internal `wp-db` network, made for the run. Before the candidate is checked, its own PHP proves the account can read and is refused a write, and production's container proves the same login is refused from anywhere else. The candidate's login is in its own 0600 env file, never on a command line; production's login is in neither, and the docroot it mounts is checked for it (a `wp-config.php` with its own login, the password in any file) before it starts. The account is dropped on every way out, Ctrl-C and `kill` included, and the drop is confirmed; if it cannot be, the run exits 5 and sends an event. A run killed outright cannot clean up; the next run, and a daily sweep, remove what it left. If the account cannot be made, bound or proven, the update stops with production untouched. Production's login is used only with `--candidate-production-login` on that run's command line, confirmed at a terminal.
  - Besides that: a read-only docroot, its own log directory, a staging environment type, outbound HTTP blocked, file changes and auto-updates disabled.
  - **Not data isolation.** It can read everything in the database (users and password hashes, options and the keys stored in them, form entries) and the docroot it mounts (including the salts in `wp-config.php`), and it has the same outbound path production has. Code in a malicious image could read them during the check and send them on.
  - **Not migration testing.** A read-only candidate proves the new image boots and reads this database, not that a schema upgrade will succeed; that is `wasp-selftest.sh restore-test`'s job.
  - A fully isolated candidate (a temporary MariaDB with a restored dump) would close both, at double the disk and minutes per gigabyte on every image update. It is a documented cost/benefit call, and an opt-in mode for clients who need it is an open item (`TODO.md`).
- Alpine base-image and container-digest verification fail **open** (warn, don't abort) under the default `standard` deployment profile. Switch to `production` at the install prompt if you need a hard abort instead — see [Deployment Profiles](#deployment-profiles).

**Not yet addressed**
- The host's outbound (egress) policy is open **by default** — restriction is an install-time opt-in (`RESTRICT_EGRESS=1`, see [Outbound Firewall](#outbound-firewall-optional-host-service-layer)). Unrestricted, only the hypervisor management plane and `wp-db`'s `--internal` boundary limit what the VM itself can initiate outbound. Restricted, 443 must stay open, so it removes the easy channels rather than containing a determined attacker.
- The CrowdSec Console enrolment key is passed as a `podman exec` argument for the one-time enrolment call, visible in `argv`/`ps` output for the duration of that command — the same exposure MaxMind's credentials used to have before that was fixed. It isn't currently established whether `cscli` has an equivalent file-based credential input.
- **"Verified" backups mean structurally verified unless you run the drill.** `wp-db-backup.sh`'s checks (dump exit status, completion marker, `gzip -t`) confirm the archive is a complete, uncorrupted `mariadb-dump` output — they do not, on their own, prove it restores. Two things now do: `wasp-selftest.sh restore-test` restores the *local* backup into a disposable MariaDB, and `wasp-offsite-backup.sh remote-restore-drill` pulls the real *remote* encrypted object, decrypts it with the recovery key, restores it, and records the RTO. Neither runs automatically — recovery is proven only when you run the drill, and the drill is the difference between believing the backups work and knowing it.
- No mandatory gate requires a recent, verified off-VM backup before `update.sh db` performs a major MariaDB upgrade. The local pre-update backup and filesystem snapshot (see above) protect against a bad upgrade; they don't protect against losing the VM itself mid-upgrade.
- The Trivy fallback (used if Trivy isn't already packaged) no longer runs an upstream install script at all. It fetches the release's `checksums.txt`, verifies **that file** against a SHA-256 recorded in this repository out of band, then fetches the binary and verifies it against the now-trusted checksums. A poisoned mirror has to match a hash held here, which it cannot without compromising the repository — at which point an attacker has easier options than a Trivy build. Every failure in that chain refuses to install rather than falling back.
- The remaining gap is the `apk` path: when Trivy comes from Alpine's edge/testing repository it is verified by apk's own signing, not by the anchor above. A distribution package built from a poisoned upstream would carry the same code, which is why the version denylist is checked *after* installation regardless of how Trivy arrived.
- **A WASP VM cannot prove that upstream enforcement is working.** In `upstream` mode `cs-doctor` confirms a decision reaches the central LAPI, and that is the end of what this VM can see. Whether the decision becomes a dropped packet depends on that host's bouncer, which is verified on that host — `cscli bouncers list` needs a recent Last API pull, and a row with those fields blank has never authenticated. Nothing here can check it for you, and a green `cs-doctor` on ten tenants says nothing about whether the proxy in front of them is enforcing.
- **Release signing exists, but only a signed build actually uses it.** Signed releases carry `MANIFEST.sha256` and a minisign signature, and `install.sh` verifies every payload file against them (see [Verifying what you run](#verifying-what-you-run)); under `DEPLOYMENT_PROFILE=production` an unverified install is refused outright. What remains true is that a *development checkout* — a git clone or an unsigned tarball — has no manifest to verify against, so it falls back to the group/world-writable check and commit pinning. Build or download a signed release for anything a client depends on.

---

## Changelog Highlights

Full notes for every fix live in **`CHANGELOG.md`** (this used to be the script's own header comment block; it's a real file now, same content). This table is a summary, not a substitute for reading it if you're deciding whether to trust this on a production box.

| Version(s) | Theme |
|---|---|
| 10.57 | **An update candidate sees a filtered view of the database**: no password hashes, sessions, form entries or orders. Critical files tested through every import format. See `CHANGELOG.md` |
| 10.56 | **The import tells old spam traces from real pages.** Addresses left in a plugin's index or log no longer read as articles to delete; upgrades add the short tool names (`wasp-wp`); the test suite names what failed, and GitHub's checks are fixed. See `CHANGELOG.md` |
| 10.55 | **CRITICAL files stay out at import**, plugins and themes included, with a second scan before anything is copied; an SQL-dump import rewrites the old address in the content. See `CHANGELOG.md` |
| 10.54 | **The encoded-blob rule is linear**, and WPVulnerability entries with no score are read instead of counted as no answer. See `CHANGELOG.md` |
| 10.53 | **The signature scan no longer stalls on a large site**. See `CHANGELOG.md` |
| 10.52 | **Live pulls past host firewalls** (`--host-firewall`), and fewer false alarms at import. See `CHANGELOG.md` |
| 10.51 | **The WASP Hive moved to its own repository**, WASP-Hive. See `CHANGELOG.md` |
| 10.50 | **A live site pulled over HTTPS** with the WASP Site Transfer plugin; post-quantum SSH key exchange. See `CHANGELOG.md` |
| 10.49 | **Alpine 3.24 to 3.25 in place** with `wasp-os-upgrade.sh`. See `CHANGELOG.md` |
| 10.48 | **Upgrades no longer empty root's crontab.** Every upgrade tool up to 10.47 left `/etc/crontabs/root` holding only the lines an upgrade added when it retired none (backups, scans and the operator's own jobs gone). Fixed, with an upgrade step that puts back what an older tool removed and leaves a job listed twice listed once. Found by `test/test-upgrade-from-old.sh`, which upgrades a 10.26-built VM with its own 10.26 tool. The installer opens with the WASP seal and links to support WASP |
| 10.47 | **CI tests WASP's PHP on the PHP production runs.** The real-WordPress tests run inside `wordpress:7.2-php8.5-apache`, and its php8.4 and php8.3 siblings. Every shipped PHP file, the PHP inside the shell scripts and every PHP test are checked with all error levels on, and every PHP error during the WordPress tests is recorded and checked (`test/test-php-compat.sh`). It found seven reads of `$http_response_header`, which PHP 8.5 deprecates, in the health and header checks; they now use `http_get_last_response_headers()`. The Alpine job moves to 3.25 and PHP 8.5 |
| 10.46 | **A second Wordfence token.** Optional, for the production feed when the feed is `both`, so it no longer waits behind the scanner request or is skipped when that one was refused. Asked at install; `wp-plugins.sh set-key wordfence2` on a VM |
| 10.45 | **Fixes from the first 10.44 install, and a backup job at install.** The WordPress container has one definition (`wasp-wp-run.sh`), so a rebuild by the service no longer takes the site down or drops GeoIP; Podman 6's registries format; the guest's `/etc` readable; first boot in the background with a bounded clock sync; no `wp-config.php` copy in the web root; import false alarms (WPForms' `.htaccess`, the cron line, fonts, comment spam) fixed; `wasp-wp` and `wasp-users.sh add`; the installer puts the VM in a Proxmox backup job |
| 10.44 | **The built image, reviewed.** Each VM records what its disk was built from (`/etc/wp-install/base-image.txt`): release, every package and version, repositories, builder and its checksum, options, keys, image checksum, because a verified build is not a repeatable one. The builder uses WASP's own copy of Alpine's keys, never the host's. Only tested branches and `https://` mirrors as overrides. A failed or interrupted install leaves no work image. CI boots the image on Proxmox-like hardware and logs in over SSH |
| 10.43 | **New VMs run Alpine 3.25, built from Alpine's packages.** `install.sh` builds each VM's disk with the vendored `alpine-make-vm-image` instead of downloading Alpine's cloud image: Alpine made no x86_64 BIOS image after 3.24.1, and 3.24's community repository, where Podman lives, lost support when 3.25 came out. Every package is verified against Alpine's signing keys as it is installed. `linux-lts` from the start, so no kernel-switch reboot. CI builds the image and boots it under SeaBIOS. Existing VMs stay on 3.24 until the in-place upgrade step |
| 10.42 | **A firewall reload replaces WASP's table only.** `/etc/nftables.nft` began with `flush ruleset`, which removes every table in the kernel, so each reload (`web-allow`, `smtp-repin`, `nft -f` by hand) also removed Podman's container networking and the CrowdSec bouncer's ban set until each re-added its own. The file now replaces `table inet filter` alone, in one transaction; the upgrade rewrites a VM's existing file and checks it. The Hive's file the same. `test-firewall-reload.sh` loads the real ruleset beside stand-ins for those tables |
| 10.41 | **The candidate's account, checked end to end.** Refused from production's container as well as proven for the candidate; production's login looked for in the docroot; the candidate's own login off every command line; a drop confirmed (exit 5 and an event if not); accounts a killed run left swept by the next run, daily, and once by the upgrade (earlier updates left one every run); the override only as `--candidate-production-login`, confirmed. `test-update-wp-e2e.sh` runs the real `update.sh wp`. `wp-health-check.sh` reports a refused database login as one, on PHP 8 |
| 10.40 | **The update candidate's read-only database account fails closed.** If the account cannot be made, bound to the candidate's address and proven (a read, a refused write), the update stops; production's login only with `CANDIDATE_DB_READONLY=0`. One exit handler for the lock and the account: both were being left behind, and Ctrl-C did not stop an update. The candidate's environment no longer holds production's database login. The README describes all of it as it is |
| 10.39 | **Search engines without an SEO plugin.** Titles and descriptions per page (a "Search & sharing" box), sharing tags, the business as JSON-LD for Google, noindex kept out of the sitemap, attachment pages and old sitemap addresses redirected. What Yoast, Rank Math, All in One SEO and SEOPress left is read from the database, placeholders expanded, so they can go; `switch` moves their redirects to Apache and deactivates them. Redirects answered by Apache. A daily check emails a site left hidden from search engines and tells the Hive. `wasp-seo.sh`; menu 10 |
| 10.38 | **Site options without four plugins.** Comments off (closed everywhere, existing ones hidden and kept, the form refusing), new JPEG and PNG uploads saved as WebP (the file as uploaded kept), an animated, self-contained maintenance page that answers 503 while editors who are signed in keep working, and Umami visitor statistics with the security header opened for that one server. Settings live on the VM, read-only to WordPress. New installs and imports start with comments off and WebP on; an upgraded site is unchanged until you choose. `wasp-site.sh`; menu 9 |
| 10.37 | **Downloads behind a form**, without Gravity Forms: one hidden field in a WASP contact form emails you the lead and hands the visitor the file through a signed link that expires in an hour. The files live in a folder Apache refuses to serve directly. `wp-downloads.sh` adds, lists, removes and proves it closed. A `return` field sends any form back to a page on the site. Menu: Diagnostics 16 to 18 |
| 10.36 | **Components brought up to date.** New VMs: WordPress 7.2 on PHP 8.5 (8.4 leaves active support on 31 December; WordPress fully supports 8.5), CrowdSec v1.8.3, Trivy v0.77.0, Alpine fallback image 3.24.1. Existing VMs keep what they run until told; the upgrade says how (`update.sh upgrade`, `update.sh wp 7.2-php8.5-apache`, `update.sh crowdsec v1.8.3`), and Trivy now refreshes itself through its verified download, which until now could never install it. `wasp-triage.sh` no longer calls WordPress 7.2 "known vulnerable". CI: WordPress 6.9.12 and 7.2, WP-CLI 3.0.1, actions/checkout v7 |
| 10.35 | **Domains sold by their registrar, such as GoDaddy.** A registrar that auctions a lapsed domain before deleting it hands it to the buyer with its old registration date, so 10.34's "registered again" rule could not see the most common route. Now caught while it lapses (registry hold, redemption, pending delete; an expiry date passed, from the registrar's own record) and after the sale (a parking or domain-sale service's nameservers, such as GoDaddy's NameFind and Afternic, or a registrar's expired-domain service, checked by the VM itself over DNS; a different registrar or nameservers than the Hive first saw). GoDaddy's expired and for-sale pages are recognised. Works wherever any domain's DNS is hosted |
| 10.34 | **Where links to other sites lead now.** One school site in four links somewhere it never meant to: a church or club let its domain lapse and a gambling or adult site bought it. Nothing on the site changed, so nothing saw it. `wp-links.sh destinations` lists every other site the content links to and asks where each leads now: Cloudflare's family filter (adult, malware), whether the domain still exists, and, through a WASP Hive with `LINKCHECK=1`, the registry date and what the page there is. A domain registered again after the page linked to it has a new owner. Daily, emailed, a SIEM event per new domain; `clean --links` removes the link and keeps the words. Menu: Security 45 |
| 10.33 | **Getting people back in, and Proxmox backups checked.** `wasp-users.sh` reads an account and says what is keeping them out: the password, a lockout, a two-factor setup time that ended, or a lost device. It then fixes it: three ways to reset a password, unlock, more time for two-factor, or a fresh start after a lost phone, with the login typed back for an administrator. `wasp-offsite-backup.sh proxmox` lets the VM see each Proxmox backup of itself through the guest agent, so the backup checks pass or fail on the last backup seen instead of a note. Menu: 8, and Backup 11–12 |
| 10.32 | **The first-run walkthrough runs the checks.** `g` in `wasp-menu.sh` is now one screen per step (know what you have, make recovery real, close the admin door, prove the perimeter, a site you did not build, when it all passes), each running its checks when picked and showing what has passed or failed on this VM; before, it showed a list of menu numbers and went back to the main menu |
| 10.31 | **Security events for a SIEM.** Every security event WASP has (scans, exploited vulnerabilities, lockouts, administrator and settings changes, updates, backups, TLS, configuration changes and every alert email) is written as one JSON line to `/home/wpuser/wp/logs/wasp-events.log` for a SIEM to read with no decoder (`wasp-event.sh`, `docs/SIEM.md`); updates, upgrades and imports are bracketed by start and end events naming what changed, so a file-integrity alert can be matched to its update; `wp-hardening.sh siem-allow <manager>` opens 1514-1515 to that one address only |
| 10.30 | **Imports from two files; no redundant security plugins.** `wp-import.sh restore site.tar.gz --db site.sql.gz` (or both in the inbox, paired), and `add-db` for a set already extracted; Wordfence, login-hiding plugins and login limiters are not imported (`--keep-plugin` keeps one), are taken out of `active_plugins`, and Wordfence's tables are dropped; a small gzipped dump is no longer taken for an empty tar archive; the release-signing tool stays out of the repository, and refuses to sign a tree that contains a copy of itself |
| 10.29 | **Exploited first; a signed release that covers the Hive.** Findings on CISA's list of vulnerabilities exploited in the wild are marked and lead the scan, the daily mail, the weekly report and the Hive; opener isolation (COOP) on by default and hotlink protection as a setting (`wp-hardening.sh headers`); the release-signing tool (kept with the key, not in this repository) builds a manifest that covers `hive/`, and the signature job on main checks that it does |
| 10.28 | **Fewer false alarms, more of the real ones.** Maps, reCAPTCHA, fonts and videos are allowed in the security header as a setting, with a report-only mode that says what a site needs (`wp-hardening.sh embeds`); a reviewed file is accepted by checksum and reported again the moment it changes (`wp-malware-scan.sh accept`); a busy WPVulnerability means yesterday's answer, said, not INCOMPLETE, and findings say whether the update on offer fixes them; the HTTPS check covers www, the chain and an unreachable site, and asks DNS; WordPress waits at boot until it could connect; offsite copies can be recorded as the hypervisor's; the Hive's log is rotated |
| 10.27 | **The site's mail through the client's own server.** WASP's alerts stay on the operator relay; contact forms, password resets and notifications can go through the client's Microsoft 365 (Graph over HTTPS, no SMTP AUTH, no port 25) or their SMTP server on 587/465 (`wp-mail.sh client setup`). If the client's path fails, the message goes through the relay instead, Reply-To kept, and the reason is logged. `wp-mail.sh setup` now re-pins the firewall to a new relay, and `wp-mail.sh log` reads the right folder |
| 10.26 | **Upgrades add the egress a VM needs.** `wasp-upgrade.sh apply` adds WordPress's update servers and the licence server of each commercial plugin or theme installed on the VM when the allowlist lacks them (`wasp-egress reconcile`), only adding, never re-adding what `deny` removed; `check` lists them. One spam word in ordinary writing (an article naming a casino once) is no longer spam; short, hidden or Sheets-pasted wording still is |
| 10.25 | **One-step upgrades.** `wasp-upgrade.sh check` and `apply` download the newest release themselves when none is named (or `WASP_RELEASE_URL`), and verify it against the VM's pinned key exactly like a copied file; the menu's 23 and 24 need only Enter. The weekly report says what it is waiting for instead of sitting silent |
| 10.24 | **Alpine-only bugs, found by CI on Alpine.** BusyBox `date` has no relative dates and musl refuses regex repeat counts over 255; four tools fell back silently: vulnerability exceptions expired the day they were granted, "expiring soon" never fired, `security.txt` was written already expired, and the import scan's hidden-link check counted nothing. All fixed; `check-busybox-compat.py` refuses those forms |
| 10.23 | **No false spam from ordinary words.** The spam domain and address tests matched "cialis" inside *specialist* and "casin" inside *casing*, so a supplier named for its specialists read as a spam domain that `clean --links` would accept, and the scan counted every revision of a page about specialists as spam. Both fixed in the scanner, the save-time alert and the import scan; the scan's revision count now uses the cleaner's own test |
| 10.22 | **Readable status, CI, cleaner crawls.** `TODO.md` sorts every capability by its evidence (proven on hardware, in automated tests, or per client), its history archived; `ARCHITECTURE.md` maps every component to one of five subsystems, held by a check; a GitHub Actions workflow runs the full suite, real WordPress and Alpine, and verifies the release signature without ever holding the key. `wp-links.sh broken` lists `fax:` and other non-web links as links visitors cannot follow instead of 404s; typed confirmations ignore a pasted space |
| 10.21 | **Older VMs trust only their proxy.** A VM provisioned before 10.6 still read the WordPress image's own `remoteip.conf`, which declares every private range a proxy, so Apache took `X-Forwarded-For` from any private address. `wp-hardening.sh remoteip-fix` (run by the 10.21 upgrade step) records the mask in `wp-run-extra.env`, disables the file in the running container, and verifies against the files Apache actually loads. `wasp-egress discovery report` names common denials (the Wordfence plugin's `noc1.wordfence.com`, IndexNow, Google Fonts, Gravatar, GitHub) and when each is needed |
| 10.20 | **GeoIP VMs upgrade cleanly.** `wp-geoip-setup.sh` no longer rewrites a line of the installed `update.sh`, which made every GeoIP VM fail the integrity check and blocked its upgrades as "modified"; `wasp-upgrade.sh` recognises that old edit and replaces it; a new check stops any script editing a signed tool again |
| 10.19 | **Spam in any builder or theme.** The scan, `wp-links.sh clean --links <domains>` and the save-time alert now cover the block editor and block plugins, Divi/WPBakery/Avada shortcodes (URL-encoded links too), Beaver Builder, Bricks, Oxygen, Breakdance and other builders' page data, site-editor headers and footers, patterns, theme and Customizer settings, widgets and menus. The unit around a link goes only when nothing but spam is left. Tested on real WordPress, with and without Elementor |
| 10.18 | **Upgrades, and cleaning spam up.** `wasp-upgrade.sh` brings a VM to a new release: verified against the key pinned on the VM, planned (tools, mu-plugins, rules, cron, build-time config reported), backed up, applied the same way every time, safe to repeat, and rolled back on request. An edited tool blocks it. `wp-links.sh clean` removes named spam widgets, titles, articles, revisions and IndexNow entries through Elementor's own save, with evidence and a database backup first. Spam links are emailed **as they are saved**. The import scan names spam titles and articles by ID and lists the application passwords a site brings; `wp-forensics.sh app-passwords` reviews and revokes them |
| 10.17 | **Spam links and broken links.** `wp-links.sh spam` finds injected gambling, pharmacy and adult links, spam titles and articles, Sheets-pasted and hidden links, naming the page and Elementor widget; it also runs weekly. `wp-links.sh broken` crawls the site through the proxy. **Readable scans:** the import scan checks content in the dump and ends with a verdict in words, with what happens to each finding and the next command; `wp-import.sh report` shows the saved scan; signature matches are grouped by rule with plain explanations and short paths |
| 10.16 | **Security alerts.** WordPress emails the operator when an administrator is added, removed or signs in from a new address, when credentials, two-factor, plugins or key settings change; the VM emails when the site goes down and recovers, when an administrator appears in the database, and when plugin files or WASP's tools are modified (`wasp-alerts.sh`). **Fixes from a real import:** `wp-rotate-secrets.sh smtp` now really changes the password; `wp-mail.sh doctor` names mail-override plugins and no longer reports the SMTP mu-plugin missing; an UpdraftPlus restore leaves plugins' own `.sql` files alone; the scanner stops flagging chance `<?=` bytes in images and core files identical to the pinned image; the on-VM tooling check no longer reports files a VM never keeps |
| 10.15 | **wp-admin through the proxy from the LAN and overlays.** The proxy is declared once, as a single-address `RemoteIPInternalProxy`; `RemoteIPTrustedProxy` discarded every private administrator address and answered wp-admin with 403. **`wp-hardening.sh remoteip-fix`** repairs VMs built earlier, in place, with rollback. README explains the two different 403 pages and the DNS fix for the proxy's |
| 10.14 | **UpdraftPlus sets import as one site.** Name any part, or nothing. The set is checked as a whole: a missing or encrypted database or one hostile zip refuses it. **`wp-import.sh restore`** runs extract → scan → apply in one command. **Clean-up:** the archives and the staging copy are deleted after a successful import, `clean` handles abandoned ones, and a daily job removes anything 30 days old |
| 10.13 | **Optional CrowdSec AppSec** request inspection, light ruleset only (no CRS), with the open 1.8.x memory-growth report stated up front and a watchdog that restarts CrowdSec below its cap. It was found that the `appsec-wordpress` rules every VM installed had never inspected anything. **install.sh builds a WASP Hive** (role choice), and **joins a VM to one** at install. **Egress to the Hive** from the menu: one rule to one address, a name resolved once and pinned |
| 10.12 | **WASP Hive**, a read-only fleet console. VMs push a report every 15 minutes over TLS pinned to the Hive's own key, and the Hive holds no credential for any VM. One page per fleet and per VM: vulnerabilities, malware, integrity, CrowdSec, backups, open egress, controls, 30-day trends. Optional Wazuh (agent, file-integrity events, SCA). Compliance evidence mapped to CIS v8, PCI DSS 4.0, HIPAA, SOC 2 and NIST CSF 2.0, with WASP's exemptions and deviations stated per control |
| 10.11 | **The first real import.** On a real compromised site, two findings were false alarms at full confidence, the prefix repair could rename every role key twice, and `scan` checked a directory with no `wp-content` and called it clean — while the one real piece of malware, disarmed by renaming it `.php.bak`, was reported by nothing. All fixed, with fixtures that fail on 10.10. Then **automated remediation** of that shape (planted files quarantined, modified plugins reinstalled, planted accounts locked), **egress that closes within the hour** for anything but theme vendors, file-sharing services opened only for a download, **alert e-mail that actually sends** (it authenticated with an empty password) and a **weekly security report** from every VM, WPVulnerability retries and range rules as the provider applies them, an upstream LAPI reachable under restricted egress, and an `nginx-snippet` that loads in stock nginx |
| 10.10 | **The code review.** Hostile archives (tar hard links, unchecked zips), a login lockout that did not stop a login, MFA past the grace window made a hard wall, a malware scanner that reported clean after finding things, PHP running from uploads via `AddType`, and the database root password removed from the WordPress container |
| 10.9 | WPVulnerability on by default, so a VM without a Wordfence token is scanned rather than unscanned |
| 10.8 | A vulnerability scan that could not run now reports failure instead of silence; staged plugins checked before import; time-boxed import sources |
| 10.7 | Native `.wpress` import, parsed in a locked-down container rather than on the host |
| 10.6 | The `remoteip.conf` mask that the GeoIP rebuild undid; one version number; CrowdSec v1.8.1 |
| 10.5 | PHP php2shell RCEs (CVE-2026-109618/109619), and the image pin that held VMs on a vulnerable PHP |
| 10.4 | **A control that was present, correct, and inert.** Behind a reverse proxy, CrowdSec bans the real client address at a firewall no packet from that address passes through — and the production gate *required* that bouncer, so it certified detection-only as enforcing. Enforcement is now chosen (`upstream` / `detect-only` / `local`), TRUST-COUNT is asserted at every write site, split-horizon loopback is handled, and the proxy settings are presettable for a fleet. [Full notes](docs/RELEASE-10.4.md) |
| 10.3 | Username enumeration closed; a long-window counter for slow-drip attacks the 20-minute limit cannot see; a contact handler that removes the need for a plugin; one version number instead of a release plus a build stamp that had been wrong for weeks. [Full notes](docs/RELEASE-10.3.md) |
| Unreleased | Forensic audit fixes (root-SSH fallback removed, CrowdSec bouncer + CSP + IPv6 config hardening, `uploads-php` auto-expiry, a VM-side error-handling bug) and a `git`-free single-command install via a self-fetching `install.sh` — see below and TODO.md |
| Unreleased | Repository restructuring: the single 8,694-line script became `install.sh` + `lib/` + `payload/` (see [Repository Structure](#repository-structure)); every heredoc that generated an executable script is now a real file; `scan-heredocs.py` retired (see below) |
| v8-1 | Static-review fixes: `validate-wordpress.sh`'s BusyBox-incompatible wget options, `update.sh upgrade`'s swallowed exit status, MariaDB LTS/EOL allowlists, and atomic backup publication |
| v8 | Version discovery (`update.sh versions`), a guided cross-component `update.sh upgrade`, MariaDB LTS-awareness, and the `production` fail-closed nftables dependency |
| v7-16 | Post-install field-bug sweep after the v7-15 fixes reached real hardware |
| v7-15 | Fixed a real-world install failure where WordPress could never resolve `mariadb` (the host firewall silently dropped container DNS at the input chain); log rotation moved to hourly so the size cap is real; verified backups now include routines/events/triggers; the nftables ruleset is syntax-checked before load; CIDR/IP prompts validated at input time |
| v7-14 | Custom `/wp-admin` slug made functionally real (it was previously cosmetic and could even lock you out); unbounded log growth fixed with logrotate + container log caps; `validate-wordpress.sh` rewritten with copy-paste remediation and `--section` scoping; WordPress HTTP health check hardened against offsite redirects and hangs |
| v7-13 | Response to an independent security audit: per-component update reporting instead of stopping at the first failure; verified daily backups (`wp-db-backup.sh`); Trivy supply-chain hardening (commit-pinned installer, real scan-failure-vs-finding distinction); read-only candidate mounts; the `standard`/`production` deployment profile toggle introduced |
| v7-12 | State-file integrity (atomic writes, re-validation on load) and credential exposure closed — MaxMind credentials off the command line, `vars.sh` values properly shell-escaped |
| v7-11 | Removed a stale static MariaDB `/etc/hosts` entry that could shadow DNS and break WordPress's database connection right after an update |
| v7-9 – v7-10 | MariaDB update path hardened end-to-end: verified backups, filesystem-level data snapshots, `mariadb-upgrade` exit status checked, WordPress re-verified against the new database before the rollback path is discarded |
| v7-6 – v7-8 | Network segmentation introduced (`wp-front` / `wp-db`, the latter `--internal`); rootless Podman support removed in favor of a single, better-tested rootful path; dedicated non-root SSH admin account; SHA256 digest pinning via Skopeo; WordPress candidate/cutover update pattern |
| v7-3 – v7-5 | Custom `wp-admin` slug and GeoIP country filtering introduced; Alpine SHA-512 image verification added; CrowdSec bumped for a WAF-bypass CVE |

**A note on `scan-heredocs.py`:** earlier revisions shipped this as a companion static check. It caught one specific bug shape — a heredoc meant to write a literal, executable script file left with an unquoted delimiter, so its `$(...)`/backticks fired immediately instead of staying literal for the script to run later. That shape needs a heredoc whose body becomes an executable script; after this restructuring, no such heredoc exists anywhere in the repository (every one of those bodies is a real file under `payload/` now), so the tool was retired rather than kept as a check that can only ever pass. See `CHANGELOG.md` and `test/README.md` for the full reasoning.

---

## Credits

- [8G Firewall](https://perishablepress.com/8g-firewall/) — Perishable Press (free for all use; credit kept intact in the generated `.htaccess`)
- [CrowdSec](https://www.crowdsec.net/)
- [MaxMind GeoLite2](https://www.maxmind.com/en/geolite2/geolite2-free-geolocation-data) (requires a free account and acceptance of MaxMind's EULA)
- [Trivy](https://github.com/aquasecurity/trivy) — Aqua Security
- [Lynis](https://cisofy.com/lynis/) — CISOfy
- [Alpine Linux](https://alpinelinux.org/)
- [Podman](https://podman.org)

---

## License

[MIT](LICENSE) — Copyright © 2026 IronVeil Systems.

Contributions are licensed inbound on the same MIT terms — see [CONTRIBUTING.md](CONTRIBUTING.md), which also explains plainly what that does and does not secure against a relicensed fork.

---

---

<div align="center">

**Built and maintained by IronVeil Systems DevOps**

*"~91% of WordPress vulnerabilities live in plugins — where most hardening never looks. This one does."*

Issues and pull requests welcome. If you find something this gets wrong, that's the most useful thing you can send.

</div>
