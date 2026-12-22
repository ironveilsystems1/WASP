# Email: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Outbound Email

**WordPress cannot send mail without this, and it fails silently.** The official WordPress container has no `sendmail` binary, so PHP's `mail()` has nothing to hand a message to. `wp_mail()` returns without a visible error and the admin UI reports success. Password resets, new-user notifications, comment alerts, contact-form submissions and WooCommerce receipts all vanish. The usual way people discover this is a locked-out administrator whose reset email never arrives.

The installer asks for an SMTP relay (optional — blank keeps the previous behavior). Afterwards, manage it on the VM with `wp-mail.sh`:

```sh
wp-mail.sh status                    # what's configured (password redacted)
wp-mail.sh test you@example.com      # send a real message, report the result
wp-mail.sh setup                     # (re)configure interactively
wp-mail.sh doctor                    # DNS, port reachability, mount, mu-plugin
wp-mail.sh log                       # recent wp_mail failures
```

`setup` records the new relay's host and re-pins the firewall to it. Until 10.27 it changed the settings and left the firewall on the old relay, so mail to a new relay was dropped.

**Use a dedicated mailbox or app password for each site.** The credential is stored on the VM, so if the site is ever compromised you want to revoke exactly one credential without disturbing anything else that sends mail.

How it's handled:

| | |
|---|---|
| **Credential location** | `/home/wpuser/wp/secrets/smtp.ini`, mode `0440` `root:www-data`, directory `0750`, mounted **read-only** at `/var/www/private/` — outside the web root, so no URL maps to it even if PHP execution breaks. Not a container env var either, since `podman inspect` prints those. |
| **Transport** | A mu-plugin (`01-wpvm-smtp.php`) hooking `phpmailer_init`. WordPress bundles PHPMailer with SMTP support, so no third-party plugin is needed. mu-plugins can't be deactivated from wp-admin and survive core updates. |
| **Format** | **INI, not PHP.** The config was previously a `.php` file returning an array — meaning the credentials file was *code*: it got `include()`d, so a flaw in the escaping that wrote it, or any future write access, became code execution rather than a bad password. INI is data; the worst a malformed value can do is fail to parse. The password is base64-encoded so quotes, semicolons and `=` cannot interact with INI parsing — encoding for robustness, **not** secrecy. |
| **TLS** | Certificate verification stays on and is not exposed as a toggle. The usual reason to disable it is a self-signed cert, and accepting those hands the relay password to anyone on-path. |
| **Timeout** | 10s, not PHPMailer's 300s default — otherwise an unreachable relay hangs user-visible requests like registration for five minutes each. |
| **From address** | Set explicitly, including the envelope sender. WordPress otherwise sends as `wordpress@<domain>`, which is usually not SPF-authorized — and under a DMARC policy of `quarantine`/`reject` that means silent non-delivery, the same invisible failure again. |
| **Rate limit** | nftables caps outbound submission at 30 new connections/hour (burst 10), logging `nft-smtp-ratelimit`. A compromised site spamming through an authenticated relay damages your sending domain's reputation, and that outlasts the compromise. Enforced at the packet layer because the application layer is what the attacker already controls. |

One honest limitation: the rate limit bounds *connections*, not messages — one SMTP connection can carry many recipients. It's a meaningful throttle and a good tripwire, not a hard per-message cap. Pair it with a per-account sending limit on the relay.

**Changing the relay password.** Change it at the relay first, then run `doas wp-rotate-secrets.sh smtp`. It prompts for the password twice, stores it, and reads it back before claiming success. Run `wp-mail.sh test` afterwards: the relay is the only judge of a password. Through 10.15 this command printed ✔ and changed nothing. That left the site on the old password, failing every login until the relay's brute-force guard banned the sending address, and **every site behind that address** lost mail. `wp-mail.sh setup` re-enters everything and has always worked.

### The site's mail through the client's own server

**Two paths, decided per message.** The relay given at install is the **operator's**: WASP's security alerts, lockout notices, backup and heartbeat mail always go through it, so a client changing their mailbox can never silence an alert. The site's **own** mail is everything else WordPress sends: contact forms (MetForm, Contact Form 7, WPForms, Elementor, WASP's own handler), password resets, notifications. It goes through the relay too, until `wp-mail.sh client setup` gives it the client's own server. Then enquiries come from the client's mailbox, land in their inbox as their own mail, and pass their filters.

| Message | Path |
|---|---|
| WASP security alerts (`X-WASP-Alert`), lockout notices (`X-WASP-Mail: operator`), `wp-mail.sh test` | Operator relay, always |
| Host-side mail: backups, heartbeat, malware and vulnerability reports | Operator relay, always (sent from the host, not WordPress) |
| Everything else WordPress sends | The client's server when set up, otherwise the relay |

