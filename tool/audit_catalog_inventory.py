"""Audit the demo source inventory (not visual parity).

Default mode audits the frozen pinned upstream reference inventory (25 pages,
54 variant sources, 55 variant placements) and requires the pinned upstream
checkout. ``--current-catalog`` audits the complete current Flutter Gallery
catalog (33 component pages, 92 placements, 71 distinct sources, 71 CLI
recipe sources, 38 source-CLI items) using only repositories in this checkout.
The two scopes are deliberately distinct and never presented as equivalent.
"""

import argparse
import hashlib
import json
import re
import runpy
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PIN = "54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
ORIGINAL = ROOT / ".research/original"
EXAMPLE = ROOT / "pkg/droplets_ui/example"
CORE = ROOT / "pkg/droplets_ui"
CLI = ROOT / "pkg/droplets_ui_cli"
ALIASES = {
    "checkbox": "checkbox_basic",
    "switch": "switch_basic",
    "range-slider": "slider_basic",
    "range-slider-colors": "slider_colors",
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def digest_text(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


# Stable browser route identifiers. Existing pinned slugs are preserved so the
# historical reference comparison and the current walkthrough can share names
# without pretending the current 33-page catalog is the pinned 25-page one.
PAGE_SLUGS = {
    "Button": "button",
    "Slide to confirm": "slide-to-confirm",
    "Action Button": "action-button",
    "Tabs": "tabs",
    "Switch": "switch",
    "Checkbox": "checkbox",
    "Badge": "badge",
    "Card": "card",
    "Slider": "slider",
    "Select": "select",
    "Button group": "button-group",
    "Dropdown menu": "dropdown-menu",
    "Popover": "popover",
    "Search": "search",
    "Input": "input",
    "Accordion": "accordion",
    "Toast": "toast",
    "Range slider": "flutter-range",
    "Date Reel": "date-reel",
    "Sweep": "sweep",
    "Menu": "menu",
    "Dialog": "dialog",
    "Surface": "surface",
    "Animated Counter": "animated-counter",
    "Animated Swap": "animated-swap",
    "Animated Reveal": "animated-reveal",
    "Animated Lens": "animated-lens",
    "Settings Card": "settings-card",
    "Media Toolbar": "media-toolbar",
    "Checkout Confirmation": "checkout-confirmation",
    "Gallery Carousel": "gallery-carousel",
    "Carousel": "carousel",
    "Floating Tab Bar": "floating-tab-bar",
}
GUIDE_SLUGS = {
    "Introduction": "introduction",
    "Installation": "installation",
    "Source CLI": "source-cli",
    "Credits": "credits",
    "Building a screen": "layout",
    "For AI agents": "ai",
}
EXPECTED_CURRENT = {
    "componentPages": 33,
    "placements": 92,
    "variantPlacements": 59,
    "distinctSources": 71,
    "cliSources": 71,
    "sourceCliItems": 38,
    "guides": 6,
}


def _unquote(line):
    value = line.strip()
    if value.endswith(","):
        value = value[:-1].strip()
    raw = value.startswith("r")
    if raw:
        value = value[1:]
    if len(value) < 2 or value[0] not in "'\"" or value[-1] != value[0]:
        raise ValueError(f"Expected a Dart string literal: {line!r}")
    body = value[1:-1]
    if raw:
        return body
    return re.sub(
        r"\\(.)",
        lambda m: {
            "n": "\n",
            "r": "\r",
            "t": "\t",
            "'": "'",
            '"': '"',
            "\\": "\\",
            "$": "$",
        }.get(m.group(1), m.group(1)),
        body,
    )


def _parse_entry_chunk(lines):
    strings = []
    widget = None
    for line in lines:
        stripped = line.strip()
        if widget is None and len(strings) < 5:
            if stripped and not stripped.startswith("//"):
                try:
                    strings.append(_unquote(stripped))
                except ValueError:
                    pass
            continue
        match = re.match(r"^(\w+)\(\),$", stripped)
        if widget is None and match:
            widget = match.group(1)
    block = "\n".join(lines)
    source = re.search(r"sourcePath:\s*(?:\n\s*)?'([^']+)'", block)
    if len(strings) != 5 or widget is None:
        raise ValueError(f"Unparsed catalog entry: {lines[:3]!r}")
    slug = strings[4]
    return {
        "title": strings[0],
        "description": strings[1],
        "behavior": strings[2],
        "limit": strings[3],
        "slug": slug,
        "widget": widget,
        "source": source.group(1) if source else f"lib/catalog_demos/{slug}.dart",
    }


def parse_catalog_entries(catalog_text):
    raw = catalog_text.split("const _catalogEntries = [", 1)[1].split("\n];", 1)[0]
    lines = raw.split("\n")
    entries = []
    i = 0
    while i < len(lines):
        match = re.match(r"^(  |      )_Entry\($", lines[i])
        if not match:
            i += 1
            continue
        indent = match.group(1)
        j = i + 1
        block = []
        while j < len(lines) and lines[j] != indent + "),":
            block.append(lines[j])
            j += 1
        if j >= len(lines):
            raise ValueError("Unbalanced _Entry in component_catalog.dart")
        if indent == "  ":
            starts = [k for k, line in enumerate(block) if line == "      _Entry("]
            head = block[: starts[0]] if starts else block
            page = _parse_entry_chunk(head)
            page["variants"] = []
            for a, b in zip(starts, starts[1:] + [len(block)]):
                page["variants"].append(_parse_entry_chunk(block[a:b]))
            entries.append(page)
        else:
            raise ValueError("Variant _Entry appears outside a page")
        i = j + 1
    return entries


def _reference_slugs(example):
    text = (example / "lib/catalog_reference_content.dart").read_text(encoding="utf-8")
    content = text.split(
        "const Map<String, CatalogReferenceContent> catalogReferenceContent = {", 1
    )[1].split("\nconst Map<String, CatalogReferenceGuide>", 1)[0]
    blocks = re.split(
        r'^  "([^"]+)": CatalogReferenceContent\(', content, flags=re.M
    )
    articles = {}
    for key, block in zip(blocks[1::2], blocks[2::2]):
        match = re.search(
            r'^    upstreamSlug:\s*(null|"([^"]+)"),', block, re.M
        )
        if not match:
            raise ValueError(f"Missing upstreamSlug for article {key}")
        articles[key] = None if match.group(1) == "null" else match.group(2)
    guides_text = text.split(
        "const Map<String, CatalogReferenceGuide> catalogReferenceGuides = {", 1
    )[1].rsplit("};", 1)[0]
    blocks = re.split(
        r'^  "([^"]+)": CatalogReferenceGuide\(', guides_text, flags=re.M
    )
    guides = {}
    for key, block in zip(blocks[1::2], blocks[2::2]):
        match = re.search(
            r'^    upstreamSlug:\s*(null|"([^"]+)"),', block, re.M
        )
        if not match:
            raise ValueError(f"Missing upstreamSlug for guide {key}")
        guides[key] = None if match.group(1) == "null" else match.group(2)
    return articles, guides


def current_catalog_manifest(root=ROOT, example=EXAMPLE):
    """Build and verify the complete current Flutter Gallery inventory."""
    catalog_text = (example / "lib/component_catalog.dart").read_text(encoding="utf-8")
    entries = parse_catalog_entries(catalog_text)
    articles, guides_slugs = _reference_slugs(example)
    assert len(entries) == EXPECTED_CURRENT["componentPages"], len(entries)
    placements = [entry for page in entries for entry in [page, *page["variants"]]]
    assert len(placements) == EXPECTED_CURRENT["placements"], len(placements)
    assert sum(len(e["variants"]) for e in entries) == EXPECTED_CURRENT[
        "variantPlacements"
    ]
    sources = sorted({entry["source"] for entry in placements})
    assert len(sources) == EXPECTED_CURRENT["distinctSources"], len(sources)
    assert {page["slug"] for page in entries} == set(articles), (
        set(page["slug"] for page in entries) ^ set(articles)
    )
    assert set(guides_slugs) == set(GUIDE_SLUGS)
    for page in entries:
        for entry in [page, *page["variants"]]:
            path = example / entry["source"]
            if not path.is_file():
                raise ValueError(f"Missing catalog source: {entry['source']}")
            if not re.search(
                rf"\bclass\s+{re.escape(entry['widget'])}\s+extends\b",
                path.read_text(encoding="utf-8"),
            ):
                raise ValueError(
                    f"Catalog widget {entry['widget']} missing from {entry['source']}"
                )
            for child in page["variants"]:
                if child["source"] == entry["source"]:
                    continue

    # Generated CLI recipe manifest must be current and must cover every
    # distinct Gallery demo source with canonical registry IDs only.
    sys.path.insert(0, str(CLI / "tool"))
    build_registry = runpy.run_path(str(CLI / "tool/build_registry.py"))
    gallery_recipes = runpy.run_path(str(CLI / "tool/gallery_recipes.py"))
    recipes = gallery_recipes["resolve"]()
    gallery_commands = json.loads(
        (CLI / "gallery_commands.json").read_text(encoding="utf-8")
    )
    if recipes != gallery_commands:
        raise ValueError(
            "Gallery command manifest is stale; run python3 pkg/droplets_ui_cli/tool/gallery_recipes.py"
        )
    sync = subprocess.run(
        [sys.executable, "-B", str(example / "tool/sync_cli_commands.py"), "--check"],
        capture_output=True,
        text=True,
    )
    if sync.returncode:
        raise ValueError(sync.stderr.strip() or "Generated catalog CLI commands are stale")
    registry = build_registry["make_registry"]()
    items = registry["items"]
    cli_items = sorted(items)
    assert len(cli_items) == EXPECTED_CURRENT["sourceCliItems"], len(cli_items)
    assert sorted(recipes) == sources, (
        set(recipes) ^ set(sources)
    )

    # Validate the CLI route table agrees with the parsed entries, including
    # every repeated placement (for example Menu · Button group).
    routes = gallery_recipes["gallery_routes"]()
    route_pairs = sorted((path, widget) for _, path, widget in routes)
    parsed_pairs = sorted((entry["source"], entry["widget"]) for entry in placements)
    if route_pairs != parsed_pairs:
        raise ValueError("gallery_routes() differs from parsed component_catalog entries")

    # Every source file is included in the manifest by exact SHA-256 bytes.
    source_sha = {path: digest(example / path) for path in sources}
    # Shaders: audit every shader declared by the runtime package, then attach
    # the exact recipe shader list to each placement.
    pubspec = (CORE / "pubspec.yaml").read_text(encoding="utf-8")
    declared = sorted(re.findall(r"^    - shaders/([^\s]+\.frag)\s*$", pubspec, re.M))
    if not declared:
        raise ValueError("No canonical shader declarations in pkg/droplets_ui/pubspec.yaml")
    for name in declared:
        if not (CORE / "shaders" / name).is_file():
            raise ValueError(f"Missing declared shader: {name}")
    shader_manifest = {
        name: {
            "source": f"pkg/droplets_ui/shaders/{name}",
            "releaseAsset": f"assets/packages/droplets_ui/shaders/{name}",
            "sha256": digest(CORE / "shaders" / name),
            "sourceSha256": digest(CORE / "shaders" / name),
            "releaseAssetFormat": "flutter-compiled-json",
            "semanticProof": False,
        }
        for name in declared
    }

    def placement_metadata(entry):
        ids = recipes.get(entry["source"])
        if not ids:
            raise ValueError(f"No CLI recipe for catalog source: {entry['source']}")
        if set(ids) - set(items):
            raise ValueError(f"Unknown CLI item in recipe {entry}: {ids}")
        shaders = sorted(
            {
                s.removeprefix("shaders/droplet/")
                for item in ids
                for s in items[item]["shaders"]
            }
        )
        for name in shaders:
            if name not in declared:
                raise ValueError(f"Recipe {entry['source']} uses undeclared shader: {name}")
            key = f"shaders/droplet/{name}"
            if registry["payload"].get(key) != (CORE / "shaders" / name).read_text(
                encoding="utf-8"
            ):
                raise ValueError(f"Registry shader payload mismatch: {key}")
        path = example / entry["source"]
        return {
            "title": entry["title"],
            "id": entry["slug"],
            "demo": Path(entry["source"]).stem,
            "asset": entry["source"],
            "sha256": digest(path),
            "cliIds": ids,
            "command": "droplet add " + " ".join(ids),
            "shaders": shaders,
        }

    pages = []
    seen_slugs = set()
    for entry in entries:
        title = entry["title"]
        if title not in PAGE_SLUGS:
            raise ValueError(f"Unmapped catalog page title: {title}")
        slug = PAGE_SLUGS[title]
        if slug in seen_slugs:
            raise ValueError(f"Duplicate catalog page slug: {slug}")
        seen_slugs.add(slug)
        hero = placement_metadata(entry)
        variants = []
        for variant in entry["variants"]:
            data = placement_metadata(variant)
            variants.append(data)
        pages.append(
            {
                "slug": slug,
                "title": title,
                "kind": "component",
                "guide": False,
                "family": entry["slug"],
                "upstreamReference": articles[entry["slug"]],
                "heroDemo": hero["demo"],
                "heroAsset": hero["asset"],
                "heroSha256": hero["sha256"],
                "source": hero["asset"],
                "sourceSha256": hero["sha256"],
                "cliIds": hero["cliIds"],
                "command": hero["command"],
                "shaders": hero["shaders"],
                "variants": variants,
            }
        )
    guides = [
        {
            "slug": GUIDE_SLUGS[title],
            "title": title,
            "kind": "guide",
            "guide": True,
            "upstreamReference": guides_slugs[title],
            "variants": [],
        }
        for title in GUIDE_SLUGS
    ]
    # Preserve deterministic ordering and reject missing guide/placement data.
    assert len({p["slug"] for p in guides}) == len(guides)
    assert sum(1 + len(p["variants"]) for p in pages) == EXPECTED_CURRENT["placements"]
    assert len({v["asset"] for p in pages for v in p["variants"]}) > 0
    canonical = {
        "sources": source_sha,
        "shaders": shader_manifest,
        "cliRecipes": {path: recipes[path] for path in sorted(recipes)},
        "cliItems": cli_items,
        "pages": pages,
        "guides": guides,
    }
    source_digest = digest_text(
        json.dumps(canonical, sort_keys=True, separators=(",", ":"))
    )
    return {
        "schema": "catalog_browser_manifest/2",
        "scope": "current-catalog",
        "pin": PIN,
        "sourceDigest": source_digest,
        "pinnedReference": {
            "pin": PIN,
            "kind": "pinned-react-reference",
            "included": False,
            "legacyAuditCommand": "python3 tool/audit_catalog_inventory.py",
            "legacyPages": 25,
            "legacyVariantSources": 54,
            "legacyVariantPlacements": 55,
            "note": (
                "This manifest covers the complete current Flutter Gallery; the "
                "historical pinned React reference inventory is a separate mode "
                "with its own 25-page/54-variant audit."
            ),
        },
        "counts": {
            **EXPECTED_CURRENT,
            "shaderAssets": len(shader_manifest),
        },
        "sources": source_sha,
        "shaders": shader_manifest,
        "shaderAssetValidation": (
            "sourceSha256 binds raw GLSL source; release assets are Flutter-compiled JSON and are "
            "structurally validated (format_version + non-empty backend shader code) with compiled "
            "digests recorded by browser_release_smoke. This is not runtime or source-equivalence proof."
        ),
        "cliItems": cli_items,
        "cliRecipes": {path: recipes[path] for path in sorted(recipes)},
        "pages": pages,
        "guides": guides,
    }


def pinned_inventory(args):
    example = EXAMPLE
    identity = None
    if args.source_identity:
        identity = json.loads(args.source_identity.read_text(encoding="utf-8-sig"))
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
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-identity', type=Path)
    parser.add_argument('--out', type=Path)
    parser.add_argument(
        '--current-catalog',
        action='store_true',
        help='Audit the complete current Flutter Gallery catalog (33 pages / 92 placements).',
    )
    args = parser.parse_args()
    if args.source_identity and args.current_catalog:
        parser.error('--source-identity only applies to the pinned reference inventory')
    result = current_catalog_manifest() if args.current_catalog else pinned_inventory(args)
    encoded = json.dumps(result, indent=2) + '\n'
    if args.out:
        with args.out.open('x', encoding='utf-8') as stream:
            stream.write(encoded)
    else:
        print(encoded, end='')


if __name__ == "__main__":
    main()
