import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Enlarges the real child's hit area without enlarging its painted body.
/// Like Flutter's material input padding, the extra area forwards hits into
/// the existing native button so its gesture arena, focus, keyboard actions
/// and disabled handling remain the single source of interaction.
class ButtonHitTarget extends SingleChildRenderObjectWidget {
  const ButtonHitTarget({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderButtonHitTarget();
}

class _RenderButtonHitTarget extends RenderShiftedBox {
  _RenderButtonHitTarget() : super(null);

  Size _targetSize(Size body, BoxConstraints constraints) => constraints
      .constrain(Size(math.max(48.0, body.width), math.max(48.0, body.height)));

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _targetSize(child!.getDryLayout(constraints.loosen()), constraints);

  @override
  void performLayout() {
    final body = child!;
    body.layout(constraints.loosen(), parentUsesSize: true);
    size = _targetSize(body.size, constraints);
    (body.parentData! as BoxParentData).offset = Alignment.center.alongOffset(
      size - body.size as Offset,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTestChildren(result, position: position)) return true;
    final body = child!;
    if (!size.contains(position) || body.size.isEmpty) return false;
    final offset = (body.parentData! as BoxParentData).offset;
    final local = position - offset;
    // Translate the hit to the nearest point inside the body; keep pointer
    // movement intact for the native gesture recognizer after pointer down.
    final mapped = Offset(
      local.dx.clamp(0.0, math.max(0.0, body.size.width - .001)).toDouble(),
      local.dy.clamp(0.0, math.max(0.0, body.size.height - .001)).toDouble(),
    );
    return result.addWithPaintOffset(
      offset: position - mapped,
      position: position,
      hitTest: (result, transformed) =>
          body.hitTest(result, position: transformed),
    );
  }
}
