import '../catalog_appearance.dart';

import 'package:flutter/widgets.dart';

const controlColors = {
  'Blue': Color(0xFF3291FF),
  'Green': Color(0xFF34C759),
  'Orange': Color(0xFFFF9500),
  'Pink': Color(0xFFFF2D55),
};

const controlLabelStyle = TextStyle(
  fontSize: 13,
  height: 1.5,
  fontWeight: FontWeight.w500,
  letterSpacing: 0,
);

/// The reference centers 22px checkboxes with a 16 or 20px gap. A 48px
/// control still gets laid out in full. Each row owns the taps up to the
/// midpoint to its neighbour, with the full outer padding at either end.
class CheckboxDemoColumn extends StatelessWidget {
  const CheckboxDemoColumn({
    super.key,
    required this.gap,
    required this.children,
  });

  final double gap;
  final List<ControlRow> children;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final line = scaler.scale(13) * controlLabelStyle.height!;
    const target = 48.0;
    final pitch = (line < 22 ? 22 : line) + gap;
    return LayoutBuilder(
      builder: (context, constraints) {
        // If any caption needs a second line, allow natural row heights.
        final wraps =
            constraints.hasBoundedWidth &&
            children.any((row) {
              final painter = TextPainter(
                text: TextSpan(
                  text: row.label,
                  style: DefaultTextStyle.of(context).style
                      .merge(controlLabelStyle),
                ),
                textDirection: Directionality.of(context),
                textScaler: scaler,
              )..layout();
              final width = painter.width;
              painter.dispose();
              return width + target + 12 > constraints.maxWidth;
            });
        final extra = wraps ? gap : pitch - (line > target ? line : target);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: extra > 0 ? extra : 0,
          children: [
            for (var i = 0; i < children.length; i++)
              if (extra >= 0 || children.length == 1)
                children[i]
              else
                Align(
                  alignment: i == 0
                      ? Alignment.topLeft
                      : i == children.length - 1
                      ? Alignment.bottomLeft
                      : Alignment.centerLeft,
                  widthFactor: 1,
                  heightFactor:
                      1 +
                      extra /
                          target *
                          (i == 0 || i == children.length - 1 ? .5 : 1),
                  child: children[i],
                ),
          ],
        );
      },
    );
  }
}

/// Keep the native 48px target. Checkbox already supplies 13px on each side.
class ControlRow extends StatelessWidget {
  const ControlRow(
    this.control,
    this.label, {
    super.key,
    this.description,
    this.onLabelTap,
    this.gap = 0,
  });

  final Widget control;
  final String label;
  final String? description;
  final VoidCallback? onLabelTap;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      control,
      SizedBox(width: gap),
      Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onLabelTap == null)
              Text(label, style: controlLabelStyle)
            else
              // The checkbox already announces its label and action. Match
              // the source's 12px gap and Geist baseline at regular scale.
              ExcludeSemantics(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onLabelTap,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Transform.translate(
                          offset: Offset(
                            -1,
                            MediaQuery.textScalerOf(context).scale(13) <= 16
                                ? -2
                                : 0,
                          ),
                          child: Text(
                            label,
                            style: controlLabelStyle.copyWith(
                              color: CatalogAppearance.of(context).isDark
                                  ? CatalogAppearance.white
                                  : const Color(0xff171717),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (description != null)
              Text(
                description!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: CatalogAppearance.of(context).secondaryInk,
                ),
              ),
          ],
        ),
      ),
      // Balance the checkbox hit padding so the visible row stays centered.
      if (gap == 0) const SizedBox(width: 12),
    ],
  );
}

class SliderCaption extends StatelessWidget {
  const SliderCaption(this.label, this.value, {super.key});
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: ${value.round()}%',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: controlLabelStyle)),
          Text(
            '${value.round()}',
            style: controlLabelStyle.copyWith(
              color: CatalogAppearance.of(context).secondaryInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    ),
  );
}
