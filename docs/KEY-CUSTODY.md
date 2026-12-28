# KEY CUSTODY

What secrets exist, where they live, what breaks if they are lost, and who else
can reach them.

This is the bus-factor document. Every other risk on this platform is
recoverable: a broken VM can be rebuilt, a compromised site can be restored, a
misconfigured firewall can be re-run. **A lost age key cannot be recovered, and
every encrypted backup becomes permanently unreadable.** That is the only
failure here with no remedy, and it is a filing problem rather than a technical
one.

Fill this in per client and store it somewhere that survives you being
unavailable. A copy on the workstation that generated the keys is not custody.

---

## The one that matters most

### age backup key

| | |
|---|---|
| What | The private half of the keypair that decrypts off-site backups |
| Where generated | **On your own computer**, with `age-keygen`. Never on the VM |
| Public half | In `/etc/wp-install/offsite.conf` as `OFFSITE_AGE_RECIPIENT` — safe to share |
| Private half | In the file `age-keygen` wrote, `AGE-SECRET-KEY-...`. **Never stored on the VM, deliberately** |
| If lost | Every existing encrypted backup is permanently undecryptable. Not difficult — impossible |
| Changing it | `wasp-offsite-backup.sh set-key`. Backups already stored still need the old one, so keep both. `wp-rotate-secrets.sh` refuses to touch it for exactly this reason |

**The private key is not on the VM on purpose.** If it were, an attacker who
reached the VM could decrypt the backups they just encrypted, which defeats the
point. That design decision is what makes this a custody problem rather than a
technical one.

Custody record:

- Held in: ________________________________ (password manager / vault, name it)
- Second copy in: _________________________ (must not be the same system)
- Who else can reach it: __________________
- Verified readable on: ____________________ (date — re-check quarterly)

**Verify it, do not assume it.** `wasp-offsite-backup.sh remote-restore-drill`
requires the key and proves it works. A key you have never tested is a key you
do not have.

**That drill brings the key to the VM for a minute.** It goes to `age` through a pipe
and is not written to a file, but whoever has root there could read it. The better drill
is on a computer of your own: fetch the newest `.age` file from the storage, then

```
age -d -i <your key file> <the file>.age | gunzip | tail -1     # "-- Dump completed"
```

If you ever used the key on a VM that was later found to be broken into, make a new one
(`wasp-offsite-backup.sh set-key`) and treat the old backups as read by somebody else.

---

## Release signing

### minisign secret key

| | |
|---|---|
| What | Signs `MANIFEST.sha256` for release verification |
| Where | Your build machine, never on a provisioned VM |
| Public half | Embedded in `install.sh` as `WASP_PUBKEY` and published at the DNS record |
| If lost | You cannot sign new releases. Existing ones still verify. Generate a new keypair, publish the new public key, re-sign |
| Severity | Recoverable but disruptive — every client must trust a new key |

- Held in: ________________________________
- Second copy in: _________________________
- Published public key at: minisign._wasp.ironveil.systems (TXT)

---

## Credentials that are annoying, not fatal

All of these can be regenerated from the provider. None loses data.

| Secret | Where it lives on the VM | If lost |
|---|---|---|
| MariaDB root password | `/etc/wordpress/env` (0600) | Rotate with `wp-rotate-secrets.sh db` |
| WordPress DB password | `/etc/wordpress/env` and `wp.env` (0600) | Rotate with `wp-rotate-secrets.sh db` |
| WordPress salts | `wp-config.php` | Rotate with `wp-rotate-secrets.sh salts` — logs everyone out |
| SMTP relay password | `/home/wpuser/wp/secrets/smtp.ini` (0440) | Reissue at the relay, then `wp-rotate-secrets.sh smtp` |
| Security-alert settings (not a secret: recipients and on/off per event) | `/home/wpuser/wp/secrets/alerts.ini` (0440, read-only inside WordPress) | Change with `wasp-alerts.sh`; kept outside wp-admin so an admin session cannot silence alerts |
| Admin account password | Not stored — set at install | WordPress password reset, or console |
| Root console password | Not stored — set at install | Proxmox console + single-user boot |
| CrowdSec enrolment key | `/etc/crowdsec/` | Re-enrol from the CrowdSec console |
| CrowdSec CTI key | `/etc/wp-install/vars.sh` | New key from the console |
| Wordfence token, and the optional second | `/etc/wp-install/vuln-sources.conf` (0600) | New token from Wordfence, then `wp-plugins.sh set-key wordfence` or `wordfence2` |
| MaxMind licence key | netrc file, root-only | New key from MaxMind |
| Object-storage keys | `/etc/wp-install/rclone.conf` (0600) | New token from the provider. **Does not affect decryptability — that is the age key** |

Note the distinction in the last row. Losing the storage credentials means you
cannot *reach* the backups. Losing the age key means you cannot *read* them.
The first is a support ticket; the second is unrecoverable.

---

## Access paths to the VM itself

| Path | Credential | If lost |
|---|---|---|
| Admin SSH | Your private SSH key | Console in as root, add a new public key |
| Root console (`qm terminal`) | Root password | Proxmox host access, single-user boot |
| wp-admin | WordPress password + second factor | Console reset — see SUPPORT-RUNBOOK.md |
| Proxmox host | Hypervisor credentials | **No path back through WASP.** Out of scope and above it |

The last row is worth stating plainly: everything here assumes you still have
the hypervisor. If Proxmox access is lost, none of this helps.

---

## Review

- [ ] Every blank above filled in
- [ ] age key verified by an actual restore drill, within the last quarter
- [ ] A second person can reach the age key and the minisign key
- [ ] Storage credentials confirmed working (`wasp-offsite-backup.sh doctor`)
- [ ] This document stored somewhere that is not the workstation that made the keys

Reviewed by: ______________________  Date: ______________

---

*The uncomfortable question worth asking out loud: if you were unavailable for a
month, could a colleague restore a client's site from an off-site backup? If the
answer depends on something only you know, this document is not finished.*
