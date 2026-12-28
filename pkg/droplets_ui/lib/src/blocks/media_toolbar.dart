import 'package:flutter/widgets.dart';

import '../controls/droplet_animated_counter.dart';
import '../controls/droplet_animated_swap.dart';
import '../controls/droplet_button_group.dart';
import '../controls/droplet_glyph.dart';
import '../controls/droplet_popup_menu_button.dart';

/// A controlled playback toolbar. The player supplies the clock and commands.
class DropletMediaToolbar extends StatelessWidget {
  const DropletMediaToolbar({
    super.key,
    required this.playing,
    required this.position,
    required this.onPlayPause,
    required this.onSeek,
    this.onSpeedChanged,
  });

  final bool playing;
  final Duration position;
  final VoidCallback? onPlayPause;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<double>? onSpeedChanged;

  static String _time(num value) {
    final seconds = value.toInt();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      DropletButtonGroup(
        semanticLabel: 'Playback',
        children: [
          DropletButtonGroupItem(
            semanticLabel: 'Back 10 seconds',
            onPressed: onSeek == null
                ? null
                : () => onSeek!(
                    position.inSeconds < 10
                        ? Duration.zero
                        : position - const Duration(seconds: 10),
                  ),
            child: const Text('−10'),
          ),
          DropletButtonGroupItem(
            onPressed: onPlayPause,
            semanticLabel: playing ? 'Pause' : 'Play',
            child: DropletAnimatedSwap(
              child: Text(playing ? 'Pause' : 'Play', key: ValueKey(playing)),
            ),
          ),
          DropletButtonGroupItem(
            semanticLabel: 'Forward 10 seconds',
            onPressed: onSeek == null
                ? null
                : () => onSeek!(position + const Duration(seconds: 10)),
            child: const Text('+10'),
          ),
        ],
      ),
      DropletAnimatedCounter(value: position.inSeconds, formatter: _time),
      if (onSpeedChanged != null)
        DropletPopupMenuButton<double>(
          tooltip: 'Playback speed',
          onSelected: onSpeedChanged,
          itemBuilder: (_) => [
            for (final rate in [.5, 1.0, 1.5, 2.0])
              DropletPopupMenuItem(value: rate, child: Text('$rate×')),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Speed'),
              const SizedBox(width: 4),
              const DropletSymbol(DropletGlyph.down, size: 14),
            ],
          ),
        ),
    ],
  );
}
