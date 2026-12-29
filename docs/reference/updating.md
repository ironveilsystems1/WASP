# Updating: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Upgrading WASP on a VM

```sh
wasp-upgrade.sh check                                  # fetch the newest release, verify it, show what would change
wasp-upgrade.sh apply                                  # the same, then back up, change, check
wasp-upgrade.sh check wasp-10.18-2026-11-14.tar.gz    # or a release already on the VM
wasp-upgrade.sh status                                 # version, history, backups
wasp-upgrade.sh rollback                               # undo the last upgrade
```

**From an old VM (10.26 and earlier).** The tool that runs is the one the VM already has, and every one up to 10.47 could empty root's crontab when an upgrade retired no cron line. Upgrade such a VM to 10.48 or later, never to an older release: 10.48's own upgrade step runs at the end of the same `apply` and puts the lines back. Take a Proxmox snapshot first; afterwards `doas crontab -l` should list `wp-db-backup.sh`. `test/test-upgrade-from-old.sh` runs this path from 10.26.

**Where the release comes from.** With no release named, `check` and `apply` download the newest from the project's `main` branch. Set `WASP_RELEASE_URL` in `/etc/wp-install/vars.sh` to use another https source, such as your own mirror. Where it came from decides nothing: a downloaded release is verified exactly like a file you copied over, against the key pinned on the VM, and refused the same way. `apply` downloads again and shows its plan before the `UPGRADE` prompt, so what you confirm is what gets applied. To apply exactly the release you checked, name the file `check` saved: `/var/lib/wasp-upgrade/fetched/latest.tar.gz`.

A VM does not update its own tooling: a new release reaches it only when you bring it. Until 10.18 each release's CHANGELOG carried a block of commands to paste, and every release added to it. Pasted by hand across a fleet, that drifts: a step skipped on one VM, a cron line appended twice on another. Nothing checked that the release being pasted was the one that was signed. `wasp-upgrade.sh` does the same work the same way every time.

- **Verified first.** The signature on `MANIFEST.sha256` is checked against the key **pinned on this VM** when it was built (`/etc/wp-install/release.pub`), never a key the release brings with it. Then every file is checked against the manifest, and a file the manifest does not list is refused. An unsigned release is refused unless you pass `--unsigned`. A tarball holding absolute or `../` paths, or links, is not used.
- **Planned before anything changes.** `check` lists:
  - which tools, WordPress mu-plugins, rules and cron lines change, with line counts (`--diff` shows the lines);
  - each version's upgrade steps (for example the 10.15 proxy repair) that will run;
  - egress this VM needs and lacks: WordPress's update servers, and the licence server of each commercial plugin or theme installed here (`+ egress support.brainstormforce.com  (Ultimate Addons for Elementor …)`). `apply` adds them with `wasp-egress reconcile`; see [Egress the VM needs](egress.md#egress-the-vm-needs);
  - build-time configuration that changed upstream: Apache, PHP, MariaDB, CrowdSec, Squid, init scripts. Those hold this VM's own values, so they are reported and **never replaced**; the CHANGELOG says whether one needs action.
- **An edited tool stops it.** A tool or mu-plugin that differs from what was installed blocks the upgrade. A script that runs as root on a schedule and was changed on the VM is evidence, not something to overwrite; look at it, then `--force` if you choose to.
- **Your settings are kept.** The mu-plugins are rendered with the values this VM already runs with: its login slug, and its two-factor enforcement and grace period. Each is checked by PHP inside the wordpress container before it is installed. A cron job you moved to another time is left where you put it, and so are lines you added yourself.
- **Safe to repeat.** A second `apply` changes nothing.
- **Reversible.** Everything it touches is backed up first, to `/var/lib/wasp-upgrade/backups/`; the newest five are kept. `rollback` restores the last one exactly and removes what the upgrade added, except egress entries: those stay (the allowlist is read by Squid through its inode, and a rollback does not narrow what the site needs), and rollback lists them with how to remove one. Every upgrade and rollback is recorded (`status`).

**What it does not do:** rebuild the VM, change containers or images (`update.sh` does that), or rewrite configuration that holds this VM's own values. What it may change is listed in `payload/upgrade/files.map`, read from the new release. `test/check-upgrade-map.py` fails if a stage installs a file that the map does not cover.

### Moving to the next Alpine release

```sh
doas wasp-os-upgrade.sh check      # what 3.25 would change; changes nothing
doas wasp-os-upgrade.sh apply      # after a Proxmox snapshot: back up, stop the site, upgrade
doas wasp-os-upgrade.sh status     # release, kernel, the last after-reboot check
```

