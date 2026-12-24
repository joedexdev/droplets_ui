import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-toast-basic: isolated native notification queue.
/// Native floating snack bars queue rather than forming a stacked toaster.
class ToastBasicDemo extends StatefulWidget {
  const ToastBasicDemo({super.key});
  @override
  State<ToastBasicDemo> createState() => _ToastBasicDemoState();
}

class _ToastBasicDemoState extends State<ToastBasicDemo> {
  static const _news = [
    ('Event created', 'Friday, June 12 at 10:00', 'Undo'),
    ('Message sent', 'To the whole design team', 'Undo'),
    ('Hollis joined the board', 'They can edit the launch plan', 'Open'),
    ('Invoice sent', r'Inès Moreau · $240.00', 'View'),
  ];
  int _count = 0;
  String _status = '';

  void _notify(BuildContext context) {
    final (title, description, action) = _news[_count++ % _news.length];
    LiquidToast(
      title: Text(title),
      description: Text(description),
      action: SnackBarAction(
        label: action,
        onPressed: () {
          if (mounted) setState(() => _status = '$action: $title');
        },
      ),
      duration: const Duration(seconds: 5),
      persist: false,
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
                  Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      LiquidButton.icon(
                        onPressed: () => _notify(context),
                        icon: const Icon(Icons.notifications_outlined),
                        label: const Text('Notify'),
                      ),
                      TextButton(
                        onPressed: () =>
                            ScaffoldMessenger.of(context).clearSnackBars(),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                  Semantics(liveRegion: true, child: Text(_status)),
                  const Text(
                    'Native local queue; no stacked toast or page ripple.',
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
