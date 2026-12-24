# Importing a site: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Importing an existing site

**The short version.** Put the backup in the inbox, then run one command:

```sh
scp -O backup_* admin@your-vm:/var/lib/wasp-import/incoming/   # e.g. every file of an UpdraftPlus backup
doas wp-import.sh restore                                       # or: menu → All tools → Import → 6
```

`restore` runs every step below in order: inspect, extract, scan, import,
then clean up. It stops only where a person has to decide: findings, and the
`IMPORT` confirmation. With nothing named, it takes the one backup in the
inbox. An UpdraftPlus set counts as one backup however many files it has. With
two or more backups there, it lists them and asks which. Once the site is
live, the archives and the staging copy are deleted (see *Cleaning up*). The
sections below are the same pipeline one step at a time.

### Pulling a live site

When the old site is still online and you can install a plugin on it, nothing
has to be downloaded, uploaded or unpacked by hand:

```sh
doas wp-import.sh plugin                                   # where the plugin's zip is; copy it to your workstation
# on the old site: Plugins > Add New > Upload Plugin, activate, Tools > WASP Transfer > Create a transfer code
doas wp-import.sh pull https://old-site.example --restore  # paste the code when asked; or menu → All tools → Import → 9
```

- **The WASP Site Transfer plugin** (`payload/lib/wasp-transfer.php`, shipped
  as `wasp-transfer.zip`) does nothing until the old site's administrator
  creates a code. The code lasts 24 hours and one transfer, only its SHA-256 is
  stored, it is compared in constant time, and ten wrong codes lock it. It
  travels in a request header, never in a URL, and `pull` asks for it without
  echoing it (or reads `WASP_TRANSFER_CODE`). Plain HTTP is refused on both
  sides unless chosen (`--insecure-http` here, a checkbox there).
- **The old host is never asked for more than a few seconds at a time.** The
  VM asks the plugin to build an export in steps: the database in batches of
  500 rows into one gzip stream, then a list of the files, then a tar of them
  cut into 256 MB parts, then a SHA-256 for every part. A step that is cut off
  is resumed by the next request, and running `pull` again after an
  interruption resumes the export rather than starting over.
- **The VM checks everything it receives.** Each part is downloaded with
  resume and compared with the SHA-256 in the plugin's manifest; a part that
  does not match is discarded. Downloads are served only by name from that
  manifest.
- **What is left out:** links, caches, other backup plugins' folders, files
  over 2 GB, unreadable files. Each one is named in the output.
- **Afterwards** the plugin deletes its export directory (a 128-bit random
  name, refused to the web by `.htaccess` and `web.config`) and forgets the
  code. Deactivating the plugin does the same. `--keep-remote` leaves both.
- **The result** is the pair `restore` already takes:
  `<host>-<time>-files.tar.gz` and `<host>-<time>-db.sql.gz` in the inbox.
  `--restore` runs `restore` on it straight away, with the same scan, findings
  and `IMPORT` confirmation as any other backup.
- **Egress.** With egress filtering on, the old site's host is opened in the
  proxy for this pull only (60 minutes, renewed while it runs) and closed at
  the end.
- **Web host firewalls** (10.52). Shared hosts often run a firewall such as
  ModSecurity in front of WordPress, and its core rules refuse a POST that has
  no body. The pull notices that refusal (an HTML 403 from the web server, not
  JSON from the plugin), switches to sending an empty body and repeats the
  request, which never reached WordPress. `--host-firewall` sends the body from
  the first request. A host that refuses even then is named as the cause, with
  what to ask it to allow; the code is not used up.

`test/test-transfer-wordpress.sh` runs the real plugin on real WordPress and
MariaDB and pulls it with the real `wp-import.sh`: hundreds of parts, every
file byte for byte, the dump imported back (quotes, Unicode, NUL bytes in a
BLOB), the refusals, the resume and the clean-up.

### Files and database in two files

Many hosts and control panels export a site as two files: the files as
`site.tar.gz` (or `.zip`) and the database as `site.sql.gz` (or `.sql`).
`restore` takes both (10.30):