Alpine supports a release's community repository only until the next release. Podman, crun, netavark, skopeo and the CrowdSec firewall bouncer come from it, so a VM left on 3.24 after 3.25 (released 3 December 2026) gets no more fixes for the runtime that holds the site. `update.sh os` upgrades packages within a release; `wasp-os-upgrade.sh` moves the release, the way Alpine documents it: the repositories point at the new branch, then `apk upgrade --available`. `validate-wordpress.sh` warns while a VM is on 3.24.

- **`check` changes nothing.** It reads 3.25's package lists through a temporary repositories file and simulates the upgrade, so a conflict (a package installed from edge, say) shows before anything stops. A repositories line it does not understand stops it, and is named: a guess about a repository is how a VM ends up with two releases mixed.
- **Podman's database.** Podman 6 (3.25) no longer reads BoltDB. A VM still on it would come up with no containers. Podman 5.8 migrates on its own at boot, but that path has a known race, so `apply` migrates first with `podman system migrate --migrate-db`, everything stopped, and checks every container is still there.
- **The way back is a snapshot.** `apply` prints the `qm snapshot` command for this VM and asks for the word `UPGRADE`. Half an OS upgrade is not something to unpick by hand, so the tool does not try. A failure before the repositories change puts everything back; a failure in `apk upgrade` leaves the site stopped and says to run it again or restore the snapshot. It will not reboot without a kernel and initramfs in `/boot`.
- **Checked after the reboot.** A one-time `/etc/local.d` script waits for the site, then checks the release, that the kernel running is the one installed, Podman's database, the containers, the firewall tables and `wp-health-check.sh`. It records the result (`status`), emails it, sends an event, and removes itself.

`test/test-os-upgrade.sh` runs every path against stand-ins for apk, Podman and OpenRC, under the host shell and BusyBox.

### The Proxmox notes

The installer writes each VM's notes on the Proxmox host: build, Alpine release and install date. Nothing changed them afterwards, so an upgraded VM still showed the build it was installed with. The VM cannot change them itself: it holds no Proxmox credential, by design. `wasp-pve-notes.sh` prints one command to run on the host, as root. It reads the notes with `pvesh`, sets the `**Build**` line and the Alpine release, adds or replaces one `**Upgraded**` line, and writes them back with `qm set`. Every other line is kept, the operator's own notes included, and nothing is written if the notes cannot be read. A VM installed from 10.49 records its Proxmox ID; an older one names it: `wasp-pve-notes.sh 500`.

`wasp-pve-notes.sh full` (10.82) prints a command that writes the whole notes in this release's form: links to the site, the sign-in page and the manual, how to get in, and the few commands a day needs. What you wrote yourself is kept under **Your own notes** at the end, and the old notes are saved in `/root` on the host.

**A VM built before 10.18** has no `wasp-upgrade.sh` yet. Run it from the release once; it installs itself:

```sh
scp -O wasp-10.18-2026-11-14.tar.gz <admin>@<vm>:/tmp/
doas tar xzf /tmp/wasp-10.18-2026-11-14.tar.gz -C /root
doas sh /root/wasp-10.18/payload/bin/wasp-upgrade.sh apply /tmp/wasp-10.18-2026-11-14.tar.gz
```

If the VM has no `minisign`, it is installed with `apk add minisign`. Menu: All tools → Updates → 23–26; at 23 and 24 press Enter for the newest release.

## Moving an existing VM to 10.36's versions

`wasp-upgrade.sh apply` installs the new tools and leaves the site's software
alone: a VM's WordPress, PHP, MariaDB and CrowdSec versions are recorded in
`/etc/wp-install/pinned.env`, and only the operator changes them. The upgrade
prints what this VM is behind on. Each step is checked by `update.sh` (Trivy
scan of the new image, a health check on a loopback port, the old container
kept for rollback):

```sh
doas update.sh upgrade                    # WordPress 7.2 on the PHP line the VM already runs
doas update.sh wp 7.2-php8.5-apache       # PHP 8.4 -> 8.5: test the site's plugins first
doas update.sh crowdsec v1.8.3
```

**PHP 8.4 leaves active support on 31 December 2026** and gets security fixes
only until the end of 2028. WordPress documents full support for PHP 8.5, and
WASP's own code runs clean on it. A site with old or abandoned plugins is the
one to try on a copy first: `wp-plugins.sh` lists them.

**Trivy** needs nothing: the upgrade records 10.36's version and its anchor,
and the next `update.sh` run replaces a Trivy that WASP installed through the
same verified download (checksums file checked against the anchor, binary
against the checksums file). A refresh that cannot finish keeps the working
copy. A Trivy from apk is left to apk.

## Rotating credentials

The incident playbook says to rotate everything after a compromise. This does it, across every place each secret is stored — a database password lives in the container environment *and* the MariaDB grant, and missing one copy means either a broken site or a credential the attacker still holds.

