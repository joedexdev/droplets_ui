// Internal renderer for Checkbox.tsx / glass/physics.ts at
// 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import 'droplet_reference_track.dart' show referenceAccent;

const referenceCheckboxDefaultShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(5)),
);

double _mix(double a, double b, double t) => a + (b - a) * t;

/// The same painter supplies the visible recessed box AND the sampled local
/// source. The mark is never a foreground overlay on an optical cap.
@immutable
class CheckboxMarkFrame {
  const CheckboxMarkFrame({
    required this.box,
    required this.shape,
    required this.direction,
    required this.well,
    required this.accent,
    required this.mark,
    required this.surface,
    required this.fill,
    required this.mixed,
    required this.side,
  });

  final double box, fill, mixed;
  final OutlinedBorder shape;
  final TextDirection direction;
  final Color well, accent, mark, surface;
  final BorderSide side;

  OutlinedBorder shapeAt(double size) {
    if (shape == referenceCheckboxDefaultShape) {
      return RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(size * .3),
      );
    }
    if (shape is CircleBorder) {
      // DropletSurface supports rounded rectangles, not CircleBorder.
      return RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(size / 2),
      );
    }
    final scaled = shape.scale(size / box);
    return (scaled is OutlinedBorder ? scaled : shape).copyWith(
      side: BorderSide.none,
    );
  }

  void _stroke(Canvas canvas, Path path, Paint paint, double p) {
    if (p <= .02 || paint.color.a <= 0) return;
    final metric = path.computeMetrics().first;
    // Equivalent to the upstream dash of total length and offset
    // (1-progress)*length. Round cap and joins retained.
    canvas.drawPath(metric.extractPath(0, metric.length * p), paint);
  }

  void paint(Canvas canvas, Offset center) {
    final rect = Rect.fromCenter(center: center, width: box, height: box);
    final outline = shapeAt(box).getOuterPath(rect, textDirection: direction);
    canvas.drawPath(outline, Paint()..color = well);
    final p = fill.clamp(0.0, 1.0);
    if (p > 0) {
      // Canvas2D globalAlpha applies to both the fill and mark independently;
      // retain that source-over behavior (not an isolated group opacity).
      canvas.drawPath(
        outline,
        Paint()..color = accent.withValues(alpha: accent.a * p),
      );
      final check = Path()
        ..moveTo(center.dx - .27 * box, center.dy + .02 * box)
        ..lineTo(center.dx - .08 * box, center.dy + .2 * box)
        ..lineTo(center.dx + .29 * box, center.dy - .2 * box);
      final dash = Path()
        ..moveTo(center.dx - .24 * box, center.dy)
        ..lineTo(center.dx + .24 * box, center.dy);
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .13 * box
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      pen.color = mark.withValues(alpha: mark.a * p * (1 - mixed));
      _stroke(canvas, check, pen, p);
      // Tristate is a Flutter extension, with the same reveal and source
      // sampling as the reference check. It is not a second overlay.
      pen.color = mark.withValues(alpha: mark.a * p * mixed);
      _stroke(canvas, dash, pen, p);
    }
    if (side.style != BorderStyle.none) {
      canvas.save();
      try {
        canvas.clipPath(outline);
        canvas.drawPath(
          outline,
          Paint()
            ..color = side.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = side.width == 0 ? 0 : side.width * 2,
        );
      } finally {
        canvas.restore();
      }
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CheckboxMarkFrame &&
      box == other.box &&
      shape == other.shape &&
      direction == other.direction &&
      well == other.well &&
      accent == other.accent &&
      mark == other.mark &&
      surface == other.surface &&
      fill == other.fill &&
      mixed == other.mixed &&
      side == other.side;

  @override
  int get hashCode => Object.hash(
    box,
    shape,
    direction,
    well,
    accent,
    mark,
    surface,
    fill,
    mixed,
    side,
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.frame);
  final CheckboxMarkFrame frame;
  @override
  void paint(Canvas canvas, Size size) =>
      frame.paint(canvas, size.center(Offset.zero));
  @override
  bool shouldRepaint(_MarkPainter old) => old.frame != frame;
}

// In high contrast, the whole mark and focus indicator have a controlled
// opaque substrate. Paint the real mark directly, with no glass sample or
// disabled group opacity. The focus ring has its own neutral padding.
class _ContrastMarkPainter extends CustomPainter {
  const _ContrastMarkPainter(this.frame, this.focused);

  final CheckboxMarkFrame frame;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final edge = frame.surface == const Color(0xFF000000)
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF000000);
    Path surround(double extent) =>
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(extent * .22),
        ).getOuterPath(
          Rect.fromCenter(center: center, width: extent, height: extent),
        );

    final outer = surround(frame.box + 14);
    canvas.drawPath(outer, Paint()..color = frame.surface);
    canvas.drawPath(
      outer,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    frame.paint(canvas, center);
    if (focused) {
      canvas.drawPath(
        surround(frame.box + 8),
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_ContrastMarkPainter oldDelegate) =>
      frame != oldDelegate.frame || focused != oldDelegate.focused;
}

/// Always-clear cap (rest frost=0), including nonzero rest refraction.
/// Map the reference design-unit bend, bevel and LOD shift to the existing
/// edge profile. No shader or ABI changes are needed.
DropletMaterial checkboxCapMaterial(
  double box,
  double swell,
  double press, {
  DropletPressLight? pressLight,
}) {
  final unit = box / 100;
  final pc = press.clamp(0.0, 1.0);
  final k = swell; // (100*1.2*swell)/120
  final height = box * 1.2 * _mix(1, swell, press.clamp(-.12, 1.15));
  final actualUnit = height / 120;
  final bend = _mix(37 * k * .55, 37 * k, pc) * unit;
  final bevel = math.max(2.0, _mix(120 * .42, 62 * k, pc)) * unit;
  final lodAdjustment = math.log(unit / actualUnit) / math.ln2;
  return DropletMaterial(
    tint: const Color(0x00000000),
    optics: DropletOptics(
      refraction: (bend / (44 * actualUnit)).clamp(0.0, 4.0),
      dispersion: .12,
      thickness: bevel.clamp(0.0, 128.0),
      bendDepth: (bevel / (50.4 * actualUnit)).clamp(.05, 4.0),
      clearBlur: (.35 + lodAdjustment).clamp(0.0, 8.0),
      clearBlurEdge: (2.2 + lodAdjustment).clamp(0.0, 8.0),
      light: 1,
      pressLight: pressLight,
    ),
  );
}

class ReferenceCheckboxCap extends StatefulWidget {
  const ReferenceCheckboxCap({
    super.key,
    required this.frame,
    required this.press,
    required this.swell,
    required this.material,
    required this.enabled,
    required this.focused,
  });

  final CheckboxMarkFrame frame;
  final double press, swell;
  final DropletMaterial material;
  final bool enabled, focused;

  double get capSize =>
      frame.box * 1.2 * _mix(1, swell, press.clamp(-.12, 1.15));
  OutlinedBorder get capShape => frame.shapeAt(capSize);

  @override
  State<ReferenceCheckboxCap> createState() => _ReferenceCheckboxCapState();
}

class _ReferenceCheckboxCapState extends State<ReferenceCheckboxCap> {
  ui.Image? _image;
  CheckboxMarkFrame? _cached;
  int? _pixels;
  double? _extent;

  void _release() {
    _image?.dispose();
    _image = null;
    _cached = null;
    _pixels = null;
    _extent = null;
  }

  DropletImageSource? _source(double dpr) {
    final frame = widget.frame;
    // Fixed symmetric extent independent of spring size. Includes all
    // refraction reach, even the maximum supported swell and overshoot.
    final extent = frame.box * 4;
    final pixels = (extent * dpr.clamp(1.0, 3.0)).ceil().clamp(1, 384).toInt();
    if (_image == null ||
        _cached != frame ||
        _pixels != pixels ||
        _extent != extent) {
      _release();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, pixels.toDouble(), pixels.toDouble()),
      )..scale(pixels / extent);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, extent, extent),
        Paint()..color = frame.surface,
      );
      frame.paint(canvas, Offset(extent / 2, extent / 2));
      final picture = recorder.endRecording();
      try {
        _image = picture.toImageSync(pixels, pixels);
        _cached = frame;
        _pixels = pixels;
        _extent = extent;
      } catch (_) {
        // Keep the directly drawn mark usable on unsupported targets.
        _release();
      } finally {
        picture.dispose();
      }
    }
    final image = _image;
    if (image == null) return null;
    final side = widget.capSize * pixels / extent;
    final result = DropletImageSource(
      image,
      rect: Rect.fromCenter(
        center: Offset(pixels / 2, pixels / 2),
        width: side,
        height: side,
      ),
    );
    return result.isValid ? result : null;
  }

  @override
  Widget build(BuildContext context) {
    final frame = widget.frame;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (highContrast) {
      _release();
      return IgnorePointer(
        child: ExcludeSemantics(
          child: CustomPaint(
            painter: _ContrastMarkPainter(frame, widget.focused),
            child: const SizedBox.expand(),
          ),
        ),
      );
    }
    final source = widget.material.isSolid
        ? null
        : _source(
            MediaQuery.maybeDevicePixelRatioOf(context) ??
                View.of(context).devicePixelRatio,
          );
    if (widget.material.isSolid) _release();
    final cap = widget.capSize;
    final shape = widget.capShape;
    final pc = widget.press.clamp(0.0, 1.0);
    final k = widget.swell;
    final unit = frame.box / 100;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: widget.enabled ? 1 : .4,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (source != null || widget.material.isSolid)
                OverflowBox(
                  minWidth: cap,
                  maxWidth: cap,
                  minHeight: cap,
                  maxHeight: cap,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shape,
                      color: widget.material.isSolid
                          ? widget.material.tint
                          : null,
                      shadows: source == null
                          ? null
                          : [
                              BoxShadow(
                                color: const Color(0xFF000000)
                                    .withValues(alpha: .12 * _mix(.55, 1, pc)),
                                blurRadius: 34 * k * unit * _mix(.6, 1, pc),
                                offset: Offset(
                                  0,
                                  22 * k * unit * _mix(.5, 1, pc),
                                ),
                              ),
                            ],
                    ),
                  ),
                ),
              Positioned.fill(child: CustomPaint(painter: _MarkPainter(frame))),
              if (source != null)
                OverflowBox(
                  minWidth: cap,
                  maxWidth: cap,
                  minHeight: cap,
                  maxHeight: cap,
                  child: DropletSurface(
                    source: source,
                    renderer: DropletRenderMode.explicit,
                    shape: shape,
                    material: widget.material,
                    child: const SizedBox.expand(),
                  ),
                ),
              if (widget.focused)
                OverflowBox(
                  minWidth: cap + 6,
                  maxWidth: cap + 6,
                  minHeight: cap + 6,
                  maxHeight: cap + 6,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: frame
                          .shapeAt(cap + 6)
                          .copyWith(
                            side: const BorderSide(
                              color: referenceAccent,
                              width: 2,
                            ),
                          ),
                    ),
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
    _release();
    super.dispose();
  }
}
