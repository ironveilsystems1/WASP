# Plugins, themes and PHP functions

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Commercial themes and plugins

Two things are needed for a paid theme like Divi or Elementor Pro: getting it
installed, and letting it reach its licence server so it keeps receiving
security fixes.

### Getting files onto the VM

**`scp` without `-O` will fail against this VM.** You get:

```
subsystem request failed on channel 0
scp: Connection closed
```

That is not a network fault, a key problem or a permissions issue, and it looks
like all three. OpenSSH 9 and later use the SFTP protocol for `scp` by default.
This VM's `sshd_config` is written from scratch by the installer and declares no
`Subsystem sftp`, so there is no `sftp-server` for the client to talk to.

**Use `scp -O`.** It works on every install with nothing to add:

```sh
scp -O local-file.zip admin@your-vm:/var/lib/wasp-import/incoming/
scp -O -r local-directory/ admin@your-vm:/var/lib/wasp-import/incoming/name/
```

`-O` forces the original SCP protocol, which needs no subsystem. OpenSSH
considers that protocol outdated, and it is nonetheless the option that works
here without installing anything.

**`rsync` is NOT installed by default.** It is added only when the off-site
backup method is `rsync`; an `s3` or `rclone` install does not have it, and
the failure is remote-side and easy to misread:

```
sh: rsync: not found
rsync: connection unexpectedly closed (0 bytes received so far) [sender]
```

That says the VM has no `rsync`, not that anything is wrong with the transfer.
If you want it — worth it for large or repeated transfers, since it shows
progress and resumes:

```sh
doas apk add rsync                       # on the VM, once
rsync -avP local-file.zip admin@your-vm:/var/lib/wasp-import/incoming/
```

It is not installed by default deliberately: every additional binary reachable
over SSH is surface on a VM built to minimise that, and `scp -O` covers the
same ground. Adding it is a reasonable choice, not a fix for something broken.

**Two things that cost a real operator a round trip each**, worth stating
because neither produces a helpful error:

- **Filenames are case-sensitive at both ends.** `divi.zip` and `Divi.zip` are
  different files. `scp` reports `stat local "divi.zip": No such file or
  directory`, and `install-file` reports `No such file` for the same reason —
  correct, and easy to read as the transfer having failed.
- **Use an absolute local path** when the shell's working directory is not
  obvious, particularly on removable media.

If you would rather have the SFTP subsystem enabled, that is a deliberate
choice rather than an oversight: it adds another binary reachable over SSH on a
VM built to minimise exactly that. `rsync` and `scp -O` both work without it.

### Installing one

`DISALLOW_FILE_MODS` is set on every install, which
removes **Plugins → Add New**, **Appearance → Themes → Add New** and the upload
form from wp-admin entirely. That is deliberate — a hijacked admin session
cannot install arbitrary PHP — but you still need a way to install a legitimate
theme. Two options:

```sh
# Preferred: install from a file, no hardening change at all
scp -O divi.zip admin@your-vm:/var/lib/wasp-import/incoming/
# -O is required — see "Getting files onto the VM" for why
doas wp-plugins.sh install-file /var/lib/wasp-import/incoming/divi.zip --activate

# Or lift the restriction, upload in wp-admin, then put it back
doas wp-hardening.sh disable file-mods
doas wp-hardening.sh enable  file-mods
```

Both are in `wasp-menu` → a) All tools → 3) Security. The first is preferred because it never
lowers the hardening: `wp-cli` is explicitly unaffected by `DISALLOW_FILE_MODS`
(WordPress documents language installs as the sole exception), so the console
path keeps working while the admin UI stays closed.

### Updating one

`DISALLOW_FILE_MODS` removes the **update** UI as well as the install UI. A
commercial theme with a newer version available will show no update section, no
"update now" link, and no notification — even when the licence is entered
correctly and the vendor's servers are reachable.

That is the control working, and it is easy to misread as an egress problem.
Reported from a live VM: Divi 4.27.4 installed, 4.27.8 available, licence
accepted, Squid allowing `.elegantthemes.com`, information fetching correctly —
and no update section anywhere. Nothing was broken.

**Preferred: install the new version over the old one.** No hardening change:

