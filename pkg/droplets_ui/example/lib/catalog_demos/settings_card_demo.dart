import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class SettingsCardDemo extends StatefulWidget {
  const SettingsCardDemo({super.key});
  @override
  State<SettingsCardDemo> createState() => _SettingsDemoState();
}

class _SettingsDemoState extends State<SettingsCardDemo> {
  bool slow = false;
  bool fail = false;
  String status = 'Edit the level, then save.';
  Future<void> save(double level) async {
    final reject = fail;
    if (reject) setState(() => fail = false);
    await Future<void>.delayed(Duration(milliseconds: slow ? 2400 : 500));
    if (reject) throw StateError('Simulated network error');
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      DropletSettingsCard(
        onSave: save,
        onStarted: () => setState(() => status = 'onStarted'),
        onCompleted: () => setState(() => status = 'onStarted → onCompleted'),
        onError: (_, _) => setState(() => status = 'onStarted → onError'),
      ),
      const SizedBox(height: 8),
      Text(status),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          DropletButton(
            onPressed: () => setState(() => slow = !slow),
            child: Text(slow ? 'Slow on' : 'Slow'),
          ),
          DropletButton(
            onPressed: () => setState(() => fail = !fail),
            child: Text(fail ? 'Fail next' : 'Fail once'),
          ),
        ],
      ),
    ],
  );
}
