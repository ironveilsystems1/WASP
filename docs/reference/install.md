# Installing: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Before you use this

This runs in production, but it is worth being honest about what that means.

**Who it is built for.** An MSP running a small number of client WordPress sites
on Proxmox, where the person who installs it knows the stack. That is the
context every design decision was made in: prompts assume you understand the
trade being offered, and the tooling assumes an operator rather than an
automated pipeline.

**Current state.** In use across roughly a dozen client sites, after two months of development and 96 deploy-test-diagnose cycles on real hardware — see [docs/VALIDATION.md](../VALIDATION.md) for what that testing found and what remains unproven. Admin MFA,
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
says no to things. It disables plugin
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

> **Reviewing this code with an AI agent?** Point it at [`AGENTS.md`](../../AGENTS.md) first.

## What This Is

Run `install.sh` on a Proxmox VE host as root. It will:

1. **Ask you a series of prompts** — VM sizing lives in `lib/00-preflight.sh` as variables (not a prompt); networking, SSH access, firewall CIDRs (format-validated, re-prompting on a bad value), a custom `wp-admin` URL, CrowdSec enrolment, and GeoIP filtering are all configured interactively.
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

The build uses [`alpine-make-vm-image`](../../lib/vendor/README.md), Alpine's own tool,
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

## Requirements

- A Proxmox VE host you can reach as **root** (SSH, or the Proxmox web shell / `qm terminal`).
- `qm`, `pvesm`, `pvesh` — ship with Proxmox VE.
- **`minisign`**, to check the release's signature — `apt install -y minisign`. Proxmox does not ship it. The installer offers to install it at a terminal, and refuses to continue without it.
- `qemu-nbd`, `qemu-img` — ship with Proxmox VE.
- `rsync`, `sfdisk`, `mkfs.ext4` — `apt install -y rsync fdisk e2fsprogs` if missing.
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
apt install -y minisign      # checks the release's signature; Proxmox does not ship it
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

> **A clone is not a verified release.** Git commits here are not signed, and `main` is whatever was uploaded
> last. What makes a copy trustworthy is the minisign signature, which `install.sh` checks before it runs
> anything else. The key it checks against is in the same copy, so compare that key once with the one published
> in DNS: `dig +short TXT minisign._wasp.ironveil.systems`. Running a script out of a clone directly, without
> `install.sh` or `wasp-upgrade.sh`, skips the check.

Either way, there are no command-line flags — everything is prompted for interactively, with sensible defaults shown in brackets that you can accept by pressing Enter. Resource sizing (2 vCPU / 4096 MB / 20G by default) is set in `lib/00-preflight.sh` in `CORES`, `RAM`, and `DISK` if you want different defaults before running it.

### Verifying what you run

`install.sh` carries IronVeil's public key. It fetches the release from `main`, checks the signature on the list of files, then every file against that list, and refuses if anything is off ([below](#verifying-what-you-run-minisign)). So someone who changed `lib/` or `payload/` in this repository, without the signing key, would be caught.

What that does not cover is `install.sh` itself, which you download first: whoever could change it could change the key inside it. That is why the same key is also published in DNS, under other credentials. The script compares the two where `dig` or `host` is installed, but a changed script could leave that out, so the comparison worth having is the one you make yourself: the commands are in that section.

If you want a fixed, reviewable reference instead of "whatever `main` is today," pin to a specific commit SHA from this repo's own history:

```bash
WPVM_REPO_REF=<40-char-commit-sha> ./install.sh
```

