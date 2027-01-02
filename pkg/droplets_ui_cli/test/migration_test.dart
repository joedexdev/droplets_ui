import 'dart:io';

import 'package:droplets_ui_cli/src/migration.dart';
import 'package:test/test.dart';

void main() {
  late Directory app;
  late List<String> output;

  setUp(() {
    app = Directory.systemTemp.createTempSync('droplet-migration-');
    output = [];
  });

  tearDown(() => app.deleteSync(recursive: true));

  void writePubspec(String text) =>
      File('${app.path}/pubspec.yaml').writeAsStringSync(text);

  void writePackageConfig() {
    final file = File('${app.path}/.dart_tool/package_config.json');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('{"configVersion":2,"packages":[]}');
  }

  test('rejects non-map pubspec roots with FormatException', () async {
    for (final spec in ['', 'just a scalar', '- one\n- two\n']) {
      writePubspec(spec);
      await expectLater(
        migrate(['--cwd', app.path], output.add),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('pubspec'),
          ),
        ),
      );
      expect(File('${app.path}/pubspec.yaml').readAsStringSync(), spec);
    }
  });

  test('rejects non-map dependencies with FormatException', () async {
    for (final spec in [
      'name: test_app\ndependencies: 42\n',
      'name: test_app\ndependencies:\n  - flutter\n',
    ]) {
      writePubspec(spec);
      await expectLater(
        migrate(['--cwd', app.path], output.add),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('dependencies'),
          ),
        ),
      );
      expect(File('${app.path}/pubspec.yaml').readAsStringSync(), spec);
    }
  });

  test('rejects path and git dependencies without rewriting pubspec', () async {
    const specs = [
      '''
name: test_app
dependencies:
  droplets_ui: ^0.1.0
dependency_overrides:
  droplets_ui:
    path: ../droplets_ui
''',
      '''
name: test_app
environment:
  sdk: ^3.14.4
dependencies:
  flutter:
    sdk: flutter
  droplets_ui:
    path: ../droplets_ui
''',
      '''
name: test_app
environment:
  sdk: ^3.14.4
dependencies:
  flutter:
    sdk: flutter
  droplets_ui:
    git:
      url: https://example.invalid/droplets_ui.git
''',
    ];
    writePackageConfig();
    for (final spec in specs) {
      writePubspec(spec);
      await expectLater(
        migrate(['--cwd', app.path], output.add),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('hosted'),
          ),
        ),
      );
      expect(File('${app.path}/pubspec.yaml').readAsStringSync(), spec);
      expect(
        File('${app.path}/.droplet/migration-v1.backup.json').existsSync(),
        isFalse,
      );
    }
  });

  test(
    'rejects malformed droplets_ui constraints with FormatException',
    () async {
      const spec = '''
name: test_app
environment:
  sdk: ^3.14.4
dependencies:
  flutter:
    sdk: flutter
  droplets_ui: not-a-semver
''';
      writePubspec(spec);
      writePackageConfig();
      await expectLater(
        migrate(['--cwd', app.path], output.add),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('dependencies.droplets_ui'),
          ),
        ),
      );
      expect(File('${app.path}/pubspec.yaml').readAsStringSync(), spec);
    },
  );

  test('dry-run plans a hosted 0.1 pubspec upgrade', () async {
    const spec = '''
name: test_app
environment:
  sdk: ^3.14.4
dependencies:
  flutter:
    sdk: flutter
  droplets_ui: ^0.1.0
''';
    writePubspec(spec);
    writePackageConfig();
    expect(await migrate(['--cwd', app.path, '--dry-run'], output.add), 0);
    expect(File('${app.path}/pubspec.yaml').readAsStringSync(), spec);
    expect(output.join('\n'), contains('Preview: 1 changes.'));
  });
}
