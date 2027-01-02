import 'dart:convert';
import 'dart:io';

import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import '../droplets_ui_cli.dart' show dispatch;
import 'migrate_dart.dart';
import 'registry.g.dart';
import 'support.dart';

const _legacy = '.liquid/registry.lock.json';
const _current = '.droplet/registry.lock.json';
const _backup = '.droplet/migration-v1.backup.json';
const _version = '0.2.0-dev.5';

/// Resolve consumers against the old dependencies before replacing any source.
/// Stage the new registry in a scratch app and commit all changes together.
Future<int> migrate(List<String> args, void Function(String) say) async {
  var cwd = Directory.current.path;
  var dry = false;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--dry-run') {
      dry = true;
    } else if (args[i] == '--cwd' && i + 1 < args.length) {
      cwd = args[++i];
    } else {
      throw const FormatException(
        'Usage: droplet migrate [--dry-run] [--cwd DIR]',
      );
    }
  }
  final root = Directory(Directory(cwd).resolveSymbolicLinksSync());
  String? read(String path) => readFile(targetFile(root, path));
  final old = read(_legacy);
  final spec = read('pubspec.yaml');
  if (spec == null) {
    throw const FormatException('Expected an app pubspec.yaml.');
  }
  final loaded = loadYaml(spec);
  if (loaded is! YamlMap) {
    throw const FormatException('Expected a pubspec.yaml mapping.');
  }
  final yaml = loaded;
  final dependencies = yaml['dependencies'];
  if (dependencies != null && dependencies is! YamlMap) {
    throw const FormatException(
      'Expected pubspec dependencies to be a YAML mapping.',
    );
  }
  final dependency = dependencies is YamlMap ? dependencies['droplets_ui'] : null;
  if (old == null && (read(_current) != null || dependency == null)) {
    say('No legacy installation found.');
    return 0;
  }
  if (old != null && (dependency != null || read(_current) != null)) {
    throw const FormatException(
      'Mixed installations. Resolve the two source trees before migrating.',
    );
  }
  final updates = <String, String?>{};
  final before = <String, String?>{};
  void plan(String path, String? value, {bool create = false}) {
    final previous = read(path);
    if (create && previous != null) {
      throw FormatException('Existing file conflicts with migration: $path');
    }
    if (previous == value) return;
    before[path] = previous;
    updates[path] = value;
  }

  final editor = YamlEditor(spec);
  if (old != null) {
    final lock = jsonDecode(old) as Map;
    if (lock['schema'] != 1 ||
        lock['items'] is! List ||
        lock['files'] is! Map) {
      throw const FormatException('Invalid v1 source receipt.');
    }
    final ids = List<String>.from(lock['items'] as List);
    if (ids.isEmpty ||
        ids.any((id) => !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(id))) {
      throw const FormatException('Invalid legacy component list.');
    }
    final files = Map<String, String>.from(lock['files'] as Map);
    final conflicts = <String>[];
    for (final entry in files.entries) {
      final path = entry.key;
      if (!path.startsWith('lib/ui/liquid/') &&
          !path.startsWith('lib/src/liquid/') &&
          !path.startsWith('shaders/liquid/')) {
        throw FormatException('Unexpected legacy receipt path: $path');
      }
      final source = read(path);
      if (source == null || digestOf(source) != entry.value) {
        conflicts.add(path);
      } else {
        plan(path, null);
      }
    }
    if (conflicts.isNotEmpty) {
      for (final path in conflicts) {
        say('conflict: locally changed or missing $path');
      }
      say('No files changed. Reconcile these edits before migrating.');
      return 2;
    }
    final shaders = yaml['flutter']?['shaders'];
    if (shaders is YamlList) {
      for (var i = shaders.length - 1; i >= 0; --i) {
        if (files.containsKey(shaders[i])) {
          editor.remove(['flutter', 'shaders', i]);
        }
      }
    }
    final temp = Directory.systemTemp.createTempSync('droplet-stage-');
    try {
      final stagedSpec = targetFile(temp, 'pubspec.yaml')
        ..writeAsStringSync(editor.toString());
      final result = dispatch([
        'add',
        ...ids,
        '--no-pub',
        '--cwd',
        temp.path,
      ], (_) {});
      if (result != 0) {
        throw const FormatException('Could not stage the new source tree.');
      }
      final receipt = targetFile(temp, _current).readAsStringSync();
      final installed = jsonDecode(receipt) as Map;
      for (final path in (installed['files'] as Map).keys.cast<String>()) {
        plan(path, targetFile(temp, path).readAsStringSync(), create: true);
      }
      plan('pubspec.yaml', stagedSpec.readAsStringSync());
      plan(_current, receipt, create: true);
      plan(_legacy, null);
    } finally {
      temp.deleteSync(recursive: true);
    }
  } else if (dependency != null) {
    final overrides = yaml['dependency_overrides'];
    if (overrides != null &&
        (overrides is! YamlMap || overrides.containsKey('droplets_ui'))) {
      throw const FormatException(
        'This migration requires a hosted droplets_ui dependency without an override. '
        'Resolve dependency_overrides first. No files changed.',
      );
    }
    if (dependency is! String) {
      throw const FormatException(
        'This migration only supports a hosted droplets_ui dependency. '
        'Update the path or git dependency to 0.2 manually. No files changed.',
      );
    }
    final VersionConstraint constraint;
    try {
      constraint = VersionConstraint.parse(dependency);
    } on FormatException {
      throw FormatException(
        'Invalid dependencies.droplets_ui constraint: $dependency. '
        'No files changed.',
      );
    }
    if (!constraint.allows(Version.parse(_version))) {
      if (!constraint.allowsAny(
        VersionConstraint.parse('>=0.1.0-dev.1 <0.2.0-dev.1'),
      )) {
        throw const FormatException(
          'This migration only upgrades the 0.1 series.',
        );
      }
      editor.update(['dependencies', 'droplets_ui'], '^$_version');
      plan('pubspec.yaml', editor.toString());
    }
  }
  if (read('.dart_tool/package_config.json') == null) {
    throw const FormatException(
      'Run flutter pub get against the 0.1 app before migrating. No files changed.',
    );
  }
  final registry = jsonDecode(
    utf8.decode(zlib.decode(base64.decode(registryArchive))),
  ) as Map;
  final dartChanges = await migrateDart(
    root,
    Map<String, String>.from(registry['renames'] as Map),
  );
  for (final entry in dartChanges.entries) {
    if (updates.containsKey(entry.key)) {
      throw FormatException('Conflicting source edits: ${entry.key}');
    }
    plan(entry.key, entry.value);
  }
  if (updates.isEmpty) {
    say('Already migrated.');
    return 0;
  }
  for (final entry in updates.entries) {
    final action = entry.value == null
        ? 'remove'
        : before[entry.key] == null
        ? 'create'
        : 'edit';
    say('$action ${entry.key}');
  }
  if (read(_backup) != null) {
    throw const FormatException(
      'Keep the existing migration backup safe before retrying.',
    );
  }
  if (dry) {
    say('Preview: ${updates.length} changes. No project files written.');
    return 0;
  }
  const ignorePath = '.droplet/.gitignore';
  final ignore = read(ignorePath) ?? '';
  const rule = '/migration-v1.backup.json';
  if (!const LineSplitter().convert(ignore).contains(rule)) {
    plan(ignorePath, '${ignore.trimRight()}\n$rule\n'.trimLeft());
  }
  final backup = jsonEncode({
    'before': before,
    'after': {
      for (final e in updates.entries)
        e.key: e.value == null ? null : digestOf(e.value!),
    },
  });
  final changes = <FileChange>[
    FileChange(_backup, null, backup),
    for (final e in updates.entries) FileChange(e.key, before[e.key], e.value),
  ];
  applyChanges(root, changes);
  say(
    'Migration complete. Local backup: $_backup. Keep it private. Run flutter pub get and flutter analyze.',
  );
  return 0;
}
