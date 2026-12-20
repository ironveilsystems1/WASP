#!/bin/sh
# step: put back cron lines an upgrade removed by mistake (an empty delete list kept only the added lines)
#
# 10.48. wasp-upgrade.sh up to 10.47 rewrote /etc/crontabs/root with
#   awk 'NR == FNR { d[$0] = 1; next } !($0 in d)' cron.del crontab
# When an upgrade retired no cron line, cron.del was empty, awk read the
# crontab as the delete list, and the new crontab held only the lines that
# upgrade added: the nightly backup, wp-cron, the scans, the alerts and the
# operator's own jobs were gone, and nothing said so. Found by upgrading a
# 10.26-built VM in test/test-upgrade-from-old.sh.
#
# A VM upgraded by a tool from before 10.48 runs THAT tool's cron step before
# this one, so this step repairs what it may just have done, and what an
# earlier upgrade may have done:
#   - every line this release's cron file ships is present, unless the same
#     command is there with another schedule (the operator's choice, kept)
#   - lines the crontab had before (the newest upgrade backup that holds a
#     fuller crontab) come back, unless retired or already there in some form
#   - nothing present is removed; the crontab it replaces is kept beside it
# Run again, it finds nothing to do.
R="${WASP_ROOT:-}"
CT="$R/etc/crontabs/root"
CRON="$R/etc/wp-install/payload/cron/wordpress-vm.cron"
RET="$R/etc/wp-install/payload/upgrade/cron-retired.txt"
BK="$R/var/lib/wasp-upgrade/backups"
[ -f "$CRON" ] || { echo "no staged cron file; skipped"; exit 0; }
[ -f "$CT" ] || : > "$CT"
W=$(mktemp -d) || exit 1
trap 'rm -rf "$W"' EXIT INT TERM

_lines() { [ -r "$1" ] && grep -v '^[[:space:]]*#' "$1" | grep -v '^[[:space:]]*$'; return 0; }
_cmd()   { awk '{ $1 = $2 = $3 = $4 = $5 = ""; sub(/^ +/, ""); print }'; }

_lines "$CT" > "$W/now"
_cmd < "$W/now" | sort -u > "$W/now.cmd"
_lines "$RET" | sort -u > "$W/retired"

# A line is wanted back when it is not there exactly, not retired, and its
# command is not there with another schedule.
_wanted() {   # file of candidate lines -> stdout
  while IFS= read -r _l; do
    grep -qxF -- "$_l" "$W/now" && continue
    grep -qxF -- "$_l" "$W/retired" && continue
    _c=$(printf '%s\n' "$_l" | _cmd)
    grep -qxF -- "$_c" "$W/now.cmd" && continue
    printf '%s\n' "$_l"
  done < "$1"
}

_lines "$CRON" > "$W/ship"
_wanted "$W/ship" > "$W/add.ship"

# The crontab before an upgrade: the newest backup whose crontab holds more
# lines than the crontab now. An upgrade that emptied it backed it up first.
: > "$W/add.old"; _from=""
if [ -d "$BK" ]; then
  _n_now=$(grep -c . "$W/now")
  for _b in $(ls -1 "$BK"/*.tar.gz 2>/dev/null | sort -r); do
    tar -xzf "$_b" -O etc/crontabs/root > "$W/old" 2>/dev/null || continue
    _lines "$W/old" > "$W/old.l"
    [ "$(grep -c . "$W/old.l")" -gt "$_n_now" ] || continue
    _wanted "$W/old.l" > "$W/add.old"; _from=${_b##*/}
    break
  done
fi
# Shipped lines first, then the rest of the old crontab, each line once.
cat "$W/add.ship" "$W/add.old" | awk '!seen[$0]++' > "$W/add"

# The same job twice: a line appended again by a hand-pasted upgrade block
# (before 10.18) runs twice at the same minute; on a field VM the nightly
# database backup started four copies of itself. The first copy stays.
_dups=$(_lines "$CT" | sort | uniq -d)

if [ ! -s "$W/add" ] && [ -z "$_dups" ]; then
  echo "cron has every line it should, each once; nothing to do"
  exit 0
fi
cp -p "$CT" "$CT.bak-10.48" 2>/dev/null || cp "$CT" "$CT.bak-10.48" || { echo "could not back up $CT; left alone"; exit 1; }
{
  # Comments and blank lines are kept as they are; a job line only once.
  awk '/^[[:space:]]*(#|$)/ { print; next } !seen[$0]++' "$CT"
  if [ -s "$W/add" ]; then
    printf '# Put back by the 10.48 upgrade step (an earlier upgrade removed them)\n'
    cat "$W/add"
  fi
} > "$W/new"
cat "$W/new" > "$CT" && chmod 0600 "$CT" || { echo "could not write $CT; the previous one is $CT.bak-10.48"; exit 1; }
if [ -s "$W/add" ]; then
  echo "cron: $(grep -c . "$W/add.ship") shipped line(s) and $(awk 'FILENAME == ARGV[1] { s[$0] = 1; next } !($0 in s)' "$W/add.ship" "$W/add" | grep -c .) earlier line(s) put back${_from:+ (from the upgrade backup ${_from})}"
  sed 's/^/  + /' "$W/add"
fi
if [ -n "$_dups" ]; then
  echo "cron: $(printf '%s\n' "$_dups" | grep -c .) job(s) listed more than once, now once each:"
  printf '%s\n' "$_dups" | sed 's/^/  = /'
fi
echo "previous crontab: root.bak-10.48"
exit 0
