import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

// Opt-in native diagnostic, not a performance benchmark or a new production
// fidelity gate. Uses only the existing registered clear-edge shader.
// Run from pkg/droplets_ui/example after the source freeze:
// flutter test integration_test/fractional_shader_coordinates_test.dart -d windows --reporter expanded --dart-define=LIQUID_FRACTIONAL_COORDINATES_EXPERIMENT=true --dart-define=LIQUID_RESULT_DIR=<fresh-directory>
const _enabled = bool.fromEnvironment(
  'LIQUID_FRACTIONAL_COORDINATES_EXPERIMENT',
);
const _parentEnabled = bool.fromEnvironment(
  'LIQUID_FRACTIONAL_PARENT_SPACE_EXPERIMENT',
);
const _isolationEnabled = bool.fromEnvironment(
  'LIQUID_FRACTIONAL_RASTER_ISOLATION_EXPERIMENT',
);
const _boundedEnabled = bool.fromEnvironment(
  'LIQUID_FRACTIONAL_BOUNDED_PAINT_EXPERIMENT',
);
const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _stage = Size(320, 224);
const _body = Size(220, 120);
const _radius = 59.5;
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(_radius)),
);
const _identity = DropletMaterial(
  tint: Color(0x00000000),
  optics: DropletOptics.none,
);
const _edge = DropletMaterial(
  tint: Color.from(alpha: .12, red: 1, green: 1, blue: 1),
  optics: DropletOptics(thickness: 50.4),
);
// Arbitrary, anisotropic image mapping. Never infer placement from this rect.
const _region = Rect.fromLTWH(40.25, 33.5, 231, 114);

class _Case {
  const _Case(
    this.name,
    this.origin, {
    this.translate = Offset.zero,
    this.scale = 1,
    this.outer = Offset.zero,
    this.inner,
    this.optical = false,
    this.captureInner = false,
    this.mediaDpr,
  });

  final String name;
  final Offset origin, translate, outer;
  final double scale;
  final Offset? inner;
  final bool optical, captureInner;
  final double? mediaDpr;
}

class _Source {
  _Source() {
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        // Independent high-frequency x/y codes for separable subpixel fitting.
        // B is independent mixed detail for the full RGB replay.
        bytes[i] = 20 + ((x * 73 + (x ~/ 3) * 41) % 216);
        bytes[i + 1] = 20 + ((y * 59 + (y ~/ 5) * 31) % 216);
        bytes[i + 2] = 20 + ((x * 19 + y * 37 + (x ~/ 7) * 23) % 216);
        bytes[i + 3] = 255;
      }
    }
  }

  Future<void> verify(ui.Image image) async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final actual = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    expect(actual.length, bytes.length);
    var mismatch = 0;
    for (var i = 0; i < bytes.length; i++) {
      if (actual[i] != bytes[i]) mismatch++;
    }
    expect(mismatch, 0, reason: 'CPU oracle must use exact decoded source.');
  }

  static const width = 320, height = 224;
  final bytes = Uint8List(width * height * 4);

  Future<ui.Image> image() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width,
        height: height,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  // Texture coordinates are in pixel-edge units. Linear filtering uses
  // centers at i+.5, with clamp-to-edge at the actual image bounds.
  double sample(Offset p, int c, Rect region) {
    final x = (region.left + p.dx / _body.width * region.width - .5)
        .clamp(0.0, width - 1.0)
        .toDouble();
    final y = (region.top + p.dy / _body.height * region.height - .5)
        .clamp(0.0, height - 1.0)
        .toDouble();
    final i = x.floor(), j = y.floor();
    final k = math.min(i + 1, width - 1);
    final l = math.min(j + 1, height - 1);
    final u = x - i, v = y - j;
    double at(int xx, int yy) => bytes[(yy * width + xx) * 4 + c].toDouble();
    return ((at(i, j) * (1 - u) + at(k, j) * u) * (1 - v) +
            (at(i, l) * (1 - u) + at(k, l) * u) * v) /
        255;
  }
}

double _sat(double x) => x.clamp(0.0, 1.0).toDouble();
double _smooth(double a, double b, double x) {
  final t = _sat((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _distance(Offset local) {
  final qx = local.dx.abs() - 110 + _radius;
  final qy = local.dy.abs() - 60 + _radius;
  final x = math.max(qx, 0.0), y = math.max(qy, 0.0);
  return math.sqrt(x * x + y * y) + math.min(math.max(qx, qy), 0.0) - _radius;
}

double _height(double d) {
  final t = math.pow(_sat(-d / 50.4), 1 / 1.4).toDouble();
  return math.sqrt(math.max(0, 1 - (1 - t) * (1 - t)));
}

double _dim(double x) => math.pow(_sat(x), 1 / 2.2).toDouble();

// Independent CPU replay of the actual specialized edge-clear profile for
// these fixed material constants, not a shader emulator or an image shift.
// geometryDelta and sampleDelta are independent hypotheses. The failed
// screen-3 phase17 required BOTH; source-only correction was insufficient.
// Deep interior only, so shape AA/clip coverage cannot explain the residual.
List<int> _optical(
  _Source source,
  Rect region,
  Offset nominal,
  Offset geometryDelta,
  Offset sampleDelta,
) {
  final local = nominal + geometryDelta - const Offset(110, 60);
  final d = _distance(local);
  final dx = _distance(local + const Offset(1.25, 0));
  final dy = _distance(local + const Offset(0, 1.25));
  final raw = Offset(dx - d + .000001, dy - d + .000001);
  final dir = raw / raw.distance;
  final h = _height(d);
  final grad = Offset(_height(dx) - h, _height(dy) - h) / 1.25;
  final nz = 1 / math.sqrt(1 + 42 * 42 * grad.distanceSquared);
  final edge = 1 - _smooth(0, 17.64, -d);
  final bend = dir * (-44 * math.pow(edge, 1.6).toDouble());
  final up = math.max(-dir.dy, 0.0), down = math.max(dir.dy, 0.0);
  final left = math.max(-dir.dx, 0.0), right = math.max(dir.dx, 0.0);
  final top =
      (1 - _smooth(-.05, .75, local.dy / 60)) *
          (1 - local.dx / 110 * .12) *
          .3 *
          .6 +
      .02;
  final inner = _smooth(-50.4 * .19, -50.4 * .024, d);
  final deep = _smooth(-50.4 * .73, -50.4 * .13, d);
  final hx = (d + 50.4 * .45) / (50.4 * .26);
  final fresnel = math.pow(1 - nz, 6).toDouble();
  // The shader's rim width depends on media DPR. The probes exclude d>=-4;
  // even at DPR1, the rim line is zero there (max support 3.74).
  final studio =
      right * right * math.exp(-math.pow(local.dy / 30, 2)) * .9 +
      down * down * .2 +
      left * left * .55;
  final rim = 1 - _smooth(0, 1.1 * 1.6, (d + 1.1 * 1.8).abs());
  return List<int>.generate(3, (c) {
    final split = [1 + .12 * .35, 1.0, 1 - .12 * .35][c];
    var col = source.sample(nominal + sampleDelta + bend * split, c, region);
    col *= _dim(1 - [1.0, 1.0, .72][c] * top);
    col = col * .88 + .12;
    col *= _dim(
      1 - inner * (up + left * .6 + right * .3 + down * .15) * .1 * 2.2,
    );
    col *= _dim(1 - deep * left * .1 * 2);
    col *= _dim(
      1 -
          math.exp(-hx * hx) *
              (right * .9 + up * .5 + left * .4 + down * .3) *
              .1 *
              1.5,
    );
    col += (1 - .4 * left * .85) * (rim * studio * .55 + fresnel * right * .02);
    col += [1.0, .92, .86][c] * _smooth(.72, .98, 1 - h) * down * .08;
    return (_sat(col) * 255).round();
  });
}

class _Mapping {
  const _Mapping(this.origin, this.scale, this.matrix);
  final Offset origin, scale;
  final List<double> matrix;

  factory _Mapping.from(RenderBox box, RenderObject? target) {
    final m = box.getTransformTo(target).storage;
    // The experiment's cases are axis-aligned positive scales, not a claim
    // that the engine's internal raster CTM is this render-object transform.
    expect(m.every((v) => v.isFinite), isTrue);
    expect(m[0], greaterThan(0));
    expect(m[5], greaterThan(0));
    expect(m[1].abs() + m[4].abs() + m[3].abs() + m[7].abs(), lessThan(1e-8));
    expect(m[15], closeTo(1, 1e-8));
    return _Mapping(
      Offset(m[12], m[13]),
      Offset(m[0], m[5]),
      List<double>.of(m),
    );
  }

  Offset local(Offset point) => Offset(
    (point.dx - origin.dx) / scale.dx,
    (point.dy - origin.dy) / scale.dy,
  );

  Offset bias(double dpr, double Function(double) quantize) => Offset(
    (origin.dx - quantize(origin.dx * dpr) / dpr) / scale.dx,
    (origin.dy - quantize(origin.dy * dpr) / dpr) / scale.dy,
  );
}

class _Probe {
  const _Probe(this.local, this.rgb);
  final Offset local;
  final List<int> rgb;
}

enum _PaintMode { production, localControl, parentSpace }

enum _BoundedMode {
  production,
  localDrawPaint,
  localWideRect,
  ownClipLocal,
  ownClipParent,
}

const _markerRect = Rect.fromLTWH(100, 50, 20, 20);
const _markerColor = Color(0xFFFF00CC);

class _MarkerPainter extends CustomPainter {
  const _MarkerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // The center proves foreground paint order. The corner is wholly
    // outside the rounded clip and must not leak even as its own layer.
    final paint = Paint()..color = _markerColor;
    canvas.drawRect(_markerRect, paint);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 10, 10), paint);
  }

  @override
  bool shouldRepaint(_MarkerPainter oldDelegate) => false;
}

