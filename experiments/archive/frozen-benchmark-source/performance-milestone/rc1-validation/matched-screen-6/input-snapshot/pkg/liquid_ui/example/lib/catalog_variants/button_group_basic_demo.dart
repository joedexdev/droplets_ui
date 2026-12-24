import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-group-basic. Real shared group, reveal
/// labels and native popup actions; independent bodies do not merge.
class ButtonGroupBasicDemo extends StatefulWidget {
  const ButtonGroupBasicDemo({super.key});

  @override
  State<ButtonGroupBasicDemo> createState() => _ButtonGroupBasicDemoState();
}

class _ButtonGroupBasicDemoState extends State<ButtonGroupBasicDemo> {
  String _last = 'Choose a message action';

  void _choose(String action) => setState(() => _last = action);

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          LiquidButtonGroup(
            semanticLabel: 'Back action',
            children: [
              LiquidButtonGroupItem(
                onPressed: () => _choose('Back'),
                reveal: 'Back',
                child: const Icon(Icons.arrow_back),
              ),
            ],
          ),
          LiquidButtonGroup(
            semanticLabel: 'Message actions',
            children: [
              LiquidButtonGroupItem(
                onPressed: () => _choose('Archived'),
                semanticLabel: 'Archive',
                reveal: 'Archive',
                child: const Icon(Icons.archive_outlined),
              ),
              LiquidButtonGroupItem(
                onPressed: () => _choose('Reported'),
                semanticLabel: 'Report',
                reveal: 'Report',
                child: const Icon(Icons.flag_outlined),
              ),
            ],
          ),
          LiquidButtonGroup(
            semanticLabel: 'Snooze action',
            material: .clear,
            children: [
              LiquidButtonGroupItem(
                onPressed: () => _choose('Snoozed'),
                reveal: 'Snooze',
                child: const Icon(Icons.schedule),
              ),
            ],
          ),
          LiquidPopupMenuButton<String>(
            tooltip: 'More message actions',
            icon: const Icon(Icons.more_horiz),
            onSelected: _choose,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Marked read', child: Text('Mark as read')),
              PopupMenuItem(value: 'Label added', child: Text('Add label')),
              PopupMenuItem(value: 'Muted', child: Text('Mute thread')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'Deleted sample', child: Text('Delete')),
            ],
          ),
        ],
      ),
      const SizedBox(height: 12),
      Semantics(liveRegion: true, child: Text(_last)),
      const Text('Local sample actions; no message service.'),
    ],
  );
}
