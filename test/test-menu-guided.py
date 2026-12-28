#!/usr/bin/env python3
"""
test-menu-guided.py — the menu's first-run walkthrough (g) must DO something.

Until 10.32, `g` showed one card of menu numbers and went back to the main
menu. An operator reported it as "the tutorial does nothing", and from the
seat that is exactly what it was. It is now one screen per step that runs the
step's checks when picked. This drives the real wasp-menu.sh in a terminal
(a pseudo-terminal, since the menu refuses to run without one) against
stand-in tools, under the host shell and BusyBox, and checks:

  - g opens step 1, and picking its letter runs the real command
  - the result is recorded and shown against the check next time: passed,
    or failed with its exit code
  - a check marked [!] that the operator declines does not run and records
    nothing
  - a letter a step does not have says so instead of doing nothing silently
  - Enter walks every step to a summary that counts what passed and failed
  - q goes back to the main menu

Run: python3 test/test-menu-guided.py   (BUSYBOX=/path/to/busybox for both shells)
"""
import os, pty, re, select, shutil, subprocess, sys, tempfile, time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MENU = os.path.join(REPO, "payload", "bin", "wasp-menu.sh")
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
PASS = FAIL = 0


def ok(cond, what, got=""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  [PASS] {what}")
    else:
        FAIL += 1
        print(f"  [FAIL] {what}\n         {got[-600:]!r}")


def drive(shell, menu, env, keys, raw=False):
    """Start the menu on a pty, send each key line, return the screen text."""
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe(shell[0], shell + [menu], env)
    out = b""

    def drain(secs):
        nonlocal out
        end = time.time() + secs
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.05)
            if r:
                try:
                    chunk = os.read(fd, 65536)
                except OSError:
                    return False
                if not chunk:
                    return False
                out += chunk
        return True

    def waiting():
        """The menu itself sleeps and has no child running: it wants a key."""
        try:
            st = open(f"/proc/{pid}/stat").read().rsplit(")", 1)[1].split()[0]
            return st == "S" and not open(f"/proc/{pid}/task/{pid}/children").read().split()
        except OSError:
            return True

    def settle():
        # A fixed pause sent the next key too early on a busy machine (10.76).
        quiet, end = 0, time.time() + 20
        while time.time() < end:
            had = len(out)
            if not drain(0.2):
                return False
            quiet = 0 if len(out) != had else quiet + 1
            if quiet >= (2 if waiting() else 12):
                break
        return True

    drain(0.5)
    settle()
    for k in keys:
        os.write(fd, (k + "\n").encode())
        if not settle():
            break
    try:
        os.kill(pid, 9)
    except ProcessLookupError:
        pass
    os.waitpid(pid, 0)
    out = out.decode("utf-8", "replace")
    return out if raw else ANSI.sub("", out)


