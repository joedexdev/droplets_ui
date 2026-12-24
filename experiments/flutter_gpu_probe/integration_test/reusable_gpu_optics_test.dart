import 'dart:ui' as ui;

import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_gpu_probe/optics_comparison.dart';
import 'package:liquid_gpu_probe/reusable_gpu_optics.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('retained input, immutable setup and independent output images', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final library = (await gpu.ShaderLibrary.fromAsset(
        'shaders/optics.shaderbundle',
      ))!;
      final adapter = ReusableGpuOptics(library);
      final firstSource = await createFixture();
      var sourceDisposed = false;
      final outputs = <ui.Image>[];
      try {
        final expected = await gpuOptics(
          library,
          firstSource,
          flip: false,
          flipOutput: false,
          linear: false,
        );
        outputs.add(expected);
        adapter.setSource(firstSource);
        firstSource.dispose();
        sourceDisposed = true;
        final firstFuture = adapter.draw(center: .5);
        await expectLater(adapter.draw(center: .5), throwsStateError);
        final first = await firstFuture;
        outputs.add(first);
        final expectedPixels = await rgba(expected);
        final firstPixels = await rgba(first);
        expect(
          firstPixels.buffer.asUint8List(),
          expectedPixels.buffer.asUint8List(),
        );

        for (final center in [.35, .65, .5]) {
          final output = await adapter.draw(center: center);
          outputs.add(output);
        }
        final changed = await rgba(outputs[2]);
        expect(
          changed.buffer.asUint8List(),
          isNot(firstPixels.buffer.asUint8List()),
        );
        final repeated = await rgba(outputs.last);
        expect(repeated.buffer.asUint8List(), firstPixels.buffer.asUint8List());
        final after = await rgba(first);
        expect(after.buffer.asUint8List(), firstPixels.buffer.asUint8List());

        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
            .drawColor(const ui.Color(0xFF173145), ui.BlendMode.src);
        final picture = recorder.endRecording();
        final replacement = await picture.toImage(width, height);
        picture.dispose();
        adapter.setSource(replacement);
        replacement.dispose();
        final newOutput = await adapter.draw(center: .5);
        outputs.add(newOutput);
        final newPixels = await rgba(newOutput);
        expect(newPixels.getUint32(0), 0x173145ff);
        expect(
          (await rgba(first)).buffer.asUint8List(),
          firstPixels.buffer.asUint8List(),
        );
      } finally {
        if (!sourceDisposed) firstSource.dispose();
        for (final image in outputs) {
          image.dispose();
        }
        adapter.close();
      }
      await expectLater(adapter.draw(center: .5), throwsStateError);
    });
  });
}
