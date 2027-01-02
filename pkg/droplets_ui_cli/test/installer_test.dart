import 'dart:convert';
import 'dart:io';

import 'package:droplets_ui_cli/droplets_ui_cli.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Map<String, dynamic> _fixtureJson() => {
  'reference': 'fixture-reference',
  'items': {
    'animated-counter': {
      'type': 'motion',
      'description': 'Roll a formatted number through each digit.',
      'entry': 'lib/ui/droplet/animated_counter.dart',
      'files': ['lib/ui/droplet/animated_counter.dart'],
      'shaders': <String>[],
      'pub': <String, String>{},
      'dependencies': <String>[],
    },
    'button': {
      'type': 'component',
      'description': 'Trigger one action on press.',
      'entry': 'lib/ui/droplet/button.dart',
      'files': [
        'lib/ui/droplet/button.dart',
        'lib/src/droplet/shared.dart',
        'shaders/droplet/shared.frag',
      ],
      'shaders': ['shaders/droplet/shared.frag'],
      'pub': <String, String>{},
      'dependencies': <String>[],
    },
    'date-reel': {
      'type': 'component',
      'description': 'Scroll through date or time values.',
      'entry': 'lib/ui/droplet/date_reel.dart',
      'files': [
        'lib/ui/droplet/date_reel.dart',
        'lib/src/droplet/shared.dart',
        'shaders/droplet/shared.frag',
      ],
      'shaders': ['shaders/droplet/shared.frag'],
      'pub': {'intl': '^0.20.3'},
      'dependencies': <String>[],
    },
    'settings-card': {
      'type': 'block',
      'description': 'Edit a level, choose a preset and save with retry.',
      'entry': 'lib/ui/droplet/settings_card.dart',
      'files': [
        'lib/ui/droplet/LICENSE',
        'lib/ui/droplet/settings_card.dart',
        'lib/src/droplet/shared.dart',
        'shaders/droplet/shared.frag',
      ],
      'shaders': ['shaders/droplet/shared.frag'],
      'pub': {'intl': '^0.20.3'},
      'dependencies': ['button'],
      'example': "import 'package:__APP__/ui/droplet/settings_card.dart';\n\nvoid main() => runApp(const SizedBox());\n",
    },
  },
  'payload': {
    'lib/ui/droplet/animated_counter.dart':
        '// animated counter\nclass DropletAnimatedCounter {}\n',
    'lib/ui/droplet/button.dart': '// button\nclass DropletButton {}\n',
    'lib/ui/droplet/date_reel.dart': '// date reel\nclass DropletDateReel {}\n',
    'lib/ui/droplet/settings_card.dart':
        '// settings card\nclass DropletSettingsCard {}\n',
    'lib/ui/droplet/LICENSE': 'Fixture license\n',
    'lib/src/droplet/shared.dart': '// shared\nconst shared = 1;\n',
    'shaders/droplet/shared.frag': '// shared shader\n',
  },
};

Registry _registry([
  Map<String, dynamic>? json,
  String revision = 'fixture-revision',
]) => registryFromJson(json ?? _fixtureJson(), revision: revision);

