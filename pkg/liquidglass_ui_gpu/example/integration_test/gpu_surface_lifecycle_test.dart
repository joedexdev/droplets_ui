import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_gpu/liquidglass_ui_gpu.dart';

const _size = Size(128, 80);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(20)),
);
const _material = LiquidMaterial.clear;

Future<ui.Image> _source(int phase) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var y = 0; y < 160; y += 8) {
    for (var x = 0; x < 256; x += 16) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 16, 8),
        Paint()
          ..color = [
            const Color(0xFF245A8A),
            const Color(0xFFED8F45),
            const Color(0xFF3AB791),
            const Color(0xFFB94776),
          ][(x ~/ 16 + y ~/ 8 + phase) % 4],
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(256, 160);
  } finally {
    picture.dispose();
  }
}

class _Counter extends StatefulWidget {
  const _Counter();
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var count = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => count++),
    child: Center(child: Text('count $count')),
  );
}

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'actual opt-in widget publishes only latest generation and preserves child',
    (tester) async {
      final sources = (await tester.runAsync(
        () async => [await _source(0), await _source(1), await _source(2)],
      ))!;
      final errors = <Object>[];
      final key = GlobalKey();
      const initial = Rect.fromLTWH(20, 20, 128, 80);
      const latest = Rect.fromLTWH(60, 30, 128, 80);
      Widget app(ui.Image source, Rect rect, {bool enabled = true}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(devicePixelRatio: 1),
              child: Center(
                child: LiquidGpuSurface(
                  key: key,
                  enabled: enabled,
                  size: _size,
                  shape: _shape,
                  source: LiquidImageSource(source, rect: rect),
                  material: _material,
                  quality: .reference,
                  onGpuError: (e, _) => errors.add(e),
                  child: const _Counter(),
                ),
              ),
            ),
          );
      final frameFinder = find.descendant(
        of: find.byKey(key),
        matching: find.byType(RawImage),
      );
      Future<void> waitForFrame() async {
        final limit = Stopwatch()..start();
        while (frameFinder.evaluate().isEmpty &&
            errors.isEmpty &&
            limit.elapsed < const Duration(seconds: 30)) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        expect(errors, isEmpty);
        expect(frameFinder, findsOneWidget);
      }

      ui.Image? held;
      LiquidGpuRenderer? direct;
      ui.Image? expected;
      try {
        await tester.runAsync(
          () => LiquidSurface.precache(_material, explicitSource: true),
        );
        await tester.pumpWidget(app(sources[0], initial, enabled: false));
        await tester.tap(find.text('count 0'));
        await tester.pump();
        expect(find.text('count 1'), findsOneWidget);
        await tester.pumpWidget(app(sources[0], initial));
        await waitForFrame();
        held = tester.widget<RawImage>(frameFinder).image!.clone();
        final oldPixels = (await tester.runAsync(() => _rgba(held!)))!;
        // Replace source and region twice without waiting for GPU completion.
        // The old output must be hidden immediately, not stretched or reused.
        await tester.pumpWidget(app(sources[1], initial));
        expect(frameFinder, findsNothing);
        await tester.pumpWidget(app(sources[2], latest));
        expect(frameFinder, findsNothing);
        await waitForFrame();
        expect(find.text('count 1'), findsOneWidget);
        final actual = tester.widget<RawImage>(frameFinder).image!.clone();
        try {
          direct = (await tester.runAsync(LiquidGpuRenderer.load))!;
          direct.setSource(sources[2]);
          expected = (await tester.runAsync(
            () => direct!.render(
              region: latest,
              size: _size,
              dpr: 1,
              shape: _shape,
              material: _material,
              quality: .reference,
            ),
          ))!;
          final actualBytes = (await tester.runAsync(() => _rgba(actual)))!;
          final expectedBytes = (await tester.runAsync(
            () => _rgba(expected!),
          ))!;
          expect(actualBytes, expectedBytes);
          expect((await tester.runAsync(() => _rgba(held!)))!, oldPixels);
        } finally {
          actual.dispose();
        }
        await tester.pumpWidget(app(sources[2], latest, enabled: false));
        expect(frameFinder, findsNothing);
        expect(find.byType(LiquidSurface), findsOneWidget);
        expect(find.text('count 1'), findsOneWidget);
        await tester.pumpWidget(app(sources[1], initial));
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(errors, isEmpty);
      } finally {
        await tester.pumpWidget(const SizedBox());
        held?.dispose();
        expected?.dispose();
        direct?.close();
        for (final source in sources) {
          source.dispose();
        }
      }
    },
  );
}
