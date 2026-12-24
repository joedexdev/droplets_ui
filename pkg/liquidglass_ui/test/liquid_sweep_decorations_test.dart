import 'dart:ui';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_sweep_decorations.dart';

const _colors = [
  Color.from(alpha: 1, red: .3, green: .02, blue: .1),
  Color.from(alpha: 1, red: .05, green: .9, blue: .2),
  Color.from(alpha: 1, red: .05, green: .3, blue: .95),
  Color.from(alpha: 1, red: .98, green: .9, blue: .1),
];

PageWaveField _field(PageWaveFrom from) => PageWaveField(
  width: 320,
  height: 240,
  origin: (x: 160, y: 120),
  from: from,
);

void _lab(SweepLab value, List<double> expected) {
  expect(value.l, closeTo(expected[0], 1e-8));
  expect(value.a, closeTo(expected[1], 1e-8));
  expect(value.b, closeTo(expected[2], 1e-8));
}

void _rgb(SweepRgb value, List<int> expected) {
  expect(value.r * 255, closeTo(expected[0], .55));
  expect(value.g * 255, closeTo(expected[1], .55));
  expect(value.b * 255, closeTo(expected[2], .55));
}

void main() {
  test('kit and custom palette reproduce pinned OKLab values and wrap', () {
    // Generated independently using pinned glass-wave-model.ts oklab()
    // and glass-sweep.ts paletteOf (Node v22 type stripping, no Dart port).
    final kit = SweepPalette.kit;
    _lab(kit.stops.first, [.726377092, -.095445517, -.101138696]);
    _lab(kit.stops.last, [.591988140, .148250478, -.200974067]);
    _lab(kit.ahead, [.810511205, -.066772289, -.084437940]);
    _lab(kit.behind, [.442107966, .055832489, -.170803674]);
    _lab(kit.at(-.17), [kit.at(.83).l, kit.at(.83).a, kit.at(.83).b]);
    final palette = SweepPalette.fromColors(_colors);
    _rgb(sweepSrgb(palette.stops[0]), [13, 230, 51]);
    _rgb(sweepSrgb(palette.stops[2]), [77, 5, 26]);
    _rgb(sweepSrgb(palette.ahead), [250, 230, 26]);
    expect(palette.uniforms.length, 27);
    expect(
      () => SweepPalette.fromColors(_colors.take(3).toList()),
      throwsArgumentError,
    );
    expect(
      () => SweepPalette.fromColors([
        ..._colors.take(3),
        const Color(0x88FFFFFF),
      ]),
      throwsArgumentError,
    );
  });

  test('clear radii and seven moving lumps match pinned model output', () {
    final field = _field(.bottom);
    final front = field.at(const Duration(milliseconds: 260));
    final decor = SweepDecorationFrame(field, front);
    expect(field.scale, .6);
    expect(decor.clearRadius, closeTo(-208.67856114772184, 1e-6));
    expect(decor.hairClearRadius, closeTo(-317.1974795433716, 1e-6));
    expect(decor.rim, .82);
    expect(decor.lumps.length, 7);
    expect(decor.uniforms.length, 26);
    expect(decor.lumps.first.center, closeTo(81.50023651123047, 1e-5));
    expect(decor.lumps.first.length, closeTo(88.12329864501953, 1e-5));
    expect(decor.lumps.first.depth, closeTo(1.6048521995544434, 1e-6));
    expect(decor.lumps.last.center, closeTo(1606.3798828125, 1e-4));
    expect(decor.lumps.last.depth, closeTo(2.8443825244903564, 1e-6));
    final late = SweepDecorationFrame(
      field,
      field.at(const Duration(milliseconds: 1400)),
    );
    expect(late.front.glow, 0);
    expect(late.front.hasCleared, isTrue);
    expect(late.clearRadius, closeTo(549.4707596341115, 1e-6));
    expect(late.hairClearRadius, closeTo(195.31428187172776, 1e-6));
  });

  test(
    'simultaneous spatial crest, persistent rim and independent hair oracle',
    () {
      final palette = SweepPalette.fromColors(_colors);
      final field = _field(.bottom);
      final frame = SweepDecorationFrame(
        field,
        field.at(const Duration(milliseconds: 260)),
      );
      // Independent shader algebra with pinned waveFront and rimLumps.
      final a = frame.sample((x: 40.5, y: 17.5), palette);
      final b = frame.sample((x: 52.5, y: 152.5), palette);
      expect(a.band, closeTo(.3022185955095447, 1e-6));
      expect(b.band, closeTo(.26200610484520853, 1e-6));
      expect(a.rim, closeTo(0, 1e-6));
      expect(b.rim, closeTo(.00029831247486701644, 1e-6));
      _rgb(a.rgb, [198, 233, 0]);
      _rgb(b.rgb, [84, 0, 33]);
      final rim = frame.sample((x: 221.5, y: 239.5), palette);
      expect(rim.rim, closeTo(.7907136076077145, 1e-6));
      expect(rim.hair, closeTo(.7379994796225329, 1e-6));
      _rgb(rim.rgb, [210, 199, 198]);
      final late = SweepDecorationFrame(
        field,
        field.at(const Duration(milliseconds: 1400)),
      );
      final edge = late.sample((x: .5, y: 70.5), palette);
      expect(edge.band, 0);
      expect(edge.rim, closeTo(.2917515804629779, 1e-6));
      expect(edge.hair, closeTo(.6584788565410684, 1e-6));
      _rgb(edge.rgb, [204, 242, 208]);
      expect(late.sample((x: 160.5, y: 120.5), palette).alpha, 0);

      final ring = _field(.center);
      final hairFrame = SweepDecorationFrame(
        ring,
        ring.at(const Duration(milliseconds: 1900)),
      );
      final hair = hairFrame.sample((x: 24.5, y: .5), palette);
      expect(hair.band, 0);
      expect(hair.rim, 0);
      expect(hair.hair, closeTo(.5285316069886111, 1e-6));
      _rgb(hair.rgb, [242, 245, 255]);
      final done = SweepDecorationFrame(
        ring,
        ring.at(const Duration(seconds: 4)),
      );
      expect(done.sample((x: 24.5, y: .5), palette).alpha, 0);
    },
  );

  test(
    'particle trajectories and decoration fields mirror deterministically',
    () {
      final field = _field(.bottom);
      const t = Duration(milliseconds: 260);
      final particles = SweepParticles(field).at(field.at(t)).toList();
      expect(particles.length, 64);
      // particleAt index 1, with the upstream float32 packing and size/10.
      expect(particles.first.x, closeTo(348.86357635346474 * .6, 1e-4));
      expect(particles.first.y, closeTo(58.105059957498554 * .6, 1e-4));
      expect(particles.first.size, closeTo(.9, 1e-9));
      expect(particles.first.alpha, closeTo(.6592383716630199, 1e-6));
      expect(SweepParticles(field).at(field.at(Duration.zero)), isEmpty);
      expect(
        SweepParticles(field).at(field.at(const Duration(seconds: 4))),
        isEmpty,
      );
      final palette = SweepPalette.fromColors(_colors);
      for (final (a, b) in [
        (PageWaveFrom.bottom, PageWaveFrom.top),
        (PageWaveFrom.left, PageWaveFrom.right),
      ]) {
        final first = _field(a), second = _field(b);
        final f = first.at(t), g = second.at(t);
        final dots = SweepParticles(first).at(f).toList(),
            mirrored = SweepParticles(second).at(g).toList();
        expect(dots.length, mirrored.length);
        for (var i = 0; i < dots.length; i++) {
          expect(
            mirrored[i].x,
            closeTo(second.flipX ? 320 - dots[i].x : dots[i].x, 1e-8),
          );
          expect(
            mirrored[i].y,
            closeTo(second.flipY ? 240 - dots[i].y : dots[i].y, 1e-8),
          );
          expect(mirrored[i].alpha, dots[i].alpha);
        }
        const p = (x: 40.5, y: 17.5);
        final q = (
          x: second.flipX ? 320 - p.x : p.x,
          y: second.flipY ? 240 - p.y : p.y,
        );
        final v = SweepDecorationFrame(first, f).sample(p, palette);
        final w = SweepDecorationFrame(second, g).sample(q, palette);
        expect(w.alpha, closeTo(v.alpha, 1e-9));
        expect(w.rgb.r, closeTo(v.rgb.r, 1e-9));
      }
      final ring = _field(.center);
      expect(SweepParticles(ring).at(ring.at(t)).length, 89);
    },
  );

  test('legacy constructor and explicit bandColor retain their contract', () {
    final field = _field(.top);
    LiquidSweepSurface build({
      List<Color>? palette,
      bool reference = false,
      Color? band,
    }) => LiquidSweepSurface(
      field: field,
      textures: null,
      elapsed: null,
      palette: palette,
      referencePalette: reference,
      bandColor: band,
      child: const SizedBox.shrink(),
    );
    expect(build().usesReferencePalette, isFalse);
    expect(build().bandColor, const Color(0xFF60B8FF));
    expect(build(palette: _colors).usesReferencePalette, isTrue);
    expect(build(reference: true).usesReferencePalette, isTrue);
    expect(
      build(
        reference: true,
        palette: _colors,
        band: const Color(0x00000000),
      ).usesReferencePalette,
      isFalse,
    );
  });
}
