# 5. Move a site in

WASP treats an incoming site as hostile until it has looked. That is not rudeness: a
site is often moved *because* something is wrong with it.

<!-- diagram:import -->
<img src="../../docs/diagrams/import.svg" alt="How a site is brought in. Its list of files is read first; a dangerous path ends it there. It is unpacked away from the website, where nothing can run. Files and database are both scanned before either is used. What is certainly malware is kept out, and kept as evidence. You read the verdict and decide. What is there now is backed up, then the site comes in. Every protection goes back on, and it is all checked again." width="100%">

<details><summary>The same in words</summary>

1. Its list of files is read first; a dangerous path ends it there.
2. It is unpacked away from the website, where nothing can run.
3. Files and database are both scanned before either is used.
4. What is certainly malware is kept out, and kept as evidence.
5. You read the verdict and decide.
6. What is there now is backed up, then the site comes in.
7. Every protection goes back on, and it is all checked again.

</details>
<!-- /diagram -->

## Get it here

| You have | Do this |
|---|---|
| The live site, and its wp-admin | Use WASP's transfer plugin, below. The easiest |
| An UpdraftPlus set, All-in-One `.wpress`, cPanel backup, `.zip` or `.tar.gz` | Copy it to the VM's inbox |
| A files archive and a separate database | Copy both, then `restore <files> --db <database>` |
| A Dropbox, Google Drive, OneDrive or other link | `doas wp-import.sh fetch url "<link>"` |

To copy a file from your computer. (Use `scp`: this VM has no SFTP, so FileZilla and
WinSCP connect and then fail.)

```sh
scp -O backup.zip <admin>@<VM-address>:/tmp/
ssh -t <admin>@<VM-address> "doas mv /tmp/backup.zip /var/lib/wasp-import/incoming/"
```

`doas wp-import.sh where` prints these with your own names filled in.

## Straight from the live site

1. `doas wp-import.sh plugin` says where the plugin's zip is. Install it on the old
   site: *Plugins, Add New, Upload*.
2. On the old site open *Tools, WASP Site Transfer* and make a transfer code.
3. On the VM: `doas wp-import.sh pull https://<old-site>` and paste the code.

It copies the files and the database in pieces, checks every piece, and deletes the
copy on the old host. Some hosts block it with their own firewall. If it stops with
that message, add `--host-firewall`.

## Look, then decide

```sh
doas wp-import.sh restore
```

This unpacks the backup away from the site, scans it, and shows a verdict in plain
words before anything is copied. Nothing in it has run.

- **CRITICAL** files are kept out of the site and saved as evidence. Always.
- **HIGH** and **SUSPICIOUS** are listed for you to look at. Real plugins sometimes
  land here.
- Spam in the text, planted administrators and known flaws in the plugins are listed
  too.

Type `IMPORT` when you are ready. WASP then takes a backup of what is there, brings in
the site, rewrites its address, makes new secret keys (everyone has to sign in again),
removes plugins it replaces (Wordfence, login hiders), and turns every protection back
on.

## Afterwards

- Look at every page that matters, and send yourself something through each form.
- `doas wp-links.sh broken` walks the site and lists what is missing.
- Change every administrator's password if there was anything CRITICAL.
- Only then move the domain. Keep the old hosting for two weeks.
- `doas wp-import.sh clean --all` removes the copies. They hold the whole database.

Check the new site **by its own name** before you move the domain: put a line for it in
your computer's hosts file. By bare IP address, a proxy that serves several sites shows
you whichever is first.

Every format, and what each finding means: [Importing a site](../reference/importing.md).
