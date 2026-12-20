#!/usr/bin/env python3
"""Refuse awk's `NR == FNR` two-file idiom in what WASP ships.

10.48. `awk 'NR == FNR { d[$0] = 1; next } !($0 in d)' deletions crontab`
reads the FIRST file as a list and filters the second, unless the first file
is empty: then NR == FNR holds for the second file too, it is read as the
list, and nothing is printed. wasp-upgrade.sh rewrote /etc/crontabs/root that
way, and an upgrade that retired no cron line left a crontab holding only the
lines it added (backups, wp-cron, scans and the operator's own jobs gone).

`FILENAME == ARGV[1]` says what was meant and is right when the first file is
empty, in BusyBox awk, mawk and gawk alike. This check refuses the old idiom
in install.sh, lib/, payload/ and hive/.
"""
import glob, re, sys

PAT = re.compile(r'NR\s*==\s*FNR|FNR\s*==\s*NR')
files = ['install.sh'] + glob.glob('lib/**/*', recursive=True) \
    + glob.glob('payload/**/*', recursive=True) + glob.glob('hive/**/*', recursive=True)
bad = []
for f in sorted(set(files)):
    if f.endswith(('.png', '.svg', '.gz', '.mmdb', '.pyc')):
        continue
    try:
        text = open(f, encoding='utf-8', errors='replace').read()
    except (IsADirectoryError, OSError):
        continue
    for n, line in enumerate(text.split('\n'), 1):
        if line.lstrip().startswith('#'):
            continue
        if PAT.search(line):
            bad.append((f, n, line.strip()[:100]))
if bad:
    print('awk two-file idiom: FOUND %d use(s) of NR == FNR (wrong when the first file is empty;'
          ' use FILENAME == ARGV[1]):' % len(bad))
    for f, n, l in bad:
        print('  %s:%d  %s' % (f, n, l))
    sys.exit(1)
print('awk two-file idiom: CLEAN')
