/// Standalone editable Droplets UI source installer.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import 'src/registry.g.dart';

const _receipt = '.liquid/registry.lock.json';
const _usage =
    '''droplet add <component> [...] [--dry-run] [--no-pub] [--cwd DIR]
droplet list
droplet diff [component ...] [--cwd DIR]

Run droplet list to see the available component ids.
Copies editable Dart (and required shaders) into an existing Flutter app.
Existing customizations are never overwritten. No Node or runtime installer.''';

String _digest(String text) => sha256.convert(utf8.encode(text)).toString();

Map<String, dynamic> _loadRegistry() =>
    jsonDecode(utf8.decode(zlib.decode(base64.decode(registryArchive))))
        as Map<String, dynamic>;

class _Change {
  _Change(this.path, this.before, this.after);
  final String path;
  final String? before;
  final String after;
}

// Only install to known, project-local, non-symlink targets. The project root
// itself may be a user-supplied symlink: it is resolved once, before planning.
File _target(Directory root, String relative) {
  final segments = p.posix.split(relative);
  if (segments.isEmpty ||
      segments.any(
        (s) =>
            s.isEmpty ||
            s == '..' ||
            s == '.' ||
            s.contains(':') ||
            s.contains('\\'),
      ) ||
      p.posix.isAbsolute(relative)) {
    throw FormatException('Invalid registry target: $relative');
  }
  var target = root.path;
  for (var i = 0; i < segments.length; i++) {
    target = p.join(target, segments[i]);
    final type = FileSystemEntity.typeSync(target, followLinks: false);
    if (type == FileSystemEntityType.notFound) continue;
    if (type !=
        (i == segments.length - 1
            ? FileSystemEntityType.file
            : FileSystemEntityType.directory)) {
      throw FormatException(
        'Expected a regular project path, not a link or conflicting file: $relative',
      );
    }
  }
  return File(target);
}

String? _read(File file) => file.existsSync() ? file.readAsStringSync() : null;

void _write(Directory root, _Change change, String? value) {
  final file = _target(root, change.path);
  if (value == null) {
    file.deleteSync();
    return;
  }
  file.parent.createSync(recursive: true);
  final scratch = file.parent.createTempSync('.liquid-write-');
  try {
    final stage = File(p.join(scratch.path, 'pending'))
      ..writeAsStringSync(value, flush: true);
    stage.renameSync(file.path);
  } finally {
    scratch.deleteSync(recursive: true);
  }
}

void _apply(Directory root, List<_Change> plan) {
  final completed = <_Change>[];
  try {
    for (final change in plan) {
      if (_read(_target(root, change.path)) != change.before) {
        throw StateError(
          'Changed while installing: ${change.path}; retry after saving your work.',
        );
      }
      _write(root, change, change.after);
      completed.add(change);
    }
  } catch (_) {
    for (final change in completed.reversed) {
      // Do not undo another editor's change while unwinding our writes.
      if (_read(_target(root, change.path)) == change.after) {
        _write(root, change, change.before);
      }
    }
    rethrow;
  }
}

