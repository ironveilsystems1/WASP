# 6. People and signing in

## Someone cannot get in

Ask one question first: **how do you know it is them?** An attacker's favourite way in
is a helpful administrator. Ring them on a number you already had.

```sh
doas wasp-users.sh
```

shows everyone who can sign in, and marks who is locked out. Then:

| The problem | The command |
|---|---|
| Too many wrong passwords | `doas wasp-users.sh unlock <who>` |
| Forgotten password | `doas wasp-users.sh password <who> --link` gives you a one-time link to pass on |
| Lost phone | `doas wasp-users.sh mfa-reset <who>`, then they set it up again |
| Ran out of days to set up two-factor | `doas wasp-users.sh mfa-grace <who> 7` |
| Their address is banned | `doas podman exec crowdsec cscli decisions delete --ip <address>` |

`<who>` is a login, an email address or a number from the list. If bans happen on your
proxy, lift the ban there.

## How lockouts work

Five wrong passwords and that name, from that address, waits twenty minutes. Keep going
and it becomes a day, and CrowdSec bans the address. The person is told, and you get an
email. If **every** visitor is locked out at once, the VM is seeing the proxy's address
instead of theirs: `doas wp-hardening.sh proxy-check`.

## Add someone

```sh
doas wasp-users.sh add <login> <email> --role editor
```

Give the least that works. Writers are *authors*, people who manage content are
*editors*. An administrator can change everything, and you are emailed whenever one is
added.

## Let a contractor in for a few days

If wp-admin is limited to certain addresses, this opens it for theirs, and closes it
again by itself:

```sh
doas wasp-temp-access.sh grant <name> <days> <their-address>
doas wasp-temp-access.sh list
```

**The reverse proxy usually has a list of its own**, and the VM cannot change it. The
command prints the lines to add there (chapter 9, *The advanced settings*). Take them out
afterwards: that part does not end by itself.

`<their-address>` is the one the *site* sees, which is not always the one they tell you.
Someone in the same building, or on a VPN, arrives from a private one. Have them try, then
look: `doas tail /home/wpuser/wp/logs/access.log`, or the proxy's log for `forbidden`.

Make them their own account and remove it afterwards.

## If you are locked out yourself

The console always works. On the Proxmox host: `qm terminal <VMID>`, sign in as root,
and use the commands above. SSH and the website can both be down and this still works.

More: [Signing in](../reference/login.md).
