import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';
import '../catalog_demos/reference_button_icon.dart';

/// Pinned glass-button-pull: three held controls over the real ruler source.
/// The body follows the pointer through a spring; the input bounds stay fixed.
class ButtonPullDemo extends StatefulWidget {
  const ButtonPullDemo({super.key});

  @override
  State<ButtonPullDemo> createState() => _ButtonPullDemoState();
}

class _ButtonPullDemoState extends State<ButtonPullDemo> {
  int _count = 0;
  void _activate() => setState(() => _count++);

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final clear = DropletMaterial(
      tint: dark ? const Color(0x33000000) : const Color(0x33FFFFFF),
    );
    final buttons = DropletGroup.merge(
      cohesion: 6,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          DropletIconButton(
            semanticLabel: 'Add',
            onPressed: _activate,
            icon: const ReferenceButtonIcon.add(),
            style: const DropletButtonStyle(
              iconSize: WidgetStatePropertyAll(18),
            ),
            material: clear,
          ),
          DropletButton(
            onPressed: _activate,
            material: clear,
            style: const DropletButtonStyle(
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 24),
              ),
              textStyle: WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ),
              ),
            ),
            child: const Text('Hold and drag'),
          ),
          DropletIconButton(
            semanticLabel: 'Record',
            onPressed: _activate,
            material: DropletMaterial(
              tint: dark ? const Color(0xFFFFFFFF) : const Color(0xFF171717),
            ),
            style: DropletButtonStyle(
              iconSize: const WidgetStatePropertyAll(18),
              foregroundColor: WidgetStatePropertyAll(
                CatalogAppearance.of(context).surface,
              ),
            ),
            icon: const ReferenceButtonIcon.mic(),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: 'Released actions: $_count',
      child: ClipRect(
        child: SizedBox(
          width: 576,
          height: 288,
          child: LayoutBuilder(
            builder: (context, box) {
              // Keep enough ruler to refract behind either end on narrow
              // screens. Only the backdrop grows. Wrap retains the real width.
              final width = box.maxWidth.clamp(344.0, 576.0);
              return OverflowBox(
                minWidth: width,
                maxWidth: width,
                child: ReferenceButtonStage(
                  ruler: true,
                  child: SizedBox(width: box.maxWidth, child: buttons),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
