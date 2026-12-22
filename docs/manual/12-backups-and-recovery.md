# 12. Backups and recovery

Three copies, each for a different bad day.

| Copy | For | Where |
|---|---|---|
| The database, nightly, kept 7 days | "I deleted the page" | On the VM, `/root/wp-db-backups/` |
| The whole VM | "The update went wrong", "the disk died" | Proxmox Backup Server or another machine |
| The database, encrypted, off site | "The building burned down", "the server was taken over" | A bucket or server the VM can write to and not delete from |

**The nightly database copy does not include pictures or plugins.** Only the copy of
the whole VM does. A site with no VM backup is a site with no backup of its images.

## Which one do you need?

| You have | Use | Encryption |
|---|---|---|
| **Proxmox Backup Server**, or a Proxmox backup job to another machine | That. It copies the whole site. **You do not need age, or anything in the second half of this chapter** | PBS has its own, below |
| Nowhere for Proxmox to send backups | WASP's own off-site copy of the database, to a bucket or an SSH server. Remember the pictures | **age**, below |
| Both | Both. They fail in different ways | Each its own |

## With Proxmox Backup Server

Make a job (*Datacenter, Backup*) that includes the VM. The installer offers to add it to
one. For a VM that was not added then:

```sh
doas wasp-offsite-backup.sh proxmox
```

The VM now notices each backup, and warns you when they stop. Three things to check on
the Proxmox side:

- The VM's *QEMU guest agent* is on (WASP does this), with *freeze/thaw* ticked.
- **PBS is on another machine.** On the same one, a dead server takes both.
- **To encrypt**, turn it on where the PBS storage is defined (*Datacenter, Storage*, your
  PBS, *Encryption*). **Save the key it makes somewhere else.** Without it the backups
  cannot be read, by you either.

## With WASP's own copy: age

Every night, after the local copy, the VM can send the database somewhere else. That is
everyone's email addresses and password hashes, so it is encrypted first, with
[age](https://age-encryption.org).

**How it works.** You make a pair of keys on your own computer. The *public* key locks. The
*private* key opens. The VM gets only the public one: it can lock backups and **cannot open
them**, so neither can anyone who breaks into it.

### 1. Install age on your own computer

Not on the VM. It gets its own.

| Your computer | Command |
|---|---|
| Windows | `winget install FiloSottile.age`, then close and reopen PowerShell |
| macOS, Bazzite | `brew install age` |
| Debian, Ubuntu | `sudo apt install age` |
| Fedora | `sudo dnf install age` |
| Arch | `sudo pacman -S age` |
| Anything else | The [releases page](https://github.com/FiloSottile/age/releases) |

Run `age --version`. **You want 1.3 or newer.** Debian and Ubuntu are often behind; take the
newer one from the releases page, because an old age cannot open what a new one locks.

### 2. Make the keys

```sh
age-keygen -o wasp-backup-key.txt
```

The file has two things in it:

| Line | What it is | Where it goes |
|---|---|---|
| `# public key: age1...` | Locks | The VM. Not a secret |
| `AGE-SECRET-KEY-...` | **Opens every backup** | Your password manager. **Never the VM, never next to the backups** |

**Since version 1.4 the public key is very long,** about 2,000 characters, starting
`age1pq1`. That is right: it is made to hold against future quantum computers, which
matters for something a thief can keep for years. Copy the whole line. (An old VM may
refuse it and say so. Updating Alpine is the cure: chapter 13.)

**Now put the file away, twice.** A password manager, and one other place: a printed page
in a safe, or an encrypted USB stick. Then delete it from your downloads. **Lose it and
the backups are gone.** We cannot open them, and nor can anyone else. [A page to fill in,
so that somebody else can find it](../KEY-CUSTODY.md).

### 3. Give the VM the public key

The installer asks. On a VM that is already running:

```sh
doas wasp-offsite-backup.sh init     # the destination, then the key
doas wasp-offsite-backup.sh test     # does it arrive?
```

It tries the key when you give it. Paste the private one by mistake and it refuses it.

If your storage can refuse deletions (object lock, an append-only key), turn it on. It is
the difference between a backup and a copy an attacker deletes on the way out.

### 4. Open one, today

```sh
doas wp-db-backup.sh                                # make one now
doas wasp-offsite-backup.sh remote-restore-drill    # fetch it, open it, restore it to scratch
```

It asks for the private key. Paste the `AGE-SECRET-KEY` line; it is not shown, and is
kept only until the drill ends. **Until this has worked once you do not have a backup.**

### Opening one without the VM

When the server is gone, all you need is your key, age, and the file from your storage:

```sh
age -d -i wasp-backup-key.txt -o backup.sql.gz <file>.sql.gz.age
gzip -t backup.sql.gz && echo good
```

That is an ordinary database copy. Import it with the site's files (chapter 5).

### Changing the key

If the private key may have been seen, or yours is an older, short one and you want the
newer kind:

```sh
doas wasp-offsite-backup.sh set-key <the new age1... line>
```

**Keep the old private key.** Backups already stored still need it, until the last of them
has gone.

### If it goes wrong

| It says | It means |
|---|---|
| Encryption FAILED, not uploading | The VM never sends a backup unlocked. Read the reason beside it |
| cannot use a post-quantum key | Its age is older than your key. `doas wasp-os-upgrade.sh check`, or make an ordinary key: `age-keygen -pq=false -o <file>` |
| Decryption failed, wrong key? | The backup was locked to another key. Try the older one |
| A warning about *a future quantum computer* | The key is the older kind. Backups still work. Change it when convenient |

## Practise

```sh
doas wasp-selftest.sh restore-test                  # the local copy; also weekly by itself
doas wasp-offsite-backup.sh remote-restore-drill    # the off-site one; do it monthly
```

The drill fetches the real file, decrypts it with your key, restores it to a scratch
database and tells you how long it took. Restore a whole VM to a spare ID twice a year.

Write down who else could do this if you were away. [A page to fill
in](../KEY-CUSTODY.md).

## Putting it back

| What happened | What to do |
|---|---|
| Content deleted or damaged today | `doas wasp-offsite-backup.sh restore --list`, then `restore --file <name> --to-database`. It backs up what is there first and asks you to type REPLACE |
| An update went wrong | `update.sh` goes back by itself. Otherwise roll back the Proxmox snapshot |
| Files damaged | Restore the VM to a **new** ID, and copy back what you need |
| Broken into | Do not restore over it yet. Chapter 15 |
| The server is gone | Restore the VM elsewhere. With no VM copy: install WASP, then import the site's files and the database copy |

More: [Backups](../reference/backup.md).
