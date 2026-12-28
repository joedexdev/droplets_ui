import 'dart:convert';
import 'dart:io';

import '../../../pkg/droplets_ui_gpu/tool/prepare.dart'
    show adaptSurfaceShader, generateSurfaceBinding;

/// Adapt the actual generated production shader and extract the exact public
/// material-to-uniform expressions from its Dart binding. This experiment
/// deliberately fails on unexpected ABI changes; never substitutes old optics.
Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart tool/prepare.dart <absolute impellerc path | --source-only>',
    );
    exitCode = 2;
    return;
  }
  final candidate = File.fromUri(Platform.script).parent.parent;
  final root = candidate.parent.parent;
  final output = adaptSurfaceShader(
    Directory('${root.path}/pkg/droplets_ui/shaders'),
    'surface',
  );
  final binder = File(
    '${root.path}/pkg/droplets_ui/lib/src/foundation/droplet_surface.dart',
  ).readAsStringSync().replaceAll('\r\n', '\n');

  final generated = generateSurfaceBinding(binder);
  final frag = File('${candidate.path}/shaders/production.frag');
  frag.parent.createSync(recursive: true);
  frag.writeAsStringSync(output);
  File('${candidate.path}/lib/generated_surface_binding.dart')
      .writeAsStringSync(generated);
  if (args.single == '--source-only') {
    stdout.writeln(
      'Production GPU sources generated (42 logical floats, 44 packed floats); bundle not compiled.',
    );
    return;
  }
  final compiler = File(args.single).absolute.path;
  final spec = {
    'SurfaceVertex': {'type': 'vertex', 'file': 'shaders/surface.vert'},
    'SurfaceFragment': {'type': 'fragment', 'file': 'shaders/production.frag'},
  };
  final result = await Process.run(compiler, [
    '--shader-bundle=${jsonEncode(spec)}',
    '--sl=shaders/production.shaderbundle',
  ], workingDirectory: candidate.path);
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exitCode = result.exitCode;
}
