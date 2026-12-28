import 'dart:async';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'toast_demo_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-toast-types: four statuses and an alternating upload result.
/// The scoped toast retains its identity when the promise resolves.
class ToastTypesDemo extends StatefulWidget {
  const ToastTypesDemo({super.key});
  @override
  State<ToastTypesDemo> createState() => _ToastTypesDemoState();
}

class _ToastTypesDemoState extends State<ToastTypesDemo> {
  static const _style = DropletButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, 40)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    ),
  );
  static const _types = [
    ('Success', 'Changes saved', '', ToastGlyph.success, Color(0xFF30D158)),
    (
      'Info',
      'A new version is ready',
      'Reload the page to use it.',
      ToastGlyph.info,
      Color(0xFF64D2FF),
    ),
    (
      'Warning',
      'Storage is almost full',
      '',
      ToastGlyph.warning,
      Color(0xFFFFD60A),
    ),
    (
      'Error',
      'Changes not saved',
      'You are offline. Reconnect, then try again.',
      ToastGlyph.error,
      Color(0xFFFF453A),
    ),
  ];
  Timer? _upload;
  final _toasts = DropletToastController();
  int _attempts = 0;
  bool _busy = false;

  void _send() {
    if (_busy) return;
    setState(() => _busy = true);
    final handle = _toasts.show(
      const DropletToast(
        title: Text('Uploading photos…'),
        icon: SizedBox.square(
          dimension: 22,
          child: DropletCircularProgressIndicator(strokeWidth: 2),
        ),
        duration: Duration(seconds: 10),
        showCloseIcon: false,
        persist: true,
      ),
    );
    final success = ++_attempts % 2 == 1;
    _upload = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _busy = false);
      handle.replace(
        DropletToast(
          title: Text(success ? 'Photos uploaded' : 'Upload failed'),
          description: Text(
            success
                ? '12 photos added to Summer trip'
                : 'Check your connection and try again.',
          ),
          icon: ToastDemoIcon(success ? ToastGlyph.success : ToastGlyph.error),
          action: success
              ? null
              : DropletSnackBarAction(label: 'Retry', onPressed: _send),
          duration: const Duration(seconds: 5),
          persist: false,
        ),
      );
    });
  }

  @override
  void dispose() {
    _upload?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DropletToastScope(
    controller: _toasts,
    side: DropletToastSide.bottom,
    useOverlay: true,
    rippleTarget: DropletToastRippleTarget.rootHost,
    child: ReferenceButtonStage(
      height: 352,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 384),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            for (final (name, title, description, icon, color) in _types)
              DropletButton(
                style: _style,
                onPressed: _busy
                    ? null
                    : () => _toasts.show(
                        DropletToast(
                          title: Text(title),
                          description: description.isEmpty
                              ? null
                              : Text(description),
                          icon: ToastDemoIcon(icon, color: color),
                          duration: const Duration(seconds: 5),
                        ),
                      ),
                child: Text(name),
              ),
            DropletButton(
              style: _style,
              onPressed: _busy ? null : _send,
              child: const Text('Promise'),
            ),
          ],
        ),
      ),
    ),
  );
}
