# 4. The first hour

In this order. If you are moving a site in, read chapter 5 first: an import replaces
step 1.

**1. Set up WordPress.** Go to `https://<your-domain>/wp-admin/install.php`. This page
is always at that address, whatever your slug is. Choose a user name that is not
`admin`, and let WordPress make the password.

**2. Sign in at your own address.** `https://<your-domain>/<slug>`. The usual
`/wp-login.php` now says 403, which is right.

**3. Set up two-factor.** The plugin installs itself within ten minutes of step 1. In
wp-admin go to *Users, Profile, Two-Factor Options*, add an authenticator app, and
**print the backup codes**. After the days you chose, an administrator without it is
kept out.

**4. Point your proxy at the VM.** `http://<VM-address>:80`, with your certificate. Chapter 9
has the settings.
Then see that real visitors' addresses come through, not the proxy's:

```sh
doas wp-hardening.sh proxy-check
```

**5. See that mail arrives.** Look in the inbox, not at the message on screen.

```sh
doas wp-mail.sh test <you@example.com>
doas wasp-alerts.sh test
```

**6. Take a backup, and restore it.** The second half is the one people skip.

```sh
doas wp-db-backup.sh
doas wasp-selftest.sh restore-test
```

**7. Prove the site cannot phone home.**

```sh
doas wasp-egress.sh test
```

**8. Get an outside eye.** Something not on this server has to notice if it goes down.
Make a check at a service such as healthchecks.io and give its address to the VM:

```sh
doas wp-notify.sh --heartbeat-url <address>
```

**9. Run the whole check.**

```sh
doas validate-wordpress.sh
```

Every line that is not green comes with the command that fixes it. When it is clean,
take a Proxmox snapshot and call it *commissioned*.

`doas wasp-menu`, then *Testing*, then 1, walks you through steps 5 to 9 and counts
what passed.
