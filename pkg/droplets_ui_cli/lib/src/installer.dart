// The mutation engine behind `add`, `update`, `remove` and `diff`.
//
// All four commands share one planning pass that never overwrites a local
// customization, tracks shared files under a single identity, and previews
// without writing. `add` installs (and idempotently refreshes) items; `update`
// refreshes only already-installed items; `remove` deletes unmodified files no
// remaining item still needs; `diff` previews an `add`/`update`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import 'receipt.dart';
import 'registry.dart';
import 'support.dart';

/// Flags shared by the mutating commands.
class MutateOptions {
  const MutateOptions({
    this.dryRun = false,
    this.noPub = false,
    this.withExamples = false,
  });

  /// Preview without writing anything.
  final bool dryRun;

  /// Skip `flutter pub get` even when dependencies were declared.
  final bool noPub;

  /// Also install standalone runnable examples, when items carry one.
  final bool withExamples;
}

/// Resolved state of the target Flutter app.
class AppInfo {
  AppInfo(this.root, this.spec, this.name, this.yaml);
  final Directory root;
  final String spec;
  final String name;
  final Map<dynamic, dynamic> yaml;
}

/// Validate [cwd] as a Flutter app and return its resolved state.
///
/// Throws a [FormatException] when there is no pubspec, no `name`, or
/// `dependencies.flutter` is not `sdk: flutter`.
AppInfo resolveApp(Directory cwd) {
  final root = Directory(cwd.resolveSymbolicLinksSync());
  final spec = readFile(targetFile(root, 'pubspec.yaml'));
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
  return AppInfo(root, spec, yaml['name'] as String, yaml);
}

/// Run an `add`, `update`, `remove` or `diff` command and return its exit code.
///
/// Throws a [FormatException] or [StateError] on usage errors, orphaned legacy
/// state and filesystem failures (mapped to exit 1 by the executable). Returns
/// 0 on success, 2 when conflicts leave every file untouched, and 3 when source
/// installation succeeded but `flutter pub get` failed.
int installCommand({
  required Directory cwd,
  required Registry registry,
  required String command,
  required List<String> ids,
  MutateOptions options = const MutateOptions(),
  required void Function(String) say,
}) {
  if (!const {'add', 'update', 'remove', 'diff'}.contains(command)) {
    throw ArgumentError.value(command, 'command');
  }
  final app = resolveApp(cwd);
  final root = app.root;
  final yaml = app.yaml;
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

  final kind = detectReceiptKind(root);
  if (kind == ReceiptKind.legacy) {
    throw const FormatException(
      'Found a legacy .liquid/registry.lock.json receipt. Run `droplet migrate` '
      'first; mixing generations without an explicit migration is not allowed. '
      'No files changed.',
    );
  }
  final receipt = readReceipt(root);

  // `diff` is inherently a preview; give it the same read-only options so the
  // planning and finalize paths short-circuit together.
  final effectiveOptions = command == 'diff'
      ? MutateOptions(
          dryRun: true,
          noPub: options.noPub,
          withExamples: options.withExamples,
        )
      : options;

  final run = _Run(app, registry, receipt, effectiveOptions, say);
  return switch (command) {
    'add' => run.add(ids),
    'update' => run.update(ids),
    'remove' => run.remove(ids),
    _ => run.diff(ids),
  };
}

class _Run {
  _Run(this.app, this.registry, this.receipt, this.options, this.say);

  final AppInfo app;
  final Registry registry;
  final Receipt receipt;
  final MutateOptions options;
  final void Function(String) say;

  final List<FileChange> changes = [];
  final List<String> conflicts = [];
  final Map<String, String> neededDeps = {};
  int preserved = 0;

  Map<String, String> files = {};
  Map<String, String> examples = {};
  List<String> items = [];
  Map<String, String> origins = {};

  int add(List<String> ids) {
    if (ids.isEmpty) {
      throw const FormatException(
        'Choose one or more items: droplet add button date-reel',
      );
    }
    _planSources(ids);
    return _finish(
      ids,
      verb: 'Installed',
      already: 'Already installed',
      withImports: true,
    );
  }

  int update(List<String> ids) {
    if (ids.isEmpty && receipt.isEmpty) {
      say('No source-installed items.');
      return 0;
    }
    final requested = ids.isEmpty ? List<String>.from(receipt.items) : ids;
    for (final id in requested) {
      if (!receipt.isInstalled(id)) {
        throw FormatException('Not installed: $id; use `droplet add $id`.');
      }
    }
    _planSources(requested);
    return _finish(
      requested,
      verb: 'Updated',
      already: 'Up to date',
      withImports: true,
    );
  }

