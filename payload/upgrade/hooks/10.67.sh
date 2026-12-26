#!/bin/sh
# step: a limit on Apache's workers that fits the container's memory
#
# 10.67. Apache may start 150, and 768 MB holds about 30: a burst of visitors had
# workers killed and pages lost. Added to the VM's own wp-security.conf unless a
# limit is there already. Apache reads it when the container next starts.
F="${WASP_ROOT:-}/home/wpuser/wp/apache-conf/wp-security.conf"
[ -f "$F" ] || { echo "no $F: nothing to change"; exit 0; }
if grep -qi '^[[:space:]]*MaxRequestWorkers' "$F"; then echo "nothing to change"; exit 0; fi
# In place: the container has this very file mounted.
cat >> "$F" <<'CONF'

# Requests worked on at once (WASP 10.67). The others wait their turn.
<IfModule mpm_prefork_module>
    MaxRequestWorkers 16
</IfModule>
KeepAliveTimeout 2
CONF
echo "Apache works on 16 requests at once from the next restart of WordPress (doas wp-hardening.sh restart-wp)"
exit 0
