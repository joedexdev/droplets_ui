import 'package:flutter/widgets.dart';

import '../controls/droplet_animated_counter.dart';
import '../controls/droplet_slide_to_confirm.dart';

/// Formats an app-owned amount and confirms that exact value on release.
class DropletCheckoutConfirmation extends StatelessWidget {
  const DropletCheckoutConfirmation({
    super.key,
    required this.amount,
    required this.formatter,
    required this.onConfirm,
    this.onCompleted,
    this.onError,
    this.orderId,
    this.label = 'Slide to pay',
  });

  final num amount;
  final String Function(num amount) formatter;
  final Future<void> Function(num amount)? onConfirm;
  final VoidCallback? onCompleted;
  final void Function(Object error, StackTrace stackTrace)? onError;
  final Object? orderId;
  final String label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 360),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropletAnimatedCounter(
          value: amount,
          formatter: formatter,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        DropletSlideToConfirm(
          resetKey: (orderId, amount),
          onConfirm: onConfirm == null ? null : () => onConfirm!(amount),
          onCompleted: onCompleted,
          onError: onError,
          child: Text(label),
        ),
      ],
    ),
  );
}