/// Runs a Liquid Glass source-installer command.
///
/// [args] are the command-line arguments, such as `['list']` or
/// `['add', 'button', '--dry-run']`. [say] receives output lines. Returns
/// zero on success; invalid commands, incompatible constraints and file
/// conflicts throw a [FormatException], [StateError] or filesystem exception.
/// Callers should handle errors without overwriting local customizations.
int dispatch(List<String> args, void Function(String) say) {
  if (args.isEmpty || args.any((x) => x == '--help' || x == '-h')) {
    say(_usage);
    return 0;
  }
  final options = [...args];
  final cmd = options.removeAt(0);
  final registry = _loadRegistry();
  final items = (registry['items'] as Map).cast<String, dynamic>();
  final payload = (registry['payload'] as Map).cast<String, String>();
  if (cmd == 'list') {
    for (final name in items.keys) {
      say(name);
    }
    return 0;
  }
  if (cmd != 'add' && cmd != 'diff') {
    throw FormatException('Unknown command: $cmd\n$_usage');
  }
  var dry = cmd == 'diff', noPub = false;
  var cwd = Directory.current.path;
  final requested = <String>{};
  for (var i = 0; i < options.length; i++) {
    final arg = options[i];
    switch (arg) {
      case '--dry-run':
        dry = true;
      case '--no-pub':
        noPub = true;
      case '--cwd':
        if (++i >= options.length) {
          throw const FormatException('--cwd needs a Flutter app directory.');
        }
        cwd = options[i];
      default:
        if (!items.containsKey(arg)) {
          throw FormatException(
            'Unknown item or option "$arg"; try droplet list.',
          );
        }
        requested.add(arg);
    }
  }
  final root = Directory(Directory(cwd).resolveSymbolicLinksSync());
  final spec = _read(_target(root, 'pubspec.yaml'));
  if (spec == null) {
    throw const FormatException(
      'Run this from the root of an existing Flutter app.',
    );
  }
  final yaml = loadYaml(spec);
  if (yaml is! YamlMap ||
      yaml['name'] is! String ||
      yaml['dependencies'] is! YamlMap ||
      yaml['dependencies']['flutter'] is! YamlMap ||
      yaml['dependencies']['flutter']['sdk'] != 'flutter') {
    throw const FormatException(
      'Expected a Flutter app pubspec with dependencies.flutter.sdk: flutter.',
    );
  }
  final env = yaml['environment'];
  for (final constraint in {'sdk': '^3.14.4', 'flutter': '>=3.50.4'}.entries) {
    final value = env is YamlMap ? env[constraint.key] : null;
    if (value is String &&
        !VersionConstraint.parse(value)
            .allowsAny(VersionConstraint.parse(constraint.value))) {
      throw FormatException(
        'The app excludes ${constraint.key} ${constraint.value}. No files changed.',
      );
    }
  }
  final oldLock = _read(_target(root, _receipt));
  final lock = oldLock == null ? <String, dynamic>{} : jsonDecode(oldLock);
  if (lock is! Map ||
      (oldLock != null &&
          (lock['schema'] != 1 ||
              lock['files'] is! Map ||
              lock['items'] is! List))) {
    throw const FormatException(
      'Unrecognized .liquid/registry.lock.json. No files changed.',
    );
  }
  final installed = Set<String>.from(lock['items'] ?? []);
  final base = Map<String, String>.from(lock['files'] ?? {});
  final origins = Map<String, String>.from(lock['origins'] ?? {});
  if (requested.isEmpty && cmd == 'diff') requested.addAll(installed);
  if (requested.isEmpty) {
    if (cmd == 'diff') {
      say('No source-installed components.');
      return 0;
    }
    throw const FormatException(
      'Choose one or more components: droplet add button date-reel',
    );
  }

  final paths = <String>{}, shaders = <String>{};
  final dependencies = <String, String>{};
  for (final name in requested) {
    final item = items[name];
    if (item == null) {
      throw FormatException('Installed item "$name" not in this registry.');
    }
    paths.addAll(List<String>.from(item['files']));
    shaders.addAll(List<String>.from(item['shaders']));
    dependencies.addAll(Map<String, String>.from(item['pub']));
  }
  final plan = <_Change>[];
  final conflicts = <String>[];
  var preserved = 0;
  for (final path in paths.toList()..sort()) {
    final target = _target(root, path);
    final current = _read(target);
    final next = payload[path]!;
    final hash = _digest(next);
    if (current != next) {
      final previous = base[path];
      final local = current == null ? null : _digest(current);
      if (previous == null && current != null) {
        conflicts.add('existing untracked file: $path');
      } else if (previous != null && local != previous) {
        if (hash == previous && current != null) {
          say('keep user edit: $path');
          preserved++;
        } else {
          conflicts.add('local edit/deletion needs manual review: $path');
        }
      } else {
        if (cmd == 'diff' || dry) {
          say('${current == null ? "create" : "update"} $path');
        }
        plan.add(_Change(path, current, next));
      }
    }
    base[path] = hash;
  }
  final editor = YamlEditor(spec);
  final deps = yaml['dependencies'] as YamlMap;
  for (final entry in dependencies.entries) {
    if (deps.containsKey(entry.key)) {
      final existing = deps[entry.key];
      if (existing is! String ||
          !VersionConstraint.parse(existing)
              .allowsAny(VersionConstraint.parse(entry.value))) {
        conflicts.add(
          'inspect dependencies.${entry.key}: existing value is not a compatible hosted constraint (requires ${entry.value})',
        );
      }
    } else {
      editor.update(['dependencies', entry.key], entry.value);
      say('pubspec: add ${entry.key}: ${entry.value}');
    }
  }
  if (shaders.isNotEmpty) {
    final flutter = yaml['flutter'];
    if (flutter != null && flutter is! YamlMap) {
      throw const FormatException('flutter must be a YAML mapping.');
    }
    final existing = flutter?['shaders'];
    if (existing != null && existing is! YamlList) {
      throw const FormatException('flutter.shaders must be a list.');
    }
    final missing =
        shaders
            .where(
              (s) => existing == null || !(existing as YamlList).contains(s),
            )
            .toList()
          ..sort();
    if (missing.isNotEmpty) {
      if (flutter == null) {
        editor.update(['flutter'], {'shaders': missing});
      } else if (existing == null) {
        editor.update(['flutter', 'shaders'], missing);
      } else {
        for (final s in missing) {
          editor.appendToList(['flutter', 'shaders'], s);
        }
      }
      say('pubspec: register ${missing.length} shader(s)');
    }
  }
  if (conflicts.isNotEmpty) {
    for (final conflict in conflicts) {
      say('conflict: $conflict');
    }
    say('No files changed.');
    return 2;
  }
  if (editor.toString() != spec) {
    plan.add(_Change('pubspec.yaml', spec, editor.toString()));
  }
  installed.addAll(requested);
  for (final id in requested) {
    origins[id] = registryRevision;
  }
  final sortedBase = {for (final k in base.keys.toList()..sort()) k: base[k]};
  final newLock =
      const JsonEncoder.withIndent('  ').convert({
        'schema': 1,
        'reference': registry['reference'],
        'origins': {
          for (final id in origins.keys.toList()..sort()) id: origins[id],
        },
        'items': installed.toList()..sort(),
        'files': sortedBase,
      }) +
      '\n';
  if (newLock != oldLock) plan.add(_Change(_receipt, oldLock, newLock));

  if (dry) {
    say(
      'Preview: ${plan.length} file change(s); $preserved local edit(s) preserved. No files written.',
    );
    return 0;
  }
  if (plan.isNotEmpty) _apply(root, plan);
  say(
    '${plan.isEmpty ? "Already installed" : "Installed"}: ${requested.join(", ")}. ${plan.length} file change(s), $preserved local edit(s) preserved.',
  );
  for (final name in requested) {
    final entry = (items[name]['entry'] as String).substring(4);
    say("import 'package:${yaml['name']}/$entry';");
  }
  if (dependencies.isNotEmpty && !noPub) {
    // Necessary even on retry if a previous pub get did not complete.
    final cfg = File(p.join(root.path, '.dart_tool', 'package_config.json'));
    final needsPub =
        !cfg.existsSync() ||
        plan.any((x) => x.path == 'pubspec.yaml') ||
        !dependencies.keys.every(
          (n) => ((jsonDecode(cfg.readAsStringSync())['packages'] as List).any(
            (v) => v['name'] == n,
          )),
        );
    if (needsPub) {
      final result = Process.runSync(
        Platform.isWindows ? 'flutter.bat' : 'flutter',
        ['pub', 'get'],
        workingDirectory: root.path,
      );
      if (result.exitCode != 0) {
        say(
          'Sources installed, dependency resolution failed. Run flutter pub get to retry.\n${result.stderr}',
        );
        return 3;
      }
      say('Flutter dependencies resolved.');
    }
  } else if (dependencies.isNotEmpty && noPub) {
    say('Dependency resolution skipped (--no-pub).');
  }
  return 0;
}
