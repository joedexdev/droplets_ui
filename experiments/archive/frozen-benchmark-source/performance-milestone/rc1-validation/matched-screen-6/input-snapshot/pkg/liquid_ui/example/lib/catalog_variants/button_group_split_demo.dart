import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-group-split. Shared native action bodies,
/// a noninteractive text item and separators. No inter-body merging.
class ButtonGroupSplitDemo extends StatefulWidget {
  const ButtonGroupSplitDemo({super.key});

  @override
  State<ButtonGroupSplitDemo> createState() => _ButtonGroupSplitDemoState();
}

class _ButtonGroupSplitDemoState extends State<ButtonGroupSplitDemo> {
  bool _following = false;
  bool _notify = true;
  double _height = 48;
  String _buffer = '';
  String _sample = 'Sample';
  String _last = 'No edit yet';

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidButtonGroup(
        semanticLabel: 'Follow options',
        children: [
          LiquidButtonGroupItem(
            onPressed: () => setState(() => _following = !_following),
            child: Text(_following ? 'Following' : 'Follow'),
          ),
          const LiquidButtonGroupSeparator(),
          LiquidButtonGroupItem(
            semanticLabel: _notify
                ? 'Mute notifications'
                : 'Enable notifications',
            onPressed: () => setState(() => _notify = !_notify),
            child: Icon(
              _notify ? Icons.notifications_active : Icons.notifications_off,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(_notify ? 'Notifications on' : 'Notifications off'),
      const SizedBox(height: 8),
      LiquidButtonGroup(
        semanticLabel: 'Sample branch',
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('main'),
          ),
          const LiquidButtonGroupSeparator(),
          LiquidButtonGroupItem(
            onPressed: () => setState(() {
              _buffer = 'main';
              _last = 'Branch in local buffer';
            }),
            child: const Text('Copy'),
          ),
        ],
      ),
      Wrap(
        spacing: 4,
        children: [
          for (final height in [40.0, 48.0, 56.0])
            ChoiceChip(
              label: Text('${height.round()}'),
              selected: _height == height,
              onSelected: (_) => setState(() => _height = height),
            ),
        ],
      ),
      LiquidButtonGroup(
        semanticLabel: 'Local editor',
        children: [
          for (final action in ['Cut', 'Copy', 'Paste'])
            LiquidButtonGroupItem(
              style: ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size(48, _height)),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
              onPressed: (action == 'Paste' ? _buffer.isEmpty : _sample.isEmpty)
                  ? null
                  : () => setState(() {
                      if (action == 'Paste') {
                        _sample = _buffer;
                      } else {
                        _buffer = _sample;
                        if (action == 'Cut') _sample = '';
                      }
                      _last = '$action in local editor';
                    }),
              child: Text(action),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text('Text: ${_sample.isEmpty ? '(empty)' : _sample}'),
      Semantics(liveRegion: true, child: Text(_last)),
      const Text(
        'Local buffer, not system clipboard. Sizes are minimum heights.',
      ),
    ],
  );
}
