# Signing in: protection, two-factor, lockouts

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Login Protection

The login page moves to a slug of your choosing. **The bare slug is the login URL** — `/kestrel`, not `/kestrel-login`.

```
/kestrel            -> the login page
/kestrel/foo        -> wp-admin/foo
/wp-login.php       -> 403
```

A `-login` suffix would defeat the point: anything scanning for paths matching `*login*` finds it in the same pass that finds `wp-login.php`. For the same reason the installer **rejects** slugs containing `login`, `admin`, `auth`, `signin`, `panel`, `dashboard` or `wp-` and asks again — a slug drawn from the wordlist that finds the default path hides it from nobody.



Replaces Limit Login Attempts and similar plugins, in two layers.

**Layer 1 — `02-wpvm-login-guard.php` (mu-plugin).** Progressive lockout: 5 failures in 20 minutes locks the address for 15 minutes, and each subsequent lockout doubles, capped at 24 hours. A fixed penalty is just a rate an attacker plans around — 5 guesses every quarter hour, forever. Doubling makes sustained guessing pointless while a legitimate mistyped password still costs only the base wait.

It also **removes WordPress's username-enumeration leak**: core distinguishes "Unknown username" from "the password you entered is incorrect", which confirms which accounts exist. Both now return identical text.

Tunable from `wp-config.php` without editing the file:

| Constant | Default |
|---|---|
| `WPVM_LOGIN_MAX_ATTEMPTS` | 5 |
| `WPVM_LOGIN_LOCKOUT_SECS` | 900 (15 min) |
| `WPVM_LOGIN_WINDOW_SECS` | 1200 (20 min) |
| `WPVM_LOGIN_MAX_LOCKOUT` | 86400 (24 h) |

### Not banning yourself

CrowdSec bans at **nftables**, which drops every packet from an address — SSH included. Mistype an admin password five times from your workstation and you lose access to the VM entirely, recoverable only from the Proxmox console.

The installer asks for a whitelist and pre-fills it with your reverse proxy and admin IP. **The proxy matters most**: if it's ever banned, the site goes down for every visitor simultaneously, because all traffic arrives from it.

```sh
wp-hardening.sh crowdsec-whitelist list          # whitelist + current bans
wp-hardening.sh crowdsec-whitelist add 203.0.113.4
wp-hardening.sh crowdsec-whitelist remove 203.0.113.4
doas podman exec crowdsec cscli decisions delete --ip 203.0.113.4   # unban without whitelisting
```

Written as a **postoverflow** whitelist, not a parser one. A parser-stage whitelist discards events before they reach a scenario, making whitelisted addresses completely invisible. At the postoverflow stage the alert is still raised and only the ban is suppressed — so if your own workstation is compromised and starts brute-forcing, it appears in `cscli alerts list` rather than having silent free rein. Not locking yourself out and not blinding yourself are both achievable; the parser stage would have traded the second for the first.

Prefer single addresses to ranges. Whitelisting a `/24` trusts every device on it, including the laptop that eventually gets malware.

**Layer 2 — CrowdSec.** The guard logs every outcome in a fixed format; a parser and scenario ship with the VM so CrowdSec reads them and bans the source **at nftables**. That difference matters: layer 1 still pays for a full WordPress bootstrap on every blocked attempt — PHP started, database queried, CPU spent. Under a distributed attack that cost *is* the attack. Layer 2 drops the packet before any of it happens.

```sh
doas podman exec crowdsec cscli decisions list        # who is banned
doas podman exec crowdsec cscli alerts list           # what triggered it
doas podman exec crowdsec cscli decisions delete --ip 203.0.113.4
```

**Why a mu-plugin and not a plugin:** a plugin is another update surface, another CVE surface, and can be switched off from an admin panel an intruder would reach immediately. mu-plugins can't be deactivated from wp-admin and survive core updates.

**`X-Forwarded-For` is deliberately not read in PHP.** `REMOTE_ADDR` is used, because mod_remoteip has already corrected it and only for the one proxy IP you declared trusted. Reading the header directly would accept it from anyone — letting an attacker send a fresh forged address per attempt and never accumulate a count. That's the most common way application-layer login limiters get defeated.

**On XML-RPC:** `xmlrpc.php`'s `system.multicall` allows hundreds of password attempts in a single request, which is how brute-force protection is usually bypassed. This VM blocks it in Apache already — check with `wp-hardening.sh status`.

