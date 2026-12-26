#!/bin/sh
# step: room for every PHP file of a large site in the compiled-code cache
#
# 10.66. Written into the VM's own php-conf/security.ini, unless somebody set
# these already. PHP reads them when the container next starts, so nothing is
# restarted here.
F="${WASP_ROOT:-}/home/wpuser/wp/php-conf/security.ini"
[ -f "$F" ] || { echo "no $F: nothing to change"; exit 0; }
if grep -q '^[[:space:]]*opcache\.' "$F"; then echo "nothing to change"; exit 0; fi
# In place: the container has this very file mounted.
cat >> "$F" <<'INI'

; The compiled-code cache (WASP 10.66): room for about 10,000 PHP files.
opcache.memory_consumption = 192
opcache.interned_strings_buffer = 16
opcache.max_accelerated_files = 16000
INI
echo "PHP's compiled-code cache is larger from the next restart of WordPress (doas wp-hardening.sh restart-wp)"
exit 0
