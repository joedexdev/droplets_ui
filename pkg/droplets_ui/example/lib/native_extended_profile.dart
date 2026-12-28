// Independent native profile workloads B02–B12.
// Real wall-clock Flutter application; no tester, fake time, or GPU claims.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:droplets_ui/diagnostics.dart';
import 'package:droplets_ui/droplets_ui.dart';

import 'cohesion_painter_probe.dart';

// Source ancestry probe reads the actual provider, never replaces its frame.
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:flutter/widgets.dart';

import 'catalog_icons.dart';
import 'catalog_page.dart';

const _size = Size(640, 420);
const _resized = Size(480, 320);
const _material = DropletMaterial(tint: Color(0x28FFFFFF), blurSigma: 3);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
);
const _seed = 42;
const _supported = {
  'B02',
  'B03',
  'B04',
  'B05',
  'B06',
  'B07',
  'B08',
  'B09',
  'B10',
  'B11',
  'B12',
};
const _source6Digest =
    '9231a13896be9c7c426b96fc678fdcb62947054429ce11e8f91f72c658e4a73c';
const _pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';

void check(bool ok, String reason) {
  if (!ok) throw StateError(reason);
}

class _Options {
  _Options(List<String> args) {
    final values = <String, String>{};
    for (final arg in args) {
      final split = arg.indexOf('=');
      if (!arg.startsWith('--') || split < 3) {
        throw FormatException('Expected --key=value', arg);
      }
      final key = arg.substring(2, split);
      final value = arg.substring(split + 1);
      if (!{
            'scenario',
            'seconds',
            'warmup',
            'shapes',
            'density',
            'speed',
            'out',
            'identity',
            'trial',
          }.contains(key) ||
          value.isEmpty ||
          values.containsKey(key)) {
        throw FormatException('Unknown/repeated/empty argument', arg);
      }
      values[key] = value;
    }
    scenario = values['scenario'] ?? '';
    seconds = int.parse(
      values['seconds'] ??
          (scenario == 'B10'
              ? '0'
              : scenario == 'B12'
              ? '1800'
              : '30'),
    );
    warmup = int.parse(values['warmup'] ?? (scenario == 'B10' ? '0' : '5'));
    shapes = int.parse(values['shapes'] ?? (scenario == 'B02' ? '10' : '2'));
    density = values['density'] ?? 'distributed';
    speed = values['speed'] ?? 'slow';
    trial = int.parse(values['trial'] ?? '1');
    check(_supported.contains(scenario), 'Unsupported scenario');
    check(
      trial > 0 &&
          (scenario == 'B10' ? warmup == 0 : warmup >= 5 && warmup <= 120),
      'Invalid warmup/trial',
    );
    check(
      scenario == 'B10'
          ? seconds == 0
          : seconds >= (scenario == 'B12' ? 1800 : 30) && seconds <= 3600,
      'Invalid measurement duration',
    );
    check(
      scenario != 'B11' || seconds == 30,
      'B11 uses exactly 100 cycles and >=30s',
    );
    check(
      scenario == 'B06'
          ? {2, 4, 5}.contains(shapes)
          : scenario == 'B02'
          ? {10, 50, 100}.contains(shapes)
          : !values.containsKey('shapes'),
      'B02 supports 10/50/100, B06 supports 2/4/5 shapes only',
    );
    check(
      scenario == 'B02'
          ? {'dense', 'distributed'}.contains(density)
          : !values.containsKey('density'),
      'Density is only supported for B02',
    );
    check(
      scenario == 'B04'
          ? {'slow', 'fast'}.contains(speed)
          : !values.containsKey('speed'),
      'Speed is only supported for B04',
    );
    check(
      values.containsKey('out') && values.containsKey('identity'),
      'Require --out and --identity',
    );
    output = Directory(values['out']!).absolute;
    final identityFile = File(values['identity']!).absolute;
    identityBytes = identityFile.readAsBytesSync();
    identity = jsonDecode(
      utf8.decode(identityBytes).replaceFirst('\uFEFF', ''),
    );
    final evidence = identity;
    check(
      evidence is Map<String, dynamic> &&
          (evidence['sourceMode'] == 'source6-addon' &&
                  evidence['sourceDigest'] == _source6Digest ||
              evidence['sourceMode'] == 'verified-snapshot') &&
          evidence['pin'] == _pin &&
          evidence['flutterVersion'] is Map &&
          [
            'sourceDigest',
            'sourceIdentitySha256',
            'driverSha256',
            'bundleManifestSha256',
            'dependencyManifestSha256',
            'resolvedPackagesSha256',
          ].every((key) {
            final hash = evidence[key];
            return hash is String &&
                RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash);
          }),
      'Require verified host snapshot/driver/bundle/dependency/SDK identity',
    );
    check(
      FileSystemEntity.typeSync(output.path) == FileSystemEntityType.notFound,
      'Output directory already exists',
    );
    check(output.parent.existsSync(), 'Output parent must exist');
    output.createSync();
    File('${output.path}/host-identity.json')
        .writeAsBytesSync(identityBytes, flush: true);
    entrypointArgs = List.unmodifiable(args);
  }
  late final String scenario, density, speed;
  late final int seconds, warmup, shapes, trial;
  late final Directory output;
  late final List<int> identityBytes;
  late final Object? identity;
  late final List<String> entrypointArgs;
}

// OnCreate/OnDispose execute in profile, unlike debug stack traces.
// IDs are assigned on actual handle creation. Expando does not own handles.
// B11 additionally groups handles using isCloneOf (actual underlying identity).
// The representative is retained only until its group's final observed dispose;
// we never clone for accounting or measure these as allocation bytes.
class _ImageGroup {
  _ImageGroup(this.representative);
  final ui.Image representative;
  int count = 1;
}

class _ImageAudit {
  _ImageAudit(this.grouped, this.event);
  final bool grouped;
  final void Function(Map<String, Object?>) event;
  final _ids = Expando<int>();
  final _groupIds = Expando<int>();
  final _active = <int>{};
  final _groups = <int, _ImageGroup>{};
  int created = 0, disposed = 0, unmatchedDisposals = 0, peak = 0;
  int get live => _active.length;
  late final void Function(ui.Image)? _oldCreate, _oldDispose;
  late final void Function(ui.Image) _createHook, _disposeHook;

  void install() {
    _oldCreate = ui.Image.onCreate;
    _oldDispose = ui.Image.onDispose;
    _createHook = (image) {
      _oldCreate?.call(image);
      final id = ++created;
      _ids[image] = id;
      _active.add(id);
      peak = math.max(peak, live);
      if (grouped) {
        int? group;
        for (final entry in _groups.entries) {
          if (image.isCloneOf(entry.value.representative)) {
            group = entry.key;
            entry.value.count++;
            break;
          }
        }
        group ??= id;
        _groups.putIfAbsent(group, () => _ImageGroup(image));
        _groupIds[image] = group;
        event({
          'kind': 'image-create',
          'id': id,
          'group': group,
          'width': image.width,
          'height': image.height,
          'live': live,
        });
      }
    };
    _disposeHook = (image) {
      final id = _ids[image], group = _groupIds[image];
      if (id != null && _active.remove(id)) {
        disposed++;
        if (grouped) {
          final entry = _groups[group];
          if (entry != null && --entry.count == 0) _groups.remove(group);
          event({
            'kind': 'image-dispose',
            'id': id,
            'group': group,
            'live': live,
          });
        }
      } else {
        unmatchedDisposals++;
      }
      _oldDispose?.call(image);
    };
    ui.Image.onCreate = _createHook;
    ui.Image.onDispose = _disposeHook;
  }

  bool get intact =>
      identical(ui.Image.onCreate, _createHook) &&
      identical(ui.Image.onDispose, _disposeHook);
  int? id(ui.Image image) => _ids[image];
  int? group(ui.Image image) => _groupIds[image];
  bool groupClosed(int id) => !_groups.containsKey(id);
  Map<String, Object?> summary() => {
    'createdHandles': created,
    'disposedHandles': disposed,
    'observedLiveHandles': live,
    'peakObservedHandles': peak,
    'unmatchedDisposals': unmatchedDisposals,
    'observedCloneGroups': grouped ? _groups.length : null,
    'hooksIntact': intact,
  };
  void restore() {
    if (identical(ui.Image.onCreate, _createHook)) {
      ui.Image.onCreate = _oldCreate;
    }
    if (identical(ui.Image.onDispose, _disposeHook)) {
      ui.Image.onDispose = _oldDispose;
    }
  }
}

late final _Options _options;
late final _ImageAudit _images;
late final IOSink _events, _timings;
final _clock = Stopwatch()..start();
final _errors = <String>[];
String _window = 'startup';
int _eventCount = 0;
bool _closed = false;

void _event(Map<String, Object?> values) {
  if (_closed) return;
  // Bound runaway instrumentation without silently truncating an accepted run.
  if (++_eventCount > 2000000) {
    if (!_errors.contains('event limit exceeded')) {
      _errors.add('event limit exceeded');
    }
    return;
  }
  _events.writeln(
    jsonEncode({
      'elapsedUs': _clock.elapsedMicroseconds,
      'window': _window,
      ...values,
    }),
  );
}

void main(List<String> args) {
  // Force lazy global initialization at Dart entry, before setup.
  _clock.elapsedMicroseconds;
  if (!kProfileMode || !DropletRenderDiagnostics.enabled) {
    stderr.writeln(
      'Require --profile --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true',
    );
    exit(2);
  }
  try {
    _options = _Options(args);
    _events = File('${_options.output.path}/events.ndjson').openWrite();
    _timings = File('${_options.output.path}/frames.ndjson').openWrite();
    WidgetsFlutterBinding.ensureInitialized();
    _images = _ImageAudit(_options.scenario == 'B11', _event)..install();
    final oldError = FlutterError.onError;
    FlutterError.onError = (details) {
      _errors.add(details.exceptionAsString());
      oldError?.call(details);
    };
    final oldPlatformError = ui.PlatformDispatcher.instance.onError;
    ui.PlatformDispatcher.instance.onError = (error, stack) {
      _errors.add('$error');
      stderr.writeln('$error\n$stack');
      return oldPlatformError?.call(error, stack) ?? true;
    };
    runApp(
      WidgetsApp(
        debugShowCheckedModeBanner: false,
        color: const Color(0xffeeeeee),
        textStyle: const TextStyle(color: Color(0xff171717), fontSize: 14),
        pageRouteBuilder: catalogRouteFactory,
        builder: (context, child) => DropletTheme(
          data: const DropletThemeData(quality: DropletQuality.reference),
          child: child!,
        ),
        home: const _Driver(),
      ),
    );
  } catch (error, stack) {
    stderr.writeln('NATIVE_EXTENDED_PROFILE_START_FAILED $error\n$stack');
    exit(2);
  }
}

