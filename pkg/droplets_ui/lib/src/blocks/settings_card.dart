import 'package:flutter/widgets.dart';

import '../controls/droplet_action_button.dart';
import '../controls/droplet_async_action.dart';
import '../controls/droplet_glyph.dart';
import '../controls/droplet_popup_menu_button.dart';
import '../controls/droplet_slider.dart';
import '../foundation/droplet_card.dart';

/// An editable, normalized level. Change the key to load a different draft.
class DropletSettingsCard extends StatefulWidget {
  const DropletSettingsCard({
    super.key,
    required this.onSave,
    this.initialValue = .5,
    this.title = 'Brightness',
    this.onStarted,
    this.onCompleted,
    this.onError,
  }) : assert(initialValue >= 0 && initialValue <= 1);

  final String title;
  final double initialValue;
  final Future<void> Function(double value) onSave;
  final VoidCallback? onStarted, onCompleted;
  final void Function(Object error, StackTrace stackTrace)? onError;

  @override
  State<DropletSettingsCard> createState() => _SettingsCardState();
}

class _SettingsCardState extends State<DropletSettingsCard> {
  final _action = DropletActionController();
  late double _draft = widget.initialValue;

  void _edit(double value) {
    if (_action.value.isRunning || value == _draft) return;
    _action.reset();
    setState(() => _draft = value);
  }

  @override
  void dispose() {
    _action.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 360),
    child: DropletCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder(
              valueListenable: _action,
              builder: (context, state, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      DropletPopupMenuButton<double>(
                        enabled: !state.isRunning,
                        tooltip: 'Choose a preset',
                        onSelected: _edit,
                        itemBuilder: (_) => [
                          for (final level in [.25, .5, .75, 1.0])
                            DropletPopupMenuItem(
                              value: level,
                              child: Text('${(100 * level).round()}%'),
                            ),
                        ],
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${(100 * _draft).round()}%'),
                            const SizedBox(width: 4),
                            const DropletSymbol(DropletGlyph.down, size: 14),
                          ],
                        ),
                      ),
                    ],
                  ),
                  DropletSlider(
                    value: _draft,
                    onChanged: state.isRunning ? null : _edit,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            DropletActionButton(
              controller: _action,
              onPressed: () => widget.onSave(_draft),
              onStarted: widget.onStarted,
              onCompleted: widget.onCompleted,
              onError: widget.onError,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ),
  );
}
