// Test-only prototype. Do not move into production until the exact oracle
// passes and native ordered-composition/retained pixel gates are repeated.
//
// The public RenderObject.getTransformTo API is the oracle, not a guessed
// private framework algorithm. This candidate preserves the hypothesized
// root-to-leaf applyPaintTransform order with independent accumulators.
// It reduces parent-chain collection, NOT the number of transform callbacks.
// Custom applyPaintTransform implementations may depend on call order, so
// even exact results for these fixtures are not a universal proof. Do not
// silently substitute a bottom-up multiplication (different association).
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Target = ({Rect mapping, Offset scale});
const _unknown = (mapping: Rect.zero, scale: Offset.zero);

typedef _Matrices = ({
  Matrix4 root,
  List<RenderRepaintBoundary> boundaries,
  List<Matrix4> local,
  int parentVisits,
  int applyCalls,
});

typedef _Targets = ({_Target root, _Target first, _Target second});

// Existing production semantics, independently copied for the oracle.
// Keep known extents for unsupported transforms so a coincident valid
// target cannot win merely because an invalid descriptor was dropped.
_Target _describe(Matrix4 matrix, double ratio, Size extent) {
  if (!extent.isFinite || extent.isEmpty || !ratio.isFinite || ratio <= 0) {
    return _unknown;
  }
  final m = matrix.storage;
  const eps = 1e-8;
  if (m.any((value) => !value.isFinite) ||
      m[0] <= 0 ||
      m[5] <= 0 ||
      m[1].abs() > eps ||
      m[4].abs() > eps ||
      m[3].abs() > eps ||
      m[7].abs() > eps ||
      (m[15] - 1).abs() > eps) {
    return (mapping: Offset.zero & extent, scale: Offset.zero);
  }
  return (
    mapping: Rect.fromLTWH(
      m[12] * ratio,
      m[13] * ratio,
      extent.width,
      extent.height,
    ),
    scale: Offset(m[0] * ratio, m[5] * ratio),
  );
}

Size _extent(RenderRepaintBoundary boundary, double dpr) => Size(
  (boundary.size.width * dpr).ceilToDouble(),
  (boundary.size.height * dpr).ceilToDouble(),
);

_Matrices _legacy(RenderObject leaf) {
  final root = leaf.getTransformTo(null);
  final boundaries = <RenderRepaintBoundary>[];
  final local = <Matrix4>[];
  var visits = 0;
  RenderObject? ancestor = leaf.parent;
  while (ancestor != null && boundaries.length < 2) {
    visits++;
    if (ancestor is RenderRepaintBoundary && ancestor.hasSize) {
      boundaries.add(ancestor);
      local.add(leaf.getTransformTo(ancestor));
    }
    ancestor = ancestor.parent;
  }
  // The SDK's private traversal/transform callback counts are NOT observable
  // here. Use -1 as an explicit sentinel rather than fabricate counts.
  return (
    root: root,
    boundaries: boundaries,
    local: local,
    parentVisits: visits,
    applyCalls: -1,
  );
}

// A single collection of the actual parent chain, then reverse traversal.
// Candidate accumulators are independent: starting from an already composed
// root matrix and taking an inverse is NOT equivalent for singular,
// noncommuting, floating-point or custom paint transforms.
_Matrices? _candidate(RenderObject leaf) {
  final owner = leaf.owner;
  final root = owner?.rootNode;
  if (!leaf.attached || owner == null || root == null) return null;
  final path = <RenderObject>[leaf];
  final boundaries = <RenderRepaintBoundary>[];
  final indices = <int>[];
  var current = leaf;
  var visits = 0;
  while (!identical(current, root)) {
    final parent = current.parent;
    if (parent == null || !parent.attached || parent.owner != owner) {
      return null;
    }
    visits++;
    path.add(parent);
    if (boundaries.length < 2 &&
        parent is RenderRepaintBoundary &&
        parent.hasSize) {
      boundaries.add(parent);
      indices.add(path.length - 1);
    }
    current = parent;
  }
  // If the owner root is itself parented, the production boundary search
  // might continue beyond it. The prototype does not guess that topology.
  if (root.parent != null && boundaries.length < 2) return null;
  final rootMatrix = Matrix4.identity();
  final locals = List.generate(indices.length, (_) => Matrix4.identity());
  var calls = 0;
  // Matrix multiplication order is precisely what the oracle tests:
  // parent at i applies the transform for child at i-1 to each *existing*
  // accumulator, starting with identity at that candidate's own ancestor.
  for (var i = path.length - 1; i > 0; i--) {
    final parent = path[i], child = path[i - 1];
    // RenderView's paint transform maps logical pixels to physical pixels.
    // The null-target oracle returns logical view coordinates instead.
    if (i != path.length - 1 || parent is! RenderView) {
      parent.applyPaintTransform(child, rootMatrix);
      calls++;
    }
    for (var j = 0; j < indices.length; j++) {
      if (i <= indices[j]) {
        parent.applyPaintTransform(child, locals[j]);
        calls++;
      }
    }
  }
  return (
    root: rootMatrix,
    boundaries: boundaries,
    local: locals,
    parentVisits: visits,
    applyCalls: calls,
  );
}

