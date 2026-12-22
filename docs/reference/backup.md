# Backups: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Off-VM Backup

Optional at install. Nightly backups are written to the VM's own disk, which covers a bad update or a dropped table — and nothing else.

| Method | Use when |
|---|---|
| `scp` | Simplest. An SSH key and a remote path. |
| `rsync` | Same transport, resumes interrupted transfers. Better over a slow link. |
| `rclone` | S3, B2, Wasabi and ~40 other providers, plus SFTP. Object storage. |

```sh
wasp-offsite-backup.sh test      # prove the destination works, end to end
wasp-offsite-backup.sh verify    # is the newest local backup actually there?
wasp-offsite-backup.sh list
wasp-offsite-backup.sh status
```

Sent automatically after each verified nightly backup, and `wasp-selftest.sh` checks the newest backup exists remotely at the right size.

### Backed up by the hypervisor instead

A VM that Proxmox copies off-host — a Proxmox Backup Server, a vzdump job to other storage — has its offsite copies, and sends nothing itself. Until 10.28 every backup on such a VM reported "Off-VM backup copy FAILED" and mailed it with no cooldown. Record where the copies are made:

```sh
doas wasp-offsite-backup.sh hypervisor "Proxmox Backup Server on the backup host, nightly, 30 days"
doas wasp-offsite-backup.sh hypervisor          # show it
doas wasp-offsite-backup.sh hypervisor off      # undo
```

Backups then log that there is nothing to send, without a failure or a mail. `status`, the weekly report, `wasp-triage.sh` and `wasp-selftest.sh` say where the copies are made, and the WASP Hive receives `offsite_hypervisor`. It is your statement: nothing on the VM can see those copies, so the Hive's compliance view still counts the offsite checks as unmet, and proving the copies restore is a test at the hypervisor. A VM that also sends its own copies keeps doing so, and a failure there is still reported. Menu: Backup, 10.

### Backed up by Proxmox, and checked

**At install (10.45).** The installer lists this host's backup jobs (Datacenter > Backup) and asks which one should copy the new VM. It adds the VM to that job once the VM exists — appended to the job's VM list, then read back — and the VM records the job at the end of its install, so its checks show each backup from the first night. A job that backs up every VM already covers it; one that selects by pool, or excludes the VM, is left alone and you are told what to change. Saying no is allowed and shown in the summary: the VM then has only its own nightly dump, on its own disk. Presettable for a scripted rollout: `WASP_PVE_BACKUP_JOB=<job id>|none` and `WASP_PVE_BACKUP_OFFSITE=yes|no`. A job that names weekdays (`sat 02:00`, `mon..fri`) is allowed eight days between backups before the VM calls it late, a daily one 36 hours. On the first 10.44 install the VM ran with no backup but its own dump until someone remembered the job.

For a VM built before 10.45, or one moved into a job later, use `proxmox` instead of `hypervisor`. Every check then tests each backup instead of trusting a note (since 10.33):

```sh
doas wasp-offsite-backup.sh proxmox                      # asks: where, off-site or not, daily or weekly
doas wasp-offsite-backup.sh proxmox "PBS pbs01, datastore wasp" --offsite yes --daily
doas wasp-offsite-backup.sh verify                       # when Proxmox last backed this VM up
doas wasp-offsite-backup.sh proxmox drill "restored to VM 9001, validate passed"
```

**How the VM sees a backup.** A Proxmox backup of a VM with the QEMU guest agent freezes the guest's filesystems for a moment, so the copy is consistent. The agent runs a hook just before the freeze and just after the thaw. `proxmox` points it at `wasp-fsfreeze-hook.sh`, which writes the time down. That time is what the checks test:

- `verify` and `status` pass when the last backup is within the job's interval, and fail when it is late or has never been seen.
- `validate-wordpress.sh` (both `--check` and the full run), the self-test, `wasp-triage.sh`, the weekly report and the WASP Hive all report the last backup, and flag one that is late.
- The database dumps in `/root/wp-db-backups` are on the disk Proxmox copies, so every backup carries them. `wp-db-backup.sh` keeps making and verifying them each night, because they are what you restore a database from without restoring the whole VM.

**Off-site, as you recorded it.** The VM cannot see where PBS keeps the copy. It reports what you said: kept away from the Proxmox host (another site, a PBS sync job or a remote), or not. A copy on the same host is reported as a backup that survives losing the VM, but not losing the host. The Hive's off-VM backup checks pass only for a copy recorded as off the host.

**Restore drills happen at Proxmox.** `remote-restore-drill` lists the steps: restore to a spare VM ID on a network that goes nowhere, run `validate-wordpress.sh` on its console, then destroy it. Afterwards, `proxmox drill "<what you did>"` records the test, and it counts for 90 days.

