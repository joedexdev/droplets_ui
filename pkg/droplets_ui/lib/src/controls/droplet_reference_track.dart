// Internal, local track renderer for the pinned canvas controls.
// Based on Switch.tsx, RangeSlider.tsx, glass/{draw,physics,tokens,runtime}.ts
// at 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_diagnostics.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';

const referenceAccent = Color(0xFF3291FF);
Color referenceTrack(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFF34353B)
    : const Color(0xFFC6C5C9);
Color referenceSurface(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFF17181C)
    : const Color(0xFFDEDFE2);

abstract interface class _OpticalTrack {
  void paint(Canvas canvas);
}

/// Same geometry and draw commands in the visible track and optical source.
@immutable
class ControlTrack implements _OpticalTrack {
  const ControlTrack({
    required this.rect,
    required this.inactive,
    required this.active,
    required this.progress,
    required this.rtl,
    this.wholeFill = false,
  });

  final Rect rect;
  final Color inactive, active;
  final double progress;
  final bool rtl, wholeFill;

  @override
  void paint(Canvas canvas) {
    final radius = Radius.circular(rect.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = inactive,
    );
    final p = progress.clamp(0.0, 1.0);
    if (p == 0 || rect.isEmpty) return;
    final width = wholeFill
        ? rect.width
        : math.min(rect.width, math.max(rect.height, rect.width * p));
    final fill = Rect.fromLTWH(
      rtl ? rect.right - width : rect.left,
      rect.top,
      width,
      rect.height,
    );
    final color = wholeFill ? active.withValues(alpha: active.a * p) : active;
    canvas.drawRRect(
      RRect.fromRectAndRadius(fill, radius),
      Paint()..color = color,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ControlTrack &&
      rect == other.rect &&
      inactive == other.inactive &&
      active == other.active &&
      progress == other.progress &&
      rtl == other.rtl &&
      wholeFill == other.wholeFill;
  @override
  int get hashCode =>
      Object.hash(rect, inactive, active, progress, rtl, wholeFill);
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter(this.track);
  final _OpticalTrack track;
  @override
  void paint(Canvas canvas, Size size) => track.paint(canvas);
  @override
  bool shouldRepaint(_TrackPainter old) => old.track != track;
}

typedef _TrackTextureKey = ({
  ui.FlutterView view,
  Rect extent,
  _OpticalTrack track,
  Color surface,
  double ratio,
});

class _SharedTrackImage {
  _SharedTrackImage(this.image);
  final ui.Image image;
  int owners = 1;
}

/// Exactly matching immutable local track sources may share image storage.
/// Only live leases are retained; no historical or cross-view image cache.
/// Each lens keeps its own sampling region and DropletSurface image clone.
class _TrackTexture {
  static final _live = <_TrackTextureKey, _SharedTrackImage>{};
  _TrackTextureKey? _key;
  _SharedTrackImage? _entry;

  void release() {
    final entry = _entry;
    final key = _key;
    _entry = null;
    _key = null;
    if (entry == null) return;
    if (--entry.owners == 0) {
      _live.remove(key);
      entry.image.dispose();
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.trackImageReleased);
      }
    }
  }

