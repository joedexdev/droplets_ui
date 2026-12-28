import 'package:flutter/widgets.dart';

/// Position the badge independently of the anchor's hit testing and size.
class DropletBadgePosition extends StatelessWidget {
  const DropletBadgePosition({
    super.key,
    required this.extent,
    required this.child,
    this.dot = false,
    this.alignment,
    this.offset,
    required this.anchored,
  });
  final double extent;
  final bool dot, anchored;
  final AlignmentGeometry? alignment;
  final Offset? offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!anchored) return child;
    final direction = Directionality.of(context);
    final point = (alignment ?? AlignmentDirectional.topEnd).resolve(direction);
    final delta = dot
        ? Offset.zero
        : (offset ?? Offset(direction == TextDirection.ltr ? 4 : -4, -4)) +
              const Offset(0, 8);
    return CustomSingleChildLayout(
      delegate: _BadgeLocation(point, extent, delta, dot),
      child: child,
    );
  }
}

class _BadgeLocation extends SingleChildLayoutDelegate {
  const _BadgeLocation(this.point, this.extent, this.delta, this.dot);
  final Alignment point;
  final double extent;
  final Offset delta;
  final bool dot;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      const BoxConstraints();
  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      point.alongOffset(Offset(size.width - extent, size.height)) +
      delta -
      Offset(0, dot ? 0 : childSize.height / 2);
  @override
  bool shouldRelayout(_BadgeLocation oldDelegate) =>
      point != oldDelegate.point ||
      extent != oldDelegate.extent ||
      delta != oldDelegate.delta ||
      dot != oldDelegate.dot;
}