(if you `sudo`'d into root rather than already being root, use `sudo -E` so the environment variable survives)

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

The check needs `minisign` on the Proxmox host. If it is missing, `install.sh` offers
to install it. Without it the install **stops**: a signature that could not be checked
is treated like one that is wrong.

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
chain, and this page would rather say so than imply otherwise.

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

## Interactive Setup Walkthrough

In order, the script asks about:

1. **VM ID** — auto-suggested from `pvesh get /cluster/nextid`.
2. **Root password** (for local/console access — this is *not* used for SSH; see step 7).
3. **Hostname**, **memory** (2, 3 or 4 GB; `WASP_RAM` presets it), **storage target**, **bridge**, and an optional **VLAN tag**.
4. **Network mode** — DHCP, or static IPv4 (address, prefix, gateway, DNS servers).
5. **SSH public keys** — paste one, press Enter, paste another; blank line when done. A path loads every key in the file, so `~/.ssh/authorized_keys` works as a single answer. `del N` removes one before you commit. At least one is required: SSH is key-only. See [Multiple SSH keys](#multiple-ssh-keys) for what is validated and why.
6. **Admin account username** (default `wpadmin`) — this becomes the `wheel`+`doas` account; its `doas` password is generated, and password SSH login is off.
7. **Firewall CIDRs** — restrict SSH (22) and/or Web (80/443) at the packet level (blank = open to any source). Each value is validated as it's entered; an invalid CIDR or IP re-prompts instead of being silently accepted.
8. **Apache-level `wp-admin` restriction** — a CIDR and/or a single extra IP allowed to reach `/wp-admin` and `wp-login.php`, independent of the nftables rule above. Also validated at input time.
9. **Reverse proxy IP** — if set, `mod_remoteip` is configured so Apache trusts `X-Forwarded-For` from that address only.
10. **Custom `wp-admin` slug** — blank keeps the default `/wp-admin` path. Sanitized to lowercase alphanumeric+hyphen, and rejected (with a re-prompt) if it collides with a real WordPress path (`wp-content`, `wp-login`, `xmlrpc`, etc.).
11. **CrowdSec Console enrolment key** — optional, masked input.
12. **GeoIP filtering** — enable/disable; if enabled, MaxMind Account ID + License Key, then a whitelist *or* blocklist of ISO country codes.
13. **Commercial themes or page builders** — which vendors' servers the site may reach through Squid. Squid itself and image digest pinning are not questions: both are always on.
14. A full **summary screen**, then a final `Proceed? [Y/n]`.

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

If digest pinning is enabled, all three images above are actually pulled and run by `repo@sha256:<digest>` reference, not by floating tag — see [SHA256 Digest Pinning](updating.md#sha256-digest-pinning).

---

## Multiple SSH keys

The installer takes as many public keys as you want. Paste one, press Enter,
paste the next; a blank line finishes. A path loads **every** key in the file,
so `~/.ssh/authorized_keys` is a valid single answer, and `del N` removes one
before you commit to it.

```
  Key or file path : ssh-ed25519 AAAA… work@laptop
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

## One set of guarantees

There are no deployment profiles, `standard`, `lab` or otherwise. Until 10.58 an
older `standard` setting on a VM still turned some refusals into warnings; no
shipped file reads it any more. Why: [`docs/design-notes.md`](../design-notes.md).

- A failed signature, digest or kernel-hardening check **stops the install**.
- **Squid is always on.** It used to be asked, with "no" as the default, and "no"
  built a VM the installer then refused to certify. `validate-wordpress.sh` fails
  a VM that has no Squid, whose Squid is stopped, or whose firewall lets
  WordPress go round it.
- An update is refused when its image could not be scanned.
- `DISALLOW_FILE_MODS` and PHP shell-function blocking are on.
- A VM that cannot satisfy a check still finishes building, so the tools to fix
  it exist, but it is not certified and says so.

**Development checkouts.** An install refuses to proceed unverified,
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

## GeoIP Country Filtering

Optional, off by default. When enabled:

- MaxMind's free **GeoLite2-Country** database is used via the `mod_maxminddb` Apache module, compiled from source in a multi-stage build (the build step runs with `--network host` so it can reach the internet, then is discarded) so it survives future WordPress image updates without persistence hacks.
- Choose **whitelist** mode (only listed countries can reach the site) or **blocklist** mode (everyone *except* listed countries).
- Filtering happens at the Apache layer, before WordPress or PHP ever runs.
- MaxMind credentials are written once to a root-owned, `chmod 600` netrc file (`/etc/wp-install/.maxmind-netrc`) and passed to `curl` via `--netrc-file` — never spelled out on a command line or in the weekly refresh's cron entry, where they'd otherwise be visible to anything reading `/proc/<pid>/cmdline` or `ps aux` for the duration of the request.
- The database refreshes automatically every Wednesday at 06:00 UTC.
- If it fails at install time, re-run `/usr/local/bin/wp-geoip-setup.sh` after fixing your credentials — check `/var/log/wp-geoip.log` for the exact failure.

---
