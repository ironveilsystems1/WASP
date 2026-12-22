# 9. The reverse proxy

For Nginx Proxy Manager ("NPM") and NPMplus, the hardened version of it that we
recommend. Nearly every WASP site sits behind one. It holds the certificate, it is the
only machine visitors ever talk to, and three things about it decide whether WASP's
protections work at all.

## What has to be true

1. **The VM knows the proxy's one address.** The installer asked for it. It believes the
   visitor's address only when that machine passes it on.
2. **Visitors' own addresses reach the VM.** If they do not, lockouts hit everybody at
   once, CrowdSec sees one visitor, and the country filter sees one country.
3. **Bans happen at the proxy.** Every packet that reaches the VM comes *from the
   proxy*, so a ban on the VM's own firewall stops nobody.

```sh
doas wp-hardening.sh proxy-check     # 1 and 2: whose address does the VM see?
doas wp-hardening.sh cs-doctor       # 3: where are bans enforced, and does it work?
```

## Add the site

*Hosts, Proxy Hosts, Add*.

| Setting | Value |
|---|---|
| Domain names | The site's name, with and without `www` |
| Scheme, address, port | `http`, the VM's address, `80` |
| Certificate | Request a new one. If port 80 is blocked where you are, use the *DNS challenge* |
| Force SSL, HTTP/2 | On. Without Force SSL the login page goes round in circles |
| HSTS | On, once HTTPS works. *Subdomains* only if every subdomain has HTTPS |
| Block Common Exploits *(NPM)* | On |
| Websockets *(NPM)* | Off, unless a plugin needs them. NPMplus always has them |
| X-Frame-Options *(NPMplus)* | `upstream`: the VM decides |

That is a working site. What follows makes it a protected one.

## The advanced settings

The VM prints them with its own address, networks and login page filled in:

```sh
doas wp-hardening.sh nginx-snippet
```

**There are two parts, and the order matters.** The second uses something the first
creates. Without it nginx refuses the site's settings, and the whole site goes down.

**Part 1, once for each proxy.** A small file that counts sign-in attempts.

| | Where the file goes |
|---|---|
| NPMplus | `/opt/npmplus/custom_nginx/http_top.conf`, on its host |
| NPM | `/data/nginx/custom/http_top.conf`, inside its container |

They are not interchangeable: NPMplus never reads the other one, and does not say so.
Restart the proxy, then check that it was read. This must print a line:

```sh
docker exec npmplus nginx -T 2>/dev/null | grep 'zone=wplogin'
```

