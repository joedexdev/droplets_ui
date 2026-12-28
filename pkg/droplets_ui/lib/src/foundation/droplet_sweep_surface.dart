import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_gather_surface.dart';
import 'droplet_page_optics.dart';
import 'droplet_shader_programs.dart';
import 'droplet_sweep_decorations.dart';
import 'droplet_sweep_textures.dart';

/// Explicit, caller-clocked optical wave over the *new* live page.
///
/// Prepare matching old/new full-viewport opaque images with
/// [PageSweepTextures.prepare]. The old snapshot is drawn outside the
/// upstream 56-segment capsule/ring cut; the shader composites the actual
/// wave's ownership mask over that snapshot and the live new page.
/// [child] must be the matching new page, with appropriate constraints.
/// No implicit route changes, captures, or arbitrary live distortion.
///
/// [elapsed] is the caller's wave clock (e.g. from PageSweepController).
/// Null, completion, disabled/reduced motion, or invalid/unavailable
/// sources leave the live child unchanged. The passive overlay never
/// participates in input, focus or semantics. While old pixels cover new
/// content, the caller/Navigator must gate or interrupt incoming input.
///
/// The surface clones source handles for its active lifetime. A prepared
/// lease must be live on activation; the caller may release its handles
/// after the widget has accepted them. After cancellation, completion or
/// an old-page release, use a fresh lease for another two-page transition.
/// Old-page release is irreversible for that active lease, including when
/// the caller rewinds elapsed time. No ticker or asynchronous capture is
/// owned by this widget.
///
/// The lens and band-alpha field follow the pinned upstream AT_ONCE wave.
/// Opt into the moving OKLab palette, rim, hairline, dither and particles
/// with [referencePalette] (kit) or [palette] (four custom colors).
/// Without either option, the existing single-tint [bandColor] path is
/// retained. An explicit bandColor always selects the legacy path.
/// Real downsampled Gaussian preblur copies approximate upstream
/// mip/resample and separable blur.
class DropletSweepSurface extends StatefulWidget {
  const DropletSweepSurface({
    super.key,
    required this.field,
    required this.textures,
    required this.elapsed,
    required this.child,
    this.enabled = true,
    this.releaseOld = false,
    Color? bandColor,
    this.referencePalette = false,
    this.palette,
    this.motion,
    this.oldGatherField,
    this.oldGatherFrame,
  }) : bandColor = bandColor ?? const Color(0xFF60B8FF),
       _explicitBand = bandColor != null;

  final PageWaveField field;
  final PageSweepTextures? textures;
  final Duration? elapsed;
  final Widget child;
  final bool enabled;

  /// Release the old snapshot immediately; continue with new-page optics.
  final bool releaseOld;
  final Color bandColor;
  final bool _explicitBand;

  /// Select the reference kit palette when [palette] is null.
  final bool referencePalette;

  /// Four opaque sRGB colors, deep/vivid/light/pale. Providing a palette
  /// opts into the reference decorations. The surface snapshots the stops
  /// into immutable OKLab values on update; do not mutate a mounted input.
  final List<Color>? palette;

  bool get usesReferencePalette =>
      !_explicitBand && (referencePalette || palette != null);
  final DropletMotion? motion;

  /// Optional releasing gather warp applied to the old snapshot strictly
  /// behind the expanding wave clip during the initial release window.
  final PageGatherField? oldGatherField;
  final PageGatherFrame? oldGatherFrame;

  static const shaderAsset = 'packages/droplets_ui/shaders/page_sweep.frag';
  static Future<void> precache() async {
    await DropletShaderPrograms.loadAsset(shaderAsset);
  }

  @override
  State<DropletSweepSurface> createState() => _DropletSweepSurfaceState();
}

