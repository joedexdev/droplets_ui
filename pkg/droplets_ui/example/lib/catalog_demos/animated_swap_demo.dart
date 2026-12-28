import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'reference_button_icon.dart';

class AnimatedSwapDemo extends StatefulWidget {
  const AnimatedSwapDemo({super.key});
  @override
  State<AnimatedSwapDemo> createState() => _SwapState();
}

class _SwapState extends State<AnimatedSwapDemo> {
  static const _deployLabels = [
    'Deploy to production',
    'Deploying',
    'Deployed',
  ];

  bool _playing = false;
  int _deployStage = 0;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final deployLabel = _deployLabels[_deployStage];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropletButton.icon(
            onPressed: () => setState(() => _playing = !_playing),
            variant: DropletButtonVariant.prominent,
            size: DropletSize.large,
            semanticLabel: _playing ? 'Pause' : 'Play',
            icon: DropletAnimatedSwap(
              child: _playing
                  ? const ReferenceButtonIcon.pause(
                      key: ValueKey('swap-icon-pause'),
                    )
                  : const ReferenceButtonIcon.play(
                      key: ValueKey('swap-icon-play'),
                    ),
            ),
            label: DropletAnimatedSwap(
              child: Text(_playing ? 'Pause' : 'Play', key: ValueKey(_playing)),
            ),
          ),
          const SizedBox(height: 16),
          DropletButton(
            onPressed: () => setState(
              () => _deployStage = (_deployStage + 1) % _deployLabels.length,
            ),
            size: DropletSize.large,
            semanticLabel: deployLabel,
            child: DropletAnimatedSwap(
              child: Text(
                deployLabel,
                key: ValueKey('deploy-$_deployStage'),
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Labels enter letter by letter. Icons rise as one piece.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: colors.secondaryInk,
            ),
          ),
        ],
      ),
    );
  }
}
