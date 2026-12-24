import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_reference_track.dart';

void main() {
  testWidgets('identical local track textures share one live source', (
    tester,
  ) async {
    const count = 32;
    const size = Size(240, 48);
    const matte = Color(0xffdedfe2);
    const active = Color(0xff3291ff);
    const inactive = Color(0xffc6c5c9);
    const trackRect = Rect.fromLTWH(0, 18, 240, 12);
    const lensRect = Rect.fromLTWH(35, 4, 50, 40);
    const material = LiquidMaterial.clear;
    Widget host(
      int controls, {
      Color firstColor = active,
      double firstProgress = .5,
    }) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              children: [
                for (var index = 0; index < controls; index++)
                  Positioned.fill(
                    key: ValueKey(index),
                    child: ReferenceControlGlass(
                      size: size,
                      track: ControlTrack(
                        rect: trackRect,
                        inactive: inactive,
                        active: index == 0 ? firstColor : active,
                        progress: index == 0 ? firstProgress : .5,
                        rtl: false,
                      ),
                      lens: lensRect,
                      radius: 20,
                      press: 1,
                      material: material,
                      surface: matte,
                      bevel: 20,
                      shadowSoftness: 8,
                      shadowOffset: 4,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    List<LiquidImageSource> sources() => tester
        .widgetList<LiquidSurface>(find.byType(LiquidSurface))
        .map((surface) => surface.source!)
        .toList();
    Future<int> sample(LiquidImageSource source) async {
      final bytes = await tester.runAsync(
        () => source.image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      final x = (source.region.left + source.region.width / 2).floor();
      final y = (source.region.top + source.region.height / 2).floor();
      return bytes!.getUint32((y * source.image.width + x) * 4);
    }

    final watch = Stopwatch()..start();
    await tester.pumpWidget(host(count));
    watch.stop();
    final initial = sources();
    expect(initial, hasLength(count));
    expect(initial.every((source) => source.isValid), isTrue);
    final unique = initial.map((source) => source.image).toSet().length;
    // ignore: avoid_print
    print(
      'TRACK_TEXTURES controls=$count uniqueImages=$unique '
      'mountUs=${watch.elapsedMicroseconds}',
    );
    final shared = initial.last.image;
    expect(await sample(initial.last), 0x3291ffff);
    await tester.pumpWidget(host(count, firstColor: const Color(0xffee4411)));
    final changed = sources();
    expect(changed.first.image, isNot(same(shared)));
    expect(await sample(changed.first), 0xee4411ff);
    expect(changed.last.image, same(shared));
    expect(await sample(changed.last), 0x3291ffff);
    await tester.pumpWidget(host(count, firstProgress: .1));
    expect(await sample(sources().first), 0xc6c5c9ff);
    expect(sources().last.image, same(shared));
    await tester.pumpWidget(host(1));
    final remaining = sources().single;
    expect(await sample(remaining), 0x3291ffff);
    expect(
      unique,
      1,
      reason: 'identical painted tracks must not allocate duplicate sources',
    );
    expect(
      remaining.image,
      same(shared),
      reason: 'acquire before releasing last live peers',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      shared.debugDisposed,
      isTrue,
      reason: 'Last owner releases the shared handle',
    );
    expect(tester.takeException(), isNull);
  });
}
