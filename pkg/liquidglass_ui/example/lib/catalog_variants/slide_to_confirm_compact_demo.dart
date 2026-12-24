import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

/// The pinned short, chunky XL track with a single-word instruction.
class SlideToConfirmCompactDemo extends StatelessWidget {
  const SlideToConfirmCompactDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: LiquidSlideToConfirm(
        height: 96,
        surfaceColor: dark ? const Color(0xFF121315) : const Color(0xFFECECEE),
        confirmOnReachEnd: true,
        confirmOnFastFlick: true,
        resetAfter: const Duration(milliseconds: 2600),
        onConfirm: () =>
            Future<void>.delayed(const Duration(milliseconds: 1400)),
        pending: const Text('Sending'),
        success: const Text('Sent'),
        child: const Text('Send'),
      ),
    );
  }
}
