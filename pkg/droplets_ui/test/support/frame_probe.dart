import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

class FrameProbe extends StatefulWidget {
  const FrameProbe({super.key, required this.onFrame, this.legacy = false});
  final void Function(DropletSceneFrame? frame) onFrame;
  final bool legacy;

  @override
  State<FrameProbe> createState() => _FrameProbeState();
}

class _FrameProbeState extends State<FrameProbe> {
  ValueListenable<DropletSceneFrame?>? _frames;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.legacy
        ? DropletSceneFrame.maybeOf(context)
        : DropletSceneFrame.subscribeSurface(context)?.frames;
    if (!identical(next, _frames)) {
      _frames?.removeListener(_emit);
      _frames = next;
      _frames?.addListener(_emit);
      _emit();
    }
  }

  void _emit() => widget.onFrame(_frames?.value);

  @override
  void dispose() {
    _frames?.removeListener(_emit);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

Future<void> waitFrames(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    });
    await tester.pump();
  }
  expect(ready(), isTrue, reason: 'Timed out waiting for scene capture');
}
