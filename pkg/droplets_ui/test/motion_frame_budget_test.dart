import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

// Deterministic widget-test budgets for the 0.2 motion surfaces. These count
// frames, dirty element rebuilds and quiet-window activity at fixed fake-clock
// intervals. They intentionally contain no wall-clock or hardware timing
// assertions.
const DropletMaterial _solid = DropletMaterial.solid(Color(0xFF607D8B));
const Duration _frame = Duration(milliseconds: 16);
const Duration _quietStep = Duration(seconds: 1);

int _linearFrameBudget(Duration duration) =>
    (duration.inMicroseconds / _frame.inMicroseconds).ceil() + 2;

final class _Settled {
  const _Settled({required this.pumps, required this.frames});

  final int pumps;
  final int frames;
}

final class _Idle {
  const _Idle({
    required this.frames,
    required this.rebuilds,
    required this.scheduledBefore,
    required this.transientBefore,
    required this.scheduledAfter,
    required this.transientAfter,
  });

  final int frames;
  final int rebuilds;
  final bool scheduledBefore;
  final int transientBefore;
  final bool scheduledAfter;
  final int transientAfter;
}

/// Counts real frames and dirty element rebuilds without touching production
/// code. Every measured interval is driven by a fixed fake-clock pump step.
final class _Probe {
  _Probe(this.tester) {
    _binding = tester.binding;
    _binding.addPersistentFrameCallback(_onFrame);
    _previousRebuild = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = _onRebuild;
    _active = true;
  }

  final WidgetTester tester;
  late final TestWidgetsFlutterBinding _binding;
  void Function(Element, bool)? _previousRebuild;
  bool _active = false;
  int _frames = 0;
  final Map<String, int> _rebuilds = <String, int>{};

  void _onFrame(Duration _) {
    if (_active) _frames++;
  }

  void _onRebuild(Element element, bool builtOnce) {
    if (!_active) return;
    final name = element.widget.runtimeType.toString();
    _rebuilds[name] = (_rebuilds[name] ?? 0) + 1;
  }

  int get frames => _frames;
  int get totalRebuilds =>
      _rebuilds.values.fold<int>(0, (sum, value) => sum + value);
  int rebuildsOf(String typeName) => _rebuilds[typeName] ?? 0;

  Map<String, int> get rebuilds => Map<String, int>.of(_rebuilds);

  void reset() {
    _frames = 0;
    _rebuilds.clear();
  }

  bool get busy =>
      _binding.hasScheduledFrame || _binding.transientCallbackCount > 0;

  Future<_Settled> settle({int maxFrames = 600}) async {
    final start = _frames;
    // Focus and async callbacks often schedule their rebuild in a microtask.
    // If nothing is scheduled yet, flush those microtasks without advancing
    // the fake clock or drawing a zero-duration frame; the loop below renders
    // only the frames that were actually requested.
    if (!busy) await tester.pump();
    var pumps = 0;
    while (busy) {
      if (pumps >= maxFrames) {
        fail(
          'Motion did not settle within $maxFrames deterministic pumps '
          '(scheduled=${_binding.hasScheduledFrame}, '
          'transient=${_binding.transientCallbackCount}).',
        );
      }
      await tester.pump(_frame);
      pumps++;
    }
    return _Settled(pumps: pumps, frames: _frames - start);
  }

  /// Advances fake time in [_quietStep] increments without scheduling anything.
  /// Any frame or rebuild observed here is ambient/idle activity.
  Future<_Idle> idle({Duration duration = const Duration(seconds: 2)}) async {
    final startFrames = _frames;
    final startRebuilds = totalRebuilds;
    final scheduledBefore = _binding.hasScheduledFrame;
    final transientBefore = _binding.transientCallbackCount;
    var elapsed = Duration.zero;
    while (elapsed < duration) {
      await tester.pump(_quietStep);
      elapsed += _quietStep;
    }
    return _Idle(
      frames: _frames - startFrames,
      rebuilds: totalRebuilds - startRebuilds,
      scheduledBefore: scheduledBefore,
      transientBefore: transientBefore,
      scheduledAfter: _binding.hasScheduledFrame,
      transientAfter: _binding.transientCallbackCount,
    );
  }

  void dispose() {
    _active = false;
    debugOnRebuildDirtyWidget = _previousRebuild;
  }
}

void _expectIdle(_Idle idle, String label, {int quietMs = 2000}) {
  expect(idle.scheduledBefore, isFalse, reason: '$label: scheduled at rest');
  expect(idle.transientBefore, 0, reason: '$label: transient at rest');
  expect(idle.frames, 0, reason: '$label: ambient frames in ${quietMs}ms');
  expect(idle.rebuilds, 0, reason: '$label: ambient rebuilds in ${quietMs}ms');
  expect(idle.scheduledAfter, isFalse, reason: '$label: scheduled after idle');
  expect(idle.transientAfter, 0, reason: '$label: transient after idle');
}

void _report(String name, Map<String, Object> values) {
  final parts = values.entries
      .map((entry) => '${entry.key}=${entry.value}')
      .join(' ');
  // ignore: avoid_print
  print('MOTION_BUDGET $name $parts');
}

Widget _plainHost(Widget child, {bool reduced = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(
      size: const Size(800, 600),
      devicePixelRatio: 1,
      disableAnimations: reduced,
    ),
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
      child: Center(child: child),
    ),
  ),
);

class _BuildProbe extends StatelessWidget {
  const _BuildProbe({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(label);
}

// ---------------------------------------------------------------------------
// AnimatedSwap
// ---------------------------------------------------------------------------

class _SwapHost extends StatefulWidget {
  const _SwapHost({super.key, required this.initialLabel});

  final String initialLabel;

  @override
  State<_SwapHost> createState() => _SwapHostState();
}

class _SwapHostState extends State<_SwapHost> {
  late String _label = widget.initialLabel;
  bool _reduced = false;
  bool _ticker = true;

  void swap(String label) => setState(() => _label = label);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletAnimatedSwap(
        duration: const Duration(milliseconds: 320),
        child: _BuildProbe(key: ValueKey<String>(_label), label: _label),
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// AnimatedCounter
// ---------------------------------------------------------------------------

class _CounterHost extends StatefulWidget {
  const _CounterHost({super.key, required this.initialValue});

  final num initialValue;

  @override
  State<_CounterHost> createState() => _CounterHostState();
}

class _CounterHostState extends State<_CounterHost> {
  late num _value = widget.initialValue;
  bool _reduced = false;
  bool _ticker = true;
  int ends = 0;

  void setValue(num value) => setState(() => _value = value);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletAnimatedCounter(
        value: _value,
        duration: const Duration(milliseconds: 700),
        style: const TextStyle(fontSize: 60, height: 1),
        onEnd: () => ends++,
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// AnimatedReveal
// ---------------------------------------------------------------------------

class _RevealHost extends StatefulWidget {
  const _RevealHost({super.key});

  @override
  State<_RevealHost> createState() => _RevealHostState();
}

class _RevealHostState extends State<_RevealHost> {
  bool _visible = false;
  bool _reduced = false;
  bool _ticker = true;
  bool _childSawTicker = false;

  void setVisible(bool value) => setState(() => _visible = value);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletAnimatedReveal(
        visible: _visible,
        maintainState: true,
        duration: const Duration(milliseconds: 280),
        child: Builder(
          builder: (context) {
            _childSawTicker = TickerMode.valuesOf(context).enabled;
            return const _BuildProbe(label: 'Body');
          },
        ),
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// AnimatedLens.follow
// ---------------------------------------------------------------------------

class _TravelProbe extends StatelessWidget {
  const _TravelProbe({required this.onBuild});

  final void Function(bool traveling) onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild(DropletAnimatedLens.isTravelingOf(context));
    return const SizedBox.shrink();
  }
}

class _LensHost extends StatefulWidget {
  const _LensHost({
    super.key,
    required this.scrollController,
    required this.onTravelBuild,
  });

  final ScrollController scrollController;
  final void Function(bool traveling) onTravelBuild;

  @override
  State<_LensHost> createState() => _LensHostState();
}

class _LensHostState extends State<_LensHost> {
  String _active = 'a';
  bool _reduced = false;
  bool _ticker = true;

  void setActive(String value) => setState(() => _active = value);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  Widget _target(String value, double width) => DropletLensTarget<String>(
    key: ValueKey<String>('target-$value'),
    value: value,
    child: SizedBox(
      width: width,
      height: 44,
      child: Center(child: _BuildProbe(label: value)),
    ),
  );

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: SizedBox(
        width: 280,
        height: 60,
        child: DropletAnimatedLens<String>.follow(
          value: _active,
          material: _solid,
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: widget.scrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _target('a', 100),
                    _target('b', 120),
                    _target('c', 100),
                  ],
                ),
              ),
              _TravelProbe(onBuild: widget.onTravelBuild),
            ],
          ),
        ),
      ),
    ),
    reduced: _reduced,
  );
}

