#!/usr/bin/env python3
"""diagrams.py: every architecture diagram, drawn from the descriptions below.

    python3 tools/diagrams.py            write docs/diagrams/*.svg and the text beside each
    python3 tools/diagrams.py --check    fail if a committed file differs (run by the test suite)

How they are drawn is in tools/draw.py. The steps are written out in words wherever a
diagram is used, between <!-- diagram:NAME --> marks.
"""
import pathlib, sys
sys.dont_write_bytecode = True; sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from draw import D, F, W, draw, full, run  # noqa: E402  (build-manual.py takes draw, F and full from here)

ALL = []
def new(*a): d = D(*a); ALL.append(d); return d

# 1 ─ what exists, and what separates it
d = new("components", "Components and trust boundaries", "one VM, one site")
d.group(230, 104, 1014, 548, "ALPINE VM", "on your Proxmox host")
d.group(414, 160, 420, 330, "wp-front  10.89.10.0/24", "the only network with a way in or out"); d.group(906, 160, 314, 180, "wp-db  10.89.20.0/24", "--internal: no way out", "red")
d.node("net", 36, 200, 150, 250, "Internet", "untrusted"); d.node("nft", 250, 200, 124, 250, "nftables", "the firewall")
d.node("wp", 444, 216, 250, 88, "WordPress", "Apache, PHP 8.5", "`cap-drop ALL + 6`"); d.node("sq", 444, 382, 250, 88, "Squid", "always on, a list of allowed", "places. Patched on the VM")
d.node("db", 930, 222, 266, 92, "MariaDB", "no host port", "`cap-drop ALL + 5`"); d.node("cs", 444, 526, 250, 88, "CrowdSec", "reads the logs, decides", "who is banned")
d.node("bk", 930, 384, 266, 74, "Nightly backup", "checked before it is kept"); d.node("enc", 930, 494, 266, 92, "Off-site copy", "if you set one up: encrypted,", "the VM cannot read it back")
d.edge("in", "net.r", "nft.l", ta=.24, tb=.24); d.edge("in2", "nft.r", "wp.l", ":80", ta=.24, tb=.5); d.edge("sql", "wp.r", "db.l", "3306", at=.3); d.edge("up", "wp.b", "sq.t", ":3128", at=.5, dy=5)
d.edge("out", "sq.l", "nft.r", ":443", tb=.904); d.edge("out2", "nft.l", "net.r", ta=.904, tb=.904); d.edge("log", "wp.r", "cs.r", "logs", dash=True, ta=.85, mid=770, at=.6)
d.edge("ban", "cs.l", "nft.b", "bans", dash=True, at=.4); d.edge("dump", "db.b", "bk.t"); d.edge("bk2", "bk.b", "enc.t"); d.edge("no", "db.r", "db.r", ta=.5, tb=.5)
d.e["no"] = ([(1180, 222), (1180, 160)], "", True, .5, 0)
d.step("A visitor arrives through your reverse proxy and the firewall", "amber", "net nft wp", "in in2"); d.step("WordPress asks the database, over a network of their own", "green", "wp db", "sql")
d.step("The database has no way to the internet, whatever the firewall says", "red", "db", "no", True); d.step("WordPress may only leave through Squid, to addresses on its list", "green", "wp sq", "up out out2")
d.step("CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans", "gold", "cs nft", "log ban"); d.step("Each night a backup is made and checked; the off-site copy needs a key the VM does not have", "blue", "db bk enc", "dump bk2")

# 2 ─ one request
d = new("request", "What a request passes through", "cheapest check first")
for i, (k, t, a, b) in enumerate([("nft", "Firewall", "allowed source, not banned", "costs nothing"), ("rip", "Real address", "from the trusted proxy only", "`mod_remoteip`"), ("g8", "8G rules, country", "scanners, bad patterns", "country filter optional"),
                                  ("adm", "wp-admin rule", "your networks, if you set one", "`Apache`")]): d.node(k, 60 + i * 300, 130, 250, 92, t, a, b)
