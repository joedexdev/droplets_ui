import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class InputDemo extends StatefulWidget {
  const InputDemo({super.key});
  @override
  State<InputDemo> createState() => _InputDemoState();
}

class _InputDemoState extends State<InputDemo> {
  final controller = TextEditingController();
  String submitted = 'Enter an email';
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidTextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Email',
            hintText: 'you@example.com',
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear email',
                    onPressed: () => setState(controller.clear),
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        LiquidButton(
          onPressed: controller.text.trim().isEmpty
              ? null
              : () => setState(() => submitted = 'Local demo submitted'),
          child: const Text('Subscribe'),
        ),
        const SizedBox(height: 8),
        Text(submitted),
      ],
    ),
  );
}