_Targets _targets(
  _Matrices matrices,
  double rootDpr,
  Size physicalSize,
  double boundaryDpr,
) {
  final root = _describe(matrices.root, rootDpr, physicalSize);
  // Production rejects an unsupported root BEFORE resolving boundaries.
  if (root.scale.dx <= 0 || root.scale.dy <= 0) {
    return (root: root, first: _unknown, second: _unknown);
  }
  _Target at(int index) => index >= matrices.boundaries.length
      ? _unknown
      : _describe(
          matrices.local[index],
          boundaryDpr,
          _extent(matrices.boundaries[index], boundaryDpr),
        );
  return (root: root, first: at(0), second: at(1));
}

// The raw oracle intentionally evaluates local matrices even when the root
// descriptor is rejected, so they can be compared independently. Production
// must keep its root-rejection short circuit; use the collected path for a
// root-only pass first if preserving callback order/early exits is necessary.

void _exact(Matrix4 actual, Matrix4 expected, String label) {
  for (var i = 0; i < 16; i++) {
    final a = actual.storage[i], b = expected.storage[i];
    expect(
      a == b || (a.isNaN && b.isNaN),
      isTrue,
      reason: '$label entry $i: candidate=$a legacy=$b',
    );
  }
}

_Matrices _verify(
  WidgetTester tester,
  RenderObject leaf, {
  required String label,
  double? boundaryDpr,
}) {
  final expected = _legacy(leaf);
  final result = _candidate(leaf);
  expect(result, isNotNull, reason: '$label: ordinary single-owner tree');
  final actual = result!;
  _exact(actual.root, expected.root, '$label root');
  final root = leaf.owner!.rootNode!;
  final explicitRoot = leaf.getTransformTo(root);
  // Check the public API's logical root result independently; the explicit
  // target is not used for production root mapping.
  expect(explicitRoot.storage.every((value) => value.isFinite), isTrue);
  expect(actual.boundaries.length, expected.boundaries.length);
  for (var i = 0; i < actual.boundaries.length; i++) {
    expect(
      actual.boundaries[i],
      same(expected.boundaries[i]),
      reason: '$label nearest boundary $i',
    );
    _exact(actual.local[i], expected.local[i], '$label boundary $i');
  }
  final dpr = tester.view.devicePixelRatio;
  expect(
    _targets(actual, dpr, tester.view.physicalSize, boundaryDpr ?? dpr),
    _targets(expected, dpr, tester.view.physicalSize, boundaryDpr ?? dpr),
    reason: '$label: exact descriptor equality',
  );
  expect(actual.applyCalls, greaterThanOrEqualTo(actual.parentVisits - 1));
  return actual;
}

Widget _host(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(child: child),
);

class _PaintCounter extends CustomPainter {
  _PaintCounter(this.paints);
  final List<int> paints;
  @override
  void paint(Canvas canvas, Size size) {
    paints[0]++;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xff123456),
    );
  }

  @override
  bool shouldRepaint(_PaintCounter oldDelegate) => false;
}

