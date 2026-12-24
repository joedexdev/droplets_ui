import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-dialog-alert: typed, non-barrier-dismissible confirmation.
class DialogAlertDemo extends StatefulWidget {
  const DialogAlertDemo({super.key});
  @override
  State<DialogAlertDemo> createState() => _DialogAlertDemoState();
}

class _DialogAlertDemoState extends State<DialogAlertDemo> {
  bool _emptied = false, _suppress = false, _skip = false;

  Future<void> _empty() async {
    if (_skip) {
      setState(() => _emptied = true);
      return;
    }
    var suppress = _suppress;
    final result = await showLiquidDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => LiquidAlertDialog(
          icon: const Icon(Icons.delete_outline),
          title: const Text('Empty the trash?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Three boards will be deleted for good. You can’t undo this.',
              ),
              Row(
                children: [
                  LiquidCheckbox(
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
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Empty Trash'),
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
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidButton.icon(
        onPressed: _emptied ? () => setState(() => _emptied = false) : _empty,
        icon: Icon(_emptied ? Icons.restore : Icons.delete_outline),
        label: Text(_emptied ? 'Put them back' : 'Empty Trash'),
      ),
      const Text('Simulated boards; native alert route.'),
    ],
  );
}
