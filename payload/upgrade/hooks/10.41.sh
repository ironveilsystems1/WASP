#!/bin/sh
# step: remove temporary candidate database accounts that earlier updates left behind
#
# Before 10.40, update.sh's cleanup ran after the account's name had gone out
# of scope, so every `update.sh wp` that got as far as its candidate left a
# wp_cand_<pid>@'%' account in MariaDB: SELECT-only, with a random password
# nobody ever saw, but standing. 10.41 adds `update.sh candidate-sweep`, run
# daily from cron; this runs it once now, so the upgrade does not wait a day.
R="${WASP_ROOT:-}"
U="${R}/usr/local/bin/update.sh"
[ -x "$U" ] || { echo "update.sh not found; the daily sweep will run once it is"; exit 0; }
if [ -n "$R" ]; then echo "(a staged root: the sweep runs on the VM itself)"; exit 0; fi
if "$U" candidate-sweep; then exit 0; fi
echo "Could not check MariaDB now; the daily sweep tries again (doas update.sh candidate-sweep)."
exit 0