```sh
# download the new zip from the vendor, then
# scp -O works on every install. rsync is only present when the off-site
# backup method is rsync; see "Getting files onto the VM".
scp -O Divi-4.27.8.zip admin@your-vm:/var/lib/wasp-import/incoming/

# scp also works, but ONLY with -O. Without it you get:
#     subsystem request failed on channel 0
#     scp: Connection closed
# OpenSSH 9 and later use SFTP for scp by default, and this VM's sshd_config is
# written from scratch without a Subsystem line — so there is no sftp-server to
# answer. -O forces the original SCP protocol, which does not need it.
scp -O Divi-4.27.8.zip admin@your-vm:/var/lib/wasp-import/incoming/
doas wp-plugins.sh install-file /var/lib/wasp-import/incoming/Divi-4.27.8.zip
```

`install-file` replaces an existing theme in place — wp-cli reports *"Removing
the old version of the theme"* and keeps your settings, since Divi stores those
in the database rather than in the theme directory.

**Or lift the restriction, update in wp-admin, and put it back:**

```sh
doas wp-hardening.sh disable file-mods
#   update in Appearance → Themes, then immediately:
doas wp-hardening.sh enable  file-mods
doas wp-hardening.sh status          # confirm it went back
```

The second path is what most people reach for and it is the weaker of the two.
It opens arbitrary PHP installation for as long as it is left off, and the risk
is not the update — it is forgetting to re-enable. `wp-hardening.sh status`
reports the current state, and the weekly checklist asks about it for exactly
this reason.

**Neither path lets the vendor auto-update.** That is intentional. Automatic
theme updates mean a third party can push code into a client site without
anyone reviewing it, which is the supply-chain risk this platform exists to
narrow. Updates here are deliberate, and they happen when you decide.

`install-file` takes a **local file only** — never a URL. That is not
awkwardness for its own sake: `wp-plugins.sh install <slug>` exists precisely
because its source is always the official directory over TLS, and accepting an
arbitrary URL would collapse that into "download and run anything". Here the
trust decision is made off-box by a human at `scp` time. Pass `--sha256 <hash>`
and it verifies before installing; without one it records the hash it saw, so
what was installed can be compared later against what the vendor shipped.

`install <slug>` compares the files with WordPress.org's checksums before it switches
anything on. If they differ, the plugin is moved out of the site, to
`/var/lib/wp-quarantine`. If there are none, or they cannot be fetched, the plugin is
installed but not activated; `--unverified` activates it knowingly.

**Do not commit the .zip to your repository.** It freezes the theme at one
version while the vendor keeps shipping fixes, adds tens of megabytes to git
history forever, does not save the licensing step (each site still needs its own
vendor API key), and redistributes a commercial product under your name — the
GPL covers the code, not the trademark. Keep it in your own asset store and
copy it per install.

### Letting it update

A paid theme that cannot reach its licence server installs fine and then never
updates, which for a page builder means it silently stops receiving security
fixes. The installer asks which builder you use and allows only that one through
the egress proxy. To add another later:

```sh
doas wasp-egress.sh allow .elegantthemes.com --permanent    # Divi
doas wasp-egress.sh allow .elementor.com --permanent        # Elementor
doas wasp-egress.sh discovery                               # what the site actually reaches
doas wasp-egress.sh reconcile                               # what the plugins installed here need
```

Without `--permanent` an `allow` closes again within the hour, which is right
for a one-off and wrong for a vendor the site updates from.

Nothing is allowed that you did not ask for. Every entry is a destination a
compromised WordPress may reach, so a builder you do not run is pure surface.

## PHP process-execution functions

`disable_functions` blocks `system()`, `shell_exec()`, `exec()`, `proc_open()`
and their usual fallbacks. It is the single highest-value line in the PHP
config, and it is on by default.

Nearly every off-the-shelf PHP webshell — c99, r57, WSO and the hundreds of
variants dropped through a vulnerable plugin — calls one of these within its
first few lines. Blocking them does not stop someone writing a bespoke shell,
but it breaks the commodity ones outright, and commodity is what actually lands
on a WordPress site.

**WordPress core needs none of them.** What can need them: image-optimisation
plugins that shell out to `jpegoptim`, some backup plugins that call `mysqldump`
or `tar` directly, and a few server-status plugins. If one of those fails with
"call to undefined function", this is why.

```sh
doas wp-hardening.sh status                # see the current state
doas wp-hardening.sh disable php-exec      # allow them (reduces hardening)
doas wp-hardening.sh enable  php-exec      # block them again
```

Before turning it off, it is worth asking whether the plugin that needs shell
access is worth the exposure — usually there is an alternative that does the
same job in PHP.

## From the Hive's library

A [WASP Hive](../HIVE.md) 2.0 can keep the themes and plugins WordPress.org does not have, so
that you upload each once instead of copying it to every VM:

