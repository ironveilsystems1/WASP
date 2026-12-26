#!/bin/sh
# step: ten Apache workers instead of 10.67's sixteen
#
# 10.68. Measured on a VM: on a site with many plugins sixteen reached the
# container's 768 MB and one was killed; ten served more pages in half of it.
# Only the number 10.67 wrote is changed. Apache reads it when the container
# next starts.
F="${WASP_ROOT:-}/home/wpuser/wp/apache-conf/wp-security.conf"
[ -f "$F" ] || { echo "no $F: nothing to change"; exit 0; }
grep -q '^    MaxRequestWorkers 16$' "$F" || { echo "nothing to change"; exit 0; }
_t=$(mktemp) || exit 1
# Written into the same file: the container has this very one mounted.
sed 's/^    MaxRequestWorkers 16$/    MaxRequestWorkers 10/' "$F" > "$_t" && cat "$_t" > "$F"; _r=$?
rm -f "$_t"
[ "$_r" = 0 ] || { echo "could not write $F" >&2; exit 1; }
echo "Apache works on 10 requests at once from the next restart of WordPress (doas wp-hardening.sh restart-wp)"
exit 0