class _PaintTrace {
  int paints = 0;
  List<double>? transform;
  Offset? offset;
  int? clipLayerIdentity;
  bool? compositing;
}

// Exact production-style ClipPath -> CustomPaint -> foreground hierarchy.
// These two variants use the actual package shader, not the modified asset.
class _LocalBoundedSurface extends StatefulWidget {
  const _LocalBoundedSurface({
    super.key,
    required this.program,
    required this.image,
    required this.material,
    required this.dpr,
    required this.mode,
    required this.child,
  });

  final ui.FragmentProgram program;
  final ui.Image image;
  final DropletMaterial material;
  final double dpr;
  final _BoundedMode mode;
  final Widget child;

  @override
  State<_LocalBoundedSurface> createState() => _LocalBoundedState();
}

class _LocalBoundedState extends State<_LocalBoundedSurface> {
  late final ui.FragmentShader shader = widget.program.fragmentShader();
  final trace = _PaintTrace();

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: ShapeBorderClipper(
      shape: _shape,
      textDirection: TextDirection.ltr,
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: _LocalBoundedPainter(
        shader,
        widget.image,
        widget.material,
        widget.dpr,
        widget.mode,
        trace,
      ),
      child: Padding(padding: EdgeInsets.zero, child: widget.child),
    ),
  );

  @override
  void dispose() {
    shader.dispose();
    super.dispose();
  }
}

class _LocalBoundedPainter extends CustomPainter {
  const _LocalBoundedPainter(
    this.shader,
    this.image,
    this.material,
    this.dpr,
    this.mode,
    this.trace,
  );
  final ui.FragmentShader shader;
  final ui.Image image;
  final DropletMaterial material;
  final double dpr;
  final _BoundedMode mode;
  final _PaintTrace trace;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    trace.paints++;
    trace.transform = List<double>.of(canvas.getTransform());
    _bindExperimentalShader(shader, image, material, dpr, size, Offset.zero);
    final paint = Paint()..shader = shader;
    if (mode == _BoundedMode.localDrawPaint) {
      // The existing outer ClipPath is the sole coverage authority.
      // Do not add an identical second AA clip (would multiply coverage).
      canvas.drawPaint(paint);
    } else {
      // Integer LOCAL bounds, not assumed physical-pixel alignment.
      // Deliberately spans beyond the entire small fixture, still masked
      // by its existing ClipPath. This is a diagnostic upper-bound pad,
      // not a scalable production recommendation.
      canvas.drawRect(
        Rect.fromLTRB(
          -_stage.width,
          -_stage.height,
          size.width.ceilToDouble() + _stage.width,
          size.height.ceilToDouble() + _stage.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LocalBoundedPainter old) =>
      old.shader != shader ||
      old.image != image ||
      old.material != material ||
      old.dpr != dpr ||
      old.mode != mode;
}

// Explicit shifted-path counterpart. Use PaintingContext.pushClipPath
// rather than a bare canvas save/clip around paintChild: the child may
// have a composited layer, and must inherit the exact same AA clip.
class _OwnClipSurface extends SingleChildRenderObjectWidget {
  const _OwnClipSurface({
    super.key,
    required this.program,
    required this.image,
    required this.material,
    required this.dpr,
    required this.mode,
    required super.child,
  });

  final ui.FragmentProgram program;
  final ui.Image image;
  final DropletMaterial material;
  final double dpr;
  final _BoundedMode mode;

  @override
  _RenderOwnClip createRenderObject(BuildContext context) =>
      _RenderOwnClip(program, image, material, dpr, mode);

  @override
  void updateRenderObject(BuildContext context, _RenderOwnClip renderObject) =>
      renderObject.update(image, material, dpr, mode);
}

class _RenderOwnClip extends RenderProxyBox {
  _RenderOwnClip(
    ui.FragmentProgram program,
    this.image,
    this.material,
    this.dpr,
    this.mode,
  ) : shader = program.fragmentShader();

  final ui.FragmentShader shader;
  final trace = _PaintTrace();
  ui.Image image;
  DropletMaterial material;
  double dpr;
  _BoundedMode mode;

  void update(
    ui.Image next,
    DropletMaterial m,
    double ratio,
    _BoundedMode draw,
  ) {
    if (identical(image, next) &&
        material == m &&
        dpr == ratio &&
        mode == draw) {
      return;
    }
    image = next;
    material = m;
    dpr = ratio;
    mode = draw;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) {
      layer = null;
      return;
    }
    trace.paints++;
    trace.compositing = needsCompositing;
    final bounds = Offset.zero & size;
    final path = _shape.getOuterPath(bounds, textDirection: TextDirection.ltr);
    layer = context.pushClipPath(
      needsCompositing,
      offset,
      bounds,
      path,
      (clipContext, paintOffset) {
        final canvas = clipContext.canvas;
        trace.offset = paintOffset;
        trace.transform = List<double>.of(canvas.getTransform());
        final parent = mode == _BoundedMode.ownClipParent;
        _bindExperimentalShader(
          shader,
          image,
          material,
          dpr,
          size,
          parent ? paintOffset : Offset.zero,
        );
        canvas.save();
        try {
          if (!parent) canvas.translate(paintOffset.dx, paintOffset.dy);
          canvas.drawPaint(Paint()..shader = shader);
        } finally {
          canvas.restore();
        }
        // Foreground is painted in original coordinates, still within
        // the PaintingContext clip, never with the shader's local CTM.
        final content = child;
        if (content != null) clipContext.paintChild(content, paintOffset);
      },
      clipBehavior: Clip.antiAlias,
      oldLayer: layer as ClipPathLayer?,
    );
    trace.clipLayerIdentity = layer == null ? null : identityHashCode(layer);
  }

  @override
  void dispose() {
    shader.dispose();
    super.dispose();
  }
}

// Experimental clear-edge-only render object. The shader and uniform values
// are identical to production except for its explicit picture-space offset.
// Both experimental modes clip in parent coordinates before drawing. The
// local control then translates the canvas, the parent candidate does not.
// This is deliberately not a production widget or a generic child clip:
// these fixtures have a layout-only child and no foreground painting.
class _ExperimentalSurface extends SingleChildRenderObjectWidget {
  const _ExperimentalSurface({
    super.key,
    required this.program,
    required this.image,
    required this.material,
    required this.dpr,
    required this.mode,
    required super.child,
  });

  final ui.FragmentProgram program;
  final ui.Image image;
  final DropletMaterial material;
  final double dpr;
  final _PaintMode mode;

  @override
  _RenderExperimentalSurface createRenderObject(BuildContext context) =>
      _RenderExperimentalSurface(program, image, material, dpr, mode);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderExperimentalSurface renderObject,
  ) => renderObject.update(image, material, dpr, mode);
}

class _RenderExperimentalSurface extends RenderProxyBox {
  _RenderExperimentalSurface(
    ui.FragmentProgram program,
    this._image,
    this._material,
    this._dpr,
    this._mode,
  ) : _shader = program.fragmentShader();

  final ui.FragmentShader _shader;
  ui.Image _image;
  DropletMaterial _material;
  double _dpr;
  _PaintMode _mode;
  Offset? lastPaintOffset;
  List<double>? lastCanvasTransform;
  int paints = 0;

  void update(
    ui.Image image,
    DropletMaterial material,
    double dpr,
    _PaintMode mode,
  ) {
    if (identical(image, _image) &&
        material == _material &&
        dpr == _dpr &&
        mode == _mode) {
      return;
    }
    _image = image;
    _material = material;
    _dpr = dpr;
    _mode = mode;
    markNeedsPaint();
  }

