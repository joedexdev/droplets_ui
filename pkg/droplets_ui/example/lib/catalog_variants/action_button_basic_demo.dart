import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned glass-action-button-basic: hovering/pressing swells and liquifies
/// the action pill; activating gathers and warps the page for 1500ms, strikes,
/// and launches a full-page blue optical ring synchronized with "Deployed".
class ActionButtonBasicDemo extends StatefulWidget {
  const ActionButtonBasicDemo({super.key});

  @override
  State<ActionButtonBasicDemo> createState() => _ActionButtonBasicDemoState();
}

class _ActionButtonBasicDemoState extends State<ActionButtonBasicDemo> {
  static const _blue = [
    Color(0xFF0B3FB8),
    Color(0xFF0A6CFF),
    Color(0xFF5AA9FF),
    Color(0xFFD6E9FF),
  ];

  int _reset = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropletActionButton(
          resetKey: _reset,
          material: const DropletMaterial.tinted(Color(0xff0a6cff)),
          style: const DropletButtonStyle(
            foregroundColor: WidgetStatePropertyAll(CatalogAppearance.white),
            iconColor: WidgetStatePropertyAll(CatalogAppearance.white),
            iconSize: WidgetStatePropertyAll(18),
            textStyle: WidgetStatePropertyAll(
              TextStyle(
                fontFamily: 'Geist',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),
          sweep: const DropletActionSweep(
            from: PageWaveFrom.center,
            palette: _blue,
            root: true,
          ),
          onPressed: () =>
              Future<void>.delayed(const Duration(milliseconds: 1400)),
          contentBuilder: (context, state, child) => switch (state.phase) {
            DropletActionPhase.running => const Text('Deploying'),
            DropletActionPhase.completed => const Text('Deployed'),
            _ => child,
          },
          child: const Text('Deploy to production'),
        ),

        const SizedBox(height: 10),
        DropletActionTarget(
          style: DropletButtonStyle(
            foregroundColor: WidgetStatePropertyAll(
              CatalogAppearance.of(context).secondaryInk,
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(
                fontFamily: 'Geist',
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          onPressed: () => setState(() => _reset++),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CatalogIcons.refresh, size: 14),
              SizedBox(width: 8),
              Text('Start over'),
            ],
          ),
        ),
      ],
    );
  }
}
