import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_stage.dart';

import 'package:flutter/services.dart';

/// Pinned example: glass-menu-options. Native actions over a bounded captured grid.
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
        builder: (context, value, child) => DropletMenuItemButton(
          checked: value,
          closeOnActivate: false,
          trailingIcon: SizedBox(
            width: 18,
            child: value ? const Icon(CatalogIcons.check, size: 17) : null,
          ),
          onPressed: () => option.value = !value,
          child: Text(label),
        ),
      );

  Widget _radio(String label) => ValueListenableBuilder<String>(
    valueListenable: _sort,
    builder: (context, value, child) {
      final selected = value == label;
      return DropletMenuItemButton(
        checked: selected,
        inMutuallyExclusiveGroup: true,
        closeOnActivate: false,
        trailingIcon: SizedBox(
          width: 18,
          child: selected
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: DropletPalette.of(context).onSurface,
                    ),
                  ),
                )
              : null,
        ),
        onPressed: () => _sort.value = label,
        child: Text(label),
      );
    },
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
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    final shortcut = SingleActivator(
      LogicalKeyboardKey.keyR,
      control: !isMac,
      meta: isMac,
    );
    return SizedBox(
      width: 576,
      child: Stack(
        children: [
          ReferenceButtonStage(
            // Pinned 32rem composition (glass-menu-options.tsx:36).
            height: 32 * 16,
            rows: 11,
            child: Center(
              child: CallbackShortcuts(
                bindings: {shortcut: _refresh},
                child: DropletMenuAnchor(
                  controller: _controller,
                  childFocusNode: _focus,
                  semanticLabel: 'View options',
                  style: const DropletMenuStyle(
                    alignment: Alignment.bottomCenter,
                    panelAlignment: Alignment.topCenter,
                    constraints: BoxConstraints(minWidth: 224), // min-w-56
                  ),
                  alignmentOffset: const Offset(0, 8),
                  builder: (context, menu, child) => DropletButton.icon(
                    focusNode: _focus,
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                    icon: const Icon(CatalogIcons.tune),
                    label: const Text('View'),
                  ),
                  menuChildren: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                      child: Text(
                        'Show',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: DropletPalette.of(context).onSurface
                              .withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                    _check('Sidebar', _sidebar),
                    _check('Preview', _preview),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: SizedBox(
                        height: 9,
                        child: Center(
                          child: ColoredBox(
                            color: DropletPalette.of(context).onSurface
                                .withValues(alpha: .15),
                            child: const SizedBox(
                              width: double.infinity,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                      child: Text(
                        'Sort by',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: DropletPalette.of(context).onSurface
                              .withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                    for (final value in ['Name', 'Date modified', 'Size'])
                      _radio(value),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: SizedBox(
                        height: 9,
                        child: Center(
                          child: ColoredBox(
                            color: DropletPalette.of(context).onSurface
                                .withValues(alpha: .15),
                            child: const SizedBox(
                              width: double.infinity,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    DropletMenuItemButton(
                      shortcut: shortcut,
                      onPressed: _refresh,
                      child: const Text('Refresh'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            child: ListenableBuilder(
              listenable: Listenable.merge([_sidebar, _preview, _sort]),
              builder: (context, child) => Semantics(
                container: true,
                liveRegion: true,
                label:
                    'Sidebar: ${_sidebar.value ? 'on' : 'off'} · Preview: ${_preview.value ? 'on' : 'off'}\nSort: ${_sort.value} · Refreshes: $_refreshes',
                child: const SizedBox.square(dimension: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