d.node("app", 960, 290, 250, 92, "AppSec", "optional: inspects the request", "before WordPress runs"); d.node("php", 660, 290, 250, 92, "WordPress", "the first real cost"); d.node("lg", 360, 290, 250, 92, "Login guard", "locked out: refused before", "the password is checked")
d.node("mfa", 60, 290, 250, 92, "Two-factor", "required for administrators"); d.node("ok", 60, 470, 250, 74, "The page is served", tone="green")
d.node("cs", 360, 470, 250, 92, "CrowdSec", "sees every failure", "whatever the cause"); d.node("ban", 660, 470, 250, 92, "Banned", "at the firewall, or at", "your reverse proxy"); d.node("no", 960, 470, 250, 92, "Refused", "403, or silence", "WordPress never runs", tone="red")
for a, b in (("nft", "rip"), ("rip", "g8"), ("g8", "adm")): d.edge(a, a + ".r", b + ".l")
d.edge("adm", "adm.b", "app.t"); d.edge("app", "app.l", "php.r"); d.edge("php", "php.l", "lg.r"); d.edge("lg", "lg.l", "mfa.r"); d.edge("mfa", "mfa.b", "ok.t"); d.edge("rej", "app.b", "no.t", dash=True); d.edge("fail", "lg.b", "cs.t", dash=True); d.edge("cs", "cs.r", "ban.l", dash=True)
d.e["back"] = ([(785, 562), (785, 620), (30, 620), (30, 176), (60, 176)], "the next request stops here", True, .3, 5)
d.step("The firewall drops what it can before anything runs", "amber", "nft"); d.step("The visitor's real address is restored, and known attacks are refused", "amber", "rip g8 adm", "nft rip g8"); d.step("An attack inside a form is refused before WordPress starts", "red", "app no", "adm rej", True)
d.step("Only now does WordPress run", "amber", "app php", "app"); d.step("A sign-in meets the lockout, then two-factor", "green", "lg mfa ok", "php lg mfa"); d.step("Failures reach CrowdSec, and it bans the address", "gold", "lg cs ban", "fail cs"); d.step("From then on the attacker costs nothing", "green", "ban nft", "back")

# 3 ─ where trust comes from
d = new("release", "Where trust comes from", "every release is signed")
d.group(36, 112, 270, 516, "THE MAINTAINER"); d.group(346, 112, 270, 516, "PUBLISHED"); d.group(656, 112, 270, 516, "YOUR PROXMOX HOST"); d.group(966, 112, 278, 516, "EACH VM")
d.node("key", 56, 180, 230, 92, "Signing key", "one machine, never", "in the repository"); d.node("repo", 366, 180, 230, 92, "GitHub release", "files, their hashes,", "and the signature"); d.node("dns", 366, 480, 230, 92, "DNS record", "the public key again, held", "under other credentials")
d.node("ins", 676, 180, 230, 92, "install.sh", "carries the public key"); d.node("sig", 676, 320, 230, 74, "Signature valid?"); d.node("hash", 676, 440, 230, 74, "Every file matches?"); d.node("stop", 676, 552, 230, 60, "Stops", tone="red")
d.node("vm", 986, 180, 238, 92, "The VM", "keeps the hashes and", "the public key"); d.node("up", 986, 320, 238, 92, "wasp-upgrade.sh", "checks each new release", "with that same key"); d.node("int", 986, 480, 238, 92, "Weekly check", "the tools are still the", "ones that were signed")
d.edge("sign", "key.r", "repo.l", "signs"); d.edge("pub", "key.b", "dns.l", dash=True); d.edge("get", "repo.r", "ins.l"); d.edge("x", "dns.r", "ins.l", "cross-check", dash=True, tb=.8, at=.35, mid=636); d.edge("a", "ins.b", "sig.t"); d.edge("b", "sig.b", "hash.t"); d.edge("bad", "hash.b", "stop.t"); d.edge("go", "hash.r", "vm.l", "yes", mid=946, at=.5); d.edge("c", "vm.b", "up.t"); d.edge("e", "up.b", "int.t")
d.step("The maintainer signs a list of every file's hash", "amber", "key repo", "sign"); d.step("The same public key is in DNS, under other credentials", "blue", "key dns ins", "pub x"); d.step("The installer checks the signature, then every file", "green", "ins sig hash", "get a b"); d.step("Missing, wrong or cannot be checked: it stops", "red", "hash stop", "bad", True); d.step("The VM keeps the key, and accepts upgrades signed with no other", "green", "vm up", "go c"); d.step("Every week it checks its own tools against the signed list", "green", "int", "e")