Rect _lensRect(WidgetTester tester) =>
    tester.getRect(find.byType(DropletSurface));

Rect _targetRect(WidgetTester tester, String id) =>
    tester.getRect(find.byKey(ValueKey<String>('target-$id')));

void _expectSameRect(Rect actual, Rect expected, String label) {
  expect(actual.left, closeTo(expected.left, .02), reason: '$label left');
  expect(actual.top, closeTo(expected.top, .02), reason: '$label top');
  expect(actual.width, closeTo(expected.width, .02), reason: '$label width');
  expect(actual.height, closeTo(expected.height, .02), reason: '$label height');
}

// ---------------------------------------------------------------------------
// ActionButton
// ---------------------------------------------------------------------------

class _ActionHost extends StatefulWidget {
  const _ActionHost({
    super.key,
    required this.focusNode,
    required this.onPressed,
    required this.onCompleted,
  });

  final FocusNode focusNode;
  final Future<void> Function() onPressed;
  final VoidCallback onCompleted;

  @override
  State<_ActionHost> createState() => _ActionHostState();
}

class _ActionHostState extends State<_ActionHost> {
  int _resetKey = 0;
  bool _reduced = false;
  bool _ticker = true;

  void setResetKey(int value) => setState(() => _resetKey = value);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletActionButton(
        focusNode: widget.focusNode,
        resetKey: _resetKey,
        material: _solid,
        style: const DropletButtonStyle(
          fixedSize: WidgetStatePropertyAll<Size>(Size(220, 48)),
        ),
        onPressed: widget.onPressed,
        onCompleted: widget.onCompleted,
        child: const Text('Deploy'),
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// SlideToConfirm
// ---------------------------------------------------------------------------

class _SlideHost extends StatefulWidget {
  const _SlideHost({
    super.key,
    required this.onConfirm,
    this.hint = false,
    this.shimmer = false,
  });

  final Future<void> Function() onConfirm;
  final bool hint;
  final bool shimmer;

  @override
  State<_SlideHost> createState() => _SlideHostState();
}

class _SlideHostState extends State<_SlideHost> {
  bool _reduced = false;
  bool _ticker = true;

  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: SizedBox(
        width: 320,
        child: DropletSlideToConfirm(
          material: _solid,
          onConfirm: widget.onConfirm,
          hint: widget.hint,
          shimmer: widget.shimmer,
          child: const Text('Slide'),
        ),
      ),
    ),
    reduced: _reduced,
  );
}

const ValueKey<String> _thumbKey = ValueKey<String>('slide-confirm-thumb');

// ---------------------------------------------------------------------------
// Button
// ---------------------------------------------------------------------------

