import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'reference_button_icon.dart';
import 'reference_button_stage.dart';

/// Pinned introduction hero: one transparent 64px pill over a faded grid.
/// A local playback toggle makes the control genuinely interactive.
class PressDemo extends StatefulWidget {
  const PressDemo({super.key});

  @override
  State<PressDemo> createState() => _PressDemoState();
}

class _PressDemoState extends State<PressDemo> {
  bool _playing = false;

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    child: LiquidButton.icon(
      onPressed: () => setState(() => _playing = !_playing),
      material: const LiquidMaterial(tint: CatalogAppearance.transparent),
      iconGap: 10,
      style: const LiquidButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(0, 64)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 32)),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Geist',
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        iconSize: WidgetStatePropertyAll(20),
      ),
      icon: _playing
          ? const ReferenceButtonIcon.pause()
          : const ReferenceButtonIcon.play(),
      label: Text(_playing ? 'Pause' : 'Play'),
    ),
  );
}
