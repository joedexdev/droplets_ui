import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class DialogDemo extends StatefulWidget {
  const DialogDemo({super.key});

  @override
  State<DialogDemo> createState() => _DialogDemoState();
}

class _DialogDemoState extends State<DialogDemo> {
  String _result = 'No selection';

  Future<void> _open() async {
    final result = await showLiquidDialog<bool>(
      context: context,
      builder: (context) => LiquidAlertDialog(
        title: const Text('Save changes?'),
        content: const Text('This example returns a typed local result.'),
        material: LiquidMaterial.frosted.copyWith(
          tint: Theme.of(context).colorScheme.surface.withValues(alpha: .92),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          LiquidButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(
      () => _result = switch (result) {
        true => 'Saved',
        false => 'Cancelled',
        null => 'Dismissed',
      },
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidButton(onPressed: _open, child: const Text('Open dialog')),
      const SizedBox(height: 12),
      Text(_result),
    ],
  );
}
