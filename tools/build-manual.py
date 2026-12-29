#!/usr/bin/env python3
"""build-manual.py: docs/manual/ as one branded PDF.

    python3 tools/build-manual.py [out.pdf]     needs the Python packages markdown-it-py and playwright, and Chrome or Chromium

The text is the chapters as they are; nothing is written twice. Diagrams are printed
still, with their steps as a numbered list. Links between chapters stay inside the
PDF, and links to anything else in the repository go to GitHub.
"""
import base64, html, importlib.util, pathlib, re, shutil, subprocess, sys, tempfile
from markdown_it import MarkdownIt
R = pathlib.Path(__file__).resolve().parent.parent; M = R / "docs/manual"
sp = importlib.util.spec_from_file_location("diagrams", R / "tools/diagrams.py"); dg = importlib.util.module_from_spec(sp); sp.loader.exec_module(dg)
VER = re.search(r'^WASP_RELEASE="([^"]+)"', (R / "install.sh").read_text(), re.M)[1]
DATE = re.search(r"\*As of [\d.]+ \((\d{4}-\d\d-\d\d)\)", (R / "TODO.md").read_text())[1]
out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else f"WASP-Manual-{VER}.pdf").resolve()
GH = "https://github.com/ironveilsystems1/WASP/blob/main/"
b64 = lambda p: base64.b64encode((R / p).read_bytes()).decode()
def pic(m):
    d = next(x for x in dg.ALL if x.name == m[1]); svg = base64.b64encode(dg.draw(d, still=True).encode()).decode()
    return f'\n<figure><img src="data:image/svg+xml;base64,{svg}"><ol>' + "".join(f"<li>{html.escape(dg.full(c[0]))}</li>" for c in d.st) + "</ol></figure>\n"
ch = sorted(M.glob("[0-9]*.md")); body = []; toc = []
for f in ch:
    s = re.sub(r"<!-- diagram:([a-z]+) -->.*?<!-- /diagram -->", pic, f.read_text(), flags=re.S)
    def link(m):
        t = m[1]
        if re.match(r"https?:|#|mailto:", t): return m[0]
        p, _, a = t.partition("#"); q = (M / p).resolve()
        if q.parent == M and q.name[:2].isdigit(): return f'href="#c{q.name[:2]}"'
        return f'href="{GH}{q.relative_to(R)}{"#" + a if a else ""}"'
    # GitHub's coloured notes, as coloured boxes; screens, inside the PDF.
    h = MarkdownIt("commonmark", {"html": True}).enable("table").render(s)
    h = re.sub(r"<blockquote>\s*<p>\[!(\w+)\]\s*", lambda m: f'<blockquote class="{m[1].lower()}"><p>', h)
    h = re.sub(r'<p><img src="\.\./([^"]+\.svg)" alt="([^"]*)" ?/?></p>', lambda m: f'<div class="screen"><img alt="{m[2]}" src="data:image/svg+xml;base64,{b64("docs/" + m[1])}"></div>', h)
    h = h.replace("<li>[ ] ", '<li class="todo">').replace("<details>", '<div class="answers">').replace("</details>", "</div>").replace("<summary>", "<h3>").replace("</summary>", "</h3>"); h = re.sub(r'href="([^"]+)"', link, h)
    t = re.match(r"# (\d+)\. (.*)", s); n = f.name[:2]
    h = re.sub(r"<h1>.*?</h1>", f'<h1 id="c{n}"><span>{int(t[1]):02d}</span>{html.escape(t[2])}</h1>', h, count=1)
    toc.append(f'<li><a href="#c{n}"><b>{int(t[1]):02d}</b>{html.escape(t[2])}</a></li>'); body.append(f"<section>{h}</section>")