void main() {
  testWidgets(
    'actual nested boundaries and fractional transforms match all matrix entries',
    (tester) async {
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final leafKey = GlobalKey(),
          nearKey = GlobalKey(),
          middleKey = GlobalKey(),
          farKey = GlobalKey();
      for (final dpr in [1.0, 1.25, 2.0]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
        await tester.pumpWidget(
          _host(
            RepaintBoundary(
              key: farKey,
              child: SizedBox(
                width: 311.3,
                height: 201.7,
                child: Align(
                  alignment: const Alignment(.13, -.27),
                  child: RepaintBoundary(
                    key: middleKey,
                    child: SizedBox(
                      width: 201.6,
                      height: 141.2,
                      child: Transform.translate(
                        offset: const Offset(5.125, -3.375),
                        child: Align(
                          alignment: const Alignment(-.18, .31),
                          child: RepaintBoundary(
                            key: nearKey,
                            child: SizedBox(
                              width: 123.2,
                              height: 79.6,
                              child: Transform.scale(
                                scaleX: 1.137,
                                scaleY: .823,
                                alignment: const Alignment(.25, -.4),
                                child: Align(
                                  alignment: const Alignment(.19, -.14),
                                  child: SizedBox(
                                    key: leafKey,
                                    width: 71.4,
                                    height: 42.3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final actual = _verify(
          tester,
          tester.renderObject(find.byKey(leafKey)),
          label: 'fractional DPR $dpr',
        );
        expect(actual.boundaries, [
          tester.renderObject(find.byKey(nearKey)),
          tester.renderObject(find.byKey(middleKey)),
        ]);
        expect(
          actual.boundaries,
          isNot(contains(tester.renderObject(find.byKey(farKey)))),
        );
        final targets = _targets(actual, dpr, tester.view.physicalSize, dpr);
        expect(targets.root.scale.dx, greaterThan(0));
        expect(
          targets.first.mapping.size,
          _extent(actual.boundaries.first, dpr),
        );
        // The view DPR and a MediaQuery-derived boundary DPR can differ.
        _verify(
          tester,
          tester.renderObject(find.byKey(leafKey)),
          label: 'different boundary ratio $dpr',
          boundaryDpr: dpr * .75,
        );
      }
    },
  );

  testWidgets(
    'canceled rotations preserve invalid nearest extent and equal-extent collision',
    (tester) async {
      final leafKey = GlobalKey(),
          nearKey = GlobalKey(),
          outerKey = GlobalKey();
      Widget tree(double outerAngle) => _host(
        RepaintBoundary(
          key: outerKey,
          child: SizedBox(
            width: 180,
            height: 120,
            child: Transform.rotate(
              angle: outerAngle,
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: nearKey,
                child: Transform.rotate(
                  angle: .37,
                  alignment: Alignment.topLeft,
                  child: SizedBox(key: leafKey, width: 180, height: 120),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(tree(-.37));
      final leaf = tester.renderObject(find.byKey(leafKey));
      final actual = _verify(tester, leaf, label: 'canceled rotation');
      final dpr = tester.view.devicePixelRatio;
      final targets = _targets(actual, dpr, tester.view.physicalSize, dpr);
      expect(actual.boundaries, [
        tester.renderObject(find.byKey(nearKey)),
        tester.renderObject(find.byKey(outerKey)),
      ]);
      expect(targets.root.scale.dx, greaterThan(0));
      expect(targets.first.scale, Offset.zero);
      expect(targets.first.mapping.size, targets.second.mapping.size);
      expect(targets.first.mapping.size.isEmpty, isFalse);
      expect(targets.second.scale.dx, greaterThan(0));
      // Root rejection must not accidentally publish valid boundary candidates.
      await tester.pumpWidget(tree(-.21));
      final rotated = _verify(tester, leaf, label: 'uncanceled rotation');
      final rejected = _targets(rotated, dpr, tester.view.physicalSize, dpr);
      expect(rejected.root.scale, Offset.zero);
      expect(rejected.root.mapping.size, tester.view.physicalSize);
      expect(rejected.first, _unknown);
      expect(rejected.second, _unknown);
    },
  );

  testWidgets(
    'retained layer moves under real scrolling and translation without leaf repaint',
    (tester) async {
      final scroll = ScrollController();
      final leafKey = GlobalKey(),
          nearKey = GlobalKey(),
          outerKey = GlobalKey();
      final paints = [0];
      final retained = RepaintBoundary(
        key: nearKey,
        child: CustomPaint(
          key: leafKey,
          size: const Size(120, 80),
          painter: _PaintCounter(paints),
        ),
      );
      Widget tree(Offset translation) => _host(
        SizedBox(
          width: 240,
          height: 160,
          child: RepaintBoundary(
            key: outerKey,
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  Transform.translate(offset: translation, child: retained),
                  const SizedBox(height: 400),
                ],
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(tree(Offset.zero));
        final leaf = tester.renderObject(find.byKey(leafKey));
        final before = _verify(tester, leaf, label: 'initial retained');
        final paintCount = paints.single;
        expect(paintCount, greaterThan(0));
        scroll.jumpTo(17.375);
        await tester.pump();
        final scrolled = _verify(tester, leaf, label: 'retained scroll');
        expect(scrolled.root.storage[13], isNot(before.root.storage[13]));
        _exact(
          scrolled.local.first,
          before.local.first,
          'nearest map unchanged during scroll',
        );
        expect(paints.single, paintCount);
        await tester.pumpWidget(tree(const Offset(3.625, 7.25)));
        expect(tester.renderObject(find.byKey(leafKey)), same(leaf));
        final moved = _verify(tester, leaf, label: 'retained translation');
        expect(moved.root.storage[12], isNot(scrolled.root.storage[12]));
        _exact(
          moved.local.first,
          before.local.first,
          'nearest map unchanged during translation',
        );
        expect(paints.single, paintCount);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        scroll.dispose();
      }
    },
  );

  testWidgets('zero-sized nearest boundary occupies its candidate slot', (
    tester,
  ) async {
    final leafKey = GlobalKey(),
        zeroKey = GlobalKey(),
        middleKey = GlobalKey(),
        farKey = GlobalKey();
    await tester.pumpWidget(
      _host(
        RepaintBoundary(
          key: farKey,
          child: SizedBox(
            width: 200,
            height: 120,
            child: Center(
              child: RepaintBoundary(
                key: middleKey,
                child: SizedBox(
                  width: 100,
                  height: 60,
                  child: Center(
                    child: RepaintBoundary(
                      key: zeroKey,
                      child: SizedBox(key: leafKey, width: 0, height: 0),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final matrices = _verify(
      tester,
      tester.renderObject(find.byKey(leafKey)),
      label: 'empty nearest extent',
    );
    expect(matrices.boundaries, [
      tester.renderObject(find.byKey(zeroKey)),
      tester.renderObject(find.byKey(middleKey)),
    ]);
    final dpr = tester.view.devicePixelRatio;
    final targets = _targets(matrices, dpr, tester.view.physicalSize, dpr);
    expect(targets.first, _unknown);
    expect(targets.second.scale.dx, greaterThan(0));
    expect(targets.second.mapping.size, _extent(matrices.boundaries[1], dpr));
  });

  testWidgets('actual owner root, boundary changes, and detached topology', (
    tester,
  ) async {
    final leafKey = GlobalKey(),
        firstKey = GlobalKey(),
        secondKey = GlobalKey();
    final leafWidget = SizedBox(key: leafKey, width: 50, height: 30);
    await tester.pumpWidget(
      _host(RepaintBoundary(key: firstKey, child: leafWidget)),
    );
    final leaf = tester.renderObject(find.byKey(leafKey));
    final first = _verify(tester, leaf, label: 'first ancestry');
    expect(
      first.boundaries.first,
      same(tester.renderObject(find.byKey(firstKey))),
    );
    final root = leaf.owner!.rootNode!;
    final atRoot = _candidate(root);
    expect(atRoot, isNotNull);
    expect(atRoot!.parentVisits, 0);
    _exact(atRoot.root, root.getTransformTo(null), 'owner root identity');
    // GlobalKey reparenting retains the leaf while changing its nearest boundary.
    await tester.pumpWidget(
      _host(RepaintBoundary(key: secondKey, child: leafWidget)),
    );
    expect(tester.renderObject(find.byKey(leafKey)), same(leaf));
    final second = _verify(tester, leaf, label: 'reparented ancestry');
    expect(
      second.boundaries.first,
      same(tester.renderObject(find.byKey(secondKey))),
    );
    expect(second.boundaries.first, isNot(same(first.boundaries.first)));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(leaf.attached, isFalse);
    expect(_candidate(leaf), isNull);
  });
}
