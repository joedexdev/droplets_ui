/// Standalone editable Droplets UI source installer.
///
/// Public surface:
///  * [dispatch] — the command-line entry point used by `bin/droplet.dart`;
///  * the registry, receipt and installer types below, so tests and embedding
///    tools can drive individual commands with an injected registry.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import 'src/installer.dart';
import 'src/receipt.dart';
import 'src/registry.dart';
import 'src/support.dart';

export 'src/installer.dart'
    show AppInfo, MutateOptions, installCommand, resolveApp;
export 'src/receipt.dart'
    show
        Receipt,
        ReceiptKind,
        configPath,
        detectReceiptKind,
        legacyReceiptPath,
        readReceipt,
        receiptPath;
export 'src/registry.dart'
    show Registry, RegistryItem, loadRegistry, registryFromJson, registryKinds;
export 'src/support.dart'
    show
        FileChange,
        applyChanges,
        digestOf,
        examplePath,
        importOf,
        readFile,
        targetFile;

const usage = '''
droplet add <item> [...] [--dry-run] [--no-pub] [--example] [--cwd DIR]
droplet update [item ...] [--dry-run] [--no-pub] [--example] [--cwd DIR]
droplet remove <item> [...] [--dry-run] [--cwd DIR]
droplet diff [item ...] [--cwd DIR]
droplet list [--type component|motion|block]
droplet view <item>
droplet doctor [--cwd DIR]
droplet init [--cwd DIR]
droplet migrate [--dry-run] [--cwd DIR]

Run droplet list to see the available item ids.
Copies editable Dart (and required shaders) into an existing Flutter app.
Existing customizations are never overwritten. No Node or runtime installer.''';

/// Runs a Droplets UI source-installer command.
///
/// [args] are the command-line arguments, such as `['list']` or
/// `['add', 'button', '--dry-run']`. [say] receives output lines. Returns zero
/// on success; invalid commands, incompatible constraints and file conflicts
/// throw a [FormatException], [StateError] or filesystem exception. Callers
/// should handle errors without overwriting local customizations.
///
/// An optional [registry] can be supplied by tests or embedding tools; when it
/// is omitted the registry embedded in the executable is loaded lazily.
int dispatch(
  List<String> args,
  void Function(String) say, {
  Registry? registry,
}) {
  if (args.isEmpty || args.any((x) => x == '--help' || x == '-h')) {
    say(usage);
    return 0;
  }
  final cmd = args.first;
  final parsed = _parseArgs(args.sublist(1));
  Registry reg() => registry ?? loadRegistry();

  switch (cmd) {
    case 'list':
      _rejectMutatingFlags(parsed, cmd, allowType: true);
      if (parsed.ids.isNotEmpty) _rejectUnexpectedIds(parsed, cmd);
      return listCommand(reg(), parsed.type, say);
    case 'view':
      _rejectMutatingFlags(parsed, cmd);
      if (parsed.ids.length != 1) {
        throw const FormatException('droplet view needs exactly one item id.');
      }
      return viewCommand(reg(), parsed.ids.single, say);
    case 'init':
      _rejectMutatingFlags(parsed, cmd);
      _rejectUnexpectedIds(parsed, cmd);
      if (parsed.type != null) {
        throw const FormatException('droplet init takes no --type.');
      }
      return initCommand(parsed.cwd, say);
    case 'doctor':
      _rejectMutatingFlags(parsed, cmd);
      _rejectUnexpectedIds(parsed, cmd);
      if (parsed.type != null) {
        throw const FormatException('droplet doctor takes no --type.');
      }
      return doctorCommand(parsed.cwd, reg(), say);
    case 'add':
    case 'update':
    case 'remove':
    case 'diff':
      if (parsed.type != null) {
        throw FormatException('droplet $cmd takes no --type.');
      }
      if (parsed.example && (cmd == 'remove' || cmd == 'diff')) {
        throw FormatException('droplet $cmd takes no --example.');
      }
      return installCommand(
        cwd: Directory(parsed.cwd ?? Directory.current.path),
        registry: reg(),
        command: cmd,
        ids: parsed.ids,
        options: MutateOptions(
          dryRun: parsed.dryRun,
          noPub: parsed.noPub,
          withExamples: parsed.example,
        ),
        say: say,
      );
    default:
      throw FormatException('Unknown command: $cmd\n$usage');
  }
}

