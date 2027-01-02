import 'dart:convert';
import 'dart:io';

import 'package:droplets_ui_cli/src/migrate_dart.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _renames = {
  'LiquidGpuFrame': 'DropletGpuFrame',
  'LiquidActionButton': 'DropletActionButton',
  'LiquidBrightness': 'DropletBrightness',
  'LiquidButton': 'DropletButton',
  'LiquidSlideToConfirm': 'DropletSlideToConfirm',
  'LiquidTheme': 'DropletTheme',
  'showLiquidDialog': 'showDropletDialog',
};

const _legacyHostedLibrary = r'''
import 'dart:async';

class Widget {
  const Widget();
}

class BuildContext {}

class Text extends Widget {
  const Text(this.text);
  final String text;
}

class LiquidButton extends Widget {
  const LiquidButton();
  const LiquidButton.icon();
  static const String label = 'x';
  static LiquidButton create() => const LiquidButton();
}

enum LiquidBrightness { light, dark }

class LiquidActionButton extends Widget {
  const LiquidActionButton({
    required Future<void> Function() onPressed,
    required Widget child,
    Widget? pending,
    Widget? success,
    Widget? error,
    Widget Function(BuildContext, Object, StackTrace)? errorBuilder,
  });
}

class LiquidSlideToConfirm extends Widget {
  const LiquidSlideToConfirm({
    required Future<void> Function() onConfirm,
    required Widget child,
    Widget? pending,
    Widget? success,
    Widget? error,
    Widget Function(BuildContext, Object, StackTrace)? errorBuilder,
  });
}

class LiquidTheme {
  static const LiquidButton button = LiquidButton();
}

void showLiquidDialog(Widget widget) {}
''';