class _ButtonHost extends StatefulWidget {
  const _ButtonHost({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_ButtonHost> createState() => _ButtonHostState();
}

class _ButtonHostState extends State<_ButtonHost> {
  String _label = 'Save';
  bool _reduced = false;
  bool _ticker = true;

  void setLabel(String label) => setState(() => _label = label);
  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletButton(
        onPressed: widget.onPressed,
        material: _solid,
        child: Text(_label),
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// ButtonGroup focus
// ---------------------------------------------------------------------------

class _GroupHost extends StatefulWidget {
  const _GroupHost({
    super.key,
    required this.first,
    required this.second,
    required this.third,
    required this.calls,
  });

  final FocusNode first;
  final FocusNode second;
  final FocusNode third;
  final List<String> calls;

  @override
  State<_GroupHost> createState() => _GroupHostState();
}

class _GroupHostState extends State<_GroupHost> {
  bool _reduced = false;
  bool _ticker = true;

  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    TickerMode(
      enabled: _ticker,
      child: DropletButtonGroup(
        material: _solid,
        children: [
          DropletButtonGroupItem(
            focusNode: widget.first,
            reveal: 'One',
            onPressed: () => widget.calls.add('one'),
            child: const SizedBox(width: 48, height: 48),
          ),
          DropletButtonGroupItem(
            focusNode: widget.second,
            reveal: 'Two',
            onPressed: () => widget.calls.add('two'),
            child: const SizedBox(width: 48, height: 48),
          ),
          DropletButtonGroupItem(
            focusNode: widget.third,
            reveal: 'Three',
            onPressed: () => widget.calls.add('three'),
            child: const SizedBox(width: 48, height: 48),
          ),
        ],
      ),
    ),
    reduced: _reduced,
  );
}

// ---------------------------------------------------------------------------
// Carousel
// ---------------------------------------------------------------------------

class _CarouselHost extends StatefulWidget {
  const _CarouselHost({
    super.key,
    required this.onPageChanged,
    this.focusNode,
    this.autoplay = false,
  });

  final ValueChanged<int> onPageChanged;
  final FocusNode? focusNode;
  final bool autoplay;

  @override
  State<_CarouselHost> createState() => _CarouselHostState();
}

class _CarouselHostState extends State<_CarouselHost> {
  bool _reduced = false;
  bool _ticker = true;

  void setReduced(bool value) => setState(() => _reduced = value);
  void setTicker(bool value) => setState(() => _ticker = value);

  @override
  Widget build(BuildContext context) => _plainHost(
    DropletTheme(
      data: const DropletThemeData(material: _solid, buttonMaterial: _solid),
      child: TickerMode(
        enabled: _ticker,
        child: SizedBox(
          width: 280,
          height: 200,
          child: DropletCarousel.builder(
            itemCount: 4,
            autoplay: widget.autoplay,
            autoplayInterval: const Duration(seconds: 1),
            duration: const Duration(milliseconds: 200),
            onPageChanged: widget.onPageChanged,
            itemBuilder: (context, index) => Stack(
              children: [
                Center(
                  child: index == 0 && widget.focusNode != null
                      ? Focus(
                          focusNode: widget.focusNode,
                          child: Text('Page $index'),
                        )
                      : Text('Page $index'),
                ),
                const Positioned(
                  bottom: 4,
                  right: 4,
                  child: DropletCarouselNext(
                    motion: DropletMotion.none,
                    duration: Duration(milliseconds: 200),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    reduced: _reduced,
  );
}

void main() {
  testWidgets('AnimatedSwap interruption, TickerMode and reduced motion', (
    tester,
  ) async {
    final hostKey = GlobalKey<_SwapHostState>();
    await tester.pumpWidget(_SwapHost(key: hostKey, initialLabel: 'A'));
    await tester.pumpAndSettle();

    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    var idle = await probe.idle(duration: const Duration(seconds: 2));
    _expectIdle(idle, 'swap initial');

    // Normal single swap, measured after the triggering rebuild frame.
    probe.reset();
    hostKey.currentState!.swap('B');
    await tester.pump();
    probe.reset();
    final single = await probe.settle();
    expect(single.frames, greaterThan(0));
    expect(
      single.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
      reason: 'swap should take about one 320ms transition',
    );
    expect(probe.rebuildsOf('_SwapHost'), 0);
    expect(probe.rebuildsOf('DropletAnimatedSwap'), lessThanOrEqualTo(1));
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    final singleHostRebuilds = probe.rebuildsOf('_SwapHost');
    final singleSwapRebuilds = probe.rebuildsOf('DropletAnimatedSwap');
    final singleChildRebuilds = probe.rebuildsOf('_BuildProbe');
    expect(find.text('B'), findsOneWidget);
    expect(find.text('A'), findsNothing);
    idle = await probe.idle();
    _expectIdle(idle, 'swap settled');

    // Interruption: retarget while B is still in flight. The old outgoing
    // child must not leak and the new transition gets one bounded budget.
    hostKey.currentState!.swap('C');
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.swap('D');
    await tester.pump();
    probe.reset();
    final interrupted = await probe.settle();
    expect(interrupted.frames, greaterThan(0));
    expect(
      interrupted.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
      reason: 'interrupted swap should use one fresh transition budget',
    );
    expect(probe.rebuildsOf('_SwapHost'), 0);
    expect(probe.rebuildsOf('DropletAnimatedSwap'), lessThanOrEqualTo(1));
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    expect(find.text('D'), findsOneWidget);
    expect(find.text('C'), findsNothing);
    idle = await probe.idle();
    _expectIdle(idle, 'swap interrupted settled');

    // TickerMode off mid-flight must snap, not leave a pending ticker.
    hostKey.currentState!.swap('E');
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setTicker(false);
    final tickerOff = await probe.settle();
    expect(tickerOff.frames, lessThanOrEqualTo(3));
    expect(find.text('E'), findsOneWidget);
    expect(find.text('D'), findsNothing);
    idle = await probe.idle();
    _expectIdle(idle, 'swap TickerMode off');

    // While TickerMode is still off, another swap snaps on its update frame.
    probe.reset();
    hostKey.currentState!.swap('F');
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.text('F'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'swap TickerMode off update');

    // Re-enabling TickerMode restores normal animation.
    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.swap('G');
    await tester.pump();
    probe.reset();
    final resumed = await probe.settle();
    expect(resumed.frames, greaterThan(0));
    expect(
      resumed.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
    );
    expect(find.text('G'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'swap TickerMode resumed');

    // Reduced motion snaps with zero motion frames.
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.swap('H');
    await tester.pump();
    probe.reset();
    final reduced = await probe.settle();
    expect(reduced.frames, 0);
    expect(find.text('H'), findsOneWidget);
    expect(find.text('G'), findsNothing);
    idle = await probe.idle();
    _expectIdle(idle, 'swap reduced motion');

    hostKey.currentState!.setReduced(false);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.swap('I');
    await tester.pump();
    probe.reset();
    final afterReduced = await probe.settle();
    expect(afterReduced.frames, greaterThan(0));
    expect(
      afterReduced.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
    );

    _report('AnimatedSwap', <String, Object>{
      'singleFrames': single.frames,
      'singlePumps': single.pumps,
      'interruptFrames': interrupted.frames,
      'interruptPumps': interrupted.pumps,
      'tickerOffFrames': tickerOff.frames,
      'resumedFrames': resumed.frames,
      'reducedFrames': reduced.frames,
      'afterReducedFrames': afterReduced.frames,
      'motionHostRebuilds': singleHostRebuilds,
      'motionSwapRebuilds': singleSwapRebuilds,
      'motionChildRebuilds': singleChildRebuilds,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  // duration sets the single-step cadence. Budget for the longest drum,
  // 90ms per stagger and the 100 + 740ms landing, scaled to the test speed.
  int counterBudget(int steps, int columns) => _linearFrameBudget(
    Duration(
      milliseconds: ((steps * 130 + (columns - 1) * 90 + 840) * 700 / 970)
          .ceil(),
    ),
  );

  testWidgets('AnimatedCounter roll, interruption, TickerMode and reduced', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final hostKey = GlobalKey<_CounterHostState>();
      await tester.pumpWidget(_CounterHost(key: hostKey, initialValue: 128));
      await tester.pumpAndSettle();
      final probe = _Probe(tester);
      addTearDown(probe.dispose);
      var idle = await probe.idle();
      _expectIdle(idle, 'counter initial');

      probe.reset();
      hostKey.currentState!.setValue(230);
      await tester.pump();
      probe.reset();
      final roll = await probe.settle();
      expect(roll.frames, greaterThan(0));
      expect(roll.frames, lessThanOrEqualTo(counterBudget(2, 3)));
      expect(probe.rebuildsOf('_CounterHost'), 0);
      expect(probe.rebuildsOf('DropletAnimatedCounter'), 0);
      final rollHostRebuilds = probe.rebuildsOf('_CounterHost');
      final rollControlRebuilds = probe.rebuildsOf('DropletAnimatedCounter');
      expect(find.bySemanticsLabel('230'), findsOneWidget);
      expect(hostKey.currentState!.ends, 1);
      idle = await probe.idle();
      _expectIdle(idle, 'counter settled');

      // Retarget in the middle of the roll.
      hostKey.currentState!.setValue(999);
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(_frame);
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      probe.reset();
      hostKey.currentState!.setValue(7);
      await tester.pump();
      probe.reset();
      final interrupted = await probe.settle();
      expect(interrupted.frames, greaterThan(0));
      expect(interrupted.frames, lessThanOrEqualTo(counterBudget(10, 1)));
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(hostKey.currentState!.ends, 2);
      idle = await probe.idle();
      _expectIdle(idle, 'counter interrupted settled');

      // TickerMode off mid-roll snaps to the target value immediately.
      hostKey.currentState!.setValue(456);
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await tester.pump(_frame);
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      probe.reset();
      hostKey.currentState!.setTicker(false);
      final tickerOff = await probe.settle();
      expect(tickerOff.frames, lessThanOrEqualTo(3));
      expect(find.bySemanticsLabel('456'), findsOneWidget);
      idle = await probe.idle();
      _expectIdle(idle, 'counter TickerMode off');
      hostKey.currentState!.setTicker(true);
      await tester.pump();
      probe.reset();
      hostKey.currentState!.setValue(789);
      await tester.pump();
      probe.reset();
      final resumed = await probe.settle();
      expect(resumed.frames, greaterThan(0));
      expect(resumed.frames, lessThanOrEqualTo(counterBudget(3, 3)));
      expect(find.bySemanticsLabel('789'), findsOneWidget);
      idle = await probe.idle();
      _expectIdle(idle, 'counter TickerMode resumed');

      // Reduced motion snaps to 321 with no motion frames.
      hostKey.currentState!.setReduced(true);
      await tester.pump();
      probe.reset();
      hostKey.currentState!.setValue(321);
      await tester.pump();
      probe.reset();
      final reduced = await probe.settle();
      expect(reduced.frames, 0);
      expect(find.bySemanticsLabel('321'), findsOneWidget);
      idle = await probe.idle();
      _expectIdle(idle, 'counter reduced motion');

      _report('AnimatedCounter', <String, Object>{
        'rollFrames': roll.frames,
        'rollPumps': roll.pumps,
        'interruptFrames': interrupted.frames,
        'interruptPumps': interrupted.pumps,
        'tickerOffFrames': tickerOff.frames,
        'resumedFrames': resumed.frames,
        'reducedFrames': reduced.frames,
        'rollHostRebuilds': rollHostRebuilds,
        'rollControlRebuilds': rollControlRebuilds,
        'idleFrames': idle.frames,
        'idleRebuilds': idle.rebuilds,
      });
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('AnimatedReveal retarget, TickerMode and reduced motion', (
    tester,
  ) async {
    final hostKey = GlobalKey<_RevealHostState>();
    await tester.pumpWidget(_RevealHost(key: hostKey));
    await tester.pumpAndSettle();
    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    expect(hostKey.currentState!._childSawTicker, isFalse);
    expect(find.text('Body', skipOffstage: false), findsOneWidget);
    expect(find.text('Body'), findsNothing);
    var idle = await probe.idle();
    _expectIdle(idle, 'reveal initial hidden');

    // Reveal from zero to full.
    probe.reset();
    hostKey.currentState!.setVisible(true);
    await tester.pump();
    probe.reset();
    final reveal = await probe.settle();
    expect(reveal.frames, greaterThan(0));
    expect(
      reveal.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 280))),
    );
    expect(probe.rebuildsOf('_RevealHost'), 0);
    expect(probe.rebuildsOf('DropletAnimatedReveal'), 0);
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    final revealHostRebuilds = probe.rebuildsOf('_RevealHost');
    final revealControlRebuilds = probe.rebuildsOf('DropletAnimatedReveal');
    final revealChildRebuilds = probe.rebuildsOf('_BuildProbe');
    expect(hostKey.currentState!._childSawTicker, isTrue);
    expect(find.text('Body'), findsOneWidget);
    final visibleOffstage = tester.widget<Offstage>(
      find.descendant(
        of: find.byType(DropletAnimatedReveal),
        matching: find.byType(Offstage),
      ),
    );
    expect(visibleOffstage.offstage, isFalse);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal settled visible');

    // Collapse, interrupt mid-way by revealing again.
    hostKey.currentState!.setVisible(false);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setVisible(true);
    await tester.pump();
    probe.reset();
    final retarget = await probe.settle();
    expect(retarget.frames, greaterThan(0));
    expect(
      retarget.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 280))),
    );
    expect(find.text('Body'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal retarget settled');

    // Full collapse: hidden child stays mounted but TickerMode is off.
    probe.reset();
    hostKey.currentState!.setVisible(false);
    await tester.pump();
    probe.reset();
    final collapse = await probe.settle();
    expect(collapse.frames, greaterThan(0));
    expect(
      collapse.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 280))),
    );
    expect(hostKey.currentState!._childSawTicker, isFalse);
    expect(find.text('Body'), findsNothing);
    expect(find.text('Body', skipOffstage: false), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal collapsed hidden');

    // TickerMode off mid-reveal snaps fully open with no pending ticker.
    hostKey.currentState!.setVisible(true);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setTicker(false);
    final tickerOff = await probe.settle();
    expect(tickerOff.frames, lessThanOrEqualTo(3));
    expect(find.text('Body'), findsOneWidget);
    final tickerOffstage = tester.widget<Offstage>(
      find.descendant(
        of: find.byType(DropletAnimatedReveal),
        matching: find.byType(Offstage),
      ),
    );
    expect(tickerOffstage.offstage, isFalse);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal TickerMode off');

    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.setVisible(false);
    await tester.pump();
    probe.reset();
    final resumed = await probe.settle();
    expect(resumed.frames, greaterThan(0));
    idle = await probe.idle();
    _expectIdle(idle, 'reveal TickerMode resumed');

    // Reduced motion snaps both directions.
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.setVisible(true);
    await tester.pump();
    probe.reset();
    final reduced = await probe.settle();
    expect(reduced.frames, lessThanOrEqualTo(1));
    expect(find.text('Body'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal reduced visible');
    probe.reset();
    hostKey.currentState!.setVisible(false);
    await tester.pump();
    final reducedHide = await probe.settle();
    expect(reducedHide.frames, lessThanOrEqualTo(1));
    expect(find.text('Body', skipOffstage: false), findsOneWidget);
    expect(find.text('Body'), findsNothing);
    idle = await probe.idle();
    _expectIdle(idle, 'reveal reduced hidden');

    _report('AnimatedReveal', <String, Object>{
      'revealFrames': reveal.frames,
      'revealPumps': reveal.pumps,
      'retargetFrames': retarget.frames,
      'collapseFrames': collapse.frames,
      'tickerOffFrames': tickerOff.frames,
      'resumedFrames': resumed.frames,
      'reducedFrames': reduced.frames,
      'reducedHideFrames': reducedHide.frames,
      'revealHostRebuilds': revealHostRebuilds,
      'revealControlRebuilds': revealControlRebuilds,
      'revealChildRebuilds': revealChildRebuilds,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets('AnimatedLens follow: spring, scroll, interruption and policy', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final travelLog = <bool>[];
    var travelBuilds = 0;
    final hostKey = GlobalKey<_LensHostState>();
    await tester.pumpWidget(
      _LensHost(
        key: hostKey,
        scrollController: scroll,
        onTravelBuild: (traveling) {
          travelBuilds++;
          travelLog.add(traveling);
        },
      ),
    );
    await tester.pumpAndSettle();
    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    _expectSameRect(
      _lensRect(tester),
      _targetRect(tester, 'a'),
      'lens initial',
    );
    var idle = await probe.idle();
    _expectIdle(idle, 'lens initial');

    // Selection travel: child targets and host do not rebuild per frame.
    travelBuilds = 0;
    travelLog.clear();
    probe.reset();
    hostKey.currentState!.setActive('c');
    await tester.pump();
    probe.reset();
    final travel = await probe.settle();
    expect(travel.frames, greaterThan(0));
    expect(travel.frames, lessThanOrEqualTo(120));
    expect(probe.rebuildsOf('_LensHost'), 0);
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    expect(probe.rebuildsOf('DropletLensTarget<String>'), 0);
    final travelHostRebuilds = probe.rebuildsOf('_LensHost');
    final travelChildRebuilds = probe.rebuildsOf('_BuildProbe');
    expect(travelBuilds, greaterThan(0));
    expect(travelBuilds, lessThan(travel.frames));
    expect(travelLog, [false, true, false]);
    final firstTravelBuilds = travelBuilds;
    final firstTravelSequence = travelLog
        .map((value) => value ? 't' : 'f')
        .join();
    _expectSameRect(_lensRect(tester), _targetRect(tester, 'c'), 'lens c');
    idle = await probe.idle();
    _expectIdle(idle, 'lens settled c');

    // Interruption mid-flight to another target.
    travelBuilds = 0;
    hostKey.currentState!.setActive('a');
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setActive('b');
    await tester.pump();
    probe.reset();
    final interrupted = await probe.settle();
    expect(interrupted.frames, greaterThan(0));
    expect(interrupted.frames, lessThanOrEqualTo(120));
    expect(probe.rebuildsOf('_LensHost'), 0);
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    expect(travelBuilds, lessThanOrEqualTo(8));
    final interruptTravelBuilds = travelBuilds;
    _expectSameRect(_lensRect(tester), _targetRect(tester, 'b'), 'lens b');
    idle = await probe.idle();
    _expectIdle(idle, 'lens interrupted settled');

    // Scroll the target under a fixed selected value. Target subtrees stay
    // intact and the lens follows to the moved bounds.
    probe.reset();
    scroll.jumpTo(60);
    final scrolled = await probe.settle();
    expect(scrolled.frames, greaterThan(0));
    expect(scrolled.frames, lessThanOrEqualTo(120));
    expect(probe.rebuildsOf('_BuildProbe'), 0);
    _expectSameRect(
      _lensRect(tester),
      _targetRect(tester, 'b'),
      'lens scrolled',
    );
    idle = await probe.idle();
    _expectIdle(idle, 'lens scrolled settled');

    // TickerMode off mid-flight snaps to the selected target and stops.
    hostKey.currentState!.setActive('a');
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setTicker(false);
    final tickerOff = await probe.settle();
    expect(tickerOff.frames, lessThanOrEqualTo(3));
    _expectSameRect(
      _lensRect(tester),
      _targetRect(tester, 'a'),
      'lens ticker off',
    );
    idle = await probe.idle();
    _expectIdle(idle, 'lens TickerMode off');

    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.setActive('c');
    await tester.pump();
    probe.reset();
    final resumed = await probe.settle();
    expect(resumed.frames, greaterThan(0));
    expect(resumed.frames, lessThanOrEqualTo(120));
    _expectSameRect(
      _lensRect(tester),
      _targetRect(tester, 'c'),
      'lens resumed',
    );
    idle = await probe.idle();
    _expectIdle(idle, 'lens TickerMode resumed');

    // Reduced motion snaps selection travel with zero motion frames.
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    hostKey.currentState!.setActive('b');
    await tester.pump();
    probe.reset();
    final reduced = await probe.settle();
    expect(reduced.frames, lessThanOrEqualTo(1));
    _expectSameRect(
      _lensRect(tester),
      _targetRect(tester, 'b'),
      'lens reduced',
    );
    idle = await probe.idle();
    _expectIdle(idle, 'lens reduced motion');

    _report('AnimatedLensFollow', <String, Object>{
      'travelFrames': travel.frames,
      'travelPumps': travel.pumps,
      'travelDependentBuilds': firstTravelBuilds,
      'travelSequence': firstTravelSequence,
      'travelHostRebuilds': travelHostRebuilds,
      'travelChildRebuilds': travelChildRebuilds,
      'interruptFrames': interrupted.frames,
      'interruptDependentBuilds': interruptTravelBuilds,
      'scrollFrames': scrolled.frames,
      'tickerOffFrames': tickerOff.frames,
      'resumedFrames': resumed.frames,
      'reducedFrames': reduced.frames,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets('ActionButton focus, pending spinner, reset and motion policy', (
    tester,
  ) async {
    final focus = FocusNode(debugLabel: 'action');
    addTearDown(focus.dispose);
    var pending = Completer<void>();
    var calls = 0;
    var completed = 0;
    final hostKey = GlobalKey<_ActionHostState>();
    await tester.pumpWidget(
      _ActionHost(
        key: hostKey,
        focusNode: focus,
        onPressed: () {
          calls++;
          return pending.future;
        },
        onCompleted: () => completed++,
      ),
    );
    await tester.pumpAndSettle();
    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    var idle = await probe.idle();
    _expectIdle(idle, 'action initial');

    // Focus styling updates in one frame without waking an idle ticker.
    probe.reset();
    focus.requestFocus();
    final focusFrames = await probe.settle();
    expect(focusFrames.frames, lessThanOrEqualTo(2));
    expect(focus.hasFocus, isTrue);
    expect(probe.rebuildsOf('_ActionHost'), 0);
    idle = await probe.idle();
    _expectIdle(idle, 'action focused');

    // Pending action: the indeterminate spinner is expected to animate every
    // frame while enabled; the control itself must not rebuild per tick.
    probe.reset();
    await tester.tap(find.text('Deploy'));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Working…'), findsOneWidget);
    // Let the lock/focus-loss rebuild finish, then measure steady pending.
    for (var i = 0; i < 2; i++) {
      await tester.pump(_frame);
    }
    probe.reset();
    for (var i = 0; i < 24; i++) {
      await tester.pump(_frame);
    }
    final pendingFrames = probe.frames;
    expect(pendingFrames, 24, reason: 'spinner frames while pending');
    expect(probe.rebuildsOf('_ActionHost'), 0);
    expect(probe.rebuildsOf('DropletActionButton'), 0);
    final pendingHostRebuilds = probe.rebuildsOf('_ActionHost');
    final pendingControlRebuilds = probe.rebuildsOf('DropletActionButton');
    expect(find.text('Working…'), findsOneWidget);
    expect(completed, 0);

    // Disabling TickerMode silences the pending spinner completely.
    probe.reset();
    hostKey.currentState!.setTicker(false);
    final pendingTickerOff = await probe.settle();
    expect(pendingTickerOff.frames, lessThanOrEqualTo(3));
    idle = await probe.idle();
    _expectIdle(idle, 'action pending TickerMode off');

    // Re-enable: spinner resumes, then completion enters the success pulse.
    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    for (var i = 0; i < 8; i++) {
      await tester.pump(_frame);
    }
    final resumedPendingFrames = probe.frames;
    expect(resumedPendingFrames, 8);
    pending.complete();
    await tester.pump();
    probe.reset();
    final success = await probe.settle();
    expect(completed, 1);
    expect(find.text('Done'), findsOneWidget);
    expect(success.frames, greaterThan(0));
    expect(success.frames, lessThanOrEqualTo(220));
    expect(probe.rebuildsOf('_ActionHost'), 0);
    idle = await probe.idle();
    _expectIdle(idle, 'action success settled');

    // Reset interrupts the settled completed state back to idle affordance.
    probe.reset();
    hostKey.currentState!.setResetKey(1);
    await tester.pump();
    probe.reset();
    final reset = await probe.settle();
    expect(reset.frames, greaterThan(0));
    expect(reset.frames, lessThanOrEqualTo(220));
    expect(find.text('Deploy'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'action reset settled');

    // Reduced motion: pending has zero idle animation frames and completion
    // still reports success without a trailing pulse.
    pending = Completer<void>();
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    await tester.tap(find.text('Deploy'));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('Working…'), findsOneWidget);
    final reducedPending = await probe.settle();
    // The static pending glyph has no spinner, but DropletContentSwap still
    // runs its shortened 150ms reduced-motion label/icon fade.
    expect(
      reducedPending.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 150))),
    );
    idle = await probe.idle();
    _expectIdle(idle, 'action reduced pending');
    pending.complete();
    await tester.pump();
    final reducedComplete = await probe.settle();
    expect(
      reducedComplete.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 150))),
    );
    expect(completed, 2);
    expect(find.text('Done'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'action reduced complete');

    _report('ActionButton', <String, Object>{
      'focusFrames': focusFrames.frames,
      'pendingSpinnerFrames': pendingFrames,
      'pendingSpinnerWindow': 24,
      'pendingHostRebuilds': pendingHostRebuilds,
      'pendingControlRebuilds': pendingControlRebuilds,
      'pendingTickerOffFrames': pendingTickerOff.frames,
      'resumedPendingFrames': resumedPendingFrames,
      'successFrames': success.frames,
      'successPumps': success.pumps,
      'resetFrames': reset.frames,
      'reducedPendingFrames': reducedPending.frames,
      'reducedCompleteFrames': reducedComplete.frames,
      'reducedSwapBudget': _linearFrameBudget(
        const Duration(milliseconds: 150),
      ),
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets(
    'SlideToConfirm drag/cancel, interruption, TickerMode and reduced',
    (tester) async {
      var confirms = 0;
      final hostKey = GlobalKey<_SlideHostState>();
      await tester.pumpWidget(
        _SlideHost(
          key: hostKey,
          onConfirm: () async {
            confirms++;
          },
        ),
      );
      await tester.pumpAndSettle();
      final probe = _Probe(tester);
      addTearDown(probe.dispose);
      final thumb = find.byKey(_thumbKey);
      final start = tester.getCenter(thumb);
      var idle = await probe.idle();
      _expectIdle(idle, 'slide initial');

      // Drag and cancel: the return spring is bounded and settles at rest.
      probe.reset();
      final drag = await tester.startGesture(start);
      await drag.moveBy(const Offset(120, 0));
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump(_frame);
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      probe.reset();
      await drag.cancel();
      await tester.pump();
      probe.reset();
      final cancel = await probe.settle();
      expect(cancel.frames, greaterThan(0));
      expect(cancel.frames, lessThanOrEqualTo(140));
      expect(probe.rebuildsOf('_SlideHost'), 0);
      expect(probe.rebuildsOf('DropletSlideToConfirm'), 0);
      final cancelHostRebuilds = probe.rebuildsOf('_SlideHost');
      final cancelControlRebuilds = probe.rebuildsOf('DropletSlideToConfirm');
      expect(confirms, 0);
      expect(tester.getCenter(thumb).dx, closeTo(start.dx, .5));
      idle = await probe.idle();
      _expectIdle(idle, 'slide cancel settled');

      // Interruption: start a second drag while the first is still returning.
      final first = await tester.startGesture(start);
      await first.moveBy(const Offset(140, 0));
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump(_frame);
      }
      await first.cancel();
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(_frame);
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      final movingThumb = tester.getCenter(thumb);
      final second = await tester.startGesture(movingThumb);
      await second.moveBy(const Offset(70, 0));
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.pump(_frame);
      }
      probe.reset();
      await second.cancel();
      await tester.pump();
      probe.reset();
      final interrupted = await probe.settle();
      expect(interrupted.frames, greaterThan(0));
      expect(interrupted.frames, lessThanOrEqualTo(180));
      expect(probe.rebuildsOf('_SlideHost'), 0);
      expect(confirms, 0);
      expect(tester.getCenter(thumb).dx, closeTo(start.dx, .5));
      idle = await probe.idle();
      _expectIdle(idle, 'slide interrupted settled');

      // TickerMode off mid-return must stop scheduling immediately; re-enabling
      // resumes and lands at rest.
      final third = await tester.startGesture(start);
      await third.moveBy(const Offset(120, 0));
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump(_frame);
      }
      await third.cancel();
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump(_frame);
      }
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      probe.reset();
      hostKey.currentState!.setTicker(false);
      final tickerOff = await probe.settle();
      expect(tickerOff.frames, lessThanOrEqualTo(3));
      idle = await probe.idle();
      _expectIdle(idle, 'slide TickerMode off');
      hostKey.currentState!.setTicker(true);
      final resumed = await probe.settle();
      expect(resumed.frames, lessThanOrEqualTo(40));
      expect(tester.getCenter(thumb).dx, closeTo(start.dx, .5));
      idle = await probe.idle();
      _expectIdle(idle, 'slide TickerMode resumed settled');

      // Reduced motion drags and cancels with zero motion frames.
      hostKey.currentState!.setReduced(true);
      await tester.pump();
      probe.reset();
      final reducedDrag = await tester.startGesture(start);
      await reducedDrag.moveBy(const Offset(120, 0));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await reducedDrag.cancel();
      await tester.pump();
      probe.reset();
      final reduced = await probe.settle();
      expect(reduced.frames, 0);
      expect(tester.getCenter(thumb).dx, closeTo(start.dx, .5));
      expect(confirms, 0);
      idle = await probe.idle();
      _expectIdle(idle, 'slide reduced motion');

      _report('SlideToConfirm', <String, Object>{
        'cancelFrames': cancel.frames,
        'cancelPumps': cancel.pumps,
        'interruptFrames': interrupted.frames,
        'interruptPumps': interrupted.pumps,
        'tickerOffFrames': tickerOff.frames,
        'resumedFrames': resumed.frames,
        'reducedFrames': reduced.frames,
        'cancelHostRebuilds': cancelHostRebuilds,
        'cancelControlRebuilds': cancelControlRebuilds,
        'idleFrames': idle.frames,
        'idleRebuilds': idle.rebuilds,
      });
    },
  );

  testWidgets(
    'SlideToConfirm hint timer respects TickerMode, interaction, reduced',
    (tester) async {
      Future<void> noop() async {}
      final probe = _Probe(tester);
      addTearDown(probe.dispose);

      // TickerMode off: the repeated 4.2s hint cues must not schedule
      // frames even after crossing two full intervals.
      final offKey = GlobalKey<_SlideHostState>();
      await tester.pumpWidget(
        _SlideHost(key: offKey, onConfirm: noop, hint: true, shimmer: true),
      );
      offKey.currentState!.setTicker(false);
      await tester.pump();
      final offSettle = await probe.settle();
      expect(offSettle.frames, lessThanOrEqualTo(3));
      probe.reset();
      var idle = await probe.idle(duration: const Duration(seconds: 9));
      _expectIdle(idle, 'slide hint TickerMode off', quietMs: 9000);

      // Hint-only timing (shimmer: false isolates the 4.2s hint timer from
      // the continuous 2.0s decorative shimmer animation):
      // Normal motion: upstream HINT_EVERY = 4200 ms from mount — strictly no
      // cue before 4200 ms (including the 2720 ms resting survey), then the
      // cue fires at 4200 ms, and interaction cancels subsequent cues.
      final onKey = GlobalKey<_SlideHostState>();
      await tester.pumpWidget(
        _SlideHost(key: onKey, onConfirm: noop, hint: true, shimmer: false),
      );
      await tester.pump();
      probe.reset();
      idle = await probe.idle(duration: const Duration(seconds: 4));
      _expectIdle(idle, 'slide hint pre-cue', quietMs: 4000);
      await tester.pump(const Duration(milliseconds: 199));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      probe.reset();
      await tester.pump(const Duration(milliseconds: 1));
      await probe.settle(maxFrames: 300);
      final hintFrames = probe.frames;
      expect(hintFrames, greaterThan(0));
      expect(hintFrames, lessThanOrEqualTo(220));
      final thumb = find.byKey(_thumbKey);
      await tester.tapAt(tester.getCenter(thumb));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await probe.settle();
      probe.reset();
      idle = await probe.idle(duration: const Duration(seconds: 6));
      _expectIdle(idle, 'slide hint cancelled by interaction', quietMs: 6000);

      // Reduced motion never schedules the hint timers.
      final reducedKey = GlobalKey<_SlideHostState>();
      await tester.pumpWidget(
        _SlideHost(key: reducedKey, onConfirm: noop, hint: true, shimmer: true),
      );
      reducedKey.currentState!.setReduced(true);
      await tester.pump();
      final reducedSettle = await probe.settle();
      expect(reducedSettle.frames, lessThanOrEqualTo(3));
      probe.reset();
      idle = await probe.idle(duration: const Duration(seconds: 9));
      _expectIdle(idle, 'slide hint reduced', quietMs: 9000);

      _report('SlideToConfirmHint', <String, Object>{
        'tickerOffFrames': 0,
        'preCueFrames': 0,
        'firstCueFrames': hintFrames,
        'afterInteractionFrames': 0,
        'reducedFrames': 0,
        'idleFrames': idle.frames,
        'idleRebuilds': idle.rebuilds,
      });
    },
  );

  testWidgets('DropletButton press hold, pull release, label swap and policy', (
    tester,
  ) async {
    var presses = 0;
    final hostKey = GlobalKey<_ButtonHostState>();
    await tester.pumpWidget(
      _ButtonHost(key: hostKey, onPressed: () => presses++),
    );
    await tester.pumpAndSettle();
    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    final target = find.byType(DropletActionTarget);
    var idle = await probe.idle();
    _expectIdle(idle, 'button initial');

    // Held press spring reaches rest and then stops ticking while still held.
    probe.reset();
    final held = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    final press = await probe.settle();
    expect(press.frames, greaterThan(0));
    expect(press.frames, lessThanOrEqualTo(180));
    expect(probe.rebuildsOf('_ButtonHost'), 0);
    expect(probe.rebuildsOf('DropletButton'), 0);
    expect(presses, 0);
    idle = await probe.idle();
    _expectIdle(idle, 'button held press settled');

    // Release springs back to rest and the native callback fires once.
    probe.reset();
    await held.up();
    await tester.pump();
    probe.reset();
    final release = await probe.settle();
    expect(release.frames, greaterThan(0));
    expect(release.frames, lessThanOrEqualTo(180));
    expect(presses, 1);
    expect(probe.rebuildsOf('_ButtonHost'), 0);
    idle = await probe.idle();
    _expectIdle(idle, 'button release settled');

    // Press, pull, release: interrupted pull returns without ambient frames.
    final pull = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(_frame);
    }
    await pull.moveBy(const Offset(18, 0));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    await pull.up();
    await tester.pump();
    probe.reset();
    final pulled = await probe.settle();
    expect(pulled.frames, greaterThan(0));
    expect(pulled.frames, lessThanOrEqualTo(180));
    idle = await probe.idle();
    _expectIdle(idle, 'button pull release settled');

    // Label change is paint-only: no host/button rebuilds during the motion.
    probe.reset();
    hostKey.currentState!.setLabel('Done');
    await tester.pump();
    probe.reset();
    final swap = await probe.settle();
    expect(swap.frames, greaterThan(0));
    expect(
      swap.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 430))),
    );
    expect(probe.totalRebuilds, 0);
    final labelSwapRebuilds = probe.totalRebuilds;
    expect(find.text('Done'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'button label swap settled');

    // Reduced motion: press and release snap without idling.
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    final beforeReduced = presses;
    final reducedPress = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    final reducedDown = await probe.settle();
    expect(reducedDown.frames, lessThanOrEqualTo(2));
    await reducedPress.up();
    await tester.pump();
    final reducedUp = await probe.settle();
    expect(reducedUp.frames, lessThanOrEqualTo(2));
    expect(presses, beforeReduced + 1);
    idle = await probe.idle();
    _expectIdle(idle, 'button reduced motion settled');

    // TickerMode off: presses schedule no frames; re-enabling settles.
    hostKey.currentState!.setReduced(false);
    await tester.pump();
    await probe.settle();
    hostKey.currentState!.setTicker(false);
    await tester.pump();
    await probe.settle();
    probe.reset();
    final beforeMuted = presses;
    final mutedPress = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    idle = await probe.idle();
    _expectIdle(idle, 'button TickerMode off press');
    await mutedPress.up();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    expect(presses, beforeMuted + 1);
    idle = await probe.idle();
    _expectIdle(idle, 'button TickerMode off release');
    hostKey.currentState!.setTicker(true);
    final afterTicker = await probe.settle();
    // The visibility update itself can build once. No hidden press may replay.
    expect(afterTicker.frames, lessThanOrEqualTo(1));
    idle = await probe.idle();
    _expectIdle(idle, 'button TickerMode restored settled');

    _report('DropletButton', <String, Object>{
      'pressFrames': press.frames,
      'pressPumps': press.pumps,
      'releaseFrames': release.frames,
      'pullFrames': pulled.frames,
      'labelSwapFrames': swap.frames,
      'labelSwapRebuilds': labelSwapRebuilds,
      'reducedDownFrames': reducedDown.frames,
      'reducedUpFrames': reducedUp.frames,
      'afterTickerFrames': afterTicker.frames,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets('ButtonGroup focus reveal retarget, TickerMode and reduced', (
    tester,
  ) async {
    final previousStrategy = FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy = previousStrategy,
    );
    final first = FocusNode(debugLabel: 'first');
    final second = FocusNode(debugLabel: 'second');
    final third = FocusNode(debugLabel: 'third');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    addTearDown(third.dispose);
    final calls = <String>[];
    final hostKey = GlobalKey<_GroupHostState>();
    await tester.pumpWidget(
      _GroupHost(
        key: hostKey,
        first: first,
        second: second,
        third: third,
        calls: calls,
      ),
    );
    await tester.pumpAndSettle();
    final probe = _Probe(tester);
    addTearDown(probe.dispose);
    var idle = await probe.idle();
    _expectIdle(idle, 'group initial');

    // First focus reveals the label with a bounded tween.
    probe.reset();
    first.requestFocus();
    await tester.pump();
    await tester.pump();
    probe.reset();
    final reveal = await probe.settle();
    expect(reveal.frames, greaterThan(0));
    expect(
      reveal.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
    );
    expect(probe.rebuildsOf('_GroupHost'), 0);
    expect(probe.rebuildsOf('DropletButtonGroup'), 0);
    expect(probe.rebuildsOf('DropletButtonGroupItem'), 0);
    final revealHostRebuilds = probe.rebuildsOf('_GroupHost');
    final revealGroupRebuilds = probe.rebuildsOf('DropletButtonGroup');
    final revealItemRebuilds = probe.rebuildsOf('DropletButtonGroupItem');
    expect(first.hasFocus, isTrue);
    expect(find.text('One'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'group first reveal settled');

    // Arrow navigation interrupts the previous reveal without rebuilding the
    // group shell; only the two affected items transition.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump();
    probe.reset();
    final retarget = await probe.settle();
    expect(retarget.frames, greaterThan(0));
    expect(retarget.frames, lessThanOrEqualTo(36));
    expect(probe.rebuildsOf('_GroupHost'), 0);
    expect(probe.rebuildsOf('DropletButtonGroup'), 0);
    expect(probe.rebuildsOf('DropletButtonGroupItem'), 0);
    expect(third.hasFocus, isTrue);
    expect(second.hasFocus, isFalse);
    expect(find.text('Three'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'group retarget settled');

    // TickerMode off mid-reveal snaps to the static focus state.
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(_frame);
    }
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    probe.reset();
    hostKey.currentState!.setTicker(false);
    final tickerOff = await probe.settle();
    expect(tickerOff.frames, lessThanOrEqualTo(3));
    expect(first.hasFocus, isTrue);
    expect(find.text('One'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'group TickerMode off');

    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump();
    probe.reset();
    final resumed = await probe.settle();
    expect(resumed.frames, greaterThan(0));
    expect(
      resumed.frames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 320))),
    );
    expect(second.hasFocus, isTrue);
    idle = await probe.idle();
    _expectIdle(idle, 'group TickerMode resumed');

    // Reduced motion switches focus with zero motion frames.
    hostKey.currentState!.setReduced(true);
    await tester.pump();
    probe.reset();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    await tester.pump();
    probe.reset();
    final reduced = await probe.settle();
    expect(reduced.frames, 0);
    expect(third.hasFocus, isTrue);
    expect(find.text('Three'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'group reduced motion');

    _report('ButtonGroupFocus', <String, Object>{
      'revealFrames': reveal.frames,
      'revealPumps': reveal.pumps,
      'retargetFrames': retarget.frames,
      'tickerOffFrames': tickerOff.frames,
      'resumedFrames': resumed.frames,
      'reducedFrames': reduced.frames,
      'revealHostRebuilds': revealHostRebuilds,
      'revealGroupRebuilds': revealGroupRebuilds,
      'revealItemRebuilds': revealItemRebuilds,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets('Carousel autoplay: focus/TickerMode pause and reduced motion', (
    tester,
  ) async {
    final probe = _Probe(tester);
    addTearDown(probe.dispose);

    final changed = <int>[];
    final focus = FocusNode(debugLabel: 'carousel-page');
    addTearDown(focus.dispose);
    final hostKey = GlobalKey<_CarouselHostState>();
    await tester.pumpWidget(
      _CarouselHost(
        key: hostKey,
        autoplay: true,
        focusNode: focus,
        onPageChanged: changed.add,
      ),
    );
    await tester.pump();
    probe.reset();
    focus.requestFocus();
    final focusSettle = await probe.settle();
    expect(focusSettle.frames, lessThanOrEqualTo(2));
    expect(focus.hasFocus, isTrue);
    var idle = await probe.idle(duration: const Duration(seconds: 3));
    _expectIdle(idle, 'carousel focus pause', quietMs: 3000);
    expect(changed, isEmpty);

    // Focus leaves: the countdown restarts and one page transition fits the
    // 200ms animation budget.
    focus.unfocus();
    await probe.settle();
    probe.reset();
    await tester.pump(const Duration(seconds: 1));
    final settledAutoplay = await probe.settle();
    final autoplayFrames = probe.frames;
    expect(autoplayFrames, greaterThan(0));
    expect(
      autoplayFrames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 200))),
    );
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    expect(settledAutoplay.pumps, greaterThan(0));

    // TickerMode off cancels the next countdown without frames.
    probe.reset();
    hostKey.currentState!.setTicker(false);
    await tester.pump();
    probe.reset();
    idle = await probe.idle(duration: const Duration(seconds: 3));
    _expectIdle(idle, 'carousel TickerMode off', quietMs: 3000);
    expect(changed, [1]);

    hostKey.currentState!.setTicker(true);
    await tester.pump();
    probe.reset();
    await tester.pump(const Duration(seconds: 1));
    await probe.settle();
    final resumedFrames = probe.frames;
    expect(resumedFrames, greaterThan(0));
    expect(
      resumedFrames,
      lessThanOrEqualTo(_linearFrameBudget(const Duration(milliseconds: 200))),
    );
    expect(changed, [1, 2]);
    expect(find.text('Page 2'), findsOneWidget);
    hostKey.currentState!.setTicker(false);
    await tester.pump();
    idle = await probe.idle();
    _expectIdle(idle, 'carousel resumed paused');

    // Reduced motion suppresses autoplay and jumps Next with no transition.
    final reducedChanged = <int>[];
    final reducedKey = GlobalKey<_CarouselHostState>();
    await tester.pumpWidget(
      _CarouselHost(
        key: reducedKey,
        autoplay: true,
        onPageChanged: reducedChanged.add,
      ),
    );
    reducedKey.currentState!.setReduced(true);
    await tester.pump();
    await probe.settle();
    probe.reset();
    idle = await probe.idle(duration: const Duration(seconds: 3));
    _expectIdle(idle, 'carousel reduced autoplay', quietMs: 3000);
    expect(reducedChanged, isEmpty);
    probe.reset();
    await tester.tap(find.text('›').hitTestable());
    await tester.pump();
    final reducedJump = await probe.settle();
    expect(reducedJump.frames, lessThanOrEqualTo(4));
    expect(reducedChanged, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    idle = await probe.idle();
    _expectIdle(idle, 'carousel reduced settled');

    _report('CarouselAutoplay', <String, Object>{
      'focusFrames': focusSettle.frames,
      'focusPausedFrames': 0,
      'autoplayFrames': autoplayFrames,
      'tickerOffFrames': 0,
      'resumedFrames': resumedFrames,
      'reducedFrames': 0,
      'reducedJumpFrames': reducedJump.frames,
      'idleFrames': idle.frames,
      'idleRebuilds': idle.rebuilds,
    });
  });

  testWidgets(
    'Carousel page drag settles within a deterministic frame budget',
    (tester) async {
      final changed = <int>[];
      await tester.pumpWidget(
        _CarouselHost(autoplay: false, onPageChanged: changed.add),
      );
      await tester.pumpAndSettle();
      final probe = _Probe(tester);
      addTearDown(probe.dispose);
      var idle = await probe.idle();
      _expectIdle(idle, 'carousel drag initial');

      probe.reset();
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pump();
      final dragPumps = await probe.settle(maxFrames: 300);
      final dragFrames = probe.frames;
      expect(dragFrames, greaterThan(0));
      expect(dragFrames, lessThanOrEqualTo(180));
      expect(dragPumps.pumps, greaterThan(0));
      expect(changed.last, 1);
      expect(find.text('Page 1'), findsOneWidget);
      idle = await probe.idle();
      _expectIdle(idle, 'carousel drag settled');

      _report('CarouselScroll', <String, Object>{
        'dragFrames': dragFrames,
        'dragPumps': dragPumps.pumps,
        'idleFrames': idle.frames,
        'idleRebuilds': idle.rebuilds,
      });
    },
  );
}
