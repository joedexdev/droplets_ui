import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-menu-sides. Four native placement requests, collision handling and local actions; directional glass outline animation is absent.
class MenuSidesDemo extends StatefulWidget {
  const MenuSidesDemo({super.key});

  @override
  State<MenuSidesDemo> createState() => _MenuSidesDemoState();
}

class _MenuSidesDemoState extends State<MenuSidesDemo> {
  String _last = 'No action selected';

  Widget _anchor(
    BuildContext context,
    String side,
    String label,
    IconData icon,
  ) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width = math.max(136.0, 136 * scale);
    final rowHeight = math.max(48.0, 34 * scale);
    final panelWidth = width + 8;
    final panelHeight = rowHeight * 3 + 8;
    // MenuController.open(position:) takes a physical local offset.
    // The native menu clamps or repositions it when the viewport is narrow.
    final position = switch (side) {
      'top' => Offset((48 - panelWidth) / 2, -panelHeight - 6),
      'left' => Offset(-panelWidth - 6, (48 - panelHeight) / 2),
      'right' => Offset(54, (48 - panelHeight) / 2),
      _ => Offset((48 - panelWidth) / 2, 54),
    };
    return SizedBox(
      width: 48,
      height: 48,
      child: LiquidMenuAnchor(
        semanticLabel: label,
        builder: (context, menu, child) => LiquidIconButton(
          tooltip: label,
          icon: Icon(icon),
          onPressed: () =>
              menu.isOpen ? menu.close() : menu.open(position: position),
        ),
        menuChildren: [
          for (final action in ['Rename', 'Duplicate', 'Archive'])
            SizedBox(
              width: width,
              height: rowHeight,
              child: MenuItemButton(
                onPressed: () => setState(() => _last = '$side: $action'),
                child: Text(action),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 220,
            child: CustomPaint(
              painter: _Grid(colors.surface, colors.onSurface),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _anchor(
                      context,
                      'top',
                      'Open above',
                      Icons.keyboard_arrow_up,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _anchor(
                          context,
                          'left',
                          'Open to the left',
                          Icons.keyboard_arrow_left,
                        ),
                        const SizedBox(width: 64),
                        _anchor(
                          context,
                          'right',
                          'Open to the right',
                          Icons.keyboard_arrow_right,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _anchor(
                      context,
                      'bottom',
                      'Open below',
                      Icons.keyboard_arrow_down,
                    ),
                  ],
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
            'Native placement may adjust near viewport edges.',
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
    const rows = 11;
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