void main() {
  late Directory app;
  late File pubspec;
  late List<String> output;
  late Registry fixture;

  setUp(() {
    app = Directory.systemTemp.createTempSync('droplet-installer-');
    pubspec = File('${app.path}/pubspec.yaml')
      ..writeAsStringSync(
        'name: test_app\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  # retain this comment\n  shaders:\n    - shaders/existing.frag\n',
      );
    output = [];
    fixture = _registry();
  });
  tearDown(() => app.deleteSync(recursive: true));

  int call(List<String> args, {Registry? registry}) => dispatch(
    [...args, '--cwd', app.path],
    output.add,
    registry: registry ?? fixture,
  );

  int mutate(List<String> args, {Registry? registry, bool noPub = true}) =>
      dispatch(
        [...args, '--cwd', app.path, if (noPub) '--no-pub'],
        output.add,
        registry: registry ?? fixture,
      );

  String file(String path) => File('${app.path}/$path').readAsStringSync();
  bool exists(String path) => File('${app.path}/$path').existsSync();
  Map<String, dynamic> receipt() =>
      jsonDecode(file('.droplet/registry.lock.json')) as Map<String, dynamic>;
  Map<dynamic, dynamic> spec() => loadYaml(pubspec.readAsStringSync()) as Map;

  test('public executable and help advertise every lifecycle command', () {
    final package = loadYaml(File('pubspec.yaml').readAsStringSync());
    expect(package['executables'], {'droplet': 'droplet'});
    expect(File('bin/droplet.dart').existsSync(), isTrue);
    expect(dispatch(['--help'], output.add), 0);
    for (final command in [
      'add',
      'update',
      'remove',
      'diff',
      'list',
      'view',
      'doctor',
      'init',
      'migrate',
    ]) {
      expect(output.single, contains('droplet $command'));
    }
  });

  test('list filters by component, motion and block; view describes items', () {
    expect(call(['list']), 0);
    expect(output.toSet(), {
      'animated-counter',
      'button',
      'date-reel',
      'settings-card',
    });
    output.clear();
    expect(call(['list', '--type', 'component']), 0);
    expect(output, ['button', 'date-reel']);
    output.clear();
    expect(call(['list', '--type', 'motion']), 0);
    expect(output, ['animated-counter']);
    output.clear();
    expect(call(['list', '--type', 'block']), 0);
    expect(output, ['settings-card']);
    expect(() => call(['list', '--type', 'widget']), throwsFormatException);
    output.clear();
    expect(call(['view', 'settings-card']), 0);
    final text = output.join('\n');
    expect(text, contains('type: block'));
    expect(text, contains('description: Edit a level'));
    expect(text, contains('entry: lib/ui/droplet/settings_card.dart'));
    expect(text, contains('dependencies: button'));
    expect(text, contains('packages: intl ^0.20.3'));
    expect(text, contains('example: available'));
    expect(() => call(['view', 'missing']), throwsFormatException);
    expect(() => call(['view']), throwsFormatException);
  });

  test(
    'add installs editable sources, shared files, shaders and v2 receipt',
    () {
      expect(mutate(['add', 'button', 'date-reel']), 0);
      for (final path in [
        'lib/ui/droplet/button.dart',
        'lib/ui/droplet/date_reel.dart',
        'lib/src/droplet/shared.dart',
        'shaders/droplet/shared.frag',
      ]) {
        expect(exists(path), isTrue, reason: path);
      }
      expect(exists('.liquid/registry.lock.json'), isFalse);
      final lock = receipt();
      expect(lock['schema'], 2);
      expect(lock['reference'], 'fixture-reference');
      expect(lock['items'], ['button', 'date-reel']);
      expect(lock['origins'], {
        'button': 'fixture-revision',
        'date-reel': 'fixture-revision',
      });
      expect(lock['files'], contains('lib/src/droplet/shared.dart'));
      expect(lock['files'], contains('shaders/droplet/shared.frag'));
      expect(
        (lock['files'] as Map).keys.where(
          (k) => k == 'lib/src/droplet/shared.dart',
        ),
        hasLength(1),
      );
      expect(lock['examples'], isEmpty);

      final raw = pubspec.readAsStringSync();
      expect(raw, contains('# retain this comment'));
      final yaml = spec();
      expect(yaml['dependencies']['intl'], '^0.20.3');
      final shaders = List<String>.from(yaml['flutter']['shaders']);
      expect(shaders.first, 'shaders/existing.frag');
      expect(
        shaders.where((s) => s == 'shaders/droplet/shared.frag'),
        hasLength(1),
      );
      expect(
        output,
        contains("import 'package:test_app/ui/droplet/button.dart';"),
      );
      expect(
        output,
        contains("import 'package:test_app/ui/droplet/date_reel.dart';"),
      );
    },
  );

  test('reinstall is idempotent and keeps same-version user edits', () {
    expect(mutate(['add', 'button', 'date-reel']), 0);
    final lock = file('.droplet/registry.lock.json');
    final originalSpec = pubspec.readAsStringSync();
    final button = File('${app.path}/lib/ui/droplet/button.dart')
      ..writeAsStringSync('\n// consumer-owned\n', mode: FileMode.append);
    final edited = button.readAsStringSync();
    output.clear();
    expect(mutate(['add', 'date-reel', 'button', 'button']), 0);
    expect(button.readAsStringSync(), edited);
    expect(file('.droplet/registry.lock.json'), lock);
    expect(pubspec.readAsStringSync(), originalSpec);
    expect(output.join('\n'), contains('keep user edit:'));
    expect(output.join('\n'), contains('0 file change(s)'));
    output.clear();
    expect(mutate(['diff', 'button']), 0);
    expect(output.join('\n'), contains('keep user edit:'));
    expect(output.join('\n'), contains('Preview: 0 file change(s)'));
  });

  test('dry-run previews never mutate files, pubspec or receipt', () {
    final original = pubspec.readAsStringSync();
    expect(mutate(['add', 'button', 'date-reel', '--dry-run']), 0);
    expect(pubspec.readAsStringSync(), original);
    expect(Directory('${app.path}/.droplet').existsSync(), isFalse);
    expect(exists('lib/ui/droplet/button.dart'), isFalse);
    expect(output.join('\n'), contains('create lib/ui/droplet/button.dart'));
    expect(output.join('\n'), contains('Preview:'));

    expect(mutate(['add', 'button', 'date-reel']), 0);
    final lock = file('.droplet/registry.lock.json');
    final specBefore = pubspec.readAsStringSync();
    final v2 = _fixtureJson();
    v2['payload']['lib/ui/droplet/button.dart'] = '// button v2\n';
    output.clear();
    expect(
      mutate([
        'update',
        'button',
        '--dry-run',
      ], registry: _registry(v2, 'rev-2')),
      0,
    );
    expect(
      file('lib/ui/droplet/button.dart'),
      '// button\nclass DropletButton {}\n',
    );
    expect(file('.droplet/registry.lock.json'), lock);
    expect(pubspec.readAsStringSync(), specBefore);
    expect(output.join('\n'), contains('update lib/ui/droplet/button.dart'));
    expect(output.join('\n'), contains('Preview:'));

    output.clear();
    expect(mutate(['remove', 'button', '--dry-run']), 0);
    expect(file('lib/ui/droplet/button.dart'), contains('DropletButton'));
    expect(file('.droplet/registry.lock.json'), lock);
    expect(pubspec.readAsStringSync(), specBefore);
    expect(output.join('\n'), contains('Preview:'));
  });

  test('untracked files, conflicting edits and dependency constraints abort cleanly', () {
    final existing = File('${app.path}/lib/ui/droplet/button.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync('my widget');
    final before = pubspec.readAsStringSync();
    expect(mutate(['add', 'button', 'date-reel']), 2);
    expect(existing.readAsStringSync(), 'my widget');
    expect(exists('.droplet/registry.lock.json'), isFalse);
    expect(pubspec.readAsStringSync(), before);
    expect(output.join('\n'), contains('existing untracked file'));

    existing.deleteSync();
    output.clear();
    expect(mutate(['add', 'button']), 0);
    final lock = file('.droplet/registry.lock.json');
    final button = File('${app.path}/lib/ui/droplet/button.dart')
      ..writeAsStringSync('my edited version');
    final v2 = _fixtureJson();
    v2['payload']['lib/ui/droplet/button.dart'] = '// upstream moved\n';
    output.clear();
    expect(mutate(['add', 'button'], registry: _registry(v2, 'rev-2')), 2);
    expect(button.readAsStringSync(), 'my edited version');
    expect(file('.droplet/registry.lock.json'), lock);
    expect(
      output.join('\n'),
      contains('local edit/deletion needs manual review'),
    );

    final depApp = Directory.systemTemp.createTempSync('droplet-dep-conflict-');
    addTearDown(() => depApp.deleteSync(recursive: true));
    File('${depApp.path}/pubspec.yaml').writeAsStringSync(
      'name: test_app\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\n  intl: \'<0.19.0\'\n',
    );
    final depOut = <String>[];
    expect(
      dispatch(
        ['add', 'button', 'date-reel', '--cwd', depApp.path, '--no-pub'],
        depOut.add,
        registry: fixture,
      ),
      2,
    );
    expect(
      File('${depApp.path}/lib/ui/droplet/button.dart').existsSync(),
      isFalse,
    );
    expect(
      File('${depApp.path}/.droplet/registry.lock.json').existsSync(),
      isFalse,
    );
    expect(depOut.join('\n'), contains('inspect dependencies.intl'));
  });

  test(
    'block examples install lazily, run with the real app package and refresh',
    () {
      expect(mutate(['add', 'settings-card']), 0);
      const examplePath = 'lib/ui/droplet/examples/settings_card.dart';
      expect(exists(examplePath), isFalse);
      expect(receipt()['examples'], isEmpty);

      output.clear();
      expect(mutate(['add', 'settings-card', '--example']), 0);
      final example = file(examplePath);
      expect(
        example,
        contains("package:test_app/ui/droplet/settings_card.dart"),
      );
      expect(example, isNot(contains('__APP__')));
      expect(receipt()['examples'], contains(examplePath));
      expect(output.join('\n'), contains('example: $examplePath'));
      expect(output.join('\n'), contains('run: flutter run -t $examplePath'));

      File('${app.path}/$examplePath').writeAsStringSync('$example// edited\n');
      output.clear();
      expect(mutate(['add', 'settings-card', '--example']), 0);
      expect(file(examplePath), contains('// edited'));
      expect(output.join('\n'), contains('keep user edit:'));

      final v2 = _fixtureJson();
      v2['items']['settings-card']['example'] = "import 'package:__APP__/ui/droplet/settings_card.dart';\n\nvoid main() {}\n// v2\n";
      // The locally edited example conflicts when upstream also changes.
      output.clear();
      expect(
        mutate([
          'update',
          'settings-card',
          '--example',
        ], registry: _registry(v2, 'rev-2')),
        2,
      );
      expect(
        output.join('\n'),
        contains('local edit/deletion needs manual review'),
      );

      // A fresh install updates an unmodified tracked example in place.
      final other = Directory.systemTemp.createTempSync(
        'droplet-example-fresh-',
      );
      addTearDown(() => other.deleteSync(recursive: true));
      File('${other.path}/pubspec.yaml').writeAsStringSync(
        'name: test_app\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );
      final out2 = <String>[];
      expect(
        dispatch(
          [
            'add',
            'settings-card',
            '--example',
            '--cwd',
            other.path,
            '--no-pub',
          ],
          out2.add,
          registry: fixture,
        ),
        0,
      );
      output.clear();
      expect(
        dispatch(
          [
            'update',
            'settings-card',
            '--example',
            '--cwd',
            other.path,
            '--no-pub',
          ],
          output.add,
          registry: _registry(v2, 'rev-2'),
        ),
        0,
      );
      expect(
        File('${other.path}/$examplePath').readAsStringSync(),
        contains('// v2'),
      );
    },
  );

  test('update refreshes installed items and rejects uninstalled ids', () {
    output.clear();
    expect(mutate(['update']), 0);
    expect(output.single, contains('No source-installed items'));
    expect(() => mutate(['update', 'button']), throwsFormatException);

    expect(mutate(['add', 'button']), 0);
    expect(() => mutate(['update', 'date-reel']), throwsFormatException);

    final v2 = _fixtureJson();
    v2['payload']['lib/ui/droplet/button.dart'] = '// button v2\n';
    output.clear();
    expect(mutate(['update'], registry: _registry(v2, 'rev-2')), 0);
    expect(file('lib/ui/droplet/button.dart'), '// button v2\n');
    expect(receipt()['origins']['button'], 'rev-2');
    expect(receipt()['reference'], 'fixture-reference');
    expect(output.join('\n'), contains('Updated: button'));
  });

  test('update safely removes stale files and shader registrations', () {
    final v1 = _fixtureJson();
    final button = v1['items']['button'] as Map<String, dynamic>;
    button['files'] = [
      'lib/ui/droplet/button.dart',
      'lib/src/droplet/old.dart',
      'lib/src/droplet/shared.dart',
      'shaders/droplet/old.frag',
      'shaders/droplet/shared.frag',
    ];
    button['shaders'] = [
      'shaders/droplet/old.frag',
      'shaders/droplet/shared.frag',
    ];
    v1['payload']['lib/src/droplet/old.dart'] = '// old helper\n';
    v1['payload']['shaders/droplet/old.frag'] = '// old shader\n';

    expect(mutate(['add', 'button'], registry: _registry(v1, 'rev-1')), 0);
    expect(exists('lib/src/droplet/old.dart'), isTrue);
    expect(exists('shaders/droplet/old.frag'), isTrue);
    expect(
      List<String>.from(spec()['flutter']['shaders']),
      containsAll(['shaders/droplet/old.frag', 'shaders/droplet/shared.frag']),
    );

    output.clear();
    expect(mutate(['update', 'button']), 0);
    expect(exists('lib/src/droplet/old.dart'), isFalse);
    expect(exists('shaders/droplet/old.frag'), isFalse);
    final shaders = List<String>.from(spec()['flutter']['shaders']);
    expect(shaders, isNot(contains('shaders/droplet/old.frag')));
    expect(shaders, contains('shaders/droplet/shared.frag'));
    expect(
      receipt()['files'].keys,
      isNot(contains('lib/src/droplet/old.dart')),
    );
    expect(output.join('\n'), contains('unregister 1 shader(s)'));
  });

  test(
    'update leaves locally edited stale files on disk but stops owning them',
    () {
      final v1 = _fixtureJson();
      final button = v1['items']['button'] as Map<String, dynamic>;
      button['files'] = [
        'lib/ui/droplet/button.dart',
        'lib/src/droplet/old.dart',
      ];
      v1['payload']['lib/src/droplet/old.dart'] = '// old helper\n';
      expect(mutate(['add', 'button'], registry: _registry(v1, 'rev-1')), 0);
      File('${app.path}/lib/src/droplet/old.dart')
          .writeAsStringSync('// my private old helper\n');
      output.clear();
      expect(mutate(['update', 'button']), 0);
      expect(file('lib/src/droplet/old.dart'), '// my private old helper\n');
      expect(
        receipt()['files'].keys,
        isNot(contains('lib/src/droplet/old.dart')),
      );
      expect(
        output.join('\n'),
        contains('leaving user edit: lib/src/droplet/old.dart'),
      );
    },
  );

  test('remove keeps shared files for remaining owners, then deletes the last copy', () {
    expect(mutate(['add', 'button', 'date-reel']), 0);
    output.clear();
    expect(mutate(['remove', 'button']), 0);
    expect(exists('lib/ui/droplet/button.dart'), isFalse);
    expect(exists('lib/ui/droplet/date_reel.dart'), isTrue);
    expect(exists('lib/src/droplet/shared.dart'), isTrue);
    expect(exists('shaders/droplet/shared.frag'), isTrue);
    expect(receipt()['items'], ['date-reel']);
    expect(receipt()['files'], contains('lib/src/droplet/shared.dart'));
    expect(
      List<String>.from(spec()['flutter']['shaders']),
      contains('shaders/droplet/shared.frag'),
    );
    expect(output.join('\n'), contains('Removed: button.'));

    output.clear();
    expect(mutate(['remove', 'date-reel']), 0);
    expect(exists('lib/ui/droplet/date_reel.dart'), isFalse);
    expect(exists('lib/src/droplet/shared.dart'), isFalse);
    expect(exists('shaders/droplet/shared.frag'), isFalse);
    expect(receipt()['items'], isEmpty);
    expect(receipt()['files'], isEmpty);
    final shaders = List<String>.from(spec()['flutter']['shaders']);
    expect(shaders, ['shaders/existing.frag']);
  });

  test(
    'remove preserves edited files and examples while dropping ownership',
    () {
      expect(mutate(['add', 'settings-card', '--example']), 0);
      const examplePath = 'lib/ui/droplet/examples/settings_card.dart';
      File('${app.path}/lib/ui/droplet/settings_card.dart')
          .writeAsStringSync('// my custom card\n');
      File('${app.path}/$examplePath')
          .writeAsStringSync('// my custom example\n');
      output.clear();
      expect(mutate(['remove', 'settings-card']), 0);
      expect(file('lib/ui/droplet/settings_card.dart'), '// my custom card\n');
      expect(file(examplePath), '// my custom example\n');
      expect(exists('lib/ui/droplet/LICENSE'), isFalse);
      expect(exists('lib/src/droplet/shared.dart'), isFalse);
      expect(exists('shaders/droplet/shared.frag'), isFalse);
      expect(exists('.droplet/registry.lock.json'), isTrue);
      expect(receipt()['items'], isEmpty);
      expect(receipt()['files'], isEmpty);
      expect(receipt()['examples'], isEmpty);
      expect(
        output.join('\n'),
        contains('leaving user edit: lib/ui/droplet/settings_card.dart'),
      );
      expect(output.join('\n'), contains('leaving user edit: $examplePath'));
      expect(() => mutate(['remove', 'settings-card']), throwsFormatException);
      expect(() => mutate(['remove']), throwsFormatException);
    },
  );

  test('remove deletes an unmodified example of the removed block', () {
    expect(mutate(['add', 'settings-card', '--example']), 0);
    const examplePath = 'lib/ui/droplet/examples/settings_card.dart';
    expect(exists(examplePath), isTrue);
    expect(mutate(['remove', 'settings-card']), 0);
    expect(exists(examplePath), isFalse);
  });

  test('remove works for an installed item missing from a newer registry', () {
    expect(mutate(['add', 'button']), 0);
    final empty = registryFromJson({
      'reference': 'fixture-reference',
      'items': <String, dynamic>{},
      'payload': <String, String>{},
    });
    expect(mutate(['remove', 'button'], registry: empty), 0);
    expect(exists('lib/ui/droplet/button.dart'), isFalse);
    expect(receipt()['files'], isEmpty);
  });

  test(
    'legacy receipts block mutations until migrate and doctor reports them',
    () {
      File('${app.path}/.liquid/registry.lock.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"schema":1,"items":[],"files":{}}');
      final before = pubspec.readAsStringSync();
      expect(() => mutate(['add', 'button']), throwsFormatException);
      expect(pubspec.readAsStringSync(), before);
      expect(exists('.droplet/registry.lock.json'), isFalse);
      output.clear();
      expect(call(['doctor']), 1);
      expect(output.join('\n'), contains('run droplet migrate'));
    },
  );

  test(
    'init creates optional project config once and doctor checks app state',
    () {
      expect(call(['init']), 0);
      final cfg =
          jsonDecode(file('.droplet/config.json')) as Map<String, dynamic>;
      expect(cfg['schema'], 1);
      expect(cfg['ui'], 'lib/ui/droplet');
      expect(cfg['src'], 'lib/src/droplet');
      expect(cfg['shaders'], 'shaders/droplet');
      expect(cfg['examples'], 'lib/ui/droplet/examples');
      output.clear();
      expect(call(['init']), 0);
      expect(output.single, contains('Already initialized'));

      expect(mutate(['add', 'button', 'date-reel']), 0);
      output.clear();
      final healthyCode = call(['doctor']);
      expect(healthyCode, anyOf(0, 1));
      final healthy = output.join('\n');
      expect(healthy, contains('receipt: 2 installed item(s)'));
      expect(healthy, isNot(contains('modified since install')));
      expect(healthy, isNot(contains('missing:')));
      expect(
        output.where(
          (l) => l.startsWith('  problem:') && !l.contains('flutter'),
        ),
        isEmpty,
      );

      File('${app.path}/lib/ui/droplet/button.dart')
          .writeAsStringSync('// local edit\n');
      output.clear();
      expect(call(['doctor']), 1);
      expect(
        output.join('\n'),
        contains(
          'owned file modified since install: lib/ui/droplet/button.dart',
        ),
      );

      File('${app.path}/shaders/droplet/shared.frag').deleteSync();
      output.clear();
      expect(call(['doctor']), 1);
      expect(
        output.join('\n'),
        contains('owned file missing: shaders/droplet/shared.frag'),
      );

      pubspec.writeAsStringSync(
        pubspec.readAsStringSync().replaceFirst(
          'intl: ^0.20.3',
          "intl: '<0.19.0'",
        ),
      );
      output.clear();
      expect(call(['doctor']), 1);
      expect(output.join('\n'), contains('dependencies.intl requires ^0.20.3'));
    },
  );

  test('doctor reports a malformed receipt without throwing', () {
    File('${app.path}/.droplet/registry.lock.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{not json');
    output.clear();
    expect(call(['doctor']), 1);
    expect(
      output.join('\n'),
      contains('Malformed .droplet/registry.lock.json'),
    );
  });

  test('missing payload files are a conflict and write nothing', () {
    final json = _fixtureJson();
    (json['payload'] as Map).remove('lib/ui/droplet/button.dart');
    expect(mutate(['add', 'button'], registry: _registry(json)), 2);
    expect(exists('lib/ui/droplet/button.dart'), isFalse);
    expect(exists('.droplet/registry.lock.json'), isFalse);
    expect(output.join('\n'), contains('registry archive is missing file'));
  });

  test('registry validation rejects malformed entries', () {
    final badType = _fixtureJson();
    (badType['items']['button'] as Map)['type'] = 'widget';
    expect(() => registryFromJson(badType), throwsFormatException);

    final noReference = _fixtureJson()..['reference'] = '';
    expect(() => registryFromJson(noReference), throwsFormatException);

    final selfDependency = _fixtureJson();
    (selfDependency['items']['button'] as Map)['dependencies'] = ['button'];
    expect(() => registryFromJson(selfDependency), throwsFormatException);

    final missingPayload = _fixtureJson();
    (missingPayload['payload'] as Map).remove('lib/ui/droplet/button.dart');
    expect(() => registryFromJson(missingPayload), returnsNormally);
  });

  test(
    'malformed existing dependency constraint is a conflict, not a crash',
    () {
      pubspec.writeAsStringSync(
        pubspec.readAsStringSync().replaceFirst(
          'flutter:\n    sdk: flutter\n',
          "flutter:\n    sdk: flutter\n  intl: 'not-a-semver'\n",
        ),
      );
      final before = pubspec.readAsStringSync();
      expect(mutate(['add', 'date-reel']), 2);
      expect(pubspec.readAsStringSync(), before);
      expect(exists('.droplet/registry.lock.json'), isFalse);
      expect(output.join('\n'), contains('inspect dependencies.intl'));
    },
  );

  test('init and doctor reject --type before touching the project', () {
    expect(
      () => call(['init', '--type', 'component']),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'droplet init takes no --type.',
        ),
      ),
    );
    expect(exists('.droplet/config.json'), isFalse);
    expect(
      () => call(['doctor', '--type', 'component']),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'droplet doctor takes no --type.',
        ),
      ),
    );
  });

  test(
    'update deletes unmodified stale examples and preserves edited ones',
    () {
      expect(mutate(['add', 'settings-card', '--example']), 0);
      const examplePath = 'lib/ui/droplet/examples/settings_card.dart';
      final v2 = _fixtureJson();
      (v2['items']['settings-card'] as Map).remove('example');

      output.clear();
      expect(
        mutate([
          'update',
          'settings-card',
          '--example',
          '--dry-run',
        ], registry: _registry(v2, 'rev-2')),
        0,
      );
      expect(exists(examplePath), isTrue);
      expect(output.join('\n'), contains('delete $examplePath'));

      output.clear();
      expect(
        mutate([
          'update',
          'settings-card',
          '--example',
        ], registry: _registry(v2, 'rev-2')),
        0,
      );
      expect(exists(examplePath), isFalse);
      expect(receipt()['examples'], isEmpty);
      expect(output.join('\n'), isNot(contains('leaving user edit')));

      final other = Directory.systemTemp.createTempSync(
        'droplet-stale-example-',
      );
      addTearDown(() => other.deleteSync(recursive: true));
      File('${other.path}/pubspec.yaml').writeAsStringSync(
        'name: test_app\nenvironment:\n  sdk: ^3.14.4\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  # retain this comment\n  shaders:\n    - shaders/existing.frag\n',
      );
      final otherOutput = <String>[];
      expect(
        dispatch(
          [
            'add',
            'settings-card',
            '--example',
            '--cwd',
            other.path,
            '--no-pub',
          ],
          otherOutput.add,
          registry: fixture,
        ),
        0,
      );
      final editedExample = File('${other.path}/$examplePath')
        ..writeAsStringSync('// custom example\n');
      otherOutput.clear();
      expect(
        dispatch(
          [
            'update',
            'settings-card',
            '--example',
            '--cwd',
            other.path,
            '--no-pub',
          ],
          otherOutput.add,
          registry: _registry(v2, 'rev-2'),
        ),
        0,
      );
      expect(editedExample.readAsStringSync(), '// custom example\n');
      expect(
        otherOutput.join('\n'),
        contains('leaving user edit: $examplePath'),
      );
      final lock = jsonDecode(
        File('${other.path}/.droplet/registry.lock.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(lock['examples'], isEmpty);
    },
  );

  test('readReceipt rejects non-string installed item ids', () {
    final lock = File('${app.path}/.droplet/registry.lock.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode({
          'schema': 2,
          'reference': 'fixture-reference',
          'origins': <String, String>{},
          'items': [123, 'button'],
          'files': <String, String>{},
          'examples': <String, String>{},
        }),
      );
    expect(() => readReceipt(app), throwsFormatException);
    output.clear();
    expect(call(['doctor']), 1);
    expect(
      output.join('\n'),
      contains('Unrecognized .droplet/registry.lock.json shape'),
    );
    expect(lock.existsSync(), isTrue);
  });

  test('rejects redirected paths without writing to the other directory', () {
    final other = Directory.systemTemp.createTempSync('droplet-unrelated-');
    addTearDown(() => other.deleteSync(recursive: true));
    Link('${app.path}/lib').createSync(other.path);
    expect(() => mutate(['add', 'button']), throwsFormatException);
    expect(other.listSync(), isEmpty);
  }, skip: Platform.isWindows ? 'Windows symlink privileges vary' : false);
}
