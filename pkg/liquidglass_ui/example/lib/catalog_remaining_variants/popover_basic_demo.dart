import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned reminder example with a bounded shared source for anchor unfolding.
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
    final colors = LiquidPalette.of(context);
    final dark = LiquidTheme.brightnessOf(context) == Brightness.dark;
    final pillBg = dark ? const Color(0x1AFFFFFF) : const Color(0x14000000);
    final pillHover = dark ? const Color(0x26FFFFFF) : const Color(0x1F000000);
    return SizedBox(
      width: 520,
      child: Stack(
        children: [
          ReferenceButtonStage(
            height: 480,
            child: Center(
              child: LiquidPopover(
                controller: controller,
                childFocusNode: _focus,
                semanticLabel: 'Reminder options',
                constraints: const BoxConstraints(maxWidth: 256),
                alignmentOffset: const Offset(-67, -148),
                builder: (context, menu, child) => LiquidButton.icon(
                  focusNode: _focus,
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  icon: const ReferenceIcon(CatalogIcons.alarm),
                  label: Text(_picked ?? 'Remind me'),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Remind me',
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'We will send one notification, then leave you alone.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: colors.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 18),
                    for (final (index, (label, icon)) in const [
                      ('In an hour', CatalogIcons.alarm),
                      ('Tonight at 8', CatalogIcons.dark_mode_outlined),
                      ('Tomorrow morning', CatalogIcons.wb_sunny_outlined),
                    ].indexed) ...[
                      if (index > 0) const SizedBox(height: 6),
                      LiquidActionTarget(
                        style: LiquidButtonStyle(
                          minimumSize: const WidgetStatePropertyAll(
                            Size(double.infinity, 40),
                          ),
                          alignment: AlignmentDirectional.centerStart,
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 16),
                          ),
                          shape: const WidgetStatePropertyAll(StadiumBorder()),
                          foregroundColor: WidgetStatePropertyAll(
                            colors.onSurface,
                          ),
                          iconColor: WidgetStatePropertyAll(colors.onSurface),
                          backgroundColor: WidgetStateProperty.resolveWith(
                            (states) =>
                                states.contains(WidgetState.hovered) ||
                                    states.contains(WidgetState.pressed)
                                ? pillHover
                                : pillBg,
                          ),
                          overlayColor: const WidgetStatePropertyAll(
                            Color(0x00000000),
                          ),
                          textStyle: const WidgetStatePropertyAll(
                            TextStyle(
                              fontSize: 15,
                              fontFamily: 'Geist',
                              letterSpacing: 0,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onPressed: () {
                          setState(() => _picked = label);
                          controller.close();
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ReferenceIcon(icon, size: 17),
                            const SizedBox(width: 8),
                            Text(label),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            child: Semantics(
              container: true,
              liveRegion: true,
              label: _picked == null
                  ? 'No reminder selected'
                  : 'Selected: $_picked',
              child: const SizedBox.square(dimension: 1),
            ),
          ),
        ],
      ),
    );
  }

  final _controller = MenuController();
}
