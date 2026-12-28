import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class CheckoutConfirmationDemo extends StatefulWidget {
  const CheckoutConfirmationDemo({super.key});
  @override
  State<CheckoutConfirmationDemo> createState() => _CheckoutDemoState();
}

class _CheckoutDemoState extends State<CheckoutConfirmationDemo> {
  int quantity = 1;
  bool retry = false;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      DropletCheckoutConfirmation(
        amount: 1250 * quantity,
        formatter: (cents) => '\$${(cents / 100).toStringAsFixed(2)}',
        onConfirm: (_) async {
          final reject = retry;
          if (reject) setState(() => retry = false);
          await Future<void>.delayed(const Duration(milliseconds: 650));
          if (reject) throw StateError('Simulated decline');
        },
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        children: [
          DropletButton(
            onPressed: () => setState(() => quantity = quantity % 5 + 1),
            child: Text('Qty  $quantity'),
          ),
          DropletButton(
            onPressed: () => setState(() => retry = !retry),
            child: Text(retry ? 'Decline next' : 'Decline once'),
          ),
        ],
      ),
    ],
  );
}