class _DropletSweepSurfaceState extends State<DropletSweepSurface> {
  PageSweepTextures? _accepted;
  PageSweepImageSet? _old, _new;
  bool _releasedOld = false;
  bool _loadFailed = false;
  Future<ui.FragmentProgram>? _loading;
  ui.FragmentShader? _shader;
  ui.FragmentShader? _gatherShader;
  PageWaveFront? _front;
  SweepPalette? _palette;
  List<Color>? _paletteInput;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(DropletSweepSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _clearShader() {
    _shader?.dispose();
    _shader = null;
    _gatherShader?.dispose();
    _gatherShader = null;
  }

  void _clearImages() {
    // A mutable shader may itself retain its last sampler bindings.
    // Drop it before dropping image handles, including on early release.
    _clearShader();
    _old?.dispose();
    _new?.dispose();
    _old = _new = null;
    _front = null;
  }

  void _sync() {
    final colors = widget.palette;
    if (!widget.usesReferencePalette) {
      _palette = null;
      _paletteInput = null;
    } else if (_palette == null || !listEquals(_paletteInput, colors)) {
      _palette = SweepPalette.fromColors(colors);
      _paletteInput = colors == null ? null : List.unmodifiable(colors);
    }
    final lease = widget.textures;
    if (!identical(lease, _accepted)) {
      _clearImages();
      _accepted = lease;
      _releasedOld = false;
      _loadFailed = false;
      // Retry a previously failed program load only for a fresh lease.
      _loading = null;
    }
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    final reduced = !motion.enabled || dropletSystemReducedMotion(context);
    final field = widget.field;
    final elapsed = widget.elapsed;
    if (_loadFailed ||
        !widget.enabled ||
        reduced ||
        elapsed == null ||
        elapsed.isNegative ||
        lease == null ||
        lease.width != field.width ||
        lease.height != field.height ||
        lease.scale != field.scale ||
        lease.farSigma != field.blur) {
      if (_new != null) _releasedOld = true;
      _clearImages();
      return;
    }
    final front = field.at(elapsed);
    if (front.done) {
      _releasedOld = true;
      _clearImages();
      return;
    }
    if (widget.releaseOld || front.hasCleared) _releasedOld = true;
    if (_new == null) {
      if (lease.disposed) return;
      PageSweepImageSet? nextOld, nextNew;
      try {
        nextNew = lease.newPage.clone();
        if (!_releasedOld) nextOld = lease.oldPage?.clone();
        _new = nextNew;
        _old = nextOld;
        nextOld = nextNew = null;
      } finally {
        nextOld?.dispose();
        nextNew?.dispose();
      }
    }
    if (_releasedOld && _old != null) {
      _clearShader();
      _old!.dispose();
      _old = null;
    }
    _front = front;
    if (_loading == null) {
      final load = DropletShaderPrograms.loadAsset(
        DropletSweepSurface.shaderAsset,
      );
      _loading = load;
      // Do not retain six textures indefinitely when the runtime effect is
      // unavailable. Ignore failure from a replaced or unmounted lease.
      load.then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {
          if (!mounted || !identical(load, _loading)) return;
          setState(() {
            _loadFailed = true;
            _clearImages();
          });
        },
      );
    }
  }

