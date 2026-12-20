#!/usr/bin/env python3
"""Write the PHP embedded in WASP's shell scripts out as files, so it can be linted.

10.47. Much of WASP's PHP never sits in a .php file: it is a `php -r '...'`
block run inside the WordPress container, a `wp eval '...'` block, or a
heredoc handed to `wp eval`. PHP 8.5 reports some deprecations when it
compiles code, before any error_reporting() call inside it can hide them, and
the first one found (10.47: a plain read of $http_response_header) was in
seven such blocks and in no .php file at all.

Usage: extract-embedded-php.py OUTDIR
Writes OUTDIR/NNN.php, each starting with a comment naming the script and
line it came from, and prints one line per file: "<file> <script>:<line>".

How a block is cut out of the shell (the same rules as
check-embedded-quotes.py):
  - a block opens at `php -r '` or `wp eval '` (or the tools' _wp/_wpc) and ends at the next single
    quote that is not part of a splice;
  - a splice, '"${VAR}"', closes the shell quote, adds a shell value and
    reopens it; it is replaced with 0, which is valid PHP wherever a value
    can stand (inside a PHP string too);
  - '\\'' is a literal apostrophe;
  - a heredoc whose delimiter contains PHP (<<'PHPEOF') is taken whole.
Shell comment lines are blanked first, so a comment describing the pattern
does not open a block.
"""
import glob, os, re, sys

if len(sys.argv) != 2:
    sys.exit("usage: extract-embedded-php.py OUTDIR")
out = sys.argv[1]
os.makedirs(out, exist_ok=True)

OPEN = re.compile(r"""(?:\bphp(?:\s+-[a-zA-Z]+(?:\s+\S+)?)*?\s+-r|\b(?:_wpc?|wp|wpcli)\b[^'\n]*?\seval)\s*'""")
HEREDOC = re.compile(r"""<<-?\s*'?([A-Z_]*PHP[A-Z_]*)'?\s*\)?\s*\n""")
SPLICE = re.compile(r"""'"[^"]*"'""")

files = sorted(set(glob.glob('payload/**/*.sh', recursive=True))
               | set(glob.glob('lib/*.sh')) | set(glob.glob('hive/**/*.sh', recursive=True))
               | set(glob.glob('payload/bin/*')) )
n = 0
for f in files:
    if not os.path.isfile(f):
        continue
    try:
        raw = open(f, errors='replace').read()
    except OSError:
        continue
    if not raw.startswith('#!') and not f.endswith('.sh'):
        continue
    if raw.startswith('#!') and 'sh' not in raw.split('\n', 1)[0]:
        continue
    src = '\n'.join(re.sub(r'\S', ' ', l) if l.lstrip().startswith('#') else l
                    for l in raw.split('\n'))
    blocks = []
    for m in OPEN.finditer(src):
        i = m.end()
        while i < len(src):
            if src[i] == "'":
                if src.startswith("'\\''", i):
                    i += 4; continue
                if src[i+1:i+2] == '"':           # start of a splice '"...
                    j = src.find('"\'', i + 2)
                    if j < 0:
                        break
                    i = j + 2; continue
                break
            i += 1
        body = raw[m.end():i]
        body = SPLICE.sub('0', body).replace("'\\''", "'")
        blocks.append((src[:m.start()].count('\n') + 1, body))
    for m in HEREDOC.finditer(raw):
        end = re.search(r'^\s*' + re.escape(m.group(1)) + r'\s*$', raw[m.end():], re.M)
        if not end:
            continue
        blocks.append((raw[:m.start()].count('\n') + 1, raw[m.end():m.end() + end.start()]))
    for line, body in blocks:
        if not body.strip() or '$' not in body and '(' not in body:
            continue
        n += 1
        p = os.path.join(out, '%03d.php' % n)
        with open(p, 'w') as fh:
            fh.write('<?php /* %s:%d */ ' % (f, line) + body + '\n')
        print('%s %s:%d' % (p, f, line))
