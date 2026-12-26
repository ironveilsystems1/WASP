# Known limitations, questions, troubleshooting

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Known Limitations

**Nobody outside the project has audited WASP.** It has been reviewed many times by the people who build it, with AI tools, and from written comments readers sent in, and it has been corrected by what went wrong on real sites. That is not an independent security audit, and does not replace one. [For an outside security review](../AUDIT.md) says where a reviewer should start. Before you point it at a client's production site, here is what's already solid, what's a deliberate tradeoff rather than an oversight, and what genuinely isn't addressed yet. **`TODO.md`** tracks the currently-open items in more detail, including why each is deferred rather than dropped.

**On plugin updates being reported rather than applied automatically.** `wp-plugins.sh` deliberately reports and stops. Auto-updating plugins unattended looks like the safer default and mostly isn't: roughly 46% of disclosed plugin vulnerabilities had no patch available at disclosure, so blanket updating can't close that window anyway; plugin auto-update has itself been the delivery mechanism in real supply-chain incidents, where legitimate directory plugins pushed malicious updates to sites that trusted them; and an unattended update that breaks a live site breaks it with nobody watching. The same reasoning is already applied one layer down — the container-image cron runs `podman auto-update --dry-run`, never an actual unattended swap. Visibility plus a human decision is the intended posture, not an unfinished feature.