class _ParsedArgs {
  final List<String> ids = [];
  String? cwd;
  String? type;
  bool dryRun = false;
  bool noPub = false;
  bool example = false;
}

_ParsedArgs _parseArgs(List<String> args) {
  final result = _ParsedArgs();
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (!arg.startsWith('--')) {
      result.ids.add(arg);
      continue;
    }
    switch (arg) {
      case '--cwd':
        if (++i >= args.length) {
          throw const FormatException('--cwd needs an app directory.');
        }
        result.cwd = args[i];
      case '--type':
        if (++i >= args.length) {
          throw const FormatException(
            '--type needs component, motion or block.',
          );
        }
        result.type = args[i];
      case '--dry-run':
        result.dryRun = true;
      case '--no-pub':
        result.noPub = true;
      case '--example':
        result.example = true;
      default:
        throw FormatException('Unknown option "$arg"; see droplet --help.');
    }
  }
  return result;
}

void _rejectUnexpectedIds(_ParsedArgs parsed, String cmd) {
  if (parsed.ids.isNotEmpty) {
    throw FormatException('droplet $cmd takes no item ids.');
  }
}

void _rejectMutatingFlags(
  _ParsedArgs parsed,
  String cmd, {
  bool allowType = false,
}) {
  if (parsed.dryRun) throw FormatException('droplet $cmd takes no --dry-run.');
  if (parsed.noPub) throw FormatException('droplet $cmd takes no --no-pub.');
  if (parsed.example) throw FormatException('droplet $cmd takes no --example.');
  if (!allowType && parsed.type != null) {
    throw FormatException('droplet $cmd takes no --type.');
  }
}

/// Print every registry item id, optionally filtered by item [type].
int listCommand(Registry registry, String? type, void Function(String) say) {
  if (type != null && !registryKinds.contains(type)) {
    throw FormatException(
      'Unknown --type "$type"; expected ${registryKinds.join(", ")}.',
    );
  }
  for (final id in registry.ids) {
    final item = registry.items[id]!;
    if (type != null && item.type != type) continue;
    say(id);
  }
  return 0;
}

/// Print a human-readable summary of one registry item.
int viewCommand(Registry registry, String id, void Function(String) say) {
  final item = registry.item(id);
  say(id);
  say('  type: ${item.type}');
  if (item.description.isNotEmpty) say('  description: ${item.description}');
  say('  entry: ${item.entry}');
  say('  files: ${item.files.length}');
  if (item.shaders.isNotEmpty) say('  shaders: ${item.shaders.length}');
  if (item.dependencies.isNotEmpty) {
    say('  dependencies: ${item.dependencies.join(", ")}');
  }
  if (item.pub.isNotEmpty) {
    say(
      '  packages: ${item.pub.entries.map((e) => '${e.key} ${e.value}').join(", ")}',
    );
  }
  if (item.hasExample) {
    say('  example: available (droplet add $id --example)');
  }
  return 0;
}

/// Write optional installer preferences for the app at [cwd].
int initCommand(String? cwd, void Function(String) say) {
  final app = resolveApp(Directory(cwd ?? Directory.current.path));
  final cfg = targetFile(app.root, configPath);
  if (cfg.existsSync()) {
    say('Already initialized: $configPath');
    return 0;
  }
  cfg.parent.createSync(recursive: true);
  cfg.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
          'schema': 1,
          'ui': 'lib/ui/droplet',
          'src': 'lib/src/droplet',
          'shaders': 'shaders/droplet',
          'examples': 'lib/ui/droplet/examples',
        }) +
        '\n',
  );
  say('Initialized ${app.name}.');
  say('  ui:       lib/ui/droplet');
  say('  src:      lib/src/droplet');
  say('  shaders:  shaders/droplet');
  say('  examples: lib/ui/droplet/examples');
  say('Edit $configPath to customize these paths.');
  return 0;
}