# 4 ─ what may leave
d = new("egress", "What may leave", "Squid and the firewall, together")
d.node("wp", 50, 250, 220, 110, "WordPress", "or whoever has", "taken it over"); d.node("raw", 380, 120, 240, 74, "Straight out", "a raw connection, any port", tone="red"); d.node("sq", 380, 250, 240, 110, "Squid", "sees the name, never", "the content", "`10.89.10.2:3128`"); d.node("mail", 380, 420, 240, 74, "Your mail server", "that address, 30 an hour"); d.node("db", 50, 530, 220, 92, "MariaDB", "no route at all"); d.node("dead", 380, 540, 240, 74, "Anywhere", tone="red")
d.node("hard", 740, 120, 230, 74, "Never", "private networks, bare IPs"); d.node("thr", 740, 232, 230, 74, "Known bad", "threat feeds"); d.node("list", 740, 344, 230, 74, "On the list?", "yours and WASP's"); d.node("win", 740, 456, 230, 74, "Opened for an hour?", "closes by itself")
d.node("ok", 1050, 344, 190, 74, "Allowed", "WordPress.org, ...", tone="green"); d.node("deny", 1050, 540, 190, 92, "Refused", "and written down,", "so you can see it", tone="red")
d.edge("raw", "wp.t", "raw.l", "blocked by the firewall", dash=True, at=.5, dy=-12); d.edge("sq", "wp.r", "sq.l", "only way"); d.edge("mail", "wp.b", "mail.l", ta=.75); d.edge("db", "db.r", "dead.l", "no route", dash=True); d.edge("h", "sq.r", "hard.l", tb=.5); d.edge("t", "hard.b", "thr.t"); d.edge("l", "thr.b", "list.t"); d.edge("ok", "list.r", "ok.l", "yes"); d.edge("w", "list.b", "win.t", "no", dy=5); d.edge("w2", "win.r", "ok.b", "yes", at=.3); d.edge("dn", "win.b", "deny.l", "no")
d.step("Code that ignores the proxy is stopped by the firewall", "red", "wp raw", "raw", True); d.step("Everything else has to ask Squid", "amber", "wp sq", "sq"); d.step("What is never allowed is checked first, so no later rule can undo it", "gold", "hard thr", "h t"); d.step("On the list: it goes through", "green", "list ok", "l ok"); d.step("Not on it: refused, and written down for you to look at", "red", "win deny", "w dn", True); d.step("Mail goes to your mail server's address, and no other", "blue", "wp mail", "mail"); d.step("The database cannot reach anything", "red", "db dead", "db", True)

# 5 ─ installing
d = new("install", "How a VM is built", "about fifteen minutes")
d.group(36, 112, 1208, 160, "ON THE PROXMOX HOST"); d.group(36, 300, 390, 150, "FIRST BOOT"); d.group(36, 478, 1208, 160, "SECOND BOOT")
for i, (k, t, *l) in enumerate([("q", "Your answers", "lib/01"), ("img", "Alpine image", "every package signed"), ("cfg", "Firewall, Apache", "written with your values"), ("inj", "Files put on disk", "before it ever starts"), ("run", "VM created", "and started")]): d.node(k, 60 + i * 236, 164, 212, 84, t, *l)
d.node("apk", 60, 352, 160, 78, "Updates", "whole system"); d.node("rb", 246, 352, 160, 78, "Restart", "on the new kernel")
for i, (k, t, *l) in enumerate([("pin", "Images fixed", "to an exact version"), ("fw", "Firewall first", "then the networks"), ("ct", "Containers", "database, then site"), ("sec", "CrowdSec, scans", "backups, alerts"), ("val", "Everything checked", "certified, or it says why")]): d.node(k, 60 + i * 236, 530, 212, 84, t, *l, tone="green" if k == "val" else None)
for a, b in (("q", "img"), ("img", "cfg"), ("cfg", "inj"), ("inj", "run"), ("apk", "rb"), ("pin", "fw"), ("fw", "ct"), ("ct", "sec"), ("sec", "val")): d.edge(a, a + ".r", b + ".l")
d.e["run"] = ([(1110, 248), (1110, 286), (190, 286), (190, 352)], "", False, .5, 0); d.e["rb"] = ([(326, 430), (326, 464), (226, 464), (226, 530)], "", False, .5, 0)
d.step("You answer the questions; nothing is created until you say yes", "amber", "q"); d.step("The disk is built and filled before the VM first starts", "amber", "img cfg inj", "q img cfg"); d.step("First boot: updated, then restarted on the new kernel", "blue", "run apk rb", "inj run apk"); d.step("The firewall is up before any container is", "green", "pin fw ct", "rb pin fw"); d.step("Bans, scans, backups and alerts", "green", "sec", "ct"); d.step("It tests itself, and says what is not right yet", "green", "val", "sec")

