import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/reference_action_source.dart';

/// Pinned example: glass-action-button-reset. Actual Future success and
/// rejection, automatic reset, native retry and a continuous optical neck.
class ActionButtonResetDemo extends StatefulWidget {
  const ActionButtonResetDemo({super.key});

  @override
  State<ActionButtonResetDemo> createState() => _ActionButtonResetDemoState();
}

class _ActionButtonResetDemoState extends State<ActionButtonResetDemo> {
  int _errors = 0;

  @override
  Widget build(BuildContext context) => ReferenceActionSource(
    builder: (context, source) => Semantics(
      liveRegion: true,
      label: 'Reported errors: $_errors',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 32,
            runSpacing: 20,
            children: [
              DropletActionButton(
                source: source,
                material: const DropletMaterial.tinted(Color(0xff155dfc)),
                style: const DropletButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(
                    CatalogAppearance.white,
                  ),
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
                icon: const ReferenceIcon(CatalogIcons.add),
                contentBuilder: (context, state, child) =>
                    switch (state.phase) {
                      DropletActionPhase.running => const Text('Adding'),
                      DropletActionPhase.completed => const Text('Added'),
                      _ => child,
                    },
                resetAfter: const Duration(milliseconds: 2400),
                onPressed: () =>
                    Future<void>.delayed(const Duration(milliseconds: 900)),
                child: const Text('Add to cart'),
              ),
              DropletActionButton(
                source: source,
                material: const DropletMaterial.tinted(Color(0xffec003f)),
                style: const DropletButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(
                    CatalogAppearance.white,
                  ),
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
                contentBuilder: (context, state, child) =>
                    switch (state.phase) {
                      DropletActionPhase.running => const Text('Sending'),
                      DropletActionPhase.completed => const Text('Sent'),
                      DropletActionPhase.failed => const Text(
                        'Not sent, retry',
                      ),
                      _ => child,
                    },
                onPressed: () async {
                  await Future<void>.delayed(const Duration(milliseconds: 900));
                  throw StateError('Offline');
                },
                onError: (_, _) {
                  if (mounted) setState(() => _errors++);
                },
                child: const Text('Send (fails)'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
