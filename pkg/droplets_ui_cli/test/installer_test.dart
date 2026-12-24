import 'dart:convert';
import 'dart:io';

import 'package:droplets_ui_cli/droplets_ui_cli.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  late Directory app;
  late File pubspec;
  late List<String> output;
  setUp(() {
    app = Directory.systemTemp.createTempSync('liquid-installer-');
    pubspec = File('${app.path}/pubspec.yaml')
      ..writeAsStringSync(
        'name: test_app\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  # retain this comment\n  shaders:\n    - shaders/existing.frag\n',
      );
    output = [];
  });
  tearDown(() => app.deleteSync(recursive: true));
  int call(List<String> args) =>
      dispatch([...args, '--cwd', app.path, '--no-pub'], output.add);
  String file(String path) => File('${app.path}/$path').readAsStringSync();
  bool exists(String path) => File('${app.path}/$path').existsSync();

  test('public executable and help advertise the same command', () {
    final spec = loadYaml(File('pubspec.yaml').readAsStringSync());
    expect(spec['executables'], {'droplet': 'droplet'});
    expect(File('bin/droplet.dart').existsSync(), isTrue);
    expect(dispatch(['--help'], output.add), 0);
    for (final command in ['add', 'list', 'diff']) {
      expect(output.single, contains('droplet $command'));
    }
  });

  test(
    'all 22 Gallery families and composition helpers have source entrypoints',
    () {
      final ids = 'accordion action-button badge button button-group card checkbox date-reel dialog dropdown-menu input menu popover range-slider search select slide-to-confirm slider sweep switch tabs toast action-target app-bar glyph group progress tooltip'
          .split(' ');
      expect(call(['list']), 0);
      expect(output.toSet(), ids.toSet());
      expect(call(['add', ...ids]), 0);
      for (final id in ids) {
        final barrel = 'lib/ui/liquid/${id.replaceAll('-', '_')}.dart';
        expect(file(barrel), contains('export '), reason: id);
        expect(file(barrel), isNot(contains('package:droplets_ui/')));
      }
      final yaml = loadYaml(pubspec.readAsStringSync());
      expect(yaml['dependencies']['droplets_ui'], isNull);
      final shaders = List<String>.from(yaml['flutter']['shaders']);
      expect(shaders.toSet().length, shaders.length);
      for (final name in ['page_gather', 'page_sweep', 'page_sweep_prepare']) {
        expect(shaders, contains('shaders/liquid/$name.frag'));
      }
    },
  );
  test('parts and paired libraries share real local implementation files', () {
    expect(call(['add', 'accordion', 'search', 'toast', 'menu', 'popover']), 0);
    final arm = file('lib/src/liquid/controls/liquid_accordion.dart');
    expect(arm, contains("part of 'liquid_expansion_tile.dart';"));
    expect(
      file('lib/src/liquid/controls/liquid_expansion_tile.dart'),
      contains("part 'liquid_accordion.dart';"),
    );
    expect(
      file('lib/src/liquid/controls/liquid_toast_scope.dart'),
      contains("part of 'liquid_toast.dart';"),
    );
    expect(
      file('lib/ui/liquid/menu.dart'),
      contains('liquid_optical_submenu.dart'),
    );
    expect(
      file('lib/src/liquid/controls/liquid_search_editor.dart'),
      contains("part of 'liquid_search_bar.dart';"),
    );
    expect(
      file('lib/ui/liquid/popover.dart'),
      contains('liquid_menu_anchor.dart'),
    );
    final receipt =
        jsonDecode(file('.liquid/registry.lock.json'))['files'] as Map;
    expect(
      receipt.keys.where((s) => s.endsWith('/liquid_menu_anchor.dart')).length,
      1,
    );
  });
  test('date reel copies editable Flutter source, intl and no shaders', () {
    expect(call(['add', 'date-reel']), 0);
    expect(
      file('lib/ui/liquid/controls/liquid_date_reel.dart'),
      contains('class LiquidDateReel'),
    );
    expect(exists('lib/ui/liquid/controls/liquid_button.dart'), isFalse);
    expect(
      loadYaml(pubspec.readAsStringSync())['dependencies']['intl'],
      '^0.20.3',
    );
    expect(Directory('${app.path}/shaders').existsSync(), isFalse);
    expect(file('lib/ui/liquid/NOTICE.md'), contains('Bilal'));
    expect(file('lib/ui/liquid/LICENSE'), contains('Youssef Dawoud'));
    expect(file('lib/ui/liquid/Credits.md'), contains('Lué Studio'));
  });
  test('button auto-wires all optics, preserves YAML and has no intl', () {
    expect(call(['add', 'button']), 0);
    final raw = pubspec.readAsStringSync();
    final yaml = loadYaml(raw);
    expect(raw, contains('# retain this comment'));
    expect(yaml['dependencies']['intl'], isNull);
    final shaders = List<String>.from(yaml['flutter']['shaders']);
    expect(shaders.first, 'shaders/existing.frag');
    expect(
      shaders,
      contains('shaders/liquid/surface_edge_tinted_press_live.frag'),
    );
    expect(shaders, contains('shaders/liquid/button_shadow.frag'));
    expect(shaders, isNot(contains('shaders/liquid/page_sweep.frag')));
    for (final s in shaders.skip(1)) {
      expect(exists(s), isTrue, reason: s);
    }
    expect(
      file('lib/src/liquid/foundation/liquid_shader_programs.dart'),
      isNot(contains('packages/droplets_ui/shaders')),
    );
  });
  test('two item installs idempotent; user edits survive refresh', () {
    expect(call(['add', 'button', 'date-reel']), 0);
    final lock = file('.liquid/registry.lock.json');
    final spec = pubspec.readAsStringSync();
    final button = File(
      '${app.path}/lib/ui/liquid/controls/liquid_button.dart',
    );
    button.writeAsStringSync('\n// consumer-owned\n', mode: FileMode.append);
    final edited = button.readAsStringSync();
    expect(call(['add', 'date-reel', 'button', 'button']), 0);
    expect(button.readAsStringSync(), edited);
    expect(file('.liquid/registry.lock.json'), lock);
    expect(pubspec.readAsStringSync(), spec);
    expect(output, contains(contains('0 file change(s)')));
    expect(call(['diff', 'button']), 0);
    expect(output, contains(contains('keep user edit:')));
  });
  test('preview is non-mutating; same generated file is shared once', () {
    final original = pubspec.readAsStringSync();
    expect(call(['add', 'button', 'date-reel', '--dry-run']), 0);
    expect(pubspec.readAsStringSync(), original);
    expect(exists('.liquid/registry.lock.json'), isFalse);
    expect(call(['add', 'button']), 0);
    expect(call(['add', 'date-reel']), 0);
    final files = jsonDecode(file('.liquid/registry.lock.json'))['files'];
    expect(files.containsKey('lib/src/liquid/theme/liquid_theme.dart'), isTrue);
  });
  test('unrelated conflicting files and changed installed files are never overwritten', () {
    final button = File('${app.path}/lib/ui/liquid/controls/liquid_button.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('my widget');
    final before = pubspec.readAsStringSync();
    expect(call(['add', 'button', 'date-reel']), 2);
    expect(button.readAsStringSync(), 'my widget');
    expect(exists('.liquid/registry.lock.json'), isFalse);
    expect(pubspec.readAsStringSync(), before);
    button.deleteSync();
    expect(call(['add', 'button']), 0);
    final lock = File('${app.path}/.liquid/registry.lock.json');
    final parsed = jsonDecode(lock.readAsStringSync());
    parsed['files']['lib/ui/liquid/controls/liquid_button.dart'] =
        'different_previous_base';
    lock.writeAsStringSync(jsonEncode(parsed));
    button.writeAsStringSync('my edited version');
    expect(call(['add', 'button']), 2);
    expect(button.readAsStringSync(), 'my edited version');
  });
  test('conflicting dependency constraint results in no partial install', () {
    pubspec.writeAsStringSync(
      pubspec.readAsStringSync().replaceFirst(
        'dependencies:',
        "dependencies:\n  intl: '<0.19.0'",
      ),
    );
    expect(call(['add', 'button', 'date-reel']), 2);
    expect(exists('lib/ui/liquid/controls/liquid_button.dart'), isFalse);
  });
  test('rejects redirected paths without writing to the other directory', () {
    final other = Directory.systemTemp.createTempSync('liquid-unrelated-');
    addTearDown(() => other.deleteSync(recursive: true));
    Link('${app.path}/lib').createSync(other.path);
    expect(() => call(['add', 'button']), throwsFormatException);
    expect(other.listSync(), isEmpty);
  }, skip: Platform.isWindows ? 'Windows symlink privileges vary' : false);
}