face = "".join(f'@font-face{{font-family:"{k[0]}";font-weight:{k[1]};src:url(data:font/woff2;base64,{b64("docs/assets/fonts/" + v + ".woff2")})}}' for k, v in dg.F.items())
css = face + '''@page{size:A4;margin:16mm 18mm 17mm}@page cover{margin:0}*{box-sizing:border-box}
body{font:400 11pt/1.45 "Space Grotesk",sans-serif;color:#22221f;margin:0;-webkit-print-color-adjust:exact}
.cover{page:cover;height:297mm;background:#121211;color:#f1efe8;padding:34mm 24mm;break-after:page;position:relative}
.cover .seal{width:46mm;background:#f1ece0;border-radius:3mm;padding:3mm;display:block;margin-bottom:26mm}
.cover small{font:600 11pt "Chakra Petch";letter-spacing:.28em;color:#d98324}.cover h1{font:600 46pt/1.05 "Chakra Petch";margin:5mm 0 6mm;border:0;padding:0;color:#f1efe8;break-before:auto}
.cover p{font-size:14pt;color:#b9b5aa;max-width:125mm;margin:0}.cover footer{position:absolute;left:24mm;right:24mm;bottom:22mm;border-top:.4mm solid #3a3a36;padding-top:5mm;font:400 10pt "IBM Plex Mono";color:#a5a298;display:flex;justify-content:space-between}
.toc h2{font:600 22pt "Chakra Petch";margin:0 0 6mm;border:0}.toc ol{list-style:none;padding:0;margin:0}.toc li{border-bottom:.2mm solid #dad6cb}.toc a{display:block;padding:2.3mm 0;color:#22221f;text-decoration:none;font-size:12pt}.toc b{font-family:"Chakra Petch";color:#b3640f;display:inline-block;width:14mm}
.note{margin-top:8mm;font-size:9.5pt;color:#5d5a52}
h1{font:600 25pt/1.15 "Chakra Petch";break-before:page;margin:0 0 7mm;padding-bottom:4mm;border-bottom:.7mm solid #d98324}h1 span{color:#b3640f;margin-right:5mm}
h2{font:600 14.5pt/1.25 "Chakra Petch";margin:7mm 0 2.5mm;break-after:avoid}h3{font:600 12pt "Chakra Petch";break-after:avoid}
strong{font-weight:600}a{color:#8f4f0a}p,li{orphans:3;widows:3}ul,ol{padding-left:6mm}li{margin:1mm 0}
code{font:400 9pt "IBM Plex Mono",monospace;background:#f1eee6;padding:.2mm 1mm;border-radius:.7mm;overflow-wrap:anywhere}
pre{background:#1a1a18;border-left:1mm solid #d98324;padding:3mm 4mm;border-radius:1mm;break-inside:avoid}pre code{color:#f1efe8;background:none;padding:0;white-space:pre-wrap;font-size:7.9pt}
table{width:100%;border-collapse:collapse;margin:3mm 0 5mm;font-size:9.5pt}th{text-align:left;font:600 9.5pt "Chakra Petch";border-bottom:.5mm solid #22221f;padding:1.4mm 3mm 1.4mm 0}td{border-bottom:.2mm solid #dad6cb;padding:1.7mm 3mm 1.7mm 0;vertical-align:top}tr{break-inside:avoid}thead{display:table-header-group}td:last-child,th:last-child{padding-right:0}
.green{color:#1a7f37;font-weight:600}.yellow{color:#9a6700;font-weight:600}.red{color:#c62828;font-weight:600}.blue{color:#0b63c4;font-weight:600}.grey{color:#77736a}
blockquote{margin:4mm 0;padding:2.5mm 4mm;border-left:1.2mm solid #77736a;background:#f4f2ec;border-radius:1mm;break-inside:avoid}blockquote p{margin:1.2mm 0}blockquote ol{margin:1.5mm 0}
.tip{border-color:#1a7f37;background:#eaf6ec}.note{}blockquote.note{border-color:#0b63c4;background:#e9f1fb;font-size:inherit;color:inherit;margin:4mm 0}.important{border-color:#7c4dbd;background:#f2ecfa}.warning{border-color:#c98a00;background:#fdf5e0}.caution{border-color:#c62828;background:#fdecea}
h2+p:has(em:only-child){break-after:avoid}.screen{margin:4mm 0;break-inside:avoid;text-align:center}.screen img{width:78%}.todo{list-style:none;margin-left:-5mm}.todo::before{content:"";display:inline-block;width:3mm;height:3mm;border:.35mm solid #22221f;border-radius:.5mm;margin-right:2.5mm;vertical-align:-.3mm}.answers{break-before:page}
figure{margin:4mm 0 5mm;break-inside:avoid}figure img{width:100%;display:block;border-radius:1.5mm}figure ol{columns:2;column-gap:8mm;font-size:8.8pt;color:#5d5a52;margin:2.5mm 0 0;padding-left:5mm}figure li{break-inside:avoid;margin:.5mm 0}'''
doc = f'''<!DOCTYPE html><html lang="en"><meta charset="utf-8"><title>WASP Manual {VER}</title><style>{css}</style>
<div class="cover"><img class="seal" src="data:image/svg+xml;base64,{b64("docs/wasp-seal.svg")}"><small>IRONVEIL SYSTEMS</small><h1>The WASP<br>manual</h1><p>Installing, moving a site in, and looking after it.</p><footer><span>Release {VER}</span><span>{DATE}</span><span>ironveil.systems</span></footer></div>
<div class="toc"><h2>Contents</h2><ol>{"".join(toc)}</ol><p class="note">Commands are typed on the VM, over SSH, as your admin user. Words in &lt;angle brackets&gt; are yours to fill in. Every command here is checked against the code of this release. If your VM runs another release, use the manual of that one.</p></div>{"".join(body)}</html>'''
ch_ = next((c for c in ("google-chrome", "chromium", "chromium-browser") if shutil.which(c)), None) or sys.exit("needs Chrome or Chromium")
with tempfile.TemporaryDirectory() as t:
    p = pathlib.Path(t) / "m.html"; p.write_text(doc)
    from playwright.sync_api import sync_playwright
    with sync_playwright() as w:
        b = w.chromium.launch(executable_path=shutil.which(ch_), args=["--no-sandbox"]); g = b.new_page(); g.goto(p.as_uri()); g.wait_for_timeout(500)
        g.pdf(path=str(out), prefer_css_page_size=True, print_background=True, display_header_footer=True, header_template="<span></span>", outline=True, tagged=True,
              footer_template=f'<div style="width:100%;font:7pt sans-serif;color:#8a867b;padding:0 18mm;display:flex;justify-content:space-between"><span>WASP {VER} &middot; IronVeil Systems</span><span class="pageNumber"></span></div>'); b.close()
print(f"{out} ({out.stat().st_size // 1024} KB)")