### Two-factor authentication for administrators

The slug hides the login and the guard slows down guessing, but both still rest on a password. A phished or reused admin password defeats them — which is how most WordPress takeovers actually happen. Optionally (prompted at install), administrator accounts are **required** to have a second factor.

This uses the **Two Factor plugin maintained by the WordPress core contributors** — TOTP, backup codes, and passkeys via its WebAuthn companion — for the actual machinery, and a small WASP mu-plugin (`03-wpvm-mfa-enforce.php`) for the enforcement the plugin deliberately leaves out. Administrators (anyone with `manage_options`) must enrol; everyone else is untouched.

It is built so that **nobody is stranded**, because enforcement without a recovery path is how a lost phone becomes a rebuild. Past the grace window an unenrolled administrator hits a wall from the network, on purpose: no session, no wp-admin, no admin-ajax, no admin-post, no REST. The way back is the console:

- **A grace window.** A new or newly-promoted admin is steered to enrol with an admin notice counting down the days, not blocked on their first login. The window is set at install (default 7 days, capped at 30) and held as a constant so a compromised session cannot widen it.
- **Backup codes count as a factor.** An admin with TOTP plus printed backup codes can get back in from any device — the property that makes requiring 2FA safe. Email-as-second-factor is deliberately *not* sufficient for admins, because the email inbox is usually also the password-reset channel, which would collapse both factors into one.
- **A console recovery path.** If every factor is lost, `wasp-users.sh mfa-reset <login>` resets 2FA for that one user from the VM (below, and the support runbook). It needs root on the VM — an attacker with that already has more than a login — so it is a safe override, never a network-reachable one.

**It closes the side doors, not just the front one.** A second factor on the browser login is meaningless if an admin can authenticate through an API that skips it. XML-RPC is already blocked; the mu-plugin additionally refuses REST-API and application-password authentication for an unenrolled admin past grace, so the enforcement can't be walked around a different channel.

### Getting someone back in

`wasp-users.sh` handles "I can't get in" for any account. Before 10.33 this meant a page of wp-cli in the support runbook: user meta keys deleted by name, a different set for each case, and no way to see which case it was. Now the tool reads the account and shows what is keeping them out, then fixes that.

```sh
wasp-users.sh list                 # administrators: two-factor set up, days left, who is blocked
wasp-users.sh show bob             # one account: two-factor, sessions, any lockout and from where
wasp-users.sh password bob         # emailed reset link, a link for you to send, or a temporary password
wasp-users.sh unlock bob           # the sign-in limit's lockout, and Two Factor's wrong-code delay
wasp-users.sh mfa-grace bob [days] # time to set up two-factor, from now (default the usual window, up to 30)
wasp-users.sh mfa-reset bob        # lost device: authenticator, secret and backup codes removed, a fresh window
wasp-users.sh add jo jo@example.com [--role editor]   # a new account, and a one-time link to set its password
```

- **Name the account any way.** It can be a login, an email address or a user ID. Leave it out to pick from a list. Part of a name lists the matches rather than "not found".
- **Three ways to reset a password.**
  - The emailed link is WordPress's own, so they choose the new password.
  - A link you send them yourself is for when the email is not arriving.
  - A temporary password is shown to you once. It has no `0`, `O`, `1` or `l`, so it can be read out over the phone, and setting it signs out every session they had.
- **It finishes the job.** After a password reset it checks for anything else that would still keep them out: a lockout, which it offers to clear, or a two-factor setup time that ended, which it offers to extend. It also clears the state the Two Factor plugin leaves when it resets a password itself after too many wrong codes.
- **It asks first, for an administrator.** It shows the account and asks you to type the login back. This prompts you to confirm who is asking, since each of these is the one step between a stolen password and a working admin session. Scripts pass `--yes`.
- **A new account without a password anyone knows (10.45).** `add` makes the account — an administrator unless you give `--role` — with a random password, and shows you a one-time link for the person to set their own. It refuses a login WordPress would rewrite, a login or email already in use, and a role that does not exist, and asks you to type the login back first. The link, like the login page, answers only from the admin network.
- **It leaves a record, but not the secret.** Every change goes to syslog (`wasp-users`) and the security event log (`account.created`, `account.password_reset`, `account.unlock`, `account.mfa_grace`, `account.mfa_reset`). Neither ever holds the password or the link.