class _SceneProbe extends StatefulWidget {
  const _SceneProbe({
    super.key,
    required this.child,
    required this.onPublished,
  });
  final Widget child;
  final void Function(DropletSceneFrame) onPublished;
  @override
  State<_SceneProbe> createState() => _SceneProbeState();
}

class _SceneProbeState extends State<_SceneProbe> {
  ValueListenable<DropletSceneFrame?>? _frames;
  DropletSceneFrame? _previous;
  DropletSceneFrame? get frame => _frames?.value;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = DropletSceneFrame.maybeOf(context);
    if (!identical(next, _frames)) {
      _frames?.removeListener(_published);
      _frames = next;
      _frames?.addListener(_published);
      _published();
    }
  }

  void _published() {
    final next = frame;
    if (identical(next, _previous)) return;
    _previous = next;
    if (next != null) widget.onPublished(next);
  }

  @override
  void dispose() {
    _frames?.removeListener(_published);
    _previous = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// Deterministic actual Flutter-painted source. The marker is part of the
// source canvas, not a separate fabricated freshness flag.
class _Pattern extends CustomPainter {
  _Pattern(this.phase, {this.inner = false}) : super(repaint: phase);
  final ValueNotifier<int> phase;
  final bool inner;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final p = Paint();
    const colors = [
      Color(0xFFBB5447),
      Color(0xFF27988E),
      Color(0xFF38548A),
      Color(0xFFE0B25B),
    ];
    final shift = phase.value % 32;
    for (var y = 0.0; y < size.height; y += 32) {
      for (var x = -32.0; x < size.width; x += 32) {
        p.color = colors[((x ~/ 32) + (y ~/ 32) + _seed + (inner ? 2 : 0)) % 4];
        canvas.drawRect(Rect.fromLTWH(x + shift, y, 32, 32), p);
      }
    }
    p.color = inner
        ? const Color(0xFF00FF00)
        : phase.value.isEven
        ? const Color(0xFFFF0000)
        : const Color(0xFF0000FF);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 24, 24), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pattern oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.inner != inner;
}

// Real painted source witness, not a scroll-notification counter. This
// small patch lives inside the captured background and within the lens's
// nominal sampler region. Two opaque RGB24 cells encode paint sequence
// and scroll offset in thousandths of a logical pixel.
class _ScrollPaintMarker extends CustomPainter {
  _ScrollPaintMarker(this.scroll) : super(repaint: scroll);
  final ScrollController scroll;
  int paintedEpoch = 0;
  int paintedOffsetMilli = 0;

  @override
  void paint(Canvas canvas, Size size) {
    if (!scroll.hasClients) return;
    paintedEpoch++;
    paintedOffsetMilli = (scroll.offset * 1000).round();
    final paint = Paint()
      ..color = Color(0xff000000 | (paintedEpoch & 0xffffff));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 16, 16), paint);
    paint.color = Color(0xff000000 | (paintedOffsetMilli & 0xffffff));
    canvas.drawRect(const Rect.fromLTWH(16, 0, 16, 16), paint);
  }

  @override
  bool shouldRepaint(_ScrollPaintMarker oldDelegate) =>
      oldDelegate.scroll != scroll;
}

Widget _surface(String name, {Key? key}) => DropletSurface(
  key: key,
  shape: _shape,
  material: _material,
  quality: DropletQuality.reference,
  child: Center(
    child: Text(name, style: const TextStyle(color: Color(0xff000000))),
  ),
);

class _Driver extends StatefulWidget {
  const _Driver();
  @override
  State<_Driver> createState() => _DriverState();
}

