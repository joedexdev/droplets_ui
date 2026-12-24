import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-link. Flutter-native local route, not a
/// browser anchor/asChild replacement. No external navigation or network.
class ButtonLinkDemo extends StatelessWidget {
  const ButtonLinkDemo({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('Start building', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('Open a local example guide.'),
      const SizedBox(height: 12),
      LiquidButton(
        material: const LiquidMaterial.tinted(Color(0xEF6045A5)),
        style: const ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(Colors.white),
        ),
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              appBar: AppBar(title: const Text('Local guide')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Use LiquidButton with a native action.'),
                      const SizedBox(height: 16),
                      LiquidButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Return to example'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Read the guide'),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward),
          ],
        ),
      ),
    ],
  );
}