  void _bind(Offset origin) =>
      _bindExperimentalShader(_shader, _image, _material, _dpr, size, origin);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    final canvas = context.canvas;
    lastPaintOffset = offset;
    lastCanvasTransform = List<double>.of(canvas.getTransform());
    paints++;
    final parent = _mode == _PaintMode.parentSpace;
    _bind(parent ? offset : Offset.zero);
    canvas.save();
    try {
      canvas.clipPath(
        _shape.getOuterPath(offset & size, textDirection: TextDirection.ltr),
        doAntiAlias: true,
      );
      if (parent) {
        // No local translate, no root-derived or DPR-dependent correction.
        // The bound offset is the paint origin in this active picture's
        // coordinates. Ancestor CTM rebasing/quantization can still occur.
        canvas.drawRect(
          (offset & size).inflate(1 / _dpr),
          Paint()..shader = _shader,
        );
      } else {
        canvas.translate(offset.dx, offset.dy);
        canvas.drawRect(
          (Offset.zero & size).inflate(1 / _dpr),
          Paint()..shader = _shader,
        );
      }
    } finally {
      canvas.restore();
    }
    super.paint(context, offset);
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}

void _bindExperimentalShader(
  ui.FragmentShader shader,
  ui.Image image,
  DropletMaterial material,
  double dpr,
  Size size,
  Offset origin,
) {
  final w = image.width.toDouble(), h = image.height.toDouble();
  final o = material.optics, tint = material.tint;
  // Exact existing 42-float ABI from droplet_surface.dart:_bind, restricted
  // to the two declared nonreflective clear-edge materials. Only 38/39
  // (uEnvironment.xy) differ in the parent-space candidate.
  final values = <double>[
    w,
    h,
    size.width,
    size.height,
    _region.left / w,
    _region.top / h,
    _region.width / w,
    _region.height / h,
    _radius,
    _radius,
    _radius,
    _radius,
    o.refraction,
    o.dispersion,
    o.magnify,
    o.thickness,
    material.blurSigma,
    o.saturation,
    o.light,
    dpr,
    tint.r,
    tint.g,
    tint.b,
    tint.a,
    o.bendCurve,
    o.bendDepth,
    o.frostMix,
    0,
    32,
    0,
    o.bendMode.index.toDouble(),
    o.bezelDepth,
    o.bezelZoom,
    o.bezelShine,
    o.clearBlur,
    o.clearBlurEdge,
    o.frostEdge,
    o.reflection,
    origin.dx,
    origin.dy,
    o.reflectionReach,
    0,
  ];
  assert(values.length == 42);
  for (var i = 0; i < values.length; i++) {
    shader.setFloat(i, values[i]);
  }
  shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
}

List<double> _xy(Offset p) => [p.dx, p.dy];

Map<String, Object> _metrics(List<int> errors) {
  errors.sort();
  return {
    'channels': errors.length,
    'mae': errors.reduce((a, b) => a + b) / errors.length,
    'p95': errors[(errors.length * .95).ceil() - 1],
    'max': errors.last,
  };
}

Map<String, Object> _predict(
  _Source source,
  List<_Probe> probes,
  Offset delta, {
  required bool optical,
  Offset? sampleDelta,
}) {
  final errors = <int>[];
  for (final p in probes) {
    final values = optical
        ? _optical(source, _region, p.local, delta, sampleDelta ?? delta)
        : List<int>.generate(
            3,
            (c) => (source.sample(p.local + delta, c, _region) * 255).round(),
          );
    for (var c = 0; c < 3; c++) {
      errors.add((values[c] - p.rgb[c]).abs());
    }
  }
  return {
    'deltaLogical': _xy(delta),
    if (optical) 'sampleDeltaLogical': _xy(sampleDelta ?? delta),
    ..._metrics(errors),
  };
}

// Fit independently on R and G, using no geometry/quantizer hypothesis.
// A coarse bounded search and a local finer search distinguish fractions
// from engine interpolation quantization, without assuming exact floats.
double _fit(_Source source, List<_Probe> probes, int axis) {
  double loss(double delta) {
    final shift = axis == 0 ? Offset(delta, 0) : Offset(0, delta);
    var sum = 0.0;
    for (final p in probes) {
      final predicted = source.sample(p.local + shift, axis, _region) * 255;
      sum += (predicted - p.rgb[axis]).abs();
    }
    return sum / probes.length;
  }

  var best = 0.0, cost = double.infinity;
  for (var i = -96; i <= 96; i++) {
    final candidate = i / 32;
    final score = loss(candidate);
    if (score < cost) {
      best = candidate;
      cost = score;
    }
  }
  final coarse = best;
  for (var i = -8; i <= 8; i++) {
    final candidate = coarse + i / 256;
    final score = loss(candidate);
    if (score < cost) {
      best = candidate;
      cost = score;
    }
  }
  return best;
}

class _Harness {
  _Harness(this.tester, this.source, this.image);
  final WidgetTester tester;
  final _Source source;
  final ui.Image image;
  ui.FragmentProgram? experimentalProgram;
  ui.FragmentProgram? productionProgram;
  _BoundedMode? boundedMode;
  bool foreground = false;
  _PaintMode mode = _PaintMode.production;
  String outputPrefix = '';
  Uint8List? lastAlpha;
  final stageKey = GlobalKey(),
      surfaceKey = GlobalKey(),
      innerKey = GlobalKey();

