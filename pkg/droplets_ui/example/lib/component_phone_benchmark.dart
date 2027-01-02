// On-device profile benchmark for the six new public component demos.
//
// Build (Android ARM64 profile):
//   flutter build apk --profile --target-platform android-arm64 \
//     -t lib/component_phone_benchmark.dart
// Run through tool/component_phone_profile.py, which captures the benchmark
// log protocol plus read-only device counters. This fixture measures real
// Flutter engine frames (FrameTiming build/raster/total) in profile mode.
// It is not a browser rAF measurement and does not claim GPU frame time.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'catalog_variants/carousel_basic_demo.dart';
import 'catalog_variants/carousel_demo_support.dart';
import 'catalog_variants/carousel_vertical_demo.dart';
import 'catalog_variants/select_search_demo.dart';
import 'catalog_variants/tab_bar_basic_demo.dart';
import 'catalog_variants/tab_bar_lens_demo.dart';
import 'catalog_variants/tab_bar_support.dart';
import 'catalog_variants/tabs_vertical_demo.dart';

const int kDefaultRounds = int.fromEnvironment(
  'COMPONENT_PHONE_ROUNDS',
  defaultValue: 3,
);
const int kBudgetToleranceUs = 500; // ~3% of a 60 Hz 16.67 ms budget.
const int kNominalBudgetUs = 16667;

class TrialSpec {
  const TrialSpec(this.component, this.demo, this.state, this.measureMs);

  final String component;
  final String demo;
  final String state;
  final int measureMs;

  String get id => '$component/$state';
}

/// The six new public component demos and their representative states.
const List<TrialSpec> kTrialSpecs = [
  TrialSpec('carousel-basic', 'glass-carousel-basic', 'idle', 1200),
  TrialSpec('carousel-basic', 'glass-carousel-basic', 'rebuild', 1600),
  TrialSpec('carousel-basic', 'glass-carousel-basic', 'autoplay', 2400),
  TrialSpec('carousel-basic', 'glass-carousel-basic', 'selection', 1600),
  TrialSpec('carousel-basic', 'glass-carousel-basic', 'pointer', 1600),
  TrialSpec('carousel-vertical', 'glass-carousel-vertical', 'idle', 1200),
  TrialSpec('carousel-vertical', 'glass-carousel-vertical', 'rebuild', 1600),
  TrialSpec('carousel-vertical', 'glass-carousel-vertical', 'autoplay', 2400),
  TrialSpec('carousel-vertical', 'glass-carousel-vertical', 'selection', 1600),
  TrialSpec('carousel-vertical', 'glass-carousel-vertical', 'pointer', 1600),
  TrialSpec('tab-bar-basic', 'glass-tab-bar-basic', 'idle', 1200),
  TrialSpec('tab-bar-basic', 'glass-tab-bar-basic', 'rebuild', 1600),
  TrialSpec('tab-bar-basic', 'glass-tab-bar-basic', 'selection', 1600),
  TrialSpec('tab-bar-basic', 'glass-tab-bar-basic', 'pointer', 1600),
  TrialSpec('tab-bar-lens', 'glass-tab-bar-lens', 'idle', 1200),
  TrialSpec('tab-bar-lens', 'glass-tab-bar-lens', 'rebuild', 1600),
  TrialSpec('tab-bar-lens', 'glass-tab-bar-lens', 'selection', 1600),
  TrialSpec('tab-bar-lens', 'glass-tab-bar-lens', 'pointer', 1600),
  TrialSpec('tabs-vertical', 'glass-tabs-vertical', 'idle', 1200),
  TrialSpec('tabs-vertical', 'glass-tabs-vertical', 'rebuild', 1600),
  TrialSpec('tabs-vertical', 'glass-tabs-vertical', 'selection', 1600),
  TrialSpec('tabs-vertical', 'glass-tabs-vertical', 'pointer', 1600),
  TrialSpec('select-search', 'glass-select-search', 'idle', 1200),
  TrialSpec('select-search', 'glass-select-search', 'rebuild', 1600),
  TrialSpec('select-search', 'glass-select-search', 'open', 1700),
  TrialSpec('select-search', 'glass-select-search', 'query', 1700),
  TrialSpec('select-search', 'glass-select-search', 'selection', 2100),
];

