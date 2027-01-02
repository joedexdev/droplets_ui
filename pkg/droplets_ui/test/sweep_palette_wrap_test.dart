import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_sweep_decorations.dart';

const _colors = [
  Color.from(alpha: 1, red: .3, green: .02, blue: .1),
  Color.from(alpha: 1, red: .05, green: .9, blue: .2),
  Color.from(alpha: 1, red: .05, green: .3, blue: .95),
  Color.from(alpha: 1, red: .98, green: .9, blue: .1),
];

void main() {
  test('SweepPalette.at wraps tiny negative fractions without RangeError', () {
    for (final palette in [
      SweepPalette.kit,
      SweepPalette.fromColors(_colors),
    ]) {
      for (final u in [-1e-17, -1e-20, -1e-30]) {
        final wrapped = palette.at(u);
        expect(wrapped.l, palette.stops.first.l);
        expect(wrapped.a, palette.stops.first.a);
        expect(wrapped.b, palette.stops.first.b);
      }
      expect(palette.at(-0.0).l, palette.stops.first.l);
      expect(palette.at(-1.0).l, palette.stops.first.l);
      expect(palette.at(-0.17).l, closeTo(palette.at(0.83).l, 1e-12));
    }
  });
}
