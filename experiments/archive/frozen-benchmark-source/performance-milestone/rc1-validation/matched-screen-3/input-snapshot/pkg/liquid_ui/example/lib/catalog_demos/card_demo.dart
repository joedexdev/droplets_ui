import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class CardDemo extends StatelessWidget {
  const CardDemo({super.key});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: LiquidCard(
      material: .frosted,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.cloud_outlined),
                SizedBox(width: 8),
                Text('Cairo'),
              ],
            ),
            const SizedBox(height: 12),
            Text('21°', style: Theme.of(context).textTheme.displayMedium),
            const Text('Partly cloudy · H 23° / L 14°'),
            const SizedBox(height: 16),
            const Divider(),
            const Text('Illustrative weather card'),
          ],
        ),
      ),
    ),
  );
}
