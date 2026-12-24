import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-date-reel-basic: controlled date and time presets.
/// Native wheels settle on user interaction; preset changes jump to the value.
class DateReelBasicDemo extends StatefulWidget {
  const DateReelBasicDemo({super.key});
  @override
  State<DateReelBasicDemo> createState() => _DateReelBasicDemoState();
}

class _DateReelBasicDemoState extends State<DateReelBasicDemo> {
  late final _today = DateTime.now();
  late DateTime _selected = _at(1);

  DateTime _at(int days, [int hour = 9]) =>
      DateTime(_today.year, _today.month, _today.day + days, hour);

  void _select(DateTime value) => setState(() => _selected = value);

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidDateReel(
            value: _selected,
            onChanged: _select,
            semanticsLabel: 'Send at',
            minimumDate: DateTime(_today.year - 5),
            maximumDate: DateTime(_today.year + 5, 12, 31, 23, 55),
            minuteInterval: 5,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              LiquidButton(
                material: const LiquidMaterial.tinted(Color(0xEFEA580C)),
                style: const ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(Colors.white),
                ),
                onPressed: () {
                  final now = DateTime.now();
                  _select(DateTime(now.year, now.month, now.day, now.hour + 1));
                },
                child: const Text('In an hour'),
              ),
              LiquidButton(
                onPressed: () => _select(_at(1)),
                child: const Text('Tomorrow, 9:00'),
              ),
              LiquidButton(
                material: const LiquidMaterial.tinted(Color(0xEF9333EA)),
                style: const ButtonStyle(
                  foregroundColor: WidgetStatePropertyAll(Colors.white),
                ),
                onPressed: () => _select(_at(8 - _today.weekday)),
                child: const Text('Monday, 9:00'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              '${localizations.formatFullDate(_selected)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(_selected))}',
              textAlign: TextAlign.center,
            ),
          ),
          const Text(
            'Presets jump to the selected time; no optical overshoot.',
          ),
        ],
      ),
    );
  }
}