  void update({
    required ui.FlutterView view,
    required double dpr,
    required Size size,
    required double padding,
    required _OpticalTrack track,
    required Color surface,
    required bool active,
    bool retainIfUnchanged = false,
  }) {
    if (!active && (!retainIfUnchanged || _entry == null)) {
      release();
      return;
    }
    final extent = (Offset.zero & size).inflate(padding);
    if (!extent.isFinite || extent.isEmpty) {
      release();
      return;
    }
    final ratio = math.min(
      dpr.clamp(1.0, 3.0),
      math.sqrt(262144 / (extent.width * extent.height)),
    );
    final key = (
      view: view,
      extent: extent,
      track: track,
      surface: surface,
      ratio: ratio,
    );
    if (_key == key) return;
    release();
    if (!active || !ratio.isFinite || ratio <= 0) return;
    final shared = _live[key];
    if (shared != null) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.trackImageShared);
      }
      shared.owners++;
      _key = key;
      _entry = shared;
      return;
    }
    final width = math.max(1, (extent.width * ratio).floor());
    final height = math.max(1, (extent.height * ratio).floor());
    if (width > 4096 || height > 4096 || width * height > 262144) return;
    final recorder = ui.PictureRecorder();
    final canvas =
        Canvas(
            recorder,
            Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          )
          ..scale(width / extent.width, height / extent.height)
          ..translate(-extent.left, -extent.top);
    canvas.drawRect(extent, Paint()..color = surface);
    track.paint(canvas);
    final picture = recorder.endRecording();
    try {
      final entry = _SharedTrackImage(picture.toImageSync(width, height));
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.trackImageCreated);
        DropletDiagnostics.count(
          DropletDiagnosticCounter.trackPixelsCreated,
          width * height,
        );
      }
      _live[key] = entry;
      _entry = entry;
      _key = key;
    } catch (_) {
      // Unsupported picture images retain the existing flat fallback.
    } finally {
      picture.dispose();
    }
  }

  DropletImageSource? sourceFor(Rect lens) {
    final image = _entry?.image;
    final extent = _key?.extent;
    if (image == null ||
        extent == null ||
        !lens.isFinite ||
        lens.isEmpty ||
        lens.left < extent.left ||
        lens.top < extent.top ||
        lens.right > extent.right ||
        lens.bottom > extent.bottom) {
      return null;
    }
    final scaleX = image.width / extent.width;
    final scaleY = image.height / extent.height;
    final source = DropletImageSource(
      image,
      rect: Rect.fromLTWH(
        (lens.left - extent.left) * scaleX,
        (lens.top - extent.top) * scaleY,
        lens.width * scaleX,
        lens.height * scaleY,
      ),
    );
    return source.isValid ? source : null;
  }
}

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Map spatial optics into the supported local shader ABI. Its edge bend
/// magnitude is 44 * actual lens height / 120 * refraction; compensate
/// for that actual height to retain the original design-unit bend in px.
/// The package combines rim/inner/top light in one parameter and uses
/// approximated LOD taps rather than the upstream hardware mip pyramid.
DropletMaterial referenceLens({
  required double press,
  required double unit,
  required double height,
  required double restHeight,
  required double pressedRefraction,
  required double restRefraction,
  required double bevel,
  DropletMaterial? override,
}) {
  final pc = press.clamp(0.0, 1.0);
  if (override != null) {
    return DropletMaterial.lerp(
      const DropletMaterial.solid(Color(0xFFFFFFFF)),
      override,
      pc,
    ).copyWith(isSolid: pc == 0 || override.isSolid);
  }
  final bend =
      _mix(restRefraction, pressedRefraction, pc) * _mix(.06, 1, pc) * unit;
  final actualUnit = math.max(height / 120, .001);
  final actualBevel = math.max(
    2 * unit,
    _mix(restHeight * .42, bevel, pc) * unit,
  );
  final lodAdjustment = math.log(unit / actualUnit) / math.ln2;
  // Frost is applied by the separate resting-palette overlay below, not
  // by fabricating a tint over an absent source.
  return DropletMaterial(
    tint: const Color(0x00000000),
    optics: DropletOptics(
      refraction: (bend / (44 * actualUnit)).clamp(0.0, 4.0),
      dispersion: .12 * pc,
      thickness: actualBevel.clamp(0.0, 128.0),
      bendDepth: (actualBevel / (50.4 * actualUnit)).clamp(.05, 4.0),
      clearBlur: (.35 + lodAdjustment).clamp(0.0, 8.0),
      clearBlurEdge: (2.2 + lodAdjustment).clamp(0.0, 8.0),
      light: pc,
    ),
  );
}

/// The reference frost palette is a distance-field mix between #ffffff
/// and #e9ebef. Approximate that radial depth curve with inset capsules;
/// the actual clear portion underneath is rendered by DropletSurface.
class _FrostPainter extends CustomPainter {
  const _FrostPainter(this.opacity, this.radius, this.bevel, this.center);
  final double opacity, radius, bevel;
  final Color center;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0 || size.isEmpty) return;
    final rect = Offset.zero & size;
    final path = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    // Draw into a layer so ring overlap does not compound the opacity.
    if (opacity < 1) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.trackFrostLayer);
      }
      canvas.saveLayer(
        rect,
        Paint()..color = Color.from(alpha: opacity, red: 1, green: 1, blue: 1),
      );
    }
    try {
      final edgeColor = center == const Color(0xFFFFFFFF)
          ? const Color(0xFFE9EBEF)
          : Color.lerp(center, const Color(0xFFE9EBEF), .2)!;
      final paint = Paint()..color = edgeColor;
      canvas.drawRRect(path, paint);
      final reach = math.min(size.shortestSide / 2, bevel);
      const steps = 8;
      for (var i = 1; i <= steps; i++) {
        final d = reach * i / (steps + 1);
        final t = (d / math.max(bevel, .001)).clamp(0.0, 1.0);
        final h = math.sqrt(1 - math.pow(1 - math.pow(t, 1 / 1.4), 2));
        final edge = math.pow(1 - h, 1.6).toDouble();
        paint.color = Color.lerp(center, edgeColor, edge)!;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            rect.deflate(d),
            Radius.circular(math.max(0, radius - d)),
          ),
          paint,
        );
      }
    } finally {
      if (opacity < 1) canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FrostPainter old) =>
      old.opacity != opacity ||
      old.radius != radius ||
      old.bevel != bevel ||
      old.center != center;
}

