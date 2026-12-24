import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class DateReelDemo extends StatefulWidget {
  const DateReelDemo({super.key});

  @override
  State<DateReelDemo> createState() => _DateReelDemoState();
}

class _DateReelDemoState extends State<DateReelDemo> {
  DateTime selected = DateTime(2026, 12, 8, 9);

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Send at'),
        const SizedBox(height: 8),
        LiquidDateReel(
          value: selected,
          minimumDate: DateTime(2026),
          maximumDate: DateTime(2030, 12, 31, 23, 55),
          minuteInterval: 5,
          use24HourFormat: true,
          onChanged: (value) => setState(() => selected = value),
        ),
        const SizedBox(height: 8),
        Text('${selected.toLocal()}'.substring(0, 16)),
      ],
    ),
  );
}