# 6 ─ updating
d = new("update", "How WordPress is updated", "the site keeps running")
d.node("cmd", 60, 130, 230, 84, "update.sh wp", "one command"); d.node("scan", 360, 130, 240, 84, "Scan the new image", "no result: no update"); d.node("cand", 670, 130, 260, 84, "Start it beside", "not reachable from outside"); d.node("test", 1000, 130, 230, 84, "Does it work?", "page, PHP, database")
d.node("live", 60, 330, 230, 110, "The live site", "keeps serving visitors", tone="green"); d.node("db", 670, 330, 260, 110, "The database", "read-only, without password", "hashes, orders or messages"); d.node("no", 1000, 330, 230, 84, "Removed", "the site was never touched", tone="red")
d.node("sw", 60, 530, 230, 84, "Switch", "the old one is kept"); d.node("chk", 360, 530, 240, 84, "Still healthy?"); d.node("done", 670, 530, 260, 84, "Updated", "the old one is removed", tone="green"); d.node("back", 1000, 530, 230, 84, "Put back", "the old one, unchanged", tone="gold")
d.edge("a", "cmd.r", "scan.l"); d.edge("b", "scan.r", "cand.l"); d.edge("ro", "cand.b", "db.t", "can only read", dy=5); d.edge("c", "cand.r", "test.l"); d.edge("no", "test.b", "no.t", "no", dy=5)
d.e["yes"] = ([(1230, 172), (1254, 172), (1254, 486), (175, 486), (175, 530)], "yes", False, .62, 5); d.edge("sw", "live.b", "sw.t"); d.edge("e", "sw.r", "chk.l"); d.edge("f", "chk.r", "done.l", "yes"); d.e["rb"] = ([(480, 614), (480, 640), (1115, 640), (1115, 614)], "no", False, .5, 5)
d.step("The new image is scanned; a scan that cannot finish stops the update", "gold", "cmd scan", "a"); d.step("It starts beside the live site, and visitors notice nothing", "blue", "cand live", "b"); d.step("It can read the site's content, change nothing, and see no passwords", "green", "cand db", "ro"); d.step("If it does not work, it is removed and the site was never touched", "red", "test no", "c no", True); d.step("If it does, they change places", "green", "test sw", "yes"); d.step("Something wrong after all? The old one goes back by itself", "gold", "chk back", "e rb"); d.step("Healthy: the old one is removed", "green", "chk done", "f")

# 7 ─ bringing a site in
d = new("import", "How a site is brought in", "hostile until looked at")
d.node("src", 40, 130, 220, 92, "The old site", "a backup, or pulled", "from the live site"); d.node("idx", 330, 130, 240, 92, "Read the list only", "nothing is unpacked", "until its paths are safe"); d.node("st", 640, 130, 250, 92, "Unpack aside", "not on the website,", "and nothing can run"); d.node("sf", 960, 130, 270, 92, "Scan the files", "malware, disguised files,", "changed WordPress files")
d.node("ref", 330, 300, 240, 74, "Refused", "paths that climb out", tone="red"); d.node("sd", 960, 290, 270, 92, "Scan the database", "before it is loaded: code,", "spam, planted accounts"); d.node("you", 640, 290, 250, 92, "The verdict", "in plain words. You type", "IMPORT, or you stop", tone="gold")
d.node("ev", 960, 450, 270, 74, "Kept as evidence", "CRITICAL is never brought in", tone="red"); d.node("bk", 640, 450, 250, 74, "Back up what is here", "no backup, no import"); d.node("im", 330, 450, 240, 74, "Bring it in", "addresses rewritten"); d.node("rh", 40, 450, 220, 92, "Lock it again", "new keys: everyone", "signs in again"); d.node("v", 40, 590, 220, 60, "Checked again", tone="green")
d.edge("a", "src.r", "idx.l"); d.edge("r", "idx.b", "ref.t", dash=True); d.edge("b", "idx.r", "st.l"); d.edge("c", "st.r", "sf.l"); d.edge("e", "sf.b", "sd.t"); d.edge("f", "sd.l", "you.r"); d.edge("q", "sd.b", "ev.t", dash=True); d.edge("g", "you.b", "bk.t"); d.edge("h", "bk.l", "im.r"); d.edge("i", "im.l", "rh.r", tb=.4); d.edge("j", "rh.b", "v.t")
d.step("Its list of files is read first; a dangerous path ends it there", "red", "src idx ref", "a r", True); d.step("It is unpacked away from the website, where nothing can run", "amber", "idx st", "b"); d.step("Files and database are both scanned before either is used", "amber", "sf sd", "c e"); d.step("What is certainly malware is kept out, and kept as evidence", "red", "sd ev", "q", True); d.step("You read the verdict and decide", "gold", "you", "f"); d.step("What is there now is backed up, then the site comes in", "green", "bk im", "g h"); d.step("Every protection goes back on, and it is all checked again", "green", "rh v", "i j")