/// Inspect an app's environment, receipt, dependencies and owned files.
int doctorCommand(String? cwd, Registry registry, void Function(String) say) {
  final app = resolveApp(Directory(cwd ?? Directory.current.path));
  final problems = <String>[];
  final notes = <String>[];

  // SDK availability.
  final sdk = _flutterVersion();
  if (sdk == null) {
    problems.add('flutter SDK not found on PATH');
  } else {
    notes.add('flutter: $sdk');
  }

  // Environment constraints, mirroring the installer's own gate.
  final env = app.yaml['environment'];
  for (final constraint in {'sdk': '^3.14.4', 'flutter': '>=3.50.4'}.entries) {
    final value = env is YamlMap ? env[constraint.key] : null;
    if (value is String && !_compatible(value, constraint.value)) {
      problems.add(
        'environment.${constraint.key} excludes ${constraint.value} (found $value)',
      );
    } else if (value == null) {
      notes.add('environment.${constraint.key}: unset (defaults apply)');
    }
  }

  // Receipt state.
  final kind = detectReceiptKind(app.root);
  final legacyPresent = File(p.join(app.root.path, legacyReceiptPath))
      .existsSync();
  switch (kind) {
    case ReceiptKind.legacy:
      problems.add(
        'legacy .liquid/registry.lock.json present; run droplet migrate',
      );
    case ReceiptKind.none:
      notes.add('no receipt: no items installed');
    case ReceiptKind.current:
      if (legacyPresent) {
        problems.add(
          'both .droplet/registry.lock.json and legacy .liquid/registry.lock.json are present',
        );
      }
      try {
        final receipt = readReceipt(app.root);
        notes.add('receipt: ${receipt.items.length} installed item(s)');
        final installed = receipt.items.toSet();
        for (final id in installed) {
          if (!registry.items.containsKey(id)) {
            problems.add('installed item "$id" is missing from this registry');
          }
        }
        for (final id in installed) {
          final item = registry.items[id];
          if (item == null) continue;
          _checkDeps(registry, app.yaml, item, problems);
        }
        _checkFiles(app.root, receipt.files, 'owned file', problems);
        _checkFiles(app.root, receipt.examples, 'example', problems);
      } on FormatException catch (error) {
        problems.add(error.message);
      }
  }

  say('Droplets UI doctor (${app.name})');
  for (final note in notes) {
    say('  ok: $note');
  }
  for (final problem in problems) {
    say('  problem: $problem');
  }
  if (problems.isEmpty) {
    say('No problems found.');
    return 0;
  }
  say('${problems.length} problem(s) found.');
  return 1;
}

bool _compatible(String actual, String required) {
  try {
    return VersionConstraint.parse(actual)
        .allowsAny(VersionConstraint.parse(required));
  } on FormatException {
    return false;
  }
}

void _checkDeps(
  Registry registry,
  Map<dynamic, dynamic> yaml,
  RegistryItem item,
  List<String> problems,
) {
  final deps = yaml['dependencies'];
  if (deps is! YamlMap) return;
  for (final entry in item.pub.entries) {
    final existing = deps[entry.key];
    if (existing is! String || !_compatible(existing, entry.value)) {
      problems.add(
        '${item.id}: dependencies.${entry.key} requires ${entry.value} (found $existing)',
      );
    }
  }
  final flutter = yaml['flutter'];
  final shaders = flutter is YamlMap ? flutter['shaders'] : null;
  if (shaders is YamlList) {
    for (final shader in item.shaders) {
      if (!shaders.contains(shader)) {
        problems.add('${item.id}: shader not registered: $shader');
      }
    }
  } else if (item.shaders.isNotEmpty) {
    problems.add('${item.id}: flutter.shaders is missing or not a list');
  }
}

void _checkFiles(
  Directory root,
  Map<String, String> hashes,
  String label,
  List<String> problems,
) {
  for (final entry in hashes.entries) {
    String? current;
    try {
      current = readFile(targetFile(root, entry.key));
    } on FormatException catch (error) {
      problems.add('$label invalid path ${entry.key}: ${error.message}');
      continue;
    }
    if (current == null) {
      problems.add('$label missing: ${entry.key}');
    } else if (digestOf(current) != entry.value) {
      problems.add('$label modified since install: ${entry.key}');
    }
  }
}

String? _flutterVersion() {
  try {
    final result = Process.runSync(
      Platform.isWindows ? 'flutter.bat' : 'flutter',
      ['--version'],
    );
    if (result.exitCode != 0) return null;
    final line = (result.stdout as String).trim().split('\n').first.trim();
    return line.isEmpty ? null : line;
  } on ProcessException {
    return null;
  }
}
