# Advisories: the flaws in the news, and this VM

*Reviewed 2026-12-22, for 10.59.* What each means for a WASP VM, and what WASP does
about it. **The cure is always the fixed version.** What WASP adds is for the days
before you have it.

To see where a VM stands: `doas wasp-host-scan.sh` and `doas validate-wordpress.sh`.

## The kernel

| Flaw | What it is | Fixed in | What WASP does |
|---|---|---|---|
| **[CVE-2026-98432](https://access.redhat.com/security/cve/cve-2026-98432)** | Through any open TCP port, no login: memory corruption in the kernel, and shown to give root | 6.12.113, 6.18.56, 7.2.10, 7.3 | Drops the packets it needs (IPv4 TCP with IP options) before the kernel handles them, for the VM and its containers. Turns off multipath TCP, the route the published demonstration used. Names a kernel without the fix |
| [CVE-2026-139281](https://orca.security/resources/blog/21-year-old-linux-kernel-flaw-enables-firewall-bypass-via-crafted-ipv6-packets/) | IPv6 fragments get past firewall rules | 6.12.119, 6.18.65, 7.3.6 | Drops IPv6 fragments. Names a kernel without the fix |
| [CVE-2026-145930](https://socprime.com/blog/cve-2026-145930-dirty-wrap-linux-kernel-vulnerability/) "Dirty Wrap" | A program on the machine, or in a container, becomes root, if the kernel's TLS module is loaded | 6.12.122, 6.18.68, 7.3.9 | Keeps that module from loading. Names a kernel without the fix |
| [CVE-2026-53362](https://access.redhat.com/security/vulnerabilities/RHSB-2026-009) | Out of a container, through IPv6. Used by attackers | Summer 2026 | Nightly updates. Any kernel that passes the three above has it |

**A kernel fix does nothing until the VM restarts.** Alpine 3.25.1 brings 7.3.9, which
has all four.

**Your Proxmox host has the same kernel flaws, and WASP cannot fix it.** Proxmox fixed
CVE-2026-98432 in `7.0.14-25-pve`; its 6.x kernels, and so Proxmox VE 8, have no fix.
Check with `uname -r` on the host. The same goes for your reverse proxy, your backup
server and every other Linux machine that listens. OPNsense is FreeBSD, not Linux.

## PHP, WordPress and the database

| Flaw | What it is | Fixed in | What WASP does |
|---|---|---|---|
| [CVE-2026-151113](https://blog.qualys.com/product-tech/2026/12/18/php-december-2026-security-release-root-cause-analysis-and-qualys-detection), CVE-2026-150630 | Memory corruption in PHP inside Apache, which is how WASP runs it | PHP 8.5.14, 8.4.29 | Not reachable as built: one needs an Apache error page written in PHP, the other `virtual()` or server-side includes, and WASP sets up neither. The validator still says when PHP is older. `doas update.sh wp` |
| CVE-2026-109618, CVE-2026-109619 "php2shell" | Runs code before any login | PHP 8.5.12, 8.4.27 | The validator **fails** on an older PHP, and the upload-progress trigger is off |
| **[CVE-2026-119977](https://www.cisa.gov/known-exploited-vulnerabilities-catalog)** | Runs code while WordPress updates itself. Used by attackers | WordPress 7.0.8, 7.1.4; 7.2 is later | The folder it runs from is closed to browsers. `wasp-triage.sh` calls an older WordPress CRITICAL |
| **[CVE-2026-87902](https://www.cisa.gov/news-events/alerts/2026/09/25/cisa-adds-one-known-exploited-vulnerability-catalog)** | A page request makes WordPress run a file on the server. Used by attackers | WordPress 7.0.6, 7.1.2 | The same. Until 10.59 the triage check passed 7.1.1 and 7.1.3; run it again after upgrading |
| [CVE-2026-92262](https://computingforgeeks.com/mariadb-cve-2026-92262/), CVE-2026-85746 | Someone with a database login runs code on the database server | MariaDB 11.4.13 | The database answers only to WordPress, so it takes a hacked site first. The validator says when it is older. `doas update.sh db` |

## SSH and containers

| Flaw | What it is | Fixed in | What WASP does |
|---|---|---|---|
| [CVE-2026-123158](https://www.stepsecurity.io/blog/cve-2026-123158-sshhole-openssh-musl-password-bypass) | On Alpine, a long password opens accounts that have none, where SSH takes passwords | Alpine's packages of 5 November 2026 | SSH takes keys only. Installs before 10.59 could be left on passwords by giving no key: `wasp-host-scan.sh` says so if yours was |
| [CVE-2026-115520](https://vulners.com/vulnrichment/VULNRICHMENT:CVE-2026-115520) | A hostile image gets past a read-only container, in crun | December 2026 | Nightly updates. Every image WASP runs is fixed to an exact copy |

## Poisoned plugin notices, December 2026

Eight [ExtendThemes plugins](https://thehackernews.com/2026/12/hackers-poison-wordpress-plugin.html)
(Kubio, Colibri and others) and [Popup Maker](https://www.bleepingcomputer.com/news/security/hackers-poison-popup-maker-plugin-feed-to-backdoor-wordpress-websites/)
1.17.1 to 1.24.0 showed news from their makers in wp-admin. Attackers took over the
news. An administrator who only opened the dashboard ran it, and it made hidden
administrators.

No plugin was changed, so no version check or file check sees it. On a WASP VM the site
cannot fetch such news unless its server is on the list, plugins cannot be installed
from wp-admin, and new administrators are looked for in the database every hour. But a
notice fetched by the *browser* is outside all of that. If a site has one of these:

```sh
doas wp-forensics.sh admins
doas wp-malware-scan.sh full
doas wp-plugins.sh update-plugins popup-maker
```