def main():
    shells = [("host shell", ["sh"])]
    bb = os.environ.get("BUSYBOX") or shutil.which("busybox")
    if bb and subprocess.run([bb, "--list"], capture_output=True).returncode == 0:
        shells.append(("BusyBox", [bb, "sh"]))
    print("\nThe menu's first-run walkthrough")
    for name, shell in shells:
        print(f"\n── {name}")
        t = tempfile.mkdtemp()
        try:
            bindir = os.path.join(t, "bin")
            os.makedirs(bindir)
            # Stand-ins: each records that it ran; the off-site tool fails.
            for tool, rc in (("validate-wordpress.sh", 0), ("wasp-offsite-backup.sh", 2),
                             ("wasp-testreport.sh", 0)):
                p = os.path.join(bindir, tool)
                with open(p, "w") as f:
                    f.write(f'#!/bin/sh\necho "$0 $*" >> "{t}/ran"\nexit {rc}\n')
                os.chmod(p, 0o755)
            src = open(MENU).read()
            src = re.sub(r'^if \[ "\$\(id -u\)" -ne 0 \]; then\n.*?^fi\n', "", src, count=1, flags=re.S | re.M)
            src = src.replace("BIN=/usr/local/bin", f"BIN={bindir}", 1)
            menu = os.path.join(t, "wasp-menu.sh")
            open(menu, "w").write(src)
            state = os.path.join(t, "guided")
            env = dict(os.environ, TERM="dumb", WASP_GUIDED_STATE=state)
            ran = os.path.join(t, "ran")

            def ranlog():
                return open(ran).read() if os.path.exists(ran) else ""

            scr = drive(shell, menu, env, ["g", "a", "", "q", "q"])
            ok("Step 1 of 6" in scr and "a) Full validation" in scr, "g opens step 1 with its check", scr)
            ok("validate-wordpress.sh" in ranlog(), "picking a runs the real command", ranlog())
            ok(re.search(r"^1\.a 0 \d{4}-\d\d-\d\d$", open(state).read() if os.path.exists(state) else "", re.M),
               "the result is recorded", open(state).read() if os.path.exists(state) else "")
            ok(re.search(r"Full validation.*validate-wordpress\.sh\s+✔ \d{4}", scr), "and shown as passed on the step", scr)

            scr = drive(shell, menu, env, ["g", "2", "a", "", "q", "q"])
            ok(re.search(r"wasp-offsite-backup\.sh status\s+✗ exit 2,", scr), "a failed check shows its exit code", scr)

            before = ranlog().count("remote-restore-drill")
            scr = drive(shell, menu, env, ["g", "2", "d", "no", "", "q", "q"])
            ok("Skipped" in scr and ranlog().count("remote-restore-drill") == before
               and "2.d " not in open(state).read(), "a declined [!] check does not run and records nothing", scr)

            scr = drive(shell, menu, env, ["g", "z", "", "q", "q"])
            ok("Step 1 has no check z" in scr, "a letter the step does not have says so", scr)

            scr = drive(shell, menu, env, ["g", "", "", "", "", "", "", "", "q"])
            ok(all(f"Step {n} of 6" in scr for n in range(1, 7)) and "Where this VM stands" in scr
               and "1 passed, 1 failed" in scr, "Enter walks every step to a summary of what passed and failed", scr)

            scr = drive(shell, menu, env, ["g", "q", "q"])
            ok(scr.count("What would you like to do?") >= 2, "q goes back to the main menu", scr)

            # The first screen (10.61): plain words over the same tools.
            with open(os.path.join(bindir, "wp-plugins.sh"), "w") as f:
                f.write(f'#!/bin/sh\necho "$0 $*" >> "{t}/ran"\nexit 0\n')
            os.chmod(os.path.join(bindir, "wp-plugins.sh"), 0o755)
            scr = drive(shell, menu, env, ["1", "2", "", "b", "q"])
            ok("What this means" in scr and "as it should be" in scr, "a check is followed by what its answer means", scr)
            # 10.62: the CrowdSec check listed a problem and exited 0; the menu said all was well.
            hard = os.path.join(bindir, "wp-hardening.sh"); topo = os.path.join(t, "topology")
            for rc, mode, want in ((1, "local", "may be getting through"), (0, "local", "banned and really blocked"), (0, "upstream", "which does the blocking")):
                with open(hard, "w") as f: f.write(f"#!/bin/sh\nexit {rc}\n")
                os.chmod(hard, 0o755)
                with open(topo, "w") as f: f.write(f"enforcement={mode}\n")
                scr = drive(shell, menu, dict(env, WASP_CS_TOPOLOGY=topo), ["6", "3", "", "b", "q"])
                ok(want in " ".join(scr.split()), f"CrowdSec check, exit {rc}, blocking {mode}: says so", scr)
            os.unlink(hard)
            scr = drive(shell, menu, env, ["f", "certificate", "1", "", "b", "", "q"])
            ok("HTTPS certificate" in scr and "wp-hardening.sh is not installed" in scr, "Find opens the option it lists", scr)
            scr = drive(shell, menu, env, ["8", "3", "s3cret-token", "", "", "b", "q"])
            ok("set-key wordfence s3cret-token" in ranlog() and "s3cret-token" not in scr and "(hidden)" in scr,
               "a pasted key reaches the tool and is never shown", scr)
            scr = drive(shell, menu, env, ["4", "3", "", "", "b", "q"])
            ok("Skipped" in scr and "update-plugins" not in ranlog(), "Enter at a [!] question changes nothing", scr)
            scr = drive(shell, menu, env, ["a", "b", "zz", "?", "", "q"])
            ok("All tools" in scr and "The lights at the top" in scr, "All tools, back, a wrong key and help", scr)
            col = drive(shell, menu, dict(env, TERM="xterm"), ["q"], raw=True)
            ok("\x1b[36m" in col and "\x1b[" not in re.sub(r"\x1b\[(H|[23]?J)", "", drive(shell, menu, dict(env, TERM="xterm", NO_COLOR="1"), [], raw=True)),   # clear: ncurses sends 2J, BusyBox J
               "colour without tput, and none with NO_COLOR", repr(col[:300]))
        finally:
            shutil.rmtree(t, ignore_errors=True)
    print(f"\n  passed {PASS}   failed {FAIL}")
    sys.exit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
