# Experimental roadmap

*Ideas under test, as of 2026-12-27. Nothing here is in WASP, and nothing here is promised.*

WASP on Alpine and Proxmox stays the product, and keeps getting the fixes. This page is
about what could carry it later: an operating system that cannot be changed while it
runs. If the experiment does not beat Alpine on the points below, it ends.

## Why try it

| Today, on Alpine | On an immutable system |
|---|---|
| Root can change any file. WASP compares its tools with the signed list and reports a change | `/usr` is read-only. A change made around that is gone with the next update |
| `apk upgrade` replaces packages one by one, on the running system | The next version is prepared whole, beside this one, and starts at a reboot |
| Undoing a bad OS update means a snapshot or a backup | The previous version is still there: one command, one reboot |
| No SELinux policy keeps one container from another's files | SELinux is on, with a label for each container |
| A VM is the result of an installer and every upgrade since | A VM is one file. Build it again from that file and it is the same |

Three things it does **not** change: `/etc` and `/var` stay writable, so the site, its
uploads and its database need every check they have now. A flaw in a plugin is as bad as
before. And root can still do harm until the next reboot.

## Which system

**Fedora CoreOS**, for three reasons: Podman is already in it (Docker too, which we would switch off), SELinux is on, and Fedora
publishes an image made for Proxmox. Flatcar is the second choice. It is as sound, and
better supported at some hosts, but it is built around Docker, and its Proxmox image has
community support only. Fedora's `bootc` images are a possible third step: there WASP's
own tools would be part of the image, signed and replaced as one.

What it costs: Fedora moves fast, and a CoreOS machine reboots for every update, about
every two weeks. Alpine boots in seconds and uses less memory. How much less is one of the
things to measure.

## Where it could run

| Host | State | What it means |
|---|---|---|
| **Proxmox** | Fedora has an image and a guide for it. The settings go in through the cloud-init drive | First. Everything can be compared with a WASP VM next to it |
| **Hetzner Cloud** | Not in the list of systems. The image is uploaded as a snapshot, with a community tool. Fedora calls its support emerging | Second. Possible for a test, with a step nobody guarantees |
| **Linode (Akamai)** | Fedora CoreOS has no documented way in. Flatcar has an image and a guide | Only with Flatcar, or not at all |

A rented server is more than another place to install. These parts of WASP lean on your own
Proxmox and proxy, and each needs an answer first:

- No reverse proxy in front: TLS, certificates and the visitor's real address have to be
  handled on the machine.
- No Proxmox snapshots or Proxmox Backup Server: the encrypted off-site backup becomes the
  only one, so it stops being optional.
- No console beside it for a lockout, except the host's own.
- The host can read the machine's disk and memory. Encryption inside the VM does not
  change that.

## The plan

One site, one VM, in a repository of its own. Each step has an end that can be checked, and
the next does not start before it.

| Step | What | Done when |
|---|---|---|
| 1. It starts | A Butane file, checked and turned into Ignition; WordPress, MariaDB and Squid as Podman Quadlet units; the image checked against Fedora's signature | A site answers on Proxmox, built twice from the same file with the same result |
| 2. The walls stand | The three networks, the egress allowlist, the firewall, CrowdSec, SELinux enforcing with no exception | `validate-wordpress.sh`'s checks pass, or have a named replacement |
| 3. It survives | An OS update, then a rollback; a failed start; a backup restored on a new VM built from the file | Each done ten times in a row without a hand on it. Fedora CoreOS does not go back by itself when only the *site* is broken: that check has to be ours |
| 4. The tools | Scans, backups and updates from the same signed release as Alpine, in one tools container instead of packages on the host | No second copy of a tool. 46 of WASP's files name Alpine's package manager or services today, and that is the real work |
| 5. The verdict | Memory, boot time, pages a second, time to restore, hours of upkeep, beside an Alpine VM | Numbers for both, and a yes or a no |
| 6. A rented server | Hetzner, with the four answers above | Only after a yes |

Rules for the experiment:

- **No client site on it** before step 5 says yes.
- **No lighter profile.** Squid, the egress allowlist, CrowdSec and the signature check are
  in from the start, as they are in WASP.
- **WASP does not wait for it.** What helps both (tools that ask "which system?" in one
  place, a VM described in one file) is done in WASP first.

### The repository

`wasp-immutable`: it says what is being tried, and leaves room for Flatcar or `bootc`. It
starts with the Butane file, the Quadlet units, one script that makes the VM on Proxmox, and
a results page that says what failed. It takes its tools from a signed WASP release, and
copies none.

## Post-quantum today

Two different dangers. Traffic **recorded now** could be read once a large quantum computer
exists, so encryption had to change first. A **signature** cannot be forged backwards; it has
to change before such a machine exists, not before today.

| Part | Post-quantum | Notes |
|---|---|---|
| SSH to a VM: the connection | **Yes** | `mlkem768x25519-sha256` first, since 10.50. An old client gets the older kind |
| Visitors' HTTPS | **Yes, if your proxy offers it** | The proxy decides, not WASP. NPMplus offers `X25519MLKEM768`, measured 2026-12-27; every current browser asks for it |
| Off-site backups | **Yes, with a new key** | A key that starts with `age1pq1`. One that starts with `age1` and no `pq1` is the older kind: [how to change it](reference/backup.md) |
| What is on the disk | **Not affected** | Such a machine weakens symmetric encryption and SHA-256 far less, and 256 bits leaves enough |
| SSH keys: who is logging in | **Possible since 10.76** | `ssh-keygen -t mldsa44-ed25519`, with OpenSSH 10.6 or newer on both ends. Ed25519 stays accepted |
| WASP's release signature | **No** | Ed25519, through minisign. The plan is a second, post-quantum signature beside it, and both must be right |
| Website certificates | **No** | Nobody's are: no public authority issues them yet. Let's Encrypt aims for February 2027. Your proxy and the browsers have to support them first |
| Container image signatures | **No** | Images are pinned by SHA-256 digest, which is not affected |
| A VPN in front (WireGuard, NetBird) | **Not by itself** | WireGuard has no post-quantum exchange of its own. SSH and HTTPS inside it keep theirs |

Moving to Fedora CoreOS would change none of these rows. They depend on OpenSSH, OpenSSL and
age, which are current on both.