/// A real bounded track image, not a capture of arbitrary ancestor pixels.
/// The pinned renderer fills transparent source texels with a theme surface
/// color. We reproduce that fill here, without painting it outside the lens.
/// Picture.toImageSync returns a lazily rasterized image; one handle per
/// active control is retained, with no unbounded cache or asynchronous
/// stale-frame race. DropletSurface clones the handle before its use.
class ReferenceControlGlass extends StatefulWidget {
  const ReferenceControlGlass({
    super.key,
    required this.size,
    required this.track,
    required this.lens,
    required this.radius,
    required this.press,
    required this.material,
    required this.surface,
    required this.bevel,
    required this.shadowSoftness,
    required this.shadowOffset,
    this.enabled = true,
    this.focused = false,
    this.customMaterial = false,
    this.restColor = const Color(0xFFFFFFFF),
    this.sourceShift = Offset.zero,
  });

  final Size size;
  final ControlTrack track;
  final Rect lens;
  final double radius, press, bevel, shadowSoftness, shadowOffset;
  final DropletMaterial material;
  final Color surface;
  final Color restColor;
  final Offset sourceShift;
  final bool enabled, focused, customMaterial;

  @override
  State<ReferenceControlGlass> createState() => _ReferenceControlGlassState();
}

class _ReferenceControlGlassState extends State<ReferenceControlGlass> {
  final _texture = _TrackTexture();

  void _prepare(BuildContext context) {
    final view = View.of(context);
    _texture.update(
      view: view,
      dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? view.devicePixelRatio,
      size: widget.size,
      padding: math.max(64.0, widget.size.height * 1.5),
      track: widget.track,
      surface: widget.surface,
      active: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pc = widget.press.clamp(0.0, 1.0);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (pc > 0 && !widget.material.isSolid && !highContrast) {
      _prepare(context);
    } else {
      _texture.release();
    }
    final source = _texture.sourceFor(widget.lens.shift(widget.sourceShift));
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(widget.radius),
    );
    final solidOverride =
        pc > 0 && widget.customMaterial && widget.material.isSolid;
    // Upstream pressedLens: 0.12 * lerp(.55, 1, pc) * clear, with clear = pc
    // for controls whose resting pill is fully frosted (slider and switch).
    final shadowAlpha = .12 * (.55 + .45 * pc) * pc;
    final frost = widget.customMaterial && source != null
        ? 0.0
        : source == null
        ? 1.0
        : 1 - pc;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: widget.enabled ? 1 : .4,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (widget.focused)
                Positioned.fromRect(
                  rect: widget.track.rect.inflate(3),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        widget.track.rect.height,
                      ),
                      border: Border.all(color: referenceAccent, width: 2),
                    ),
                  ),
                ),
              Positioned.fill(
                child: CustomPaint(painter: _TrackPainter(widget.track)),
              ),
              if (pc > 0)
                Positioned.fromRect(
                  rect: widget.lens,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.radius),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF000000)
                              .withValues(alpha: shadowAlpha),
                          blurRadius: widget.shadowSoftness,
                          offset: Offset(0, widget.shadowOffset),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned.fromRect(
                rect: widget.lens,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (source != null)
                      DropletSurface(
                        shape: shape,
                        source: source,
                        renderer: DropletRenderMode.explicit,
                        material: widget.material,
                        child: const SizedBox.expand(),
                      )
                    else if (solidOverride)
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: widget.material.tint,
                          shape: shape,
                        ),
                      ),
                    if (frost > 0 && !solidOverride)
                      CustomPaint(
                        painter: _FrostPainter(
                          frost,
                          widget.radius,
                          widget.bevel,
                          widget.restColor,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _texture.release();
    super.dispose();
  }
}

/// The native dual-thumb extension: exactly one interval, not two overlapping
/// single-ended fills. Physical endpoints are already resolved by RangeSlider
/// (including its directionality, padding and discrete thumb placement).
@immutable
class ReferenceRangeTrack implements _OpticalTrack {
  const ReferenceRangeTrack({
    required this.rect,
    required this.start,
    required this.end,
    required this.inactive,
    required this.active,
  });

  final Rect rect;
  final Offset start, end;
  final Color inactive, active;

  Rect get interval => Rect.fromLTRB(
    math.min(start.dx, end.dx).clamp(rect.left, rect.right),
    rect.top,
    math.max(start.dx, end.dx).clamp(rect.left, rect.right),
    rect.bottom,
  );

