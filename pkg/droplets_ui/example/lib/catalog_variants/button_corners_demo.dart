import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-button-corners. Native DropletButtonStyle shapes drive
/// the actual glass surface; no separate drawn mock button.
class ButtonCornersDemo extends StatefulWidget {
  const ButtonCornersDemo({super.key});

  @override
  State<ButtonCornersDemo> createState() => _ButtonCornersDemoState();
}

class _ButtonCornersDemoState extends State<ButtonCornersDemo> {
  String _last = 'Choose an action';
  Color? _rulesInk;
  bool? _rulesDark;
  Widget? _rules;

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final ink = dark ? CatalogAppearance.white : CatalogAppearance.black;
    if (_rules == null || _rulesInk != ink || _rulesDark != dark) {
      _rulesInk = ink;
      _rulesDark = dark;
      _rules = CustomPaint(
        painter: _Rules(ink, dark),
        child: const SizedBox.expand(),
      );
    }
    final style = DropletButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 64)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 32),
      ),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      iconSize: const WidgetStatePropertyAll(20),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      foregroundColor: WidgetStatePropertyAll(ink),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: _last,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 672),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: double.infinity,
            height: 288, // The pinned h-72 ruled scene.
            child: DropletScene(
              background: _rules!,
              child: Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    DropletButton.icon(
                      onPressed: () =>
                          setState(() => _last = 'Project created'),
                      style: style,
                      iconGap: 10,
                      material: DropletMaterial(
                        tint: CatalogAppearance.of(context).surface
                            .withValues(alpha: .3),
                      ),
                      icon: const Icon(CatalogIcons.add),
                      label: const Text('New project'),
                    ),
                    DropletButton(
                      onPressed: () => setState(() => _last = 'Project opened'),
                      style: style.copyWith(
                        foregroundColor: WidgetStatePropertyAll(
                          dark
                              ? const Color(0xFF171717)
                              : CatalogAppearance.white,
                        ),
                      ),
                      material: DropletMaterial.tinted(
                        dark
                            ? CatalogAppearance.white
                            : const Color(0xFF171717),
                      ),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rules extends CustomPainter {
  const _Rules(this.color, this.dark);
  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? const Color(0xFF121315) : const Color(0xFFECECEE),
    );
    final paint = Paint()..color = color.withValues(alpha: .1);
    for (var i = 0; i < 33; i++) {
      final y = (size.height - 1) * i / 32;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_Rules oldDelegate) =>
      color != oldDelegate.color || dark != oldDelegate.dark;
}
