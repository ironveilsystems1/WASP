# 8. Email

A site sends two kinds of mail, and they need not go the same way.

- **WASP's alerts to you** go through the relay you gave the installer.
- **The site's own mail** (form enquiries, password resets, receipts) goes the same
  way unless you give the site its own server.

## Is it working?

```sh
doas wp-mail.sh doctor                     # each step, and which one fails
doas wp-mail.sh test <you@example.com>     # a real message
doas wp-mail.sh log                        # recent failures
```

| It says | It means |
|---|---|
| Timed out | The firewall does not know the mail server's address. If you changed servers, or it moved: `doas wp-hardening.sh smtp-repin` |
| Authentication failed | Wrong password, or the provider wants an *app password* |
| Sent, but nothing arrives | The provider took it and dropped it. Check spam, then the domain's SPF, DKIM and DMARC records |

`doas wp-mail.sh setup` changes the server or account.

## From the client's own address

So that enquiries come from `info@client.example`, and appear in that mailbox:

```sh
doas wp-mail.sh client setup
```

It asks whether they use Microsoft 365 (it signs in as an app allowed to send as one
mailbox, which keeps working when passwords for mail are switched off) or any other
mail server. Your alerts stay on the relay, so a problem with the client's mail cannot
silence them.

More, including the Microsoft 365 steps: [Email](../reference/email.md).