```sh
wp-rotate-secrets.sh status           # what can be rotated, and the right order
wp-rotate-secrets.sh salts            # instant, logs everyone out (stolen cookies die)
wp-rotate-secrets.sh db               # kept in sync across env + MariaDB, verified, rolls back on failure
wp-rotate-secrets.sh smtp           # prompts; after you change it at the relay
wp-rotate-secrets.sh all              # salts + db
```

`wp-rotate-secrets.sh` changes MariaDB first, then the environment, then restarts WordPress — an order that keeps the site serving throughout, because MySQL doesn't drop the live connection when the password changes. It verifies the new password authenticates *before* committing and restores the old one if it doesn't.

**It will not rotate the age backup key**, and says so loudly: every existing backup was encrypted to the current key, so a new one makes your whole history unreadable. That needs a re-encryption workflow, not a rotation.

## When a blocker no longer applies

A PRODUCTION-BLOCKER is written when a fail-closed control does not pass at
install, and `validate-wordpress.sh --check` reports CRITICAL while the marker
exists. Blockers are not re-tested on their own, so once you fix the underlying
condition the marker keeps reporting it.

```sh
doas wasp-triage.sh --recheck-blockers
```

That re-tests each recorded blocker against the running system, clears the ones
genuinely resolved, keeps the ones that are not, and removes the marker only
when the file is empty. It is on the Testing menu, and `--check` names it in its
own output.

This exists because a stale blocker is as damaging as a missing one. Seen on a
real VM: full validation passed 53 of 53 with MFA enforced and active, while
`--check` still reported CRITICAL from a blocker written before the plugin was
installed by hand. A marker that cries wolf trains an operator to read past the
one thing designed to be unmissable.

## SHA256 Digest Pinning

Always on at install.

- Digests are resolved with **Skopeo** (`skopeo inspect docker://...`), which asks the registry's manifest endpoint directly — a few KB, no image pulled just to check. The result is validated as a single well-formed `sha256:` line (preferring Skopeo's own `--format`, falling back to `jq`, with a raw grep kept only as a last resort for very old Skopeo builds) before it's trusted — an earlier version could return every layer digest alongside the manifest digest, which silently broke both pinning and `update.sh check`.
- A `podman pull` still happens, but only once, against the exact `repo@sha256:<digest>` reference that's actually going to run.
- The currently-pinned tag + digest per component is tracked in `/etc/wp-install/pinned.env`, written atomically (temp file + rename) and re-validated every time it's sourced back in — `update.sh` treats it as the single source of truth.
- `update.sh digest-check` finds and offers to move to a newer digest published under the *same* tag — the case a plain version comparison would never catch (e.g. a same-version security rebuild).
- If Skopeo is unavailable or a lookup fails, pinning falls back to the older pull-then-inspect method automatically for that one image; if that fails too, the install stops.

---

## Day-2 Operations

### `update.sh`

```
update.sh [check|status|os|wp [VER]|db [VER]|crowdsec [VER]|digest-check|all|trivy]
```

Aliases: `cs` for `crowdsec`, `digest` or `pin` for `digest-check`, `scan` for `trivy`.

