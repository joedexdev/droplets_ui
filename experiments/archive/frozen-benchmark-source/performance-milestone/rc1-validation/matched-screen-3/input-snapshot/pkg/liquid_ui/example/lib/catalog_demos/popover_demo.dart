import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class PopoverDemo extends StatefulWidget {
  const PopoverDemo({super.key});
  @override
  State<PopoverDemo> createState() => _PopoverDemoState();
}

class _PopoverDemoState extends State<PopoverDemo> {
  final controller = MenuController();
  String choice = 'No reminder';
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidPopover(
        controller: controller,
        constraints: const BoxConstraints(maxWidth: 220),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Remind me'),
            for (final value in ['In an hour', 'Tomorrow'])
              TextButton(
                onPressed: () {
                  setState(() => choice = value);
                  controller.close();
                },
                child: Text(value),
              ),
          ],
        ),
        builder: (context, menu, child) => LiquidButton(
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          child: const Text('Remind me'),
        ),
      ),
      const SizedBox(height: 12),
      Text(choice),
    ],
  );
}
