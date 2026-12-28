import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'reference_button_icon.dart';

class AnimatedRevealDemo extends StatefulWidget {
  const AnimatedRevealDemo({super.key});
  @override
  State<AnimatedRevealDemo> createState() => _RevealState();
}

class _RevealState extends State<AnimatedRevealDemo> {
  static const _revealDuration = Duration(milliseconds: 320);
  static const _revealCurve = Cubic(0.4, 0, 0.6, 1);

  bool _added = false;
  bool _details = false;
  bool _giftWrap = false;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 316),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropletButton(
            onPressed: () => setState(() => _added = !_added),
            size: DropletSize.large,
            variant: _added
                ? DropletButtonVariant.prominent
                : DropletButtonVariant.standard,
            semanticLabel: _added ? 'Remove from library' : 'Add to library',
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ReferenceButtonIcon.add(
                    key: ValueKey('reveal-add-icon'),
                  ),
                  DropletAnimatedReveal(
                    visible: _added,
                    axis: Axis.horizontal,
                    duration: _revealDuration,
                    curve: _revealCurve,
                    child: const Padding(
                      padding: EdgeInsetsDirectional.only(start: 8),
                      child: Text('Add to library', softWrap: false),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _added ? 'Word opened beside the icon' : 'Press to open the word',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: colors.secondaryInk,
            ),
          ),
          const SizedBox(height: 14),
          DropletButton(
            onPressed: () => setState(() => _details = !_details),
            size: DropletSize.medium,
            variant: DropletButtonVariant.subtle,
            semanticLabel: _details
                ? 'Hide shipping details'
                : 'Show shipping details',
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Shipping details'),
                  const SizedBox(width: 8),
                  Text(_details ? '−' : '+', softWrap: false),
                ],
              ),
            ),
          ),
          DropletAnimatedReveal(
            visible: _details,
            maintainState: true,
            duration: _revealDuration,
            curve: _revealCurve,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.boundary),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Ships in 2–3 days. Tracking included.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: colors.foreground,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Gift wrap',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.3,
                                color: colors.secondaryInk,
                              ),
                            ),
                          ),
                          DropletSwitch(
                            value: _giftWrap,
                            onChanged: (value) =>
                                setState(() => _giftWrap = value),
                            trackHeight: 24,
                            semanticLabel: 'Gift wrap',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
