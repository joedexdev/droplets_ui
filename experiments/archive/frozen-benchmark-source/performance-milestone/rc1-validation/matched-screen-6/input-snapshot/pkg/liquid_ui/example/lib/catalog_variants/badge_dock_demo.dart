import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-dock. Native icon buttons change local
/// selection; the passive badge does not intercept taps. No marquee.
class BadgeDockDemo extends StatefulWidget {
  const BadgeDockDemo({super.key});

  @override
  State<BadgeDockDemo> createState() => _BadgeDockDemoState();
}

class _BadgeDockDemoState extends State<BadgeDockDemo> {
  String _active = 'Home';
  bool _showNew = true;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidCard(
          shape: const StadiumBorder(),
          material: .frosted,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              runSpacing: 8,
              children: [
                for (final (label, icon) in const [
                  ('Home', Icons.home_outlined),
                  ('Search', Icons.search),
                  ('Library', Icons.library_books_outlined),
                  ('Store', Icons.shopping_bag_outlined),
                ])
                  LiquidBadge(
                    isLabelVisible: label == 'Store' && _showNew,
                    material: const LiquidMaterial.tinted(Color(0xF09B400A)),
                    textColor: Colors.white,
                    largeSize: 22,
                    label: const Text('New'),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: IconButton(
                      tooltip: label,
                      isSelected: _active == label,
                      style: IconButton.styleFrom(
                        backgroundColor: _active == label
                            ? colors.primary
                            : null,
                        foregroundColor: _active == label
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                      onPressed: () => setState(() {
                        _active = label;
                        if (label == 'Store') _showNew = false;
                      }),
                      icon: Icon(icon),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(liveRegion: true, child: Text('Selected: $_active')),
        TextButton(
          onPressed: () => setState(() => _showNew = true),
          child: const Text('Restore new badge'),
        ),
      ],
    );
  }
}
