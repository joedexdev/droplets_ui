import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

class AccordionTilesDemo extends StatelessWidget {
  const AccordionTilesDemo({super.key});

  static const _questions = {
    'When does the fast begin and end?': 'It begins at dawn, with the call to the fajr prayer, and ends at sunset, with the call to maghrib.',
    'Who may leave the fast?': 'The sick and the traveller may leave it and make up the days later. Those who cannot fast at all feed a person in need for each day.',
    'What is zakat al-fitr?': 'A small charity given for every member of the household before the Eid prayer, so that no one goes without on the day of Eid.',
    'How is zakat worked out?': 'One fortieth of the savings above the nisab that have been held for a lunar year.',
  };

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    height: 480,
    rows: 11,
    // The reference tile stack takes its available width up to 28rem.
    child: LiquidAccordion<String>(
      variant: LiquidAccordionVariant.tiles,
      initialValue: {_questions.keys.first},
      maxCardWidth: 448,
      showControls: false,
      items: [
        for (final entry in _questions.entries)
          LiquidAccordionItem(
            value: entry.key,
            title: Text(entry.key),
            content: Text(entry.value),
          ),
      ],
    ),
  );
}
