import 'package:flutter/widgets.dart';

/// Source row layout for the glass Checkbox demos (Checkbox.tsx at 64e81488).
///
/// The upstream `md` box is 22 px, its root is `inline-flex items-start gap-3`,
/// and the demos stack rows with `gap-4` (16 px) and `gap-5` (20 px). Flutter's
/// DropletCheckbox preserves a 48 px touch target around every box size, so
/// translate each 48 px row onto the source vertical pitch while keeping the
/// full hit bounds inside the unchanged column bounds.
class CheckboxDemoColumn extends StatelessWidget {
  const CheckboxDemoColumn({
    super.key,
    required this.gap,
    required this.children,
  });

  final double gap;
  final List<Widget> children;

  static const double sourceBoxExtent = 22;
  static const double touchExtent = 48;

  @override
  Widget build(BuildContext context) {
    final count = children.length;
    if (count == 0) return const SizedBox.shrink();
    // Keep the original spacing for scaled labels that may wrap.
    final compact = MediaQuery.textScalerOf(context).scale(13) <= 16;
    final pitch = sourceBoxExtent + gap;
    final baseOffset = (count - 1) * (touchExtent - pitch) / 2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < count; i++)
          Transform.translate(
            // Adjacent 48 px targets must not overlap at a 38/42 px pitch.
            transformHitTests: false,
            offset: Offset(
              0,
              compact ? baseOffset + i * (pitch - touchExtent) : 0,
            ),
            child: children[i],
          ),
      ],
    );
  }
}