```sh
doas wp-import.sh restore site.tar.gz --db site.sql.gz
doas wp-import.sh restore              # with just those two in the inbox: paired, and said
doas wp-import.sh add-db <id> site.sql.gz   # a set already extracted without its database
```

- The dump is checked before anything is unpacked. It must be a readable
  gzip or plain `.sql`, must not be a tar archive, and its first megabyte must
  read as SQL (`CREATE TABLE`, `INSERT INTO`, a mysqldump or phpMyAdmin
  header). A dump with no options table is warned about, since the site's
  settings would be missing.
- The dump's own "Dump completed on" date and the file's date are shown,
  because restoring an older dump silently reverts the site to that day.
- If the archive held dumps of its own, they are set aside in
  `meta/archive-dumps/`. The one named with `--db` is the one used, and the
  several-dumps refusal does not fire.
- A dump added with `add-db` makes the set unscanned again: `apply` refuses
  until `scan` has read it.
- Both files leave the inbox after a successful import, as one backup does.
- `extract` and `inspect` say when an archive holds no dump, and print the
  `--db` command.

Two archives and one dump in the inbox are not guessed between: name them.

### Plugins WASP replaces are not imported

An import leaves these out (10.30), because WASP already does their job, and
imported they work against it:

| Plugin | Slugs | What covers it on WASP |
|---|---|---|
| Wordfence | `wordfence` | The malware and vulnerability scans, CrowdSec (with optional AppSec) and the login guard. Its firewall needs an `auto_prepend_file` in the `.user.ini` an import withholds, and its scanner reports the same files the WASP scans do. |
| Login-hiding plugins | `wps-hide-login`, `rename-wp-login`, `hide-my-wp`, `wp-hide-security-enhancer` | WASP's own login address (`WP_ADMIN_SLUG`), reachable only from the admin networks. A second login rewrite fights it. |
| Login limiters | `limit-login-attempts-reloaded`, `limit-login-attempts` | The login guard and CrowdSec, which already limit and ban failed logins. |

At extract they are set aside in the staging set's `withheld/`, not deleted,
and the reason is printed. They are not scanned and not copied. After the
database is imported they are taken out of `active_plugins`, and Wordfence's
own tables (its live traffic and scan records, which can be hundreds of MB) are
dropped by name, never by pattern. `inspect` names them too. To import one
anyway: `--keep-plugin <slug>` on `extract` or `restore`.

### UpdraftPlus backups

UpdraftPlus splits a backup into several files that share a name:

- `backup_<date>_<site>_<id>-db.gz`, the database;
- `-plugins.zip`, `-themes.zip`, `-uploads.zip` (large sites add
  `-uploads2.zip` and so on) and `-others.zip`.

Each zip holds the folders that live *inside* `wp-content`, so none of them is
a site on its own. WASP treats them as one:

- **Any part names the whole set.** `inspect`, `extract` and `restore` accept
  any one of the files, or the shared prefix, and take every part together into
  one staging set. `list` and `inspect` show which parts are present.
- **Checked as a set, before anything is unpacked.** Every zip gets the same
  hostile-member checks as any archive, and one bad part refuses the whole set.
  A set without its `-db.gz` is refused, and the message names the missing
  file. So is an encrypted database (`-db.gz.crypt`), with how to decrypt it
  in UpdraftPlus.
- **Imported like any other site.** Plugins, themes and uploads are imported,
  with all uploads parts merged, and the database is imported with the old
  address rewritten. `-others` and `-mu-plugins` are scanned and not
  imported, as for any archive. `-wpcore` and `-more` are not part of
  `wp-content` and are skipped.

Before 10.14 this meant unpacking the zips and re-packing them by hand, outside
every check this tool runs.

### Getting the backup onto the VM

```sh
wp-import.sh where          # prints these instructions, filled in for your VM
```

Everything lands in `/var/lib/wasp-import/incoming`, which is group-writable by your admin user.

