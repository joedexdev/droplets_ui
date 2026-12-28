import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_shader_programs.dart';

/// Internal single-body exterior shadow. It has no source capture, changes
/// neither hit bounds nor surface layout, and retains one mutable shader.
/// Independent adjacent glass bodies still need a shared shadow pass.
class DropletButtonShadow extends StatefulWidget {
  const DropletButtonShadow({
    super.key,
    required this.child,
    required this.shape,
    required this.restSize,
    required this.bodySize,
    required this.press,
    required this.enabled,
  });

  final Widget child;
  final ShapeBorder shape;
  final Size restSize, bodySize;
  final double press;
  final bool enabled;
  static const asset = 'packages/droplets_ui/shaders/button_shadow.frag';

  @override
  State<DropletButtonShadow> createState() => _DropletButtonShadowState();
}

class _DropletButtonShadowState extends State<DropletButtonShadow> {
  Future<ui.FragmentProgram>? _loading;
  ui.FragmentShader? _shader;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  BorderRadius? _radii(TextDirection direction) {
    final shape = widget.shape;
    if (shape is StadiumBorder) return BorderRadius.circular(100000);
    if (shape is! RoundedRectangleBorder) return null;
    final radii = shape.borderRadius.resolve(direction);
    if ([
      radii.topLeft,
      radii.topRight,
      radii.bottomRight,
      radii.bottomLeft,
    ].any((r) => r.x != r.y || !r.x.isFinite || r.x < 0)) {
      return null;
    }
    return radii;
  }

  @override
  Widget build(BuildContext context) {
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final radii = _radii(Directionality.of(context));
    final rest = widget.restSize, body = widget.bodySize;
    final finite =
        rest.isFinite &&
        body.isFinite &&
        !rest.isEmpty &&
        !body.isEmpty &&
        dpr.isFinite &&
        dpr > 0;
    // The original canvas reserves 8px beside, 10px above, and
    // round(.8*restHeight+4) below at rest. Account for actual body growth.
    final dx = finite ? (body.width - rest.width) / 2 : 0.0;
    final dy = finite ? (body.height - rest.height) / 2 : 0.0;
    final x = math.max(2.0, math.max(8.0, (dx + 2).ceilToDouble()) - dx);
    final top = math.max(2.0, math.max(10.0, (dy + 2).ceilToDouble()) - dy);
    final bottom = finite
        ? math.max(2.0, (rest.height * .8 + 4).roundToDouble() - dy)
        : 2.0;
    final area =
        (body.width + 2 * x) * (body.height + top + bottom) * dpr * dpr;
    final active =
        widget.enabled &&
        radii != null &&
        finite &&
        area.isFinite &&
        area <= 1200000 &&
        !(MediaQuery.maybeHighContrastOf(context) ?? false);
    // Keep the surface at the same element slot when the shadow is disabled
    // or the shader is unavailable. Draw the strictly exterior pass AFTER
    // the live surface, so it cannot enter its own backdrop capture.
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (active)
          Positioned(
            left: -x,
            right: -x,
            top: -top,
            bottom: -bottom,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: FutureBuilder<ui.FragmentProgram>(
                  future: _loading ??= DropletShaderPrograms.loadAsset(
                    DropletButtonShadow.asset,
                  ),
                  builder: (context, snapshot) {
                    final program = snapshot.data;
                    if (program == null || snapshot.hasError) {
                      return const SizedBox.expand();
                    }
                    return CustomPaint(
                      painter: _ButtonShadowPainter(
                        shader: _shader ??= program.fragmentShader(),
                        center: Offset(
                          x + body.width / 2,
                          top + body.height / 2,
                        ),
                        body: body,
                        radii: radii,
                        unit: rest.height / 120,
                        press: widget.press,
                        dpr: dpr,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ButtonShadowPainter extends CustomPainter {
  const _ButtonShadowPainter({
    required this.shader,
    required this.center,
    required this.body,
    required this.radii,
    required this.unit,
    required this.press,
    required this.dpr,
  });
  final ui.FragmentShader shader;
  final Offset center;
  final Size body;
  final BorderRadius radii;
  final double unit, press, dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      size.width,
      size.height,
      center.dx,
      center.dy,
      body.width / 2,
      body.height / 2,
      radii.topLeft.x,
      radii.topRight.x,
      radii.bottomRight.x,
      radii.bottomLeft.x,
      unit,
      press,
      dpr,
    ];
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    canvas.drawPaint(Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ButtonShadowPainter oldDelegate) =>
      !identical(shader, oldDelegate.shader) ||
      center != oldDelegate.center ||
      body != oldDelegate.body ||
      radii != oldDelegate.radii ||
      unit != oldDelegate.unit ||
      press != oldDelegate.press ||
      dpr != oldDelegate.dpr;
}
