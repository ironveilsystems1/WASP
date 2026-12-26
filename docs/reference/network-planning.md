# Planning the network: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Planning the network before you build

Before provisioning anything onto a host you did not set up yesterday, read it:

```sh
payload/host/wasp-topology.sh              # the map, and what is wrong with it
payload/host/wasp-topology.sh --plan       # plus a proposed stack that collides with nothing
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
[docs/STACK-DESIGN.md](../STACK-DESIGN.md) rather than inventing its own, so
the plan and a generated firewall config cannot disagree about what a tag
means: one VLAN per trust boundary, the third octet *is* the tag, a distinct
second octet per site, `.1` gateway and `.10`–`.49` for static servers.

`--plan --vars` emits the assignments alone, so the values reach an install
rather than being retyped:

```sh
eval "$(payload/host/wasp-topology.sh --plan --vars)"
```

**It reads Proxmox configuration — it does not scan the network.** An appliance
on a VLAN with no Proxmox guest on it is invisible to it, so it prints the two
commands that check a proposed address really is free before you use it.

`--collect DIR` writes a bundle and `--from DIR` reads one back, so a topology
can be reviewed without granting hypervisor access. The bundle contains guest
configuration, which can include cloud-init credentials — the tool says so when
it writes one.

## Choosing a DNS resolver

At install, a static-IP setup asks which resolver the VM should use. The default is **Quad9** (`9.9.9.9` / `149.112.112.112`), and the reason is not only privacy:

- It **blocks known-malicious domains** using threat intelligence. On a WordPress host that is a real control — a compromised plugin phoning home to a known C2 domain fails at *resolution*, before Squid and before nftables ever see the traffic.
- No client-IP logging, GDPR-compliant, DNSSEC-validating, and a Swiss-based non-profit, so it sits outside the Five/Nine/Fourteen Eyes arrangements.
- 200+ locations across 90 countries, so it performs acceptably wherever the Proxmox host is.

The prompt offers alternatives grouped by region (global, Europe, regional) with the trade-off for each, plus an option to enter your own.

**`1.1.1.1` and `8.8.8.8` are deliberately not offered.** Both are fast and reliable, and both are US Five-Eyes operators whose business is not DNS. Every domain this VM ever resolves is exactly the metadata worth not handing over by default. If you need them, the custom option accepts them and the installer notes the choice rather than arguing with you.

**Some good resolvers cannot be offered here at all.** `/etc/resolv.conf` needs plain DNS on port 53, and Mullvad, Applied Privacy and Wikimedia DNS are DoH/DoT-only — Mullvad's own documentation is explicit that its addresses do not answer on UDP/TCP 53. Listing one of them would produce a VM with no working DNS. That exclusion is recorded in the code so nobody helpfully adds them back.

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

## Outbound Firewall (optional, host-service layer)

WASP has **two independent egress layers**, and it's worth being clear about which does what, because they operate at different levels:

| Layer | Scope | Controls | Covered in |
|---|---|---|---|
| **Squid egress proxy** | WordPress container's web traffic | *Destinations* — which hosts WordPress may reach, by name | [Egress control (Squid)](egress.md#egress-control-squid) |
| **Outbound firewall** (this section) | The whole VM's non-HTTP services | *Ports* — which ports any VM service may use | here |
| Management-plane block | Proxmox admin ports | Always blocked, separately | always on |

Squid is on every VM (10.58) and is the authoritative boundary for WordPress web egress — by destination, not just port — and the firewall rules restrict WordPress to reaching Squid and the internal resolver only. This section's port-level control is the coarser, VM-wide layer for everything that *isn't* WordPress web traffic: the host's own `apk` updates, NTP, DHCP, outbound mail. The two are complementary, not alternatives — think of Squid as the fine-grained control for the container that matters most, and this as the blunt backstop for the rest of the VM.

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
