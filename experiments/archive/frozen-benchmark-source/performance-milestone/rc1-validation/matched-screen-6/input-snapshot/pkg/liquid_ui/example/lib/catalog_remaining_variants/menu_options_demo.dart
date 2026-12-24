import 'dart:math' as math;

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Pinned example: glass-menu-options. Persistent check and radio options plus native closing action; no optical morph.
class MenuOptionsDemo extends StatefulWidget {
  const MenuOptionsDemo({super.key});

  @override
  State<MenuOptionsDemo> createState() => _MenuOptionsDemoState();
}

class _MenuOptionsDemoState extends State<MenuOptionsDemo> {
  final _focus = FocusNode();
  final _controller = MenuController();
  final _sidebar = ValueNotifier<bool>(true);
  final _preview = ValueNotifier<bool>(false);
  final _sort = ValueNotifier<String>('Name');
  int _refreshes = 0;

  void _refresh() {
    if (_controller.isOpen) _controller.close();
    setState(() => _refreshes++);
  }

  Widget _check(String label, ValueNotifier<bool> option) =>
      ValueListenableBuilder<bool>(
        valueListenable: option,
        builder: (context, value, child) => CheckboxMenuButton(
          value: value,
          closeOnActivate: false,
          onChanged: (next) => option.value = next ?? false,
          child: Text(label),
        ),
      );

  Widget _radio(String label) => ValueListenableBuilder<String>(
    valueListenable: _sort,
    builder: (context, value, child) => Semantics(
      checked: value == label,
      inMutuallyExclusiveGroup: true,
      child: MenuItemButton(
        closeOnActivate: false,
        leadingIcon: Icon(
          value == label
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
        ),
        onPressed: () => _sort.value = label,
        child: Text(label),
      ),
    ),
  );

  @override
  void dispose() {
    _focus.dispose();
    _sidebar.dispose();
    _preview.dispose();
    _sort.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMac = Theme.of(context).platform == TargetPlatform.macOS;
    final shortcut = SingleActivator(
      LogicalKeyboardKey.keyR,
      control: !isMac,
      meta: isMac,
    );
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
                child: CallbackShortcuts(
                  bindings: {shortcut: _refresh},
                  child: LiquidMenuAnchor(
                    controller: _controller,
                    childFocusNode: _focus,
                    semanticLabel: 'View options',
                    builder: (context, menu, child) => LiquidButton.icon(
                      focusNode: _focus,
                      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                      icon: const Icon(Icons.tune),
                      label: const Text('View'),
                    ),
                    menuChildren: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 6, 12, 2),
                        child: Text('Show'),
                      ),
                      _check('Sidebar', _sidebar),
                      _check('Preview', _preview),
                      const Divider(height: 8),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 6, 12, 2),
                        child: Text('Sort by'),
                      ),
                      for (final value in ['Name', 'Date modified', 'Size'])
                        _radio(value),
                      const Divider(height: 8),
                      MenuItemButton(
                        shortcut: shortcut,
                        onPressed: _refresh,
                        child: const Text('Refresh'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: Listenable.merge([_sidebar, _preview, _sort]),
            builder: (context, child) => Semantics(
              liveRegion: true,
              child: Text(
                'Sidebar: ${_sidebar.value ? 'on' : 'off'} · Preview: ${_preview.value ? 'on' : 'off'}\nSort: ${_sort.value} · Refreshes: $_refreshes',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const Text(
            'Local view preferences only.',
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
