import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'toast_demo_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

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
  final _toasts = DropletToastController();
  int _index = 0;
  String? _replied;

  void _receive() {
    final (name, message, initials, color) =
        _messages[_index++ % _messages.length];
    _toasts.show(
      DropletToast(
        title: Text(name),
        description: Text(message),
        icon: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          child: Text(
            initials,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xffffffff),
            ),
          ),
        ),
        duration: const Duration(seconds: 8),
        persist: false,
        action: DropletSnackBarAction(
          label: 'Reply',
          onPressed: () {
            if (mounted) setState(() => _replied = name);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DropletToastScope(
    controller: _toasts,
    side: DropletToastSide.bottom,
    align: DropletToastAlign.center,
    useOverlay: true,
    rippleTarget: DropletToastRippleTarget.rootHost,
    title: const Text('Messages'),
    child: ReferenceButtonStage(
      height: 352,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropletButton.icon(
            onPressed: _receive,
            icon: const ToastDemoIcon(ToastGlyph.mail),
            label: const Text('New message'),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 20,
            child: Semantics(
              liveRegion: true,
              child: Text(
                _replied == null ? '' : 'Replying to $_replied',
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: DropletTheme.brightnessOf(context) == Brightness.dark
                      ? const Color(0xffa3a3a3)
                      : const Color(0xff737373),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