```sh
wp-mail.sh client                        # where the site's mail goes, secret expiry, recent failures
wp-mail.sh client setup                  # Microsoft 365 (Graph) or SMTP
wp-mail.sh client test office@client.com
wp-mail.sh client off                    # back to the relay; the old settings kept beside it
```

The settings live in `/home/wpuser/wp/secrets/client-mail.ini`, `0440` `root:www-data`, beside the relay's and read the same way: data, not code, the secret base64-encoded for parsing, not secrecy. Menu: Diagnostics, 13 to 15.

**Two transports.**

| | Microsoft 365 (`m365`) | SMTP (`smtp`) |
|---|---|---|
| For | Microsoft 365 | Google Workspace (app password), other hosts; Microsoft 365 while its tenant allows SMTP AUTH |
| How | Microsoft Graph `sendMail`, signed in as an app the client's tenant registered (client credentials) | Authenticated submission on 587 (STARTTLS) or 465 (TLS). Port 25 is refused: it is server-to-server delivery, not submission |
| Leaves through | HTTPS through the egress proxy, to `login.microsoftonline.com` and `graph.microsoft.com`; `client setup` adds them with `wasp-egress.sh reconcile` | The SMTP firewall pin; `client setup` re-pins it to cover the relay and the client's server |
| Credential | Tenant, application ID, a client secret (up to 24 months) | Mailbox and password or app password |

**Why Graph for Microsoft 365.** Microsoft turns password-based SMTP AUTH off by default at the end of December 2026 and will set a date in 2027 for removing it altogether ([MC786329](https://mc.merill.net/message/MC786329)). Graph does not use it, needs no SMTP egress, and its sending addresses never drift out of the firewall pin the way a large provider's SMTP servers do.

**When the client's path fails** (an expired secret, a changed password, Microsoft refusing, a message over Graph's 4 MB request limit), the same message goes through the operator relay instead, From the relay's address, Reply-To still the visitor. `wp_mail()` still succeeds, so the form shows no error and the visitor does not resubmit. The reason is logged; `wp-mail.sh client` lists recent ones and `validate-wordpress.sh` warns. An expired secret is flagged 30 days ahead.

#### Microsoft 365 for the site's mail

The client's Microsoft 365 admin does this once per site, about ten minutes. Use a dedicated mailbox such as `forms@clientdomain.com` (a shared mailbox needs no licence).

1. **Register the app.** Microsoft Entra admin center, App registrations, New registration: name it `<site> website mail`, single tenant, no redirect URI. Copy the **Application (client) ID** and **Directory (tenant) ID**.
2. **Create a secret.** Certificates & secrets, New client secret, up to 24 months. Copy its **Value** (shown once) and note the expiry date.
3. **Let it send as that one mailbox, and no other.** An Entra `Mail.Send` application permission lets the app send as **every** mailbox in the tenant, so scope it in Exchange instead ([Role Based Access Control for Applications in Exchange Online](https://learn.microsoft.com/Exchange/permissions-exo/application-rbac)). The IDs come from **Enterprise applications**, not App registrations:

   ```powershell
   Connect-ExchangeOnline
   New-ServicePrincipal -AppId <Application ID> -ObjectId <Enterprise application Object ID> -DisplayName "<site> website mail"
   New-ManagementScope -Name "<site> website mail" -RecipientRestrictionFilter "PrimarySmtpAddress -eq 'forms@clientdomain.com'"
   New-ManagementRoleAssignment -App <Application ID> -Role "Application Mail.Send" -CustomResourceScope "<site> website mail"
   Test-ServicePrincipalAuthorization -Identity "<site> website mail" -Resource forms@clientdomain.com
   ```

   `InScope` should be `True` for that mailbox and `False` for any other. Do **not** also grant `Mail.Send` under API permissions: Microsoft adds the two together, and the tenant-wide grant undoes the scope. A new assignment can take 30 minutes to 2 hours to apply to live traffic.
4. **On the VM:** `doas wp-mail.sh client setup`, choose 1, enter the tenant, application ID, secret value, its expiry and the mailbox; then `doas wp-mail.sh client test <an address at the client>`. A copy in the mailbox's Sent Items confirms Microsoft sent it.

**Google Workspace:** turn on 2-Step Verification for a dedicated mailbox, create an app password, then `client setup`, choose 2: `smtp.gmail.com`, `587`, the mailbox and the app password. Google's servers change addresses; if the firewall pin drifts, the relay takes the mail until `doas wp-hardening.sh smtp-repin` runs.

**Imported sites bring their own mail plugin.** FluentSMTP, WP Mail SMTP, Post SMTP and the like replace WordPress's mailer with their **own** stored relay and password. An imported copy still points at the old host. WASP's firewall only allows the configured relay, so every send fails with `Could not connect to SMTP host`, and the message names WASP's relay because that is what the test prints. `wp-mail.sh doctor` lists any such active plugin (`overrides :`), and a failed `wp-mail.sh test` names it. Deactivate and delete it: WASP's mu-plugin does the job, and the plugin is holding the old host's password.

---
