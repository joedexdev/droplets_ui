import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';

/// A passive native badge. Supply [material] to give just the badge itself
/// a glass surface; the anchored child remains an ordinary Flutter widget.
class LiquidBadge extends StatelessWidget {
  const LiquidBadge({
    super.key,
    this.backgroundColor,
    this.textColor,
    this.smallSize,
    this.largeSize,
    this.textStyle,
    this.padding,
    this.alignment,
    this.offset,
    this.label,
    this.isLabelVisible = true,
    this.child,
    this.material,
    this.semanticsLabel,
  });

  LiquidBadge.count({
    super.key,
    required int count,
    int maxCount = 999,
    this.backgroundColor,
    this.textColor,
    this.smallSize,
    this.largeSize,
    this.textStyle,
    this.padding,
    this.alignment,
    this.offset,
    this.isLabelVisible = true,
    this.child,
    this.material,
    this.semanticsLabel,
  }) : assert(count >= 0),
       assert(maxCount > 0),
       label = Text(count > maxCount ? '$maxCount+' : '$count');

  final Color? backgroundColor;
  final Color? textColor;
  final double? smallSize;
  final double? largeSize;
  final TextStyle? textStyle;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry? alignment;

  /// Position adjustment for a labeled badge. Native Badge ignores this
  /// property for an unlabeled dot, and the optical dot does the same.
  final Offset? offset;
  final Widget? label;
  final bool isLabelVisible;
  final Widget? child;
  final LiquidMaterial? material;

  /// Optional description for a dot, or replacement for a visible label.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (!isLabelVisible) return child ?? const SizedBox.shrink();
    final theme = BadgeTheme.of(context);
    final glass = material;
    final dot = label == null;
    final size = dot
        ? smallSize ?? theme.smallSize ?? 6.0
        : largeSize ?? theme.largeSize ?? 16.0;
    final content = glass == null
        ? label
        : LiquidSurface(
            material: glass.copyWith(tint: backgroundColor),
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: size, minHeight: size),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: dot
                      ? EdgeInsets.zero
                      : padding ??
                            theme.padding ??
                            const EdgeInsets.symmetric(horizontal: 4),
                  child: label ?? const SizedBox.shrink(),
                ),
              ),
            ),
          );

    Widget overlay(Widget? anchor) => Badge(
      backgroundColor: glass == null ? backgroundColor : Colors.transparent,
      textColor:
          textColor ??
          (glass == null
              ? null
              : theme.textColor ??
                    (ThemeData.estimateBrightnessForColor(
                              backgroundColor ?? glass.tint,
                            ) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black)),
      smallSize: smallSize,
      largeSize: glass != null && dot ? size : largeSize,
      textStyle: textStyle,
      padding: glass == null ? padding : EdgeInsets.zero,
      alignment: alignment,
      // The native labeled badge adds eight pixels vertically, then subtracts
      // half the label height. Cancel that adjustment for a glass dot,
      // which, like a native dot, does not use the caller's offset.
      offset: glass != null && dot ? Offset(0, size / 2 - 8) : offset,
      label: content,
      child: anchor,
    );

    Widget passive(Widget badge) => IgnorePointer(
      child: semanticsLabel == null
          ? badge
          : Semantics(
              label: semanticsLabel,
              child: ExcludeSemantics(child: badge),
            ),
    );

    if (child == null) return passive(overlay(null));
    // Let native Badge position a noninteractive overlay against precisely the
    // bounds of the real child. The decoration cannot steal a button's taps.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child!,
        Positioned.fill(child: passive(overlay(const SizedBox.expand()))),
      ],
    );
  }
}
