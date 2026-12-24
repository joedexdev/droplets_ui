import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class ToastDemo extends StatelessWidget {
  const ToastDemo({super.key});
  @override
  Widget build(BuildContext context) => LiquidButton(
    onPressed: () => const LiquidToast(
      title: Text('Saved'),
      description: Text('Your local changes are ready.'),
      icon: Icon(Icons.check_circle_outline),
    ).show(context),
    child: const Text('Notify'),
  );
}