class _DriverState extends State<_Driver>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _stage = GlobalKey();
  final _probe = GlobalKey<_SceneProbeState>();
  final _nestedProbe = GlobalKey<_SceneProbeState>();
  final _mixed = GlobalKey<_MixedPageState>();
  final _tabs = List.generate(3, (_) => GlobalKey());
  final _tabsRoot = GlobalKey();
  final _outerA = GlobalKey(), _outerB = GlobalKey(), _innerLens = GlobalKey();
  final _movingLens = GlobalKey(), _coldTap = GlobalKey();
  final _independentKeys = <GlobalKey>[];
  final _sourceScroll = ScrollController();
  late final _scrollPaintMarker = _ScrollPaintMarker(_sourceScroll);
  int _scrollDirection = 1, _coldInteractions = 0;
  int? _firstPublicationUs;
  int _movingSamples = 0, _scrollSamples = 0, _independentSamples = 0;
  int? _retainedHandle, _retainedCaptures;
  double? _movingMinX, _movingMaxX;
  final _cycleGroups = <int>{}, _cyclePublications = <int>{};
  final _phase = ValueNotifier<int>(0);
  final _innerPhase = ValueNotifier<int>(0);
  late final Widget _wall = CustomPaint(
    painter: _Pattern(_phase),
    child: const SizedBox.expand(),
  );
  late final Widget _innerWall = CustomPaint(
    painter: _Pattern(_innerPhase, inner: true),
    child: const SizedBox.expand(),
  );
  late final AnimationController _animation;
  DropletSceneController? _scene, _nested;
  Size _extent = _size;
  bool _mountedStage = false;
  int _selected = 0, _pointer = 0, _selectionCalls = 0, _phaseRequests = 0;
  int _cycle = 0, _frameCount = 0, _drainCount = 0;
  int _lastDynamicPhase = -1;
  int _opticalSamples = 0;
  int _mergeSamples = 0, _separateSamples = 0, _overlapSamples = 0;
  final _frameRows =
      <({int vsyncUs, int buildUs, int rasterUs, int totalUs})>[];
  int? _windowAfterUs, _windowThroughUs;
  final _report = <String, Object?>{};
  bool _collect = false;
  bool get _mixedMode => {'B09', 'B12'}.contains(_options.scenario);
  bool get _animated =>
      {'B02', 'B03', 'B06', 'B07', 'B08'}.contains(_options.scenario);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _animation.addListener(_dynamicTick);
    if (_options.scenario == 'B02') {
      _independentKeys.addAll(
        List.generate(_options.shapes, (_) => GlobalKey()),
      );
    }
    if (_options.scenario == 'B04') _sourceScroll.addListener(_scrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void didChangeMetrics() => _event({
    'kind': 'actual-view-metrics-change',
    'views': [
      for (final view in ui.PlatformDispatcher.instance.views)
        {
          'id': view.viewId,
          'physicalWidth': view.physicalSize.width,
          'physicalHeight': view.physicalSize.height,
          'dpr': view.devicePixelRatio,
        },
    ],
  });
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _event({'kind': 'actual-app-lifecycle', 'state': state.name});

  void _dynamicTick() {
    if (_mountedStage && {'B02', 'B03'}.contains(_options.scenario)) {
      _scene!.invalidateGeometry();
    }
    if (_options.scenario != 'B08' || !_mountedStage) return;
    final phase = _clock.elapsedMilliseconds ~/ 80;
    if (phase == _lastDynamicPhase) return;
    _lastDynamicPhase = phase;
    _phase.value = phase;
    _scene!.invalidate();
    _phaseRequests++;
    _event({'kind': 'source-invalidated', 'paintMarker': phase});
  }

  void _scrollChanged() {
    if (!_mountedStage || !_sourceScroll.hasClients) return;
    _scene!.invalidate();
    _phaseRequests++;
  }

  Future<void> _wait(int ms) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    check(_errors.isEmpty, 'Runtime error: ${_errors.take(3).join('; ')}');
  }

  Future<void> _frame({bool checkErrors = true}) async {
    await WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(seconds: 10),
    );
    if (checkErrors) {
      check(_errors.isEmpty, 'Runtime error: ${_errors.take(3).join('; ')}');
    }
  }

  Future<void> _until(
    bool Function() ready,
    String label, {
    int seconds = 10,
  }) async {
    final watch = Stopwatch()..start();
    while (!ready()) {
      check(watch.elapsed < Duration(seconds: seconds), 'Timeout: $label');
      await _wait(12);
    }
  }

  Map<String, int> _optics([BuildContext? root]) {
    final counts = <String, int>{};
    void visit(Element element) {
      final widget = element.widget;
      String? name;
      if (widget is CustomPaint && widget.painter != null) {
        // Preserve the historical metric key, but inspect the actual painter.
        final type = isActualCohesionPainter(widget.painter)
            ? '_CohesionPainter'
            : widget.painter.runtimeType.toString();
        if ({
          '_CohesionPainter',
          '_CohesionTintPainter',
          '_ExplicitPainter',
          '_FallbackImagePainter',
        }.contains(type)) {
          name = type;
        }
      }
      if (element is RenderObjectElement) {
        final type = element.renderObject.runtimeType.toString();
        if (type == '_RenderScenePaint' || type == '_RenderLiveBackdrop') {
          name = type;
        }
      }
      if (name != null) counts[name] = (counts[name] ?? 0) + 1;
      element.visitChildElements(visit);
    }

    final element = (root ?? _stage.currentContext);
    if (element is Element) visit(element);
    return counts;
  }

  int _diagnostic(String key) {
    final counts = DropletRenderDiagnostics.snapshot()['counts'];
    return counts is Map ? (counts[key] as int? ?? 0) : 0;
  }

  Map<String, Object?> _source(
    DropletSceneController controller,
    DropletSceneFrame frame,
  ) {
    final image = frame.image;
    return {
      'handleId': _images.id(image),
      'cloneGroup': _images.group(image),
      'width': image.width,
      'height': image.height,
      'logicalWidth': frame.logicalSize.width,
      'logicalHeight': frame.logicalSize.height,
      'captureCount': controller.captureCount,
      'lastCaptureUs': controller.lastCaptureDuration.inMicroseconds,
      'boundaryAttached': frame.boundary.attached,
      if (_options.scenario == 'B04')
        'generationWitness': frame.diagnosticSourceWitness,
    };
  }

  DropletSceneFrame? get _sourceFrame => _probe.currentState?.frame;

  void _published(DropletSceneFrame frame, {bool inner = false}) {
    final controller = inner ? _nested : _scene;
    if (controller == null) return;
    if (!inner) _firstPublicationUs ??= _clock.elapsedMicroseconds;
    if (_images.id(frame.image) == null) {
      _errors.add(
        'Published source has no actual observed image creation identity',
      );
    }
    if (_options.scenario == 'B11' && !inner) {
      final group = _images.group(frame.image);
      if (group != null) _cycleGroups.add(group);
      _cyclePublications.add(controller.captureCount);
    }
    _event({
      'kind': 'source-published',
      'scope': inner ? 'inner' : 'outer',
      'source': _source(controller, frame),
    });
  }

  Future<void> _mount() async {
    check(!_mountedStage, 'Already mounted');
    _scene = DropletSceneController();
    if (_options.scenario == 'B07') _nested = DropletSceneController();
    _phase.value = 0;
    _extent = _size;
    _cycleGroups.clear();
    _cyclePublications.clear();
    final before = _diagnostic('sceneOpticalDraw');
    setState(() => _mountedStage = true);
    await _frame();
    await _until(
      () => _sourceFrame != null && _scene!.captureCount > 0,
      'initial scene publication',
    );
    if (_options.scenario == 'B07') {
      await _until(
        () =>
            _nestedProbe.currentState?.frame != null &&
            _nested!.captureCount > 0,
        'nested publication',
      );
    }
    if (_options.scenario == 'B06') {
      await _until(
        () => (_optics()['_CohesionPainter'] ?? 0) > 0,
        'actual cohesion shader painter',
      );
    } else if (_options.scenario != 'B05') {
      await _until(
        () => _diagnostic('sceneOpticalDraw') > before,
        'actual scene optical paint',
      );
    }
    if (_options.scenario == 'B02') {
      await _until(
        () =>
            (_optics()['_RenderScenePaint'] ?? 0) == _options.shapes &&
            _diagnostic('sceneOpticalDraw') - before >= _options.shapes,
        'all independent scene optical painters/draws',
      );
    }
    _event({
      'kind': 'mount-ready',
      'source': _source(_scene!, _sourceFrame!),
      'optics': _optics(),
    });
  }

  Future<void> _unmount() async {
    _animation.stop();
    final scene = _scene, nested = _nested;
    setState(() => _mountedStage = false);
    await _frame(checkErrors: false);
    _scene = null;
    _nested = null;
    scene?.dispose();
    nested?.dispose();
    check(
      _probe.currentState == null && _nestedProbe.currentState == null,
      'Scene probe survived unmount',
    );
    _event({'kind': 'unmounted', 'images': _images.summary()});
  }

  Offset _point(GlobalKey key, {double x = .5, double y = .5}) {
    final box = key.currentContext?.findRenderObject();
    check(
      box is RenderBox && box.attached && box.hasSize,
      'Missing actual target geometry: $key',
    );
    final b = box! as RenderBox;
    final point = b.localToGlobal(Offset(b.size.width * x, b.size.height * y));
    final view = View.of(context);
    final viewport = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    check(
      point.isFinite && viewport.contains(point),
      'Target outside viewport: $key',
    );
    return point;
  }

  Rect _bounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    check(
      box is RenderBox && box.attached && box.hasSize,
      'Missing actual lens bounds',
    );
    final b = box! as RenderBox;
    return b.localToGlobal(Offset.zero) & b.size;
  }

  int _down(Offset p, String label) {
    final id = ++_pointer;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        viewId: View.of(context).viewId,
        pointer: id,
        kind: ui.PointerDeviceKind.touch,
        position: p,
        buttons: kPrimaryButton,
        timeStamp: _clock.elapsed,
      ),
    );
    _event({
      'kind': 'pointer-down',
      'label': label,
      'pointer': id,
      'x': p.dx,
      'y': p.dy,
    });
    return id;
  }

  void _move(int id, Offset previous, Offset p) {
    GestureBinding.instance.handlePointerEvent(
      PointerMoveEvent(
        viewId: View.of(context).viewId,
        pointer: id,
        kind: ui.PointerDeviceKind.touch,
        position: p,
        delta: p - previous,
        buttons: kPrimaryButton,
        timeStamp: _clock.elapsed,
      ),
    );
    _event({'kind': 'pointer-move', 'pointer': id, 'x': p.dx, 'y': p.dy});
  }

  void _up(int id, Offset p, {bool cancel = false}) {
    final time = _clock.elapsed, view = View.of(context).viewId;
    GestureBinding.instance.handlePointerEvent(
      cancel
          ? PointerCancelEvent(
              viewId: view,
              pointer: id,
              position: p,
              kind: ui.PointerDeviceKind.touch,
              timeStamp: time,
            )
          : PointerUpEvent(
              viewId: view,
              pointer: id,
              position: p,
              kind: ui.PointerDeviceKind.touch,
              timeStamp: time,
            ),
    );
    _event({
      'kind': cancel ? 'pointer-cancel' : 'pointer-up',
      'pointer': id,
      'x': p.dx,
      'y': p.dy,
    });
  }

  Future<void> _tap(GlobalKey key, String label, {double x = .5}) async {
    final p = _point(key, x: x), id = _down(p, label);
    var complete = false;
    try {
      await _wait(35);
      _up(id, p);
      complete = true;
      await _frame();
    } finally {
      if (!complete) _up(id, p, cancel: true);
    }
  }

  Future<void> _drag(
    GlobalKey key,
    String label,
    Offset delta, {
    double x = .5,
    double y = .5,
  }) async {
    var p = _point(key, x: x, y: y);
    final start = p, id = _down(p, label);
    var complete = false;
    try {
      for (var i = 1; i <= 8; i++) {
        final next = start + delta * (i / 8);
        _move(id, p, next);
        p = next;
        await _wait(22);
      }
      _up(id, p);
      complete = true;
      await _frame();
    } finally {
      if (!complete) _up(id, p, cancel: true);
    }
  }

  void _lensObservation(String label) {
    final root = _tabsRoot.currentContext;
    if (root is! Element) return;
    void visit(Element e) {
      final w = e.widget;
      if (w is DropletSurface && w.source != null && w.source!.isValid) {
        final box = e.findRenderObject();
        if (box is RenderBox && box.attached && box.hasSize) {
          final p = box.localToGlobal(Offset.zero);
          final optical = (_optics(e)['_ExplicitPainter'] ?? 0) > 0;
          if (optical) _opticalSamples++;
          _event({
            'kind': 'selection-lens',
            'label': label,
            'opticalPainter': optical,
            'sourceHandleId': _images.id(w.source!.image),
            'sourceRegion': w.source!.region.toString(),
            'x': p.dx,
            'y': p.dy,
            'w': box.size.width,
            'h': box.size.height,
          });
        }
      }
      e.visitChildElements(visit);
    }

    visit(root);
  }

  Future<void> _selection({bool preflight = false}) async {
    final initial = _selected, end = (initial + 2) % 3;
    var p = _point(_tabs[initial]);
    final id = _down(p, 'selection-reversal');
    var complete = false;
    try {
      if (preflight) {
        await _until(
          () =>
              (_optics(_tabsRoot.currentContext)['_ExplicitPainter'] ?? 0) > 0,
          'traveling tabs actual foreground shader',
        );
        _lensObservation('held-preflight');
        await _png('selection-held-preflight');
      } else {
        await _wait(70);
      }
      for (final target in [end, (initial + 1) % 3, initial, end]) {
        final to = _point(_tabs[target]), start = p;
        for (var j = 1; j <= 4; j++) {
          final next = Offset.lerp(start, to, j / 4)!;
          _move(id, p, next);
          p = next;
          await _wait(22);
        }
        await _frame();
        _lensObservation('reverse-to-$target');
      }
      _up(id, p);
      complete = true;
      await _frame();
      await _until(
        () => _selected == end,
        'selection drag commits actual callback',
        seconds: 3,
      );
      // Retarget before the released spring has settled; no fake time.
      await _tap(_tabs[initial], 'interrupt-return');
      await _until(
        () => _selected == initial,
        'interrupted native selection',
        seconds: 3,
      );
      _lensObservation('interrupted');
    } finally {
      if (!complete) _up(id, p, cancel: true);
    }
  }

  Future<List<int>> _marker(DropletSceneFrame frame) async {
    // Only preflight, never called in measured cycles. Clone while reading so
    // the async provider may legitimately replace its original handle.
    final image = frame.image.clone();
    try {
      final data = await image
          .toByteData(format: ui.ImageByteFormat.rawRgba)
          .timeout(const Duration(seconds: 10));
      check(data != null, 'No actual source pixels');
      return [for (var i = 0; i < 4; i++) data!.getUint8(i)];
    } finally {
      image.dispose();
    }
  }

  Future<
    ({List<int> rgba, List<int> textMask, int paintedEpoch, int offsetMilli})
  >
  _scrollMarker(DropletSceneFrame frame, String name) async {
    final image = frame.image.clone();
    try {
      final rgba = await image
          .toByteData(format: ui.ImageByteFormat.rawRgba)
          .timeout(const Duration(seconds: 10));
      check(rgba != null, 'Missing actual scrolling source pixels');
      // The marker occupies x=0..40 and y=0..64 of each real list row.
      final x = (12 * image.width / frame.logicalSize.width).floor();
      final y = (12 * image.height / frame.logicalSize.height).floor();
      final i = (y * image.width + x) * 4;
      final bytes = rgba!;
      final textMask = <int>[];
      final sx = image.width / frame.logicalSize.width;
      final sy = image.height / frame.logicalSize.height;
      int decodeCell(double x, double y) {
        final index = ((y * sy).floor() * image.width + (x * sx).floor()) * 4;
        check(
          bytes.getUint8(index + 3) == 255,
          'Nonopaque scroll paint marker',
        );
        return (bytes.getUint8(index) << 16) |
            (bytes.getUint8(index + 1) << 8) |
            bytes.getUint8(index + 2);
      }

      // Actual dark glyph pixels in the numbered text row, separately
      // from the saturated marker and alternating light row backgrounds.
      for (var py = (6 * sy).floor(); py < (58 * sy).floor(); py++) {
        for (var px = (56 * sx).floor(); px < (410 * sx).floor(); px++) {
          final offset = (py * image.width + px) * 4;
          if (bytes.getUint8(offset) < 70 &&
              bytes.getUint8(offset + 1) < 70 &&
              bytes.getUint8(offset + 2) < 70 &&
              bytes.getUint8(offset + 3) > 240) {
            textMask.add(py * image.width + px);
          }
        }
      }
      final png = await image
          .toByteData(format: ui.ImageByteFormat.png)
          .timeout(const Duration(seconds: 10));
      check(png != null, 'Missing scrolling source PNG');
      final encoded = png!;
      await File('${_options.output.path}/$name.png').writeAsBytes(
        encoded.buffer.asUint8List(
          encoded.offsetInBytes,
          encoded.lengthInBytes,
        ),
        flush: true,
      );
      return (
        rgba: [for (var c = 0; c < 4; c++) bytes.getUint8(i + c)],
        textMask: textMask,
        paintedEpoch: decodeCell(408, 168),
        offsetMilli: decodeCell(424, 168),
      );
    } finally {
      image.dispose();
    }
  }

  bool _scrollGenerationReady() {
    final frame = _sourceFrame;
    final witness = frame?.diagnosticSourceWitness;
    return witness != null &&
        witness['captureGeneration'] != null &&
        witness['lastDrawCaptureGeneration'] == witness['captureGeneration'] &&
        witness['capturedBoundaryPaintEpoch'] ==
            witness['observedBoundaryPaintEpoch'] &&
        witness['lastDrawCapturedBoundaryPaintEpoch'] ==
            witness['capturedBoundaryPaintEpoch'] &&
        witness['lastDrawObservedBoundaryPaintEpoch'] ==
            witness['capturedBoundaryPaintEpoch'];
  }

  Future<
    ({
      List<int> rgba,
      List<int> textMask,
      int paintedEpoch,
      int offsetMilli,
      Map<String, Object?> witness,
    })
  >
  _controlledScrollState(String name, int expectedOffsetMilli) async {
    await _until(
      () =>
          _scrollGenerationReady() &&
          _scrollPaintMarker.paintedOffsetMilli == expectedOffsetMilli,
      'settled capture generation bound to actual optical draw',
    );
    final frame = _sourceFrame!;
    final witness = frame.diagnosticSourceWitness!;
    final observedMarkerEpoch = _scrollPaintMarker.paintedEpoch;
    final region = witness['lastDrawSourceRegionPixels']! as List<double>;
    final actualRegion = Rect.fromLTWH(
      region[0],
      region[1],
      region[2],
      region[3],
    );
    final sx = frame.image.width / frame.logicalSize.width;
    final sy = frame.image.height / frame.logicalSize.height;
    check(
      actualRegion.contains(Offset(408 * sx, 168 * sy)) &&
          actualRegion.contains(Offset(424 * sx, 168 * sy)),
      'Paint marker outside actual optical sampler region',
    );
    final marker = await _scrollMarker(frame, name);
    check(
      marker.paintedEpoch == observedMarkerEpoch &&
          marker.paintedEpoch > 0 &&
          marker.offsetMilli == expectedOffsetMilli,
      'Actual captured marker pixels disagree with observed controlled paint',
    );
    return (
      rgba: marker.rgba,
      textMask: marker.textMask,
      paintedEpoch: marker.paintedEpoch,
      offsetMilli: marker.offsetMilli,
      witness: witness,
    );
  }

  void _independentObservation() {
    final bounds = _independentKeys.map(_bounds).toList();
    final optics = _optics();
    final stage = _bounds(_stage);
    check(
      bounds.length == _options.shapes &&
          bounds.every(
            (r) =>
                stage.contains(r.topLeft) &&
                stage.contains(r.bottomRight - const Offset(.01, .01)),
          ) &&
          bounds.toSet().length == bounds.length &&
          (optics['_RenderScenePaint'] ?? 0) == _options.shapes,
      'Missing independent optical surfaces or clipped/duplicate geometry',
    );
    var overlaps = 0;
    for (var i = 0; i < bounds.length; i++) {
      for (var j = i + 1; j < bounds.length; j++) {
        if (bounds[i].overlaps(bounds[j])) overlaps++;
      }
    }
    check(
      _options.density == 'dense' ? overlaps > 0 : overlaps == 0,
      'Independent density geometry mismatch',
    );
    _independentSamples++;
    _event({
      'kind': 'independent-surface-observation',
      'count': bounds.length,
      'density': _options.density,
      'overlappingPairs': overlaps,
      'bounds': bounds.map((r) => [r.left, r.top, r.width, r.height]).toList(),
      'source': _source(_scene!, _sourceFrame!),
      'optics': optics,
    });
  }

  void _movingObservation() {
    final frame = _sourceFrame!, handle = _images.id(frame.image);
    final rect = _bounds(_movingLens);
    check(
      handle != null &&
          handle == _retainedHandle &&
          _scene!.captureCount == _retainedCaptures &&
          (_optics()['_RenderScenePaint'] ?? 0) == 1,
      'Moving lens replaced retained full source or lost optical painter',
    );
    _movingMinX = math.min(_movingMinX ?? rect.left, rect.left);
    _movingMaxX = math.max(_movingMaxX ?? rect.left, rect.left);
    _movingSamples++;
    _event({
      'kind': 'moving-full-source-lens',
      'bounds': [rect.left, rect.top, rect.width, rect.height],
      'source': _source(_scene!, frame),
      'capturePolicy': 'full-source',
    });
  }

  Future<void> _scrollStep() async {
    final before = _sourceScroll.offset;
    final position = _sourceScroll.position;
    final delta = _options.speed == 'fast' ? 160.0 : 32.0;
    if (before + delta >= position.maxScrollExtent) _scrollDirection = -1;
    if (before - delta <= position.minScrollExtent) _scrollDirection = 1;
    final target = (before + delta * _scrollDirection)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    await _sourceScroll
        .animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.linear,
        )
        .timeout(const Duration(seconds: 10));
    final actual = _sourceScroll.offset;
    check(
      (actual - before).abs() > 1,
      'Actual background ScrollPosition did not move',
    );
    _scrollSamples++;
    _event({
      'kind': 'scrolling-source-observation',
      'speed': _options.speed,
      'offsetBefore': before,
      'offsetAfter': actual,
      'requestedLogicalDelta': delta,
      'latestActualMarkerPaintEpoch': _scrollPaintMarker.paintedEpoch,
      'latestActualMarkerPaintOffsetMilli':
          _scrollPaintMarker.paintedOffsetMilli,
      'sourceAgeFrames': null,
      'source': _source(_scene!, _sourceFrame!),
      'optics': _optics(),
    });
  }

  Future<void> _png(String name) async {
    final boundary =
        _stage.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary
        .toImage(pixelRatio: View.of(context).devicePixelRatio)
        .timeout(const Duration(seconds: 15));
    try {
      final data = await image
          .toByteData(format: ui.ImageByteFormat.png)
          .timeout(const Duration(seconds: 15));
      check(data != null, 'No preflight PNG');
      final file = File('${_options.output.path}/$name.png');
      check(!file.existsSync(), 'Duplicate preflight PNG');
      await file.writeAsBytes(
        data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      _event({
        'kind': 'preflight-png',
        'file': '$name.png',
        'width': image.width,
        'height': image.height,
      });
    } finally {
      image.dispose();
    }
  }

  Future<void> _preflight() async {
    if (_options.scenario == 'B02') {
      _independentObservation();
    } else if (_options.scenario == 'B03') {
      _retainedHandle = _images.id(_sourceFrame!.image);
      _retainedCaptures = _scene!.captureCount;
      _movingObservation();
      await _animation.animateTo(1, duration: const Duration(seconds: 1));
      await _frame();
      _movingObservation();
      check(
        _movingMaxX! - _movingMinX! > 200,
        'Missing actual moving lens travel',
      );
      await _png('moving-lens-right-preflight');
      await _animation.animateTo(0, duration: const Duration(seconds: 1));
    } else if (_options.scenario == 'B04') {
      final initial = _sourceFrame!;
      final firstId = _images.id(initial.image), before = _scene!.captureCount;
      final first = await _controlledScrollState('scroll-source-row0', 0);
      _sourceScroll.jumpTo(64);
      await _until(
        () =>
            _scene!.captureCount > before &&
            _sourceFrame != null &&
            _images.id(_sourceFrame!.image) != firstId,
        'actual scrolling source publication',
      );
      final next = await _controlledScrollState('scroll-source-row1', 64000);
      check(
        listEquals(first.rgba, [255, 0, 0, 255]) &&
            listEquals(next.rgba, [0, 0, 255, 255]) &&
            first.textMask.length > 50 &&
            next.textMask.length > 50 &&
            !listEquals(first.textMask, next.textMask) &&
            next.paintedEpoch > first.paintedEpoch &&
            (next.witness['captureGeneration']! as int) >
                (first.witness['captureGeneration']! as int) &&
            (next.witness['capturedBoundaryPaintEpoch']! as int) >
                (first.witness['capturedBoundaryPaintEpoch']! as int),
        'Actual scrolled source marker/text mismatch',
      );
      _event({
        'kind': 'scroll-source-preflight',
        'offset': _sourceScroll.offset,
        'beforeMarkerRgba': first.rgba,
        'afterMarkerRgba': next.rgba,
        'beforeHandleId': firstId,
        'beforeDarkGlyphPixels': first.textMask.length,
        'afterDarkGlyphPixels': next.textMask.length,
        'glyphMaskChanged': true,
        'beforeMarkerPaintEpoch': first.paintedEpoch,
        'afterMarkerPaintEpoch': next.paintedEpoch,
        'beforeMarkerOffsetMilli': first.offsetMilli,
        'afterMarkerOffsetMilli': next.offsetMilli,
        'beforeGenerationWitness': first.witness,
        'afterGenerationWitness': next.witness,
        'sourceAgeFrames': null,
        'afterSource': _source(_scene!, _sourceFrame!),
      });
    } else if (_options.scenario == 'B05') {
      await _selection(preflight: true);
      check(
        _opticalSamples > 0 && _selectionCalls >= 2,
        'No real traveling-lens/callback evidence',
      );
    } else if (_options.scenario == 'B06') {
      _cohesionObservation();
      await _png('merge-preflight');
      await _animation.animateTo(1, duration: const Duration(seconds: 2));
      await _frame();
      _cohesionObservation();
      await _png('separated-preflight');
      check(
        _mergeSamples > 0 && _separateSamples > 0,
        'Missing actual separated/merged geometry samples',
      );
      await _animation.animateTo(0, duration: const Duration(seconds: 2));
    } else if (_options.scenario == 'B07') {
      final outer = _sourceFrame!, inner = _nestedProbe.currentState!.frame!;
      check(
        !outer.image.isCloneOf(inner.image),
        'Nested source reused outer image',
      );
      final outerPixels = await _marker(outer),
          innerPixels = await _marker(inner);
      check(
        listEquals(outerPixels, [255, 0, 0, 255]) &&
            listEquals(innerPixels, [0, 255, 0, 255]),
        'Nested source ancestry marker mismatch',
      );
      _event({
        'kind': 'nested-source-preflight',
        'outer': _source(_scene!, outer),
        'inner': _source(_nested!, inner),
        'outerMarkerRgba': outerPixels,
        'innerMarkerRgba': innerPixels,
        'distinctUnderlyingImages': true,
        'ancestry': 'nearest explicit scene; not composed foreground',
      });
      _overlapObservation();
    } else if (_options.scenario == 'B08') {
      final first = _sourceFrame!;
      final before = _scene!.captureCount, pixels = await _marker(first);
      _phase.value = 1;
      _scene!.invalidate();
      await _until(
        () => _scene!.captureCount > before && _sourceFrame != null,
        'animated source recapture',
      );
      final second = _sourceFrame!, next = await _marker(second);
      check(
        listEquals(pixels, [255, 0, 0, 255]) &&
            listEquals(next, [0, 0, 255, 255]) &&
            !first.image.isCloneOf(second.image),
        'Animated source marker/identity did not change',
      );
      _event({
        'kind': 'dynamic-source-preflight',
        'oldMarkerRgba': pixels,
        'newMarkerRgba': next,
        'newSource': _source(_scene!, second),
        'priorCaptureCount': before,
      });
    } else if (_mixedMode) {
      await _wait(500);
      await _mixedCycle(preflight: true);
    }
    await _png('stage-preflight');
  }

  Future<void> _lifecycle({bool preflight = false}) async {
    final watch = Stopwatch()..start();
    await _mount();
    final first = _sourceFrame!, firstGroup = _images.group(first.image);
    final firstCount = _scene!.captureCount;
    final initialEvidence = _source(_scene!, first);
    final before = _diagnostic('sceneOpticalDraw');
    check(firstGroup != null, 'Missing actual initial image clone-group');
    if (preflight) await _png('lifecycle-mounted-preflight');
    setState(() => _extent = _resized);
    await _frame();
    await _until(
      () =>
          _scene!.captureCount > firstCount &&
          _sourceFrame?.logicalSize == _resized &&
          _diagnostic('sceneOpticalDraw') > before,
      'resized source and actual optical draw',
    );
    final second = _sourceFrame!, secondGroup = _images.group(second.image);
    check(
      secondGroup != null &&
          secondGroup != firstGroup &&
          !first.image.isCloneOf(second.image),
      'Resize did not replace actual source allocation',
    );
    final resizedEvidence = _source(_scene!, second);
    if (preflight) await _png('lifecycle-resized-preflight');
    final captured = _scene!.captureCount;
    check(
      _cyclePublications.length == captured &&
          _cycleGroups.contains(firstGroup) &&
          _cycleGroups.contains(secondGroup),
      'Missing scene publication identity in lifecycle cycle',
    );
    final groups = _cycleGroups.toList()..sort();
    await _unmount();
    await _until(
      () => groups.every(_images.groupClosed),
      'all observed handles of every published source clone group disposed',
    );
    final remaining = 300 - watch.elapsedMilliseconds;
    if (remaining > 0) await _wait(remaining);
    _event({
      'kind': 'lifecycle-cycle',
      'cycle': _cycle,
      'initial': initialEvidence,
      'resized': resizedEvidence,
      'initialCaptureCount': firstCount,
      'publishedCaptureCount': captured,
      'publishedGroups': groups,
      'allPublishedGroupsClosed': true,
      'cycleWallUs': watch.elapsedMicroseconds,
      'images': _images.summary(),
      'rssBytes': ProcessInfo.currentRss,
    });
  }

  Future<void> _mixedCycle({bool preflight = false}) async {
    final page = _mixed.currentState!;
    final start = page.callbacks;
    final oldMenu = page.menuSelections, oldDialogs = page.dialogResults;
    final oldScroll = page.scroll.offset;
    await _drag(
      page.listKey,
      'scroll-cards',
      Offset(0, oldScroll < 100 ? -125 : 125),
      x: .7,
      y: .65,
    );
    await _wait(90);
    check(
      (page.scroll.offset - oldScroll).abs() > 10,
      'Native scroll did not move',
    );
    final sw = page.enabled,
        cb = page.checked,
        nav = page.destination,
        slider = page.slider;
    await _tap(page.switchKey, 'switch');
    await _tap(page.checkKey, 'checkbox');
    await _tap(page.sliderKey, 'slider', x: slider > 0.5 ? 0.2 : 0.8);
    await _tap(page.navKeys[1 - nav], 'navigation');
    check(
      page.enabled != sw &&
          page.checked != cb &&
          page.destination != nav &&
          (page.slider - slider).abs() > .05,
      'Native mixed controls did not change',
    );
    await _tap(page.popoverKey, 'open-popover');
    await _until(
      () => page.menu.isOpen && page.menuItemKey.currentContext != null,
      'native popover open',
    );
    await _until(
      () => (_optics()['_CohesionPainter'] ?? 0) > 0,
      'popover optical painter',
    );
    _event({
      'kind': 'mixed-popover-open',
      'optics': _optics(),
      'source': _source(_scene!, _sourceFrame!),
    });
    if (preflight) await _png('mixed-popover-preflight');
    await _tap(page.menuItemKey, 'choose-popover-entry');
    await _until(
      () => !page.menu.isOpen && page.menuSelections == oldMenu + 1,
      'popover selection callback',
    );
    await _wait(240);
    await _tap(page.dialogKey, 'open-dialog');
    await _until(
      () => page.closeDialogKey.currentContext != null,
      'actual dialog route',
    );
    await _wait(430);
    await _until(
      () =>
          page.dialogPanelKey.currentContext != null &&
          (_optics(page.dialogPanelKey.currentContext)['_RenderScenePaint'] ??
                  0) >
              0,
      'Actual dialog-scoped scene shader',
    );
    _event({
      'kind': 'mixed-dialog-open',
      'optics': _optics(page.dialogPanelKey.currentContext),
    });
    if (preflight) await _png('mixed-dialog-preflight');
    await _tap(page.closeDialogKey, 'close-dialog');
    await _until(
      () => !page.dialogOpen && page.closeDialogKey.currentContext == null,
      'native dialog result and removal',
    );
    check(
      page.callbacks >= start + 7 &&
          page.menuSelections == oldMenu + 1 &&
          page.dialogResults == oldDialogs + 1,
      'Missing mixed app callbacks',
    );
    _event({
      'kind': 'mixed-cycle',
      'cycle': _cycle,
      'callbacks': page.callbacks - start,
      'scrollBefore': oldScroll,
      'scrollAfter': page.scroll.offset,
      'switch': page.enabled,
      'checked': page.checked,
      'slider': page.slider,
      'navigation': page.destination,
      'popoverSelections': page.menuSelections,
      'dialogResults': page.dialogResults,
      'source': _source(_scene!, _sourceFrame!),
      'optics': _optics(),
      'rssBytes': ProcessInfo.currentRss,
    });
  }

  void _cohesionObservation() {
    final root = _stage.currentContext;
    DropletCohesionSurface? surface;
    void visit(Element e) {
      if (e.widget is DropletCohesionSurface) {
        surface = e.widget as DropletCohesionSurface;
      }
      e.visitChildElements(visit);
    }

    if (root is Element) visit(root);
    final body = surface ?? (throw StateError('Missing real cohesion body'));
    check(
      body.source.isValid &&
          body.geometry.shapes.length == _options.shapes &&
          (_optics()['_CohesionPainter'] ?? 0) > 0,
      'Missing real cohesion body',
    );
    final shapes = body.geometry.shapes;
    final centerA = shapes[0].bounds.center, centerB = shapes[1].bounds.center;
    final gap = body.geometry.distanceTo(Offset.lerp(centerA, centerB, .5)!);
    if (gap < 0) _mergeSamples++;
    if (gap > 0) _separateSamples++;
    _event({
      'kind': 'cohesion-geometry',
      'actualShapeCount': shapes.length,
      'actualShapeBounds': shapes.map((s) => s.bounds.toString()).toList(),
      'analyticMidpointSignedDistance': gap,
      'sourceHandleId': _images.id(body.source.image),
      'smoothness': body.geometry.smoothness,
      'opticalPainter': true,
    });
  }

  void _overlapObservation() {
    final outerA = _bounds(_outerA),
        outerB = _bounds(_outerB),
        inner = _bounds(_innerLens);
    final area = outerA.intersect(outerB);
    final innerArea = outerB.intersect(inner);
    if (!area.isEmpty && !innerArea.isEmpty) _overlapSamples++;
    final frame = _sourceFrame!, nested = _nestedProbe.currentState!.frame!;
    check(
      !frame.image.isCloneOf(nested.image),
      'Nearest nested source identity collapsed',
    );
    _event({
      'kind': 'nested-overlap-geometry',
      'outerA': outerA.toString(),
      'outerB': outerB.toString(),
      'inner': inner.toString(),
      'outerOverlap': area.isEmpty ? 0 : area.width * area.height,
      'outerInnerOverlap': innerArea.isEmpty
          ? 0
          : innerArea.width * innerArea.height,
      'distinctSceneImages': true,
      'outer': _source(_scene!, frame),
      'nested': _source(_nested!, nested),
    });
  }

  Future<void> _step() async {
    switch (_options.scenario) {
      case 'B02':
        await _wait(200);
        _independentObservation();
        break;
      case 'B03':
        await _wait(200);
        _movingObservation();
        break;
      case 'B04':
        await _scrollStep();
        break;
      case 'B05':
        await _selection();
        break;
      case 'B06':
      case 'B07':
      case 'B08':
        await _wait(200);
        final frame = _sourceFrame;
        check(frame != null, 'No source frame during workload');
        if (_options.scenario == 'B06') _cohesionObservation();
        if (_options.scenario == 'B07') _overlapObservation();
        _event({
          'kind': 'animated-observation',
          'animationValue': _animation.value,
          'source': _source(_scene!, frame!),
          'optics': _optics(),
          if (_nested != null && _nestedProbe.currentState?.frame != null)
            'nestedSource': _source(
              _nested!,
              _nestedProbe.currentState!.frame!,
            ),
        });
        break;
      case 'B09':
      case 'B12':
        await _mixedCycle();
        break;
      case 'B11':
        await _lifecycle();
        break;
    }
    _cycle++;
  }

  Future<void> _coldFirstUse(double? budget) async {
    // This process has not mounted or precached any liquid shader. Report
    // observed Dart-side readiness milestones, not GPU pipeline timing.
    _window = 'cold-first-use';
    DropletRenderDiagnostics.reset();
    final begin = _clock.elapsedMicroseconds;
    _windowAfterUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    await _mount();
    final ready = _clock.elapsedMicroseconds;
    check(
      _firstPublicationUs != null &&
          _firstPublicationUs! >= begin &&
          _firstPublicationUs! <= ready &&
          _diagnostic('sceneOpticalDraw') > 0,
      'Missing cold source publication/optical readiness',
    );
    final firstSource = _source(_scene!, _sourceFrame!);
    final before = _diagnostic('sceneOpticalDraw');
    final interactionStart = _clock.elapsedMicroseconds;
    await _tap(_coldTap, 'cold-first-interaction');
    await _until(
      () => _coldInteractions == 1 && _diagnostic('sceneOpticalDraw') > before,
      'first hit-tested interaction and optical repaint',
    );
    final end = _clock.elapsedMicroseconds;
    _windowThroughUs =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    _report['coldFirstUse'] = {
      'mountRequestedUs': begin,
      'firstSourcePublishedUs': _firstPublicationUs,
      'firstOpticalReadyObservedUs': ready,
      'firstInteractionRequestedUs': interactionStart,
      'firstInteractionOpticalObservedUs': end,
      'mountToSourceUs': _firstPublicationUs! - begin,
      'mountToOpticalReadyObservedUs': ready - begin,
      'firstInteractionWallUs': end - interactionStart,
      'firstInteractionCallbacks': _coldInteractions,
      'source': firstSource,
      'precacheCalls': 0,
      'warmupSeconds': 0,
      'scope': 'Dart entry elapsed and observed source/paint/callback readiness; no GPU completion or presentation; OS/driver caches not flushed.',
    };
    _report['elapsedUs'] = end - begin;
    _report['actualWarmupUs'] = 0;
    _report['completedMeasuredCycles'] = 1;
    _report['measurementDiagnostics'] = DropletRenderDiagnostics.snapshot();
    _report['measurementImages'] = _images.summary();
    _collect = false;
    _window = 'cold-artifact';
    await _png('cold-first-interaction');
    _sample('cold-end');
    _window = 'drain';
    await _wait(1500);
    // Late delivery is valid, but a startup or artifact-only batch is not
    // evidence of a frame submitted during first use.
    _finishFrameSummary(budget);
  }

  void _onTimings(List<ui.FrameTiming> batch) {
    for (final f in batch) {
      if (++_frameCount > 500000) {
        if (!_errors.contains('frame limit exceeded')) {
          _errors.add('frame limit exceeded');
        }
        return;
      }
      final build = f.buildDuration.inMicroseconds,
          raster = f.rasterDuration.inMicroseconds,
          total = f.totalSpan.inMicroseconds;
      final vsyncUs = f.timestampInMicroseconds(ui.FramePhase.vsyncStart);
      _frameRows.add((
        vsyncUs: vsyncUs,
        buildUs: build,
        rasterUs: raster,
        totalUs: total,
      ));
      _timings.writeln(
        jsonEncode({
          'callbackElapsedUs': _clock.elapsedMicroseconds,
          'callbackWindow': _collect ? 'measurement' : 'drain',
          'vsyncUs': vsyncUs,
          'buildStartUs': f.timestampInMicroseconds(ui.FramePhase.buildStart),
          'buildFinishUs': f.timestampInMicroseconds(ui.FramePhase.buildFinish),
          'rasterStartUs': f.timestampInMicroseconds(ui.FramePhase.rasterStart),
          'rasterFinishUs': f.timestampInMicroseconds(
            ui.FramePhase.rasterFinish,
          ),
          'buildUs': build,
          'rasterUs': raster,
          'totalUs': total,
        }),
      );
      if (!_collect) {
        _drainCount++;
      }
    }
  }

  void _finishFrameSummary(double? budget) {
    final after = _windowAfterUs, through = _windowThroughUs;
    check(
      after != null && through != null && through > after,
      'Missing actual engine frame timestamp boundaries',
    );
    final selected = _frameRows
        .where((row) => row.vsyncUs > after! && row.vsyncUs <= through!)
        .toList();
    final beforeCount = _frameRows.where((row) => row.vsyncUs <= after!).length;
    final afterCount = _frameRows.where((row) => row.vsyncUs > through!).length;
    check(
      _frameRows.length == _frameCount &&
          selected.length + beforeCount + afterCount == _frameCount,
      'FrameTiming inventory mismatch',
    );
    _report['frameTimingWindow'] = {
      'afterUs': after,
      'throughUs': through,
      'selectedFrames': selected.length,
      'excludedBeforeOrAtStart': beforeCount,
      'excludedAfterEnd': afterCount,
      'note': 'Engine vsync timestamps (after, through]; raw callback delivery labels are not measurement membership. Late callback batches included; no presentation claim.',
    };
    _report['frameSummary'] = {
      'build': _stats(selected.map((row) => row.buildUs).toList(), budget),
      'raster': _stats(selected.map((row) => row.rasterUs).toList(), budget),
      'totalSpan': _stats(selected.map((row) => row.totalUs).toList(), null),
      'drainFrames': _drainCount,
      'rawFrames': _frameCount,
    };
    check(
      selected.isNotEmpty,
      'No actual FrameTiming in engine timestamp window',
    );
  }

  Map<String, Object?> _stats(List<int> values, double? budget) {
    if (values.isEmpty) return {'count': 0};
    final sorted = [...values]..sort();
    int pct(double p) => sorted[(sorted.length * p).ceil() - 1];
    return {
      'count': sorted.length,
      'p50Us': pct(.5),
      'p95Us': pct(.95),
      'p99Us': pct(.99),
      'maxUs': sorted.last,
      if (budget != null)
        'overThreadBudget': sorted.where((v) => v > budget).length,
    };
  }

  void _sample(String label) => _event({
    'kind': 'resource-sample',
    'label': label,
    'rssBytes': ProcessInfo.currentRss,
    'maxRssBytes': ProcessInfo.maxRss,
    'images': _images.summary(),
    'diagnostics': DropletRenderDiagnostics.snapshot(),
    'sourceInvalidationRequests': _phaseRequests,
    'captureCount': _scene?.captureCount,
    'nestedCaptureCount': _nested?.captureCount,
  });

  Future<void> _run() async {
    var exitCode = 1;
    var timingRegistered = false;
    _report.addAll({
      'schemaVersion': 1,
      'status': 'running',
      'scenario': _options.scenario,
      'implementation': 'droplets_ui-native-extended-profile',
      'profile': kProfileMode,
      'startedUtc': DateTime.now().toUtc().toIso8601String(),
      'pid': pid,
      'exe': Platform.resolvedExecutable,
      'dartVm': Platform.version,
      'os': Platform.operatingSystemVersion,
      'hostIdentity': 'host-identity.json',
      'args': _options.entrypointArgs,
      'configuration': {
        'quality': 'reference',
        'seed': _seed,
        'stageWidth': _size.width,
        'stageHeight': _size.height,
        'requestedSeconds': _options.seconds,
        'warmupSeconds': _options.warmup,
        'trial': _options.trial,
        'materialTint': '0x28FFFFFF',
        'blurSigma': 3,
        if (_mixedMode) 'listItems': 48,
        if (_options.scenario == 'B11') 'resizeLogical': [480, 320],
        if (_options.scenario == 'B08') 'sourceUpdateIntervalMs': 80,
        if ({'B02', 'B06'}.contains(_options.scenario))
          'shapes': _options.shapes,
        if (_options.scenario == 'B02') ...{
          'density': _options.density,
          'surfaceSizeLogical': [44, 30],
        },
        if (_options.scenario == 'B03') 'capturePolicy': 'full-source',
        if (_options.scenario == 'B04') ...{
          'speed': _options.speed,
          'rowHeightLogical': 64,
          'requestedPixelsPerSecond': _options.speed == 'fast' ? 800 : 160,
        },
      },
      'limitations': [
        'Profile FrameTiming build/raster/total spans and Dart capture events; not GPU execution or actual presentation.',
        'FrameTiming summary uses engine vsync timestamp window; raw callback delivery labels are retained separately. No claim of missed display deadlines.',
        'RSS is process memory including instrumentation, not GPU memory; image events are observed Dart handles/clones, not GPU allocation bytes.',
        'Actual Flutter hit-tested synthetic pointer events, not physical input latency.',
        'No thermal, energy, GPU clocks or presentation metrics measured by this driver.',
        if (_options.scenario == 'B05') 'Actual lens observations only; paint isolation counter for independent labels unavailable.',
        if (_options.scenario == 'B02') 'Independent scene surfaces share full-source capture; dense overlaps do not merge or sample composed foreground.',
        if (_options.scenario == 'B03') 'Full-source retained capture only; production regional reservation/invalidation unsupported in this driver.',
        if (_options.scenario == 'B04') 'Actual scrolling background, painted RGB24 epoch/offset marker, controlled captured pixels and actual optical draw generation. Boundary paint epochs do not observe all retained descendant layer changes; sourceAgeFrames remains null. No GPU sampling/presentation or current-frame proof.',
        if (_options.scenario == 'B10') 'Fresh process, no application shader precache or warmup; OS/driver caches not cleared; no GPU pipeline compilation or presentation timing.',
        if (_options.scenario == 'B06')
          'Cohesion supports maximum five shapes; no larger unsupported group.',
        if (_options.scenario == 'B07') 'Nested independent nearest scene plus overlap; not arbitrary ordered composed-layer refraction or measured GPU pass/copy count.',
        if (_options.scenario == 'B08') 'Asynchronous retained Flutter source; no continuous current-frame/age proof. External video/texture unsupported in this driver.',
        if (_options.scenario == 'B11') 'Actual scene layout resize only; OS rotation/background/resume not stimulated. Actual lifecycle/metrics callbacks recorded if they occur.',
        if (_mixedMode) 'Static wallpaper scene, scrolling foreground cards and native controls/nav/popover/dialog; not a matched competitor scene.',
      ],
    });
    try {
      final view = View.of(context), dpr = View.of(context).devicePixelRatio;
      final refresh = view.display.refreshRate;
      final budget = refresh.isFinite && refresh > 0 ? 1000000 / refresh : null;
      _report['display'] = {
        'physicalWidth': view.physicalSize.width,
        'physicalHeight': view.physicalSize.height,
        'dpr': dpr,
        'reportedRefreshHz': budget == null ? null : refresh,
      };
      _report['supportsBackdropShaderFilter'] =
          DropletCapabilities.supportsBackdrop;
      _report['rendererBackend'] = null;
      _report['diagnosticsEnabled'] = DropletRenderDiagnostics.enabled;
      check(
        view.physicalSize.width / dpr >= _size.width &&
            view.physicalSize.height / dpr >= _size.height,
        'Native window too small for exact stage; no scale-to-fit',
      );
      check(
        !(MediaQuery.maybeOf(context)?.disableAnimations ?? false) &&
            !(MediaQuery.maybeOf(context)?.highContrast ?? false),
        'Reduced-motion/high-contrast run is not this profile',
      );
      await File('${_options.output.path}/report.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert(_report),
        flush: true,
      );
      if (_options.scenario == 'B10') {
        SchedulerBinding.instance.addTimingsCallback(_onTimings);
        timingRegistered = true;
        _collect = true;
        await _coldFirstUse(budget);
        SchedulerBinding.instance.removeTimingsCallback(_onTimings);
        timingRegistered = false;
      } else {
        await DropletSurface.precache(_material, explicitSource: true);
        await DropletCohesionSurface.precache(_material);
        _window = 'preflight';
        if (_options.scenario == 'B11') {
          await _lifecycle(preflight: true);
        } else {
          await _mount();
          await _preflight();
        }
        _window = 'warmup';
        if (_animated) _animation.repeat(reverse: true);
        final warm = Stopwatch()..start();
        if (_options.scenario == 'B11') {
          // Lifecycle cycles are the measured B11 workload. Warm up the
          // already-created shaders without consuming any of the 100 cycles.
          await _wait(_options.warmup * 1000);
        } else {
          while (warm.elapsed < Duration(seconds: _options.warmup)) {
            await _step();
          }
        }
        _report['actualWarmupUs'] = warm.elapsedMicroseconds;
        if (_animated) _animation.stop();
        await _wait(1500);
        _sample('before-measurement');
        _report['beforeMeasurementImages'] = _images.summary();
        DropletRenderDiagnostics.reset();
        _phaseRequests = 0;
        _cycle = 0;
        _opticalSamples = 0;
        _mergeSamples = 0;
        _separateSamples = 0;
        _overlapSamples = 0;
        _independentSamples = 0;
        _movingSamples = 0;
        _scrollSamples = 0;
        _movingMinX = null;
        _movingMaxX = null;
        _window = 'measurement';
        SchedulerBinding.instance.addTimingsCallback(_onTimings);
        timingRegistered = true;
        _collect = true;
        _windowAfterUs = SchedulerBinding
            .instance
            .currentSystemFrameTimeStamp
            .inMicroseconds;
        final watch = Stopwatch()..start();
        if (_animated) _animation.repeat(reverse: true);
        var lastSample = 0;
        while (_options.scenario == 'B11'
            ? _cycle < 100
            : watch.elapsed < Duration(seconds: _options.seconds)) {
          await _step();
          if (watch.elapsedMilliseconds - lastSample >= 5000) {
            lastSample = watch.elapsedMilliseconds;
            _sample('periodic');
            await _events.flush();
            await _timings.flush();
          }
        }
        watch.stop();
        _windowThroughUs = SchedulerBinding
            .instance
            .currentSystemFrameTimeStamp
            .inMicroseconds;
        _collect = false;
        _animation.stop();
        _report['elapsedUs'] = watch.elapsedMicroseconds;
        _report['completedMeasuredCycles'] = _cycle;
        _report['measurementDiagnostics'] = DropletRenderDiagnostics.snapshot();
        _report['measurementImages'] = _images.summary();
        _report['measurementSourceInvalidations'] = _phaseRequests;
        _report['measurementSelectionOpticalSamples'] = _opticalSamples;
        _report['measurementGeometrySamples'] = {
          'merged': _mergeSamples,
          'separated': _separateSamples,
          'nestedOverlap': _overlapSamples,
        };
        if (_options.scenario == 'B02') {
          _report['independentSamples'] = _independentSamples;
        }
        if (_options.scenario == 'B03') {
          _report['movingFullSource'] = {
            'samples': _movingSamples,
            'minX': _movingMinX,
            'maxX': _movingMaxX,
            'initialCaptureCount': _retainedCaptures,
            'finalCaptureCount': _scene!.captureCount,
            'retainedHandleId': _retainedHandle,
            'regionalReservationSupported': false,
          };
        }
        if (_options.scenario == 'B04') {
          _report['scrollingSamples'] = _scrollSamples;
          final equal = _diagnostic('sceneDrawCaptureEpochEqual');
          final behind = _diagnostic('sceneDrawCaptureEpochBehind');
          final unknown = _diagnostic('sceneDrawCaptureEpochUnknown');
          final draws = _diagnostic('sceneOpticalDraw');
          check(
            draws > 0 &&
                equal + behind > 0 &&
                equal + behind + unknown == draws,
            'Missing or inconsistent measured optical generation observations',
          );
          _report['scrollingDrawGeneration'] = {
            'actualOpticalDraws': draws,
            'equalObservedBoundaryPaintEpoch': equal,
            'behindObservedBoundaryPaintEpoch': behind,
            'unknown': unknown,
            'sourceAgeFrames': null,
            'scope': 'Capture request epoch relative to observed boundary paint at draw recording, not actual frame age.',
          };
        }
        final publishedDuringMeasurement = _diagnostic('capturePublished');
        final opticalDrawsDuringMeasurement = _diagnostic('sceneOpticalDraw');
        if (_sourceFrame != null) {
          _report['finalMeasuredSource'] = _source(_scene!, _sourceFrame!);
        }
        if (_nestedProbe.currentState?.frame != null) {
          _report['finalNestedSource'] = _source(
            _nested!,
            _nestedProbe.currentState!.frame!,
          );
        }
        _sample('measurement-end');
        _window = 'drain';
        await _wait(1500);
        SchedulerBinding.instance.removeTimingsCallback(_onTimings);
        timingRegistered = false;
        check(
          watch.elapsed >= Duration(seconds: _options.seconds),
          'Measured duration too short',
        );
        _finishFrameSummary(budget);
        check(
          _options.scenario != 'B05' || _opticalSamples > 0,
          'No measured optical selection lens',
        );
        check(
          _options.scenario != 'B02' ||
              _independentSamples > 0 &&
                  opticalDrawsDuringMeasurement >= _options.shapes,
          'No measured independent optical draws',
        );
        check(
          _options.scenario != 'B03' ||
              _movingSamples > 1 &&
                  _movingMaxX! - _movingMinX! > 200 &&
                  publishedDuringMeasurement == 0 &&
                  _scene!.captureCount == _retainedCaptures,
          'Moving full-source reuse/travel failed',
        );
        check(
          _options.scenario != 'B04' ||
              _scrollSamples > 0 &&
                  _phaseRequests > 0 &&
                  publishedDuringMeasurement > 0,
          'Missing measured scrolling source recapture',
        );
        check(
          _options.scenario != 'B06' ||
              (_mergeSamples > 0 && _separateSamples > 0),
          'Missing measured merge/separation',
        );
        check(
          _options.scenario != 'B07' || _overlapSamples > 0,
          'Missing measured actual overlap',
        );
        check(
          _options.scenario != 'B08' ||
              _phaseRequests > 0 && publishedDuringMeasurement > 0,
          'No measured animated recapture',
        );
        check(
          _options.scenario != 'B11' || _cycle == 100,
          'Incorrect measured lifecycle count',
        );
      }
      _window = 'teardown';
      if (_mountedStage) await _unmount();
      await _wait(300);
      _sample('post-unmount');
      check(_images.intact, 'Image hooks replaced during profile');
      check(_errors.isEmpty, 'Runtime errors during measurement');
      _report['status'] = 'completed-measurement';
      exitCode = 0;
    } catch (error, stack) {
      _report['status'] = 'failed';
      _report['error'] = '$error';
      _report['stack'] = '$stack';
    } finally {
      _collect = false;
      _animation.stop();
      if (timingRegistered) {
        SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      }
      if (_mountedStage) {
        try {
          await _unmount();
        } catch (error) {
          _errors.add('cleanup: $error');
        }
      }
      _window = 'finished';
      _report['finalImages'] = _images.summary();
      _report['errors'] = _errors;
      _report['finishedUtc'] = DateTime.now().toUtc().toIso8601String();
      _report['rawTrace'] = {
        'frames': 'frames.ndjson',
        'events': 'events.ndjson',
      };
      _report['unavailableMetrics'] = {
        'gpuP95Ms': null,
        'presentedFrames': null,
        'missedPresentationRate': null,
        'managedGpuBytes': null,
        'energyJoules': null,
        'thermalState': null,
        'sourceAgeFrames': null,
      };
      if (_errors.isNotEmpty) {
        _report['status'] = 'failed';
        exitCode = 1;
      }
      _images.restore();
      _closed = true;
      try {
        await _events.flush();
        await _events.close();
        await _timings.flush();
        await _timings.close();
      } catch (error) {
        _report['status'] = 'failed';
        _report['traceError'] = '$error';
        exitCode = 1;
      }
      await File('${_options.output.path}/report.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert(_report),
        flush: true,
      );
      stderr.writeln(
        'NATIVE_EXTENDED_PROFILE ${_report['status']} ${_options.output.path}',
      );
      exit(exitCode);
    }
  }

  Widget _cohesion() => Builder(
    builder: (context) {
      final frames = DropletSceneFrame.maybeOf(context);
      if (frames == null) return const SizedBox.expand();
      return ValueListenableBuilder<DropletSceneFrame?>(
        valueListenable: frames,
        builder: (context, frame, _) {
          if (frame == null) return const SizedBox.expand();
          return AnimatedBuilder(
            animation: _animation,
            builder: (context, _) {
              final separation = 36 + 64 * _animation.value;
              final shapes = List.generate(
                _options.shapes,
                (i) => DropletCohesionShape.circle(
                  center: Offset(
                    _extent.width / 2 +
                        (i - (_options.shapes - 1) / 2) * separation,
                    _extent.height / 2,
                  ),
                  radius: 32,
                ),
              );
              return DropletCohesionSurface(
                outputSize: _extent,
                geometry: DropletCohesionGeometry(
                  shapes: shapes,
                  smoothness: 24,
                  opticalFrame: Rect.fromCenter(
                    center: Offset(_extent.width / 2, _extent.height / 2),
                    width: 440,
                    height: 64,
                  ),
                ),
                source: DropletImageSource(frame.image),
                material: _material,
                quality: DropletQuality.reference,
              );
            },
          );
        },
      );
    },
  );

  Widget _nestedContent() => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) => Stack(
      children: [
        Positioned(
          left: 28,
          top: 80,
          width: 230,
          height: 130,
          child: _surface('Outer A', key: _outerA),
        ),
        Positioned(
          left: 150 + 65 * _animation.value,
          top: 140,
          width: 220,
          height: 130,
          child: _surface('Outer B', key: _outerB),
        ),
        Positioned(
          left: 270,
          top: 92,
          width: 280,
          height: 220,
          child: DropletScene(
            controller: _nested,
            background: _innerWall,
            child: _SceneProbe(
              key: _nestedProbe,
              onPublished: (frame) => _published(frame, inner: true),
              child: Center(
                child: SizedBox(
                  width: 180,
                  height: 110,
                  child: _surface('Inner source', key: _innerLens),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
  Widget _tabsContent() => Center(
    child: DropletSlidingSegmentedControl<int>(
      key: _tabsRoot,
      material: _material,
      groupValue: _selected,
      children: {
        for (var i = 0; i < 3; i++)
          i: SizedBox(
            key: _tabs[i],
            width: 108,
            height: 24,
            child: Center(child: Text(const ['ALPHA', 'BETA', 'GAMMA'][i])),
          ),
      },
      onValueChanged: (value) {
        if (value == null) return;
        setState(() {
          _selected = value;
          _selectionCalls++;
        });
        _event({
          'kind': 'native-selection-callback',
          'value': value,
          'calls': _selectionCalls,
        });
      },
    ),
  );
  Widget _independentContent() => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) {
      final cols = _options.shapes == 10 ? 5 : 10;
      final rows = (_options.shapes / cols).ceil();
      final dense = _options.density == 'dense';
      final dx = dense ? 30.0 : (_extent.width - 64) / (cols - 1);
      final dy = dense ? 21.0 : (_extent.height - 50) / (rows - 1);
      final left = (_extent.width - 44 - (cols - 1) * dx) / 2;
      final top = (_extent.height - 30 - (rows - 1) * dy) / 2;
      return Stack(
        children: [
          for (var i = 0; i < _options.shapes; i++)
            Positioned(
              left: left + (i % cols) * dx + 8 * (_animation.value - .5),
              top: top + (i ~/ cols) * dy,
              width: 44,
              height: 30,
              child: DropletSurface(
                key: _independentKeys[i],
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                material: _material,
                quality: DropletQuality.reference,
                child: const SizedBox.expand(),
              ),
            ),
        ],
      );
    },
  );
  Widget _movingContent() => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) => Stack(
      children: [
        Positioned(
          left: 32 + 360 * _animation.value,
          top: 148,
          width: 180,
          height: 112,
          child: _surface('Full source', key: _movingLens),
        ),
      ],
    ),
  );
  Widget _scrollingBackground() => Stack(
    fit: StackFit.expand,
    children: [
      ListView.builder(
        controller: _sourceScroll,
        padding: EdgeInsets.zero,
        itemExtent: 64,
        itemCount: 128,
        physics: const ClampingScrollPhysics(),
        itemBuilder: (context, i) => ColoredBox(
          color: i.isEven ? const Color(0xFFF3E5B4) : const Color(0xFFD5E8F4),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                height: 64,
                child: ColoredBox(
                  color: i.isEven
                      ? const Color(0xFFFF0000)
                      : const Color(0xFF0000FF),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                'Row ${i.toString().padLeft(3, '0')}  |  SCROLLING TEXT  ABC 123',
                style: const TextStyle(
                  color: Color(0xff000000),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
      Positioned(
        left: 400,
        top: 160,
        width: 32,
        height: 16,
        child: IgnorePointer(child: CustomPaint(painter: _scrollPaintMarker)),
      ),
    ],
  );
  Widget _coldContent() => Stack(
    children: [
      Positioned(
        left: _coldInteractions == 0 ? 100 : 250,
        top: 120,
        width: 210,
        height: 120,
        child: GestureDetector(
          key: _coldTap,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _coldInteractions++);
            _scene!.invalidateGeometry();
          },
          child: _surface('First interaction'),
        ),
      ),
    ],
  );
  Widget _sceneChild() {
    switch (_options.scenario) {
      case 'B02':
        return _independentContent();
      case 'B03':
        return _movingContent();
      case 'B04':
        return const Center(
          child: SizedBox(
            width: 240,
            height: 144,
            child: _StaticLens('Scrolling source'),
          ),
        );
      case 'B10':
        return _coldContent();
      case 'B05':
        return _tabsContent();
      case 'B06':
        return _cohesion();
      case 'B07':
        return _nestedContent();
      case 'B08':
        return const Center(
          child: SizedBox(
            width: 230,
            height: 140,
            child: _StaticLens('Moving Flutter source'),
          ),
        );
      case 'B09':
      case 'B12':
        return Navigator(
          onGenerateRoute: (settings) => catalogPageRoute<void>(
            settings: settings,
            builder: (_) => _MixedPage(key: _mixed, scene: _scene!),
          ),
        );
      case 'B11':
        return const Center(
          child: SizedBox(
            width: 240,
            height: 120,
            child: _StaticLens('Lifecycle surface'),
          ),
        );
      default:
        throw StateError('Unsupported scenario');
    }
  }

  @override
  Widget build(BuildContext context) => CatalogPage(
    background: const Color(0xFFEEEEEE),
    body: Center(
      child: _mountedStage
          ? RepaintBoundary(
              key: _stage,
              child: SizedBox.fromSize(
                size: _extent,
                child: DropletScene(
                  controller: _scene,
                  background: _options.scenario == 'B04'
                      ? _scrollingBackground()
                      : _wall,
                  child: _SceneProbe(
                    key: _probe,
                    onPublished: (frame) => _published(frame),
                    child: _sceneChild(),
                  ),
                ),
              ),
            )
          : const Text('Native profile workload'),
    ),
  );
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animation.dispose();
    _sourceScroll.dispose();
    _phase.dispose();
    _innerPhase.dispose();
    _scene?.dispose();
    _nested?.dispose();
    super.dispose();
  }
}

class _StaticLens extends StatelessWidget {
  const _StaticLens(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => _surface(label);
}

class _MixedPage extends StatefulWidget {
  const _MixedPage({super.key, required this.scene});
  final DropletSceneController scene;
  @override
  State<_MixedPage> createState() => _MixedPageState();
}

class _MixedPageState extends State<_MixedPage> {
  final scroll = ScrollController(), menu = MenuController();
  final listKey = GlobalKey(),
      switchKey = GlobalKey(),
      checkKey = GlobalKey(),
      sliderKey = GlobalKey(),
      popoverKey = GlobalKey(),
      menuItemKey = GlobalKey(),
      dialogKey = GlobalKey(),
      closeDialogKey = GlobalKey(),
      dialogPanelKey = GlobalKey();
  final navKeys = [GlobalKey(), GlobalKey()];
  bool enabled = false, checked = false, dialogOpen = false;
  double slider = .35;
  int destination = 0, callbacks = 0, menuSelections = 0, dialogResults = 0;
  @override
  void initState() {
    super.initState();
    scroll.addListener(widget.scene.invalidateGeometry);
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _dialog() async {
    dialogOpen = true;
    callbacks++;
    final result = await showDropletDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => DropletDialog(
        key: dialogPanelKey,
        material: DropletDialog.referenceMaterial(Brightness.light),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Review destination', style: TextStyle(fontSize: 20)),
              const SizedBox(height: 16),
              const Text('Native routed optical dialog'),
              const SizedBox(height: 16),
              DropletButton(
                key: closeDialogKey,
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      dialogOpen = false;
      if (result == true) {
        dialogResults++;
        callbacks++;
      }
    });
  }

  @override
  Widget build(BuildContext context) => CatalogPage(
    background: const Color(0x00000000),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              DropletPopover(
                controller: menu,
                material: _material,
                constraints: const BoxConstraints(maxWidth: 220),
                builder: (_, controller, _) => DropletButton(
                  key: popoverKey,
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  child: const Text('Filters'),
                ),
                content: DropletMenuItemButton(
                  key: menuItemKey,
                  onPressed: () {
                    setState(() {
                      menuSelections++;
                      callbacks++;
                    });
                    menu.close();
                  },
                  child: const Text('Apply filter'),
                ),
              ),
              const SizedBox(width: 8),
              DropletButton(
                key: dialogKey,
                onPressed: _dialog,
                child: const Text('Review'),
              ),
              const Spacer(),
              Text('Saved $menuSelections / $dialogResults'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              DropletSwitch(
                key: switchKey,
                value: enabled,
                onChanged: (value) => setState(() {
                  enabled = value;
                  callbacks++;
                }),
              ),
              const SizedBox(width: 16),
              DropletCheckbox(
                key: checkKey,
                value: checked,
                onChanged: (value) => setState(() {
                  checked = value!;
                  callbacks++;
                }),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropletSlider(
                  key: sliderKey,
                  value: slider,
                  onChanged: (value) => setState(() {
                    slider = value;
                    callbacks++;
                  }),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: listKey,
            controller: scroll,
            padding: const EdgeInsets.all(12),
            itemExtent: 90,
            itemCount: 48,
            itemBuilder: (context, i) => DropletCard(
              material: DropletCard.referenceMaterial(Brightness.light),
              quality: DropletQuality.reference,
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      destination == 0
                          ? CatalogIcons.place
                          : CatalogIcons.favorite,
                    ),
                    const SizedBox(width: 12),
                    Text('Destination ${i + 1}'),
                    const Spacer(),
                    Text('EGP ${100 + i * 25}'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
    bottomBar: DropletNavigationBar(
      height: 64,
      selectedIndex: destination,
      onDestinationSelected: (value) => setState(() {
        destination = value;
        callbacks++;
      }),
      destinations: [
        DropletDestination(
          icon: Icon(CatalogIcons.explore, key: navKeys[0]),
          label: 'Explore',
        ),
        DropletDestination(
          icon: Icon(CatalogIcons.bookmark, key: navKeys[1]),
          label: 'Saved',
        ),
      ],
    ),
  );
}