For pulling a site off a web designer's or a client's old hosting — by object storage, by URL, or over SFTP from their host — see **[docs/IMPORT-FETCH.md](../IMPORT-FETCH.md)**. It covers which of WASP's two egress controls is actually in your way, what to ask a non-technical sender for, and the failure table.

**Object storage — easiest if you already set up off-VM backups.** The same credentials work; nothing new to configure:

```sh
wp-import.sh fetch s3 my-bucket/handover/backup.zip
```

**`scp -O` from your workstation** — the `-O` is required, not stylistic:

```sh
scp -O backup.zip admin@your-vm:/var/lib/wasp-import/incoming/
```

Same SSH key you use for the terminal — password auth is disabled.

**A GUI SFTP client cannot put a file here.** FileZilla, WinSCP and Cyberduck all speak SFTP, and this VM's `sshd_config` is written with no `Subsystem sftp` — so they connect, authenticate, and then fail to list the directory. That absence is also why `scp` needs `-O`: OpenSSH 9+ uses SFTP for `scp` by default, and there is no sftp-server here to answer. Use `scp -O`, object storage, or a URL.

**Direct link** — Dropbox, Drive, WeTransfer:

```sh
wp-import.sh fetch url 'https://.../backup.zip' [sha256]
```

Use the *download* link, not the share page. A share page downloads an HTML file that looks like a backup and isn't one — `fetch` detects that and tells you, rather than letting it fail confusingly three steps later.

### Seeing what's in it

```sh
wp-import.sh list
wp-import.sh inspect backup.zip
```

**`inspect` extracts nothing.** It reads the archive index, which is safe; extraction is where path traversal, symlink escapes and decompression bombs happen. Those are checked against the listing, so a hostile archive is refused before any of its contents exist on disk.

It reports:

- **Path traversal, absolute paths, symlinks** → refused outright, no override. Nothing legitimate needs them.
- **Executable PHP in uploads** → the strongest single indicator the source site was compromised, listed by name. WordPress's directory-index guards (`uploads/<dir>/index.php` holding `<?php // Silence is golden.`) are counted apart: `inspect` sees only names, so it leaves their verdict to `scan`, which reads them
- **PHP renamed so it no longer runs** → `.php.bak`, `.old`, `.orig`, `.disabled`, `.suspected`, `.quarantine`, `.txt`, `~` and similar, listed by name. This is what someone does to a file they found and were afraid of; no build tool or plugin produces it. Renamed copies of `wp-config.php` are counted apart — they hold the old host's database password
- **A Duplicator package** → an exact `installer.php` beside its `*archive.zip` (or `.daf`), or a `dup-installer/` directory. It's a documented takeover vector and is never executed. Composer's `…/Installers/Installer.php` and a plugin's own `installer.php` are not Duplicator and are not flagged
- **mu-plugins** → top-level `*.php` loads on arrival, with no activation step to withhold. Anything else in the directory (a `.php.bak`, a subdirectory) is counted separately, because WordPress does not load it
- **A cPanel account export** → named as one (it used to be "unknown"); only `public_html/` is imported. Its shell history is pointed out, because on the first field test `.bash_history` dated the previous clean-up to the minute and named the file that cleaner had renamed
- **Expansion ratio and disk headroom** → checked before anything writes, because running out mid-import leaves a broken site *and* no import

Safe to run on a backup you don't trust — which is rather the point.

### Staging and scanning

```sh
wp-import.sh extract backup.tar.gz    # to staging, outside the docroot
wp-import.sh scan                      # files, the dump, and the content
wp-import.sh report                    # the saved scan, every file named
wp-import.sh staged                    # what's currently staged
```

**The scan ends in a verdict a person can act on** (10.17):
- **A headline:** `ACTION NEEDED`, `REVIEW BEFORE IMPORTING` or `CLEAN`, with the counts.
- **One line per kind of finding, in words:** for example "5 × PHP files where only images and documents belong (uploads)". Each line says what happens to it, such as "quarantined at import, not copied into the site" or "remove after import: wp-links.sh spam".
- **The next commands, in order.**

