import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, listEquals, setEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_button.dart';
import 'liquid_glyph.dart';
import 'liquid_action_target.dart';
import 'liquid_control_surface.dart';

part 'liquid_accordion.dart';
part 'liquid_accordion_layout.dart';

enum LiquidExpansionAffinity { leading, trailing }

/// Expandable content with one optical surface following its layout.
/// Expansible handles page storage and animation.
/// It does not create a separate optical layer per child.
class LiquidExpansionTile extends StatefulWidget {
  const LiquidExpansionTile({
    super.key,
    required this.title,
    this.children = const [],
    this.leading,
    this.subtitle,
    this.trailing,
    this.showTrailingIcon = true,
    this.onExpansionChanged,
    this.initiallyExpanded = false,
    this.maintainState = false,
    this.tilePadding,
    this.childrenPadding,
    this.expandedAlignment,
    this.expandedCrossAxisAlignment,
    this.controller,
    this.enabled = true,
    this.controlAffinity,
    this.expansionAnimationStyle,
    this.material,
    this.motion,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  });

  final Widget title;
  final List<Widget> children;
  final Widget? leading, subtitle, trailing;
  final bool showTrailingIcon, initiallyExpanded, maintainState, enabled;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry? tilePadding, childrenPadding;
  final AlignmentGeometry? expandedAlignment;
  final CrossAxisAlignment? expandedCrossAxisAlignment;
  final ExpansibleController? controller;
  final LiquidExpansionAffinity? controlAffinity;
  final AnimationStyle? expansionAnimationStyle;
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final ShapeBorder shape;

  @override
  State<LiquidExpansionTile> createState() => _TileState();
}

class _TileState extends State<LiquidExpansionTile> {
  late ExpansibleController _controller;
  void _changed() => widget.onExpansionChanged?.call(_controller.isExpanded);
  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ExpansibleController();
    if (widget.initiallyExpanded) _controller.expand();
    _controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(LiquidExpansionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final open = _controller.isExpanded;
      _controller.removeListener(_changed);
      if (oldWidget.controller == null) _controller.dispose();
      _controller = widget.controller ?? ExpansibleController();
      if (widget.controller == null && open) _controller.expand();
      _controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced =
        MediaQuery.maybeDisableAnimationsOf(context) == true ||
        !(widget.motion ?? LiquidTheme.of(context).motion).enabled;
    final first = widget.controlAffinity == LiquidExpansionAffinity.leading;
    return LiquidControlSurface(
      material: widget.material,
      shape: widget.shape,
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: widget.shape,
          textDirection: Directionality.of(context),
        ),
        child: Expansible(
          controller: _controller,
          maintainState: widget.maintainState,
          animationStyle: reduced
              ? AnimationStyle.noAnimation
              : widget.expansionAnimationStyle,
          headerBuilder: (context, animation) {
            final arrow = widget.showTrailingIcon
                ? RotationTransition(
                    turns: Tween<double>(begin: 0, end: .5).animate(animation),
                    child: const LiquidSymbol(LiquidGlyph.down, size: 20),
                  )
                : null;
            final start = widget.leading ?? (first ? arrow : null);
            final end = widget.trailing ?? (first ? null : arrow);
            return Semantics(
              expanded: _controller.isExpanded,
              child: LiquidActionTarget(
                onPressed: widget.enabled
                    ? () {
                        if (_controller.isExpanded) {
                          _controller.collapse();
                        } else {
                          _controller.expand();
                        }
                      }
                    : null,
                style: LiquidButtonStyle(
                  padding: WidgetStatePropertyAll(
                    widget.tilePadding ??
                        const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                  ),
                ),
                child: Row(
                  children: [
                    if (start != null) ...[start, const SizedBox(width: 12)],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [widget.title, ?widget.subtitle],
                      ),
                    ),
                    if (end != null) ...[const SizedBox(width: 12), end],
                  ],
                ),
              ),
            );
          },
          bodyBuilder: (context, _) => Align(
            alignment: widget.expandedAlignment ?? Alignment.center,
            child: Padding(
              padding: widget.childrenPadding ?? EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    widget.expandedCrossAxisAlignment ??
                    CrossAxisAlignment.center,
                children: widget.children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
