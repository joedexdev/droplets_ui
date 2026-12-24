import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-slide-to-confirm-compact. Actual endpoint opt-in
/// for this harmless local demo. Track height is fixed by the native control;
/// velocity shortcut and optical membrane are absent.
class SlideToConfirmCompactDemo extends StatefulWidget {
  const SlideToConfirmCompactDemo({super.key});

  @override
  State<SlideToConfirmCompactDemo> createState() =>
      _SlideToConfirmCompactDemoState();
}

class _SlideToConfirmCompactDemoState extends State<SlideToConfirmCompactDemo> {
  bool _immediate = true;
  int _requests = 0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 256),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidSlideToConfirm(
          confirmOnReachEnd: _immediate,
          material: .clear,
          resetAfter: const Duration(milliseconds: 2600),
          onConfirm: () async {
            setState(() => _requests++);
            await Future<void>.delayed(const Duration(milliseconds: 1400));
          },
          pending: const Text('Sending'),
          success: const Text('Sent'),
          child: const Text('Send'),
        ),
        const SizedBox(height: 12),
        FilterChip(
          label: const Text('Confirm at end'),
          selected: _immediate,
          onSelected: (value) => setState(() => _immediate = value),
        ),
        Semantics(liveRegion: true, child: Text('Requests: $_requests')),
        const Text('Local send only. Default API requires release.'),
      ],
    ),
  );
}
