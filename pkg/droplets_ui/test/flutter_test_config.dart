import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

// The root package's compiled shaders are unprefixed in flutter test. The
// renderer uses dependency-style asset keys, as it does in consumer apps.
// Prepare those keys before any suite runs, including isolated test files.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (!kIsWeb) _exposePackageShaders();
  await testMain();
}

void _exposePackageShaders() {
  final source = Directory('build/unit_test_assets/shaders');
  final package = Directory('build/unit_test_assets/packages/droplets_ui');
  final target = Directory('${package.path}/shaders');
  if (!source.existsSync() || target.existsSync()) return;
  package.createSync(recursive: true);
  try {
    Link(target.path).createSync('../../shaders');
  } on FileSystemException {
    // Another suite may have published the link between the check and create.
    if (target.existsSync()) return;
    // Windows can require additional privileges for links. Publish a complete
    // directory atomically so another test cannot read a half-written shader.
    final staging = package.createTempSync('shaders-');
    try {
      for (final file in source.listSync().whereType<File>()) {
        file.copySync('${staging.path}/${file.uri.pathSegments.last}');
      }
      staging.renameSync(target.path);
    } on FileSystemException {
      if (!target.existsSync()) rethrow;
    } finally {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
    }
  }
}
