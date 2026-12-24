import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class CheckboxDemo extends StatefulWidget {
  const CheckboxDemo({super.key});
  @override
  State<CheckboxDemo> createState() => _CheckboxDemoState();
}

class _CheckboxDemoState extends State<CheckboxDemo> {
  bool? checked = false;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      LiquidCheckbox(
        value: checked,
        tristate: true,
        onChanged: (v) => setState(() => checked = v),
        semanticLabel: 'Remember this device',
      ),
      const Text('Remember this device'),
    ],
  );
}
