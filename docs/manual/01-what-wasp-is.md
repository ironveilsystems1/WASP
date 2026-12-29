# 1. What WASP is

WASP builds one virtual machine for one WordPress site on a Proxmox server you
control, locks it down, and leaves you the tools to look after it. It is free, open
source (MIT), and made by IronVeil Systems.

## The idea

Most hacked WordPress sites are hacked through a plugin. You cannot promise that will
never happen, so WASP is built around two questions:

- **How hard is it to get in?** Two-factor sign-in, a login page that is not where
  robots look, attackers banned by address, plugins that cannot be installed from a
  stolen session.
- **What can someone do once they are in?** Very little. The site cannot send data to
  a server that is not on its list, the database has no route to the internet, the
  neighbouring sites are in other VMs, and yesterday's backup is somewhere they
  cannot reach.

## What is inside

<!-- diagram:components -->
<img src="../../docs/diagrams/components.svg" alt="Components and trust boundaries. A visitor arrives through your reverse proxy and the firewall. WordPress asks the database, over a network of their own. The database has no way to the internet, whatever the firewall says. WordPress may only leave through Squid, to addresses on its list. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans. Each night a backup is made and checked; the off-site copy needs a key the VM does not have." width="100%">

<details><summary>The same in words</summary>

1. A visitor arrives through your reverse proxy and the firewall.
2. WordPress asks the database, over a network of their own.
3. The database has no way to the internet, whatever the firewall says.
4. WordPress may only leave through Squid, to addresses on its list.
5. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans.
6. Each night a backup is made and checked; the off-site copy needs a key the VM does not have.

</details>
<!-- /diagram -->

Four containers, on two private networks. Only WordPress can be reached from outside.
Only Squid can reach out, and only to addresses on a list.

## What it does not do

- It does not make a bad plugin good. It limits the damage.
- It does not run on anything but Proxmox VE.
- It does not put two sites in one VM. One Proxmox server runs as many WASP VMs as it
  has memory for, at 2 to 4 GB each: 50 ordinary sites need about 100 GB. That is what
  keeps one client's problem from being everybody's.
- It does not protect against someone who controls the Proxmox server, or who is root
  on the VM.
- It has no page cache. Put one in front if you need it.

If you want many small sites on a server with little memory, use a hosting panel instead. WASP is
for sites where a break-in would be expensive.

## Words used in this manual

| Word | Means |
|---|---|
| Host | Your Proxmox server |
| VM | The virtual machine WASP builds |
| Reverse proxy | The machine that has your public address and the HTTPS certificates, such as Nginx Proxy Manager |
| Slug | The private word in your login address, such as `/harbour-desk` |
| Egress | Traffic leaving the VM |
| Digest | The fingerprint of an exact container image. WASP runs images by digest, never by a name that can be moved |
| Release | A signed version of WASP |