  @override
  void dispose() {
    _clearImages();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    return SizedBox.fromSize(
      size: Size(field.width, field.height),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: _front == null || _new == null
                    ? const SizedBox.expand()
                    : FutureBuilder<ui.FragmentProgram>(
                        future: _loading,
                        builder: (context, snapshot) {
                          final program = snapshot.data;
                          final front = _front;
                          final next = _new;
                          if (snapshot.hasError ||
                              program == null ||
                              front == null ||
                              next == null) {
                            return const SizedBox.expand();
                          }
                          final gatherProgram =
                              widget.oldGatherField != null &&
                                  widget.oldGatherFrame != null
                              ? DropletShaderPrograms.cachedAsset(
                                  DropletGatherSurface.shaderAsset,
                                )
                              : null;
                          return CustomPaint(
                            painter: _SweepPainter(
                              shader: _shader ??= program.fragmentShader(),
                              gatherShader: gatherProgram == null
                                  ? null
                                  : (_gatherShader ??= gatherProgram
                                        .fragmentShader()),
                              oldGatherField: widget.oldGatherField,
                              oldGatherFrame: widget.oldGatherFrame,
                              field: field,
                              front: front,
                              oldPage: _old,
                              newPage: next,
                              band: widget.bandColor,
                              palette: _palette,
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The old page cut from glass-sweep.ts:725–743, specialized to the local
/// viewport. 57 points include the repeated endpoint. Exposed for a native
/// oracle and future route adapter; no dependence on optical bend.
Path pageSweepOldClip(PageWaveField field, PageWaveFront front) {
  final path = Path()..fillType = PathFillType.evenOdd;
  if (front.done || front.hasCleared) return path;
  path.addRect(Rect.fromLTWH(0, 0, field.width, field.height));
  final radius = front.radius - 60;
  if (radius <= 0) return path;
  final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
  for (var i = 0; i <= 56; i++) {
    final angle = i / 56 * math.pi * 2;
    final c = math.cos(angle);
    final qx =
        ((c >= 0 ? front.spine : -front.spine) + radius * c) / front.squash;
    final qy = radius * math.sin(angle);
    final x = (front.origin.x + cs * qx - sn * qy) * field.scale;
    final y = (front.origin.y + sn * qx + cs * qy) * field.scale;
    final px = field.flipX ? field.width - x : x;
    final py = field.flipY ? field.height - y : y;
    if (i == 0) {
      path.moveTo(px, py);
    } else {
      path.lineTo(px, py);
    }
  }
  path.close();
  return path;
}

class _SweepPainter extends CustomPainter {
  const _SweepPainter({
    required this.shader,
    this.gatherShader,
    this.oldGatherField,
    this.oldGatherFrame,
    required this.field,
    required this.front,
    required this.oldPage,
    required this.newPage,
    required this.band,
    required this.palette,
  });
  final ui.FragmentShader shader;
  final ui.FragmentShader? gatherShader;
  final PageGatherField? oldGatherField;
  final PageGatherFrame? oldGatherFrame;
  final PageWaveField field;
  final PageWaveFront front;
  final PageSweepImageSet? oldPage;
  final PageSweepImageSet newPage;
  final Color band;
  final SweepPalette? palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width != field.width ||
        size.height != field.height ||
        front.done) {
      return;
    }
    final old = oldPage;
    final bounds = Offset.zero & size;
    if (old != null) {
      canvas.save();
      canvas.clipPath(pageSweepOldClip(field, front));
      canvas.drawImageRect(
        old.sharp,
        Rect.fromLTWH(
          0,
          0,
          old.sharp.width.toDouble(),
          old.sharp.height.toDouble(),
        ),
        bounds,
        Paint()..filterQuality = FilterQuality.low,
      );
      final gs = gatherShader;
      final gf = oldGatherField;
      final gfr = oldGatherFrame;
      if (gs != null &&
          gf != null &&
          gfr != null &&
          gf.viewportWidth == size.width &&
          gf.viewportHeight == size.height &&
          gf.shownRadius(gfr) > 0) {
        final crop = gf.bounds;
        if (crop != null) {
          final iw = old.sharp.width.toDouble();
          final ih = old.sharp.height.toDouble();
          final sx = iw / size.width;
          final sy = ih / size.height;
          final left = crop.left * sx;
          final right = (crop.left + crop.width) * sx;
          final top = crop.top * sy;
          final bottom = (crop.top + crop.height) * sy;
          final ix = math.min(.5, (right - left) / 2);
          final iy = math.min(.5, (bottom - top) / 2);
          final keep = gf.keep;
          final floats = <double>[
            size.width,
            size.height,
            0.0,
            0.0,
            1.0,
            1.0,
            (left + ix) / iw,
            (top + iy) / ih,
            (right - ix) / iw,
            (bottom - iy) / ih,
            gf.origin.x,
            gf.origin.y,
            gf.span,
            gf.reach,
            gf.scale,
            gf.crestWidth,
            gfr.gather,
            gfr.haze,
            gfr.front,
            gfr.ring,
            gf.haze,
            keep == null ? 0 : keep.left + keep.width / 2,
            keep == null ? 0 : keep.top + keep.height / 2,
            keep == null ? 0 : keep.width / 2,
            keep == null ? 0 : keep.height / 2,
            gf.keepRadius,
          ];
          for (var i = 0; i < floats.length; i++) {
            gs.setFloat(i, floats[i]);
          }
          gs.setImageSampler(0, old.sharp, filterQuality: FilterQuality.low);
          canvas.drawRect(bounds, Paint()..shader = gs);
        }
      }
      canvas.restore();
    }
    // At launch the old snapshot is all that is needed. This also avoids
    // binding six textures for a zero-energy, zero-ownership frame.
    if (!front.launched) return;
    final colors = palette;
    final decoration = colors == null
        ? null
        : SweepDecorationFrame(field, front);
    final decorUniforms = decoration?.uniforms.toList(growable: false);
    final uniforms = <double>[
      size.width,
      size.height,
      field.scale,
      field.flipX ? 1 : 0,
      field.flipY ? 1 : 0,
      field.ring ? 1 : 0,
      front.origin.x,
      front.origin.y,
      front.radius,
      front.spine,
      front.tilt,
      front.squash,
      front.time,
      front.swell,
      front.energy,
      front.glow,
      front.hold,
      front.launched ? 1 : 0,
      field.amplitude,
      field.lensWidth,
      field.aberration,
      field.blur,
      field.blurAhead,
      field.blurBehind,
      old == null ? 0 : 60 + field.swell + 12,
      old == null ? 0 : 1,
      band.r,
      band.g,
      band.b,
      band.a,
      colors == null ? 0 : 1,
      newPage.sharp.width.toDouble(),
      newPage.sharp.height.toDouble(),
      if (decorUniforms != null)
        ...decorUniforms.take(5)
      else
        ...List.filled(5, 0.0),
      if (colors != null) ...colors.uniforms else ...List.filled(27, 0.0),
      if (decorUniforms != null)
        ...decorUniforms.skip(5)
      else
        ...List.filled(21, 0.0),
    ];
    for (var i = 0; i < uniforms.length; i++) {
      shader.setFloat(i, uniforms[i]);
    }
    final content = old ?? newPage;
    final images = [
      content.sharp,
      content.near,
      content.far,
      newPage.sharp,
      newPage.near,
      newPage.far,
    ];
    for (var i = 0; i < images.length; i++) {
      shader.setImageSampler(i, images[i], filterQuality: FilterQuality.low);
    }
    canvas.drawRect(bounds, Paint()..shader = shader);
    if (decoration != null) {
      // DOT_FRAG: radius and the one-pixel coverage ramp are in backing
      // pixels. Each tiny gradient is drawn after the field with srcOver,
      // rather than evaluating all particles in every full-screen pixel.
      final pixel = field.width / newPage.sharp.width;
      final paint = Paint()..isAntiAlias = false;
      for (final dot in SweepParticles(field).at(front)) {
        final edge = dot.size / 2;
        final radius = edge + pixel / 2;
        final center = Offset(dot.x, dot.y);
        final rect = Rect.fromCircle(center: center, radius: radius);
        if (!bounds.overlaps(rect)) continue;
        final inner = math.max(0.0, edge - pixel / 2);
        final white = Color.from(alpha: dot.alpha, red: 1, green: 1, blue: 1);
        final centerColor = white.withValues(
          alpha: dot.alpha * math.min(1.0, edge / pixel + .5),
        );
        const transparent = Color(0x00FFFFFF);
        final gradient = ui.Gradient.radial(
          center,
          radius,
          inner > 0 ? [white, white, transparent] : [centerColor, transparent],
          inner > 0 ? [0, inner / radius, 1] : [0, 1],
        );
        paint.shader = gradient;
        canvas.drawRect(rect, paint);
        gradient.dispose();
      }
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SweepPainter oldDelegate) =>
      shader != oldDelegate.shader ||
      gatherShader != oldDelegate.gatherShader ||
      oldGatherField != oldDelegate.oldGatherField ||
      oldGatherFrame != oldDelegate.oldGatherFrame ||
      field != oldDelegate.field ||
      front != oldDelegate.front ||
      oldPage != oldDelegate.oldPage ||
      newPage != oldDelegate.newPage ||
      band != oldDelegate.band ||
      palette != oldDelegate.palette;
}
