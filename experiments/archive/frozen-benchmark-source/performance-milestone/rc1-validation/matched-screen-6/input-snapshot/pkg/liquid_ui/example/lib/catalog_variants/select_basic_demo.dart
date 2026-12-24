import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-select-basic. Actual select-only Material menu
/// with a disabled item; its list is not an optical continuous neck.
class SelectBasicDemo extends StatefulWidget {
  const SelectBasicDemo({super.key});

  @override
  State<SelectBasicDemo> createState() => _SelectBasicDemoState();
}

class _SelectBasicDemoState extends State<SelectBasicDemo> {
  String? _selected;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 290),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidDropdownMenu<String>(
          expandedInsets: EdgeInsets.zero,
          selectOnly: true,
          material: .clear,
          label: const Text('Delivery'),
          hintText: 'Choose a speed',
          dropdownMenuEntries: const [
            DropdownMenuEntry(value: 'Standard', label: 'Standard'),
            DropdownMenuEntry(value: 'Express', label: 'Express'),
            DropdownMenuEntry(value: 'Same day', label: 'Same day'),
            DropdownMenuEntry(
              value: 'Pickup',
              label: 'Pickup (closed)',
              enabled: false,
            ),
          ],
          onSelected: (value) => setState(() => _selected = value),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            _selected == null ? 'No selection' : 'Selected: $_selected',
          ),
        ),
        const Text('Local selection only; Pickup is disabled.'),
      ],
    ),
  );
}
