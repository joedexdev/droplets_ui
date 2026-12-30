#!/usr/bin/env python3
"""Offline, fail-closed checks of the *known* notice and lock inventory.

No dependencies, downloads, builds, or license decisions. This is not a
transitive license scanner, legal approval, or proof of runtime privacy.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = Path('pkg/droplets_ui/example')
LOCK_DIRS = (
    Path('pkg/droplets_ui'), EXAMPLE, Path('pkg/droplets_ui_gpu'),
    Path('pkg/droplets_ui_gpu/example'), Path('experiments/flutter_gpu_probe'),
    Path('tool/api_snapshot'), Path('experiments/clean_consumer'),
    Path('experiments/widgets_consumer'), Path('experiments/production_gpu_candidate'),
    Path('pkg/droplets_ui_cli'),
)
LOCKS = tuple(p / 'pubspec.lock' for p in LOCK_DIRS)
API_LOCK = Path('tool/api_snapshot/pubspec.lock')
CLI_LOCK = Path('pkg/droplets_ui_cli/pubspec.lock')
CONSUMER_LOCK = Path('experiments/clean_consumer/pubspec.lock')
PROBE_LOCK = Path('experiments/flutter_gpu_probe/pubspec.lock')
WIDGETS_LOCK = Path('experiments/widgets_consumer/pubspec.lock')
GPU_CANDIDATE_LOCK = Path('experiments/production_gpu_candidate/pubspec.lock')
CONSUMER_PATH_LOCKS = (CONSUMER_LOCK, WIDGETS_LOCK, GPU_CANDIDATE_LOCK)
NON_MATERIAL_LOCKS = (
    WIDGETS_LOCK, PROBE_LOCK, GPU_CANDIDATE_LOCK,
    Path('pkg/droplets_ui_gpu/pubspec.lock'), Path('pkg/droplets_ui_gpu/example/pubspec.lock'),
)
API_BASELINE = Path('docs/public-api-snapshot.json')
REQUIRED_CI_FILES = (*LOCKS, API_BASELINE)
PINS = {
    'Original Liquid Glass': ('54339a38f2c8df4fd52243ece1e813cc4eeeaa86', 'MIT'),
    'liquid_glass_renderer': ('9292da98aa1b07953cab098b725a988546f22414', 'Apache-2.0'),
    'g1455': ('9b0f62827c64618648b39772117969bafa7c51a1', 'MIT'),
    'liquid_glass_widgets': ('7f6370053d5562356c6a677e6ade81d54a2431ae', 'MIT'),
    'Liquidum': ('a0541304526209c00b9a62a98cac5a29793bda14', 'MIT'),
    'liquid_glass_easy': ('ba732aa38927a05c2a8604f843fa4bb54b87fb14', 'MIT'),
}
# Known Git objects verified locally in the pinned research audit. Research
# clones are ignored and not needed by the normal source-only CI gate.
LEDGER_BLOBS = (
    '5ebf61bea63c5331eace3da26f68300aedfcf5bf',  # original/LICENSE
    'e0911f651fce0d6c1c388727db532fb1352c9777',  # original engine
    '09fe556b18af74ab27cd1f99133ba0950166f003',  # docs content
    '0f64b0b7c43f0f401d034d818007cc2004268ccf',  # wave model
    'e7731e596e6892683eea238bbe95e086d4e465fd',  # wave renderer
    '03be4609c51ca72f85982a4275be45a9eb4ec404',  # glimm credit, not full license
    '7723c112b570cc1b605c1ac25c4d941b2308535e',  # Gather glimm credit
    '198b63fce407bdbfa1abac970a841b2dcf544259',  # Action Button glimm credit
    '2189933ee1517e6d721cd51decf8746a8b918970',  # easy/LICENSE
    '73ec6432441fb9d0add7f9562723dbfc62a8b214',  # g1455/LICENSE
    '5ceee0025da23d2cd5fd14b28569708a8db4db2b',  # g1455 JetBrains OFL
    '5d1ba60e2c95ce9e8cced6f3cf81dd6766d7e0a3',  # liquidum/LICENSE
    'd645695673349e3947e8e5ae42332d0ac3164cd7',  # renderer Apache
    'c6823b81eb845db89cee59cbbc7ee0b0b63d86ec',  # renderer Flutter
    'ec06489ef8ef188606a752db030b0911559ab962',  # renderer Inigo Quilez
    '92b3e58b471c57fa9e7a06bd289cdd61971cab0b',  # widgets LICENSE
    'c48155487ef60ed6114a71f0dba922a0915ef46c',  # widgets THIRD_PARTY_NOTICES
    '439ee8bbbe77993dab38b8534287febc05800677',  # widgets engine LICENSE
    '3b6cbb3b36ac07069892560eba87f22429fce27b',  # widgets engine attribution
)
# SHA-256 of complete text blocks after CRLF -> LF normalization. Geist's
# source license has no final newline; the Markdown fence adds exactly one.
GLIMM_LICENSE_SHA256 = '77857966ba6e2e8d39cbc9f910f3044568d8b4ea52da9c87b03fd9e64f648f55'
OWN_MIT_SHA256 = '6d3730e2caf4d9b240509597edf003fc70589af3ea8d305275db015d48f469ae'
CHANHDAI_MIT_SHA256 = '492348d60f5e00a28e825dcb58729408b5ce129b183e51f30c4fb60a255391f9'
GLISSE_MIT_SHA256 = '4fcead1e6b34b82b09d371837c43d1215264e7c433386a5099d909a3bea4c463'
CORE_BLOCKS = (
    'd2efc5797d974d50e4a7e6270bd6564be163ce3406d58398c5ddbc886e08d669',
    '4d2eb25092e7d8c08bd49abbfb6b32aeb7e2170dfa0cc76a3099a4f8659135db',
    GLIMM_LICENSE_SHA256,
    CHANHDAI_MIT_SHA256,
    GLISSE_MIT_SHA256,
    '420f7739f169097f0aad1242045169cd643c8f1d94e62866fad265ae4c369b7d',
)
EXAMPLE_BLOCKS = CORE_BLOCKS + (
    '6a873c900f584109b13ae0aaf81d6e3cf0a68751a216b03f7b6c68d547057bb4',
    'f524c75cf03ff7554b96d9b9417081dcab3b4a8ee73c1fae215fb8c79a475030',
    '1658d8213209df7b9b86dfc05d724ede48d00dbc27abc15976ec7adec9601cde',
    'f8a3eac9fd2ae94f18a2bf0459e57d90da539f015a7ec4ad6186a5ca33a6aa9a',  # NumberFlow 0.6.2 MIT
)
ASSETS = {
    'assets/fonts/Geist-OFL.txt': '1781d2806a07d91c4edf4740b88449fab7d0eadad53f7c351b94cd4d4eb8c00f',
    'assets/fonts/GeistMono-OFL.txt': '1781d2806a07d91c4edf4740b88449fab7d0eadad53f7c351b94cd4d4eb8c00f',
    'assets/fonts/CalSans-OFL.txt': 'f524c75cf03ff7554b96d9b9417081dcab3b4a8ee73c1fae215fb8c79a475030',
    'assets/fonts/NotoSansSymbols-OFL.txt': 'b118dd41337806a5d4797052c77caf3bd096aed783e5eb21b4d11154351e1ac0',
    'assets/fonts/NotoSansSymbols2-OFL.txt': 'b118dd41337806a5d4797052c77caf3bd096aed783e5eb21b4d11154351e1ac0',
    'assets/licenses/shiki-flutter.txt': 'dc56801bd397cac8d94e86094f10a8b27ccfa7771a223ef05d0f126cdb21423d',
    'assets/licenses/shiki-flutter-third-party-notices.txt': '001b35d4cb88752fb1009a67d61bc0c599290166f4381b4994592e51fcd847bf',
    'assets/licenses/number-flow.txt': 'f8a3eac9fd2ae94f18a2bf0459e57d90da539f015a7ec4ad6186a5ca33a6aa9a',
    'assets/licenses/hugeicons.txt': '1658d8213209df7b9b86dfc05d724ede48d00dbc27abc15976ec7adec9601cde',
    'assets/fonts/Geist.ttf': '73894e0448cae90a92b6c2f8732b7bb9acb7b94c418bff559dad4a18e1de9659',
    'assets/fonts/GeistMono.ttf': 'd00e590b8eb3a59acc329b2d044fd143ae935090b7da33199ebee27cc7de8196',
    'assets/fonts/CalSans.ttf': 'd6d89f5501e22d9bb7ad7b72870e3eac7458b95852625e8de29820c0a6aa5ae5',
    'assets/fonts/NotoSansSymbols.ttf': 'f7e7e04b4a24b6c78893d50cbfd2b2f6cae49617ab047bfef668d252adb128f7',
    'assets/fonts/NotoSansSymbols2.ttf': '7d5fb73b7ca67a6798101741f5d280a3d016a56a197afcd4199dbb57b4b82a21',
}
KNOWN_PACKAGES = {
    'material_ui': ('1.14.0', '78e38fa3f51c5210da9f4880a5ced6104286d03bec9852bc36339f204e80c626'),
    'cupertino_ui': ('1.1.8', '97e193a476a8aae209594f9378dfffe4912ab9a4fe9616a8caacdcb788a8133f'),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def normalized(data):
    return data.replace(b'\r\n', b'\n')


def digest(data):
    return hashlib.sha256(data).hexdigest()


def notice_blocks(data, expected, label):
    data = normalized(data)
    actual = tuple(digest(b) for b in re.findall(rb'^```text\n(.*?)^```$', data, re.M | re.S))
    require(actual == expected, f'{label}: complete notice blocks changed/missing: {actual}')
    for marker in (b'## glimm (MIT; exact upstream demo lineage unresolved)',
                   b'03be4609c51ca72f85982a4275be45a9eb4ec404',
                   b'7723c112b570cc1b605c1ac25c4d941b2308535e',
                   b'198b63fce407bdbfa1abac970a841b2dcf544259',
                   GLIMM_LICENSE_SHA256.encode('ascii'),
                   b'This notice covers the verified published expression; the exact\n'
                   b'website/demo lineage and other borrowed material remain unresolved.',
                   b'It does not\nestablish permission for all inherited material or authorize distribution.',
                   b'Original project code is MIT licensed by the owner',
                   b'88b96c5bf0a40b051ecce314c51c3a0510112f0a',
                   b'2b5b51d05fc86af75f4a1fedff13a438770c05fd',
                   b'No applicable public license',
                   b'nor authorize distribution'):
        require(marker in data, f'{label}: missing status/attribution {marker!r}')


def lock_entries(text, label):
    # Deliberately parse only pub's generated indentation/field format, not
    # arbitrary YAML. Fail closed if a future format/source type is unknown.
    require(text.startswith('# Generated by pub\n'), f'{label}: not a generated pub lock')
    match = re.search(r'^packages:\n(.*?)^sdks:\n', text, re.M | re.S)
    require(match is not None, f'{label}: missing packages/sdks sections')
    parts = re.split(r'^  ([a-zA-Z0-9_]+):\n', match.group(1), flags=re.M)
    require(parts[0] == '' and len(parts) >= 3, f'{label}: empty or malformed packages')
    entries = {}
    for name, body in zip(parts[1::2], parts[2::2]):
        require(name not in entries, f'{label}: duplicate dependency {name}')
        require(all(line.startswith('    ') for line in body.splitlines()),
                f'{label}: unsupported lock indentation for {name}')
        def field(key, indent=4):
            found = re.findall(r'^' + ' ' * indent + re.escape(key) + r': (.+)$', body, re.M)
            require(len(found) == 1, f'{label}: missing/duplicate {name}.{key}')
            return found[0].strip('"\'')
        source, version = field('source'), field('version')
        require(bool(version), f'{label}: empty version {name}')
        if Path(label) in (API_LOCK, CLI_LOCK):
            require(source == 'hosted', f'{label}: independent tool requires hosted dependency {name}')
        if Path(label) in CONSUMER_PATH_LOCKS and name == 'droplets_ui':
            require(source == 'path', f'{label}: baseline must be a relative path dependency')
        sha = None
        if source == 'hosted':
            sha = field('sha256', 6)
            require(re.fullmatch(r'[0-9a-f]{64}', sha) is not None,
                    f'{label}: missing/invalid hosted archive hash {name}')
            require(field('url', 6) == 'https://pub.dev' and field('name', 6) == name,
                    f'{label}: unreviewed hosted source {name}')
        elif source == 'path':
            allowed = {'droplets_ui': {'..', '../droplets_ui', '../../droplets_ui'},
                       'droplets_ui_gpu': {'..'}}
            if Path(label) in CONSUMER_PATH_LOCKS:
                allowed = {'droplets_ui': {'../../pkg/droplets_ui'}}
            require(field('relative', 6) == 'true' and field('path', 6) in allowed.get(name, set()),
                    f'{label}: unreviewed path dependency {name}')
        elif source == 'sdk':
            require(field('description') == 'flutter', f'{label}: unreviewed SDK dependency {name}')
        else:
            raise ValueError(f'{label}: unreviewed dependency source {name}: {source}')
        entries[name] = (version, sha)
    return entries


def check_package_policy(path, entries):
    if path == API_LOCK:
        for name, version in (('analyzer', '14.8.0'), ('path', '1.9.1')):
            require(name in entries and entries[name][0] == version and entries[name][1] is not None,
                    f'{path}: expected hosted {name} {version}')
        require(not {'flutter', 'droplets_ui', 'droplets_ui_gpu'}.intersection(entries),
                f'{path}: standalone Dart tooling must not resolve Flutter/UI packages')
    elif path == CLI_LOCK:
        forbidden = {'flutter', 'flutter_gpu', 'droplets_ui', 'droplets_ui_gpu',
                     'material_ui', 'cupertino_ui', 'shiki_flutter',
                     'shiki_flutter_dart_engine', 'shiki_flutter_engine_interface'}
        require(not forbidden.intersection(entries),
                f'{path}: source CLI must remain standalone Dart tooling')
        for name in ('crypto', 'path', 'pub_semver', 'yaml', 'yaml_edit'):
            require(name in entries and entries[name][1] is not None,
                    f'{path}: expected hosted installer dependency {name}')
    elif path in NON_MATERIAL_LOCKS:
        unexpected = set(KNOWN_PACKAGES).intersection(entries)
        require(not unexpected, f'{path}: must not resolve extracted UI packages: {sorted(unexpected)}')
    else:
        for name, expected in KNOWN_PACKAGES.items():
            require(entries.get(name) == expected, f'{path}: reviewed dependency changed: {name}')
    if path == EXAMPLE / 'pubspec.lock':
        shiki = {
            'shiki_flutter': ('1.1.0', '486b00ae4e26e6021b9be270b6bfad419b4dddf5ba328ab7e6256c4e0f405921'),
            'shiki_flutter_dart_engine': ('1.0.0', '6af4d3c5d8425938a47b4f4ce4c2471837c64083ac40c9da9d00e3519a96c2df'),
            'shiki_flutter_engine_interface': ('1.0.0', '727c2a325f8349219aa883a3cb6ca96537955dc9a29ed04c705e374294556f3d'),
        }
        for name, expected in shiki.items():
            require(entries.get(name) == expected,
                    f'{path}: reviewed Gallery Shiki dependency changed: {name}')
    if path in (CONSUMER_LOCK, WIDGETS_LOCK):
        require('droplets_ui' in entries and entries['droplets_ui'][1] is None
                and not {'droplets_ui_gpu', 'flutter_gpu'}.intersection(entries),
                f'{path}: expected local baseline and no optional GPU dependency')
    if path == GPU_CANDIDATE_LOCK:
        require('flutter_gpu' in entries and 'droplets_ui' in entries,
                f'{path}: expected native GPU experiment and local core')


def check(root, tracked=False, bundle=None):
    missing = [p.as_posix() for p in REQUIRED_CI_FILES if not (root / p).is_file()]
    require(not missing, f'missing required CI locks/API baseline: {missing}')
    for path, blocks in (('NOTICE.md', EXAMPLE_BLOCKS),
                         ('pkg/droplets_ui/NOTICE.md', CORE_BLOCKS),
                         ('pkg/droplets_ui_cli/NOTICE.md', CORE_BLOCKS),
                         ('pkg/droplets_ui_gpu/NOTICE.md', CORE_BLOCKS),
                         (EXAMPLE / 'NOTICE.md', EXAMPLE_BLOCKS)):
        notice_blocks((root / path).read_bytes(), blocks, path)
    for path in ('LICENSE', 'pkg/droplets_ui/LICENSE', 'pkg/droplets_ui_cli/LICENSE'):
        require(digest(normalized((root / path).read_bytes())) == OWN_MIT_SHA256,
                f'{path}: owner-approved MIT license changed or missing')
    credits = (root / 'Credits.md').read_bytes()
    for path in ('pkg/droplets_ui/Credits.md', 'pkg/droplets_ui_cli/Credits.md'):
        require(normalized((root / path).read_bytes()) == normalized(credits),
                f'{path}: mirrored credits changed or missing')
    for marker in ('Glimm', 'Lué Studio', 'Glisse', 'Chánh Đại', 'Apple Accordion', 'independently redesigned'):
        require(marker.encode('utf-8') in credits, f'credits missing provenance: {marker}')
    for path, sha in ASSETS.items():
        data = (root / EXAMPLE / path).read_bytes()
        if path.endswith('.txt'):
            data = normalized(data)
        require(digest(data) == sha, f'{path}: known asset bytes changed')
    manifest = json.loads((root / 'reference/upstream_manifest.json').read_text(encoding='utf-8'))['sources']
    actual = {entry['name']: (entry['commit'], entry['license']) for entry in manifest}
    require(len(manifest) == len(PINS) and actual == PINS, 'research manifest pins/licenses changed')
    ledger = (root / 'docs/third-party-license-ledger.md').read_text(encoding='utf-8').lower()
    for marker in (*LEDGER_BLOBS, *(commit for commit, _ in PINS.values()),
                   GLIMM_LICENSE_SHA256, 'research-only', 'glimm',
                   'exact demo lineage, other borrowed',
                   'material and distribution approval remain open',
                   'not available', 'not legal approval'):
        require(marker in ledger, f'ledger missing provenance/status: {marker}')
    # Exact current block format in the example pubspec; fail if the entries
    # disappear or move out of the assets/fonts sections. Flutter still owns
    # actual YAML interpretation and bundle construction.
    pubspec = (root / EXAMPLE / 'pubspec.yaml').read_text(encoding='utf-8')
    flutter = re.search(r'^flutter:\n((?: +[^\n]*\n|\n)+)', pubspec, re.M)
    require(flutter is not None, 'example pubspec: missing Flutter section')
    assets = re.search(r'^  assets:\n((?:    - [^\n]+\n)+)', flutter[1], re.M)
    require(assets is not None, 'example pubspec: missing assets section')
    declarations = set(re.findall(r'^    - (.+)$', assets[1], re.M))
    for path in ('NOTICE.md', *(p for p in ASSETS if p.endswith('.txt'))):
        require(path in declarations, f'example pubspec: notice asset not declared: {path}')
    for path in (p for p in ASSETS if p.endswith('.ttf')):
        require(f'        - asset: {path}\n' in flutter[1], f'example pubspec: font not declared: {path}')
    for path in LOCK_DIRS:
        text = (root / path / 'pubspec.yaml').read_text(encoding='utf-8')
        if path in (Path('pkg/droplets_ui'), Path('pkg/droplets_ui_cli')):
            # Owner-approved public prerelease packages use the default pub.dev
            # server. There is no upload operation in this checker or CI.
            require(re.search(r'^publish_to:', text, re.M) is None
                    and re.search(r'^name: ' + re.escape(path.name) + r'$', text, re.M)
                    and re.search(r'^version: [^\s]+$', text, re.M)
                    and re.search(r'^repository: https://github\.com/joedexdev/droplets_ui$', text, re.M),
                    f'{path}: approved public package metadata changed')
        else:
            require(re.search(r'^publish_to: none$', text, re.M) is not None,
                    f'{path}: publication guard changed; owner decision required')
    for path in LOCKS:
        entries = lock_entries((root / path).read_text(encoding='utf-8'), path)
        check_package_policy(path, entries)
        print(f'LOCK {path}: {len(entries)} entries checked')
    if tracked:
        paths = [p.as_posix() for p in REQUIRED_CI_FILES]
        result = subprocess.run(['git', 'ls-files', '--', *paths], cwd=root,
                                capture_output=True, text=True, check=True)
        missing = set(paths) - set(result.stdout.splitlines())
        require(not missing, f'CI locks/API baseline not checked in: {sorted(missing)}')
        result = subprocess.run(['git', 'diff', '--exit-code', 'HEAD', '--', *paths], cwd=root)
        require(result.returncode == 0, 'tracked lock/API baseline differs from checkout HEAD')
    if bundle is not None:
        # Pass the Flutter asset root, e.g. build/web/assets. The exact same
        # source files must be shipped, not merely listed in a manifest.
        for path in ('NOTICE.md', *ASSETS):
            require((bundle / path).read_bytes() == (root / EXAMPLE / path).read_bytes(),
                    f'built asset missing or changed: {path}')
        print(f'BUNDLE {bundle}: all known notice/font files byte-identical')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--require-tracked-locks', action='store_true',
                        help='require all reviewed checked-in CI locks and API baseline, with no drift from HEAD')
    parser.add_argument('--bundle', type=Path, help='built Flutter asset root to inspect')
    args = parser.parse_args()
    try:
        check(ROOT, args.require_tracked_locks, args.bundle)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        print(f'NOTICE CUSTODY FAIL: {exc}', file=sys.stderr)
        return 1
    print('NOTICE CUSTODY PASS (known sources only; historical demo lineage and exhaustive transitive audit are not certified)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
