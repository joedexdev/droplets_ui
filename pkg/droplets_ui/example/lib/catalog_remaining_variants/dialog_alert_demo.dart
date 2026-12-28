import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-dialog-alert: typed, non-barrier-dismissible confirmation.
class DialogAlertDemo extends StatefulWidget {
  const DialogAlertDemo({super.key});
  @override
  State<DialogAlertDemo> createState() => _DialogAlertDemoState();
}

class _DialogAlertDemoState extends State<DialogAlertDemo> {
  bool _emptied = false, _suppress = false, _skip = false;

  Future<void> _empty(BuildContext routeContext) async {
    if (_skip) {
      setState(() => _emptied = true);
      return;
    }
    var suppress = _suppress;
    final result = await showDropletDialog<bool>(
      context: routeContext,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => DropletAlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          icon: const DropletSymbol(DropletGlyph.trash),
          title: const Text('Empty the trash?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Three boards will be deleted for good. You can’t undo this.',
              ),
              Row(
                children: [
                  DropletCheckbox(
                    value: suppress,
                    semanticLabel: 'Don’t ask again',
                    onChanged: (value) =>
                        setDialogState(() => suppress = value ?? false),
                  ),
                  const Flexible(child: Text('Don’t ask again')),
                ],
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: DropletDialogAction(
                    role: DropletDialogActionRole.quiet,
                    autofocus: true,
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropletDialogAction(
                    role: DropletDialogActionRole.destructive,
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Empty Trash'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _suppress = suppress;
      if (result == true) {
        _emptied = true;
        _skip = suppress;
      }
    });
  }

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    // Source demo's 22rem grid composition (glass-dialog-alert.tsx:43).
    height: 22 * 16,
    child: Builder(
      builder: (routeContext) => DropletButton.icon(
        style: const DropletButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 48)),
        ),
        onPressed: _emptied
            ? () => setState(() => _emptied = false)
            : () => _empty(routeContext),
        icon: DropletSymbol(
          _emptied ? DropletGlyph.restore : DropletGlyph.trash,
        ),
        label: Text(_emptied ? 'Put them back' : 'Empty Trash'),
      ),
    ),
  );
}
