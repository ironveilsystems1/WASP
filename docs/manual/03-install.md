# 3. Install

About fifteen minutes, most of it waiting.

## Run it

On the Proxmox host, as root (choose your node, then *Shell*):

```sh
apt install -y minisign      # the tool that checks the release is really ours
curl -fsSL -O https://raw.githubusercontent.com/ironveilsystems1/WASP/refs/heads/main/install.sh
chmod +x install.sh
./install.sh
```

It downloads the rest of the release and checks the signature on it before running any
of it. If the signature is missing or wrong, it stops. That is not an error to work
around: it means the files are not what IronVeil published.

**`minisign` is the tool that checks, and Proxmox does not come with it.** That is the
first line above. If you skip it, the installer offers to install it for you. If you say
no, or run it from a script with nobody to ask, it stops: "minisign is not installed" is
about your host, and `apt install -y minisign` is the whole cure. (If apt
cannot find it, run `apt update` first. An error there about the *enterprise* repository
only means the host has no subscription.) The VM gets its own copy when it first
upgrades.

There are no command-line options. It asks, you answer, and Enter takes the answer in
brackets. Nothing is created until the summary at the end, where you can still say no.

<!-- diagram:install -->
<img src="../../docs/diagrams/install.svg" alt="How a VM is built. You answer the questions; nothing is created until you say yes. The disk is built and filled before the VM first starts. First boot: updated, then restarted on the new kernel. The firewall is up before any container is. Bans, scans, backups and alerts. It tests itself, and says what is not right yet." width="100%">

<details><summary>The same in words</summary>

1. You answer the questions; nothing is created until you say yes.
2. The disk is built and filled before the VM first starts.
3. First boot: updated, then restarted on the new kernel.
4. The firewall is up before any container is.
5. Bans, scans, backups and alerts.
6. It tests itself, and says what is not right yet.

</details>
<!-- /diagram -->

## What it asks

| Group | Questions | Notes |
|---|---|---|
| The VM | ID, root password, name, storage, network bridge, VLAN | It lists what your host has |
| Network | Automatic or fixed address, gateway, DNS | Fixed, unless you are only trying it out |
| Your access | SSH keys, admin user name | At least one key. SSH does not accept passwords |
| Firewall | Who may reach SSH, the site and wp-admin; the proxy's address | Leave blank to allow anyone |
| CrowdSec | Where bans are enforced, addresses never to ban | Add your own address |
| Outbound | Restrict the VM's ports as well | On top of Squid, which is always on |
| Email | The mail server, account and app password | It offers to test it |
| The site | Domain, HTTPS or not, title, admin email | HTTPS if a proxy handles it |
| Login page | The slug | Something not guessable, and without "login" or "admin" in it |
| Alerts | The address that receives them | Not one on the site's own domain |
| Backups | A Proxmox job, or a destination of its own | See chapter 12 |
| Page builder | Elementor, Divi and others | Lets the site reach that company's servers |
| Two-factor | Required for administrators, and how many days they get | Yes, and 7 |
| Known plugin flaws | Use WPVulnerability; the Wordfence token; which of its lists; one token or two | Yes; your token; `scanner`; one. The last question comes only if you choose `both` lists. See chapter 11 |
| Extras | ClamAV, AppSec, CrowdSec's address lookups, country filter, statistics, comments, fleet console | Safe to skip and add later |

Not asked, because they are always on: the Squid proxy, images fixed to an exact
version, the firewall, and vulnerability scanning.

## Then wait

The VM starts, updates itself, and installs. Watch it from the host:

```sh
qm terminal <VMID>        # Ctrl+O to leave
```

It finishes with a box that gives you the address, the login address, and where the
passwords are kept. Take a note of the login address.

## If it says "not certified"

The VM is built and its tools work, but something that has to be true is not: mail
could not be reached, say, or two-factor is waiting for WordPress to be set up. The
reason is listed. Fix it, then:

```sh
doas wasp-triage.sh --recheck-blockers
```

## Installing by script, or from your own copy

Presets for a fleet, pinning an exact version, checking a release by hand and
development copies are in [Installing: the details](../reference/install.md).