- **Image manifests in Docker Schema 1 are refused** (10.50, CVE-2026-111361: their digest comes from an unverified signature header, so a registry could serve other layers under a trusted digest). Every image WASP runs is Schema 2 or OCI; a Schema 1 answer stops the update, and the install, with nothing pulled, and is never a tag-only fallback.
- **`check` / `status` / *(no args)*** — read-only. Skopeo manifest queries only, no pulls, no prompts. Shows what's running, what's pinned, and whether the registry has anything newer.
- **`os`** — Alpine `apk upgrade`.
- **`wp [VER]`** — pulls the new WordPress image, boots it as a throwaway `wordpress-candidate` on `127.0.0.1:18080` with a read-only mount of production's files, connected to the *live* production database only through a temporary SELECT-only account bound to the candidate's own address (made for the run, proven from inside the candidate to read and be refused a write, dropped on every way out; see [Self-Test](backup.md#self-test-proving-the-guarantees-hold) and [Known Limitations](limits-and-questions.md#known-limitations)) — it can read production data but cannot change it — and health-checks it there. If the account cannot be made, bound or proven, or the docroot holds production's login, the update stops with production untouched. Production is only stopped and swapped over once the candidate proves out — if it doesn't, production was never touched. The candidate's `wp-config.php` is a copy with the values of keys, salts, tokens and licences replaced (10.74).
- **`wp [VER] --isolated`** (10.74) — the candidate gets nothing of production's but its content: a copy of the database in a throwaway MariaDB, masked by the same rules as the view, the unmasked copy dropped before the candidate starts; an internal network, proven from inside to reach neither production's database nor the proxy nor the internet; the *new* image's WordPress files; `wp-content` read-only. WordPress's own upgrade (`wp_upgrade`) then runs on the copy: the schema version must be the new one's, and the front page is asked for again. A plugin that dies in it is named. Refused beforehand without three times the database plus 700 MB of disk, or 600 MB of memory. **`--rehearse`** does all of it and stops before the switch, also for the version already running. Each result is an event (`update.candidate`, `mode=view` or `mode=isolated`). Nothing is kept, also on failure; `candidate-sweep` removes what a killed update left. Not covered: what a page builder does after a click, and plugins' own upgrades that wait for an administrator's visit.
- **`db [VER]`** — takes a verified `mariadb-dump` backup (own exit status checked, completion marker confirmed, gzip integrity-checked), snapshots the data directory at the filesystem level, stops WordPress, stops MariaDB cleanly (verified stopped, not just renamed), swaps the image, checks `mariadb-upgrade`'s own exit status, re-verifies with a credentialed query + InnoDB check, restarts WordPress and confirms *it* can use the new database too — and only then discards the pre-update container and snapshot.
- **`crowdsec [VER]`** (alias `cs`) — same stop → verify-stopped → swap pattern; confirms LAPI comes back up and restarts the firewall bouncer.
- **`digest-check`** (aliases `digest`, `pin`) — refreshes any component whose tag was rebuilt under the same version (e.g. a same-version security rebuild). Runs all three components regardless of an earlier one failing, and prints a per-component OK/FAILED summary.
- **`all`** — runs everything above in sequence; each step still asks before making a change; same per-component summary behavior as `digest-check`.
- **`trivy`** (alias `scan`) — CVE-scans whatever images are actually running right now.

Every state-changing subcommand takes an exclusive lock at `/run/lock/wordpress-update.lock` (stale-PID-aware) so two invocations can never race each other. Read-only subcommands (`check`/`status`/`trivy`) stay lock-free and are safe to run anytime, including mid-update.

### `wp-hardening.sh`

```
wp-hardening.sh [status|enable <feature>|disable <feature>|restart-wp|trivy-scan|lynis]
```

Features: `8g`, `xmlrpc`, `uploads-php`, `debug`. Can be run remotely from the Proxmox host itself:

```bash
qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status
```

### `validate-wordpress.sh`

```
validate-wordpress.sh                    # run everything
validate-wordpress.sh --section web      # just one section (-s)
validate-wordpress.sh --list             # list section names (-l)
validate-wordpress.sh --quiet            # only print failures/warnings (-q)
validate-wordpress.sh --quick            # skip slow checks (network, backups)
validate-wordpress.sh --help             # usage (-h)
```

Also installed as `wp-validate`. Sections: `containers`, `database`, `web`, `security`, `updates`, `logs`, `backups`. Runs live functional tests — real HTTP fetches, a real DB query through WordPress's own credentials, a real gzip integrity check on the newest backup, a live Skopeo digest resolution, an end-to-end test of the custom login slug (including checking that the default path 403s and that the mu-plugin is present and parses), a direct check that the nftables input chain carries the container-DNS accept rules — rather than just checking that containers are in state "running." Every failure prints a concrete, copy-paste remediation command, and separates **FAIL** (something is broken) from **WARN** (works now, will bite you later). Exit codes: `0` = all passed, `1` = one or more failures, `2` = warnings only, no failures.

### `wp-geoip-setup.sh`

Rerunnable and idempotent. If GeoIP setup fails at install time (bad MaxMind credentials, a transient network blip), fix `/etc/wp-install/vars.sh` and re-run this one script — no reboot, no re-running the whole installer.

### `wp-db-backup.sh`

```
wp-db-backup.sh
```

Called nightly by cron (02:00 UTC); safe to run by hand too. Writes a raw `.sql` dump first — so `mariadb-dump`'s own exit code is what gets checked, not gzip's — confirms the dump actually reached its own `Dump completed` marker, gzips and `gzip -t` verifies the resulting archive, and only *then* rotates backups older than 7 days. A failed run leaves yesterday's good backup untouched and logs the failure via `logger -t wp-db-backup`. Dumps include `--routines --events --triggers --single-transaction`, so stored procedures, triggers, and scheduled events survive a restore, not just table data.

### `wp-health-check.sh` / `mariadb-health-check.sh`

```
wp-health-check.sh [container] [port]
mariadb-health-check.sh [container]
```

The same real functional checks that gate every install-time wait loop and every `update.sh` rollback decision, exposed as standalone scripts you can run by hand. `wp-health-check.sh` checks HTTP response (an explicit `200`/`301`/`302` allow-list, pinned to this server's own first response), PHP execution inside the container, MariaDB DNS resolution, and a real WordPress-credentialed `SELECT 1`. `mariadb-health-check.sh` checks a root ping, a root `SELECT 1`, the exact WordPress-credentialed query, and InnoDB initialization.

---