void _write(String root, String relative, String content) {
  final file = File(p.join(root, relative));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

void _writePackageConfig(
  String appRoot, {
  String appName = 'migration_consumer',
  String? dropletsRoot,
  String? gpuRoot,
}) {
  final packages = <Map<String, Object>>[
    {
      'name': appName,
      'rootUri': '../',
      'packageUri': 'lib/',
      'languageVersion': '3.14',
    },
    if (gpuRoot != null)
      {
        'name': 'droplets_ui_gpu',
        'rootUri': Uri.directory(gpuRoot).toString(),
        'packageUri': 'lib/',
        'languageVersion': '3.14',
      },
    if (dropletsRoot != null)
      {
        'name': 'droplets_ui',
        'rootUri': Uri.directory(dropletsRoot).toString(),
        'packageUri': 'lib/',
        'languageVersion': '3.14',
      },
  ];
  _write(
    appRoot,
    '.dart_tool/package_config.json',
    jsonEncode({'configVersion': 2, 'packages': packages}),
  );
}

void _writeAppPubspec(String root, {String? dependency}) {
  _write(
    root,
    'pubspec.yaml',
    'name: migration_consumer\n'
        'publish_to: none\n'
        'environment:\n'
        '  sdk: ^3.14.4\n'
        'dependencies:\n'
        '  flutter:\n'
        '    sdk: flutter\n'
        '${dependency == null ? '' : '  droplets_ui: $dependency\n'}',
  );
}

void main() {
  late Directory workspace;
  late Directory app;
  late Directory legacy;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('droplet-migrate-dart-');
    app = Directory(p.join(workspace.path, 'app'))..createSync();
    legacy = Directory(p.join(workspace.path, 'droplets_ui'))..createSync();
    _writeAppPubspec(app.path, dependency: '0.1.0-dev.2');
    _write(legacy.path, 'lib/droplets_ui.dart', _legacyHostedLibrary);
    _writePackageConfig(app.path, dropletsRoot: legacy.path);
  });

  tearDown(() => workspace.deleteSync(recursive: true));

  test('renames resolved optional GPU exports without changing the package name', () async {
    final gpu = p.join(workspace.path, 'gpu');
    _write(gpu, 'lib/droplets_ui_gpu.dart', 'class LiquidGpuFrame {}');
    _writePackageConfig(app.path, dropletsRoot: legacy.path, gpuRoot: gpu);
    const before =
        "import 'package:droplets_ui_gpu/droplets_ui_gpu.dart' as gpu;\ngpu.LiquidGpuFrame? frame;\n";
    _write(app.path, 'lib/main.dart', before);
    final result = await migrateDart(app, _renames);
    expect(
      result['lib/main.dart'],
      before.replaceFirst('LiquidGpuFrame', 'DropletGpuFrame'),
    );
  });

  test(
    'rewrites prefixed action slots and preserves unrelated symbols',
    () async {
      _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart' as ui;

class LiquidButton {}
const untouched = 'LiquidActionButton';
const untouchedQualified = 'ui.LiquidActionButton';

class Text extends ui.Widget {
  const Text(this.text);
  final String text;
}

ui.LiquidButton? localButton;
final brightness = ui.LiquidBrightness.dark;

void main() => runApp(ui.LiquidActionButton(
  onPressed: () async {},
  pending: const Text('Sending'),
  success: const Text('Sent'),
  error: const Text('Oops'),
  child: const Text('Send'),
));
''');

      final changes = await migrateDart(app, _renames);
      expect(changes.keys, ['lib/main.dart']);
      final result = changes['lib/main.dart']!;
      expect(
        result,
        contains("import 'package:droplets_ui/droplets_ui.dart' as ui;"),
      );
      expect(result, contains('ui.DropletActionButton('));
      expect(
        result,
        contains('ui.DropletActionPhase.running => const Text(\'Sending\')'),
      );
      expect(
        result,
        contains('ui.DropletActionPhase.completed => const Text(\'Sent\')'),
      );
      expect(
        result,
        contains('ui.DropletActionPhase.failed => const Text(\'Oops\')'),
      );
      expect(result, contains('contentBuilder:'));
      expect(result, isNot(contains('pending:')));
      expect(result, isNot(contains('success:')));
      expect(result, contains('class LiquidButton {}'));
      expect(result, contains("const untouched = 'LiquidActionButton';"));
      expect(
        result,
        contains("const untouchedQualified = 'ui.LiquidActionButton';"),
      );
      expect(result, contains('ui.DropletButton? localButton;'));
      expect(result, contains('ui.DropletBrightness.dark'));

      for (final entry in changes.entries) {
        _write(app.path, entry.key, entry.value);
      }
      expect(await migrateDart(app, _renames), isEmpty);
    },
  );

  test('rewrites app-owned imports, relative paths and slide slots', () async {
    _writeAppPubspec(app.path);
    _writePackageConfig(app.path);
    _write(app.path, 'lib/src/liquid/foundation/liquid_base.dart', r'''
class Widget {
  const Widget();
}

class BuildContext {}
''');
    _write(app.path, 'lib/src/liquid/controls/liquid_action_button.dart', r'''
import 'dart:async';
import '../foundation/liquid_base.dart';

class LiquidActionButton extends Widget {
  const LiquidActionButton({
    required Future<void> Function() onPressed,
    required Widget child,
    Widget? pending,
    Widget? success,
    Widget? error,
    Widget Function(BuildContext, Object, StackTrace)? errorBuilder,
  });
}
''');
    _write(
      app.path,
      'lib/src/liquid/controls/liquid_slide_to_confirm.dart',
      r'''
import 'dart:async';
import '../foundation/liquid_base.dart';

class LiquidSlideToConfirm extends Widget {
  const LiquidSlideToConfirm({
    required Future<void> Function() onConfirm,
    required Widget child,
    Widget? pending,
    Widget? success,
    Widget? error,
    Widget Function(BuildContext, Object, StackTrace)? errorBuilder,
  });
}
''',
    );
    _write(app.path, 'lib/src/liquid/controls/liquid_button.dart', r'''
import '../foundation/liquid_base.dart';

class LiquidButton extends Widget {
  const LiquidButton();
}
''');
    _write(app.path, 'lib/ui/liquid/action_button.dart', r'''
export '../../src/liquid/foundation/liquid_base.dart';
export '../../src/liquid/controls/liquid_action_button.dart';
''');
    _write(app.path, 'lib/ui/liquid/slide_to_confirm.dart', r'''
export '../../src/liquid/foundation/liquid_base.dart';
export '../../src/liquid/controls/liquid_slide_to_confirm.dart';
''');
    _write(app.path, 'lib/ui/liquid/button.dart', r'''
export '../../src/liquid/foundation/liquid_base.dart';
export '../../src/liquid/controls/liquid_button.dart';
''');
    _write(app.path, 'lib/main.dart', r'''
import 'package:migration_consumer/ui/liquid/action_button.dart' as ui;
import 'package:migration_consumer/ui/liquid/slide_to_confirm.dart' as slide;
import 'ui/liquid/button.dart' as old;

class LiquidButton {}

class Text extends ui.Widget {
  const Text(this.text);
  final String text;
}

void main() {
  final local = LiquidButton();
  final action = ui.LiquidActionButton(
    onPressed: () async {},
    pending: const Text('Pending'),
    error: const Text('Failed'),
    child: const Text('Go'),
  );
  final slider = slide.LiquidSlideToConfirm(
    onConfirm: () async {},
    success: const Text('Done'),
    errorBuilder: (context, error, stack) => const Text('Bad'),
    child: const Text('Slide'),
  );
  final oldButton = old.LiquidButton();
  print([local, action, slider, oldButton]);
}
''');
    _write(app.path, 'lib/src/pages/home.dart', r'''
import '../../ui/liquid/action_button.dart';

Widget buildPage() => LiquidActionButton(
  onPressed: () async {},
  success: const Text('Saved'),
  child: const Text('Save'),
);
''');

    final changes = await migrateDart(app, _renames);
    expect(changes.keys.toSet(), {'lib/main.dart', 'lib/src/pages/home.dart'});
    expect(
      changes.keys.any(
        (path) =>
            path.startsWith('lib/ui/liquid/') ||
            path.startsWith('lib/src/liquid/'),
      ),
      isFalse,
    );

    final main = changes['lib/main.dart']!;
    expect(
      main,
      contains(
        "import 'package:migration_consumer/ui/droplet/action_button.dart' as ui;",
      ),
    );
    expect(
      main,
      contains(
        "import 'package:migration_consumer/ui/droplet/slide_to_confirm.dart' as slide;",
      ),
    );
    expect(main, contains("import 'ui/droplet/button.dart' as old;"));
    expect(main, contains('ui.DropletActionButton('));
    expect(
      main,
      contains('ui.DropletActionPhase.running => const Text(\'Pending\')'),
    );
    expect(
      main,
      contains('ui.DropletActionPhase.failed => const Text(\'Failed\')'),
    );
    expect(main, isNot(contains('ui.DropletActionPhase.completed')));
    expect(main, isNot(contains('pending:')));
    expect(main, isNot(contains('error:')));
    expect(main, contains('slide.DropletSlideToConfirm('));
    expect(
      main,
      contains('slide.DropletActionPhase.completed => const Text(\'Done\')'),
    );
    expect(main, contains('slide.DropletActionPhase.failed =>'));
    expect(main, contains('state.error!'));
    expect(main, contains('contentBuilder:'));
    expect(main, contains('class LiquidButton {}'));
    expect(main, contains('final local = LiquidButton();'));
    expect(main, contains('old.DropletButton()'));

    final home = changes['lib/src/pages/home.dart']!;
    expect(home, contains("import '../../ui/droplet/action_button.dart';"));
    expect(home, contains('DropletActionButton('));
    expect(
      home,
      contains('DropletActionPhase.completed => const Text(\'Saved\')'),
    );
    expect(home, contains('_ => child'));

    for (final entry in changes.entries) {
      _write(app.path, entry.key, entry.value);
    }
    expect(await migrateDart(app, _renames), isEmpty);
  });

  test(
    'updates show/hide combinators, annotations and static references',
    () async {
      _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart' as ui;
import 'package:droplets_ui/droplets_ui.dart'
    show LiquidButton, showLiquidDialog;
import 'package:droplets_ui/droplets_ui.dart' hide LiquidTheme;

class LiquidButton {}
const untouched = 'LiquidButton';

@ui.LiquidButton.icon()
class Marked {}

ui.LiquidButton? field;

void main() {
  final local = LiquidButton();
  final type = ui.LiquidButton;
  final label = ui.LiquidButton.label;
  final made = ui.LiquidButton.create();
  ui.showLiquidDialog(local);
  print([untouched, local, type, label, made, field]);
}
''');

      final changes = await migrateDart(app, _renames);
      final result = changes['lib/main.dart']!;
      expect(result, contains('show DropletButton, showDropletDialog;'));
      expect(result, contains('hide DropletTheme;'));
      expect(result, contains('@ui.DropletButton.icon()'));
      expect(result, contains('ui.DropletButton? field;'));
      expect(result, contains('final local = LiquidButton();'));
      expect(result, contains('final type = ui.DropletButton;'));
      expect(result, contains('final label = ui.DropletButton.label;'));
      expect(result, contains('final made = ui.DropletButton.create();'));
      expect(result, contains('ui.showDropletDialog(local);'));
      expect(result, contains('class LiquidButton {}'));
      expect(result, contains("const untouched = 'LiquidButton';"));
    },
  );

  const slot =
      "LiquidActionButton(onPressed: press, pending: Text('Wait'), child: Text('Go'))";
  for (final declaration in [
    'const action = $slot;',
    'const actions = [$slot];',
    'class A { static const action = $slot; }',
    'final parent = const Box($slot);',
  ]) {
    test('refuses closure in constant context: $declaration', () async {
      _write(app.path, 'lib/main.dart', """
import 'package:droplets_ui/droplets_ui.dart';
Future<void> press() async {}
class Box { const Box(this.action); final Widget action; }
$declaration
""");
      await expectLater(migrateDart(app, _renames), throwsFormatException);
    });
  }

  for (final prefix in ['state', 'child', 'context']) {
    test(
      'reserves the phase import prefix $prefix and preserves comments',
      () async {
        _write(app.path, 'lib/main.dart', """
import 'package:droplets_ui/droplets_ui.dart' as $prefix // keep
    hide DropletActionPhase;
import 'package:droplets_ui/droplets_ui.dart' show Text;
Future<void> press() async {}
final action = $prefix.$slot;
""");
        final result = (await migrateDart(app, _renames))['lib/main.dart']!;
        expect(result, contains('$prefix.DropletActionPhase.running'));
        expect(result, contains('${prefix}_'));
        expect(result, contains('// keep\n'));
        expect(result, isNot(contains('hide DropletActionPhase')));
      },
    );
  }

  test('does not guess a phase prefix through a restricted barrel', () async {
    _write(
      app.path,
      'lib/actions.dart',
      "export 'package:droplets_ui/droplets_ui.dart' show LiquidActionButton, Text;",
    );
    _write(app.path, 'lib/main.dart', """
import 'actions.dart';
import 'package:droplets_ui/droplets_ui.dart' as theme show LiquidTheme;
Future<void> press() async {}
final action = $slot;
""");
    await expectLater(migrateDart(app, _renames), throwsFormatException);
  });

  test(
    'removes const from action calls that gain a contentBuilder closure',
    () async {
      _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  final action = const LiquidActionButton(
    onPressed: _onPressed,
    pending: Text('Sending'),
    child: Text('Send'),
  );
  final slider = const LiquidSlideToConfirm(
    onConfirm: _onConfirm,
    success: Text('Done'),
    child: Text('Slide'),
  );
  print([action, slider]);
}

Future<void> _onPressed() async {}
Future<void> _onConfirm() async {}
''');
      final changes = await migrateDart(app, _renames);
      final result = changes['lib/main.dart']!;
      expect(result, isNot(contains('const LiquidActionButton')));
      expect(result, isNot(contains('const LiquidSlideToConfirm')));
      expect(result, contains('final action = DropletActionButton('));
      expect(result, contains('final slider = DropletSlideToConfirm('));
      expect(result, contains('contentBuilder:'));
      expect(result, contains("DropletActionPhase.running => Text('Sending')"));
    },
  );

  test(
    'migrates nested action slot calls inside outer slot arguments',
    () async {
      _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  final action = LiquidActionButton(
    onPressed: _onPressed,
    pending: LiquidActionButton(
      onPressed: _onOther,
      pending: const Text('Inner pending'),
      errorBuilder: (context, error, stack) => LiquidSlideToConfirm(
        onConfirm: _onConfirm,
        success: const Text('Inner done'),
        child: const Text('Inner slide'),
      ),
      child: const Text('Inner'),
    ),
    child: const Text('Outer'),
  );
  print(action);
}

Future<void> _onPressed() async {}
Future<void> _onOther() async {}
Future<void> _onConfirm() async {}
''');
      final changes = await migrateDart(app, _renames);
      final result = changes['lib/main.dart']!;
      expect(result, isNot(contains('pending:')));
      expect(result, isNot(contains('success:')));
      expect(result, isNot(contains('errorBuilder:')));
      expect('contentBuilder:'.allMatches(result).length, 3);
      expect(
        result,
        contains("DropletActionPhase.running => const Text('Inner pending')"),
      );
      expect(
        result,
        contains("DropletActionPhase.completed => const Text('Inner done')"),
      );
    },
  );

  test('rejects malformed output before returning a migration plan', () async {
    _write(app.path, 'lib/main.dart', '''
import 'package:droplets_ui/droplets_ui.dart';
final button = LiquidButton();
''');
    await expectLater(
      migrateDart(app, {..._renames, 'LiquidButton': 'Broken('}),
      throwsFormatException,
    );
  });

  for (final clause in [
    'LiquidTheme /* keep, this note */, DropletActionPhase',
    'LiquidTheme, /* keep, this note */ DropletActionPhase',
    'DropletActionPhase /* keep, this note */, LiquidTheme',
    '/* keep, this note */ DropletActionPhase',
    'LiquidTheme, // keep, this note\n DropletActionPhase',
  ]) {
    test('preserves comments in hide $clause', () async {
      _write(app.path, 'lib/main.dart', '''
import 'package:droplets_ui/droplets_ui.dart' hide $clause;
final action = LiquidActionButton(
  onPressed: () async {}, pending: const Text('Sending'), child: const Text('Send'),
);
''');
      final result = (await migrateDart(app, _renames))['lib/main.dart']!;
      expect(result, contains('keep, this note'));
      expect(result.split(';').first, isNot(contains('DropletActionPhase')));
      expect(result, contains('DropletActionPhase.running'));
      if (clause.contains('LiquidTheme')) {
        expect(result, contains('DropletTheme'));
      }
    });
  }

  test('keeps the generated phase visible through hide combinators', () async {
    _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart' hide DropletActionPhase;

void main() {
  final action = LiquidActionButton(
    onPressed: () async {},
    pending: const Text('Sending'),
    child: const Text('Send'),
  );
  print(action);
}
''');
    final changes = await migrateDart(app, _renames);
    final result = changes['lib/main.dart']!;
    expect(result, contains("import 'package:droplets_ui/droplets_ui.dart';"));
    expect(result, isNot(contains('hide DropletActionPhase')));
    expect(
      result,
      contains("DropletActionPhase.running => const Text('Sending')"),
    );

    _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart' as ui hide DropletActionPhase, LiquidTheme;

void main() {
  final action = ui.LiquidActionButton(
    onPressed: () async {},
    pending: const Text('Sending'),
    child: const Text('Send'),
  );
  print(action);
}
''');
    final prefixed = (await migrateDart(app, _renames))['lib/main.dart']!;
    expect(prefixed, contains("as ui hide DropletTheme;"));
    expect(prefixed, isNot(contains('DropletActionPhase,')));
    expect(prefixed, isNot(contains(', DropletActionPhase')));
    expect(
      prefixed,
      contains("ui.DropletActionPhase.running => const Text('Sending')"),
    );
  });

  test('keeps the generated phase visible through show combinators', () async {
    _write(app.path, 'lib/main.dart', r'''
import 'package:droplets_ui/droplets_ui.dart' as ui show LiquidActionButton;

void main() => ui.LiquidActionButton(
  onPressed: () async {},
  pending: const Text('Sending'),
  child: const Text('Send'),
);
''');

    final changes = await migrateDart(app, _renames);
    final result = changes['lib/main.dart']!;
    expect(result, contains('show DropletActionButton, DropletActionPhase;'));
    expect(result, contains('ui.DropletActionButton('));
    expect(
      result,
      contains('ui.DropletActionPhase.running => const Text(\'Sending\')'),
    );
    expect(result, contains('_ => child'));
  });
}
