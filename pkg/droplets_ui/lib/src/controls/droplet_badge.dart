import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import 'droplet_badge_marquee.dart';
import 'droplet_badge_position.dart';

/// A passive native badge. Supply [material] to give just the badge itself
/// a glass surface; the anchored child remains an ordinary Flutter widget.
class DropletBadge extends StatelessWidget {
  const DropletBadge({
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
  }) : _marquee = null;

  DropletBadge.count({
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
       label = Text(count > maxCount ? '$maxCount+' : '$count'),
       _marquee = null;

  /// Refracted scrolling text painted into a local optical texture.
  ///
  /// [speed] is loops per second at rest; hovering the anchor accelerates
  /// the flow. [animate] false, zero speed and reduced motion show centered
  /// text. [hovered] can override the anchor's hover state.
  ///
  /// [backdrop] optionally supplies a real image whose region maps to the
  /// badge bounds. It is caller-managed: update its image/region when the
  /// background changes. Without it, [backdropColor] or the theme surface
  /// is used as the local underlay. This constructor does not capture the
  /// surrounding widget tree. Optical shading uses the package's explicit
  /// edge renderer; an unavailable renderer shows the same unwarped text.
  ///
  /// Width is bounded to 2–256 and height to 2–64 logical pixels. Very
  /// long strings are visually shortened; the full string is announced.
  const DropletBadge.marquee({
    super.key,
    required String text,
    this.backgroundColor,
    this.textColor,
    this.textStyle,
    this.alignment,
    this.offset,
    this.isLabelVisible = true,
    this.child,
    this.semanticsLabel,
    double width = 64,
    double height = 22,
    Color? dotColor,
    double speed = .4,
    double tint = .82,
    Color? backdropColor,
    DropletImageSource? backdrop,
    bool animate = true,
    bool? hovered,
  }) : assert(width >= 2 && width <= 256),
       assert(height >= 2 && height <= 64),
       assert(speed >= 0 && speed <= 20),
       assert(tint >= 0 && tint <= 1),
       smallSize = null,
       largeSize = height,
       padding = EdgeInsets.zero,
       label = null,
       material = null,
       _marquee = (
         text: text,
         width: width,
         height: height,
         dotColor: dotColor,
         speed: speed,
         tint: tint,
         backdropColor: backdropColor,
         backdrop: backdrop,
         animate: animate,
         hovered: hovered,
       );

  final ({
    String text,
    double width,
    double height,
    Color? dotColor,
    double speed,
    double tint,
    Color? backdropColor,
    DropletImageSource? backdrop,
    bool animate,
    bool? hovered,
  })?
  _marquee;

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
  final DropletMaterial? material;

  /// Optional description for a dot, or replacement for a visible label.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (!isLabelVisible) return child ?? const SizedBox.shrink();
    if (_marquee case final marquee?) {
      return BadgeMarquee(
        text: marquee.text,
        width: marquee.width,
        height: marquee.height,
        backgroundColor: backgroundColor ?? const Color(0xFF3291FF),
        textColor: textColor ?? const Color(0xffffffff),
        dotColor: marquee.dotColor ?? textColor ?? const Color(0xffffffff),
        textStyle: textStyle,
        speed: marquee.speed,
        tint: marquee.tint,
        backdropColor: marquee.backdropColor,
        backdrop: marquee.backdrop,
        animate: marquee.animate,
        hovered: marquee.hovered,
        alignment: alignment,
        offset: offset,
        semanticsLabel: semanticsLabel,
        child: child,
      );
    }

    final glass = material;
    final dot = label == null;
    final size = dot ? smallSize ?? 6.0 : largeSize ?? 16.0;
    final tint = backgroundColor ?? glass?.tint ?? const Color(0xffdc183c);
    final ink =
        textColor ??
        (tint.computeLuminance() > .3
            ? const Color(0xff17171a)
            : const Color(0xffffffff));
    final content = ConstrainedBox(
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: dot
              ? EdgeInsets.zero
              : padding ?? const EdgeInsets.symmetric(horizontal: 4),
          child: DefaultTextStyle(
            style:
                (textStyle ??
                        const TextStyle(
                          fontSize: 11,
                          letterSpacing: .5,
                          fontWeight: FontWeight.w600,
                        ))
                    .copyWith(color: ink),
            child: label ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
    Widget overlay(bool anchored) => DropletBadgePosition(
      anchored: anchored,
      extent: size,
      dot: dot,
      alignment: alignment,
      offset: offset,
      child: glass == null
          ? DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: tint,
              ),
              child: content,
            )
          : DropletSurface(
              material: glass.copyWith(tint: backgroundColor),
              child: content,
            ),
    );

    Widget passive(Widget badge) => IgnorePointer(
      child: semanticsLabel == null
          ? badge
          : Semantics(
              label: semanticsLabel,
              child: ExcludeSemantics(child: badge),
            ),
    );

    if (child == null) return passive(overlay(false));
    // Let DropletBadgePosition position a noninteractive overlay against precisely the
    // bounds of the real child. The decoration cannot steal a button's taps.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child!,
        Positioned.fill(child: passive(overlay(true))),
      ],
    );
  }
}
