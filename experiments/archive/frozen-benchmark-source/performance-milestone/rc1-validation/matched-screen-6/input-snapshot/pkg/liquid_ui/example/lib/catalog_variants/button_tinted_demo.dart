import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-tinted. The Dart tinted material is an
/// optical tinted/frosted profile, not the upstream's exact tinted shader.
class ButtonTintedDemo extends StatefulWidget {
  const ButtonTintedDemo({super.key});

  @override
  State<ButtonTintedDemo> createState() => _ButtonTintedDemoState();
}

class _ButtonTintedDemoState extends State<ButtonTintedDemo> {
  String _last = 'No action yet';

  Widget _button(
    String label,
    Color color,
    double height, {
    Color ink = Colors.white,
  }) => LiquidButton(
    material: LiquidMaterial.tinted(color),
    style: ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(72, height)),
      tapTargetSize: MaterialTapTargetSize.padded,
      foregroundColor: WidgetStatePropertyAll(ink),
    ),
    onPressed: () => setState(() => _last = 'Selected $label'),
    child: Text(label),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          _button('Continue', const Color(0xEF174EA6), 48),
          _button('Publish', const Color(0xEF24262B), 48),
          _button('Delete', const Color(0xEF9E2340), 48),
          _button('Cancel', const Color(0xF5FFFFFF), 48, ink: Colors.black),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final height in [32.0, 40.0, 48.0, 64.0])
            _button('${height.round()}', const Color(0xEF176C4C), height),
        ],
      ),
      const SizedBox(height: 8),
      Semantics(liveRegion: true, child: Text(_last)),
    ],
  );
}
