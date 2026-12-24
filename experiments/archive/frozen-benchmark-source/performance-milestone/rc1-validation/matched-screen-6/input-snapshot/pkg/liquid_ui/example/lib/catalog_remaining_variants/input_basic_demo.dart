import 'dart:async';

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-input-basic: local validation, no subscription request.
class InputBasicDemo extends StatefulWidget {
  const InputBasicDemo({super.key});
  @override
  State<InputBasicDemo> createState() => _InputBasicDemoState();
}

class _InputBasicDemoState extends State<InputBasicDemo> {
  final _controller = TextEditingController();
  Timer? _timer;
  String? _error;
  bool _subscribed = false;

  void _submit() {
    _timer?.cancel();
    final email = _controller.text.trim();
    final error = email.isEmpty
        ? 'Enter your email address.'
        : RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
        ? null
        : 'Enter a valid email address.';
    setState(() {
      _error = error;
      _subscribed = error == null;
    });
    if (error != null) {
      _timer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _error = null);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final field = LiquidTextField(
              controller: _controller,
              shape: const StadiumBorder(),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.mail_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                ),
              ),
              onChanged: (_) {
                _timer?.cancel();
                setState(() {
                  _error = null;
                  _subscribed = false;
                });
              },
              onSubmitted: (_) => _submit(),
            );
            final button = LiquidButton(
              onPressed: _submit,
              material: const LiquidMaterial.tinted(Color(0xEF007AFF)),
              style: const ButtonStyle(
                foregroundColor: WidgetStatePropertyAll(Colors.white),
              ),
              child: Text(_subscribed ? 'Subscribed' : 'Subscribe'),
            );
            final message = _error == null
                ? const SizedBox.shrink()
                : Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  );
            final input = Column(
              mainAxisSize: MainAxisSize.min,
              children: [field, message],
            );
            return constraints.maxWidth >= 360
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: input),
                      const SizedBox(width: 8),
                      button,
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [input, const SizedBox(height: 8), button],
                  );
          },
        ),
        const SizedBox(height: 8),
        const Text('Local validation; no shake or optical error-pill motion.'),
      ],
    ),
  );
}