### wp-cli by hand: `wasp-wp`

For anything the tools do not cover, `wasp-wp` (10.45) is wp-cli against this site:

```sh
doas wasp-wp plugin list --fields=name,status,version
doas wasp-wp comment delete $(doas wasp-wp comment list --status=spam --format=ids) --force
doas wasp-wp search-replace http://example.com https://example.com --skip-columns=guid --dry-run
```

wp-cli is not in the WordPress image; it runs in its own container, sharing the site's network and environment, as the web server's user, with WASP's settings mounted read-only so its must-use plugins behave as they do for the site. Before 10.45 this was a podman line pasted from the support runbook into a root shell, and lost again at every `exit`. Each run is recorded in the security event log (`config.change`, `command=wp-cli`) with the command and subcommand only, never the arguments: `user create` carries a password and `db query` carries data. Updates still go through `wp-plugins.sh`, which checks and records them, and accounts through `wasp-users.sh`.

It needs root on the VM, so none of this is reachable from the network. Menu: 8, Users.

### If MFA does not install by itself

The Two Factor plugin cannot be installed during provisioning: WordPress core
has no database tables until you finish the setup wizard, so there is nothing
to install into. A scheduled hook watches for that and installs it within ten
minutes of setup completing, then clears its own production blocker.

When it does not, these answer why and fix it:

```sh
doas wasp-mfa-deferred.sh --status   # is it scheduled? is crond up? what has it logged?
doas wasp-mfa-deferred.sh --now      # force it, printing what it finds
```

Both are on the Testing menu. `wasp-mfa-deferred.sh --status` exists because the
failure mode is silence: a hook that is not scheduled, a crond that is not running, and a hook
that is simply still waiting all look identical from outside. It reports the
schedule line, whether crond is running, and the last dozen log entries, so the
three are distinguishable in one command.

`wasp-mfa-deferred.sh` now logs every run, including the waiting ones, to
`/var/log/wasp-mfa-deferred.log`. An empty log
used to be indistinguishable from cron never firing at all — which is precisely
the situation that made this necessary.

**How it composes with the rest of this section:** the slug decides *where* the login lives, the guard throttles the *password* attempt on the `authenticate` filter, and 2FA runs *after* a correct password on the login-completion flow. They are sequential stages of one login, not competitors for one hook — verified with a logic-test harness (`test/test-mfa-enforcement.php`, 21 cases) that runs in the check suite, because this exact kind of interaction is where the subtle lockout bugs live.

```sh
wp-plugins.sh install two-factor --activate   # what the installer runs for you
# then, as each admin: log in → profile → enable authenticator → PRINT backup codes
```

---

## Username privacy and slow-drip attacks

### Why enumeration matters more here

WordPress leaks usernames three ways, and most guides rate that low severity —
knowing a username still leaves the password.

On this platform it is worse, because **the login guard locks accounts by
username**. An attacker who learns a real administrator's login name can lock
that administrator out repeatedly — five wrong passwords every twenty minutes,
escalating to twenty-four hours — without going near the password. That turns a
protective control into a denial-of-service against your client, and from the
outside it is indistinguishable from a broken site.

`06-wasp-username-privacy.php` closes all three routes:

| Route | Was | Now |
|---|---|---|
| `/wp-json/wp/v2/users` | Lists every author to anyone | Requires `list_users` |
| `/?author=1` | Redirects to `/author/<username>/` | 404 |
| Login errors | "unknown username" vs "incorrect password" | One message for both |

Password-reset errors are collapsed the same way, since *"there is no account
with that address"* confirms which addresses are registered.

The REST endpoint is **restricted, not removed** — an authenticated editor
still gets it, because the block editor needs it. Breaking wp-admin to hide a
username would be a poor trade.

### Slow-drip attacks

The rate limits count within a **20-minute rolling window** that resets after
20 minutes of quiet. An attacker who stays under it is never counted:

```
4 attempts, wait 21 minutes, 4 more, indefinitely
  → 288 guesses per username per day, no lockout, ever

1 attempt per IP per hour across a 1000-host botnet
  → 24,000 guesses per day, no IP or username near a threshold
```

CrowdSec does not close this either — its scenario counts 6 failures in 10
minutes, a tighter window still. **Short windows are correct for stopping a
burst and blind to patience.**

