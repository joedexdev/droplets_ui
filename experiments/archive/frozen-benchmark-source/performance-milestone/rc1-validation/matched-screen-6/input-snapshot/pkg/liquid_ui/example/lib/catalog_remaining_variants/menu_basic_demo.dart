import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-menu-basic. Native submenu traversal and dismissal, optical anchor panel; no continuous morph.
class MenuBasicDemo extends StatefulWidget {
  const MenuBasicDemo({super.key});

  @override
  State<MenuBasicDemo> createState() => _MenuBasicDemoState();
}

class _MenuBasicDemoState extends State<MenuBasicDemo> {
  final _focus = FocusNode();
  String _last = 'No action selected';

  void _choose(String value) => setState(() => _last = 'Selected: $value');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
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
                child: LiquidMenuAnchor(
                  childFocusNode: _focus,
                  semanticLabel: 'File actions',
                  builder: (context, menu, child) => LiquidIconButton(
                    focusNode: _focus,
                    tooltip: 'More',
                    icon: const Icon(Icons.more_horiz),
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  ),
                  menuChildren: [
                    for (final (label, icon) in const [
                      ('Save to library', Icons.favorite_border),
                      ('Share', Icons.share_outlined),
                      ('Download', Icons.download_outlined),
                    ])
                      MenuItemButton(
                        leadingIcon: Icon(icon),
                        onPressed: () => _choose(label),
                        child: Text(label),
                      ),
                    SubmenuButton(
                      leadingIcon: const Icon(Icons.drive_file_move_outlined),
                      menuChildren: [
                        for (final folder in [
                          'Favourites',
                          'Archive',
                          'New folder…',
                        ])
                          MenuItemButton(
                            onPressed: () => _choose('Move to $folder'),
                            child: Text(folder),
                          ),
                      ],
                      child: const Text('Move to'),
                    ),
                    const Divider(height: 8),
                    MenuItemButton(
                      leadingIcon: Icon(
                        Icons.delete_outline,
                        color: colors.error,
                      ),
                      onPressed: () => _choose('Delete'),
                      child: Text(
                        'Delete',
                        style: TextStyle(color: colors.error),
                      ),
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
            'Local sample actions; no file is modified.',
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
    const rows = 9;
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
