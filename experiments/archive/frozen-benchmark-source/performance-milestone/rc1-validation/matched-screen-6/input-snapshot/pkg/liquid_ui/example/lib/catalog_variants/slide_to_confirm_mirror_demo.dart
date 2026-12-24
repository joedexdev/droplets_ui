import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-slide-to-confirm-mirror. A local sample alarm.
/// Transparent progress color approximates the bare track only; no environment
/// mirror, refracted label, velocity shortcut or continuous clock timer.
class SlideToConfirmMirrorDemo extends StatefulWidget {
  const SlideToConfirmMirrorDemo({super.key});

  @override
  State<SlideToConfirmMirrorDemo> createState() =>
      _SlideToConfirmMirrorDemoState();
}

class _SlideToConfirmMirrorDemoState extends State<SlideToConfirmMirrorDemo> {
  int _snoozes = 0;
  bool _stopped = false;
  int _reset = 0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 288),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.alarm),
        Text('07:00', style: Theme.of(context).textTheme.displayMedium),
        Semantics(
          liveRegion: true,
          child: Text(
            _stopped
                ? 'Alarm stopped'
                : 'Sample alarm · snoozed $_snoozes times',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFAD4A08),
            foregroundColor: Colors.white,
            minimumSize: const Size(180, 48),
          ),
          onPressed: _stopped ? null : () => setState(() => _snoozes++),
          child: const Text('Snooze'),
        ),
        const SizedBox(height: 8),
        LiquidSlideToConfirm(
          resetKey: _reset,
          confirmOnReachEnd: true,
          material: .clear,
          fillColor: Colors.transparent,
          icon: const Icon(Icons.stop),
          onConfirm: _stopped
              ? null
              : () async {
                  setState(() => _stopped = true);
                },
          success: const Text('Stopped'),
          child: const Text('Slide to stop'),
        ),
        TextButton(
          onPressed: () => setState(() {
            _stopped = false;
            _snoozes = 0;
            _reset++;
          }),
          child: const Text('Reset alarm'),
        ),
        const Text('Sample time; no system alarm or mirror optics.'),
      ],
    ),
  );
}
