import 'dart:async';

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-toast-types: four statuses and an alternating upload result.
/// The native queue replaces the loading toast with a result, not an in-place morph.
class ToastTypesDemo extends StatefulWidget {
  const ToastTypesDemo({super.key});
  @override
  State<ToastTypesDemo> createState() => _ToastTypesDemoState();
}

class _ToastTypesDemoState extends State<ToastTypesDemo> {
  static const _types = [
    (
      'Success',
      'Changes saved',
      '',
      Icons.check_circle_outline,
      Color(0xFF30D158),
    ),
    (
      'Info',
      'A new version is ready',
      'Reload the page to use it.',
      Icons.info_outline,
      Color(0xFF64D2FF),
    ),
    (
      'Warning',
      'Storage is almost full',
      '',
      Icons.warning_amber,
      Color(0xFFFFD60A),
    ),
    (
      'Error',
      'Changes not saved',
      'You are offline. Reconnect, then try again.',
      Icons.error_outline,
      Color(0xFFFF453A),
    ),
  ];
  Timer? _upload;
  int _attempts = 0;
  bool _busy = false;

  void _send(BuildContext context) {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.removeCurrentSnackBar();
    const LiquidToast(
      title: Text('Uploading photos…'),
      icon: SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      duration: Duration(seconds: 10),
      showCloseIcon: false,
      persist: true,
    ).show(context);
    final success = ++_attempts % 2 == 1;
    _upload = Timer(const Duration(seconds: 2), () {
      if (!mounted || !context.mounted || !messenger.mounted) return;
      messenger.removeCurrentSnackBar();
      setState(() => _busy = false);
      LiquidToast(
        title: Text(success ? 'Photos uploaded' : 'Upload failed'),
        description: Text(
          success
              ? '12 photos added to Summer trip'
              : 'Check your connection and try again.',
        ),
        icon: Icon(success ? Icons.check_circle_outline : Icons.error_outline),
        action: success
            ? null
            : SnackBarAction(label: 'Retry', onPressed: () => _send(context)),
        persist: false,
      ).show(context);
    });
  }

  @override
  void dispose() {
    _upload?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: SizedBox(
      height: 340,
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
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final (name, title, description, icon, color)
                          in _types)
                        LiquidButton(
                          onPressed: _busy
                              ? null
                              : () => LiquidToast(
                                  title: Text(title),
                                  description: description.isEmpty
                                      ? null
                                      : Text(description),
                                  icon: Icon(icon, color: color),
                                ).show(context),
                          child: Text(name),
                        ),
                      LiquidButton(
                        onPressed: _busy ? null : () => _send(context),
                        child: const Text('Promise'),
                      ),
                    ],
                  ),
                  const Text(
                    'Simulated uploads; result replaces the loading toast.',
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
