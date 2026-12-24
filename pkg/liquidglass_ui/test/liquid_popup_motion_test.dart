import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_popup_stretch_history.dart';
import 'package:liquidglass_ui/src/physics/liquid_popup_motion.dart';

void main() {
  // From the pinned glass-popup.tsx advance() and engine.ts stepSpring().
  // Open 350 ms, reverse for 100 ms and reopen for three more ticks.
  for (final (hz, menu, morph) in [
    (
      60,
      .463519276,
      [.718799586, .580737860, .458232131, .290961745, .015215465],
    ),
    (
      90,
      .483790678,
      [.640804173, .565847444, .454528391, .273056386, .019248237],
    ),
    (
      120,
      .503675458,
      [.605951541, .573971506, .456268768, .280121096, .020407667],
    ),
  ]) {
    test('pinned popup interruption at $hz Hz', () {
      for (final isMorph in [true, false]) {
        final m = LiquidPopupMotion();
        void advance(int frames, bool opening) {
          for (var i = 0; i < frames; i++) {
            m.step(1 / hz, opening: opening, morph: isMorph);
          }
        }

        advance((.35 * hz).round(), true);
        advance((.1 * hz).round(), false);
        advance(3, true);
        final actual = [m.lead.x, m.cross.x, m.calm.x, m.drop.x, m.recoil.x];
        final expected = isMorph ? morph : [menu, 0.0, 0.0, 0.0, 0.0];
        for (var i = 0; i < actual.length; i++) {
          expect(actual[i], closeTo(expected[i], 1e-8));
        }
      }
    });
  }

  test('throw precedes expansion and drop follows it', () {
    final m = LiquidPopupMotion();
    for (var i = 1; i <= 16; i++) {
      m.step(1 / 60, opening: true, morph: true);
      if (i == 3) {
        expect(m.recoil.x, closeTo(.041106992, 1e-8));
        expect(m.lead.x, 0);
      }
      if (i == 11) {
        expect(m.lead.x, closeTo(.593994150, 1e-8));
        expect(m.drop.x, 0);
      }
    }
    expect(m.drop.x, closeTo(.121901382, 1e-8));
  });

  test('keyboard snap cancels recoil and reveals all rows immediately', () {
    final m = LiquidPopupMotion()..step(1 / 60, opening: true, morph: true);
    m.snap(open: true);
    expect(m.recoil.x, 0);
    expect(m.step(1 / 60, opening: true, morph: true), isFalse);
    final stretch = LiquidPopupStretchMotion()..snapOpen(5);
    expect(stretch.frame.open, 1);
    expect(stretch.rowOpacity(4), 1);
    expect(stretch.needsOpening(5), isFalse);
  });
}
