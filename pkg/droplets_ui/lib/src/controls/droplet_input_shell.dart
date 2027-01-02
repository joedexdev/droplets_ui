import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_control_action.dart';
import 'droplet_field_optics.dart';
import 'droplet_input_geometry.dart';
import 'droplet_validation_motion.dart';

/// Keeps the original native editor mounted throughout droplet motion.
/// Supporting rows are laid out separately from the optical body.
class DropletInputShell extends StatefulWidget {
  const DropletInputShell({
    super.key,
    required this.child,
    required this.editor,
    required this.material,
    required this.shape,
    required this.clearable,
    required this.clearLabel,
    required this.enabled,
    required this.readOnly,
    required this.onClear,
    required this.invalid,
    this.rejections,
    this.source,
  });

  final Widget child;
  final EditableText editor;
  final DropletMaterial? material;
  final ShapeBorder shape;
  final bool clearable, enabled, readOnly;
  final String clearLabel;
  final VoidCallback? onClear;
  final bool invalid;
  final Listenable? rejections;
  final DropletImageSource? source;

  @override
  State<DropletInputShell> createState() => _DropletInputShellState();
}

class _DropletInputShellState extends State<DropletInputShell>
    with SingleTickerProviderStateMixin {
  final _host = GlobalKey();
  final _editor = GlobalKey();
  final _apart = DropletSpringState(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _closing = 1, _crossTime = 0;
  double _shakeTime = ValidationMotion.shakeSeconds, _shakeFrom = 0;
  bool _reduced = false, _scheduled = false, _first = true;
  TextEditingController? _controller;
  FocusNode? _focus;
  Rect? _container;
  ValueListenable<DropletSceneFrame?>? _frames;
  Listenable? _sceneGeometry;
  DropletImageSource? _captured;
  ui.Image? _original;
  Offset? _cursorDir;
  bool _hovered = false;

  bool get _out =>
      widget.clearable &&
      widget.enabled &&
      !widget.readOnly &&
      (_controller?.text.isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.rejections?.addListener(_reject);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = dropletReducedMotion(context);
    final frames = DropletSceneFrame.maybeOf(context);
    if (!identical(frames, _frames)) {
      _frames?.removeListener(_schedule);
      _sceneGeometry?.removeListener(_schedule);
      _sceneGeometry = null;
      _frames = frames;
      _frames?.addListener(_schedule);
    }
    _schedule();
  }

  @override
  void didUpdateWidget(DropletInputShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rejections != widget.rejections) {
      oldWidget.rejections?.removeListener(_reject);
      widget.rejections?.addListener(_reject);
    }
    if (widget.invalid && !oldWidget.invalid) _reject();
    _schedule();
  }

  void _reject() {
    if (_reduced) return;
    _shakeFrom = _shake;
    _shakeTime = 0;
    _wake();
  }

  void _wake() {
    final target = _out ? 1.0 : 0.0;
    if (_reduced) {
      _ticker.stop();
      _apart.snap(target);
      _closing = 1 - target;
      _crossTime = target == 1 ? .45 : 0;
      _shakeTime = ValidationMotion.shakeSeconds;
      _shakeFrom = 0;
    } else if (!_ticker.isActive &&
        (_apart.x != target ||
            _apart.velocity != 0 ||
            _closing != 1 - target ||
            _crossTime != (target == 1 ? .45 : 0) ||
            _shakeTime < ValidationMotion.shakeSeconds)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(1 / 30, (elapsed - _last).inMicroseconds / 1000000);
    _last = elapsed;
    final target = _out ? 1.0 : 0.0;
    final moving = _apart.step(
      target,
      _out
          ? const DropletSpringSpec(omega: 5, zeta: .72)
          : const DropletSpringSpec(omega: 13, zeta: .7),
      dt,
      absoluteVelocityThreshold: true,
    );
    _closing = (_closing + (_out ? -1 : 1) * dt * 12).clamp(0.0, 1.0);
    _crossTime = (_crossTime + (_out ? dt : -2 * dt)).clamp(0.0, .45);
    _shakeTime = math.min(ValidationMotion.shakeSeconds, _shakeTime + dt);
    if (!moving &&
        _closing == 1 - target &&
        _crossTime == (_out ? .45 : 0) &&
        _shakeTime >= ValidationMotion.shakeSeconds) {
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  double get _shake {
    if (_shakeTime >= ValidationMotion.shakeSeconds || _reduced) return 0;
    final blend = ValidationMotion.progress(_shakeTime / .035);
    return _shakeFrom * (1 - blend) +
        ValidationMotion.shakeOffset(
          _shakeTime / ValidationMotion.shakeSeconds,
        );
  }

  void _schedule() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _measure();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _editorChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _schedule();
      return;
    }
    setState(_wake);
    _schedule();
  }

  Rect? _relative(RenderBox box, RenderBox host) {
    if (!box.attached || !box.hasSize || !box.size.isFinite) return null;
    Offset point(Offset offset) =>
        host.globalToLocal(box.localToGlobal(offset));
    final start = point(Offset.zero);
    final end = point(box.size.bottomRight(Offset.zero));
    if (!start.isFinite ||
        !end.isFinite ||
        (end - start - box.size.bottomRight(Offset.zero)).distance > .01) {
      return null;
    }
    return start & box.size;
  }

  void _measure() {
    final controller = widget.editor.controller;
    final focus = widget.editor.focusNode;
    var changed = false;
    if (!identical(controller, _controller)) {
      _controller?.removeListener(_editorChanged);
      _controller = controller;
      _controller?.addListener(_editorChanged);
      changed = true;
    }
    if (!identical(focus, _focus)) {
      _focus?.removeListener(_editorChanged);
      _focus = focus;
      _focus?.addListener(_editorChanged);
      changed = true;
    }
    final host = _host.currentContext?.findRenderObject();
    final field = _editor.currentContext?.findRenderObject();
    if (host is RenderBox &&
        host.attached &&
        host.hasSize &&
        field is RenderBox &&
        field.hasSize &&
        !host.size.isEmpty) {
      final measured = _relative(field, host);
      final rect = measured == null
          ? null
          : Rect.fromLTWH(0, measured.top, host.size.width, measured.height);
      if (rect != _container) {
        _container = rect;
        changed = true;
      }
      changed = _measureSource(host) || changed;
    }
    if (_first) {
      _first = false;
      _apart.snap(_out ? 1 : 0);
      _closing = _out ? 0 : 1;
      _crossTime = _out ? .45 : 0;
      changed = true;
    }
    final prior = _apart.x;
    _wake();
    if (changed || prior != _apart.x) setState(() {});
  }

  bool _measureSource(RenderBox host) {
    final frame = _frames?.value;
    final changes = widget.source == null ? frame?.geometryChanges : null;
    if (!identical(changes, _sceneGeometry)) {
      _sceneGeometry?.removeListener(_schedule);
      _sceneGeometry = changes;
      _sceneGeometry?.addListener(_schedule);
    }
    final rect = _container;
    final supplied = widget.source;
    if (supplied != null ||
        frame == null ||
        rect == null ||
        !frame.boundary.attached ||
        !frame.boundary.hasSize ||
        frame.boundary.size != frame.logicalSize) {
      return _setCaptured(null, null);
    }
    // Refuse scaled or rotated mappings: cohesion's source is axis-aligned.
    final a = frame.boundary.globalToLocal(host.localToGlobal(rect.topLeft));
    final b = frame.boundary.globalToLocal(
      host.localToGlobal(rect.bottomRight),
    );
    final x = frame.boundary.globalToLocal(host.localToGlobal(rect.topRight));
    if (!a.isFinite ||
        !b.isFinite ||
        !x.isFinite ||
        (b - a - rect.size.bottomRight(Offset.zero)).distance > .01 ||
        (x - a - Offset(rect.width, 0)).distance > .01) {
      return _setCaptured(null, null);
    }
    final sx = frame.image.width / frame.logicalSize.width;
    final sy = frame.image.height / frame.logicalSize.height;
    final region = Rect.fromLTRB(a.dx * sx, a.dy * sy, b.dx * sx, b.dy * sy);
    final source = DropletImageSource(frame.image, rect: region);
    if (!source.isValid) return _setCaptured(null, null);
    return _setCaptured(frame.image, region);
  }

  bool _setCaptured(ui.Image? image, Rect? region) {
    if (identical(_original, image)) {
      if (_captured?.rect == region) return false;
      final retained = _captured;
      if (retained != null && image != null) {
        // A moving field changes only the region, not the retained sampler.
        _captured = DropletImageSource(retained.image, rect: region);
        return true;
      }
    }
    final previous = _captured;
    _original = image;
    _captured = image == null
        ? null
        : DropletImageSource(image.clone(), rect: region);
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => previous.image.dispose(),
      );
    }
    return true;
  }

  void _clear() {
    if (!_out || _controller == null) return;
    _controller!.clear();
    _focus?.requestFocus();
    widget.onClear?.call();
  }

  @override
  void dispose() {
    widget.rejections?.removeListener(_reject);
    _controller?.removeListener(_editorChanged);
    _focus?.removeListener(_editorChanged);
    _frames?.removeListener(_schedule);
    _sceneGeometry?.removeListener(_schedule);
    _captured?.image.dispose();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    final theme = DropletTheme.of(context);
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final material =
        widget.material ?? fieldMaterial(DropletTheme.brightnessOf(context));
    final direction = Directionality.of(context);
    final rect = _container ?? Rect.zero;
    final valid = rect.isFinite && !rect.isEmpty;
    final geometry = valid
        ? DropletInputGeometry(
            size: rect.size,
            apart: _apart.x,
            closing: _closing,
            direction: direction,
            shape: widget.shape,
          )
        : null;
    final source = widget.source ?? _captured;
    final o = material.optics;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final canRefract =
        source != null &&
        source.isValid &&
        !material.isSolid &&
        o.bendMode == DropletBendMode.edge &&
        o.reflection == 0 &&
        o.pressLight == null &&
        !highContrast &&
        (widget.shape is StadiumBorder ||
            widget.shape is RoundedRectangleBorder);
    final cross = ((_crossTime - .15) / .3).clamp(0.0, 1.0);
    final crossProgress = _reduced
        ? (_out ? 1.0 : 0.0)
        : const Cubic(.2, .8, .2, 1).transform(cross);
    return Transform.translate(
      offset: Offset(_shake, 0),
      child: MouseRegion(
        onEnter: (event) {
          if (!_hovered) {
            final center = valid ? rect.center : const Offset(120, 24);
            setState(() {
              _hovered = true;
              _cursorDir = event.localPosition - center;
            });
          }
        },
        onHover: (event) {
          final center = valid ? rect.center : const Offset(120, 24);
          final next = event.localPosition - center;
          if (_cursorDir == null || (next - _cursorDir!).distance > 2.0) {
            setState(() {
              _hovered = true;
              _cursorDir = next;
            });
          }
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            _schedule();
            return false;
          },
          child: SizeChangedLayoutNotifier(
            child: _InputPaintProbe(
              onPaint: _schedule,
              child: Stack(
                key: _host,
                clipBehavior: Clip.none,
                children: [
                  if (geometry != null)
                    Positioned.fromRect(
                      rect: rect,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: canRefract
                              ? DropletCohesionSurface(
                                  extendShadow: true,
                                  outputSize: rect.size,
                                  geometry: geometry.geometry,
                                  source: source,
                                  material: material,
                                  quality: theme.quality,
                                  cursorDirection: _cursorDir,
                                  cursorMix: _hovered ? 1.0 : 0.0,
                                  shadow: fieldShadow,
                                )
                              : _InputFallback(
                                  geometry: geometry.geometry,
                                  shape: widget.shape,
                                  material: material,
                                ),
                        ),
                      ),
                    ),
                  if (geometry == null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DropletSurface(
                          shape: widget.shape,
                          material: material,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: geometry?.reserve ?? 0,
                    ),
                    child: KeyedSubtree(key: _editor, child: widget.child),
                  ),
                  if (geometry != null && (_out || crossProgress > 0))
                    Positioned.fromRect(
                      rect: geometry.drop.shift(rect.topLeft),
                      child: TextFieldTapRegion(
                        groupId: widget.editor.groupId,
                        child: ExcludeSemantics(
                          excluding: !_out,
                          child: IgnorePointer(
                            ignoring: !_out,
                            child: DropletControlAction(
                              label: widget.clearLabel,
                              onPressed: _out ? _clear : null,
                              child: Opacity(
                                opacity: crossProgress * .7,
                                child: Transform.scale(
                                  scale: .4 + .6 * crossProgress,
                                  child: ImageFiltered(
                                    enabled: !_reduced && crossProgress < .99,
                                    imageFilter: ui.ImageFilter.blur(
                                      sigmaX: 6 * (1 - crossProgress),
                                      sigmaY: 6 * (1 - crossProgress),
                                    ),
                                    child: CustomPaint(
                                      size: const Size.square(18),
                                      painter: _Cross(
                                        dark
                                            ? const Color(0xffffffff)
                                            : const Color(0xff161619),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Also observe compositor movement (for example, scrolling a retained
/// scene) when neither the native editor's size nor its value changes.
class _InputPaintProbe extends SingleChildRenderObjectWidget {
  const _InputPaintProbe({required this.onPaint, required super.child});
  final VoidCallback onPaint;

  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _RenderInputPaintProbe(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderInputPaintProbe renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderInputPaintProbe extends RenderProxyBox {
  _RenderInputPaintProbe(this.onPaint);
  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}

/// Outside a captured scene there is no source for a shared optical field.
/// Retain ordinary DropletSurface rendering for isolated endpoint shapes.
/// The bridge has one hard union tint in this degraded path.
class _InputFallback extends StatelessWidget {
  const _InputFallback({
    required this.geometry,
    required this.shape,
    required this.material,
  });

  final DropletCohesionGeometry geometry;
  final ShapeBorder shape;
  final DropletMaterial material;

  @override
  Widget build(BuildContext context) {
    if (geometry.smoothness > 0) {
      return CustomPaint(
        painter: _InputTintPainter(
          geometry,
          Color.alphaBlend(
            material.tint,
            DropletTheme.brightnessOf(context) == Brightness.dark
                ? const Color(0xff0d0e10)
                : const Color(0xffffffff),
          ),
        ),
        child: const SizedBox.expand(),
      );
    }
    return Stack(
      children: [
        for (var i = 0; i < geometry.shapes.length; i++)
          Positioned.fromRect(
            rect: geometry.shapes[i].bounds,
            child: DropletSurface(
              material: material,
              shape: i == 0 ? shape : const StadiumBorder(),
              child: const SizedBox.expand(),
            ),
          ),
      ],
    );
  }
}

class _InputTintPainter extends CustomPainter {
  const _InputTintPainter(this.geometry, this.color);
  final DropletCohesionGeometry geometry;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Path? path;
    for (final shape in geometry.shapes) {
      final next = Path()..addRRect(shape.corners.toRRect(shape.bounds));
      path = path == null
          ? next
          : Path.combine(PathOperation.union, path, next);
    }
    canvas.drawPath(path!, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_InputTintPainter oldDelegate) =>
      geometry != oldDelegate.geometry || color != oldDelegate.color;
}

class _Cross extends CustomPainter {
  const _Cross(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final center = size.center(Offset.zero);
    for (final sign in [-1.0, 1.0]) {
      final delta = Offset(5, sign * 5);
      canvas.drawLine(center - delta, center + delta, paint);
    }
  }

  @override
  bool shouldRepaint(_Cross oldDelegate) => oldDelegate.color != color;
}