# 8 ─ what is checked, and how often
d = new("watching", "What is watched, and how often", "quiet when all is well")
d.group(36, 112, 850, 516, "THE VM")
for k, x, y, t, *l in [("site", 60, 160, "The site answers", "every 5 minutes"), ("adm", 340, 160, "New administrators", "every hour"), ("mal", 620, 160, "Malware, changed files", "daily; signatures weekly"), ("vul", 60, 280, "Plugins, WordPress, PHP", "known flaws, daily"), ("host", 340, 280, "Alpine and its kernel", "updated and checked nightly"), ("pod", 620, 280, "Podman, the images", "known flaws, daily"),
                       ("lnk", 60, 400, "Links, search engines", "daily; spam weekly"), ("bk", 340, 400, "A backup restores", "really restored, weekly"), ("int", 620, 400, "WASP's own tools", "against the signed list")]: d.node(k, x, y, 246, 84, t, *l)
d.node("ntf", 340, 530, 246, 74, "One mailer", "works with the site down"); d.node("you", 980, 300, 250, 92, "Your inbox", "what is new, once.", "And every Monday, regardless", tone="green"); d.node("hb", 980, 500, 250, 92, "Someone else's server", "notices when the VM", "goes quiet"); d.node("hive", 980, 130, 250, 84, "WASP Hive", "optional: all sites, one page")
for k, s_, t_ in (("site", .2, .1), ("lnk", .5, .2), ("bk", .5, .5), ("int", .5, .8)):
    if k != "site": d.edge(k, k + ".b", "ntf.t", tb=t_)
d.e["top"] = ([(183, 244), (183, 262), (606, 262), (606, 567), (586, 567)], "", False, .5, 0); d.e["mid"] = ([(463, 364), (463, 382), (606, 382), (606, 567), (586, 567)], "", False, .5, 0); d.e["mal"] = ([(743, 244), (743, 262), (606, 262), (606, 567), (586, 567)], "", False, .5, 0)
d.e["mail"] = ([(586, 590), (930, 590), (930, 346), (980, 346)], "", False, .5, 0); d.e["beat"] = ([(586, 590), (930, 590), (930, 546), (980, 546)], "", False, .5, 0); d.e["hv"] = ([(866, 202), (980, 202)], "", True, .5, 0)
d.step("Is it up? Did somebody become an administrator?", "amber", "site adm ntf", "top"); d.step("Planted files, changed files, malware", "red", "mal ntf", "mal"); d.step("Known flaws, from the plugins down to the kernel and Podman", "gold", "vul host pod ntf", "mid"); d.step("The backup is restored, not assumed", "green", "bk ntf", "bk"); d.step("You hear what is new, once, and a report every Monday", "green", "ntf you", "mail"); d.step("If the VM itself dies, someone outside notices", "blue", "ntf hb", "beat")

