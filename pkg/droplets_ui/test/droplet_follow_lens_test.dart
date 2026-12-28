import 'package:droplets_ui/src/controls/droplet_action_target.dart';
import 'package:droplets_ui/src/controls/droplet_lens.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:droplets_ui/src/physics/droplet_motion.dart';
import 'package:droplets_ui/src/theme/droplet_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _solid = DropletMaterial.solid(Color(0xFF607D8B));

Widget _host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  bool reduced = false,
  bool tickerEnabled = true,
}) => Directionality(
  textDirection: direction,
  child: MediaQuery(
    data: MediaQueryData(
      size: const Size(800, 600),
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduced,
    ),
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
      child: Center(
        child: TickerMode(enabled: tickerEnabled, child: child),
      ),
    ),
  ),
);

Widget _target(
  String value, {
  String? id,
  double width = 80,
  double? height = 44,
  VoidCallback? onTap,
}) {
  Widget child = SizedBox(
    width: width,
    height: height,
    child: Center(heightFactor: 1, child: Text(value)),
  );
  if (onTap != null) {
    child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    );
  }
  return DropletLensTarget<String>(
    key: ValueKey('target-${id ?? value}'),
    value: value,
    child: child,
  );
}

Rect _lensRect(WidgetTester tester) =>
    tester.getRect(find.byType(DropletSurface));

Rect _targetRect(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey('target-$id')));

void _expectRect(Rect actual, Rect expected, {double epsilon = 0.01}) {
  expect(actual.left, closeTo(expected.left, epsilon));
  expect(actual.top, closeTo(expected.top, epsilon));
  expect(actual.width, closeTo(expected.width, epsilon));
  expect(actual.height, closeTo(expected.height, epsilon));
}

class _ReorderHost extends StatefulWidget {
  const _ReorderHost({super.key, required this.reorderable});

  final bool reorderable;

  @override
  State<_ReorderHost> createState() => _ReorderHostState();
}

class _ReorderHostState extends State<_ReorderHost> {
  List<String> _order = const ['a', 'b', 'c'];

  void moveBFirst() => setState(() => _order = const ['b', 'a', 'c']);

  void reverse() => setState(() => _order = _order.reversed.toList());

  @override
  Widget build(BuildContext context) {
    final children = [
      for (final value in _order)
        _target(value, id: 'reorder-$value', width: 90),
    ];
    if (!widget.reorderable) {
      return Row(mainAxisSize: MainAxisSize.min, children: children);
    }
    return SizedBox(
      width: 300,
      height: 52,
      child: ListView(scrollDirection: Axis.horizontal, children: children),
    );
  }
}

