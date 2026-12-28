# 10. What protects the site

<!-- diagram:request -->
<img src="../../docs/diagrams/request.svg" alt="What a request passes through. The firewall drops what it can before anything runs. The visitor&#x27;s real address is restored, and known attacks are refused. An attack inside a form is refused before WordPress starts. Only now does WordPress run. A sign-in meets the lockout, then two-factor. Failures reach CrowdSec, and it bans the address. From then on the attacker costs nothing." width="100%">

<details><summary>The same in words</summary>

1. The firewall drops what it can before anything runs.
2. The visitor's real address is restored, and known attacks are refused.
3. An attack inside a form is refused before WordPress starts.
4. Only now does WordPress run.
5. A sign-in meets the lockout, then two-factor.
6. Failures reach CrowdSec, and it bans the address.
7. From then on the attacker costs nothing.

</details>
<!-- /diagram -->

From the outside in. Each layer assumes the one before it has failed.

| Layer | What it stops | See it, or change it |
|---|---|---|
| Firewall | Everything not needed. Only the site and SSH answer | `doas wp-hardening.sh web-list` |
| CrowdSec | Addresses that attack: scanners, password guessers | `doas wp-hardening.sh cs-doctor` |
| Country filter *(optional)* | Whole countries | `doas wp-hardening.sh geoip-test <address>` |
| 8G rules | Known attack patterns in addresses | `doas wp-hardening.sh status` |
| Code lock *(optional)* | A hacked plugin changing other plugins, themes or WordPress | `doas wasp-code-lock.sh status` |
| AppSec *(optional)* | Attacks inside forms and requests | `doas wasp-appsec.sh status` |
| wp-admin rule | Anyone not on your networks | `doas wp-hardening.sh admin-rule` |
| Hidden login, lockouts, two-factor | Stolen and guessed passwords | chapter 6 |
| No plugin installs from wp-admin | A stolen session becoming code | chapter 7 |
| No PHP in uploads | An uploaded "picture" that is a program | always on |
| No system commands from PHP | The first thing most webshells do | `doas wp-hardening.sh status` |
| Squid | Data leaving, and a second stage arriving | `doas wasp-egress.sh status` |
| Containers | Reaching the VM from WordPress | always on |
| Database with no way out | Reaching the database, or out of it | always on |

## Squid: the one to understand

Every other layer makes it harder to get in. This one decides what someone who *is* in
can do. The site can reach WordPress.org, what WASP needs, and what you added. Nothing
else, by name or by number, and the firewall stops anything that tries to go around.

<!-- diagram:egress -->
<img src="../../docs/diagrams/egress.svg" alt="What may leave. Code that ignores the proxy is stopped by the firewall. Everything else has to ask Squid. What is never allowed is checked first, so no later rule can undo it. On the list: it goes through. Not on it: refused, and written down for you to look at. Mail goes to your mail server&#x27;s address, and no other. The database cannot reach anything." width="100%">

<details><summary>The same in words</summary>

1. Code that ignores the proxy is stopped by the firewall.
2. Everything else has to ask Squid.
3. What is never allowed is checked first, so no later rule can undo it.
4. On the list: it goes through.
5. Not on it: refused, and written down for you to look at.
6. Mail goes to your mail server's address, and no other.
7. The database cannot reach anything.

</details>
<!-- /diagram -->

It is on in every VM and there is no switch. Prove it whenever you like:

```sh
doas wasp-egress.sh test
```

Mail is the one other way out, to your mail server's address only.

## Turning something off for a while

Some plugins need something that is blocked. Open one thing, write down why, and close
it.

```sh
doas wp-hardening.sh status
doas wp-hardening.sh disable <feature>
doas wp-hardening.sh enable <feature>
```

Letting PHP run in uploads closes by itself after an hour. The others stay as you leave
them, and each change is recorded.

More: [Egress](../reference/egress.md), [CrowdSec and
AppSec](../reference/crowdsec.md), [the security model](../reference/commands-and-files.md#security-model).
