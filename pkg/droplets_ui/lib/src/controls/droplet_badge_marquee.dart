import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_badge_position.dart';

/// Pinned GlassBadge source coordinates, independent of display DPR.
/// Internal implementation detail, also used by focused geometry tests.
class BadgeMarqueeGeometry {
  BadgeMarqueeGeometry(this.size, this.textWidth, {required this.still});

  final Size size;
  final double textWidth;
  final bool still;

  static const padX = 6.0;
  static const padTop = 8.0;
  static const maxPixels = 262144;
  static const maxDimension = 2048;
  double get padBottom => (size.height * .9 + 6).roundToDouble();
  double get period => textWidth + 12;

  // One extra period makes all phase-shifted sample regions valid.
  Size textureSize({required bool atlas}) => Size(
    size.width + 2 * padX + (atlas && !still ? period : 0),
    size.height + padTop + padBottom,
  );

  Rect region(double phase, {required bool atlas}) => Rect.fromLTWH(
    padX + (atlas && !still ? (phase % 1) * period : 0),
    padTop,
    size.width,
    size.height,
  );

  static Size pixels(Size logical, double dpr) {
    final scale = math.min(
      dpr.clamp(1.0, 3.0),
      math.min(
        maxDimension / math.max(logical.width, logical.height),
        math.sqrt(maxPixels / (logical.width * logical.height)),
      ),
    );
    return Size(
      math.max(1, (logical.width * scale).floor()).toDouble(),
      math.max(1, (logical.height * scale).floor()).toDouble(),
    );
  }

  static DropletMaterial material(double height, {double tint = 1.0}) {
    // Upstream: h/80 design unit, OPTICS = .9, bevel 80*.42,
    // refraction 22*.9. Core uses h/120 and 44*unit.
    // With tint <= 0.6 the badge counts as clear glass and mirrors neighbors.
    const lodShift = .5849625007211562; // log2(120/80)
    return DropletMaterial(
      tint: const Color(0x00000000), // the texture already contains the tint
      optics: DropletOptics(
        refraction: .675,
        dispersion: .12,
        magnify: .1,
        thickness: height * .42,
        clearBlur: lodShift,
        clearBlurEdge: 2.2 + lodShift,
        reflection: tint <= 0.6 ? 0.25 : 0.0,
      ),
    );
  }
}

/// The upstream hover velocity recurrence. Phase remains bounded forever.
class BadgeMarqueeMotion {
  double phase = 0, rate = 1;
  void step(double seconds, double speed, bool hovered) {
    rate += ((hovered ? 3.5 : 1.0) - rate) * math.min(1.0, seconds * 1.6);
    phase = (phase + seconds * speed * rate) % 1;
  }
}

/// Internal passive anchored composition. MouseRegion observes the anchor,
/// while the overlay cannot consume its pointer events.
class BadgeMarquee extends StatefulWidget {
  const BadgeMarquee({
    super.key,
    required this.text,
    required this.width,
    required this.height,
    required this.backgroundColor,
    required this.textColor,
    required this.dotColor,
    required this.textStyle,
    required this.speed,
    required this.tint,
    required this.backdropColor,
    required this.backdrop,
    required this.animate,
    required this.hovered,
    required this.alignment,
    required this.offset,
    required this.semanticsLabel,
    required this.child,
  });

  final String text;
  final double width, height, speed, tint;
  final Color backgroundColor, textColor, dotColor;
  final TextStyle? textStyle;
  final Color? backdropColor;
  final DropletImageSource? backdrop;
  final bool animate;
  final bool? hovered;
  final AlignmentGeometry? alignment;
  final Offset? offset;
  final String? semanticsLabel;
  final Widget? child;

  @override
  State<BadgeMarquee> createState() => _BadgeMarqueeState();
}