List<T> rotatedSchedule<T>(List<T> items, int rounds) => [
  for (var round = 0; round < rounds; round++) ...[
    ...items.skip((round * 11) % items.length),
    ...items.take((round * 11) % items.length),
  ],
];

int percentile(List<int> sorted, double fraction) {
  if (sorted.isEmpty) return 0;
  final index = (fraction * sorted.length).ceil() - 1;
  return sorted[index.clamp(0, sorted.length - 1)];
}

/// Pure frame summary shared with the unit tests.
Map<String, Object?> summarizeFrameDurations({
  required List<int> buildUs,
  required List<int> rasterUs,
  required List<int> totalUs,
  required int budgetUs,
  required int toleranceUs,
}) {
  if (buildUs.length != rasterUs.length || buildUs.length != totalUs.length) {
    throw ArgumentError('Frame duration lists must have equal lengths');
  }
  final build = [...buildUs]..sort();
  final raster = [...rasterUs]..sort();
  final total = [...totalUs]..sort();
  var missedBudget = 0;
  var missedTolerance = 0;
  var buildOverBudget = 0;
  var rasterOverBudget = 0;
  var totalOverBudget = 0;
  var buildOverTolerance = 0;
  var rasterOverTolerance = 0;
  var totalOverTolerance = 0;
  for (var i = 0; i < buildUs.length; i++) {
    final b = buildUs[i], r = rasterUs[i], t = totalUs[i];
    if (b > budgetUs || r > budgetUs) missedBudget++;
    if (b > toleranceUs || r > toleranceUs) missedTolerance++;
    if (b > budgetUs) buildOverBudget++;
    if (r > budgetUs) rasterOverBudget++;
    if (t > budgetUs) totalOverBudget++;
    if (b > toleranceUs) buildOverTolerance++;
    if (r > toleranceUs) rasterOverTolerance++;
    if (t > toleranceUs) totalOverTolerance++;
  }
  final n = buildUs.length;
  return {
    'frames': n,
    'budgetUs': budgetUs,
    'toleranceUs': toleranceUs,
    'buildP50Us': percentile(build, .50),
    'buildP95Us': percentile(build, .95),
    'buildP99Us': percentile(build, .99),
    'rasterP50Us': percentile(raster, .50),
    'rasterP95Us': percentile(raster, .95),
    'rasterP99Us': percentile(raster, .99),
    'totalP50Us': percentile(total, .50),
    'totalP95Us': percentile(total, .95),
    'totalP99Us': percentile(total, .99),
    'buildMaxUs': n == 0 ? 0 : build.last,
    'rasterMaxUs': n == 0 ? 0 : raster.last,
    'totalMaxUs': n == 0 ? 0 : total.last,
    'missedBudget': missedBudget,
    'missedTolerance': missedTolerance,
    'buildOverBudget': buildOverBudget,
    'rasterOverBudget': rasterOverBudget,
    'totalOverBudget': totalOverBudget,
    'buildOverTolerance': buildOverTolerance,
    'rasterOverTolerance': rasterOverTolerance,
    'totalOverTolerance': totalOverTolerance,
  };
}

Map<String, Object?> summarizeFrameTimings(
  List<ui.FrameTiming> frames, {
  required int budgetUs,
  required int toleranceUs,
}) {
  final build = <int>[], raster = <int>[], total = <int>[];
  for (final frame in frames) {
    build.add(frame.buildDuration.inMicroseconds);
    raster.add(frame.rasterDuration.inMicroseconds);
    total.add(frame.totalSpan.inMicroseconds);
  }
  return summarizeFrameDurations(
    buildUs: build,
    rasterUs: raster,
    totalUs: total,
    budgetUs: budgetUs,
    toleranceUs: toleranceUs,
  );
}

void main() {
  if (!kProfileMode) {
    stderr.writeln('Run this target in profile mode');
    exit(2);
  }
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    WidgetsApp(
      debugShowCheckedModeBanner: false,
      color: const Color(0xffececee),
      textStyle: const TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        color: Color(0xff171717),
      ),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      builder: (context, child) => DropletTheme(
        data: const DropletThemeData(quality: DropletQuality.reference),
        child: child!,
      ),
      home: const _BenchmarkHost(),
    ),
  );
}

class _BenchmarkHost extends StatefulWidget {
  const _BenchmarkHost();