  int diff(List<String> ids) {
    if (ids.isEmpty && receipt.isEmpty) {
      say('No source-installed items.');
      return 0;
    }
    final requested = ids.isEmpty ? List<String>.from(receipt.items) : ids;
    for (final id in requested) {
      registry.item(id); // diff may preview not-yet-installed items
    }
    _planSources(requested);
    return _finish(
      requested,
      verb: 'Preview',
      already: 'Up to date',
      withImports: false,
    );
  }

  int remove(List<String> ids) {
    if (ids.isEmpty) {
      throw const FormatException(
        'Choose one or more installed items: droplet remove button date-reel',
      );
    }
    final removing = ids.toSet();
    for (final id in removing) {
      if (!receipt.isInstalled(id)) {
        throw FormatException('Not installed: $id.');
      }
    }
    final remaining =
        receipt.items.where((id) => !removing.contains(id)).toList()..sort();

    final keepFiles = <String>{};
    final keepShaders = <String>{};
    for (final id in remaining) {
      final item = registry.items[id];
      if (item == null) {
        throw FormatException(
          'Installed item "$id" is missing from this registry; refusing to '
          'delete possibly shared files. No files changed.',
        );
      }
      keepFiles.addAll(item.files);
      keepShaders.addAll(item.shaders);
    }

    origins = <String, String>{
      for (final entry in receipt.origins.entries)
        if (remaining.contains(entry.key)) entry.key: entry.value,
    };
    items = remaining;

    // Files no longer owned by any remaining item.
    final newFiles = <String, String>{};
    final deletePaths = <String>{};
    for (final path in receipt.files.keys.toList()..sort()) {
      if (keepFiles.contains(path)) {
        newFiles[path] = receipt.files[path]!;
        continue;
      }
      final current = readFile(targetFile(app.root, path));
      if (current == null) continue; // already gone on disk
      if (digestOf(current) == receipt.files[path]) {
        deletePaths.add(path);
      } else {
        say('leaving user edit: $path');
        preserved++;
      }
    }
    files = newFiles;

    // Examples of the removed ids (unique per slug) are dropped outright.
    final removedExamplePaths = {for (final id in removing) examplePath(id)};
    final newExamples = <String, String>{};
    for (final entry in receipt.examples.entries) {
      if (!removedExamplePaths.contains(entry.key)) {
        newExamples[entry.key] = entry.value;
        continue;
      }
      final current = readFile(targetFile(app.root, entry.key));
      if (current == null) continue;
      if (digestOf(current) == entry.value) {
        deletePaths.add(entry.key);
      } else {
        say('leaving user edit: ${entry.key}');
        preserved++;
      }
    }
    examples = newExamples;

    // Unregister a shader only when its on-disk file is actually removed and
    // no remaining item still needs that program.
    final deleting = deletePaths.toSet();
    final unregister = _registeredShaders(app.yaml)
        .where((s) => deleting.contains(s) && !keepShaders.contains(s))
        .toSet();

    final editor = YamlEditor(app.spec);
    if (unregister.isNotEmpty) {
      _removeShaders(editor, app.yaml, unregister);
    }
    final pubspec = editor.toString();
    if (pubspec != app.spec) {
      changes.add(FileChange('pubspec.yaml', app.spec, pubspec));
    }

    for (final path in deletePaths.toList()..sort()) {
      changes.add(FileChange(path, readFile(targetFile(app.root, path)), null));
    }
    _queueReceiptChange();

    if (options.dryRun) {
      say(_previewLine());
      return 0;
    }
    if (changes.isNotEmpty) applyChanges(app.root, changes);
    say(
      'Removed: ${ids.join(", ")}. ${changes.length} file change(s), $preserved local edit(s) preserved.',
    );
    return 0;
  }

  // ---- planning -------------------------------------------------------------