(Use `podman` in place of `docker`, or your container's own name, if yours differ.)

**Part 2, for each site.** Edit the proxy host, open the *Advanced* box (NPMplus calls it
the custom Nginx configuration), paste, save.

| It does this | Because |
|---|---|
| Keeps `admin-ajax.php` and `admin-post.php` open to all | Visitors use them: forms, page builders. Close them and the public site breaks while wp-admin looks fine |
| Lets only your networks reach wp-admin and the login page | The proxy sees the real visitor. If wp-admin is open on your VM, it is left open here too, with a note on how to close it |
| Allows six sign-in attempts a minute from one address, then answers 429 | It costs the VM nothing, and holds even if everything behind it is set up wrongly |
| Refuses anything over 64 MB | The VM does not accept it either |
| Refuses `xmlrpc.php`, `wp-config.php`, hidden files, and PHP in uploads | The VM refuses them too. Two locks that fail in different ways |

A complete example is [at the end of this chapter](#a-complete-example).

**Then test, in this order:** the login page from your own network; from a phone with
wifi off, the login page (403 if you limited it) and the site; a form; and `proxy-check`
on the VM.

### If you pasted these settings before release 10.59, replace them

Print them again and paste over the old ones, for every site. The old version could:

- **take security headers off the site's pages.** It hid the VM's and added its own, and
  NPM ignores headers added there;
- **lock everybody out of wp-admin,** where wp-admin was open;
- be refused by nginx where there was more than one allowed address;
- block pages whose address merely began like the login page's.

You have an old version if the box has lines that start `proxy_hide_header`. To see what
visitors get, from your own computer:

```sh
curl -sI https://<your-domain>/ | grep -iE 'x-frame|nosniff|referrer|content-security'
```

## Where NPM and NPMplus differ

Most guides on the internet are for NPM. NPMplus's own instructions ask you not to follow
them, and they are right: it already does much of what those guides add.

| | NPM | NPMplus |
|---|---|---|
| Sends the visitor's address to the VM | Yes, *added to* whatever the visitor claimed. The VM reads the right one | Yes, and throws away what the visitor claimed |
| `proxy_set_header` or `add_header` typed at the top of the Advanced box | **Does nothing for the site's pages.** Its own `location /` has headers of its own, and nginx then ignores yours | The same for `proxy_set_header`. It sets several security headers itself |
| Largest upload | 2,000 MB | No limit, **but CrowdSec AppSec refuses anything over 10 MB** |
| Access log for CrowdSec | Always written | **Only with `LOGROTATE=true`.** Without it CrowdSec starts happily and sees nothing |
| HTTP/3 | No | Yes. It needs UDP 443 open as well |

**A picture or video over 10 MB will not upload?** On NPMplus that is AppSec. Edit the
proxy host and turn on *Disable CrowdSec AppSec* for that site. WASP can do the same job
on the VM instead: `doas wasp-appsec.sh status`. Over 64 MB it is the VM: that is the
largest single file WordPress accepts here.

**To add a header of your own to every page,** set it on the VM, not in the proxy:
`doas wp-hardening.sh headers` and `doas wp-hardening.sh embeds`.

**Behind Cloudflare too?** Then the *proxy* sees Cloudflare's address instead of the
visitor's. On NPMplus set `TRUST_CLOUDFLARE=true`. WASP needs no change: it still trusts
one address, the proxy's.

**Leave `ENABLE_MPTCP` off** on NPMplus until that machine's kernel has the fix for
CVE-2026-98432 ([Advisories](../ADVISORIES.md)). Multipath TCP is the route the published
attack used.

## Bans at the proxy: CrowdSec

The VM recognises an attack, because it sees the log. The proxy has to act on it. So the
VM reports to the CrowdSec on the proxy, and that one bans for every site at once.

**1. On the proxy: let the VMs reach its CrowdSec.** NPMplus's example settings open it
to itself only. In `compose.yaml`, under `crowdsec`, *add* a line for the proxy's own
address:

```yaml
    ports:
      - "127.0.0.1:7422:7422"
      - "127.0.0.1:8080:8080"          # keep this one
      - "<proxy-address>:8080:8080"    # add this one
```

**Keep the `127.0.0.1` line.** The proxy's own blocker uses it, and if it cannot reach
CrowdSec it lets everyone in without a word. Allow port 8080 from your WASP VMs only.

**2. On the proxy: put your own addresses on the never-ban list first.** A ban here locks
you out of every site at once. The installer printed the file for you; it goes in
`/opt/crowdsec/conf/postoverflows/s01-whitelist/trusted.yaml`. Include the proxy's own
address, and `100.64.0.0/10` if you come in over NetBird or Tailscale.

**3. On the proxy: a login for this VM.** One for each, never shared:

```sh
docker exec crowdsec cscli machines add <vm-name> --password '<a long password>' -f /dev/null
```

The `-f /dev/null` matters: without it the command tries to overwrite the proxy's own
login.

**4. On the VM:**

```sh
doas wp-hardening.sh cs-lapi http://<proxy-address>:8080/ <vm-name> '<that password>'
doas wp-hardening.sh cs-doctor
```

**5. Prove it.** The VM can see that a ban was *accepted*, not that it is *enforced*. On
the proxy, the blocker must show a recent "Last API pull":

```sh
docker exec crowdsec cscli bouncers list
```

An empty one has never worked. Setting up the blocker itself is in [NPMplus's own
guide](https://github.com/ZoeyVid/NPMplus#crowdsec).

## Reaching the site from your own network

Your computer asks for the site's name, gets your *public* address, and goes out and back
in through the router, which changes your address on the way. The proxy then refuses you
wp-admin, or treats your whole office as one visitor.

**Make the name mean the proxy's private address on your network**: a record in your own
DNS server (OPNsense, Pi-hole, Technitium), or a line in one computer's hosts file.
**Point it at the proxy, never at the VM:** the VM has no HTTPS.

## When it goes wrong

| You see | It is | Do |
|---|---|---|
| **The whole site down right after saving** | nginx refused the settings. Usually part 1 is missing | Empty the Advanced box, save, check the site is back. Do part 1, then paste again |
| **503** | The same, or an old version of these settings | As above |
| **502 or 504** | The proxy is fine and cannot reach the VM | From the proxy: `curl -I http://<VM-address>` |
| **429** at sign-in | The limit. It is working | Wait a minute |
| **403, plain, "nginx"** | The proxy: your address is not on its list | Your own network's DNS, above. Or add the address |
| **403, "You don't have permission to access this resource"** | The VM | `doas wp-hardening.sh admin-rule`, then `proxy-check` |
| Goes round in circles | *Force SSL* is off, or the proxy does not say the visit was HTTPS | Turn it on |
| The site loads and its forms do nothing | The two open paths are missing | Paste part 2 again, all of it |
| Everybody is locked out at once | The VM sees the proxy, not the visitors | `doas wp-hardening.sh proxy-check` |

## A complete example

A VM at `192.168.10.20`, an office network of `192.168.10.0/24`, and a login page at
`/my-login`. **Yours has other values: print it on the VM and copy that.**

Part 1, `http_top.conf`, once for the proxy:

```nginx
map $request_method $wplogin_limit_key {
    POST    $binary_remote_addr;
    default "";
}
limit_req_zone $wplogin_limit_key zone=wplogin:10m rate=6r/m;
```

Part 2, the site's *Advanced* box:

```nginx
# The largest single file the VM accepts. Bigger is refused here.
client_max_body_size 64m;

# Visitors use these two: forms, page builders, WASP's contact form.
# Without them the limit below would break the public site.
location = /wp-admin/admin-ajax.php {
    proxy_pass http://192.168.10.20:80;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
}

location = /wp-admin/admin-post.php {
    proxy_pass http://192.168.10.20:80;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
}

# The login page. The limit counts sign-in attempts, not page loads.
location ~* ^/(wp-login\.php|my-login(/|$)) {
    allow 192.168.10.0/24;
    deny all;
    limit_req zone=wplogin burst=5 nodelay;
    limit_req_status 429;
    proxy_pass http://192.168.10.20:80;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
}

# The admin area. No limit: uploading ten pictures is ten requests.
location ~* ^/wp-admin/ {
    allow 192.168.10.0/24;
    deny all;
    proxy_pass http://192.168.10.20:80;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
}

# Never needed by a visitor. The VM refuses them as well.
location = /xmlrpc.php { deny all; }
location ~* ^/(wp-config\.php|readme\.html|license\.txt)$ { deny all; }
location ~* /\.(git|env|svn|ht) { deny all; }
location ~* ^/wp-content/uploads/.*\.(php|phtml|phar|php[0-9])$ { deny all; }
```

**What is missing is missing on purpose:**

| Not in it | Why |
|---|---|
| `proxy_set_header` lines at the top, outside any `location` | NPM and NPMplus send these for the site's pages already, and ignore yours |
| `proxy_hide_header` and `add_header` | The VM sends the security headers. Hiding them here loses them on NPM |
| `Strict-Transport-Security` | The *HSTS* button does it. With both, it can be sent twice |

More, with the reasons, and OPNsense and DNS in detail: [Behind a reverse
proxy](../reference/reverse-proxy.md).
