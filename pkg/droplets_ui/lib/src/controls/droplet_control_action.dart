import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';

/// Internal focusable target for search results, droplets and clear actions.
class DropletControlAction extends StatefulWidget {
  const DropletControlAction({
    super.key,
    this.label,
    this.shape = const CircleBorder(),
    this.background,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.center,
    this.minHeight = 0,
    required this.onPressed,
    required this.child,
  });
  final String? label;
  final OutlinedBorder shape;
  final Color? background;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final VoidCallback? onPressed;
  final Widget child;
  @override
  State<DropletControlAction> createState() => _DropletControlActionState();
}

class _DropletControlActionState extends State<DropletControlAction> {
  bool _focus = false, _hover = false;
  @override
  Widget build(BuildContext context) {
    final action = widget.onPressed;
    final label = widget.label;
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final ink = dark ? const Color(0xfff4f4f5) : const Color(0xff0b0b0c);
    Widget control = FocusableActionDetector(
      enabled: action != null,
      mouseCursor: action == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onShowFocusHighlight: (value) => setState(() => _focus = value),
      onShowHoverHighlight: (value) => setState(() => _hover = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            action?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: action,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: widget.shape,
            color: _hover && action != null && label == null
                ? Color.alphaBlend(
                    ink.withValues(alpha: .06),
                    widget.background ?? const Color(0x00000000),
                  )
                : widget.background,
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: _focus && action != null
                  ? widget.shape.copyWith(
                      side: BorderSide(color: ink, width: 2),
                    )
                  : widget.shape,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.minHeight),
              child: Padding(
                padding: widget.padding,
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  alignment: widget.alignment,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: action == null ? ink.withValues(alpha: .38) : ink,
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (label != null) {
      control = DropletTooltip(label: label, child: control);
    }
    return Semantics(button: true, enabled: action != null, child: control);
  }
}

class DropletTooltip extends StatelessWidget {
  const DropletTooltip({
    super.key,
    required this.label,
    required this.child,
    this.announce = true,
  });
  final String label;
  final Widget child;
  final bool announce;
  @override
  Widget build(BuildContext context) {
    return RawTooltip(
      semanticsTooltip: announce ? label : null,
      // These labels are text only. The default RawTooltip is interactive and
      // begins at the control center; on web it swallowed a second real Back.
      ignorePointer: true,
      positionDelegate: (p) => positionDependentBox(
        size: p.overlaySize,
        childSize: p.tooltipSize,
        target: p.target,
        verticalOffset: p.targetSize.height / 2 + 6,
        preferBelow: true,
      ),
      hoverDelay: const Duration(milliseconds: 500),
      tooltipBuilder: (context, animation) => FadeTransition(
        opacity: animation,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: const Color(0xee19191c),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: const TextStyle(
                inherit: false,
                fontSize: 13,
                color: Color(0xffffffff),
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
