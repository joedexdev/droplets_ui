import 'dart:io';

/// Dependency-free negative checks against isolated copies, never the
/// retained production bundle. No Flutter process or compiler is launched.
Future<void> main() async {
  final candidate = File.fromUri(Platform.script).parent.parent;
  final root = candidate.parent.parent;
  final temp = Directory.systemTemp.createTempSync('liquid-gpu-custody-');
  try {
    const paths = [
      'pkg/liquidglass_ui/shaders/surface.frag',
      'pkg/liquidglass_ui/lib/src/foundation/liquid_surface.dart',
      'pkg/liquidglass_ui_gpu/tool/prepare.dart',
      'pkg/liquidglass_ui_gpu/shaders/production.frag',
      'pkg/liquidglass_ui_gpu/shaders/surface.vert',
      'pkg/liquidglass_ui_gpu/shaders/production.shaderbundle',
      'pkg/liquidglass_ui_gpu/shaders/production.bundle.json',
      'pkg/liquidglass_ui_gpu/lib/src/generated_surface_binding.dart',
    ];
    for (final path in paths) {
      final target = File('${temp.path}/$path');
      target.parent.createSync(recursive: true);
      File('${root.path}/$path').copySync(target.path);
    }
    final copy = Directory('${temp.path}/pkg/liquidglass_ui_gpu');
    Future<void> check(String arg, {required bool pass}) async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'tool/prepare.dart',
        arg,
      ], workingDirectory: copy.path);
      if ((result.exitCode == 0) != pass) {
        throw StateError(
          'Unexpected $arg exit ${result.exitCode}\n'
          '${result.stdout}\n${result.stderr}',
        );
      }
    }

    await check('--check', pass: true);
    final bundle = File('${copy.path}/shaders/production.shaderbundle');
    final original = bundle.readAsBytesSync();
    bundle.writeAsBytesSync([...original, 0]);
    await check('--check', pass: false);
    bundle.writeAsBytesSync(original);
    await check('--check', pass: true);
    final vertex = File('${copy.path}/shaders/surface.vert');
    final vertexSource = vertex.readAsStringSync();
    vertex.writeAsStringSync('$vertexSource\n// Changed vertex\n');
    await check('--check', pass: false);
    vertex.writeAsStringSync(vertexSource);
    final shader = File('${temp.path}/pkg/liquidglass_ui/shaders/surface.frag');
    shader.writeAsStringSync(
      '${shader.readAsStringSync()}\n// Changed production source\n',
    );
    await check('--source-only', pass: true);
    await check('--check', pass: false);
    stdout.writeln(
      'GPU custody regression passed: altered bundle, vertex and source-only regeneration rejected.',
    );
  } finally {
    temp.deleteSync(recursive: true);
  }
}
