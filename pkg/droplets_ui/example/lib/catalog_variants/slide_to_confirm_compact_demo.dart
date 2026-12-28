import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// The pinned short, chunky XL track with a single-word instruction.
class SlideToConfirmCompactDemo extends StatelessWidget {
  const SlideToConfirmCompactDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: DropletSlideToConfirm(
        height: 96,
        surfaceColor: dark ? const Color(0xFF121315) : const Color(0xFFECECEE),
        confirmOnReachEnd: true,
        confirmOnFastFlick: true,
        resetAfter: const Duration(milliseconds: 2600),
        onConfirm: () =>
            Future<void>.delayed(const Duration(milliseconds: 1400)),
        contentBuilder: (context, state, child) => switch (state.phase) {
          DropletActionPhase.running => const Text('Sending'),
          DropletActionPhase.completed => const Text('Sent'),
          _ => child,
        },
        child: const Text('Send'),
      ),
    );
  }
}
