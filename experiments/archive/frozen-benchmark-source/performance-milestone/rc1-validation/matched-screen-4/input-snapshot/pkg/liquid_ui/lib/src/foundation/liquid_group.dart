import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_material.dart';

/// Groups liquid widgets under a common appearance.
///
/// The ordinary constructor preserves independent paint-order semantics.
/// [LiquidGroup.disjoint] explicitly permits shared native backdrop capture
/// for non-overlapping surfaces that read the same backdrop. Flutter may
/// collapse identical filters; it is not a promise of one GPU pass.
class LiquidGroup extends StatefulWidget {
  const LiquidGroup({
    super.key,
    required this.child,
    this.material,
    this.quality,
    this.motion,
  }) : _disjoint = false;

  const LiquidGroup.disjoint({
    super.key,
    required this.child,
    this.material,
    this.quality,
    this.motion,
  }) : _disjoint = true;

  final Widget child;
  final LiquidMaterial? material;
  final LiquidQuality? quality;
  final LiquidMotion? motion;
  final bool _disjoint;

  @internal
  static BackdropKey? backdropKeyOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_LiquidGroupScope>()
      ?.backdropKey;

  @override
  State<LiquidGroup> createState() => _LiquidGroupState();
}

class _LiquidGroupState extends State<LiquidGroup> {
  final BackdropKey _key = BackdropKey();

  @override
  Widget build(BuildContext context) {
    final theme = LiquidTheme.of(context).copyWith(
      material: widget.material,
      quality: widget.quality,
      motion: widget.motion,
    );
    return LiquidTheme(
      data: theme,
      child: _LiquidGroupScope(
        backdropKey: widget._disjoint ? _key : null,
        child: widget.child,
      ),
    );
  }
}

class _LiquidGroupScope extends InheritedWidget {
  const _LiquidGroupScope({required this.backdropKey, required super.child});
  final BackdropKey? backdropKey;

  @override
  bool updateShouldNotify(_LiquidGroupScope oldWidget) =>
      backdropKey != oldWidget.backdropKey;
}
