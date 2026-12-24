import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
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
              LiquidActionButton(
                source: source,
                material: const LiquidMaterial.tinted(Color(0xff155dfc)),
                style: const LiquidButtonStyle(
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
                pending: const Text('Adding'),
                success: const Text('Added'),
                resetAfter: const Duration(milliseconds: 2400),
                onPressed: () =>
                    Future<void>.delayed(const Duration(milliseconds: 900)),
                child: const Text('Add to cart'),
              ),
              LiquidActionButton(
                source: source,
                material: const LiquidMaterial.tinted(Color(0xffec003f)),
                style: const LiquidButtonStyle(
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
                pending: const Text('Sending'),
                success: const Text('Sent'),
                error: const Text('Not sent, retry'),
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
