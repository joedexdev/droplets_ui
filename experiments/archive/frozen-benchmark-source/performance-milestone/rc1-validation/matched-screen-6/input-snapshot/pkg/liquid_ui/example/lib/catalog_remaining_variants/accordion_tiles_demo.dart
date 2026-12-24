import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-accordion-tiles: independent expandable questions.
class AccordionTilesDemo extends StatelessWidget {
  const AccordionTilesDemo({super.key});

  static const _questions = {
    'When does the fast begin and end?': 'It begins at dawn, with the call to the fajr prayer, and ends at sunset, with the call to maghrib.',
    'Who may leave the fast?': 'The sick and the traveller may leave it and make up the days later. Those who cannot fast at all feed a person in need for each day.',
    'What is zakat al-fitr?': 'A small charity given for every member of the household before the Eid prayer, so that no one goes without on the day of Eid.',
    'How is zakat worked out?': 'One fortieth of the savings above the nisab that have been held for a lunar year.',
  };

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, entry) in _questions.entries.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: LiquidExpansionTile(
              key: ValueKey(entry.key),
              title: Text(entry.key),
              initiallyExpanded: index == 0,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedAlignment: Alignment.centerLeft,
              children: [Text(entry.value)],
            ),
          ),
        const Text(
          'Native independent tiles; no optical separation or blur reveal.',
        ),
      ],
    ),
  );
}
