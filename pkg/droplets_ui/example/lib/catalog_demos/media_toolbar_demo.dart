import 'dart:async';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class MediaToolbarDemo extends StatefulWidget {
  const MediaToolbarDemo({super.key});
  @override
  State<MediaToolbarDemo> createState() => _MediaDemoState();
}

class _MediaDemoState extends State<MediaToolbarDemo> {
  Timer? clock;
  Duration position = const Duration(seconds: 57);
  double rate = 1;

  bool playing = false;
  bool visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    visible = TickerMode.valuesOf(context).enabled;
    _syncClock();
  }

  void toggle() {
    setState(() => playing = !playing);
    _syncClock();
  }

  void _syncClock() {
    if (!playing || !visible) {
      clock?.cancel();
      clock = null;
      return;
    }
    clock ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      setState(() => position += Duration(milliseconds: (500 * rate).round()));
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DropletMediaToolbar(
    playing: playing,
    position: position,
    onPlayPause: toggle,
    onSeek: (next) => setState(() => position = next),
    onSpeedChanged: (speed) => setState(() => rate = speed),
  );
}