So there is a second counter with a long window and a high threshold:

| | Fast counter | Drip counter |
|---|---|---|
| Window | 20 minutes | 24 hours |
| Threshold | 5 per username | 20 per username |
| Lockout | 15 min, escalating | 1 hour |
| Question it answers | "Is someone hammering this account now?" | "Has this account accumulated more failures in a day than any real person would?" |

They do not replace each other. **20 failures in 24 hours is deliberately
generous** — someone who has forgotten their password tries three or four
times and uses the reset link. Reaching 20 means an attack, or an integration
retrying with stale credentials, and both are worth knowing about.

The drip counter is **not reset on success**, deliberately. An attacker who
finally guesses right should not erase the thousand attempts that preceded it.

Tune per site if needed, in `wp-config.php`:

```php
define('WPVM_LOGIN_DRIP_MAX', 20);      // failures before the long lockout
define('WPVM_LOGIN_DRIP_WINDOW', 86400);
define('WPVM_LOGIN_DRIP_LOCK', 3600);
```

### What this does not solve

Credential stuffing with **valid** credentials from a breach. No rate limit
helps when the first attempt succeeds — that is what MFA is for, and why it is
enforced for administrators rather than offered.

## If you are locked out

The two commands most worth knowing before you need them. Both keep a
timestamped backup and validate before applying.

```sh
wp-hardening.sh web-list                    # who may reach ports 80/443
wp-hardening.sh web-allow 192.168.1.50      # add a direct path for yourself
wp-hardening.sh admin-rule show             # the wp-admin authorization rule
wp-hardening.sh admin-rule simple           # temporarily relax it to isolate a fault
```

**`web-allow` is the one that solves the common case.** Restricting 80/443 to the reverse proxy alone means every admin request depends on the proxy passing `X-Forwarded-For` correctly. When that breaks you get a **403 on a site that otherwise looks completely healthy** — and no obvious cause, because nothing is wrong with WordPress.

Allowing your own address to reach the VM **directly** removes that dependency entirely: a direct request has no proxy in the path, so there is nothing to substitute and nothing to get wrong. External visitors still have to come through the proxy, because their addresses are not on the list.

It edits both the input and forward rules — editing one leaves them disagreeing, and the forward rule is the one that actually decides for a published container port. It refuses to remove the proxy's own address, since that takes the site offline for everyone rather than just you.

**`admin-rule simple`** temporarily drops the fail-closed `Require not ip <proxy>` clause, to establish whether that rule is the cause of a 403. It says plainly that it restores fail-**open** behaviour and is for isolating a fault, not for living in. `admin-rule strict` puts it back.

Console access via `qm terminal <VMID>` on the Proxmox host always works — root SSH is disabled, the console is not, and that is deliberate.

## Letting an outside developer in, briefly

A web developer who needs wp-admin for a few days is a routine request with a
routinely permanent outcome: the IP goes into the allowlist, the work
finishes, and the entry stays — because removing it is a separate task nobody
is assigned and nothing reminds anyone of. Allowlists accrete, and every
stale entry is a way into wp-admin that no longer has an owner.

```sh
doas wasp-temp-access.sh grant webdev 2 203.0.113.10 198.51.100.7
doas wasp-temp-access.sh list            # what is open, and when it closes
doas wasp-temp-access.sh revoke webdev   # close it early
```

**The reverse proxy may refuse them as well.** If its settings limit wp-admin, add the
`allow` lines the command prints, and remove them when the access ends. (Until 10.60 every
grant was refused by Apache and taken back out.)

The grant and its revocation are created by the same command. The expiry is
scheduled the moment access opens and does not depend on anyone remembering.

It writes **both** admin layers, which is the part that catches people out.
Admin is gated by the IP allowlist *and* by the GeoIP country test, and those
combine rather than override (see ARCHITECTURE.md §9.1). A developer outside
your permitted country added only to the allowlist still gets a 403, and it
looks exactly like the grant failing. It also refuses windows longer than 30
days and CIDRs wider than /16, config-tests before reloading Apache, and
rolls the grant back if the public site stops answering.

An IP exemption is not a login. They still need a WordPress account, with the
least role that does the job, and if MFA is enforced it applies to them. The
expiry closes the door; it does not take back the key — delete the account
when the engagement ends.