# 9 ─ many sites (the same picture is in WASP-Hive)
d = new("hive", "Many sites on one page", "WASP Hive looks and cannot touch")
for i in range(3): d.node(f"v{i}", 50, 140 + i * 156, 270, 112, f"Site {i + 1}", "opens every connection itself", "`report    every 15 minutes`", "`attacks   every 2 minutes`")
d.group(520, 120, 420, 490, "THE HIVE", "its own small VM"); d.node("web", 550, 190, 360, 92, "Receives, checks, shows", "a token is good for one site's", "own reports, and no other's"); d.node("db", 550, 330, 360, 92, "Reports, attacks, users, library", "tokens kept as hashes, attacks a year"); d.node("cmp", 550, 470, 360, 92, "Compared with", "what every site should have")
d.node("you", 1010, 190, 220, 92, "Your team", "password and", "two-factor"); d.node("st", 1010, 450, 220, 92, "Silent for 45 min", "shown as stale,", "whatever it last said", tone="gold")
for i in range(3): d.edge(f"r{i}", f"v{i}.r", "web.l", "" if i != 1 else "one way", tb=.25 + i * .25, mid=480 - i * 26, at=.2 if i == 1 else .5, dy=-8)
d.edge("s", "web.b", "db.t"); d.edge("c", "cmp.t", "db.b"); d.edge("u", "you.l", "web.r"); d.edge("z", "db.r", "st.l", dash=True); d.e["no"] = ([(550, 262), (500, 262), (500, 630), (185, 630), (185, 564)], "no way back", True, .6, 5)
d.step("Each site sends its own report, over a connection it opens", "amber", "v0 v1 v2 web", "r0 r1 r2"); d.step("New attacks follow every two minutes, and are kept for a year", "red", "v1 web db", "r1 s"); d.step("The Hive compares each site with what it should be", "blue", "db cmp", "c"); d.step("Your team sees every site on one page", "green", "you web", "u"); d.step("A site that goes quiet is shown as stale, not as healthy", "gold", "db st", "z"); d.step("It holds no key to any site: break in, and you still cannot change one", "red", "web", "no", True)

# 10 ─ an ordinary server beside WASP
d = new("compare", "The same attack, twice", "an ordinary server, and WASP")
d.group(36, 100, 594, 556, "AN ORDINARY WORDPRESS SERVER", "web server, PHP and database on default settings", "red"); d.group(650, 100, 594, 556, "WASP", "one VM for one site", "green")
for p, x, t in (("a", 36, (("The sign-in page", "open, no limit on guesses"), ("WordPress, plugins", "can write to its own code"), ("Anywhere", "nothing in the way"), ("Updates", "onto the live site"), ("Other sites", "same server"), ("Backups", "often the same disk, and never tried"))),
                ("b", 650, (("The sign-in page", "lockouts, bans, two-factor"), ("WordPress, plugins", "nothing installed from wp-admin"), ("Only its list", "through Squid"), ("Updates", "tried beside it"), ("Other sites", "their own VMs"), ("Backups", "restored each week to prove it")))):
    d.node(p + "net", x + 20, 164, 176, 74, "Internet", "visitors, robots"); d.node(p + "in", x + 256, 164, 318, 74, *t[0]); d.node(p + "wp", x + 256, 296, 318, 84, *t[1])
    d.node(p + "out", x + 20, 296, 176, 74, *t[2], tone="red" if p == "a" else None); d.node(p + "up", x + 20, 438, 176, 74, *t[3]); d.node(p + "db", x + 256, 438, 146, 74, "Database", "this site's data"); d.node(p + "oth", x + 422, 438, 152, 74, *t[4]); d.node(p + "bk", x + 256, 562, 318, 74, *t[5])
    d.edge(p + "1", p + "net.r", p + "in.l"); d.edge(p + "2", p + "in.b", p + "wp.t"); d.edge(p + "3", p + "wp.l", p + "out.r", ta=.44); d.edge(p + "4", p + "up.r", p + "wp.l", tb=.82, mid=x + 226, ta=.4); d.edge(p + "5", p + "wp.b", p + "db.t", ta=73 / 318); d.edge(p + "6", p + "wp.b", p + "oth.t", ta=242 / 318, dash=p == "b"); d.edge(p + "7", p + "db.b", p + "bk.t", tb=73 / 318)
