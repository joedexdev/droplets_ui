#!/usr/bin/env python3
"""Build an isolated Flutter web audit entry from an immutable public git archive.

Mirrors the DropletDocsApp homeBuilder wrapper used by tool/compare_gallery.mjs,
without touching the source checkout or running inside it.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile

PUBLIC_PKG = 'pkg/droplets_ui'
NEW_SIX = (
    'glass-carousel-basic',
    'glass-carousel-vertical',
    'glass-select-search',
    'glass-tabs-vertical',
    'glass-tab-bar-basic',
    'glass-tab-bar-lens',
)
KEY_FILES = (
    'index.html',
    'flutter_bootstrap.js',
    'main.dart.js',
    'main.dart.mjs',
    'main.dart.wasm',
    'version.json',
    'canvaskit/canvaskit.js',
    'canvaskit/canvaskit.wasm',
    'canvaskit/chromium/canvaskit.js',
    'canvaskit/chromium/canvaskit.wasm',
    'canvaskit/skwasm.js',
    'canvaskit/skwasm.wasm',
    'canvaskit/skwasm_heavy.js',
    'canvaskit/skwasm_heavy.wasm',
    'canvaskit/wimp.js',
    'canvaskit/wimp.wasm',
)


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def hash_tree(root: Path) -> dict:
    files = sorted(p for p in root.rglob('*') if p.is_file())
    tree = hashlib.sha256()
    key_hashes = {}
    raw_bytes = 0
    for path in files:
        rel = path.relative_to(root).as_posix()
        data = path.read_bytes()
        raw_bytes += len(data)
        tree.update(rel.encode('utf-8'))
        tree.update(b'\0')
        tree.update(str(len(data)).encode('ascii'))
        tree.update(b'\0')
        tree.update(data)
        if rel in KEY_FILES:
            key_hashes[rel] = sha256_bytes(data)
    return {
        'path': str(root),
        'fileCount': len(files),
        'rawBytes': raw_bytes,
        'treeSha256': tree.hexdigest(),
        'keyFiles': key_hashes,
    }


def git(repo: Path, *args: str) -> str:
    return subprocess.check_output(['git', '-C', str(repo), *args], text=True).strip()


def demo_paths(example_lib: Path, name: str) -> list[str]:
    demo_id = name.removeprefix('glass-').replace('range-slider', 'slider')
    if demo_id in ('slider', 'switch', 'checkbox'):
        demo_id += '-basic'
    filename = demo_id.replace('-', '_') + '_demo.dart'
    matches = []
    for folder in ('catalog_variants', 'catalog_remaining_variants'):
        rel = f'{folder}/{filename}'
        if (example_lib / rel).is_file():
            matches.append(rel)
    return matches


def generate_audit_entry(example_lib: Path, demos: list[str]) -> tuple[str, dict[str, dict[str, str]]]:
    imports = []
    entries = []
    mapping: dict[str, dict[str, str]] = {}
    for name in demos:
        if not re.fullmatch(r'[a-z0-9][a-z0-9-]*', name):
            raise ValueError(f'Unsafe demo name: {name!r}')
        matches = demo_paths(example_lib, name)
        if len(matches) != 1:
            raise ValueError(f'Expected exactly one Flutter demo file for {name}, found: {matches}')
        rel_path = matches[0]
        source = (example_lib / rel_path).read_text(encoding='utf-8')
        match = re.search(r'\bclass\s+(\w+Demo)\s+extends\b', source)
        if not match:
            raise ValueError(f'Could not find *Demo widget class in {rel_path}')
        widget_type = match.group(1)
        imports.append(f"import '{rel_path}';")
        entries.append(f"        '{name}': {widget_type}(),")
        mapping[name] = {'file': rel_path, 'widget': widget_type}

    # Matches tool/compare_gallery.mjs DropletDocsApp homeBuilder wrapper.
    dart_source = (
        '\n'.join(imports)
        + """
import 'package:flutter/widgets.dart';
import 'catalog_appearance.dart';
import 'docs_main.dart';