void main() {
  testWidgets('follows the selected value across unequal targets', (
    tester,
  ) async {
    var active = 'beta';
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return DropletAnimatedLens<String>.follow(
              value: active,
              material: _solid,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _target(
                    'alpha',
                    width: 64,
                    onTap: () => set(() => active = 'alpha'),
                  ),
                  _target(
                    'beta',
                    width: 96,
                    onTap: () => set(() => active = 'beta'),
                  ),
                  _target(
                    'gamma',
                    width: 120,
                    onTap: () => set(() => active = 'gamma'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DropletSurface), findsOneWidget);
    _expectRect(_lensRect(tester), _targetRect(tester, 'beta'));
    expect(tester.binding.transientCallbackCount, 0);

    final beta = _targetRect(tester, 'beta');
    final alpha = _targetRect(tester, 'alpha');
    setState(() => active = 'alpha');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final moving = _lensRect(tester);
    expect(moving.center.dx, lessThan(beta.center.dx));
    expect(moving.center.dx, greaterThan(alpha.center.dx));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'alpha'));
    expect(tester.binding.transientCallbackCount, 0);

    // The optical overlay is passive; taps reach the control beneath it.
    await tester.tap(find.byKey(const ValueKey('target-gamma')));
    await tester.pumpAndSettle();
    expect(active, 'gamma');
    _expectRect(_lensRect(tester), _targetRect(tester, 'gamma'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('hides when the selected target disappears and reappears', (
    tester,
  ) async {
    var active = 'a';
    var showA = true;
    var showMissing = false;
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return DropletAnimatedLens<String>.follow(
              value: active,
              material: _solid,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showA) _target('a', width: 70),
                  _target('b', width: 90),
                  if (showMissing) _target('missing', width: 110),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'a'));

    setState(() => showA = false);
    await tester.pump();
    await tester.pump();
    expect(find.byType(DropletSurface), findsNothing);
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);

    setState(() => showA = true);
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'a'));

    setState(() => active = 'missing');
    await tester.pump();
    await tester.pump();
    expect(find.byType(DropletSurface), findsNothing);

    setState(() => showMissing = true);
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'missing'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('diagnoses duplicate target values and hides ambiguity', (
    tester,
  ) async {
    var duplicate = true;
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return DropletAnimatedLens<String>.follow(
              value: 'dup',
              material: _solid,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _target('dup', id: 'dup-one', width: 70),
                  _target('other', width: 90),
                  if (duplicate) _target('dup', id: 'dup-two', width: 80),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect(error.toString(), contains('unique'));
    expect(error.toString(), contains('dup'));
    expect(find.byType(DropletSurface), findsNothing);

    // The diagnostic is not repeated every frame while the duplicate remains.
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(DropletSurface), findsNothing);

    setState(() => duplicate = false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    _expectRect(_lensRect(tester), _targetRect(tester, 'dup-one'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reports a duplicate unselected value once and keeps following', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        DropletAnimatedLens<String>.follow(
          value: 'selected',
          material: _solid,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _target('selected', width: 100),
              _target('dup', id: 'dup-one', width: 60),
              _target('dup', id: 'dup-two', width: 70),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect(error.toString(), contains('dup'));
    _expectRect(_lensRect(tester), _targetRect(tester, 'selected'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('tracks horizontal scrolling and drag gestures', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 260,
          height: 60,
          child: DropletAnimatedLens<String>.follow(
            value: 'c',
            material: _solid,
            child: SingleChildScrollView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _target('a', width: 100),
                  _target('b', width: 100),
                  _target('c', width: 130),
                  _target('d', width: 100),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));

    controller.jumpTo(80);
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));

    await tester.drag(find.byType(SingleChildScrollView), const Offset(-35, 0));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(80));
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));
    expect(tester.binding.transientCallbackCount, 0);

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('tracks a keyed reorder inside a list without lens rebuilds', (
    tester,
  ) async {
    final key = GlobalKey<_ReorderHostState>();
    await tester.pumpWidget(
      _host(
        DropletAnimatedLens<String>.follow(
          value: 'b',
          material: _solid,
          child: _ReorderHost(key: key, reorderable: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initial = _targetRect(tester, 'reorder-b');
    _expectRect(_lensRect(tester), initial);

    key.currentState!.moveBFirst();
    await tester.pumpAndSettle();
    final moved = _targetRect(tester, 'reorder-b');
    expect(moved.left, lessThan(initial.left));
    _expectRect(_lensRect(tester), moved);
    expect(tester.binding.transientCallbackCount, 0);

    key.currentState!.reverse();
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'reorder-b'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('tracks a keyed reorder inside a flex row', (tester) async {
    final key = GlobalKey<_ReorderHostState>();
    await tester.pumpWidget(
      _host(
        DropletAnimatedLens<String>.follow(
          value: 'b',
          material: _solid,
          child: _ReorderHost(key: key, reorderable: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initial = _targetRect(tester, 'reorder-b');
    _expectRect(_lensRect(tester), initial);

    key.currentState!.moveBFirst();
    await tester.pumpAndSettle();
    final moved = _targetRect(tester, 'reorder-b');
    expect(moved.left, lessThan(initial.left));
    _expectRect(_lensRect(tester), moved);
  });

  testWidgets('tracks resize and text scaling', (tester) async {
    Widget scene(double width, double textScale) => _host(
      textScale: textScale,
      SizedBox(
        width: width,
        child: DropletAnimatedLens<String>.follow(
          value: 'b',
          material: _solid,
          child: Wrap(
            children: [
              _target('a', width: 100),
              _target('b', width: 115, height: null),
              _target('c', width: 90),
            ],
          ),
        ),
      ),
    );

    await tester.pumpWidget(scene(220, 1));
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'b'));
    final wide = _targetRect(tester, 'b');

    await tester.pumpWidget(scene(150, 1));
    await tester.pumpAndSettle();
    final narrow = _targetRect(tester, 'b');
    expect(narrow.top, isNot(closeTo(wide.top, 0.01)));
    _expectRect(_lensRect(tester), narrow);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(scene(150, 1.6));
    await tester.pumpAndSettle();
    final scaled = _targetRect(tester, 'b');
    expect(scaled.height, greaterThan(narrow.height));
    _expectRect(_lensRect(tester), scaled);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('tracks the selected target in RTL and direction changes', (
    tester,
  ) async {
    var direction = TextDirection.ltr;
    var active = 'a';
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return _host(
              DropletAnimatedLens<String>.follow(
                value: active,
                material: _solid,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _target('a', width: 60),
                    _target('b', width: 100),
                    _target('c', width: 80),
                  ],
                ),
              ),
              direction: direction,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ltrA = _targetRect(tester, 'a');
    _expectRect(_lensRect(tester), ltrA);

    setState(() => direction = TextDirection.rtl);
    await tester.pumpAndSettle();
    final rtlA = _targetRect(tester, 'a');
    expect(rtlA.left, greaterThan(ltrA.left + 100));
    _expectRect(_lensRect(tester), rtlA);

    setState(() => active = 'c');
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('rapid retargets settle on the latest value without idle ticks', (
    tester,
  ) async {
    var active = 'a';
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return DropletAnimatedLens<String>.follow(
              value: active,
              material: _solid,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _target('a', width: 70),
                  _target('b', width: 110),
                  _target('c', width: 90),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'a'));

    setState(() => active = 'b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    setState(() => active = 'c');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'c'));
    expect(tester.binding.transientCallbackCount, 0);
    final settled = _lensRect(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(_lensRect(tester), settled);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reduced motion, disabled motion and disabled tickers snap', (
    tester,
  ) async {
    var active = 'a';
    var reduced = false;
    var motion = DropletMotion.elastic;
    var tickerEnabled = true;
    late StateSetter setState;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            setState = set;
            return _host(
              DropletTheme(
                data: DropletThemeData(motion: motion),
                child: DropletAnimatedLens<String>.follow(
                  value: active,
                  material: _solid,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _target('a', width: 70),
                      _target('b', width: 110),
                    ],
                  ),
                ),
              ),
              reduced: reduced,
              tickerEnabled: tickerEnabled,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectRect(_lensRect(tester), _targetRect(tester, 'a'));

    setState(() {
      active = 'b';
      reduced = true;
    });
    await tester.pump();
    await tester.pump();
    _expectRect(_lensRect(tester), _targetRect(tester, 'b'));
    expect(tester.binding.transientCallbackCount, 0);

    setState(() {
      active = 'a';
      reduced = false;
      motion = DropletMotion.none;
    });
    await tester.pump();
    await tester.pump();
    _expectRect(_lensRect(tester), _targetRect(tester, 'a'));
    expect(tester.binding.transientCallbackCount, 0);

    setState(() {
      active = 'b';
      motion = DropletMotion.elastic;
      tickerEnabled = false;
    });
    await tester.pump();
    await tester.pump();
    _expectRect(_lensRect(tester), _targetRect(tester, 'b'));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('works with DropletActionTarget and tracks selection changes', (
    tester,
  ) async {
    var active = 'All';
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, set) {
            return DropletAnimatedLens<String>.follow(
              value: active,
              material: _solid,
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final tab in const ['All', 'Recent', 'Favorites'])
                    DropletLensTarget<String>(
                      key: ValueKey('tab-$tab'),
                      value: tab,
                      child: DropletActionTarget(
                        selected: active == tab,
                        onPressed: () => set(() => active = tab),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: Text(tab),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    _expectRect(
      _lensRect(tester),
      tester.getRect(find.byKey(const ValueKey('tab-All'))),
    );

    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    expect(active, 'Favorites');
    _expectRect(
      _lensRect(tester),
      tester.getRect(find.byKey(const ValueKey('tab-Favorites'))),
    );
    expect(tester.binding.transientCallbackCount, 0);
  });
}