class _BadgeMarqueeState extends State<BadgeMarquee> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.width.isFinite ||
        widget.width < 2 ||
        widget.width > 256 ||
        !widget.height.isFinite ||
        widget.height < 2 ||
        widget.height > 64 ||
        !widget.speed.isFinite ||
        widget.speed < 0 ||
        widget.speed > 20 ||
        !widget.tint.isFinite ||
        widget.tint < 0 ||
        widget.tint > 1) {
      throw ArgumentError('Invalid bounded badge marquee configuration.');
    }
    final body = SizedBox(
      width: widget.width,
      height: widget.height,
      child: _MarqueeBody(
        text: widget.text,
        ink: widget.textColor,
        dot: widget.dotColor,
        style: widget.textStyle,
        paint: widget.backgroundColor,
        tint: widget.tint,
        backdropColor: widget.backdropColor,
        backdrop: widget.backdrop,
        speed: widget.speed,
        animate: widget.animate,
        hovered: widget.hovered ?? _hover,
      ),
    );

    Widget overlay(Widget? anchor) => IgnorePointer(
      child: Semantics(
        label: widget.semanticsLabel ?? widget.text,
        child: ExcludeSemantics(
          child: DropletBadgePosition(
            extent: widget.height,
            alignment: widget.alignment,
            offset: widget.offset,
            anchored: anchor != null,
            child: body,
          ),
        ),
      ),
    );

    final anchor = widget.child;
    return MouseRegion(
      opaque: false,
      hitTestBehavior: HitTestBehavior.translucent,
      onEnter: (event) {
        if (event.kind == ui.PointerDeviceKind.mouse && !_hover) {
          setState(() => _hover = true);
        }
      },
      onExit: (_) {
        if (_hover) setState(() => _hover = false);
      },
      child: anchor == null
          ? overlay(null)
          : Stack(
              clipBehavior: Clip.none,
              children: [
                anchor,
                Positioned.fill(child: overlay(const SizedBox.expand())),
              ],
            ),
    );
  }
}

class _MarqueeBody extends StatefulWidget {
  const _MarqueeBody({
    required this.text,
    required this.ink,
    required this.dot,
    required this.style,
    required this.paint,
    required this.tint,
    required this.backdropColor,
    required this.backdrop,
    required this.speed,
    required this.animate,
    required this.hovered,
  });
  final String text;
  final Color ink, dot, paint;
  final TextStyle? style;
  final double tint, speed;
  final Color? backdropColor;
  final DropletImageSource? backdrop;
  final bool animate, hovered;

  @override
  State<_MarqueeBody> createState() => _MarqueeBodyState();
}

typedef _TextureKey = ({
  Size size,
  String text,
  TextStyle style,
  TextDirection direction,
  TextScaler scaler,
  Locale? locale,
  Color base,
  Color tint,
  Color dot,
  double dpr,
  bool still,
  ui.Image? background,
  Rect? region,
});

