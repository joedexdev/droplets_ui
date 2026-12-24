import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class FeedbackDemo extends StatefulWidget {
  const FeedbackDemo({super.key});

  @override
  State<FeedbackDemo> createState() => _FeedbackDemoState();
}

class _FeedbackDemoState extends State<FeedbackDemo> {
  int _count = 2;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidBadge.count(
          count: _count,
          material: const .tinted(Color(0xFF287A71)),
          child: const Icon(Icons.inventory_2_outlined, size: 32),
        ),
        const SizedBox(height: 16),
        LiquidLinearProgressIndicator(
          value: _count / 5,
          material: .clear,
          minHeight: 8,
          semanticsLabel: 'Completed items',
        ),
        const SizedBox(height: 12),
        LiquidButton(
          onPressed: () {
            setState(() => _count = _count == 5 ? 0 : _count + 1);
            if (_count == 5) {
              const LiquidToast(
                title: Text('All items complete'),
                icon: Icon(Icons.check_circle_outline),
              ).show(context);
            }
          },
          child: Text(_count == 5 ? 'Reset' : 'Complete item'),
        ),
      ],
    ),
  );
}