**On Proxmox:**

- The QEMU guest agent must be on, with "Freeze/thaw guest filesystems on backup" ticked. WASP creates its VMs with the agent on.
- A backup job must include the VM.
- `doctor` checks the agent, its hook and the backups seen. It cannot check the Proxmox settings themselves.

A guest-agent snapshot also freezes the filesystem, so the check reads "backup or snapshot".

If the agent already runs a freeze hook of your own, such as a database flush, `proxmox` keeps it and tells you how to call WASP's from it.

Menu: Backup, 11 and 12.

### Creating the encryption key

**Do this on your own machine, not the VM.** The VM must only ever hold the
public half — that's what makes a root compromise there unable to read your
backups. `wasp-offsite-backup.sh init` refuses a private key if you paste one
by mistake.

<details>
<summary><b>Linux</b></summary>

| Distribution | Install |
|---|---|
| Debian 12+ / Ubuntu 22.04+ | `sudo apt install age` (often older than 1.3: see below) |
| Fedora / RHEL / Rocky | `sudo dnf install age` |
| Arch / Manjaro | `sudo pacman -S age` |
| openSUSE | `sudo zypper install age` |
| Alpine | `sudo apk add age` |
| Bazzite / Silverblue (immutable) | `brew install age` — avoids `rpm-ostree` and a reboot |

If your distribution's `age` is missing or old, the release binary always works:

```sh
curl -LO https://github.com/FiloSottile/age/releases/download/v1.4.0/age-v1.4.0-linux-amd64.tar.gz
tar xzf age-v1.4.0-linux-amd64.tar.gz
sudo install -m755 age/age age/age-keygen /usr/local/bin/
```

