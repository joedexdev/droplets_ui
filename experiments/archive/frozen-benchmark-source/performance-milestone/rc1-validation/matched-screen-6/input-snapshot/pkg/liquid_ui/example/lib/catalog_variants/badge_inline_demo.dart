import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-inline. One inline label highlights a plan;
/// native selection is independent of the passive, non-refracted label.
class BadgeInlineDemo extends StatefulWidget {
  const BadgeInlineDemo({super.key});

  @override
  State<BadgeInlineDemo> createState() => _BadgeInlineDemoState();
}

class _BadgeInlineDemoState extends State<BadgeInlineDemo> {
  String _plan = 'Starter';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (name, price, note) in const [
          ('Starter', 'Free', 'One project'),
          ('Team', r'$24', 'Shared library'),
          ('Scale', r'$96', 'Audit log'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: _plan == name
                  ? colors.primaryContainer
                  : colors.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                selected: _plan == name,
                onTap: () => setState(() => _plan = name),
                title: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(name),
                    if (name == 'Team')
                      const LiquidBadge(
                        label: Text('Popular'),
                        largeSize: 22,
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        material: LiquidMaterial.tinted(Color(0xF05F3F99)),
                        textColor: Colors.white,
                      ),
                  ],
                ),
                subtitle: Text(note),
                trailing: Text(price),
              ),
            ),
          ),
        Semantics(liveRegion: true, child: Text('Selected plan: $_plan')),
        const Text('Illustrative plans only.'),
      ],
    );
  }
}