  @override
  State<_BenchmarkHost> createState() => _BenchmarkHostState();
}

class _BenchmarkHostState extends State<_BenchmarkHost>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _stageKey = GlobalKey();
  late final Ticker _rebuildTicker;
  final _clock = Stopwatch()..start();
  final _errors = <String>[];

  int _generation = 0;
  bool _active = false;
  String _component = 'carousel-basic';
  bool _countingBuilds = false;
  int _windowBuilds = 0;
  bool _stopDriver = false;
  int _nextPointer = 1;
  int _viewId = 0;
  final _actions = <String, int>{};
  bool _started = false;
  int _budgetUs = kNominalBudgetUs;
  int _toleranceUs = kNominalBudgetUs + kBudgetToleranceUs;
  double _logicalWidth = 0;
  double _logicalHeight = 0;
  double _dpr = 0;
  double _physicalWidth = 0;
  double _physicalHeight = 0;

  @override
  void initState() {
    super.initState();
    _rebuildTicker = createTicker((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addObserver(this);
    final oldError = FlutterError.onError;
    FlutterError.onError = (details) {
      _errors.add(details.exceptionAsString());
      oldError?.call(details);
    };
    final oldPlatform = ui.PlatformDispatcher.instance.onError;
    ui.PlatformDispatcher.instance.onError = (error, stack) {
      _errors.add('$error');
      return oldPlatform?.call(error, stack) ?? true;
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_started) {
        _started = true;
        unawaited(_run());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _started) {
      _errors.add('App lifecycle interrupted: ${state.name}');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rebuildTicker.dispose();
    super.dispose();
  }

  void _emit(String tag, Map<String, Object?> value) {
    // debugPrint reaches Android logcat, but the Flutter engine splits long
    // messages into chunks. Emit bounded chunks so no JSON payload is cut.
    final payload = jsonEncode(value);
    const chunkSize = 350;
    final total = (payload.length + chunkSize - 1) ~/ chunkSize;
    if (total <= 1) {
      debugPrint('COMPONENT_PHONE_$tag $payload');
      return;
    }
    for (var i = 0; i < total; i++) {
      final start = i * chunkSize;
      final end = start + chunkSize < payload.length
          ? start + chunkSize
          : payload.length;
      debugPrint(
        'COMPONENT_PHONE_PART $tag $i $total ${payload.substring(start, end)}',
      );
    }
  }

  void _checkErrors() {
    if (_errors.isNotEmpty) {
      throw StateError('Runtime error: ${_errors.take(3).join('; ')}');
    }
  }

  Widget _buildDemo(String component) {
    // Fresh widget instances (no const) so the rebuild state re-runs each
    // public demo's build without remounting its State.
    switch (component) {
      case 'carousel-basic':
        return CarouselBasicDemo();
      case 'carousel-vertical':
        return CarouselVerticalDemo();
      case 'tab-bar-basic':
        return TabBarBasicDemo();
      case 'tab-bar-lens':
        return TabBarLensDemo();
      case 'tabs-vertical':
        return TabsVerticalDemo();
      case 'select-search':
        return SelectSearchDemo();
      default:
        throw StateError('Unknown component $component');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_countingBuilds) _windowBuilds++;
    // Capture real layout constraints and metrics during build so startup
    // metadata never reads an unpropagated zero-size MediaQuery snapshot.
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.maybeOf(context);
        final view = View.maybeOf(context);
        final platformView =
            WidgetsBinding.instance.platformDispatcher.implicitView;
        var dpr = media?.devicePixelRatio ?? view?.devicePixelRatio ?? 1.0;
        final platformDpr = platformView?.devicePixelRatio ?? 0;
        final physicalWidth = platformView?.physicalSize.width ?? 0;
        if (platformDpr > dpr) dpr = platformDpr;
        if (physicalWidth > 0 && constraints.maxWidth > 0) {
          final ratio = physicalWidth / constraints.maxWidth;
          if (ratio > 0 && (ratio - dpr).abs() < 0.5) dpr = ratio;
        }
        _logicalWidth = constraints.maxWidth;
        _logicalHeight = constraints.maxHeight;
        _dpr = dpr;
        _physicalWidth = constraints.maxWidth * dpr;
        _physicalHeight = constraints.maxHeight * dpr;
        return ColoredBox(
          color: const Color(0xffececee),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Center(
              child: _active
                  ? KeyedSubtree(
                      key: ValueKey<int>(_generation),
                      child: KeyedSubtree(
                        key: _stageKey,
                        child: _buildDemo(_component),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }

  Future<void> _frames(int count) async {
    for (var i = 0; i < count; i++) {
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(seconds: 5),
      );
    }
  }

  Future<void> _settle(int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    _checkErrors();
  }

  Future<void> _waitForViewportMetrics() async {
    // The first frame can build with 0x0 constraints before Android's view
    // metrics propagate; wait for a real layout before emitting START.
    for (var i = 0; i < 120; i++) {
      if (_logicalWidth > 0 &&
          _logicalHeight > 0 &&
          _dpr > 0 &&
          _physicalWidth > 0 &&
          _physicalHeight > 0) {
        return;
      }
      await _frames(1);
    }
  }

  List<Rect> _rectsWhere(bool Function(Element) test) {
    final root = _stageKey.currentContext;
    if (root is! Element) return const [];
    final out = <Rect>[];
    void visit(Element element) {
      if (test(element)) {
        final object = element.findRenderObject();
        if (object is RenderBox && object.attached && object.hasSize) {
          final origin = object.localToGlobal(Offset.zero);
          out.add(origin & object.size);
        }
      }
      element.visitChildElements(visit);
    }

    visit(root);
    return out;
  }

  List<Rect> _rectsOfType<T>() => _rectsWhere((element) => element.widget is T);

  Rect? _rectOfType<T>() {
    final rects = _rectsOfType<T>();
    return rects.isEmpty ? null : rects.first;
  }

  Rect? _rectForKey(Key key) {
    final rects = _rectsWhere((element) => element.widget.key == key);
    return rects.isEmpty ? null : rects.first;
  }

  List<Rect> _rectsByRuntimeType(String name) =>
      _rectsWhere((element) => element.widget.runtimeType.toString() == name);

  Rect? _rectByRuntimeType(String name) {
    final rects = _rectsByRuntimeType(name);
    return rects.isEmpty ? null : rects.first;
  }

  Rect _require(Rect? rect, String label) {
    if (rect == null) throw StateError('Missing geometry for $label');
    return rect;
  }

  Map<String, Object?> _geometry() {
    Rect? rect<T>() => _rectOfType<T>();
    final bars = _rectsOfType<DropletFloatingTabBar>();
    final track = _rectByRuntimeType('_VerticalTabTrack');
    final indicators = _rectsByRuntimeType('_IndicatorCell');
    final carousel = rect<DropletCarousel>();
    final play = rect<CarouselDemoPlayButton>();
    final next = rect<DropletCarouselNext>();
    final trigger = _rectForKey(const ValueKey('select-search-trigger'));
    final field = rect<EditableText>();
    List<double>? pack(Rect? r) =>
        r == null ? null : [r.left, r.top, r.width, r.height];
    return {
      'stage': pack(_stageRect()),
      'carousel': pack(carousel),
      'play': pack(play),
      'next': pack(next),
      'indicatorCells': [for (final cell in indicators) pack(cell)],
      'tabBars': [for (final bar in bars) pack(bar)],
      'verticalTrack': pack(track),
      'selectTrigger': pack(trigger),
      'searchField': pack(field),
    };
  }

  Rect? _stageRect() {
    final context = _stageKey.currentContext;
    if (context is! Element) return null;
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) {
      return null;
    }
    return object.localToGlobal(Offset.zero) & object.size;
  }

  void _dispatch(PointerEvent event) {
    GestureBinding.instance.handlePointerEvent(event);
  }

  int _pointerDown(Offset position) {
    final pointer = _nextPointer++;
    _dispatch(
      PointerDownEvent(
        viewId: _viewId,
        pointer: pointer,
        kind: ui.PointerDeviceKind.touch,
        position: position,
        buttons: kPrimaryButton,
        timeStamp: _clock.elapsed,
      ),
    );
    _actions['taps'] = (_actions['taps'] ?? 0) + 1;
    return pointer;
  }

  void _pointerMove(int pointer, Offset position, Offset delta) {
    _dispatch(
      PointerMoveEvent(
        viewId: _viewId,
        pointer: pointer,
        kind: ui.PointerDeviceKind.touch,
        position: position,
        delta: delta,
        buttons: kPrimaryButton,
        timeStamp: _clock.elapsed,
      ),
    );
    _actions['moves'] = (_actions['moves'] ?? 0) + 1;
  }

  void _pointerUp(int pointer, Offset position) {
    _dispatch(
      PointerUpEvent(
        viewId: _viewId,
        pointer: pointer,
        kind: ui.PointerDeviceKind.touch,
        position: position,
        timeStamp: _clock.elapsed,
      ),
    );
    _actions['ups'] = (_actions['ups'] ?? 0) + 1;
  }

  Future<void> _tap(Offset position, {int holdMs = 30}) async {
    final pointer = _pointerDown(position);
    await Future<void>.delayed(Duration(milliseconds: holdMs));
    _pointerUp(pointer, position);
  }

  Future<void> _drag(Offset from, Offset to) async {
    final pointer = _pointerDown(from);
    var previous = from;
    const steps = 8;
    for (var i = 1; i <= steps; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 18));
      final next = Offset.lerp(from, to, i / steps)!;
      _pointerMove(pointer, next, next - previous);
      previous = next;
    }
    await Future<void>.delayed(const Duration(milliseconds: 18));
    _pointerUp(pointer, to);
  }

  List<Offset> _tabBarSlots(Rect bar) {
    final column = (bar.width - 16) / 4;
    return [
      for (var i = 0; i < 4; i++)
        Offset(bar.left + 8 + column * (i + 0.5), bar.center.dy),
    ];
  }

  List<Offset> _verticalSlots(Rect track) => [
    for (var i = 0; i < 4; i++)
      Offset(track.center.dx, track.top + 4 + i * 44 + 20),
  ];

  void _setQuery(String value) {
    final root = _stageKey.currentContext;
    if (root is! Element) throw StateError('Missing select-search stage');
    EditableTextState? editable;
    void visit(Element element) {
      if (editable == null &&
          element is StatefulElement &&
          element.state is EditableTextState) {
        editable = element.state as EditableTextState;
      }
      element.visitChildElements(visit);
    }

    visit(root);
    final state = editable;
    if (state == null) throw StateError('Missing select search field');
    // Drive the real IME update path (formatting, controller, onChanged).
    state.updateEditingValue(
      TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      ),
    );
    _actions['queryEdits'] = (_actions['queryEdits'] ?? 0) + 1;
  }

  Future<void> _prepare(TrialSpec spec) async {
    // Reset to a freshly mounted, identical initial demo state.
    setState(() {
      _active = true;
      _component = spec.component;
      _generation++;
    });
    await _frames(2);
    await _settle(300);
    if (spec.state == 'autoplay') {
      final play = _require(
        _rectOfType<CarouselDemoPlayButton>(),
        'play button ${spec.component}',
      );
      await _tap(play.center);
      await _settle(900);
    } else if (spec.component == 'select-search' &&
        (spec.state == 'query' || spec.state == 'selection')) {
      final trigger = _require(
        _rectForKey(const ValueKey('select-search-trigger')),
        'select trigger',
      );
      await _tap(trigger.center);
      await _settle(800);
    }
    _checkErrors();
  }

  Future<void> _drive(TrialSpec spec) async {
    final component = spec.component, state = spec.state;
    if ({'idle', 'rebuild', 'autoplay'}.contains(state)) return;
    var step = 0;
    while (!_stopDriver) {
      if (component == 'carousel-basic' || component == 'carousel-vertical') {
        if (state == 'selection') {
          final cells = _rectsByRuntimeType('_IndicatorCell');
          final next = _rectOfType<DropletCarouselNext>();
          if (cells.isNotEmpty) {
            await _tap(cells[(step % 4) + 2].center);
          } else {
            final target = _require(next, 'next button $component');
            await _tap(target.center);
          }
          await Future<void>.delayed(const Duration(milliseconds: 330));
        } else if (state == 'pointer') {
          final carousel = _require(
            _rectOfType<DropletCarousel>(),
            'carousel $component',
          );
          final center = carousel.center;
          final vertical = component == 'carousel-vertical';
          final delta = Offset(vertical ? 0 : 92, vertical ? -92 : 0);
          await _drag(center - delta, center + delta);
          await Future<void>.delayed(const Duration(milliseconds: 420));
        }
      } else if (component == 'tab-bar-basic' || component == 'tab-bar-lens') {
        final bars = _rectsOfType<DropletFloatingTabBar>();
        if (bars.isEmpty) throw StateError('Missing tab bars');
        if (state == 'selection') {
          final bar = bars[step % bars.length];
          final slots = _tabBarSlots(bar);
          await _tap(slots[(step % 3) + 1]);
          await Future<void>.delayed(const Duration(milliseconds: 330));
        } else if (state == 'pointer') {
          final bar = bars[(step ~/ 2) % bars.length];
          final slots = _tabBarSlots(bar);
          final forward = step.isEven;
          await _drag(
            forward ? slots[0] : slots[2],
            forward ? slots[2] : slots[0],
          );
          await Future<void>.delayed(const Duration(milliseconds: 260));
        }
      } else if (component == 'tabs-vertical') {
        final track = _require(
          _rectByRuntimeType('_VerticalTabTrack'),
          'vertical track',
        );
        final slots = _verticalSlots(track);
        if (state == 'selection') {
          await _tap(slots[(step % 3) + 1]);
          await Future<void>.delayed(const Duration(milliseconds: 330));
        } else if (state == 'pointer') {
          final forward = step.isEven;
          await _drag(
            forward ? slots[0] : slots[3],
            forward ? slots[3] : slots[0],
          );
          await Future<void>.delayed(const Duration(milliseconds: 260));
        }
      } else if (component == 'select-search') {
        if (state == 'open') {
          final trigger = _require(
            _rectForKey(const ValueKey('select-search-trigger')),
            'select trigger',
          );
          await Future<void>.delayed(const Duration(milliseconds: 40));
          await _tap(trigger.center);
          _actions['openTaps'] = (_actions['openTaps'] ?? 0) + 1;
          await Future<void>.delayed(const Duration(milliseconds: 850));
          // A real outside tap closes the popup through its isolated barrier.
          final stage = _stageRect();
          if (stage != null) {
            await _tap(Offset(stage.left + 16, stage.bottom - 16));
            _actions['closeTaps'] = (_actions['closeTaps'] ?? 0) + 1;
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        } else if (state == 'query') {
          const queries = ['a', 'an', 'turkiye', 'zzz', ''];
          _setQuery(queries[step % queries.length]);
          await Future<void>.delayed(const Duration(milliseconds: 280));
        } else if (state == 'selection') {
          const cities = ['Ankara', 'İzmir'];
          final trigger = _require(
            _rectForKey(const ValueKey('select-search-trigger')),
            'select trigger',
          );
          await _tap(trigger.center);
          await Future<void>.delayed(const Duration(milliseconds: 650));
          final row = _rectForKey(ValueKey('city-${cities[step % 2]}'));
          if (row != null) {
            await _tap(row.center);
            _actions['rowTaps'] = (_actions['rowTaps'] ?? 0) + 1;
          }
          await Future<void>.delayed(const Duration(milliseconds: 520));
        }
      }
      step++;
    }
  }

  Future<void> _runTrial(TrialSpec spec, int round) async {
    await _prepare(spec);
    final stage = _stageRect();
    _emit('STAGE', {
      'component': spec.component,
      'state': spec.state,
      'round': round,
      if (stage != null)
        'stageRect': [stage.left, stage.top, stage.width, stage.height],
      ..._geometry(),
    });

    final frames = <ui.FrameTiming>[];
    void record(List<ui.FrameTiming> batch) => frames.addAll(batch);
    SchedulerBinding.instance.addTimingsCallback(record);
    _actions.clear();
    _windowBuilds = 0;
    _countingBuilds = true;
    _stopDriver = false;
    if (spec.state == 'rebuild') _rebuildTicker.start();
    final start =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final wallStart = _clock.elapsedMicroseconds;
    _emit('WINDOW_START', {
      'component': spec.component,
      'state': spec.state,
      'round': round,
      'uptimeMs': _clock.elapsedMilliseconds,
    });
    final driver = _drive(spec);
    await Future<void>.delayed(Duration(milliseconds: spec.measureMs));
    final end =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final wallWindowUs = _clock.elapsedMicroseconds - wallStart;
    _stopDriver = true;
    if (spec.state == 'rebuild') _rebuildTicker.stop();
    _countingBuilds = false;
    _emit('WINDOW_END', {
      'component': spec.component,
      'state': spec.state,
      'round': round,
      'uptimeMs': _clock.elapsedMilliseconds,
    });
    await driver.timeout(const Duration(seconds: 2));
    // Allow delayed FrameTiming batches to arrive before unregistering.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    SchedulerBinding.instance.removeTimingsCallback(record);
    frames.removeWhere((frame) {
      final vsync = frame.timestampInMicroseconds(ui.FramePhase.vsyncStart);
      return vsync <= start || vsync > end;
    });
    final summary = summarizeFrameTimings(
      frames,
      budgetUs: _budgetUs,
      toleranceUs: _toleranceUs,
    );
    final row = <String, Object?>{
      'component': spec.component,
      'demo': spec.demo,
      'state': spec.state,
      'round': round,
      'windowUs': end > start ? end - start : wallWindowUs,
      'wallWindowUs': wallWindowUs,
      'hostBuilds': _windowBuilds,
      'rssBytes': ProcessInfo.currentRss,
      ...summary,
      ..._actions,
    };
    _emit('TRIAL', row);
    _checkErrors();
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }

  Future<void> _run() async {
    await _waitForViewportMetrics();
    if (!mounted) return;
    final media = MediaQuery.maybeOf(context);
    final platformView =
        WidgetsBinding.instance.platformDispatcher.implicitView ??
        WidgetsBinding.instance.platformDispatcher.views.first;
    final logicalWidth = _logicalWidth > 0
        ? _logicalWidth
        : (media?.size.width ?? 0);
    final logicalHeight = _logicalHeight > 0
        ? _logicalHeight
        : (media?.size.height ?? 0);
    final dpr = _dpr > 0 ? _dpr : (media?.devicePixelRatio ?? 1.0);
    final physicalWidth = _physicalWidth > 0
        ? _physicalWidth
        : logicalWidth * dpr;
    final physicalHeight = _physicalHeight > 0
        ? _physicalHeight
        : logicalHeight * dpr;
    _viewId = View.maybeOf(context)?.viewId ?? platformView.viewId;
    final refreshHz = platformView.display.refreshRate > 0
        ? platformView.display.refreshRate
        : 60.0;
    final budgetUs = (1000000 / refreshHz).round();
    final toleranceUs = budgetUs + kBudgetToleranceUs;
    _budgetUs = budgetUs;
    _toleranceUs = toleranceUs;
    final rounds = kDefaultRounds;
    final schedule = rotatedSchedule(kTrialSpecs, rounds);
    _emit('START', {
      'sdk': Platform.version,
      'os': Platform.operatingSystem,
      'logicalWidth': logicalWidth,
      'logicalHeight': logicalHeight,
      'physicalWidth': physicalWidth,
      'physicalHeight': physicalHeight,
      'dpr': dpr,
      'refreshHz': refreshHz,
      'budgetUs': budgetUs,
      'toleranceUs': toleranceUs,
      'rounds': rounds,
      'trialCount': schedule.length,
      'order': [for (final spec in schedule) spec.id],
      'metric': 'Flutter FrameTiming build/raster/total; not browser rAF',
    });
    try {
      // Warm every demo once (unmeasured) so shader/font startup does not
      // land in the first measured round.
      for (final spec in kTrialSpecs) {
        if (spec.state != 'idle') continue;
        setState(() {
          _active = true;
          _component = spec.component;
          _generation++;
        });
        await _frames(2);
        await _settle(350);
      }
      for (var index = 0; index < schedule.length; index++) {
        await _runTrial(schedule[index], index ~/ kTrialSpecs.length);
      }
      _emit('RESULTS', {
        'ok': true,
        'rounds': rounds,
        'trials': schedule.length,
        'errors': _errors.length,
        'logicalWidth': logicalWidth,
        'logicalHeight': logicalHeight,
        'dpr': dpr,
        'refreshHz': refreshHz,
        'budgetUs': budgetUs,
        'toleranceUs': toleranceUs,
      });
      await Future<void>.delayed(const Duration(milliseconds: 120));
      exit(0);
    } catch (error, stack) {
      _emit('ERROR', {
        'error': '$error',
        'stack': stack.toString().split('\n').take(6).join(' | '),
      });
      debugPrint('COMPONENT_PHONE_FAILED $error');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      exit(1);
    }
  }
}
