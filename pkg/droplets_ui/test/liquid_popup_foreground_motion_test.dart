import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_popup_stretch_history.dart';

void main() {
  test('pinned entry rises six pixels with its own 60/220 ms reveal', () {
    DropletPopupEntryVisual row(double reveal, int index, [double out = 1]) =>
        DropletPopupEntryVisual.stretch(
          listOpacity: out,
          reveal: reveal,
          index: index,
        );
    final hidden = row(.06, 1);
    expect(hidden.opacity, 0);
    expect(hidden.dy, 6);
    final half = row(.17, 1);
    expect(half.opacity, closeTo(.5, 1e-10));
    expect(half.dy, closeTo(3, 1e-10));
    expect(row(.17, 0).opacity, greaterThan(half.opacity));
    expect(row(.17, 2).dy, greaterThan(half.dy));
    final shown = row(.28, 1);
    expect(shown.opacity, 1);
    expect(shown.dy, 0);
    // List out is independent from the recorded row reveal/translation.
    final faded = row(.17, 1, .4);
    expect(faded.opacity, closeTo(.2, 1e-10));
    expect(faded.dy, half.dy);
    expect(row(.17, 1, 0).opacity, 0);
    expect(DropletPopupEntryVisual.settled.opacity, 1);
    expect(DropletPopupEntryVisual.settled.dy, 0);
  });
}
