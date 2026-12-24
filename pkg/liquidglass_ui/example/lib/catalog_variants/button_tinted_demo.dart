import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/button_hit_target.dart';
import '../catalog_demos/reference_button_stage.dart';

class ButtonTintedDemo extends StatefulWidget {
  const ButtonTintedDemo({super.key});

  @override
  State<ButtonTintedDemo> createState() => _ButtonTintedDemoState();
}

class _ButtonTintedDemoState extends State<ButtonTintedDemo> {
  String? _last;

  Widget _button(
    String label,
    Color color,
    double height, {
    Color ink = CatalogAppearance.white,
  }) {
    final button = LiquidButton(
      material: LiquidMaterial.tinted(color),
      style: LiquidButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, height)),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: height / 2),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Geist',
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            fontSize: switch (height) {
              32 => 13,
              40 => 14,
              64 => 18,
              _ => 15,
            },
          ),
        ),
        foregroundColor: WidgetStatePropertyAll(ink),
      ),
      onPressed: () => setState(() => _last = 'Selected $label'),
      child: Text(label),
    );
    return height < 48
        ? MergeSemantics(child: ButtonHitTarget(child: button))
        : button;
  }

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    const green = Color(0xff009966);
    return ReferenceButtonStage(
      grid: false,
      height: 320,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                _button('Continue', const Color(0xff155dfc), 48),
                _button(
                  'Publish',
                  dark ? CatalogAppearance.white : const Color(0xff171717),
                  48,
                  ink: dark ? CatalogAppearance.black : CatalogAppearance.white,
                ),
                _button('Delete', const Color(0xffec003f), 48),
                _button(
                  'Cancel',
                  const Color(0xFFFFFFFF),
                  48,
                  ink: CatalogAppearance.black,
                ),
              ],
            ),
            const SizedBox(height: 40),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                _button('Small', green, 32),
                _button('Medium', green, 40),
                _button('Large', green, 48),
                _button('Extra large', green, 64),
              ],
            ),
            if (_last != null) Semantics(liveRegion: true, child: Text(_last!)),
          ],
        ),
      ),
    );
  }
}