  void _planSources(List<String> requested) {
    files = Map<String, String>.from(receipt.files);
    examples = Map<String, String>.from(receipt.examples);
    items = List<String>.from(receipt.items);
    origins = Map<String, String>.from(receipt.origins);

    final paths = <String>{};
    final pub = <String, String>{};
    final shaders = <String>{};
    for (final id in requested) {
      final item = registry.item(id);
      paths.addAll(item.files);
      pub.addAll(item.pub);
      shaders.addAll(item.shaders);
    }
    neededDeps.addAll(pub);

    for (final path in paths.toList()..sort()) {
      final next = registry.payload[path];
      if (next == null) {
        conflicts.add('registry archive is missing file: $path');
        continue;
      }
      _planFile(path, readFile(targetFile(app.root, path)), next, files);
    }

    // Standalone examples install lazily; existing ones refresh in place.
    for (final id in requested) {
      final source = registry.item(id).example;
      if (source == null) continue;
      final path = examplePath(id);
      if (!options.withExamples && !examples.containsKey(path)) continue;
      _planFile(
        path,
        readFile(targetFile(app.root, path)),
        source.replaceAll('__APP__', app.name),
        examples,
      );
    }

    // Remember the post-command installed set for ownership cleanup below.
    for (final id in requested) {
      if (!items.contains(id)) items.add(id);
      origins[id] = registry.revision;
    }
    items.sort();

    // Remove files and examples that no installed item owns any longer after a
    // refresh. If another installed item is unknown to this registry, be
    // conservative and skip cleanup: safe ownership beats deleting live code.
    final keepFiles = <String>{};
    final keepShaders = <String>{};
    final staleDelete = <String>{};
    var canCleanup = true;
    for (final id in items) {
      final item = registry.items[id];
      if (item == null) {
        if (requested.contains(id)) {
          // Already reported by registry.item above for requested ids.
          continue;
        }
        canCleanup = false;
        continue;
      }
      keepFiles.addAll(item.files);
      keepShaders.addAll(item.shaders);
    }

    if (canCleanup) {
      for (final path in files.keys.toList()..sort()) {
        if (keepFiles.contains(path)) continue;
        final current = readFile(targetFile(app.root, path));
        if (current == null) {
          files.remove(path);
          continue;
        }
        if (digestOf(current) == files[path]) {
          if (options.dryRun) say('delete $path');
          staleDelete.add(path);
          changes.add(FileChange(path, current, null));
        } else {
          say('leaving user edit: $path');
          preserved++;
        }
        files.remove(path);
      }

      final validExamples = <String>{
        for (final id in items)
          if (registry.items[id]?.example != null) examplePath(id),
      };
      for (final path in examples.keys.toList()..sort()) {
        if (validExamples.contains(path)) continue;
        final current = readFile(targetFile(app.root, path));
        if (current == null) {
          examples.remove(path);
          continue;
        }
        if (digestOf(current) == examples[path]) {
          if (options.dryRun) say('delete $path');
          staleDelete.add(path);
          changes.add(FileChange(path, current, null));
        } else {
          say('leaving user edit: $path');
          preserved++;
        }
        examples.remove(path);
      }
    }

    final editor = YamlEditor(app.spec);
    final unregister = _registeredShaders(app.yaml)
        .where((s) => staleDelete.contains(s) && !keepShaders.contains(s))
        .toSet();
    // Remove stale registrations before appending new ones; YamlEditor edits
    // the live document while app.yaml remains the on-disk baseline.
    if (unregister.isNotEmpty) {
      _removeShaders(editor, app.yaml, unregister);
    }
    _addDeps(editor, app.yaml, pub);
    _addShaders(editor, app.yaml, shaders);
    final pubspec = editor.toString();
    if (pubspec != app.spec) {
      changes.add(FileChange('pubspec.yaml', app.spec, pubspec));
    }
  }

  Iterable<String> _registeredShaders(Map<dynamic, dynamic> yaml) sync* {
    final flutter = yaml['flutter'];
    if (flutter is! YamlMap) return;
    final shaders = flutter['shaders'];
    if (shaders is! YamlList) return;
    for (final shader in shaders) {
      if (shader is String) yield shader;
    }
  }

