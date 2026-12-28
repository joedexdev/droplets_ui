"""Exercise the compiled installer in disposable Flutter apps against 0.1.

Run with a separately installed 0.1.0-dev.3 executable and the new executable.
Both pinned release archives must already be in the pub cache for offline use.
"""
from pathlib import Path
import argparse
import hashlib
import json
import subprocess
import tempfile

CLI = Path(__file__).resolve().parents[1]
CORE = CLI.parent / "droplets_ui"


def run(root, *args, expected=0):
    result = subprocess.run(args, cwd=root, text=True, capture_output=True)
    if result.returncode != expected:
        raise RuntimeError(f"{args} returned {result.returncode}\n{result.stdout}\n{result.stderr}")
    return result.stdout


def snapshot(root):
    return {p.relative_to(root): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in root.rglob('*') if p.is_file() and '.dart_tool' not in p.parts}


def create(root, hosted=False):
    (root / "lib").mkdir(parents=True)
    (root / "pubspec.yaml").write_text(
        "name: migration_consumer\npublish_to: none\nenvironment:\n  sdk: ^3.14.4\n"
        "dependencies:\n  flutter:\n    sdk: flutter\n"
        + ("  droplets_ui: 0.1.0-dev.2\n" if hosted else "")
    )


def upgrade(root, old, new, mode):
    create(root, mode == 'hosted')
    package = "droplets_ui/droplets_ui"
    if mode != 'hosted':
        run(root, old, 'add', 'button', 'date-reel', 'action-button', '--no-pub')
        package = 'migration_consumer/ui/liquid/action_button'
    main = root / "lib/main.dart"
    main.write_text(f"""import 'package:flutter/widgets.dart';
import 'package:{package}.dart' as ui;

class LiquidButton {{}}
const untouched = 'LiquidActionButton';
void main() => runApp(ui.LiquidActionButton(
  onPressed: () async {{}},
  pending: const Text('Sending'),
  success: const Text('Sent'),
  error: const Text('Oops'),
  child: const Text('Send'),
));
""")
    run(root, 'flutter', 'pub', 'get', '--offline')
    run(root, 'dart', 'analyze', 'lib/main.dart')
    if mode == 'edited':
        source = root / 'lib/ui/liquid/controls/liquid_button.dart'
        source.write_text(source.read_text() + '\n// user customization\n')
        original = snapshot(root)
        assert 'conflict' in run(root, new, 'migrate', expected=2)
        assert original == snapshot(root)
        return
    original = snapshot(root)
    run(root, new, 'migrate', '--dry-run')
    assert original == snapshot(root)
    run(root, new, 'migrate')
    result = main.read_text()
    assert all(term in result for term in (
        'ui.DropletActionButton', 'contentBuilder', 'Sending', 'Sent', 'Oops',
        "untouched = 'LiquidActionButton'", 'class LiquidButton'))
    assert 'pending:' not in result and 'success:' not in result
    assert (root / '.droplet/migration-v1.backup.json').is_file()
    assert '/migration-v1.backup.json' in (root / '.droplet/.gitignore').read_text().splitlines()
    if mode == 'hosted':
        assert '0.2.0-dev.1' in (root / 'pubspec.yaml').read_text()
        (root / 'pubspec_overrides.yaml').write_text(
            f'dependency_overrides:\n  droplets_ui:\n    path: {json.dumps(str(CORE))}\n')
    else:
        assert not (root / '.liquid/registry.lock.json').exists()
        assert not list((root / 'lib/src/liquid').rglob('*.dart'))
        assert 'shaders/liquid/' not in (root / 'pubspec.yaml').read_text()
    run(root, 'flutter', 'pub', 'get', '--offline')
    run(root, 'dart', 'analyze', 'lib')
    current = snapshot(root)
    run(root, new, 'migrate')
    assert current == snapshot(root)


def blocks(root, new):
    create(root)
    names = sorted(run(root, new, 'list', '--type', 'block').splitlines())
    assert names == ['checkout-confirmation', 'gallery-carousel', 'media-toolbar', 'settings-card']
    run(root, new, 'add', *names, '--example', '--no-pub')
    run(root, 'flutter', 'pub', 'get', '--offline')
    run(root, 'dart', 'analyze', 'lib')
    for name in names:
        assert (root / 'lib/ui/droplet/examples' / (name.replace('-', '_')+'.dart')).is_file()
    with (root / 'pubspec.yaml').open('a') as spec:
        spec.write('\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n')
    run(root, 'flutter', 'pub', 'get', '--offline')
    (root / 'test').mkdir()
    (root / 'test/settings_test.dart').write_text("""import 'package:flutter_test/flutter_test.dart';
import 'package:migration_consumer/ui/droplet/examples/settings_card.dart' as example;
import 'package:migration_consumer/ui/droplet/settings_card.dart' show DropletActionButton;

void main() {
  testWidgets('the installed settings example can fail and retry', (tester) async {
    example.main();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fail once'));
    await tester.pumpAndSettle();
    for (final outcome in ['onError', 'onCompleted']) {
      await tester.tap(find.byType(DropletActionButton));
      await tester.pump();
      expect(find.text('onStarted'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 550));
      await tester.pumpAndSettle();
      expect(find.text('onStarted → $outcome'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }
  });
}
""")
    run(root, 'flutter', 'test', '--no-pub', '-r', 'expanded')
    current = snapshot(root)
    run(root, new, 'add', *reversed(names), '--example', '--no-pub')
    assert snapshot(root) == current
    run(root, new, 'remove', 'checkout-confirmation', 'media-toolbar')
    run(root, 'dart', 'analyze', 'lib')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('old', type=Path)
    parser.add_argument('new', type=Path)
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix='droplet-consumers-') as workspace:
        for mode in ['edited', 'owned', 'hosted']:
            upgrade(Path(workspace) / mode, options.old.resolve(), options.new.resolve(), mode)
            print('PASS', mode, flush=True)
        blocks(Path(workspace) / 'blocks', options.new.resolve())
        print('PASS standalone examples, idempotence and shared removal')