  @override
  void paint(Canvas canvas) {
    if (rect.isEmpty) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()..color = inactive,
    );
    final fill = interval;
    if (fill.isEmpty) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        fill,
        Radius.circular(math.min(fill.width, fill.height) / 2),
      ),
      Paint()..color = active,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReferenceRangeTrack &&
      rect == other.rect &&
      start == other.start &&
      end == other.end &&
      inactive == other.inactive &&
      active == other.active;

  @override
  int get hashCode => Object.hash(rect, start, end, inactive, active);
}

@immutable
class ReferenceRangeLens {
  const ReferenceRangeLens({
    required this.rect,
    required this.radius,
    required this.press,
    required this.material,
    required this.bevel,
    required this.shadowSoftness,
    required this.shadowOffset,
  });

  final Rect rect;
  final double radius, press, bevel, shadowSoftness, shadowOffset;
  final DropletMaterial material;
}

/// Dual-thumb visual counterpart to ReferenceControlGlass. Owns at most one
/// bounded local texture, sampled by either/both independent lenses. The
/// source is redrawn only if the measured interval or source environment
/// changes, never for press-only geometry or a material-only change.
class ReferenceRangeGlass extends StatefulWidget {
  const ReferenceRangeGlass({
    super.key,
    required this.size,
    required this.track,
    required this.start,
    required this.end,
    required this.startOnTop,
    required this.surface,
    required this.enabled,
    required this.focused,
    required this.customMaterial,
    this.animating = false,
  });

  final bool animating;
  final Size size;
  final ReferenceRangeTrack track;
  final ReferenceRangeLens start, end;
  final bool startOnTop, enabled, focused, customMaterial;
  final Color surface;

  @override
  State<ReferenceRangeGlass> createState() => _ReferenceRangeGlassState();
}

class _ReferenceRangeGlassState extends State<ReferenceRangeGlass> {
  final _texture = _TrackTexture();

  void _prepare(BuildContext context, bool active) {
    final view = View.of(context);
    _texture.update(
      view: view,
      dpr: MediaQuery.maybeDevicePixelRatioOf(context) ?? view.devicePixelRatio,
      size: widget.size,
      padding: math.max(64.0, widget.track.rect.height * 5),
      track: widget.track,
      surface: widget.surface,
      active: active,
      // A damped release can cross zero before a small positive rebound.
      // Keep the identical image until the ticker actually settles.
      retainIfUnchanged: widget.animating,
    );
  }

  Widget _lens(ReferenceRangeLens lens, String name, bool optical) {
    final pc = lens.press.clamp(0.0, 1.0);
    final needsSource = optical && pc > 0 && !lens.material.isSolid;
    final source = needsSource ? _texture.sourceFor(lens.rect) : null;
    if (DropletDiagnostics.enabled && needsSource && source == null) {
      DropletDiagnostics.count(DropletDiagnosticCounter.trackMissingSource);
    }
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(lens.radius),
    );
    final solid = pc > 0 && widget.customMaterial && lens.material.isSolid;
    final frost = widget.customMaterial && source != null
        ? 0.0
        : source == null
        ? 1.0
        : 1 - pc;
    return Positioned.fromRect(
      key: ValueKey('range-lens-$name'),
      rect: lens.rect,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(lens.radius),
          boxShadow: pc > 0
              ? [
                  BoxShadow(
                    color: const Color(0xFF000000).withValues(alpha: .12 * pc),
                    blurRadius: lens.shadowSoftness,
                    offset: Offset(0, lens.shadowOffset),
                  ),
                ]
              : const [],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (source != null)
              DropletSurface(
                source: source,
                renderer: DropletRenderMode.explicit,
                shape: shape,
                material: lens.material,
                child: const SizedBox.expand(),
              )
            else if (solid)
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: lens.material.tint,
                  shape: shape,
                ),
              ),
            if (frost > 0 && !solid)
              CustomPaint(
                painter: _FrostPainter(
                  frost,
                  lens.radius,
                  lens.bevel,
                  const Color(0xFFFFFFFF),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final optical =
        widget.enabled && !(MediaQuery.maybeHighContrastOf(context) ?? false);
    if (optical) {
      _prepare(
        context,
        (widget.start.press > 0 && !widget.start.material.isSolid) ||
            (widget.end.press > 0 && !widget.end.material.isSolid),
      );
    } else {
      _texture.release();
    }
    final start = _lens(widget.start, 'start', optical);
    final end = _lens(widget.end, 'end', optical);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: widget.enabled ? 1 : .4,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (widget.focused && widget.enabled)
                Positioned.fromRect(
                  rect: widget.track.rect.inflate(3),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        widget.track.rect.height,
                      ),
                      border: Border.all(color: referenceAccent, width: 2),
                    ),
                  ),
                ),
              Positioned.fill(
                child: CustomPaint(painter: _TrackPainter(widget.track)),
              ),
              if (widget.startOnTop) ...[end, start] else ...[start, end],
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _texture.release();
    super.dispose();
  }
}
