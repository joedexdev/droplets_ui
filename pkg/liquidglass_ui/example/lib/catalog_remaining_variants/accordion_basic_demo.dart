import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Reference pills: one surface unfolds while its siblings move.
class AccordionBasicDemo extends StatelessWidget {
  const AccordionBasicDemo({super.key});

  static const _pillars = {
    'Shahada': 'The testimony that there is no god but Allah, and that Muhammad is His messenger.',
    'Salah': 'Five prayers a day, at dawn, noon, afternoon, sunset and night, facing the Kaaba.',
    'Zakat':
        'One fortieth of the savings held for a year, given to those in need.',
    'Sawm': 'The fast of Ramadan: no food or drink from dawn until sunset, for a month.',
    'Hajj': 'The pilgrimage to Mecca, once in a lifetime for those who are able to make it.',
  };

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    height: 544,
    rows: 13,
    columns: 15,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: LiquidAccordion<String>(
          semanticLabel: 'The five pillars of Islam',
          items: [
            for (final entry in _pillars.entries)
              LiquidAccordionItem(
                value: entry.key,
                title: Text(entry.key),
                content: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${entry.key}. ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: entry.value),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
