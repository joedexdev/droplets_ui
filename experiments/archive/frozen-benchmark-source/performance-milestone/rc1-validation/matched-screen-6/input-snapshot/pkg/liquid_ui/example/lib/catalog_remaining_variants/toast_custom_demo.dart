import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-toast-custom: a sender avatar, native action and local queue.
class ToastCustomDemo extends StatefulWidget {
  const ToastCustomDemo({super.key});
  @override
  State<ToastCustomDemo> createState() => _ToastCustomDemoState();
}

class _ToastCustomDemoState extends State<ToastCustomDemo> {
  static const _messages = [
    (
      'Hollis Grant',
      'Can you review the draft before noon?',
      'HG',
      Color(0xFF2563EB),
    ),
    (
      'Inès Moreau',
      'The invoice went out this morning.',
      'IM',
      Color(0xFFDB2777),
    ),
    ('Tomás Rey', 'Lunch at one? The usual place.', 'TR', Color(0xFF059669)),
  ];
  int _index = 0;
  String? _replied;

  void _receive(BuildContext context) {
    final (name, message, initials, color) =
        _messages[_index++ % _messages.length];
    LiquidToast(
      title: Text(name),
      description: Text(message),
      icon: CircleAvatar(
        radius: 18,
        backgroundColor: color,
        foregroundColor: Colors.white,
        child: Text(initials),
      ),
      duration: const Duration(seconds: 8),
      persist: false,
      action: SnackBarAction(
        label: 'Reply',
        onPressed: () {
          if (mounted) setState(() => _replied = name);
        },
      ),
    ).show(context);
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: SizedBox(
      height: 300,
      child: ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Builder(
            builder: (context) => Align(
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LiquidButton.icon(
                    onPressed: () => _receive(context),
                    icon: const Icon(Icons.mail_outline),
                    label: const Text('New message'),
                  ),
                  if (_replied != null)
                    Semantics(
                      liveRegion: true,
                      child: Text('Replying to $_replied'),
                    ),
                  const Text(
                    'Local messages; native queue, no optical toast entrance.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