  // The same widget keys and image survive all moves. This is a retained
  // boundary experiment; identity of an OffsetLayer is not proof of cached
  // raster content, so report identity and avoid claiming a cache hit.
  Future<void> mount(_Case scenario, double ratio) async {
    final material = scenario.optical ? _edge : _identity;
    final Widget child = foreground
        ? const RepaintBoundary(
            child: CustomPaint(
              painter: _MarkerPainter(),
              child: SizedBox.expand(),
            ),
          )
        : const SizedBox.expand();
    final bounded = boundedMode;
    Widget lens =
        bounded == _BoundedMode.localDrawPaint ||
            bounded == _BoundedMode.localWideRect
        ? _LocalBoundedSurface(
            key: surfaceKey,
            program: productionProgram!,
            image: image,
            material: material,
            dpr: scenario.mediaDpr ?? ratio,
            mode: bounded!,
            child: child,
          )
        : bounded == _BoundedMode.ownClipLocal ||
              bounded == _BoundedMode.ownClipParent
        ? _OwnClipSurface(
            key: surfaceKey,
            program: bounded == _BoundedMode.ownClipParent
                ? experimentalProgram!
                : productionProgram!,
            image: image,
            material: material,
            dpr: scenario.mediaDpr ?? ratio,
            mode: bounded!,
            child: child,
          )
        : mode == _PaintMode.production
        ? DropletSurface(
            key: surfaceKey,
            renderer: DropletRenderMode.explicit,
            quality: DropletQuality.reference,
            material: material,
            shape: _shape,
            source: DropletImageSource(image, rect: _region),
            child: child,
          )
        : _ExperimentalSurface(
            key: surfaceKey,
            program: experimentalProgram!,
            image: image,
            material: material,
            dpr: scenario.mediaDpr ?? ratio,
            mode: mode,
            child: child,
          );
    if (scenario.scale != 1) {
      lens = Transform.scale(
        alignment: Alignment.topLeft,
        scale: scenario.scale,
        child: lens,
      );
    }
    if (scenario.translate != Offset.zero) {
      lens = Transform.translate(offset: scenario.translate, child: lens);
    }
    Widget content = Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: scenario.origin.dx,
          top: scenario.origin.dy,
          width: _body.width,
          height: _body.height,
          child: lens,
        ),
      ],
    );
    if (scenario.inner case final origin?) {
      content = Stack(
        children: [
          Positioned(
            left: origin.dx,
            top: origin.dy,
            width: _stage.width,
            height: _stage.height,
            child: RepaintBoundary(key: innerKey, child: content),
          ),
        ],
      );
    }
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: scenario.mediaDpr ?? ratio),
          child: Align(
            alignment: Alignment.topLeft,
            child: Transform.translate(
              offset: scenario.outer,
              child: RepaintBoundary(
                key: stageKey,
                child: SizedBox.fromSize(size: _stage, child: content),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    if (bounded == _BoundedMode.localDrawPaint ||
        bounded == _BoundedMode.localWideRect) {
      expect(surfaceKey.currentState, isA<_LocalBoundedState>());
    } else if (bounded == _BoundedMode.ownClipLocal ||
        bounded == _BoundedMode.ownClipParent) {
      expect(
        surfaceKey.currentContext!.findRenderObject(),
        isA<_RenderOwnClip>(),
      );
    } else if (mode == _PaintMode.production) {
      expect(
        find.descendant(
          of: find.byType(DropletSurface),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter.runtimeType.toString() == '_ExplicitPainter',
          ),
        ),
        findsOneWidget,
        reason: 'Require actual explicit shader, never a fallback.',
      );
    } else {
      expect(
        surfaceKey.currentContext!.findRenderObject(),
        isA<_RenderExperimentalSurface>(),
      );
    }
  }

  RenderRepaintBoundary boundary(GlobalKey key) =>
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;

  Future<Map<String, Object?>> capture(_Case c, double ratio) async {
    final target = boundary(c.captureInner ? innerKey : stageKey);
    final box = surfaceKey.currentContext!.findRenderObject()! as RenderBox;
    expect(box.size, _body);
    final mapping = _Mapping.from(box, target);
    final root = _Mapping.from(box, null);
    final inner = c.inner == null
        ? null
        : _Mapping.from(box, boundary(innerKey));
    final hostDpr = tester.view.devicePixelRatio;
    // Same painted display list, alternate toImage target/ratio; this does
    // not read the actual window framebuffer.
    final shot = (await tester.runAsync(
      () => target.toImage(pixelRatio: ratio),
    ))!;
    try {
      final rgba = (await tester.runAsync(() async {
        if (_output.isNotEmpty) {
          final png = (await shot.toByteData(format: ui.ImageByteFormat.png))!;
          await Directory(_output).create(recursive: true);
          await File('$_output/$outputPrefix${c.name}-${ratio}x.png')
              .writeAsBytes(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
              );
        }
        final data = (await shot.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      }))!;
      final probes = <_Probe>[];
      // Bounded deterministic stride. SDF<-6 excludes all clip fringes,
      // even after the maximum modeled coordinate shift. Do not condition
      // on opacity to hide an unexpected deep-interior coverage problem.
      var minAlpha = 255;
      final stride = (7 * ratio).round();
      for (var y = 3; y < shot.height; y += stride) {
        for (var x = 2; x < shot.width; x += stride) {
          final p = mapping.local(Offset((x + .5) / ratio, (y + .5) / ratio));
          if (_distance(p - const Offset(110, 60)) >= -6) continue;
          if (foreground && _markerRect.inflate(4).contains(p)) continue;
          final i = (y * shot.width + x) * 4;
          minAlpha = math.min(minAlpha, rgba[i + 3]);
          probes.add(_Probe(p, [rgba[i], rgba[i + 1], rgba[i + 2]]));
        }
      }
      expect(probes.length, greaterThan(100));
      if (outputPrefix.isEmpty) {
        expect(
          minAlpha,
          255,
          reason: 'Unexpected deep-interior clip coverage.',
        );
      }
      // All-pixel alpha evidence independent of the sampled RGB oracle.
      // Scale the exterior exclusion to two output pixels; the baseline
      // retains its existing clip policy and is compared separately.
      final alpha = Uint8List(shot.width * shot.height);
      var exteriorMax = 0, deepMin = 255, alphaSum = 0;
      final guard = 2 / (ratio * math.min(mapping.scale.dx, mapping.scale.dy));
      var markerCount = 0, markerMaxError = 0;
      for (var y = 0; y < shot.height; y++) {
        for (var x = 0; x < shot.width; x++) {
          final i = y * shot.width + x;
          final a = rgba[i * 4 + 3];
          alpha[i] = a;
          alphaSum += a;
          final p = mapping.local(Offset((x + .5) / ratio, (y + .5) / ratio));
          final d = _distance(p - const Offset(110, 60));
          if (d > guard) exteriorMax = math.max(exteriorMax, a);
          if (d < -6) deepMin = math.min(deepMin, a);
          if (foreground && _markerRect.deflate(guard).contains(p)) {
            markerCount++;
            const expected = [255, 0, 204, 255];
            for (var c = 0; c < 4; c++) {
              markerMaxError = math.max(
                markerMaxError,
                (rgba[i * 4 + c] - expected[c]).abs(),
              );
            }
          }
        }
      }
      lastAlpha = alpha;
      final hypotheses = <String, Map<String, Object>>{};
      void add(String name, Offset delta, {Offset? sampleDelta}) {
        hypotheses[name] = _predict(
          source,
          probes,
          delta,
          optical: c.optical,
          sampleDelta: sampleDelta,
        );
      }

      add('unquantized', Offset.zero);
      final quantizers = <String, double Function(double)>{
        'floor': (x) => x.floorToDouble(),
        'nearest': (x) => (x + .5).floorToDouble(),
        'nearest-away-ties': (x) => x.roundToDouble(),
        'truncate': (x) => x.truncateToDouble(),
      };
      for (final e in quantizers.entries) {
        add('capture-${e.key}', mapping.bias(ratio, e.value));
        add('capture-at-host-dpr-${e.key}', mapping.bias(hostDpr, e.value));
        add('root-logical-at-host-dpr-${e.key}', root.bias(hostDpr, e.value));
        // getTransformTo(null) may include root transform depending on
        // embedding; report a physical-root interpretation separately.
        add('root-already-physical-${e.key}', root.bias(1, e.value));
        if (inner != null) {
          add('inner-at-capture-dpr-${e.key}', inner.bias(ratio, e.value));
          add('inner-at-host-dpr-${e.key}', inner.bias(hostDpr, e.value));
        }
      }
      Offset? fitted;
      if (!c.optical) {
        fitted = Offset(_fit(source, probes, 0), _fit(source, probes, 1));
        add('independent-fit', fitted);
      } else {
        final delta = mapping.bias(ratio, (v) => v.floorToDouble());
        add('capture-floor-source-only', Offset.zero, sampleDelta: delta);
        add('capture-floor-geometry-only', delta, sampleDelta: Offset.zero);
      }
      final sorted = hypotheses.entries.toList()
        ..sort(
          (a, b) =>
              (a.value['mae'] as double).compareTo(b.value['mae'] as double),
        );
      // ignore: invalid_use_of_protected_member
      final layer = target.layer;
      // ignore: invalid_use_of_protected_member
      final innerLayer = c.inner == null ? null : boundary(innerKey).layer;
      final state = surfaceKey.currentState;
      final trace = box is _RenderOwnClip
          ? box.trace
          : state is _LocalBoundedState
          ? state.trace
          : null;
      final row = <String, Object?>{
        'case': c.name,
        'mode': boundedMode?.name ?? mode.name,
        if (boundedMode != null) ...{
          'foreground': foreground,
          'markerCount': markerCount,
          'markerMaxError': markerMaxError,
          if (trace != null) ...{
            'paintCount': trace.paints,
            'recordedCanvasTransform': trace.transform,
            'picturePaintOffset': trace.offset == null
                ? null
                : _xy(trace.offset!),
            'clipLayerIdentity': trace.clipLayerIdentity,
            'needsCompositing': trace.compositing,
          },
        },
        'optical': c.optical,
        'captureTarget': c.captureInner ? 'inner' : 'stage',
        'captureDpr': ratio,
        'mediaDpr': c.mediaDpr ?? ratio,
        'hostDpr': hostDpr,
        'targetLayerIdentity': identityHashCode(layer),
        'innerLayerIdentity': innerLayer == null
            ? null
            : identityHashCode(innerLayer),
        'captureDimensions': [shot.width, shot.height],
        'targetMatrix': mapping.matrix,
        'rootMatrix': root.matrix,
        'innerMatrix': inner?.matrix,
        'sourceRegion': [
          _region.left,
          _region.top,
          _region.right,
          _region.bottom,
        ],
        'probeCount': probes.length,
        'minAlpha': minAlpha,
        'allPixelDeepMinAlpha': deepMin,
        'exteriorMaxAlpha': exteriorMax,
        'alphaSum': alphaSum,
        if (box is _RenderExperimentalSurface) ...{
          'picturePaintOffset': box.lastPaintOffset == null
              ? null
              : _xy(box.lastPaintOffset!),
          'pictureCanvasTransform': box.lastCanvasTransform,
          'renderObjectIdentity': identityHashCode(box),
          'paintCount': box.paints,
        },
        'fittedDeltaLogical': fitted == null ? null : _xy(fitted),
        'models': hypotheses,
        'rankedModels': sorted.map((e) => e.key).toList(),
      };
      debugPrint(
        'FRACTIONAL_COORD ${mode.name} ${c.name} dpr=$ratio origin=${mapping.origin} '
        'scale=${mapping.scale} fit=$fitted best=${sorted.first.key} '
        '${sorted.first.value} nominal=${hypotheses['unquantized']}',
      );
      return row;
    } finally {
      shot.dispose();
    }
  }
}

// Factorial diagnostic: eliminate framework layers by rendering the very
// same operations into a bare PictureRecorder. Independently vary draw
// bounds, clip and explicit saveLayer bounds. The unmasked variants are
// deliberately not candidate renderers; their exterior oracle is a rect
// (or full stage) rather than the rounded shape.
enum _RasterDraw {
  tightClipped,
  tightUnclipped,
  wideUnclipped,
  wideClipped,
  paintClipped,
  tightSaveLayer,
  wideSaveLayer,
}

extension on _RasterDraw {
  bool get clipped =>
      this != _RasterDraw.tightUnclipped && this != _RasterDraw.wideUnclipped;
  bool get layered =>
      this == _RasterDraw.tightSaveLayer || this == _RasterDraw.wideSaveLayer;
  bool get tight =>
      this == _RasterDraw.tightClipped || this == _RasterDraw.tightUnclipped;
}

class _RasterPainter extends CustomPainter {
  _RasterPainter(this.shader, this.origin, this.ratio, this.draw);
  final ui.FragmentShader shader;
  final Offset origin;
  final double ratio;
  final _RasterDraw draw;
  List<double>? recordedTransform;

  @override
  void paint(Canvas canvas, Size size) {
    recordedTransform = List<double>.of(canvas.getTransform());
    final body = origin & _body;
    final tight = body.inflate(1 / ratio);
    final wide = Offset.zero & size;
    canvas.save();
    try {
      if (draw.layered) {
        // Force an observable layer composite rather than a possibly
        // elided identity saveLayer. Analyze straight RGB and expect
        // alpha254 in these diagnostic controls; never qualify as a fix.
        canvas.saveLayer(
          draw == _RasterDraw.tightSaveLayer ? tight : wide,
          Paint()..color = const Color(0xFEFFFFFF),
        );
      }
      try {
        if (draw.clipped) {
          canvas.clipPath(
            _shape.getOuterPath(body, textDirection: TextDirection.ltr),
            doAntiAlias: true,
          );
        }
        final paint = Paint()..shader = shader;
        if (draw == _RasterDraw.paintClipped) {
          canvas.drawPaint(paint);
        } else {
          canvas.drawRect(draw.tight ? tight : wide, paint);
        }
      } finally {
        if (draw.layered) canvas.restore();
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RasterPainter oldDelegate) => true;
}

Future<ui.Image> _barePicture(_RasterPainter painter, double ratio) async {
  final recorder = ui.PictureRecorder();
  final pixels = Size(_stage.width * ratio, _stage.height * ratio);
  final canvas = Canvas(recorder, Offset.zero & pixels)..scale(ratio);
  painter.paint(canvas, _stage);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(pixels.width.toInt(), pixels.height.toInt());
  } finally {
    picture.dispose();
  }
}

Future<Map<String, Object?>> _rasterMetrics(
  ui.Image shot,
  _Source source,
  _RasterPainter painter,
  bool optical,
  String target,
  String label,
) async {
  final ratio = painter.ratio;
  final origin = painter.origin;
  final draw = painter.draw;
  expect(shot.width, (_stage.width * ratio).round());
  expect(shot.height, (_stage.height * ratio).round());
  if (_output.isNotEmpty) {
    await Directory(_output).create(recursive: true);
    final png = (await shot.toByteData(format: ui.ImageByteFormat.png))!;
    await File('$_output/$label.png').writeAsBytes(
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
    );
  }
  final data = (await shot.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final probes = <_Probe>[];
  final alpha = Uint8List(shot.width * shot.height);
  final body = origin & _body;
  final extent = draw == _RasterDraw.tightUnclipped
      ? body.inflate(1 / ratio)
      : Offset.zero & _stage;
  final guard = 2 / ratio;
  final stride = (7 * ratio).round();
  var deepMin = 255, deepMax = 0, outsideMax = 0, alphaSum = 0;
  for (var y = 0; y < shot.height; y++) {
    for (var x = 0; x < shot.width; x++) {
      final point = Offset((x + .5) / ratio, (y + .5) / ratio);
      final local = point - origin;
      final d = _distance(local - const Offset(110, 60));
      final i = y * shot.width + x;
      final a = rgba[i * 4 + 3];
      alpha[i] = a;
      alphaSum += a;
      if (d < -6) {
        deepMin = math.min(deepMin, a);
        deepMax = math.max(deepMax, a);
        if ((x - 2) % stride == 0 && (y - 3) % stride == 0) {
          probes.add(
            _Probe(local, [rgba[i * 4], rgba[i * 4 + 1], rgba[i * 4 + 2]]),
          );
        }
      }
      if (draw.clipped ? d > guard : !extent.inflate(guard).contains(point)) {
        outsideMax = math.max(outsideMax, a);
      }
    }
  }
  expect(probes.length, greaterThan(100));
  final nominal = _predict(source, probes, Offset.zero, optical: optical);
  final fitted = optical
      ? null
      : Offset(_fit(source, probes, 0), _fit(source, probes, 1));
  final expectedAlpha = draw.layered ? 254 : 255;
  return {
    'label': label,
    'target': target,
    'draw': draw.name,
    'origin': _xy(origin),
    'captureDpr': ratio,
    'optical': optical,
    'recordedTransform': painter.recordedTransform,
    'nominal': nominal,
    'fittedDeltaLogical': fitted == null ? null : _xy(fitted),
    'fitted': fitted == null
        ? null
        : _predict(source, probes, fitted, optical: false),
    'deepMinAlpha': deepMin,
    'deepMaxAlpha': deepMax,
    'expectedDeepAlpha': expectedAlpha,
    'outsideMaxAlpha': outsideMax,
    'alphaSum': alphaSum,
    'alphaOracle': draw.clipped ? 'rounded-shape' : 'draw-extent',
    'rgbGate':
        (nominal['mae'] as double) <= .75 &&
        (nominal['p95'] as int) <= 2 &&
        (nominal['max'] as int) <= 3,
    // Only normal clipped draws are potential optical candidates; a
    // passing unmasked/saveLayer control is evidence, not qualification.
    'candidateEligible': draw.clipped && !draw.layered,
    'coverageSanity':
        deepMin == expectedAlpha && deepMax == expectedAlpha && outsideMax == 0,
    // Retained in-memory for pairwise alpha comparison, removed before JSON.
    'alpha': alpha,
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native fractional clear shader coordinate characterization', (
    tester,
  ) async {
    final source = _Source();
    final image = (await tester.runAsync(source.image))!;
    final h = _Harness(tester, source, image);
    final rows = <Map<String, Object?>>[];
    const cases = [
      _Case('integer', Offset(50, 52)),
      _Case('positive-low', Offset(50.125, 52.375)),
      _Case('phase17-like', Offset(62.43433538331152, 52)),
      _Case('positive-high', Offset(50.625, 52.875)),
      _Case('negative-low', Offset(-.125, -.375)),
      _Case('negative-high', Offset(-.625, -.875)),
      _Case('negative-x-positive-y', Offset(-.875, 52.625)),
      _Case('positive-x-negative-y', Offset(50.625, -.875)),
      _Case(
        'ancestor-translation',
        Offset(50, 52),
        translate: Offset(.625, -.375),
      ),
      _Case(
        'ancestor-scale',
        Offset(50.625, 52.375),
        scale: .75,
        translate: Offset(.125, .25),
      ),
      _Case(
        'outer-translation',
        Offset(50.625, 52.375),
        outer: Offset(13.375, 9.625),
      ),
      _Case('retained-a', Offset(50.125, 52.375), inner: Offset(3.125, 4.375)),
      _Case('retained-b', Offset(50.125, 52.375), inner: Offset(7.625, 6.875)),
      _Case(
        'retained-b-inner',
        Offset(50.125, 52.375),
        inner: Offset(7.625, 6.875),
        captureInner: true,
      ),
      _Case('optical-integer', Offset(50, 52), optical: true),
      _Case(
        'optical-phase17-like',
        Offset(62.43433538331152, 52),
        optical: true,
      ),
      _Case(
        'optical-fractional',
        Offset(62.43433538331152, 52.625),
        optical: true,
      ),
    ];
    try {
      await tester.runAsync(() async {
        await source.verify(image);
        await DropletSurface.precache(_identity, explicitSource: true);
        await DropletSurface.precache(_edge, explicitSource: true);
      });
      for (final ratio in [1.0, 1.25, 2.0]) {
        for (final scenario in cases) {
          await h.mount(scenario, ratio);
          rows.add(await h.capture(scenario, ratio));
        }
      }
      // Keep the media DPR and display list fixed, vary only the offscreen
      // capture DPR. Quantization may belong to recording, not rasterization.
      const fixed = _Case(
        'fixed-media-dpr',
        Offset(50.625, 52.375),
        mediaDpr: 1,
      );
      await h.mount(fixed, 1);
      for (final ratio in [1.0, 1.25, 2.0]) {
        rows.add(await h.capture(fixed, ratio));
      }
      expect(rows.length, 54);
      // Diagnostic: fractional hypotheses are reported, not asserted.
      // First establish the independent model with exact integer controls.
      for (final row in rows.where(
        (r) => r['case'] == 'integer' || r['case'] == 'optical-integer',
      )) {
        if (row['captureDpr'] == 1.25) continue; // 50*1.25 is fractional.
        final models = row['models'] as Map<String, Map<String, Object>>;
        final nominal = models['unquantized']!;
        expect(
          nominal['mae'],
          lessThanOrEqualTo(.75),
          reason: 'Integer control must validate CPU sampling/model: $row',
        );
        expect(nominal['max'], lessThanOrEqualTo(3));
      }
    } finally {
      if (_output.isNotEmpty) {
        await Directory(_output).create(recursive: true);
        await File('$_output/fractional-shader-coordinates.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'scope': 'Native explicit shader offscreen captures; not actual screen readback.',
            'hostDpr': tester.view.devicePixelRatio,
            'hostPhysicalSize': [
              tester.view.physicalSize.width,
              tester.view.physicalSize.height,
            ],
            'rows': rows,
            'notes': [
              'Ranked model ties are possible; fitted x/y are independent identity probes.',
              'RenderObject transforms are hypotheses, not an observed raster target CTM.',
              'Fractional origin rounding may differ in ancestor/cache/filter layers or on other backends.',
              'Layer identity is not proof of a raster cache hit.',
              'No production correction is applied or validated by this experiment.',
            ],
          }),
        );
      }
      await tester.pumpWidget(const SizedBox());
      image.dispose();
    }
  }, skip: !_enabled);
  testWidgets('parent-space explicit shader candidate', (tester) async {
    final source = _Source();
    final image = (await tester.runAsync(source.image))!;
    final h = _Harness(tester, source, image);
    final rows = <Map<String, Object?>>[];
    // Repeat the original coordinate geometry at all three capture DPRs.
    // Use actual optics for the negative, transform, and retained cases as
    // well as phase17; keep separable identity probes to quantify x/y bias.
    const cases = [
      _Case('integer', Offset(50, 52)),
      _Case('positive-low', Offset(50.125, 52.375)),
      _Case('phase17-like', Offset(62.43433538331152, 52)),
      _Case('positive-high', Offset(50.625, 52.875)),
      _Case('negative-low', Offset(-.125, -.375), optical: true),
      _Case('negative-high', Offset(-.625, -.875)),
      _Case('negative-x-positive-y', Offset(-.875, 52.625), optical: true),
      _Case('positive-x-negative-y', Offset(50.625, -.875), optical: true),
      _Case(
        'ancestor-translation',
        Offset(50, 52),
        translate: Offset(.625, -.375),
        optical: true,
      ),
      _Case(
        'ancestor-scale',
        Offset(50.625, 52.375),
        scale: .75,
        translate: Offset(.125, .25),
        optical: true,
      ),
      _Case(
        'outer-translation',
        Offset(50.625, 52.375),
        outer: Offset(13.375, 9.625),
        optical: true,
      ),
      _Case(
        'retained-a',
        Offset(50.125, 52.375),
        inner: Offset(3.125, 4.375),
        optical: true,
      ),
      _Case(
        'retained-b',
        Offset(50.125, 52.375),
        inner: Offset(7.625, 6.875),
        optical: true,
      ),
      _Case(
        'retained-b-inner',
        Offset(50.125, 52.375),
        inner: Offset(7.625, 6.875),
        captureInner: true,
        optical: true,
      ),
      _Case('optical-integer', Offset(50, 52), optical: true),
      _Case(
        'optical-phase17-like',
        Offset(62.43433538331152, 52),
        optical: true,
      ),
      _Case(
        'optical-fractional',
        Offset(62.43433538331152, 52.625),
        optical: true,
      ),
    ];
    const fixed = _Case('fixed-media-dpr', Offset(50.625, 52.375), mediaDpr: 1);
    final baselineMasks = <String, Uint8List>{};
    final baselineMetrics = <String, Map<String, Object>>{};
    final controlMetrics = <String, Map<String, Object>>{};
    bool completed = false;
    try {
      await tester.runAsync(() async {
        await source.verify(image);
        await DropletSurface.precache(_identity, explicitSource: true);
        await DropletSurface.precache(_edge, explicitSource: true);
        h.experimentalProgram = await ui.FragmentProgram.fromAsset(
          'shaders/fractional_parent_space.frag',
        );
      });
      Future<void> collect(_Case c, double ratio) async {
        final row = await h.capture(c, ratio);
        final key = '${c.name}-$ratio';
        final models = row['models'] as Map<String, Map<String, Object>>;
        final nominal = models['unquantized']!;
        final alpha = h.lastAlpha!;
        if (h.mode == _PaintMode.production) {
          baselineMasks[key] = alpha;
          baselineMetrics[key] = nominal;
        } else {
          final baseline = baselineMasks[key]!;
          expect(alpha.length, baseline.length);
          var intersection = 0, union = 0, alphaError = 0, alphaMax = 0;
          for (var i = 0; i < alpha.length; i++) {
            if (alpha[i] >= 128 && baseline[i] >= 128) intersection++;
            if (alpha[i] >= 128 || baseline[i] >= 128) union++;
            final e = (alpha[i] - baseline[i]).abs();
            alphaError += e;
            alphaMax = math.max(alphaMax, e);
          }
          expect(union, greaterThan(0));
          row['baselineAlphaIou'] = intersection / union;
          row['baselineAlphaMae'] = alphaError / alpha.length;
          row['baselineAlphaMax'] = alphaMax;
          row['baselineNominal'] = baselineMetrics[key];
          if (h.mode == _PaintMode.localControl) {
            controlMetrics[key] = nominal;
          } else {
            row['localControlNominal'] = controlMetrics[key];
          }
        }
        // Strict candidate qualification is reported per case, not used to
        // abort the rest of the matrix. A rejected candidate is useful data.
        row['nominalGate'] =
            (nominal['mae'] as double) <= .75 &&
            (nominal['p95'] as int) <= 2 &&
            (nominal['max'] as int) <= 3 &&
            row['allPixelDeepMinAlpha'] == 255 &&
            row['exteriorMaxAlpha'] == 0 &&
            (h.mode == _PaintMode.production ||
                (row['baselineAlphaIou'] as double) >= .98);
        rows.add(row);
      }

      // Mode-major ordering preserves each retained-boundary motion sequence;
      // fresh mount between modes avoids inheriting a different paint path's
      // raster state. Baseline and local control are collected in the same run.
      for (final mode in _PaintMode.values) {
        await tester.pumpWidget(const SizedBox());
        h.mode = mode;
        h.outputPrefix = '${mode.name}-';
        for (final ratio in [1.0, 1.25, 2.0]) {
          for (final c in cases) {
            await h.mount(c, ratio);
            await collect(c, ratio);
          }
        }
        await h.mount(fixed, 1);
        for (final ratio in [1.0, 1.25, 2.0]) {
          await collect(fixed, ratio);
        }
      }
      expect(rows.length, 162);
      for (final mode in _PaintMode.values) {
        final selected = rows.where((r) => r['mode'] == mode.name);
        expect(selected.length, 54);
        debugPrint(
          'FRACTIONAL_PARENT_SUMMARY ${mode.name} '
          '${selected.where((r) => r['nominalGate'] == true).length}/54 '
          'nominal gates',
        );
      }
      // Guard against a broken experimental shader/binder or an invalid
      // oracle. Both modes must work in the simplest integer controls.
      for (final row in rows.where(
        (r) =>
            (r['case'] == 'integer' || r['case'] == 'optical-integer') &&
            r['captureDpr'] == 1.0,
      )) {
        expect(row['nominalGate'], isTrue, reason: 'Integer preflight: $row');
      }
      completed = true;
    } finally {
      if (_output.isNotEmpty) {
        await Directory(_output).create(recursive: true);
        await File('$_output/fractional-parent-space.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'completed': completed,
            'scope':
                'Experimental clear-edge explicit optical paint; '
                'offscreen captures, not actual screen readback.',
            'candidateQualifiedAllCases':
                completed &&
                rows
                    .where((r) => r['mode'] == 'parentSpace')
                    .every((r) => r['nominalGate'] == true),
            'rows': rows,
            'notes': [
              'Production baseline uses DropletSurface; both experimental '
                  'paths share the exact shifted clip and shader.',
              'Parent-space binds the active picture paint offset, not root '
                  'coordinates or a guessed quantization correction.',
              'Local control translates canvas with zero offset uniform.',
              'Candidate gate failure does not mean the diagnostic failed.',
              'No foreground/composited child, live filter, radial, frost, '
                  'rotation, perspective or framebuffer qualification.',
              'Recorded canvas transform and layer identity do not reveal '
                  'the engine raster CTM or prove a raster-cache hit.',
            ],
          }),
        );
      }
      await tester.pumpWidget(const SizedBox());
      image.dispose();
    }
  }, skip: !_parentEnabled);
  testWidgets('isolate fractional runtime shader raster mapping', (
    tester,
  ) async {
    final source = _Source();
    final image = (await tester.runAsync(source.image))!;
    final stageKey = GlobalKey();
    final rows = <Map<String, Object?>>[];
    var completed = false;
    // 112 captures, not another timing benchmark. Isolate the phase17-like
    // failure at three ratios, check negative and high-positive translations,
    // and use physically integral controls at both DPR1 and DPR2.
    const cases = [
      ('integer', Offset(50, 52), 1.0, false),
      ('phase17', Offset(62.43433538331152, 52), 1.0, true),
      ('phase17', Offset(62.43433538331152, 52), 1.25, true),
      ('phase17', Offset(62.43433538331152, 52), 2.0, true),
      ('positive-high', Offset(50.625, 52.875), 1.0, false),
      ('negative-low', Offset(-.125, -.375), 1.0, false),
      ('integer', Offset(50, 52), 2.0, false),
      ('positive-high', Offset(50.625, 52.875), 2.0, false),
    ];
    try {
      final program = (await tester.runAsync(() async {
        await source.verify(image);
        return ui.FragmentProgram.fromAsset(
          'shaders/fractional_parent_space.frag',
        );
      }))!;
      for (final (name, origin, ratio, optical) in cases) {
        for (final target in ['bare-picture', 'repaint-boundary']) {
          Uint8List? baselineAlpha;
          for (final draw in _RasterDraw.values) {
            final shader = program.fragmentShader();
            ui.Image? shot;
            try {
              _bindExperimentalShader(
                shader,
                image,
                optical ? _edge : _identity,
                ratio,
                _body,
                origin,
              );
              final painter = _RasterPainter(shader, origin, ratio, draw);
              if (target == 'bare-picture') {
                shot = (await tester.runAsync(
                  () => _barePicture(painter, ratio),
                ))!;
              } else {
                await tester.pumpWidget(
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: RepaintBoundary(
                        key: stageKey,
                        child: SizedBox.fromSize(
                          size: _stage,
                          child: CustomPaint(painter: painter),
                        ),
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle(
                  const Duration(milliseconds: 16),
                  EnginePhase.sendSemanticsUpdate,
                  const Duration(seconds: 5),
                );
                final boundary =
                    stageKey.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary;
                shot = (await tester.runAsync(
                  () => boundary.toImage(pixelRatio: ratio),
                ))!;
              }
              final label = '$name-${ratio}x-$target-${draw.name}';
              final row = (await tester.runAsync(
                () => _rasterMetrics(
                  shot!,
                  source,
                  painter,
                  optical,
                  target,
                  label,
                ),
              ))!;
              final alpha = row.remove('alpha')! as Uint8List;
              if (draw == _RasterDraw.tightClipped) {
                baselineAlpha = alpha;
              }
              if (draw.clipped) {
                final reference = baselineAlpha!;
                expect(alpha.length, reference.length);
                var intersection = 0, union = 0, error = 0, maxError = 0;
                for (var i = 0; i < alpha.length; i++) {
                  final a = alpha[i], b = reference[i];
                  if (a >= 128 && b >= 128) intersection++;
                  if (a >= 128 || b >= 128) union++;
                  final e = (a - b).abs();
                  error += e;
                  maxError = math.max(maxError, e);
                }
                expect(union, greaterThan(0));
                row['baselineAlphaIou'] = intersection / union;
                row['baselineAlphaMae'] = error / alpha.length;
                row['baselineAlphaMax'] = maxError;
              }
              row['candidateGate'] =
                  row['candidateEligible'] == true &&
                  row['rgbGate'] == true &&
                  row['coverageSanity'] == true &&
                  (row['baselineAlphaIou'] as double) >= .98;
              rows.add(row);
              debugPrint(
                'FRACTIONAL_RASTER $label '
                'nominal=${row['nominal']} '
                'fit=${row['fittedDeltaLogical']} '
                'coverage=${row['coverageSanity']} '
                'candidate=${row['candidateGate']}',
              );
            } finally {
              if (target == 'repaint-boundary') {
                await tester.pumpWidget(const SizedBox());
              }
              shot?.dispose();
              shader.dispose();
            }
          }
        }
      }
      expect(rows.length, 112);
      // A diagnosis may reject every proposed candidate. Require only
      // the original physically integral clipped controls to validate
      // this independent recorder/painter and source oracle.
      for (final row in rows.where(
        (r) =>
            (r['label'] as String).startsWith('integer-') &&
            r['draw'] == _RasterDraw.tightClipped.name,
      )) {
        expect(row['candidateGate'], isTrue, reason: 'Integer preflight: $row');
      }
      completed = true;
    } finally {
      if (_output.isNotEmpty) {
        await Directory(_output).create(recursive: true);
        await File('$_output/fractional-raster-isolation.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'completed': completed,
            'scope':
                'Same optical shader and explicit picture origin; '
                'bare Picture.toImage vs framework RepaintBoundary.toImage.',
            'hostDpr': tester.view.devicePixelRatio,
            'rows': rows,
            'notes': [
              'Bare picture removes the framework layer tree, not every '
                  'internal GPU rasterization step.',
              'Tight vs wide unmasked draws distinguish geometry bounds '
                  'from rounded clip effects. Wide clipped vs wide '
                  'unclipped differ only by the clip operation.',
              'Clipped drawPaint requests the same clip with no explicit '
                  'rect geometry; it is not a bounded production proposal.',
              'Explicit saveLayer controls force opacity254 and have '
                  'separate alpha semantics. Their straight RGB is '
                  'reported but they cannot qualify as a candidate.',
              'No unmasked control can qualify as a rounded optical '
                  'renderer. Candidate gates unchanged for normal clips.',
              'No host-DPR coordinate correction, source mapping changes, '
                  'or framebuffer/backend generalization.',
            ],
          }),
        );
      }
      await tester.pumpWidget(const SizedBox());
      image.dispose();
    }
  }, skip: !_isolationEnabled);
  testWidgets('bounded local and parent optical paint candidates', (
    tester,
  ) async {
    final source = _Source();
    final image = (await tester.runAsync(source.image))!;
    final h = _Harness(tester, source, image);
    final rows = <Map<String, Object?>>[];
    final baseline = <String, Uint8List>{};
    final baselineNominal = <String, Map<String, Object>>{};
    var completed = false;
    // EXACT original 54-case coordinate characterization matrix, including
    // the same optical materials, source region and unchanged probe grid.
    const cases = [
      _Case('integer', Offset(50, 52)),
      _Case('positive-low', Offset(50.125, 52.375)),
      _Case('phase17-like', Offset(62.43433538331152, 52)),
      _Case('positive-high', Offset(50.625, 52.875)),
      _Case('negative-low', Offset(-.125, -.375)),
      _Case('negative-high', Offset(-.625, -.875)),
      _Case('negative-x-positive-y', Offset(-.875, 52.625)),
      _Case('positive-x-negative-y', Offset(50.625, -.875)),
      _Case(
        'ancestor-translation',
        Offset(50, 52),
        translate: Offset(.625, -.375),
      ),
      _Case(
        'ancestor-scale',
        Offset(50.625, 52.375),
        scale: .75,
        translate: Offset(.125, .25),
      ),
      _Case(
        'outer-translation',
        Offset(50.625, 52.375),
        outer: Offset(13.375, 9.625),
      ),
      _Case('retained-a', Offset(50.125, 52.375), inner: Offset(3.125, 4.375)),
      _Case('retained-b', Offset(50.125, 52.375), inner: Offset(7.625, 6.875)),
      _Case(
        'retained-b-inner',
        Offset(50.125, 52.375),
        inner: Offset(7.625, 6.875),
        captureInner: true,
      ),
      _Case('optical-integer', Offset(50, 52), optical: true),
      _Case(
        'optical-phase17-like',
        Offset(62.43433538331152, 52),
        optical: true,
      ),
      _Case(
        'optical-fractional',
        Offset(62.43433538331152, 52.625),
        optical: true,
      ),
    ];
    const fixed = _Case('fixed-media-dpr', Offset(50.625, 52.375), mediaDpr: 1);
    // Supplemental, not replacement, controls with an actual composited
    // foreground. The child has an opaque center marker and outside-corner
    // marker. Verify exact center RGB and all-pixel exterior/alpha; only its
    // footprint is excluded from the supplemental optical RGB probe grid.
    const foregroundCases = [
      (
        _Case('child-phase17', Offset(62.43433538331152, 52), optical: true),
        1.0,
      ),
      (
        _Case(
          'child-scaled',
          Offset(50.625, 52.375),
          scale: .75,
          translate: Offset(.125, .25),
          optical: true,
        ),
        2.0,
      ),
      (
        _Case(
          'child-retained-a',
          Offset(50.125, 52.375),
          inner: Offset(3.125, 4.375),
          optical: true,
        ),
        1.0,
      ),
      (
        _Case(
          'child-retained-b',
          Offset(50.125, 52.375),
          inner: Offset(7.625, 6.875),
          optical: true,
        ),
        1.0,
      ),
      (
        _Case(
          'child-retained-b-inner',
          Offset(50.125, 52.375),
          inner: Offset(7.625, 6.875),
          captureInner: true,
          optical: true,
        ),
        1.0,
      ),
    ];
    try {
      await tester.runAsync(() async {
        await source.verify(image);
        await DropletSurface.precache(_identity, explicitSource: true);
        await DropletSurface.precache(_edge, explicitSource: true);
        h.productionProgram = await ui.FragmentProgram.fromAsset(
          'packages/droplets_ui/shaders/surface_edge_clear.frag',
        );
        h.experimentalProgram = await ui.FragmentProgram.fromAsset(
          'shaders/fractional_parent_space.frag',
        );
      });

      Future<void> collect(_Case c, double ratio) async {
        final row = await h.capture(c, ratio);
        final key = '${c.name}-$ratio';
        final alpha = h.lastAlpha!;
        final models = row['models'] as Map<String, Map<String, Object>>;
        final nominal = models['unquantized']!;
        var iou = 1.0, alphaMae = 0.0;
        var alphaMax = 0;
        if (h.boundedMode == _BoundedMode.production) {
          baseline[key] = alpha;
          baselineNominal[key] = nominal;
        } else {
          final reference = baseline[key]!;
          expect(alpha.length, reference.length);
          var intersection = 0, union = 0, error = 0;
          for (var i = 0; i < alpha.length; i++) {
            final a = alpha[i], b = reference[i];
            if (a >= 128 && b >= 128) intersection++;
            if (a >= 128 || b >= 128) union++;
            final e = (a - b).abs();
            error += e;
            alphaMax = math.max(alphaMax, e);
          }
          expect(union, greaterThan(0));
          iou = intersection / union;
          alphaMae = error / alpha.length;
        }
        row['baselineNominal'] = baselineNominal[key];
        row['baselineAlphaIou'] = iou;
        row['baselineAlphaMae'] = alphaMae;
        row['baselineAlphaMax'] = alphaMax;
        row['exactAlpha'] = alphaMax == 0;
        final childGate =
            !h.foreground ||
            ((row['markerCount'] as int) > 0 && row['markerMaxError'] == 0);
        row['childGate'] = childGate;
        row['nominalGate'] =
            (nominal['mae'] as double) <= .75 &&
            (nominal['p95'] as int) <= 2 &&
            (nominal['max'] as int) <= 3 &&
            row['allPixelDeepMinAlpha'] == 255 &&
            row['exteriorMaxAlpha'] == 0 &&
            iou >= .98 &&
            childGate;
        rows.add(row);
        debugPrint(
          'FRACTIONAL_BOUNDED ${row['mode']} $key '
          'nominal=$nominal exactAlpha=${row['exactAlpha']} '
          'child=$childGate gate=${row['nominalGate']}',
        );
      }

      for (final mode in _BoundedMode.values) {
        await tester.pumpWidget(const SizedBox());
        h.boundedMode = mode;
        h.foreground = false;
        h.outputPrefix = '${mode.name}-';
        for (final ratio in [1.0, 1.25, 2.0]) {
          for (final c in cases) {
            await h.mount(c, ratio);
            await collect(c, ratio);
          }
        }
        // Same painted display list, three capture ratios; no remount.
        await h.mount(fixed, 1);
        for (final ratio in [1.0, 1.25, 2.0]) {
          await collect(fixed, ratio);
        }
        h.foreground = true;
        for (final (c, ratio) in foregroundCases) {
          await h.mount(c, ratio);
          await collect(c, ratio);
        }
      }
      expect(rows.length, 295);
      await tester.runAsync(() => source.verify(image));
      for (final mode in _BoundedMode.values) {
        final selected = rows.where((r) => r['mode'] == mode.name);
        expect(selected.length, 59);
        debugPrint(
          'FRACTIONAL_BOUNDED_SUMMARY ${mode.name} '
          '${selected.where((r) => r['foreground'] == false && r['nominalGate'] == true).length}/54 original gates; '
          '${selected.where((r) => r['foreground'] == true && r['nominalGate'] == true).length}/5 child gates; '
          '${selected.where((r) => r['exactAlpha'] == true).length}/59 exact alpha',
        );
      }
      // Baseline integer controls validate the unchanged oracle. A candidate
      // failing even these controls is rejected in its own report; do not
      // stop before retaining every other native capture.
      for (final row in rows.where(
        (r) =>
            r['mode'] == _BoundedMode.production.name &&
            (r['case'] == 'integer' || r['case'] == 'optical-integer') &&
            r['captureDpr'] == 1.0,
      )) {
        expect(row['nominalGate'], isTrue, reason: 'Integer preflight: $row');
      }
      completed = true;
    } finally {
      if (_output.isNotEmpty) {
        await Directory(_output).create(recursive: true);
        await File('$_output/fractional-bounded-paint.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'completed': completed,
            'scope':
                'Native clear-edge optical local/parent paint under AA '
                'clip; offscreen capture, not a timing benchmark.',
            'sourceBytesVerified': completed,
            'qualifications': {
              for (final mode in _BoundedMode.values)
                mode.name: {
                  'originalGates': rows
                      .where(
                        (r) =>
                            r['mode'] == mode.name &&
                            r['foreground'] == false &&
                            r['nominalGate'] == true,
                      )
                      .length,
                  'childGates': rows
                      .where(
                        (r) =>
                            r['mode'] == mode.name &&
                            r['foreground'] == true &&
                            r['nominalGate'] == true,
                      )
                      .length,
                  'exactAlpha': rows
                      .where(
                        (r) =>
                            r['mode'] == mode.name && r['exactAlpha'] == true,
                      )
                      .length,
                  'allCasesQualified':
                      completed &&
                      rows
                          .where((r) => r['mode'] == mode.name)
                          .every((r) => r['nominalGate'] == true),
                },
            },
            'rows': rows,
            'notes': [
              'Original 54 cases retain the exact source and optical oracle; '
                  'five additional child cases use independent center RGB '
                  'and exterior checks and omit the marker footprint only.',
              'localDrawPaint/localWideRect use the actual package shader '
                  'with zero offset and existing ClipPath/CustomPaint.',
              'ownClipLocal uses the same package shader and translated canvas; '
                  'ownClipParent uses only the existing offset variant.',
              'Both own-clip modes use PaintingContext.pushClipPath around '
                  'shader and child, with a retained ClipPathLayer when needed.',
              'A wide integer LOCAL rectangle is not a target-pixel aligned '
                  'rectangle, and its excess work is not qualified.',
              'drawPaint is bounded by the actual AA clip; this test does not '
                  'establish GPU invocation area/culling or framebuffer parity.',
              'Gate success is not production promotion. Verify other profiles, '
                  'transparent sources, scene paths, transforms, performance, '
                  'and actual screen backends separately.',
            ],
          }),
        );
      }
      await tester.pumpWidget(const SizedBox());
      image.dispose();
    }
  }, skip: !_boundedEnabled);
}

// Production candidate ONLY after native evidence:
// _ExplicitPainter.paint currently binds the intended source rect and draws
// an inflated local rect; surface_edge_clear.frag main obtains p from
// FlutterFragCoord().xy. The previous phase17 CPU replay proved +.434335
// bias in both field and source. Correct p before *all* optics, not merely
// uSource. _bind slots 38/39 (uEnvironment.xy) are currently zero and main
// derives environment.xy from viewport, so an explicit-only opt-in
// candidate could carry a verified local bias there. Do not change the
// live/GPU ABI or assume source rect origin equals surface origin.
// For known positive axis-aligned CTM and target-specific quantizer Q:
// biasLocal=(origin*effectiveDpr-Q(origin*effectiveDpr))/(effectiveDpr*scale).
// A CustomPainter cannot generally know actual raster target CTM; a
// RenderProxyBox or parent-space paint path might be needed. Verify both
// offscreen and real window framebuffer before broad enablement, and keep
// arbitrary transforms/retained layers out of scope until validated.