**Already addressed**
- WordPress updates use a candidate/cutover pattern — a freshly pulled image is booted read-only against production's real data and database on a loopback-only port and health-checked *before* production is touched, closing what used to be a guaranteed port-80 collision on every `update.sh wp`.
- MariaDB updates verify the pre-update dump itself (own exit status, a completion-marker check, and a `gzip -t` integrity check — not a piped `gzip`'s exit code), take a filesystem-level snapshot of the data directory before anything is touched, check `mariadb-upgrade`'s own exit status, and re-verify that WordPress itself can use the new database — not just that MariaDB is healthy — before the rollback path is ever discarded.
- Container rename/rollback failures are no longer swallowed — every rename/start in the update path is checked, and a failed rollback prints an explicit "ROLLBACK FAILED" with manual-recovery commands instead of silently claiming success.
- `update.sh all` and `update.sh digest-check` run every component regardless of an earlier failure and print a per-component summary, instead of silently stopping partway through.
- A dedicated non-root SSH account exists; root SSH login is disabled unconditionally in the normal path, with a `wheel`+`doas` admin account instead.
- Update operations are serialized behind an exclusive lock, and both MariaDB and CrowdSec are fully stopped — and verified stopped — before a replacement container is started against the same data/state.
- The static `--add-host mariadb:...` entry that used to coexist with (and could shadow) DNS-based resolution has been removed entirely; MariaDB discovery is DNS-only now, backed by an explicit `--network-alias`.
- Secrets no longer land in cron lines or process arguments: MaxMind credentials go through a `--netrc-file`, and every value written into a sourced shell file (`vars.sh`) is single-quote-escaped rather than interpolated raw.
- `/etc/wp-install/pinned.env` is written atomically (temp file + rename) and every value is re-validated after being sourced back in.
- The Trivy fallback installer is fetched from a specific, audited commit hash rather than a mutable branch, and a scanner failure is now reported distinctly from an actual CVE finding via Trivy's own exit-code convention.
- The WordPress HTTP health check now allow-lists only `200`/`301`/`302`, pins to this server's own first response instead of following an offsite redirect, and times out instead of hanging indefinitely.
- The custom `/wp-admin` login slug is a real boundary now, not a cosmetic one — the default `/wp-login.php` is blocked server-side unless the request came through the slug's rewrite, and a must-use plugin keeps WordPress's own generated login links pointed at the slug.
- Logs (Apache, CrowdSec, and the installer's own) are rotated hourly with a real, enforced size cap; Podman's own container log files are separately capped.
- A host firewall rule that silently dropped every container-to-container DNS lookup — the exact cause of a real "mariadb hostname does not resolve" install failure — has been fixed, and the generated nftables ruleset is syntax-checked before it's ever loaded.
- Digest resolution via Skopeo is validated as a single well-formed digest before use (a previous version could return every layer digest alongside the manifest digest and silently break both pinning and `update.sh check`).
- **CrowdSec bans behind a reverse proxy are enforced where the packets are, not where the log is.** The local bouncer bans the real client address at a firewall no packet from that address passes through: the decision is written, nftables holds it, the console shows a remediation component, and the attacker is unaffected. Worse, the installer used to *require* that bouncer — insisting on the one configuration that cannot work behind a proxy and reading its presence as proof. Enforcement is now chosen at install (`upstream`, `detect-only`, `local`), the production gate asks whether enforcement exists on this traffic path rather than whether a local service is running, and `cs-doctor` checks whether a local ban can match real traffic at all. See [Behind a reverse proxy](reverse-proxy.md#behind-a-reverse-proxy).
- **The trusted proxy (`RemoteIPInternalProxy`) cannot be widened to a range.** A CIDR lets any host inside it forge the client address in `X-Forwarded-For` — the address CrowdSec bans, wp-admin allows, and the login guard counts against. Refused by `install.sh` before the build starts, asserted again at both places that write the directive, and held in the source tree by `check-trusted-proxy.py`.

**Deliberate design tradeoffs (documented, not defects)**
- A HIGH/CRITICAL finding with a fix can be accepted by the operator, in writing and with an expiry, so an accepted risk does not block a wanted update. A scan that did not complete cannot: the update is refused.
- **The WordPress update candidate sees a filtered view of the production database (10.57).** What it gets:
  - **Write isolation, and it fails closed.** A temporary **SELECT-only** account, bound to the candidate's own address on the internal `wp-db` network, made for the run. Before the candidate is checked, its own PHP proves the account can read and is refused a write, and production's container proves the same login is refused from anywhere else. The candidate's login is in its own 0600 env file, never on a command line; production's login is in neither, and the docroot it mounts is checked for it (a `wp-config.php` with its own login, the password in any file) before it starts. The account is dropped on every way out, Ctrl-C and `kill` included, and the drop is confirmed; if it cannot be, the run exits 5 and sends an event. A run killed outright cannot clean up; the next run, and a daily sweep, remove what it left. If the account cannot be made, bound or proven, the update stops with production untouched. Production's login is used only with `--candidate-production-login` on that run's command line, confirmed at a terminal.
  - Besides that: a read-only docroot, its own log directory, a staging environment type, outbound HTTP blocked, file changes and auto-updates disabled.
  - **Filtered by name, not isolated.** Password hashes, sessions, form entries, orders and options named like secrets are left out. A secret under an innocent name is still readable, and so is the docroot it mounts (with the salts in `wp-config.php`), and it has the same outbound path production has.
  - **Not migration testing.** A read-only candidate proves the new image boots and reads this database, not that a schema upgrade will succeed; that is `wasp-selftest.sh restore-test`'s job.
  - A fully isolated candidate (a temporary MariaDB with a restored dump) would close both, at double the disk and minutes per gigabyte on every image update. It is a documented cost/benefit call, and an opt-in mode for clients who need it is an open item (`TODO.md`).

**Not yet addressed**
- The host's outbound (egress) policy is open **by default** — restriction is an install-time opt-in (`RESTRICT_EGRESS=1`, see [Outbound Firewall](network-planning.md#outbound-firewall-optional-host-service-layer)). Unrestricted, only the hypervisor management plane and `wp-db`'s `--internal` boundary limit what the VM itself can initiate outbound. Restricted, 443 must stay open, so it removes the easy channels rather than containing a determined attacker.
- `cscli` takes the CrowdSec enrolment key only as an argument. Since 10.58 the installer hides processes from other accounts while it runs (`hidepid=2`, checked first; the key is not used if that fails). Typing a key by hand has no such cover: use `cscli console enroll --quick`, which needs none.
- **"Verified" backups mean structurally verified unless you run the drill.** `wp-db-backup.sh`'s checks (dump exit status, completion marker, `gzip -t`) confirm the archive is a complete, uncorrupted `mariadb-dump` output — they do not, on their own, prove it restores. Two things now do: `wasp-selftest.sh restore-test` restores the *local* backup into a disposable MariaDB, and `wasp-offsite-backup.sh remote-restore-drill` pulls the real *remote* encrypted object, decrypts it with the recovery key, restores it, and records the RTO. Neither runs automatically — recovery is proven only when you run the drill, and the drill is the difference between believing the backups work and knowing it.
- No mandatory gate requires a recent, verified off-VM backup before `update.sh db` performs a major MariaDB upgrade. The local pre-update backup and filesystem snapshot (see above) protect against a bad upgrade; they don't protect against losing the VM itself mid-upgrade.
- The Trivy fallback (used if Trivy isn't already packaged) no longer runs an upstream install script at all. It fetches the release's `checksums.txt`, verifies **that file** against a SHA-256 recorded in this repository out of band, then fetches the binary and verifies it against the now-trusted checksums. A poisoned mirror has to match a hash held here, which it cannot without compromising the repository — at which point an attacker has easier options than a Trivy build. Every failure in that chain refuses to install rather than falling back.
- **Known flaws in the VM itself are found only once Alpine has a fix** (`wasp-host-scan.sh`, 10.59). Alpine publishes an advisory with the fixed package, and few for its kernel, so for the kernel the check is that the newest is installed and running, and that its version carries the fixes for a short list of flaws WASP follows ([Advisories](../ADVISORIES.md)). A kernel flaw on nobody's list yet is not found. The Proxmox host is outside WASP altogether.
- The remaining gap is the `apk` path: when Trivy comes from Alpine's edge/testing repository it is verified by apk's own signing, not by the anchor above. A distribution package built from a poisoned upstream would carry the same code, which is why the version denylist is checked *after* installation regardless of how Trivy arrived.
- **A WASP VM cannot prove that upstream enforcement is working.** In `upstream` mode `cs-doctor` confirms a decision reaches the central LAPI, and that is the end of what this VM can see. Whether the decision becomes a dropped packet depends on that host's bouncer, which is verified on that host — `cscli bouncers list` needs a recent Last API pull, and a row with those fields blank has never authenticated. Nothing here can check it for you, and a green `cs-doctor` on ten tenants says nothing about whether the proxy in front of them is enforcing.
- **Release signing exists, but only a signed build actually uses it.** Signed releases carry `MANIFEST.sha256` and a minisign signature, and `install.sh` verifies every payload file against them (see [Verifying what you run](install.md#verifying-what-you-run)); an unverified install is refused outright. What remains true is that a *development checkout* — a git clone or an unsigned tarball — has no manifest to verify against, so it falls back to the group/world-writable check and commit pinning. Build or download a signed release for anything a client depends on.

---

## FAQ

**Does this work on a non-Proxmox hypervisor?**
No — it's built directly on `qm`, `pvesm`, and `pvesh`.

**Is CrowdSec optional?**
No, the engine is always installed. Only Console *enrolment* (the key prompt) is optional.

**Can I skip GeoIP or digest pinning?**
GeoIP, yes: it is asked. Digest pinning, no.

**Can I install without the Squid proxy, or with a `standard` or `lab` profile?**
No to both, since 10.58. See [One set of guarantees](install.md#one-set-of-guarantees).

**Can I run more than one WordPress site per VM?**
Not by design — it's one install per VM, which is what keeps the network-segmentation and capability model simple and auditable.

**How do I resize the VM after it's created?**
Use normal Proxmox tooling (`qm set`, disk resize). The script's `CORES`/`RAM`/`DISK` variables only control the *initial* size.

**Can I point this at an Alpine VM I already have?**
No — the script builds the VM from a freshly downloaded Alpine cloud image and owns the whole disk-injection process.

---

## Troubleshooting

- **During first boot:** `qm terminal <VMID>`, then `tail -800 /var/log/wp-install.log`.
- **Container status/logs:** `podman ps`, `podman logs wordpress`, `podman logs mariadb`, `podman logs crowdsec`.
- **Something's broken and you don't know where to start:** `validate-wordpress.sh` (or `wp-validate`) for a full sweep, or `--section <name>` to isolate one area — every failure line comes with a copy-paste fix.
- **Security feature status:** `wp-hardening.sh status`.
- **"mariadb hostname does not resolve" / Aardvark DNS errors in the install log:** `nft list chain inet filter input | grep 'dport 53'` — if that's empty, the host firewall predates the fix that permits container-to-gateway DNS; re-provision, or add the accept rules by hand (`validate-wordpress.sh --section security` checks this directly).
- **GeoIP failed:** fix `/etc/wp-install/vars.sh`, re-run `/usr/local/bin/wp-geoip-setup.sh`, check `/var/log/wp-geoip.log`.
- **Digest pinning partially failed:** check `/var/log/wp-digest-pinning.log` for the real pull/inspect error behind any component that fell back to tag-only.
- **An `update.sh` run seems stuck:** check for a stale lock at `/run/lock/wordpress-update.lock` — it's cleared automatically if the holding PID is dead, or remove it by hand if you're certain nothing is running.
- **A `db` update rolled back:** the update log names the exact health gate that failed. `/home/wpuser/wp/mysql-preupdate-snapshot` and a timestamped `*.failed-*` directory may still be present alongside it if a rollback didn't fully clean up — inspect before deleting anything.

---
