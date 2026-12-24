import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SelectDemo extends StatefulWidget {
  const SelectDemo({super.key});
  @override
  State<SelectDemo> createState() => _SelectDemoState();
}

class _SelectDemoState extends State<SelectDemo> {
  String? selected;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidDropdownMenu<String>(
          expandedInsets: EdgeInsets.zero,
          selectOnly: true,
          label: const Text('Delivery'),
          hintText: 'Choose a speed',
          dropdownMenuEntries: const [
            DropdownMenuEntry(value: 'Standard', label: 'Standard'),
            DropdownMenuEntry(value: 'Express', label: 'Express'),
            DropdownMenuEntry(value: 'Pickup', label: 'Pickup'),
          ],
          onSelected: (v) => setState(() => selected = v),
        ),
        const SizedBox(height: 12),
        Text(selected ?? 'No speed selected'),
      ],
    ),
  );
}
