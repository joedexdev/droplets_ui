import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-popover-basic. The optical anchored panel has real native dismissible actions; no identity-continuous unfolding.
class PopoverBasicDemo extends StatefulWidget {
  const PopoverBasicDemo({super.key});

  @override
  State<PopoverBasicDemo> createState() => _PopoverBasicDemoState();
}

class _PopoverBasicDemoState extends State<PopoverBasicDemo> {
  final _focus = FocusNode();
  String? _picked;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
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
                child: LiquidPopover(
                  controller: controller,
                  childFocusNode: _focus,
                  semanticLabel: 'Reminder options',
                  constraints: const BoxConstraints(maxWidth: 240),
                  builder: (context, menu, child) => LiquidButton.icon(
                    focusNode: _focus,
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                    icon: const Icon(Icons.alarm),
                    label: Text(_picked ?? 'Remind me'),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Remind me',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'We will send one notification, then leave you alone.',
                      ),
                      const SizedBox(height: 8),
                      for (final (label, icon) in const [
                        ('In an hour', Icons.alarm),
                        ('Tonight at 8', Icons.dark_mode_outlined),
                        ('Tomorrow morning', Icons.wb_sunny_outlined),
                      ])
                        MenuItemButton(
                          leadingIcon: Icon(icon),
                          onPressed: () {
                            setState(() => _picked = label);
                            controller.close();
                          },
                          child: Text(label),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              _picked == null ? 'No reminder selected' : 'Selected: $_picked',
              textAlign: TextAlign.center,
            ),
          ),
          const Text(
            'Local selection only; no notification is scheduled.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  final _controller = MenuController();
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
