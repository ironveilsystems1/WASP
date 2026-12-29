# The Proxmox host's own firewall

A WASP VM protects itself, and a router in front protects the network. Neither protects
the machine underneath. **Proxmox comes with its firewall switched off**: whoever can
reach the host can try its web page and SSH, and whoever gets in has every VM, every
disk and every backup.

| Layer | Protects | Where |
|---|---|---|
| Internet router, or OPNsense | The VMs' networks from the internet and from each other | The router |
| **Proxmox firewall** | **The host itself, and what may pass through it** | **This page** |
| The VM's nftables | The VM from its neighbours | WASP does it |
| Squid and the container rules | What a hacked site may reach | WASP does it |

Written for Proxmox VE 9 and its nftables firewall, and used on a production host with
OPNsense as a VM and NetBird as the way in.

## Is it on?

On the host:

```sh
pve-firewall status                 # "disabled" is how it arrives
ss -tulnp                           # what listens
ip -6 addr show scope global        # a public IPv6 address skips a router that only does IPv4
sysctl net.ipv4.ip_forward          # 1: the host passes traffic on. A VPN client on it sets this
```

## Decide who may do what

| | Usually |
|---|---|
| Web page, 8006 | Your admin computers over a VPN. The local network too, so that somebody on site can get in when the VPN is down |
| SSH, 22 | Admin computers over the VPN only |
| The VPN's own port | From anywhere, for direct connections. NetBird and WireGuard: UDP 51820 |
| Through the host | From the VPN to the VMs' networks. Nothing else |
| Out of the host | Everything: updates, backups to Proxmox Backup Server, mail |

Proxmox Backup Server needs no rule here: the host calls it, not the other way round.

## The rules

Copy [`cluster.fw`](../examples/proxmox-firewall/cluster.fw) and
[`host.fw`](../examples/proxmox-firewall/host.fw) into a folder on the host and put in
your own addresses and network cards (`wt0` is NetBird's, `vmbr0` the bridge to the
local network). Four things in them are easy to get wrong:

- **`local_network`.** Proxmox always lets one network use SSH, the web page and the
  consoles, and by default takes the host's whole local network: televisions, guests'
  phones and all. No rule of yours can close that. The alias does.
- **`nftables: 1`.** The older firewall ignores `FORWARD` rules, and sends all traffic
  between VMs through the host's own rules as well.
- **`FORWARD` takes no `-i`.** Proxmox skips such a rule, with one line in a log. With
  `policy_forward: DROP`, your VPN then no longer reaches any VM.
- **Private networks instead of one address range** for the local web page, so that the
  server is not locked when it moves to another network.

## Try it, with a way back

[`tools/pve-firewall-try.sh`](../tools/pve-firewall-try.sh) runs on the host.

```sh
sh pve-firewall-try.sh check myrules     # changes nothing
sh pve-firewall-try.sh on myrules        # on, and off again after 10 minutes
sh pve-firewall-try.sh keep              # it stays
```

`check` has Proxmox compile the files in a private copy and shows the rules it made of
them. A rule it would skip is an error. After `on`, **open new windows**, because
connections that already exist go on working and prove nothing:

- [ ] The web page, over the VPN
- [ ] SSH, over the VPN
- [ ] A site, and the router's own page
- [ ] The web page from a computer on the local network, and SSH from there: refused

If you are locked out, wait. If you kept rules that lock you out, use the server's remote
console (iDRAC, iLO, IPMI) or its keyboard:

```sh
sed -i 's/^enable: 1/enable: 0/' /etc/pve/firewall/cluster.fw
```

What was refused is in `/var/log/pve-firewall.log`. Look after a day: a printer that
announces itself is noise, a monitoring server you forgot is not.

## The VMs' own Firewall box

Each network card of a VM has a *Firewall* box, and each VM can have a file with rules,
`/etc/pve/firewall/<number>.fw`. Leave the box off for a WASP VM: it has its own rules, and
the router stands between the networks. It is of use for the others: two VMs that share a
network, where the router never sees what they say to each other, and machines without rules
of their own. [`guest-web.fw`](../examples/proxmox-firewall/guest-web.fw) is an example.

What a VM starts itself stays allowed, so a remote-support agent that calls out goes on
working. Write the file first and tick the box last, one VM at a time.

### If the VPN ends on the Proxmox host

Then test **from the VPN** after the first box is ticked, not from the host. With NetBird on
the host and OPNsense as a VM, every VM became unreachable over the VPN, while the same
address answered from the host itself. The path crosses the VMs' bridge twice: the host puts
its own address on the packet and sends it to the router, and the router sends it back over
the same bridge to the VM. Once a box is ticked, Proxmox tracks connections on the bridge too,
in the same table as the host. The second crossing looks like a clash with the first and is
dropped, without a line in the log.

The cure is to track what passes between VMs separately:
[`guest-zone.nft`](../examples/proxmox-firewall/guest-zone.nft) and
[`guest-zone.service`](../examples/proxmox-firewall/guest-zone.service). It allows and blocks
nothing by itself. Seen and cured on Proxmox VE 9.3 with the nftables firewall, December 2026.

## A firewall is not a login

- [ ] Two-factor for **every** Proxmox user that may log in (*Datacenter, Permissions,
      Two Factor*), not only for root
- [ ] SSH with a key, then `PasswordAuthentication no`
- [ ] `rpcbind` off when you use no NFS: `systemctl disable --now rpcbind.socket rpcbind`
- [ ] No passwords in a VM's notes: every Proxmox user who sees the VM reads them

## When the server moves

A VPN such as NetBird calls out, so it works behind any router and keeps its addresses.
It needs one thing: that the host gets onto the internet at all. **A host with a fixed
address of the old network does not.** Before it is unplugged:

- [ ] Give the host's bridge, and OPNsense's WAN, an address the new network has, or DHCP
- [ ] Write down who is on site, and test their login to the web page
- [ ] Know the new public address. A line without one of its own (CGNAT) cannot receive
      visitors
- [ ] Ports 80 and 443 forwarded on the new router
- [ ] Lower the TTL of the sites' DNS records a day before. Change them on the day
- [ ] Then: backup server, mail records, allow-lists that hold the old address
