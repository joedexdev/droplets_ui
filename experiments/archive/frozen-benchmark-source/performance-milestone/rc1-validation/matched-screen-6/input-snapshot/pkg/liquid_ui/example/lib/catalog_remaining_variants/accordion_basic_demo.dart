import 'package:flutter/services.dart';
import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-accordion-basic: one expanded pillar with previous/next/close.
/// Animated native layout replaces the upstream glass morph.
class AccordionBasicDemo extends StatefulWidget {
  const AccordionBasicDemo({super.key});
  @override
  State<AccordionBasicDemo> createState() => _AccordionBasicDemoState();
}

class _AccordionBasicDemoState extends State<AccordionBasicDemo> {
  static const _pillars = {
    'Shahada': 'The testimony that there is no god but Allah, and that Muhammad is His messenger.',
    'Salah': 'Five prayers a day, at dawn, noon, afternoon, sunset and night, facing the Kaaba.',
    'Zakat':
        'One fortieth of the savings held for a year, given to those in need.',
    'Sawm': 'The fast of Ramadan: no food or drink from dawn until sunset, for a month.',
    'Hajj': 'The pilgrimage to Mecca, once in a lifetime for those who are able to make it.',
  };
  int? _selected;

  void _move(int step) {
    setState(
      () => _selected = _selected == null
          ? (step > 0 ? 0 : _pillars.length - 1)
          : (_selected! + step).clamp(0, _pillars.length - 1).toInt(),
    );
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 380),
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            setState(() => _selected = null),
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous pillar',
                onPressed: _selected == 0 ? null : () => _move(-1),
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              IconButton(
                tooltip: 'Next pillar',
                onPressed: _selected == _pillars.length - 1
                    ? null
                    : () => _move(1),
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: _selected == null
                    ? null
                    : () => setState(() => _selected = null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          AnimatedSize(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            alignment: Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, entry) in _pillars.entries.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: _selected == index
                        ? LiquidCard(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    entry.key,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(entry.value),
                                ],
                              ),
                            ),
                          )
                        : SizedBox(
                            width: double.infinity,
                            child: LiquidButton(
                              onPressed: () =>
                                  setState(() => _selected = index),
                              child: Text(entry.key),
                            ),
                          ),
                  ),
              ],
            ),
          ),
          const Text(
            'Native layout and selection; no optical pill-to-card morph.',
          ),
        ],
      ),
    ),
  );
}
