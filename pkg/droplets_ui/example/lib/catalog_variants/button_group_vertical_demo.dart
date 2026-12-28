import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-button-group-vertical. Real vertical action group
/// with disabled zoom bounds and a drawn local map. No location access.
class ButtonGroupVerticalDemo extends StatefulWidget {
  const ButtonGroupVerticalDemo({super.key});

  @override
  State<ButtonGroupVerticalDemo> createState() =>
      _ButtonGroupVerticalDemoState();
}

class _ButtonGroupVerticalDemoState extends State<ButtonGroupVerticalDemo> {
  int _zoom = 3;
  final _scene = DropletSceneController();

  static final _itemStyle = DropletButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(40, 40)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    iconSize: const WidgetStatePropertyAll(18),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? const Color(0x66171717)
          : const Color(0xFF171717),
    ),
  );

  void _setZoom(int zoom) {
    if (zoom == _zoom) return;
    setState(() => _zoom = zoom);
    // The map label is part of the real captured source. Refresh it once
    // after the accepted state change, not on each optical animation frame.
    _scene.invalidate();
  }

  @override
  void dispose() {
    _scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 576,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 320,
            child: DropletScene(
              controller: _scene,
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _MapPainter(
                      CatalogAppearance.of(context).brightness,
                    ),
                  ),
                  Positioned(
                    left: 48,
                    top: 48,
                    child: Semantics(
                      liveRegion: true,
                      label: 'Map zoom $_zoom of 5',
                      excludeSemantics: true,
                      child: Text(
                        'Zoom $_zoom of 5',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: CatalogAppearance.of(context).isDark
                              ? const Color(0xFFA8A29E)
                              : const Color(0xFF78716C),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 32),
                  child: DropletButtonGroup(
                    semanticLabel: 'Map zoom',
                    direction: Axis.vertical,
                    material: const DropletMaterial(tint: Color(0x80FFFFFF)),
                    children: [
                      DropletButtonGroupItem(
                        style: _itemStyle,
                        semanticLabel: 'Zoom in',
                        onPressed: _zoom == 5
                            ? null
                            : () => _setZoom(_zoom + 1),
                        child: const Icon(CatalogIcons.add),
                      ),
                      DropletButtonGroupItem(
                        style: _itemStyle,
                        semanticLabel: 'Zoom out',
                        onPressed: _zoom == 1
                            ? null
                            : () => _setZoom(_zoom - 1),
                        child: const Icon(CatalogIcons.remove),
                      ),
                      const DropletButtonGroupSeparator(),
                      DropletButtonGroupItem(
                        style: _itemStyle,
                        semanticLabel: 'Reset map zoom',
                        onPressed: () => _setZoom(3),
                        child: const Icon(CatalogIcons.my_location),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _MapPainter extends CustomPainter {
  const _MapPainter(this.brightness);
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = brightness == Brightness.dark;
    canvas.drawColor(
      dark ? const Color(0xFF292524) : const Color(0xFFE7E5E4),
      BlendMode.src,
    );
    final paint = Paint();
    canvas.drawRect(
      Rect.fromLTWH(size.width - 224, 0, 224, 112),
      paint..color = dark ? const Color(0xFF0369A1) : const Color(0xFF38BDF8),
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width - 256, size.height - 144, 160, 144),
      paint..color = dark ? const Color(0xFF047857) : const Color(0xFF34D399),
    );
    final stone = dark ? const Color(0xFF44403C) : const Color(0xFFD6D3D1);
    for (final (rect, color) in [
      (const Rect.fromLTWH(32, 32, 160, 96), stone),
      (Rect.fromLTWH(32, size.height - 144, 112, 112), stone),
      (
        Rect.fromLTWH(176, size.height - 144, 96, 112),
        dark ? const Color(0xFFD97706) : const Color(0xFFFCD34D),
      ),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(12)),
        paint..color = color,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 144, size.width, 20),
      paint..color = dark ? const Color(0xFF57534E) : CatalogAppearance.white,
    );
    canvas.drawRect(Rect.fromLTWH(size.width - 84, 0, 20, size.height), paint);
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) =>
      brightness != oldDelegate.brightness;
}
