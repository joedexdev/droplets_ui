import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_anchored_unfold_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _anchor = Rect.fromLTWH(100, 100, 160, 48);
const _panel = Rect.fromLTWH(90, 160, 180, 160);

DropletAnchoredUnfoldGeometry _geometry(
  DropletAnchoredUnfoldKind kind,
  double p, {
  Rect anchor = _anchor,
  Rect panel = _panel,
}) => DropletAnchoredUnfoldGeometry(
  anchor: anchor,
  panel: panel,
  lead: p,
  cross: p,
  calm: p,
  drop: p,
  opening: true,
  kind: kind,
  panelRadius: 24,
);

void main() {
  test('directional grow follows the placement axis and has one body', () {
    final at = _geometry(DropletAnchoredUnfoldKind.grow, .5);
    expect(at.geometry().shapes, hasLength(1));
    final along =
        (at.body.height - _anchor.height) / (_panel.height - _anchor.height);
    final across =
        (at.body.width - _anchor.width) / (_panel.width - _anchor.width);
    expect(along, greaterThan(across));
    expect(_geometry(DropletAnchoredUnfoldKind.grow, 0).body, _anchor);
    expect(_geometry(DropletAnchoredUnfoldKind.grow, 1).body, _panel);

    const right = Rect.fromLTWH(280, 40, 180, 160);
    final side = _geometry(DropletAnchoredUnfoldKind.grow, .5, panel: right);
    final horizontal =
        (side.body.width - _anchor.width) / (right.width - _anchor.width);
    final vertical =
        (side.body.height - _anchor.height) / (right.height - _anchor.height);
    expect(horizontal, greaterThan(vertical));
  });

  test('stretch creates a true neck outside both shapes, then detaches', () {
    final start = _geometry(DropletAnchoredUnfoldKind.stretch, 0).geometry();
    expect(start.shapes.single.bounds, _anchor);
    final mid = _geometry(DropletAnchoredUnfoldKind.stretch, .4).geometry();
    final trigger = mid.shapes.first;
    final list = mid.shapes.last;
    expect(trigger.bounds, _anchor);
    expect(list.bounds.top, greaterThan(trigger.bounds.bottom));
    final gap = Offset(
      _anchor.center.dx,
      (list.bounds.top + trigger.bounds.bottom) / 2,
    );
    expect(trigger.distanceTo(gap), greaterThan(0));
    expect(list.distanceTo(gap), greaterThan(0));
    expect(mid.distanceTo(gap), lessThan(0));
    final end = _geometry(DropletAnchoredUnfoldKind.stretch, 1).geometry();
    expect(end.shapes.first.bounds, _anchor);
    expect(end.shapes.last.bounds, _panel);
    expect(end.smoothness, 0);
    expect(end.contains(Offset(_anchor.center.dx, 154)), isFalse);

    Rect flip(Rect r) =>
        Rect.fromLTRB(r.left, 400 - r.bottom, r.right, 400 - r.top);
    final above = _geometry(
      DropletAnchoredUnfoldKind.stretch,
      .4,
      anchor: flip(_anchor),
      panel: flip(_panel),
    ).geometry();
    expect(
      above.distanceTo(Offset(gap.dx, 400 - gap.dy)),
      closeTo(mid.distanceTo(gap), 1e-9),
    );
  });
}
