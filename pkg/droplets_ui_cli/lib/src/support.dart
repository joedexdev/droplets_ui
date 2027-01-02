// Low-level, side-effect helpers shared by the installer commands.
//
// These routines own every filesystem write the CLI performs. They centralize
// the two safety properties the whole installer relies on:
//
//  * only well-formed, project-local, non-symlink destinations are accepted;
//  * writes are staged in a sibling temp file and atomically renamed, and a
//    multi-file apply rolls back on any failure.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

/// SHA-256 of [text], as an ASCII hex string. Used for receipt hashes.
String digestOf(String text) => sha256.convert(utf8.encode(text)).toString();

/// Whether [actual] and [required] version constraints overlap.
///
/// Returns false instead of throwing when either constraint is malformed.
bool compatibleConstraint(String actual, String required) {
  try {
    return VersionConstraint.parse(actual)
        .allowsAny(VersionConstraint.parse(required));
  } on FormatException {
    return false;
  }
}

/// One planned file mutation. A [before] of null means "create"; an [after] of
/// null means "delete".
class FileChange {
  FileChange(this.path, this.before, this.after);
  final String path;
  final String? before;
  final String? after;
}

/// Resolve a registry payload destination inside [root] to a [File], refusing
/// anything that is not a clean, project-local, non-symlink path.
///
/// The project root itself may be a user-supplied symlink: it is resolved once
/// before planning, so `root.path` is already canonical here.
File targetFile(Directory root, String relative) {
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

/// Read [file] text, or null when it does not exist.
String? readFile(File file) =>
    file.existsSync() ? file.readAsStringSync() : null;

/// Atomically write [content] to [file] via a sibling staging file.
void writeFileAtomic(File file, String content) {
  file.parent.createSync(recursive: true);
  final scratch = file.parent.createTempSync('.droplet-write-');
  try {
    final stage = File(p.join(scratch.path, 'pending'))
      ..writeAsStringSync(content, flush: true);
    stage.renameSync(file.path);
  } finally {
    scratch.deleteSync(recursive: true);
  }
}

/// Set [value] at [change]'s path, deleting the file when [value] is null.
void applyChange(Directory root, FileChange change, String? value) {
  final file = targetFile(root, change.path);
  if (value == null) {
    file.deleteSync();
    return;
  }
  writeFileAtomic(file, value);
}

/// Apply a planned set of changes transactionally. Any failure rolls back the
/// already-applied writes, but never clobbers a file another editor changed.
void applyChanges(Directory root, List<FileChange> plan) {
  final completed = <FileChange>[];
  try {
    for (final change in plan) {
      if (readFile(targetFile(root, change.path)) != change.before) {
        throw StateError(
          'Changed while installing: ${change.path}; retry after saving your work.',
        );
      }
      applyChange(root, change, change.after);
      completed.add(change);
    }
  } catch (_) {
    for (final change in completed.reversed) {
      // Do not undo another editor's change while unwinding our writes.
      if (readFile(targetFile(root, change.path)) == change.after) {
        applyChange(root, change, change.before);
      }
    }
    rethrow;
  }
}

/// Build a `package:<app>/...` import from an `lib/...` entry path.
String importOf(String entry) =>
    entry.startsWith('lib/') ? entry.substring(4) : entry;

/// Where a slug's standalone example lives in a source install.
String examplePath(String id) =>
    'lib/ui/droplet/examples/${id.replaceAll('-', '_')}.dart';
