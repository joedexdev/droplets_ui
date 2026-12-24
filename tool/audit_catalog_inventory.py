"""Audit the pinned demo-to-Flutter source inventory (not visual parity)."""

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PIN = "54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
ORIGINAL = ROOT / ".research/original"
EXAMPLE = ROOT / "pkg/liquidglass_ui/example"
ALIASES = {
    "checkbox": "checkbox_basic",
    "switch": "switch_basic",
    "range-slider": "slider_basic",
    "range-slider-colors": "slider_colors",
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-identity', type=Path)
    parser.add_argument('--out', type=Path)
    args = parser.parse_args()
    example = EXAMPLE
    identity = None
    if args.source_identity:
        identity = json.loads(args.source_identity.read_text(encoding='utf-8-sig'))
        assert identity['pin'] == PIN
        files = identity['files']
        assert len(files) == identity['sourceCount']
        assert hashlib.sha256(json.dumps(files, sort_keys=True, separators=(',', ':')).encode()).hexdigest() == identity['sourceDigest']
        example = Path(identity['staged']) / 'example'
        for relative, expected in files.items():
            path = Path(identity['staged']) / relative
            assert path.is_file() and digest(path) == expected, relative
    head = subprocess.check_output(
        ["git", "-C", str(ORIGINAL), "rev-parse", "HEAD"], text=True
    ).strip()
    assert head == PIN, head
    catalog = (example / "lib/component_catalog.dart").read_text(encoding="utf-8")
    tests = (example / "test/all_catalog_variants_test.dart").read_text(encoding="utf-8")
    content = (ORIGINAL / "src/docs/content.ts").read_text(encoding="utf-8")
    page_blocks = re.split(r"(?m)^    slug: '([^']+)',", content.split("export const pageBySlug")[0])
    pages = []
    for slug, block in zip(page_blocks[1::2], page_blocks[2::2]):
        hero = re.search(r"(?m)^    hero: '([^']+)',", block)
        pages.append({"slug": slug, "hero": hero.group(1) if hero else None})
    assert len(pages) == 25, pages
    assert sum(p["hero"] is not None for p in pages) == 21
    rows = []
    for upstream in sorted((ORIGINAL / "src/docs/demos").glob("*.tsx")):
        stem = ALIASES.get(upstream.stem, upstream.stem.removeprefix("glass-").replace("-", "_"))
        filename = stem + "_demo.dart"
        candidates = list((example / "lib").glob("catalog*_variants/" + filename))
        assert len(candidates) == 1, (upstream.name, candidates)
        local = candidates[0]
        relative = local.relative_to(example).as_posix()
        if identity:
            assert identity['files']['example/' + relative] == digest(local)
        assert relative in catalog, relative
        assert relative in tests, relative
        rows.append({
            "reference": upstream.relative_to(ORIGINAL).as_posix(),
            "referenceSha256": digest(upstream),
            "flutter": relative,
            "flutterSha256": digest(local),
            "registeredAndMountTestedBySource": True,
        })
    assert len(rows) == 54
    assert len({r["flutter"] for r in rows}) == 54
    result = {
        "pin": head, "pages": pages, "variants": rows,
        "scope": "Static inventory and source identity only; not a test run or visual/motion equivalence claim.",
    }
    if identity:
        result['sourceDigest'] = identity['sourceDigest']
        result['sourceIdentitySha256'] = digest(args.source_identity)
    encoded = json.dumps(result, indent=2) + '\n'
    if args.out:
        with args.out.open('x', encoding='utf-8') as stream:
            stream.write(encoded)
    else:
        print(encoded, end='')


if __name__ == "__main__":
    main()
