import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/widgets.dart';

/// A diagnostic destination row. A trailing action owns its own hit region
/// when the row itself is informational; tappable rows are keyboard actions.
class DestinationRow extends StatelessWidget {
  const DestinationRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    required this.trailing,
    this.onTap,
  });
  final Widget leading, title, trailing;
  final Widget? subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: subtitle == null ? 48 : 64),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                if (subtitle case final value?)
                  DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 13,
                      color: LiquidPalette.of(context).onSurface
                          .withValues(alpha: .72),
                    ),
                    child: value,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
    if (onTap == null) return content;
    return LiquidActionTarget(
      onPressed: onTap,
      style: const LiquidButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size.zero),
        alignment: AlignmentDirectional.centerStart,
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      child: content,
    );
  }
}
