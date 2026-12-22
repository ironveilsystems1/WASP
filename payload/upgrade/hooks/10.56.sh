#!/bin/sh
# step: short names for tools that came with an upgrade (wasp-wp, not only wasp-wp.sh)
#
# 10.56. The installer links every /usr/local/bin/<tool>.sh to <tool>, and the
# documentation and WASP's own hints use the short name. Upgrades never made the
# links, so a VM built before 10.45 had no `wasp-wp`. Only missing names are
# made; a real program of the same name, or a link someone made, is left alone.
R="${WASP_ROOT:-}"
n=0
for t in "${R}"/usr/local/bin/*.sh; do
  [ -f "$t" ] || continue
  b="${t%.sh}"
  if [ -e "$b" ] || [ -L "$b" ]; then continue; fi
  ln -s "${t#"$R"}" "$b" && n=$((n + 1))
done
if [ "$n" -gt 0 ]; then echo "${n} short name(s) added"; else echo "every tool already has its short name"; fi
exit 0
