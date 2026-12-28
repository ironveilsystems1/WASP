# 2. Plan

Twenty minutes here saves an evening later. Everything the installer asks comes back
to these decisions.

## You will need

- Proxmox VE 9, updated, and root on it. The installer warns about a host kernel that
  is open to CVE-2026-98432; Proxmox VE 8 no longer gets fixes for it
- 2 CPU cores, 2 to 4 GB of memory and 20 GB of disk free for each site:

  | Memory | For |
  |---|---|
  | 2 GB | One ordinary site: pages, a blog, forms |
  | 3 GB | A shop, or the request filter (AppSec). The installer's suggestion |
  | 4 GB | A large or busy site |

  You can change it later in Proxmox: shut the VM down, set the memory, start it
- `minisign` on the Proxmox host, to check that the release is really ours:
  `apt install -y minisign`. Proxmox does not come with it
- `rsync`, `fdisk` and `e2fsprogs` on the host too. The installer names any that is missing
- An SSH key. To make one on your own computer: `ssh-keygen -t ed25519`
- A domain name, and access to its DNS
- Somewhere for HTTPS to end. **Nothing in the VM serves port 443**: that is your
  reverse proxy's job
- A mail account the site can send through (an address and an app password)

## Decide these first

| Decision | Recommended |
|---|---|
| VM address | A fixed one. A site whose address moves is a site that goes down |
| Network | A VLAN of its own. Sites should not be able to reach your office, or each other |
| Who can reach SSH | Your own network or VPN only |
| Who can reach wp-admin | Your networks only, if the people who edit the site are always on them. Otherwise leave it open and rely on two-factor |
| Reverse proxy | One you already run, or [IronVeil's NPMplus build](https://github.com/ironveilsystems1/npmplus) |
| DNS resolver | One that filters malicious names. The installer offers several |
| Backups | A Proxmox backup job to another machine. See chapter 12 |

## If visitors arrive through a reverse proxy

They nearly always do. Two things then matter more than anything else on the list:

1. **The VM must know the proxy's one address.** It trusts the visitor's address only
   when that machine passes it on. Give a range, and anyone in the range can pretend
   to be anyone.
2. **Bans must be enforced at the proxy.** Every request reaches the VM from the
   proxy's address, so a ban on the VM's own firewall stops nobody. The installer
   asks where bans happen: choose *upstream*, and give it the address of the CrowdSec
   on your proxy.

Setting up Nginx Proxy Manager or NPMplus, step by step: chapter 9.

## The machine underneath

Proxmox arrives with its own firewall switched off. Whoever can reach the host can try
its web page and SSH, and whoever gets in has every VM. [Switch it on, with a way back if
you lock yourself out](../PROXMOX-FIREWALL.md).

## Have these to hand

Not all are needed. Each can be added later.

| Item | Where from | For |
|---|---|---|
| Wordfence token | wordfence.com, free account, *Integrations* | Knowing about plugin flaws the day they are published |
| A second Wordfence token *(optional, most sites need one)* | The same place. It must be a different token | Fetching Wordfence's detailed list as well as the early one. See chapter 11 |
| MaxMind account and key | maxmind.com, free | Letting in, or keeping out, whole countries |
| CrowdSec enrolment key | app.crowdsec.net, *Security Engines* | A shared blocklist and a dashboard |
| CrowdSec CTI key *(optional)* | app.crowdsec.net, *Settings, CTI API Keys* | Looking up what is known about an address. The free one allows few lookups a month |
| Backup destination | Proxmox Backup Server. Or an S3 bucket or SSH server, **and an age key** made on your own computer | Copies away from the server. See chapter 12 before you install |

More: [Planning the network](../reference/network-planning.md).
