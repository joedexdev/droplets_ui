import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_action_source.dart';

/// Pinned split/label/size compositions, with local actions and no system
/// clipboard access. Every leaf body has a real scene source.
class ButtonGroupSplitDemo extends StatefulWidget {
  const ButtonGroupSplitDemo({super.key});

  @override
  State<ButtonGroupSplitDemo> createState() => _ButtonGroupSplitDemoState();
}

class _ButtonGroupSplitDemoState extends State<ButtonGroupSplitDemo> {
  bool _following = false;
  bool _notify = true;
  String _buffer = '';
  String _sample = 'Sample';
  String? _last;

  LiquidButtonStyle _style(double height, Color ink, {bool square = false}) =>
      LiquidButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? ink.withValues(alpha: .4)
              : ink,
        ),
        minimumSize: WidgetStatePropertyAll(Size(height, height)),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: square
                ? 18
                : height == 28
                ? 12
                : height == 32
                ? 14
                : 18,
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            // LiquidButtonStyle resolves its text style as a whole, rather than
            // merging it with the theme's label. Keep the actual catalog
            // family so intrinsic widths use its real glyph advances.
            fontFamily: DefaultTextStyle.of(context).style.fontFamily,
            fontFamilyFallback: DefaultTextStyle.of(context)
                .style
                .fontFamilyFallback,
            fontSize: height == 28
                ? 13
                : height == 32
                ? 14
                : 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        iconSize: WidgetStatePropertyAll(
          height == 28
              ? 14
              : height == 32
              ? 16
              : 18,
        ),
      );

  void _edit(String action) => setState(() {
    if (action == 'Paste') {
      _sample = _buffer;
    } else {
      _buffer = _sample;
      if (action == 'Cut') _sample = '';
    }
    _last = '$action in local editor';
  });

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final branchInk = dark ? const Color(0xFF171717) : CatalogAppearance.white;
    final separator = CatalogAppearance.white.withValues(alpha: .24);
    // Upstream has two naturally wrapping rows and no fixed height or max
    // width. Its backdrop is entirely flat, so one constant source supplies
    // all leaf bodies without requiring a fixed-size captured scene.
    return ReferenceActionSource(
      builder: (context, source) => Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [
                  LiquidButtonGroup(
                    semanticLabel: 'Follow options',
                    source: source,
                    material: const LiquidMaterial.tinted(Color(0xF22563EB)),
                    children: [
                      LiquidButtonGroupItem(
                        style: _style(40, CatalogAppearance.white),
                        onPressed: () =>
                            setState(() => _following = !_following),
                        child: Text(_following ? 'Following' : 'Follow'),
                      ),
                      LiquidButtonGroupSeparator(color: separator),
                      LiquidButtonGroupItem(
                        style: _style(
                          40,
                          CatalogAppearance.white,
                          square: true,
                        ),
                        semanticLabel: _notify
                            ? 'Mute notifications'
                            : 'Enable notifications',
                        onPressed: () => setState(() {
                          _notify = !_notify;
                          _last = _notify
                              ? 'Notifications on'
                              : 'Notifications off';
                        }),
                        child: const Icon(CatalogIcons.keyboard_arrow_down),
                      ),
                    ],
                  ),
                  LiquidButtonGroup(
                    semanticLabel: 'Sample branch',
                    source: source,
                    material: LiquidMaterial.tinted(
                      dark ? const Color(0xF2FFFFFF) : const Color(0xF2171717),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CatalogIcons.account_tree_outlined,
                              size: 18,
                              color: branchInk,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'main',
                              style: TextStyle(
                                color: branchInk,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      LiquidButtonGroupSeparator(
                        color: branchInk.withValues(alpha: .24),
                      ),
                      LiquidButtonGroupItem(
                        style: _style(40, branchInk),
                        onPressed: () => setState(() {
                          _buffer = 'main';
                          _last = 'Branch in local buffer';
                        }),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CatalogIcons.copy),
                            SizedBox(width: 8),
                            Text('Copy'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 40),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final height in [28.0, 32.0, 40.0])
                    LiquidButtonGroup(
                      source: source,
                      semanticLabel:
                          'Local editor, ${(height + (height == 28 ? 4 : 8)).round()} pixel body',
                      padding: EdgeInsets.all(height == 28 ? 2 : 4),
                      material: const LiquidMaterial.tinted(Color(0xF2059669)),
                      children: [
                        for (final action in ['Cut', 'Copy', 'Paste'])
                          LiquidButtonGroupItem(
                            style: _style(height, CatalogAppearance.white),
                            onPressed:
                                (action == 'Paste'
                                    ? _buffer.isEmpty
                                    : _sample.isEmpty)
                                ? null
                                : () => _edit(action),
                            child: Text(action),
                          ),
                      ],
                    ),
                ],
              ),
            ],
          ),
          if (_last != null)
            Positioned(
              bottom: 0,
              left: 0,
              child: Semantics(
                container: true,
                liveRegion: true,
                label: _last,
                child: const SizedBox.square(dimension: 1),
              ),
            ),
        ],
      ),
    );
  }
}
