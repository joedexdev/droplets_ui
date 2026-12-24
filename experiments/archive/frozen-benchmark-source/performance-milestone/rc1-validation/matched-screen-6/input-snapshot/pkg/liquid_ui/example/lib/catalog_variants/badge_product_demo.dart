import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-product. Actual overlapping badge on a
/// locally painted product cover. No external image, store, or purchase.
class BadgeProductDemo extends StatelessWidget {
  const BadgeProductDemo({super.key});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 260),
    child: Padding(
      padding: const EdgeInsets.only(top: 12, right: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiquidBadge(
            label: const Text('Sale'),
            largeSize: 26,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            material: const LiquidMaterial.tinted(Color(0xE0A51D43)),
            textColor: Colors.white,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFFD60A),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const AspectRatio(
                aspectRatio: 4 / 3,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF22252A),
                    ),
                    child: SizedBox.square(
                      dimension: 112,
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFFF375F),
                          ),
                          child: SizedBox.square(
                            dimension: 40,
                            child: Center(
                              child: Icon(
                                Icons.circle,
                                size: 7,
                                color: Color(0xFFFFD60A),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Night Drive LP',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Wrap(
            spacing: 8,
            children: [
              Text(
                r'$26',
                style: TextStyle(decoration: TextDecoration.lineThrough),
              ),
              Text(r'$18', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const Text('Illustrative product'),
        ],
      ),
    ),
  );
}
