#!/usr/bin/env python3
"""
check-transfer-zip.py — the WASP Site Transfer plugin's zip matches its source.

payload/lib/wasp-transfer.zip is what an operator uploads to the OLD site
(Plugins > Add New > Upload Plugin accepts only a zip, and a WordPress VM has
nothing that writes one). It must hold exactly wasp-transfer/wasp-transfer.php,
byte for byte the file in payload/lib/. A zip left behind after the PHP changed
would put an older plugin on client sites than the one the tests ran.

  python3 test/check-transfer-zip.py           check
  python3 test/check-transfer-zip.py --write   rebuild it (deterministic: fixed
                                               timestamp, so the same source
                                               always gives the same zip)
"""
import os, sys, zipfile, io

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "payload", "lib", "wasp-transfer.php")
ZIP = os.path.join(ROOT, "payload", "lib", "wasp-transfer.zip")
NAME = "wasp-transfer/wasp-transfer.php"


def build(data):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        zi = zipfile.ZipInfo(NAME, date_time=(2026, 1, 1, 0, 0, 0))
        zi.external_attr = 0o644 << 16
        zi.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(zi, data)
    return buf.getvalue()


data = open(SRC, "rb").read()
if "--write" in sys.argv:
    open(ZIP, "wb").write(build(data))
    print("check-transfer-zip: wrote", ZIP)
    sys.exit(0)
if not os.path.exists(ZIP):
    print("check-transfer-zip: FAIL\n  payload/lib/wasp-transfer.zip is missing: python3 test/check-transfer-zip.py --write")
    sys.exit(1)
with zipfile.ZipFile(ZIP) as z:
    names = z.namelist()
    if names != [NAME]:
        print("check-transfer-zip: FAIL\n  the zip holds %r, not only %s" % (names, NAME))
        sys.exit(1)
    if z.read(NAME) != data:
        print("check-transfer-zip: FAIL\n  the zip's plugin differs from payload/lib/wasp-transfer.php:"
              "\n  python3 test/check-transfer-zip.py --write")
        sys.exit(1)
if open(ZIP, "rb").read() != build(data):
    print("check-transfer-zip: FAIL\n  the zip is not the deterministic build: python3 test/check-transfer-zip.py --write")
    sys.exit(1)
print("check-transfer-zip: OK")
