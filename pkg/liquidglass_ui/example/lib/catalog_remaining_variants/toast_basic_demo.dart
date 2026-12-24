import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'toast_demo_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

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
  final _toasts = LiquidToastController();
  int _count = 0;
  String _status = '';

  void _notify() {
    final (title, description, action) = _news[_count++ % _news.length];
    _toasts.show(
      LiquidToast(
        title: Text(title),
        description: Text(description),
        action: LiquidSnackBarAction(
          label: action,
          onPressed: () {
            if (mounted) setState(() => _status = '$action: $title');
          },
        ),
        duration: const Duration(seconds: 5),
        persist: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LiquidToastScope(
    controller: _toasts,
    useOverlay: true,
    rippleTarget: LiquidToastRippleTarget.rootHost,
    title: const Text('Notifications'),
    child: ReferenceButtonStage(
      height: 352,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidButton.icon(
            onPressed: _notify,
            icon: const ToastDemoIcon(ToastGlyph.bell),
            label: const Text('Notify'),
          ),
          if (_status.isNotEmpty)
            Semantics(liveRegion: true, child: Text(_status)),
        ],
      ),
    ),
  );
}
