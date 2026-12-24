import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-basic. The corner label is a passive,
/// stationary badge; refracted marquee and hover speed are not implemented.
class BadgeBasicDemo extends StatefulWidget {
  const BadgeBasicDemo({super.key});

  @override
  State<BadgeBasicDemo> createState() => _BadgeBasicDemoState();
}

class _BadgeBasicDemoState extends State<BadgeBasicDemo> {
  bool _unread = true;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
      child: LiquidBadge(
        isLabelVisible: _unread,
        material: const LiquidMaterial.tinted(Color(0xF09B400A)),
        textColor: Colors.white,
        largeSize: 26,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        label: const Text('New'),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Library update',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text('Native controls with glass surfaces.'),
                TextButton(
                  onPressed: () => setState(() => _unread = !_unread),
                  child: Text(_unread ? 'Mark as read' : 'Mark as unread'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