class _MarqueeBodyState extends State<_MarqueeBody>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _motion = BadgeMarqueeMotion();
  Duration _last = Duration.zero;
  double _sincePaint = 0;
  bool _tickerMode = true, _foreground = true, _reduce = false;
  bool _highContrast = false, _programRequested = false;
  bool _programReady = false, _failed = false;
  bool _textureFailed = false;
  ui.Image? _backdropLease, _quarter, _image;
  Rect? _backdropRegion;
  TextPainter? _text;
  _TextureKey? _key;
  BadgeMarqueeGeometry? _geometry;
  double? _imagePhase;
  bool get _still =>
      !widget.animate || widget.speed == 0 || _reduce || _highContrast;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _replaceBackdrop();
  }

  Future<void> _precache() async {
    try {
      // Profile is height-independent; the actual bevel is set per badge.
      await DropletSurface.precache(
        BadgeMarqueeGeometry.material(22, tint: widget.tint),
        explicitSource: true,
      );
      if (mounted) setState(() => _programReady = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _replaceBackdrop() {
    final source = widget.backdrop;
    ui.Image? replacement;
    if (source != null && source.isValid) {
      replacement = source.image.clone();
    }
    _releaseTexture();
    _backdropLease?.dispose();
    _backdropLease = replacement;
    _backdropRegion = replacement == null ? null : source!.region;
  }

  void _releaseTexture() {
    _text?.dispose();
    _text = null;
    _image?.dispose();
    _quarter?.dispose();
    _image = _quarter = null;
    _key = null;
    _geometry = null;
    _imagePhase = null;
    _textureFailed = false;
  }

  @override
  void didUpdateWidget(_MarqueeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.backdrop?.image, widget.backdrop?.image) ||
        oldWidget.backdrop?.rect != widget.backdrop?.rect) {
      _replaceBackdrop();
    }
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = dropletReducedMotion(context);
    _highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    _tickerMode = TickerMode.valuesOf(context).enabled;
    if (!_highContrast && !_programRequested) {
      _programRequested = true;
      _precache();
    }
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncTicker();
  }

  void _syncTicker() {
    final active = !_still && _tickerMode && _foreground;
    if (active && !_ticker.isActive) {
      _last = Duration.zero;
      _sincePaint = 0;
      _ticker.start();
    } else if (!active && _ticker.isActive) {
      _ticker.stop();
      _last = Duration.zero;
    }
    if (_still) _motion.rate = 1;
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      .05,
      math.max(0.0, (elapsed - _last).inMicroseconds / 1e6),
    );
    _last = elapsed;
    _motion.step(dt, widget.speed, widget.hovered);
    _sincePaint += dt;
    // Flat underlays reuse one static texture, with a moving UV rectangle.
    // Nonuniform underlays require composition; cap that path to 30 fps.
    final interval = _backdropLease != null ? 1 / 30 : 1 / 60;
    if (_sincePaint >= interval && mounted) {
      _sincePaint %= interval;
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _releaseTexture();
    _backdropLease?.dispose();
    super.dispose();
  }

  TextPainter _textPainter(_TextureKey key) => TextPainter(
    text: TextSpan(text: key.text, style: key.style),
    textDirection: key.direction,
    textScaler: key.scaler.clamp(maxScaleFactor: 4),
    locale: key.locale,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: 512);

  ui.Image _quarterBackdrop(_TextureKey key, BadgeMarqueeGeometry geometry) {
    final logical = geometry.textureSize(atlas: false);
    final pixels = Size(
      math.max(1, (logical.width * key.dpr / 4).round()).toDouble(),
      math.max(1, (logical.height * key.dpr / 4).round()).toDouble(),
    );
    return _rasterBadgeImage(logical, pixels, (canvas) {
      canvas.drawColor(key.base, BlendMode.src);
      final image = key.background!;
      final rect = key.region!;
      // Extend the supplied lens region into its padded surroundings.
      // Missing source pixels retain the caller's surface color.
      final sx = rect.width / geometry.size.width;
      final sy = rect.height / geometry.size.height;
      final wanted = Rect.fromLTRB(
        rect.left - BadgeMarqueeGeometry.padX * sx,
        rect.top - BadgeMarqueeGeometry.padTop * sy,
        rect.right + BadgeMarqueeGeometry.padX * sx,
        rect.bottom + geometry.padBottom * sy,
      );
      final valid = wanted.intersect(
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      );
      if (valid.isEmpty) return;
      final dst = Rect.fromLTRB(
        (valid.left - wanted.left) / sx,
        (valid.top - wanted.top) / sy,
        (valid.right - wanted.left) / sx,
        (valid.bottom - wanted.top) / sy,
      );
      canvas.drawImageRect(
        image,
        valid,
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    });
  }

  void _prepare(_TextureKey key) {
    if (_key != key) {
      _releaseTexture();
      _key = key;
    }
    if (_textureFailed) return;
    final atlas = key.background == null;
    if (_image != null &&
        (atlas || key.still || _imagePhase == _motion.phase)) {
      return;
    }
    final text = _text ??= _textPainter(key);
    try {
      final geometry = _geometry ??= BadgeMarqueeGeometry(
        key.size,
        text.width,
        still: key.still,
      );
      if (!atlas && _quarter == null) {
        _quarter = _quarterBackdrop(key, geometry);
      }
      final phase = atlas || key.still ? 0.0 : _motion.phase;
      final replacement = rasterBadgeMarquee(
        geometry: geometry,
        text: text,
        base: key.base,
        tint: key.tint,
        dot: key.dot,
        dpr: key.dpr,
        atlas: atlas,
        phase: phase,
        quarterBackdrop: _quarter,
      );
      final previous = _image;
      _image = replacement;
      _imagePhase = _motion.phase;
      previous?.dispose();
    } catch (_) {
      // Picture image support differs by backend. Avoid retrying every frame.
      _image?.dispose();
      _quarter?.dispose();
      _image = _quarter = null;
      _textureFailed = true;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty || !size.isFinite) return const SizedBox.shrink();
      final scheme = DropletPalette.of(context);
      final base = Color.alphaBlend(
        widget.backdropColor ?? scheme.surface,
        scheme.surface.withValues(alpha: 1),
      );
      final tint = widget.paint.withValues(alpha: widget.paint.a * widget.tint);
      final typography = widget.style;
      final style = TextStyle(
        color: widget.ink,
        fontSize: (typography?.fontSize ?? 12).clamp(6.0, 64.0).toDouble(),
        fontFamily: typography?.fontFamily,
        fontFamilyFallback: typography?.fontFamilyFallback,
        fontWeight: typography?.fontWeight ?? FontWeight.w600,
        fontStyle: typography?.fontStyle,
        letterSpacing: typography?.letterSpacing ?? -.12,
        wordSpacing: typography?.wordSpacing,
        fontFeatures: typography?.fontFeatures,
        fontVariations: typography?.fontVariations,
      );
      // Limit work for arbitrary app-provided strings; semantics stay complete.
      final codePoints = widget.text.runes.take(257).toList();
      final label = codePoints.length > 256
          ? '${String.fromCharCodes(codePoints.take(256))}…'
          : widget.text;
      final key = (
        size: size,
        text: label,
        style: style,
        direction: Directionality.of(context),
        scaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        base: base,
        tint: tint,
        dot: widget.dot,
        dpr: MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0).toDouble(),
        still: _still,
        background: _backdropLease,
        region: _backdropRegion,
      );
      if (_programReady && !_highContrast) {
        _prepare(key);
      } else if (_image != null || _quarter != null) {
        _releaseTexture();
      }
      final image = _image;
      final geometry = _geometry;
      final material = BadgeMarqueeGeometry.material(
        size.height,
        tint: widget.tint,
      );
      Widget output;
      if (_programReady &&
          !_highContrast &&
          image != null &&
          geometry != null) {
        final atlas = key.background == null;
        final logical = geometry.textureSize(atlas: atlas);
        final rect = geometry.region(_motion.phase, atlas: atlas);
        final sx = image.width / logical.width,
            sy = image.height / logical.height;
        final source = Rect.fromLTWH(
          rect.left * sx,
          rect.top * sy,
          rect.width * sx,
          rect.height * sy,
        );
        output = DropletSurface(
          material: material,
          renderer: .explicit,
          source: DropletImageSource(image, rect: source),
          child: const SizedBox.expand(),
        );
      } else {
        output = ClipRRect(
          borderRadius: BorderRadius.circular(size.height / 2),
          child: CustomPaint(
            key: ValueKey(
              _failed || _textureFailed
                  ? 'liquid-badge-marquee-fallback'
                  : 'liquid-badge-marquee-pending',
            ),
            painter: _FlatBadgePainter(
              configuration: key,
              phase: _motion.phase,
              highContrast: _highContrast,
            ),
            child: const SizedBox.expand(),
          ),
        );
      }
      return RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size.height / 2),
            boxShadow: _highContrast
                ? const []
                : [
                    BoxShadow(
                      color: const Color(0xff000000).withValues(alpha: .1),
                      blurRadius: size.height * .3375,
                      offset: Offset(0, size.height * .135),
                    ),
                  ],
          ),
          child: output,
        ),
      );
    },
  );
}