void main() => runApp(DropletDocsApp(homeBuilder: (context) => ColoredBox(
  color: CatalogAppearance.of(context).isDark
      ? const Color(0xff121315) : const Color(0xffececee),
  child: DefaultTextStyle.merge(
    style: TextStyle(fontFamily: 'Geist', fontSize: 15, height: 1.7,
      color: CatalogAppearance.of(context).foreground),
    child: Center(child: SingleChildScrollView(child: SizedBox(width: double.infinity,
      child: Center(child: const <String, Widget>{
"""
        + '\n'.join(entries)
        + """
      }[Uri.base.queryParameters['demo']]))))),
)));
"""
    )
    return dart_source, mapping


def extract_archive(public_repo: Path, revision: str, destination: Path) -> None:
    destination.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryFile() as archive:
        subprocess.run(
            ['git', '-C', str(public_repo), 'archive', '--format=tar', revision, PUBLIC_PKG],
            stdout=archive,
            check=True,
        )
        archive.seek(0)
        with tarfile.open(fileobj=archive) as tar:
            for item in tar:
                if item.isdir():
                    continue
                path = Path(item.name)
                if not item.isfile() or not path.is_relative_to(PUBLIC_PKG) or '..' in path.parts:
                    raise ValueError(f'Unexpected archive entry: {item.name}')
                target = destination / path
                target.parent.mkdir(parents=True, exist_ok=True)
                extracted = tar.extractfile(item)
                if extracted is None:
                    raise ValueError(f'Could not extract archive entry: {item.name}')
                target.write_bytes(extracted.read())


def parse_build_config(bootstrap_path: Path) -> dict | None:
    if not bootstrap_path.is_file():
        return None
    text = bootstrap_path.read_text(encoding='utf-8')
    match = re.search(r'_flutter\.buildConfig\s*=\s*(\{.*?\});', text, re.DOTALL)
    if not match:
        return None
    try:
        return json.loads(match.group(1))
    except json.JSONDecodeError:
        return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--public', type=Path, required=True, help='Path to public repo (liquidglass_ui_public)')
    parser.add_argument('--out', type=Path, required=True, help='New output directory (must not exist)')
    parser.add_argument('--ref', default='HEAD', help='Git commit/ref to archive from the public repo')
    parser.add_argument('--demos', default=','.join(NEW_SIX), help='Comma-separated demo names (default: new six)')
    parser.add_argument('--wasm', action=argparse.BooleanOptionalAction, default=True,
                        help='Build with --wasm (default: true; pass --no-wasm for dart2js-only)')
    parser.add_argument('--release', action=argparse.BooleanOptionalAction, default=True,
                        help='Build with --release (default: true)')
    parser.add_argument('--enforce-lockfile', action=argparse.BooleanOptionalAction, default=True,
                        help='Run flutter pub get --enforce-lockfile before building')
    parser.add_argument('--no-build', action='store_true',
                        help='Extract archive and generate audit entrypoint without running flutter build')
    args = parser.parse_args()

    public_repo = args.public.resolve()
    out_dir = args.out.resolve()
    if out_dir.exists():
        raise FileExistsError(f'Output directory already exists: {out_dir}')
    demos = list(dict.fromkeys(d.strip() for d in args.demos.split(',') if d.strip()))
    if not demos:
        raise ValueError('At least one demo name is required')

    revision = git(public_repo, 'rev-parse', '--verify', f'{args.ref}^{{commit}}')
    extract_archive(public_repo, revision, out_dir)

    example_dir = out_dir / PUBLIC_PKG / 'example'
    example_lib = example_dir / 'lib'
    if not example_lib.is_dir():
        raise ValueError(f'Expected archived example lib directory at {example_lib}')

    dart_source, mapping = generate_audit_entry(example_lib, demos)
    entry_rel = 'lib/component_audit_main.dart'
    entry_path = example_dir / entry_rel
    entry_path.write_text(dart_source, encoding='utf-8')

    pub_cmd = None
    build_cmd = None
    web_dir = example_dir / 'build' / 'web'
    if not args.no_build:
        if args.enforce_lockfile:
            pub_cmd = ['flutter', 'pub', 'get', '--enforce-lockfile']
            subprocess.run(pub_cmd, cwd=example_dir, check=True)
        build_cmd = ['flutter', 'build', 'web', '--no-pub', '--no-web-resources-cdn']
        if args.release:
            build_cmd.append('--release')
        if args.wasm:
            build_cmd.append('--wasm')
        else:
            build_cmd.append('--no-wasm-dry-run')
        build_cmd.extend(['-t', entry_rel])
        subprocess.run(build_cmd, cwd=example_dir, check=True)

    metadata = {
        'schema': 'build_component_audit/1',
        'publicRepo': str(public_repo),
        'publicCommit': revision,
        'refRequested': args.ref,
        'demos': demos,
        'demoMapping': mapping,
        'entryFile': entry_rel,
        'entrySha256': sha256_bytes(dart_source.encode('utf-8')),
        'wasm': args.wasm,
        'release': args.release,
        'noWebResourcesCdn': True,
        'pubCommand': pub_cmd,
        'buildCommand': build_cmd,
        'wrapperSource': 'Matches tool/compare_gallery.mjs DropletDocsApp homeBuilder wrapper',
        'webBuild': hash_tree(web_dir) if web_dir.is_dir() else None,
        'flutterBuildConfig': parse_build_config(web_dir / 'flutter_bootstrap.js'),
    }
    meta_path = out_dir / 'audit-build.json'
    meta_path.write_text(json.dumps(metadata, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({
        'publicCommit': revision,
        'outDir': str(out_dir),
        'webDir': str(web_dir) if web_dir.is_dir() else None,
        'demos': demos,
        'wasm': args.wasm,
        'metadata': str(meta_path),
    }, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
