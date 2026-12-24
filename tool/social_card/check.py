"""Offline smoke check. Run from the repository root with python3 tool/social_card/check.py.
Optionally supply a downloaded or built index.html and downloaded preview JPEG."""
from html.parser import HTMLParser
from pathlib import Path
from struct import unpack
import sys
from urllib.parse import urljoin

class Head(HTMLParser):
    def __init__(self):
        super().__init__()
        self.in_head = False
        self.meta, self.canonical, self.scripts = {}, [], []
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "head":
            self.in_head = True
        if self.in_head and tag == "meta":
            key = a.get("property", a.get("name"))
            if key:
                assert key not in self.meta, "Duplicate meta tag: " + key
                self.meta[key] = a.get("content", "")
        if self.in_head and tag == "link" and a.get("rel") == "canonical":
            self.canonical.append(a.get("href"))
        if tag == "script":
            self.scripts.append(a.get("src"))
    def handle_endtag(self, tag):
        if tag == "head":
            self.in_head = False

def jpeg_size(p):
    with p.open("rb") as f:
        assert f.read(2) == b"\xff\xd8", "Not a JPEG"
        while f.read(1) == b"\xff":
            tag = f.read(1)
            while tag == b"\xff":
                tag = f.read(1)
            n, = unpack(">H", f.read(2))
            if tag in (b"\xc0", b"\xc1", b"\xc2"):
                _, h, w = unpack(">BHH", f.read(5))
                return w, h
            f.seek(n-2, 1)
    raise ValueError("JPEG dimensions not found")

web = Path("pkg/droplets_ui/example/web")
base = "https://droplets.makerr.site/"
rel = "social/droplets-ui-card-v1.jpg"
index, image = ((Path(sys.argv[1]), Path(sys.argv[2])) if len(sys.argv) == 3 else
                (web/"index.html", web/rel))
head = Head()
head.feed(index.read_text())
m = head.meta
assert head.canonical == [base] and m["og:url"] == base
assert m["og:type"] == "website" and m["twitter:card"] == "summary_large_image"
assert m["og:site_name"] == "Droplets UI"
for key in ("title", "description", "image", "image:alt"):
    assert m["og:"+key] and m["og:"+key] == m["twitter:"+key]
assert m["og:description"] == m["description"]
assert m["og:image"] == urljoin(base, rel) and m["og:image:type"] == "image/jpeg"
assert jpeg_size(image) == (int(m["og:image:width"]), int(m["og:image:height"])) == (1200, 630)
assert image.stat().st_size < 300000, "Keep it small for chat applications"
assert head.scripts == ["flutter_bootstrap.js"]
print("PASS: static canonical + OG + X large card; real 1200x630 JPEG; unchanged Flutter entry point.")