Check the [releases page](https://github.com/FiloSottile/age/releases) for the current version — the filename above will go stale.

</details>

<details>
<summary><b>macOS</b></summary>

```sh
brew install age
```

Or MacPorts: `sudo port install age`

No Homebrew? Use the darwin build from the [releases page](https://github.com/FiloSottile/age/releases) — `arm64` for Apple Silicon, `amd64` for Intel.

</details>

<details>
<summary><b>Windows 11</b></summary>

```powershell
winget install FiloSottile.age
```

Or with Scoop: `scoop install age`

If neither is available, download `age-vX.Y.Z-windows-amd64.zip` from the [releases page](https://github.com/FiloSottile/age/releases), extract it, and run the commands from that folder — or add it to `PATH`.

**Close and reopen PowerShell** after installing, or `age-keygen` won't be found.

</details>

<details>
<summary><b>Windows Server</b></summary>

`winget` isn't present on most Server installations, so use the release binary:

```powershell
$v = "v1.4.0"   # check the releases page for the current version
Invoke-WebRequest -Uri "https://github.com/FiloSottile/age/releases/download/$v/age-$v-windows-amd64.zip" -OutFile age.zip
Expand-Archive age.zip -DestinationPath C:\age
cd C:\age\age
.\age-keygen.exe -o wasp-backup-key.txt
```

If `Invoke-WebRequest` fails on an older Server with a TLS error:

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
```

</details>

#### Generate it

Same command everywhere (`.\age-keygen.exe` on Windows):

```sh
age-keygen -o wasp-backup-key.txt
```

**Two kinds of key.** Since age 1.4 (December 2026) this makes a *post-quantum* key: the
public half starts `age1pq1` and is about 2,000 characters long, all of which you paste.
Both ends need age 1.3 or newer. Alpine 3.25 has 1.4. The VM tries the key when it is
given and says so if its own age is too old. An older age, or `age-keygen -pq=false`, makes
the short kind, 62 characters:

```
Public key: age1ql3z7hjy54pw3hyww5ayyfg7zqgvc7w3j2elw8zmrj2kg5sfn9aqmcac8p
```

A short key still works. age 1.4 warns each time that a future quantum computer could open
what it locks, which matters for backups somebody may have copied and can keep.

**That `age1...` string is what you paste** when `init` asks. It's also in the
file, on the `# public key:` line, if the terminal has scrolled:

```sh
grep 'public key' wasp-backup-key.txt          # Linux/macOS
Select-String 'public key' wasp-backup-key.txt # PowerShell
```

#### Then look after the file

`wasp-backup-key.txt` contains the `AGE-SECRET-KEY-...` line. **That never goes
on the VM or in the backup bucket** — an attacker may already hold both, and
putting it in either defeats the point entirely.

A password manager is fine. So is an encrypted USB stick kept somewhere else.
What matters is that it's a third location.

Lose it and every encrypted backup is unreadable, permanently. There is no
recovery path; that's what encryption means.

#### Prove it works before you rely on it

```sh
# on the VM, after your first backup
wasp-offsite-backup.sh restore --list
wasp-offsite-backup.sh restore --file <name>.age --to-file /tmp/check.sql.gz
```

Paste the private key when prompted (input is hidden). It decrypts, verifies
gzip integrity, and writes the file — touching nothing else.

Do this **once, now**. An encrypted backup whose key is lost or mistyped isn't
a backup, and an incident is the worst possible time to find that out.

### Setup

```sh
wasp-offsite-backup.sh init
```

Generates the SSH key **on the VM** (never transmitted, only the public half travels), prints the exact `authorized_keys` line to install on the backup host — **with the `command="rrsync -no-del ..."` prefix**, because that's what makes the key append-only — asks for the age **public** key you made on your own machine and tries it, pins the destination's host key, and writes the config.

### Restore

```sh
wasp-offsite-backup.sh restore --list
wasp-offsite-backup.sh restore --file <name> --to-file /tmp/check.sql.gz
wasp-offsite-backup.sh restore --file <name> --to-database
```

Fetches from the destination if it isn't local, prompts for the private key (hidden input) or takes `--key-file`, decrypts in a temp directory, and verifies gzip integrity before doing anything with it.

`--to-database` **replaces the live database**. It takes a backup of the current state first — unprompted, and refuses to proceed if that fails — then requires typing `REPLACE`. Restoring the wrong archive is only recoverable if what you overwrote still exists.

**Do a `--to-file` restore now, before you need one.** An encrypted backup whose key is lost or wrong is not a backup, and finding that out during an incident is the worst possible time.

### Encryption

Optional, using [age](https://age-encryption.org) in **public-key mode** — and that mode is the point, not a detail.

The VM holds only the **public** key. It can encrypt backups and **cannot read them** — not the ones it sends, not the ones already stored. An attacker with root here can create backups but not decrypt any of them.

Combined with an append-only destination: they can neither read what's there nor delete it.

```sh
# On your workstation, NOT the VM:
age-keygen -o wasp-backup-key.txt
# Paste the "Public key: age1..." line at the installer prompt.
```

The installer rejects a private key if you paste one by mistake — putting `AGE-SECRET-KEY` on the VM would defeat the entire property.

> **The cost is real.** Lose the private key and every encrypted backup is gone permanently. An encrypted backup nobody can decrypt is not a backup. Keep the key somewhere that is neither this VM nor the storage bucket — an attacker may already hold both. **Test a decrypt now**, not during an incident: `wasp-offsite-backup.sh restore-help`.

**The local backup stays unencrypted deliberately.** It never leaves the host, it's already behind the VM boundary, and keeping it readable is what allows `wasp-selftest.sh` to prove a restore actually works. Encrypting the copy that leaves your control while keeping the one that doesn't is what preserves both properties.

If `age` can't be installed, the backup script **refuses to upload** rather than falling back to plaintext. A silent downgrade from "encrypted offsite backup" to "the whole database in someone else's bucket" isn't an acceptable failure mode.

### The part that matters more than the transport

This VM must hold a credential that can reach the destination — so **an attacker with root here can reach it too**. Copying backups off the VM protects against disk failure and losing the VM. On its own it does *not* protect against ransomware, because encrypting the site and then wiping the backups is the standard pattern.

What closes that gap is making the destination **append-only** — the key can add backups but not delete or overwrite them:

```sh
# SSH: in the remote authorized_keys
command="rrsync -no-del /srv/backups/wasp",restrict ssh-ed25519 AAAA...

# S3: IAM policy grants s3:PutObject + s3:ListBucket, denies s3:DeleteObject
#     Bucket has Versioning + Object Lock enabled
```

The installer asks whether you've done this, and `status` reports which kind of protection you actually have. Answering honestly matters more than answering yes — `prune` will *fail* against a properly append-only destination, and that failure is correct rather than something to fix by granting delete rights.

**Credentials** live in `/etc/wp-install/`, root-owned `0400`. WordPress runs as uid 33 and cannot read them, so a web-application compromise alone doesn't reach the backup destination. Only a root compromise does.

**Host keys are pinned at install** from the Proxmox host, so the VM uses `StrictHostKeyChecking=yes`. For a backup target, `accept-new` would let a MITM silently receive every database dump.

---

## Changing the backup destination or credentials

Both have commands. Neither needs an editor:

```sh
doas wasp-offsite-backup.sh set-destination     # remote:bucket/prefix
doas wasp-offsite-backup.sh set-credentials     # access key + secret
```

Each keeps the previous config as `.prev`, and **tests the new value against
the destination before reporting success** — so a wrong bucket or a token
scoped to the previous one is caught immediately rather than at the next
scheduled backup.

### Worked example — changing the bucket on Cloudflare R2

Say the current destination is `wasp-s3:test/wasp/ctrl` and the bucket is
moving to `testpress`. `set-destination` shows you the parts before it asks:

```
Current destination:  wasp-s3:test/wasp/ctrl

  which is made up of:
    remote    wasp-s3       the rclone remote — normally leave this alone
    bucket    test          your bucket at the storage provider
    prefix    wasp/ctrl     a folder path inside the bucket; nothing depends on it

  To change only the bucket to (say) 'testpress', enter:
      wasp-s3:testpress/wasp/ctrl
```

So the answer is `wasp-s3:testpress/wasp/ctrl`. The remote name stays; only the
bucket changes. The prefix is an arbitrary folder path — keep it or change it,
nothing reads meaning into it.

**Two things fail identically to a typo, and both are worth checking first:**

- **The bucket must already exist.** Object storage will not create it on first
  write.
- **The API token must be scoped to the NEW bucket.** A token scoped to the old
  one returns **403, not 404** — the provider will not confirm a bucket exists
  to a caller that cannot see it, so it is indistinguishable from wrong
  credentials. This has cost real time; check the token's bucket scope before
  concluding the keys are wrong.

Then confirm:

```sh
doas wasp-offsite-backup.sh doctor    # tests listing and reading separately
doas wp-db-backup.sh                  # forces a real push
```

`doctor` reports listing and reading as separate results deliberately. If it can
list buckets but not read inside the new one, that is token scope — not the
path and not the keys.

### Changing the encryption key

```sh
doas wasp-offsite-backup.sh set-key <age1... public key>
```

It tries the key first, keeps the old settings beside the new (`offsite.conf.prev`), and
applies from the next backup. **Everything already stored still needs the old private
key**, for as long as you keep it. `wp-rotate-secrets.sh` leaves this key alone for that
reason. (Until 10.59 these pages said that `init` could change it. It could not.) See
[KEY-CUSTODY.md](../KEY-CUSTODY.md).

## Self-Test: proving the guarantees hold

Two things this system claims are usually only *assumed*. `wasp-selftest.sh` proves them against real data.

```sh
wasp-selftest.sh restore-test          # restore the newest backup, verify the data
wasp-selftest.sh candidate-isolation   # prove the read-only account refuses writes
wasp-selftest.sh all
```

**Backup restore proof.** `wp-db-backup.sh` checks the dump completed, its marker is present, and the gzip is intact — all *structural*. It proves a well-formed file exists, not that it restores. This starts a **throwaway MariaDB** on an isolated network with no host port, restores the newest archive into it, and verifies the schema, `siteurl`, users and row counts are actually there — then destroys it. It also compares row counts against production, so a silently shrinking backup is visible.

**Candidate DB isolation.** `update.sh` runs the update candidate under a temporary **SELECT-only** database account, bound to the candidate's own address, proven from inside the candidate (a read succeeds, a write is refused) before it is checked, and dropped on every exit path. Any write the candidate attempts fails at the database rather than landing in production. It fails closed (10.40): if the account cannot be made, bound or proven, the update stops. Since 10.41 the account is also shown to be refused from production's container, the docroot is checked for production's login before the candidate starts, a drop is confirmed (exit 5 and an event if it cannot be), and accounts left by a run that was killed outright are swept by the next run and daily. `test/test-update-wp-e2e.sh` runs the real `update.sh wp`, end to end, against a real MariaDB, through every one of those cases, Ctrl-C and `kill -9` included.

That's only worth something if the grant really refuses writes — so this creates the same kind of account against a scratch database and tries `INSERT`, `UPDATE`, `DELETE`, `CREATE` and `DROP`, requiring each to be denied, and confirms the account cannot reach the production database at all. A test that assumes its own mechanism works isn't a test.

**What read-only isolation does *not* do:** it cannot test the migration. A read-only candidate can't run schema upgrades, so it proves *"the new image boots and can read this database"*, not *"upgrading this database will succeed"*. Proving the latter needs the dump-restore path — which is what `restore-test` exercises, on its own schedule, rather than adding minutes to every update. `update.sh wp <tag> --candidate-production-login` gives the candidate production's own login instead, for one run, for a plugin that genuinely needs write access to boot: confirmed at a terminal, announced, and sent as an event. It is a command-line option of that run only, so no profile or config file can make it stick (10.40's `CANDIDATE_DB_READONLY` is no longer read).

Runs weekly (Sunday 05:30 UTC) and emails **only on failure** — a guarantee that stops holding is worth interrupting someone for.

---