```sh
doas wasp-library.sh list                  # there and here
doas wasp-library.sh install NAME          # signed with your key
doas wasp-library.sh install NAME --sha256 HASH    # not signed
doas wasp-library.sh undo NAME
```

<!-- diagram:library -->
<img src="../../docs/diagrams/library.svg" alt="A paid plugin&#x27;s way to a site. You download it from the vendor, and sign it on your own computer. The Hive takes it only with a new code from your authenticator. The site asks for it. The Hive cannot push anything to a site. The site checks your signature itself. Changed on the way, or on the Hive: refused. Then the malware rules, and only then is it installed." width="100%">

<details><summary>The same in words</summary>

1. You download it from the vendor, and sign it on your own computer.
2. The Hive takes it only with a new code from your authenticator.
3. The site asks for it. The Hive cannot push anything to a site.
4. The site checks your signature itself.
5. Changed on the way, or on the Hive: refused.
6. Then the malware rules, and only then is it installed.

</details>
<!-- /diagram -->

A server whose files every site installs is worth breaking into, so the VM does not take the
Hive's word for anything. It wants your signature, or the SHA-256 that **your own computer**
shows for the file (`sha256sum theme.zip`; on Windows `certutil -hashfile theme.zip SHA256`).
The number on the Hive's page proves nothing: whoever changed the file would change it too.

To sign, once on your computer: `minisign -G -p library.pub -s library.key`, and on each VM
`doas wasp-library.sh key RW...` with the second line of `library.pub`. Then for each file
`minisign -S -s library.key -m theme.zip`, and upload both. Use another key than the one your
releases are signed with, and keep it off the servers.

The VM reads the name and version from the zip itself. It refuses a zip that would unpack to
far more than its size, one older than it has or ever had from the library, and one in which
the malware rules find something. It keeps what it replaces. If the install stops halfway, the
new one does not become active although you asked for that, or the site does not answer
afterwards, the old version goes back whole; something new is taken out again and kept in
`/var/lib/wasp-library/failed-NAME`. Only files are kept: an update can also change the
database, and that is not undone, so make a backup first for a shop. It works on a site with [locked code](#locked-code-a-hacked-plugin-cannot-change-the-others).

## Locked code: a hacked plugin cannot change the others

WordPress runs every plugin as one user, and that user owns the site's files. One plugin
with a hole can write into the others, and what it leaves there survives its removal.
WASP finds such code afterwards. The code lock prevents it. It is **off** until you switch
it on:

<!-- diagram:lock -->
<img src="../../docs/diagrams/lock.svg" alt="The code lock. One plugin has a hole, and somebody uses it. Unlocked, it could write itself into every other plugin and stay. Locked, the site&#x27;s own code is read-only for it. Uploads stay writable, and Apache runs no PHP there. Your updates still work: they run apart, with no plugin loaded. The database stays open to it. That is what the scans and alerts watch." width="100%">

<details><summary>The same in words</summary>

1. One plugin has a hole, and somebody uses it.
2. Unlocked, it could write itself into every other plugin and stay.
3. Locked, the site's own code is read-only for it.
4. Uploads stay writable, and Apache runs no PHP there.
5. Your updates still work: they run apart, with no plugin loaded.
6. The database stays open to it. That is what the scans and alerts watch.

</details>
<!-- /diagram -->

```
doas wasp-code-lock.sh check      # changes nothing: what would this site miss?
doas wasp-code-lock.sh on         # a few seconds away; undone by itself if the site does not answer
doas wasp-code-lock.sh test       # tries to write, as a hacked plugin would
doas wasp-code-lock.sh off
```

| While it is locked | |
|---|---|
| Plugins, themes, WordPress, `wp-config.php`, `.htaccess` | Read-only for the running site |
| Uploads, and the folders of known cache and firewall plugins | Writable. Apache runs no PHP in them |
| Updates with `wp-plugins.sh`, `update.sh wp` or the menu | Work. They run in a container of their own, and load no plugin or theme meanwhile |
| A paid plugin that fetches its own update | Does not, for the same reason. Use its zip: `wp-plugins.sh install-file` |
| A plugin that rewrites `.htaccess` or keeps settings in files | Cannot. Unlock, save its settings, lock again |
| Another folder that has to stay writable, or a cache plugin added later | `doas wasp-code-lock.sh allow wp-content/NAME`. Makes the folder if it is not there |

**What it does not stop.** The hacked plugin still runs. It can read and change the
database, make an administrator, and put a script into a page. The scans and the alerts
are for that. A cache plugin that stores PHP and loads it again keeps one place where
code can hide; the malware scan reads those folders.
