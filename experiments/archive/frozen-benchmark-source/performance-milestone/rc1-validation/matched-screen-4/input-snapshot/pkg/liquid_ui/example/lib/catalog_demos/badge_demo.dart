import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class BadgeDemo extends StatelessWidget {
  const BadgeDemo({super.key});
  @override
  Widget build(BuildContext context) => const Wrap(
    spacing: 16,
    runSpacing: 16,
    alignment: WrapAlignment.center,
    children: [
      LiquidBadge(
        label: Text('New'),
        largeSize: 28,
        padding: EdgeInsets.symmetric(horizontal: 12),
        material: LiquidMaterial.clear,
      ),
      LiquidBadge(
        label: Text('Updated'),
        largeSize: 28,
        padding: EdgeInsets.symmetric(horizontal: 12),
        material: LiquidMaterial.frosted,
      ),
      LiquidBadge(
        label: Text('Ready'),
        largeSize: 28,
        padding: EdgeInsets.symmetric(horizontal: 12),
        material: LiquidMaterial.tinted(Color(0xA02F746D)),
      ),
    ],
  );
}