  /// Plan one payload write against [base], applying the never-overwrite rule
  /// and recording a change, a preserved edit or a conflict.
  void _planFile(
    String path,
    String? current,
    String next,
    Map<String, String> base,
  ) {
    final hash = digestOf(next);
    if (current == next) {
      base[path] = hash;
      return;
    }
    final previous = base[path];
    final local = current == null ? null : digestOf(current);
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
      if (options.dryRun) {
        say('${current == null ? "create" : "update"} $path');
      }
      changes.add(FileChange(path, current, next));
    }
    base[path] = hash;
  }

  void _addDeps(
    YamlEditor editor,
    Map<dynamic, dynamic> yaml,
    Map<String, String> pub,
  ) {
    if (pub.isEmpty) return;
    final deps = yaml['dependencies'] as YamlMap;
    for (final entry in pub.entries) {
      if (deps.containsKey(entry.key)) {
        final existing = deps[entry.key];
        if (existing is! String ||
            !VersionConstraint.parse(existing)
                .allowsAny(VersionConstraint.parse(entry.value))) {
          conflicts.add(
            'inspect dependencies.${entry.key}: existing value is not a '
            'compatible hosted constraint (requires ${entry.value})',
          );
        }
      } else {
        editor.update(['dependencies', entry.key], entry.value);
        say('pubspec: add ${entry.key}: ${entry.value}');
      }
    }
  }

  void _addShaders(
    YamlEditor editor,
    Map<dynamic, dynamic> yaml,
    Set<String> shaders,
  ) {
    if (shaders.isEmpty) return;
    final flutter = yaml['flutter'];
    if (flutter != null && flutter is! YamlMap) {
      throw const FormatException('flutter must be a YAML mapping.');
    }
    final existing = flutter == null ? null : flutter['shaders'];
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
    if (missing.isEmpty) return;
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

  void _removeShaders(
    YamlEditor editor,
    Map<dynamic, dynamic> yaml,
    Set<String> toRemove,
  ) {
    final flutter = yaml['flutter'];
    if (flutter is! YamlMap) return;
    final shaders = flutter['shaders'];
    if (shaders is! YamlList) return;
    final remaining = shaders.where((s) => !toRemove.contains(s)).toList();
    if (remaining.length == shaders.length) return;
    editor.update(['flutter', 'shaders'], remaining);
    say('pubspec: unregister ${shaders.length - remaining.length} shader(s)');
  }

  // ---- finalize -------------------------------------------------------------

  int _finish(
    List<String> requested, {
    required String verb,
    required String already,
    required bool withImports,
  }) {
    if (conflicts.isNotEmpty) {
      for (final conflict in conflicts) {
        say('conflict: $conflict');
      }
      say('No files changed.');
      return 2;
    }

    _queueReceiptChange();

    if (options.dryRun) {
      say(_previewLine());
      return 0;
    }

    if (changes.isNotEmpty) applyChanges(app.root, changes);
    say(
      '${changes.isEmpty ? already : verb}: ${requested.join(", ")}. ${changes.length} file change(s), $preserved local edit(s) preserved.',
    );

    if (withImports) {
      for (final id in requested) {
        final item = registry.item(id);
        say("import 'package:${app.name}/${importOf(item.entry)}';");
        if (options.withExamples && item.hasExample) {
          final path = examplePath(id);
          say('example: $path');
          say('run: flutter run -t $path');
        }
      }
    }

    return _maybePubGet();
  }

  void _queueReceiptChange() {
    final newLock = Receipt(
      schema: 2,
      reference: registry.reference,
      origins: origins,
      items: items,
      files: files,
      examples: examples,
    ).encode();
    final oldLock = readFile(targetFile(app.root, receiptPath));
    if (newLock != oldLock) {
      changes.add(FileChange(receiptPath, oldLock, newLock));
    }
  }

  String _previewLine() =>
      'Preview: ${changes.length} file change(s); $preserved local edit(s) preserved. No files written.';

  int _maybePubGet() {
    if (neededDeps.isEmpty) return 0;
    if (options.noPub) {
      say('Dependency resolution skipped (--no-pub).');
      return 0;
    }
    final cfg = File(
      p.join(app.root.path, '.dart_tool', 'package_config.json'),
    );
    final needsPub =
        !cfg.existsSync() ||
        changes.any((x) => x.path == 'pubspec.yaml') ||
        !neededDeps.keys.every(
          (n) => ((jsonDecode(cfg.readAsStringSync())['packages'] as List).any(
            (v) => v['name'] == n,
          )),
        );
    if (!needsPub) return 0;
    final result = Process.runSync(
      Platform.isWindows ? 'flutter.bat' : 'flutter',
      ['pub', 'get'],
      workingDirectory: app.root.path,
    );
    if (result.exitCode != 0) {
      say(
        'Sources installed, dependency resolution failed. Run flutter pub get to retry.\n${result.stderr}',
      );
      return 3;
    }
    say('Flutter dependencies resolved.');
    return 0;
  }
}