d.both(("Passwords can be guessed all day", "red", "anet ain", "a1", False), ("Guessing is cut off, and admins need a second factor", "green", "bnet bin", "b1", False))
d.both(("A bad plugin can rewrite the site", "red", "awp", "a2", False), ("It can do harm here, and cannot install more from wp-admin", "gold", "bwp", "b2", False))
d.both(("It sends your data wherever it likes", "red", "awp aout", "a3", False), ("It reaches only the addresses on the list", "green", "bwp bout", "b3", False))
d.both(("Then it tries the other sites on the server", "red", "awp aoth", "a5 a6", False), ("It has this site's data. The others are out of reach", "gold", "bwp bdb", "b5 b6", True))
d.both(("An update meets your visitors first", "red", "aup awp", "a4", False), ("An update has to work beside the site first", "green", "bup bwp", "b4", False))
d.both(("Nobody knows if the backup works until it is needed", "red", "adb abk", "a7", False), ("The backup is restored every week, to be sure", "green", "bdb bbk", "b7", False))

# 11 ─ the code lock
d = new("lock", "The code lock", "off until you switch it on: wasp-code-lock.sh on")
d.group(36, 112, 340, 500, "RUNNING CODE", "one user, every plugin"); d.group(446, 112, 440, 500, "THE SITE'S FILES", "", "green"); d.group(956, 112, 288, 500, "STILL OPEN TO IT", "", "gold")
d.node("bad", 60, 180, 292, 92, "A plugin with a hole", "somebody else runs it now", tone="red"); d.node("upd", 60, 490, 292, 92, "Updates you start", "a container of their own;", "no plugin is loaded in it")
d.node("plg", 470, 170, 392, 84, "Other plugins, themes", "read-only for the running site"); d.node("cor", 470, 290, 392, 84, "WordPress, wp-config.php, .htaccess", "read-only for the running site"); d.node("upl", 470, 410, 392, 92, "Uploads, known cache folders", "writable, or nothing could be uploaded.", "Apache runs no PHP in them")
d.node("db", 980, 180, 240, 92, "The database", "it can read it,", "and change it"); d.node("scan", 980, 420, 240, 92, "Scans and alerts", "new administrators,", "changed pages and files")
d.edge("w", "bad.r", "plg.l", at=.5); d.edge("w2", "bad.r", "cor.l", ta=.8, mid=410); d.edge("w3", "bad.b", "upl.l"); d.edge("u", "upd.r", "cor.l", tb=.8, mid=430); d.edge("u2", "upd.r", "plg.l", tb=.8, mid=430)
d.e["q"] = ([(320, 180), (320, 98), (920, 98), (920, 226), (980, 226)], "", True, .5, 0); d.edge("see", "db.b", "scan.t")
d.step("One plugin has a hole, and somebody uses it", "red", "bad"); d.step("Unlocked, it could write itself into every other plugin and stay", "red", "bad plg cor", "w w2"); d.step("Locked, the site's own code is read-only for it", "green", "plg cor", "w", True); d.step("Uploads stay writable, and Apache runs no PHP there", "gold", "upl", "w3"); d.step("Your updates still work: they run apart, with no plugin loaded", "green", "upd plg cor", "u u2"); d.step("The database stays open to it. That is what the scans and alerts watch", "gold", "db scan", "q see")

# 12 ─ a paid plugin, from the vendor to the site (the same picture is in WASP-Hive)
d = new("library", "A paid plugin's way to a site", "your signature, checked by the site")
d.group(36, 112, 290, 500, "YOUR COMPUTER"); d.group(366, 112, 290, 500, "THE HIVE", "keeps it, vouches for nothing"); d.group(696, 112, 548, 500, "THE SITE'S VM", "trusts your key, not the Hive")
d.node("zip", 56, 176, 250, 84, "The vendor's zip", "from your account there"); d.node("sig", 56, 320, 250, 92, "You sign it", "with minisign and a key", "that never leaves here"); d.node("code", 56, 480, 250, 92, "A new code", "from your authenticator,", "for each batch")
d.node("chk", 386, 176, 250, 92, "Looked at", "one theme or plugin, no path", "that leads outside it"); d.node("lib", 386, 400, 250, 92, "The library", "the zip and its signature,", "for all sites or some")
d.node("ask", 716, 176, 240, 92, "Somebody asks", "`wasp-library.sh`", "`install NAME`"); d.node("ver", 716, 330, 240, 92, "Signature good?", "against the key you", "gave this VM"); d.node("mal", 716, 484, 240, 92, "Malware rules", "and not older than", "what is here")
d.node("no", 984, 330, 240, 92, "Refused", "nothing is installed", tone="red"); d.node("in", 984, 484, 240, 92, "Installed", "if the site stops answering,", "the old one goes back", tone="green")
d.edge("a", "zip.b", "sig.t"); d.edge("b", "sig.r", "chk.l", mid=346); d.edge("c", "code.r", "chk.l", tb=.8, mid=356, dash=True); d.edge("e", "chk.b", "lib.t"); d.edge("f", "ask.l", "lib.r", "asks", mid=676, tb=.35, at=.62, dy=5); d.edge("g", "lib.r", "ver.l", tb=.6, ta=.75, mid=686); d.edge("n", "ver.r", "no.l"); d.edge("h", "ver.b", "mal.t"); d.edge("i", "mal.r", "in.l")
d.step("You download it from the vendor, and sign it on your own computer", "amber", "zip sig", "a"); d.step("The Hive takes it only with a new code from your authenticator", "blue", "code chk lib", "b c e"); d.step("The site asks for it. The Hive cannot push anything to a site", "amber", "ask lib", "f"); d.step("The site checks your signature itself", "green", "lib ver", "g"); d.step("Changed on the way, or on the Hive: refused", "red", "ver no", "n", True); d.step("Then the malware rules, and only then is it installed", "green", "mal in", "h i")

