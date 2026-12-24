import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_page_optics.dart';
import 'liquid_shader_programs.dart';
import 'liquid_sweep_textures.dart';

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
/// The band uses one tint, not the upstream moving OKLab palette, rim,
/// hairlines, particles or dither. Real downsampled Gaussian preblur copies
/// approximate upstream mip/resample and separable blur.
class LiquidSweepSurface extends StatefulWidget {
  const LiquidSweepSurface({
    super.key,
    required this.field,
    required this.textures,
    required this.elapsed,
    required this.child,
    this.enabled = true,
    this.releaseOld = false,
    this.bandColor = const Color(0xFF60B8FF),
    this.motion,
  });

  final PageWaveField field;
  final PageSweepTextures? textures;
  final Duration? elapsed;
  final Widget child;
  final bool enabled;

  /// Release the old snapshot immediately; continue with new-page optics.
  final bool releaseOld;
  final Color bandColor;
  final LiquidMotion? motion;

  static const shaderAsset = 'packages/liquid_ui/shaders/page_sweep.frag';
  static Future<void> precache() async {
    await LiquidShaderPrograms.loadAsset(shaderAsset);
  }

  @override
  State<LiquidSweepSurface> createState() => _LiquidSweepSurfaceState();
}

class _LiquidSweepSurfaceState extends State<LiquidSweepSurface> {
  PageSweepTextures? _accepted;
  PageSweepImageSet? _old, _new;
  bool _releasedOld = false;
  bool _loadFailed = false;
  Future<ui.FragmentProgram>? _loading;
  ui.FragmentShader? _shader;
  PageWaveFront? _front;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LiquidSweepSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _clearShader() {
    _shader?.dispose();
    _shader = null;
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
    final lease = widget.textures;
    if (!identical(lease, _accepted)) {
      _clearImages();
      _accepted = lease;
      _releasedOld = false;
      _loadFailed = false;
      // Retry a previously failed program load only for a fresh lease.
      _loading = null;
    }
    final media = MediaQuery.maybeOf(context);
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final reduced =
        !motion.enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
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
      final load = LiquidShaderPrograms.loadAsset(
        LiquidSweepSurface.shaderAsset,
      );
      _loading = load;
      // Do not retain six textures indefinitely when the runtime effect is
      // unavailable. Ignore failure from a replaced or unmounted lease.
      load.then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {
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
                          return CustomPaint(
                            painter: _SweepPainter(
                              shader: _shader ??= program.fragmentShader(),
                              field: field,
                              front: front,
                              oldPage: _old,
                              newPage: next,
                              band: widget.bandColor,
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
    required this.field,
    required this.front,
    required this.oldPage,
    required this.newPage,
    required this.band,
  });
  final ui.FragmentShader shader;
  final PageWaveField field;
  final PageWaveFront front;
  final PageSweepImageSet? oldPage;
  final PageSweepImageSet newPage;
  final Color band;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width != field.width || size.height != field.height || front.done)
      return;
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
      canvas.restore();
    }
    // At launch the old snapshot is all that is needed. This also avoids
    // binding six textures for a zero-energy, zero-ownership frame.
    if (!front.launched) return;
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
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SweepPainter oldDelegate) =>
      shader != oldDelegate.shader ||
      field != oldDelegate.field ||
      front != oldDelegate.front ||
      oldPage != oldDelegate.oldPage ||
      newPage != oldDelegate.newPage ||
      band != oldDelegate.band;
}
