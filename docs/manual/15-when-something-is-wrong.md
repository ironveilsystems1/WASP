# 15. When something is wrong

**First, always:**

```sh
doas validate-wordpress.sh
```

It tests every part of the VM and prints the fix under each one that fails. No SSH? On
the Proxmox host: `qm terminal <VMID>`.

## The site is down

| What you see | Look at |
|---|---|
| Nothing at all, or "took too long" | Is the VM running? Is the proxy? Can the proxy reach the VM: `curl -I http://<VM-address>` from it |
| 502 or 504 | The proxy is up and WordPress is not: `doas podman ps`, `doas podman logs --tail 50 wordpress` |
| 503 on everything, or down right after you changed the proxy | The proxy refused its own settings. Chapter 9, *When it goes wrong* |
| "Error establishing a database connection" | Within a minute of a restart: wait. After that: `doas podman logs --tail 50 mariadb`, and `df -h`, since a full disk stops the database |
| "There has been a critical error" | A plugin. The last one updated: `doas wasp-wp plugin deactivate <slug>` |
| 403 for one person | Banned, or their country is: chapter 6 |
| 403 on wp-admin only | Their address is not on the list: chapter 6 |
| It redirects for ever | *Force SSL* is off at the proxy. Chapter 9 |

To start a container again: `doas rc-service wp-container restart` (or
`mariadb-container`, `crowdsec-container`, `squid-container`).

## You think it has been broken into

Signs: a CRITICAL finding, an administrator nobody made, visitors sent elsewhere,
casino pages in Google.

**Do not delete anything yet, and do not restore over it.** What is there now is the
only record of how they got in, and if you do not find that, they will be back.

1. **Snapshot the VM** in Proxmox. That is your evidence.
2. **Put up a notice:** `doas wasp-site.sh maintenance on`
3. **Find out what and when:**
   ```sh
   doas wp-malware-scan.sh full
   doas wp-forensics.sh timeline
   doas wp-forensics.sh entry-class
   ```
4. **Clean.** The first command shows what it would do, the second does it, keeping
   everything it removes:
   ```sh
   doas wp-malware-scan.sh remediate
   doas wp-malware-scan.sh remediate --apply
   doas wp-links.sh clean
   ```
5. **Lock the door they used.** Update or remove that plugin. Then
   `doas wp-rotate-secrets.sh all`, new passwords for every administrator, and
   `doas wp-forensics.sh app-passwords`.
6. **Scan again tomorrow, and in a week.** Something you missed will put it back.

If customers' details were in the database, the law may give you 72 hours or less to
tell someone. Ask a lawyer on the first day, not the third.

The full procedure, with who does what: [Incident playbook](../../INCIDENT-PLAYBOOK.md).

## Asking for help

```sh
doas wasp-capture.sh report
```

makes one file with everything needed and the secrets taken out. Read it before you
send it.

For the person answering the phone, by level of skill: [Support
runbook](../../SUPPORT-RUNBOOK.md). Questions and known limits: [here](../reference/limits-and-questions.md).