# 13 ─ a link that changed hands (the same picture is in WASP-Hive)
d = new("links", "A link that changed hands", "nothing on your site changed")
d.group(36, 112, 560, 270, "WHAT HAPPENS", "", "red"); d.group(36, 410, 1208, 220, "WHAT WASP ASKS, EVERY DAY", "where does each link lead now?", "green"); d.group(640, 112, 604, 270, "WHAT EVERYBODY SEES")
d.node("ch", 60, 160, 230, 84, "stmarys.example", "the church down the road"); d.node("lap", 60, 276, 230, 84, "Not renewed", "the name is free again"); d.node("buy", 340, 276, 230, 84, "Bought", "for the links to it", tone="red"); d.node("cas", 340, 160, 230, 84, "Casino, or worse", "at the same address", tone="red")
d.node("pg", 664, 160, 250, 92, "The school's page", "\"Our community\", with a link", "that says St Mary's Church"); d.node("kid", 970, 160, 250, 92, "A pupil clicks it", "from a page the school", "vouches for"); d.node("scan", 664, 280, 556, 80, "A scan of the site", "finds nothing: the page is as it was, and the name still looks fine", tone="gold")
d.node("dns", 60, 490, 262, 112, "DNS", "adult or malware? still there?", "with a domain seller?", "`no Hive needed`"); d.node("hv", 356, 490, 262, 112, "Registry and page", "a new owner? on sale?", "gambling words?", "`by the Hive`"); d.node("ml", 652, 490, 262, 112, "An email", "the page, the words,", "and why"); d.node("fix", 948, 490, 272, 112, "Link out, words stay", "`wp-links.sh clean`", "`--links stmarys.example`", tone="green")
d.edge("a", "pg.l", "ch.r", ta=.3, tb=.3, mid=616); d.e["a"] = ([(664, 188), (616, 188), (616, 148), (175, 148), (175, 160)], "", False, .5, 0)
d.edge("b", "ch.b", "lap.t"); d.edge("c", "lap.r", "buy.l"); d.edge("e", "buy.t", "cas.b"); d.edge("f", "kid.l", "pg.r"); d.e["g"] = ([(1095, 160), (1095, 100), (606, 100), (606, 202), (570, 202)], "", True, .5, 0)
d.edge("s", "pg.b", "scan.t", ta=.5, tb=125 / 556, dash=True); d.edge("h", "dns.r", "hv.l"); d.edge("i", "hv.r", "ml.l"); d.edge("j", "ml.r", "fix.l"); 
d.step("A school's page links to the church down the road", "amber", "pg ch", "a"); d.step("The church lets the name lapse, and somebody buys it for the links", "red", "lap buy", "b c"); d.step("The link still says St Mary's Church. It opens a casino", "red", "kid cas", "f g"); d.step("Nothing on the school's site changed, so a scan of it finds nothing", "gold", "scan", "s", True); d.step("So WASP asks where each link leads now, every day", "green", "dns hv", "h"); d.step("You hear which page and why. The link goes, the words stay", "green", "ml fix", "i j")

def main(): return run(ALL, ["banner-wasp"])
if __name__ == "__main__": sys.exit(main())
