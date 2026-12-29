import 'dart:io';
import 'dart:isolate';

Future<void> main() async {
  final uri = await Isolate.resolvePackageUri(
    Uri.parse(
      'package:shiki_flutter/src/async/web/prebuilt/shiki_tokenize_worker.js',
    ),
  );
  if (uri == null) {
    throw StateError('Resolve the pinned shiki_flutter package first.');
  }
  final expected = await File.fromUri(uri).readAsBytes();
  final installed = File('web/shiki_tokenize_worker.js');
  if (!installed.existsSync()) {
    throw StateError(
      'Run dart run shiki_flutter:install --default before building.',
    );
  }
  final actual = await installed.readAsBytes();
  if (actual.length != expected.length ||
      Iterable<int>.generate(actual.length)
          .any((i) => actual[i] != expected[i])) {
    throw StateError(
      'Refresh the syntax worker with dart run shiki_flutter:install --default.',
    );
  }
  stdout.writeln(
    'Syntax worker matches the pinned dependency (${actual.length} bytes).',
  );
}
