import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class MenuDemo extends StatefulWidget {
  const MenuDemo({super.key});

  @override
  State<MenuDemo> createState() => _MenuDemoState();
}

class _MenuDemoState extends State<MenuDemo> {
  String _sort = 'Newest';

  @override
  Widget build(BuildContext context) => LiquidMenuAnchor(
    builder: (context, controller, child) => LiquidButton.icon(
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      icon: const Icon(Icons.sort),
      label: Text('Sort: $_sort'),
    ),
    menuChildren: [
      for (final option in ['Newest', 'Oldest', 'Name'])
        MenuItemButton(
          onPressed: () => setState(() => _sort = option),
          child: Text(option),
        ),
    ],
  );
}
