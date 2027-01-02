// The v2 install receipt and detection of the legacy v1 receipt.
//
// Fresh installs write `.droplet/registry.lock.json` (schema 2). A project that
// still has the legacy `.liquid/registry.lock.json` (schema 1) is left alone by
// every mutating command until the operator runs the migration command.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'support.dart';

/// Legacy v1 receipt location (pre-0.2, `liquid` paths).
const legacyReceiptPath = '.liquid/registry.lock.json';

/// Current v2 receipt location.
const receiptPath = '.droplet/registry.lock.json';

/// Optional installer preferences for `droplet init`.
const configPath = '.droplet/config.json';

/// Which generation of receipt, if any, a project carries.
enum ReceiptKind { none, legacy, current }

/// A parsed v2 receipt: which items are installed, and the base hash of every
/// file the installer owns (shared files keep a single identity).
class Receipt {
  Receipt({
    required this.schema,
    required this.reference,
    required this.origins,
    required this.items,
    required this.files,
    required this.examples,
  });

  final int schema;
  final String reference;
  final Map<String, String> origins;
  final List<String> items;

  /// Owned path -> base SHA-256 of the content the installer last wrote.
  final Map<String, String> files;

  /// Installed example path -> base hash (examples are written only with
  /// `--example` and are tracked separately so removal can drop them).
  final Map<String, String> examples;

  bool get isEmpty => items.isEmpty && files.isEmpty && examples.isEmpty;

  bool isInstalled(String id) => items.contains(id);

  factory Receipt.empty() => Receipt(
    schema: 2,
    reference: '',
    origins: const {},
    items: const [],
    files: const {},
    examples: const {},
  );

  String encode() =>
      const JsonEncoder.withIndent('  ').convert({
        'schema': 2,
        'reference': reference,
        'origins': <String, String>{
          for (final k in origins.keys.toList()..sort()) k: origins[k]!,
        },
        'items': items.toList()..sort(),
        'files': <String, String>{
          for (final k in files.keys.toList()..sort()) k: files[k]!,
        },
        'examples': <String, String>{
          for (final k in examples.keys.toList()..sort()) k: examples[k]!,
        },
      }) +
      '\n';
}

ReceiptKind detectReceiptKind(Directory root) {
  if (File(p.join(root.path, receiptPath)).existsSync()) {
    return ReceiptKind.current;
  }
  if (File(p.join(root.path, legacyReceiptPath)).existsSync()) {
    return ReceiptKind.legacy;
  }
  return ReceiptKind.none;
}

/// Read and validate the v2 receipt, returning an empty one when absent.
Receipt readReceipt(Directory root) {
  final file = targetFile(root, receiptPath);
  if (!file.existsSync()) return Receipt.empty();

  final dynamic decoded;
  try {
    decoded = jsonDecode(file.readAsStringSync());
  } on FormatException {
    throw FormatException('Malformed $receiptPath. No files changed.');
  }
  if (decoded is! Map) {
    throw FormatException('Malformed $receiptPath. No files changed.');
  }
  if (decoded['schema'] != 2) {
    throw const FormatException(
      'Unrecognized .droplet/registry.lock.json schema. No files changed.',
    );
  }
  if (decoded['files'] is! Map || decoded['items'] is! List) {
    throw const FormatException(
      'Unrecognized .droplet/registry.lock.json shape. No files changed.',
    );
  }
  final rawItems = decoded['items'] as List;
  if (rawItems.any((item) => item is! String)) {
    throw const FormatException(
      'Unrecognized .droplet/registry.lock.json shape. No files changed.',
    );
  }
  final origins = decoded['origins'] is Map
      ? decoded['origins'] as Map
      : const {};
  final examples = decoded['examples'] is Map
      ? decoded['examples'] as Map
      : const {};
  return Receipt(
    schema: 2,
    reference: decoded['reference'] is String
        ? decoded['reference'] as String
        : '',
    origins: origins.map((k, v) => MapEntry(k.toString(), v.toString())),
    items: rawItems.cast<String>().toList(),
    files: (decoded['files'] as Map).map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
    examples: examples.map((k, v) => MapEntry(k.toString(), v.toString())),
  );
}