ui.Image _rasterBadgeImage(
  Size logical,
  Size pixels,
  void Function(Canvas) paint,
) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & pixels)
    ..scale(pixels.width / logical.width, pixels.height / logical.height);
  ui.Picture? picture;
  try {
    paint(canvas);
    picture = recorder.endRecording();
    return picture.toImageSync(pixels.width.toInt(), pixels.height.toInt());
  } finally {
    // Even a failed paint must finish the recorder and release its picture.
    (picture ?? recorder.endRecording()).dispose();
  }
}

/// Internal bounded image preparation. The caller owns the returned handle.
/// The text painter must already be laid out and remains caller-owned.
ui.Image rasterBadgeMarquee({
  required BadgeMarqueeGeometry geometry,
  required TextPainter text,
  required Color base,
  required Color tint,
  required Color dot,
  required double dpr,
  required bool atlas,
  required double phase,
  ui.Image? quarterBackdrop,
}) {
  final logical = geometry.textureSize(atlas: atlas);
  final pixels = BadgeMarqueeGeometry.pixels(logical, dpr);
  return _rasterBadgeImage(logical, pixels, (canvas) {
    canvas.drawColor(base, BlendMode.src);
    if (quarterBackdrop case final quarter?) {
      canvas.drawImageRect(
        quarter,
        Rect.fromLTWH(
          0,
          0,
          quarter.width.toDouble(),
          quarter.height.toDouble(),
        ),
        Offset.zero & logical,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    // The tint belongs UNDER the text; tinting in the final optical pass
    // would wash the label out instead of bending the painted letters.
    canvas.drawRect(Offset.zero & logical, Paint()..color = tint);
    canvas.translate(BadgeMarqueeGeometry.padX, BadgeMarqueeGeometry.padTop);
    _drawMarquee(
      canvas,
      text,
      dot,
      geometry,
      phase: phase,
      left: -BadgeMarqueeGeometry.padX,
      right: logical.width - BadgeMarqueeGeometry.padX,
    );
  });
}

void _drawMarquee(
  Canvas canvas,
  TextPainter text,
  Color dot,
  BadgeMarqueeGeometry geometry, {
  required double phase,
  required double left,
  required double right,
}) {
  final mid = geometry.size.height / 2 + .5;
  if (geometry.still) {
    text.paint(
      canvas,
      Offset((geometry.size.width - text.width) / 2, mid - text.height / 2),
    );
    return;
  }
  final period = geometry.period;
  final start = -(phase % 1) * period;
  var x = start + ((left - start) / period).floor() * period - period;
  final dotPaint = Paint()..color = dot;
  // Width and text width are bounded and period >= 12.
  for (; x < right + period; x += period) {
    text.paint(canvas, Offset(x + 6, mid - text.height / 2));
    canvas.drawRect(
      Rect.fromLTWH(x - 2, geometry.size.height / 2 - 1.5, 4, 4),
      dotPaint,
    );
  }
}

class _FlatBadgePainter extends CustomPainter {
  const _FlatBadgePainter({
    required this.configuration,
    required this.phase,
    required this.highContrast,
  });
  final _TextureKey configuration;
  final double phase;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final key = configuration;
    canvas.drawColor(key.base, BlendMode.src);
    if (!highContrast && key.background != null && key.region != null) {
      canvas.drawImageRect(
        key.background!,
        key.region!,
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = highContrast ? key.tint.withValues(alpha: 1) : key.tint,
    );
    final text = TextPainter(
      text: TextSpan(text: key.text, style: key.style),
      textDirection: key.direction,
      textScaler: key.scaler.clamp(maxScaleFactor: 4),
      locale: key.locale,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 512);
    try {
      final geometry = BadgeMarqueeGeometry(size, text.width, still: key.still);
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      _drawMarquee(
        canvas,
        text,
        key.dot,
        geometry,
        phase: phase,
        left: 0,
        right: size.width,
      );
      canvas.restore();
    } finally {
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_FlatBadgePainter oldDelegate) =>
      oldDelegate.configuration != configuration ||
      oldDelegate.phase != phase ||
      oldDelegate.highContrast != highContrast;
}
