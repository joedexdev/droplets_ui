import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SlideDemo extends StatelessWidget {
  const SlideDemo({super.key});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: LiquidSlideToConfirm(
      material: .clear,
      resetAfter: const Duration(seconds: 2),
      // Local demonstration only; no external action is performed.
      onConfirm: () => Future<void>.delayed(const Duration(milliseconds: 500)),
      pending: const Text('Confirming'),
      success: const Text('Confirmed'),
      child: const Text('Slide to confirm'),
    ),
  );
}
