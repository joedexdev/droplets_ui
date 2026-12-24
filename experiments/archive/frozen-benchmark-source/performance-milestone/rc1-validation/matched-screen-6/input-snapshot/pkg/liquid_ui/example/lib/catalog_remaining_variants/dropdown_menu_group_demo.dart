import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-dropdown-menu-group. Shared message action groups and a native over-trigger popup. Separate bodies do not merge.
class DropdownMenuGroupDemo extends StatefulWidget {
  const DropdownMenuGroupDemo({super.key});

  @override
  State<DropdownMenuGroupDemo> createState() => _DropdownMenuGroupDemoState();
}

class _DropdownMenuGroupDemoState extends State<DropdownMenuGroupDemo> {
  String _last = 'Choose a message action';

  void _choose(String value) => setState(() => _last = 'Selected: $value');

  Widget _item(String label, IconData icon, bool compact) =>
      LiquidButtonGroupItem(
        semanticLabel: label,
        onPressed: () => _choose(label),
        child: compact
            ? Icon(icon)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [Icon(icon), const SizedBox(width: 6), Text(label)],
              ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 180,
            child: CustomPaint(
              painter: _Grid(colors.surface, colors.onSurface),
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact =
                        constraints.maxWidth < 480 ||
                        MediaQuery.textScalerOf(context).scale(14) > 16;
                    return Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        LiquidButtonGroup(
                          semanticLabel: 'Back action',
                          material: const LiquidMaterial(
                            tint: Color(0xff202124),
                          ),
                          children: [
                            LiquidButtonGroupItem(
                              semanticLabel: 'Back',
                              onPressed: () => _choose('Back'),
                              child: const Icon(
                                Icons.arrow_back,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        LiquidButtonGroup(
                          semanticLabel: 'Message actions',
                          children: [
                            _item('Archive', Icons.archive_outlined, compact),
                            _item('Report', Icons.flag_outlined, compact),
                          ],
                        ),
                        LiquidButtonGroup(
                          semanticLabel: 'Snooze action',
                          material: .clear,
                          children: [_item('Snooze', Icons.schedule, compact)],
                        ),
                        LiquidPopupMenuButton<String>(
                          tooltip: 'More message actions',
                          icon: const Icon(Icons.more_horiz),
                          position: PopupMenuPosition.over,
                          offset: const Offset(0, -76),
                          onSelected: _choose,
                          itemBuilder: (_) => [
                            for (final (label, icon) in const [
                              ('Mark as read', Icons.mark_email_read_outlined),
                              ('Add label', Icons.label_outline),
                              ('Mute thread', Icons.notifications_off_outlined),
                            ])
                              PopupMenuItem(
                                value: label,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(icon),
                                    const SizedBox(width: 12),
                                    Text(label),
                                  ],
                                ),
                              ),
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'Delete',
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    color: colors.error,
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Delete',
                                    style: TextStyle(color: colors.error),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(_last, textAlign: TextAlign.center),
          ),
          const Text(
            'Local sample actions; no message service.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Grid extends CustomPainter {
  const _Grid(this.background, this.foreground);

  final Color background, foreground;

  @override
  void paint(Canvas canvas, Size size) {
    const columns = 13;
    const rows = 7;
    final cell = math.min(
      40.0,
      math.min(size.width / columns, size.height / rows),
    );
    final origin = Offset(
      (size.width - columns * cell) / 2,
      (size.height - rows * cell) / 2,
    );
    canvas.drawColor(background, BlendMode.srcOver);
    final paint = Paint()..strokeWidth = 1;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < columns; col++) {
        final dx = (col - (columns - 1) / 2) / (columns / 2);
        final dy = (row - (rows - 1) / 2) / (rows / 2);
        final distance = math.sqrt(dx * dx + dy * dy);
        final fade = ((1 - distance) / .45).clamp(0.0, 1.0).toDouble();
        paint.color = foreground.withValues(alpha: .10 * fade);
        final start = origin + Offset(col * cell, row * cell);
        canvas.drawLine(start, start + Offset(cell, 0), paint);
        canvas.drawLine(start, start + Offset(0, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Grid old) =>
      background != old.background || foreground != old.foreground;
}
