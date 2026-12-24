import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-dropdown-menu-stretch. Native below-trigger popup; the connecting optical neck and item stagger are absent.
class DropdownMenuStretchDemo extends StatefulWidget {
  const DropdownMenuStretchDemo({super.key});

  @override
  State<DropdownMenuStretchDemo> createState() =>
      _DropdownMenuStretchDemoState();
}

class _DropdownMenuStretchDemoState extends State<DropdownMenuStretchDemo> {
  String _last = 'No action selected';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 200,
            child: CustomPaint(
              painter: _Grid(colors.surface, colors.onSurface),
              child: Center(
                child: LiquidPopupMenuButton<String>(
                  tooltip: 'Actions',
                  position: PopupMenuPosition.under,
                  offset: Offset.zero,
                  onSelected: (value) =>
                      setState(() => _last = 'Selected: $value'),
                  itemBuilder: (_) => [
                    for (final (label, icon) in const [
                      ('Rename', Icons.edit_outlined),
                      ('Duplicate', Icons.copy_outlined),
                      ('Share', Icons.share_outlined),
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
                          Icon(Icons.delete_outline, color: colors.error),
                          const SizedBox(width: 12),
                          Text('Delete', style: TextStyle(color: colors.error)),
                        ],
                      ),
                    ),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Actions'),
                        SizedBox(width: 8),
                        Icon(Icons.expand_more),
                      ],
                    ),
                  ),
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
            'Local preview actions only.',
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