Since 10.18 the scan also lists **application passwords** the site brings, by account and name, for review. They reach the REST API without the login page or two-factor, and changing an account's password does not revoke them, so rotating every password after a compromise leaves them working. After import, `wp-forensics.sh app-passwords` lists them with when each was last used, and `app-passwords revoke <user id>` removes them.

Signature matches are grouped by rule: what the rule means, how many files, and the first eight by path relative to the site. Until 10.17 the same match printed one line per file, 28 identical pairs in one real import. The whole scan is saved as plain text beside the staged set, with every file's full path, and `wp-import.sh report` shows it.

Links are refused. A backup needs files and directories, nothing else, so a symlink, hard link or device in an archive stops it at `inspect` and again at `extract`, and whatever actually landed in staging is checked before anything touches it. Zips need Info-ZIP to be listed, and the installer adds it. A zip that cannot be listed is refused rather than extracted unchecked.

Extraction is bounded rather than trusting: hostile members are re-checked (a check that only runs when someone remembers `inspect` isn't a control), ownership and permission bits from the archive are never honoured, disk headroom is verified *before* writing, and **everything extracted has its execute bit removed**. Duplicator's installer is deleted at extraction, not at import — there's no stage where keeping it is useful. That removal covers `installer.php`, `installer-backup.php` and `dup-installer/` **outside `wp-content`** only: Duplicator never writes inside it, and a plugin's own `includes/installer.php` deleted by name is a broken plugin nobody is told about.

**`scan` checks the site, wherever it sits in the archive.** A cPanel account export puts WordPress at `<account>/public_html/`. `scan` finds the site root the same way `apply` does (the shallowest `wp-content` beside `wp-includes` or `wp-config.php`), says which one it used, and points the file scanner there. If there is no site root it says so: a structural check pointed at a directory without `wp-content` has nothing to look at, and must not print `[ok]`.

**Shell history is surfaced at extract.** If the archive holds a `.bash_history`, `extract` prints the lines that touched WordPress — a plugin deactivated, a file renamed, a security plugin switched off — and keeps a root-only copy with the staging set. Nothing in it is run. It is printed filtered rather than whole because a command line can hold a password.

**The dump is scanned as a file, before it is ever loaded.** That's the point of the exercise: loading it and then querying is the same mistake as extracting into the docroot — by the time you look, the thing you were checking for has already happened.

It looks for three things most import tooling ignores:

| Finding | Why it matters |
|---|---|
| **Code in autoloaded options** | Runs on every page load, invisible in the filesystem, survives any file-level clean |
| **Suspicious scheduled tasks** | Re-creates files after you clean them — this is why malware appears to "come back" |
| **Accounts, by name** | Every administrator is listed with login, e-mail and registration date, and any account with two or more signs of having been planted is named as a finding (below). Persistence that outlives deleting the file that created it |

Patterns are quote-agnostic: `mysqldump` emits single quotes, phpMyAdmin and several backup plugins emit double. A pattern matching one style silently passes dumps produced by the other.

**What a planted account looks like.** The backdoor on the first field test was `wpadmin<random>`, registered at exactly `00:00:00`, dated *before* the owner's own account although its ID came after (IDs only go up, so a registration date that runs backwards against the ID was written by hand), and stripped to `a:0:{}` instead of deleted. Each of those has an innocent explanation on its own; an account showing **two or more** is reported as planted. A customer import with every date at midnight shows one signal per account and is not flagged.

### Importing

```sh
wp-import.sh apply [id] [--accept-findings] [--force] [--no-remediate] [--keep-files]
```

Gated on the scan. Never scanned → refuses. CRITICAL → refuses without `--force`. HIGH → refuses without `--accept-findings`. Every override is recorded with who made it.

Refusing outright would be wrong — people import compromised sites *deliberately*, to clean them. Proceeding silently would defeat the tool. So the gate is graded and the decision is written down.

**A backup of the current database is taken first, mandatorily**, and the import refuses if that fails. An import without a way back is a replacement.

**What is deliberately not imported:**

| | Why |
|---|---|
| WordPress core | Comes from the pinned image — a digest-verified copy already exists |
| `wp-config.php` | Old credentials, old salts, often security-weakening defines |
| `.htaccess` | Handler injection lives here |
| mu-plugins | **Active on arrival** — no activation step to withhold |
| Executable files in uploads | Quarantined as evidence, not deleted, with their paths kept (two webshells with the same name stay two pieces of evidence) |

**Then it cleans up what the scan found — automatically** (skip with `--no-remediate`):

| What | Done |
|---|---|
| PHP renamed so it does not run (`.php.bak`, `.php.suspected`, …) | Kept out of the import, set aside with its path |
| Escape-obfuscated PHP outside plugins and themes | Kept out of the import, set aside with its path |
| A wordpress.org plugin whose files differ from its published copy | Reinstalled at the same version from wordpress.org; the modified copy quarantined. An added backdoor file cannot survive, because the plugin is replaced, not overwritten |
| An administrator or role-stripped account with two or more planted-account signals | **Locked, not deleted**: every role removed, the password replaced with one nobody knows, every session ended, and the e-mail changed so a reset link goes nowhere (the attacker controls the real address). What it was is recorded on the account |
| Commercial plugins, themes, a suspicious subscriber, more than five suspect accounts at once | Reported for a human. There is no published copy to restore a commercial plugin from, and a batch of look-alike accounts is a data import, not a backdoor |

This is `wp-malware-scan.sh remediate --apply` (see [Malware & Integrity Scanning](scanning.md#malware--integrity-scanning)), run without asking because an import of a site to be cleaned is the case it exists for.

**Then it re-hardens**, because an import undoes hardening: `home`/`siteurl` rewritten for this deployment, salts regenerated (invalidating every session the source site had), scheduled tasks cleared, and administrators listed for review — any you don't recognise is a backdoor that survives deleting the file that created it.

**One trap handled explicitly.** This VM uses a randomised table prefix, so an imported dump needs rewriting. Rewriting *table names alone* is the classic "changed the prefix and lost admin access" — `wp_capabilities`, `wp_user_level` and `wp_user_roles` are stored as meta **values** and carry the prefix too. Miss them and every user imports with no capabilities, presented as a successful import. The rewrite is also quote-agnostic, because `mysqldump` emits single quotes and phpMyAdmin emits double.

After loading, any option or user-meta **key** still carrying the source prefix is renamed and then counted. Both compare the first bytes exactly — `LEFT(key, n) = 0x…` — and never with `LIKE`, where `_` matches any character: the pattern `wp_%` also matches this VM's own `wp5c1e9a_…`, so the count reported correctly renamed keys as stranded, and a second `apply` renamed them again to `wp5c1e9a_c1e9a_capabilities`. With an exact comparison, running `apply` again changes nothing.

**Design and remaining stages: [docs/IMPORT-DESIGN.md](../IMPORT-DESIGN.md).** The central rule, and why the design came before the code: nothing from the archive is reachable by the web server, or executed by anything, until it has been scanned. The obvious implementation — extract into the document root, then scan — leaves a webshell live and serving for as long as the scan takes, on a site you're importing *because* you suspect it's compromised.


### Cleaning up

An import leaves a full copy of a client's site and database twice: the archives in the inbox, and the unpacked staging set. Neither is needed once the site is live, and both are what nobody should find on the disk later.

- **After a successful import**, `apply` (and so `restore`) deletes:
  - the staging copy;
  - **the archives it was made from**, every part of an UpdraftPlus set included.

  It keeps the small part that is evidence: `quarantined/` (files withheld from the import) and `meta/` (what was staged, shell-history copies, the source list). `--keep-files` keeps everything.
- **`wp-import.sh clean <id>`** does the same later. A set that was extracted and never imported is removed whole, with its archives.
- **`wp-import.sh clean --all`** clears every staging set and the inbox. It asks first; `--yes` skips the question.
- **A daily job** runs `clean --stale 30 --yes`. Anything left in the inbox or in staging for 30 days is removed and logged to syslog as `wp-import`.
- **Only the inbox is touched.** Only files the set recorded as its sources are deleted, and only if they are inside the inbox. A source list pointing anywhere else is ignored.
