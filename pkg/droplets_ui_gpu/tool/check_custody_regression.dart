import 'dart:io';

/// Dependency-free negative checks against isolated copies, never the
/// retained production bundle. No Flutter process or compiler is launched.
Future<void> main() async {
  final candidate = File.fromUri(Platform.script).parent.parent;
  final root = candidate.parent.parent;
  final temp = Directory.systemTemp.createTempSync('liquid-gpu-custody-');
  try {
    final paths = [
      for (final shader in Directory(
        '${root.path}/pkg/droplets_ui/shaders',
      ).listSync().whereType<File>())
        'pkg/droplets_ui/shaders/${shader.uri.pathSegments.last}',
      'pkg/droplets_ui/lib/src/foundation/droplet_surface.dart',
      'pkg/droplets_ui_gpu/tool/prepare.dart',
      'pkg/droplets_ui_gpu/shaders/production.frag',
      'pkg/droplets_ui_gpu/shaders/blur_prefilter.frag',
      'pkg/droplets_ui_gpu/shaders/surface.vert',
      'pkg/droplets_ui_gpu/shaders/production.shaderbundle',
      'pkg/droplets_ui_gpu/shaders/production.bundle.json',
      'pkg/droplets_ui_gpu/lib/src/generated_surface_binding.dart',
    ];
    for (final path in paths) {
      final target = File('${temp.path}/$path');
      target.parent.createSync(recursive: true);
      File('${root.path}/$path').copySync(target.path);
    }
    final copy = Directory('${temp.path}/pkg/droplets_ui_gpu');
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
    final materialBinder = File(
      '${temp.path}/pkg/droplets_ui/lib/src/foundation/droplet_surface.dart',
    );
    final binderText = materialBinder.readAsStringSync();
    materialBinder.writeAsStringSync(
      binderText.replaceFirst(
        '..setFloat(45, press.glow.center.dx)',
        '..setFloat(44, press.glow.center.dx)',
      ),
    );
    await check('--source-only', pass: false);
    materialBinder.writeAsStringSync(binderText);
    materialBinder.writeAsStringSync(
      binderText.replaceFirst(
        '..setFloat(slot++, face.gain)',
        '..setFloat(50, face.gain)',
      ),
    );
    await check('--source-only', pass: false);
    materialBinder.writeAsStringSync(
      binderText.replaceFirst(
        '..setFloat(slot++, face.gain)',
        '..setFloat(slot++, face.lift)',
      ),
    );
    await check('--check', pass: false);
    materialBinder.writeAsStringSync(
      binderText.replaceFirst(
        '    material.blurSigma > .01 &&',
        '    material.blurSigma > .02 &&',
      ),
    );
    await check('--check', pass: false);
    materialBinder.writeAsStringSync(binderText);
    final pressShader = File(
      '${temp.path}/pkg/droplets_ui/shaders/surface_edge_frost_press.frag',
    );
    final pressText = pressShader.readAsStringSync();
    pressShader.writeAsStringSync('$pressText\n// Variant changed\n');
    await check('--check', pass: false);
    pressShader.writeAsStringSync(pressText);
    final faceShader = File(
      '${temp.path}/pkg/droplets_ui/shaders/surface_edge_frost.frag',
    );
    final faceText = faceShader.readAsStringSync();
    faceShader.writeAsStringSync(
      faceText.replaceFirst('uniform vec4 uFaceTone;', 'uniform vec4 uFaceOld;'),
    );
    await check('--source-only', pass: false);
    faceShader.writeAsStringSync(faceText);
    final vertex = File('${copy.path}/shaders/surface.vert');
    final vertexSource = vertex.readAsStringSync();
    vertex.writeAsStringSync('$vertexSource\n// Changed vertex\n');
    await check('--check', pass: false);
    vertex.writeAsStringSync(vertexSource);
    final blurPrefilter = File('${copy.path}/shaders/blur_prefilter.frag');
    final blurPrefilterSource = blurPrefilter.readAsStringSync();
    blurPrefilter.writeAsStringSync(
      '$blurPrefilterSource\n// Changed blur prefilter\n',
    );
    await check('--check', pass: false);
    blurPrefilter.writeAsStringSync(blurPrefilterSource);
    await check('--check', pass: true);
    final shader = File('${temp.path}/pkg/droplets_ui/shaders/surface.frag');
    shader.writeAsStringSync(
      '${shader.readAsStringSync()}\n// Changed production source\n',
    );
    await check('--source-only', pass: true);
    await check('--check', pass: false);
    stdout.writeln(
      'GPU custody regression passed: altered bundle, vertex, blur prefilter and source-only regeneration rejected.',
    );
  } finally {
    temp.deleteSync(recursive: true);
  }
}
