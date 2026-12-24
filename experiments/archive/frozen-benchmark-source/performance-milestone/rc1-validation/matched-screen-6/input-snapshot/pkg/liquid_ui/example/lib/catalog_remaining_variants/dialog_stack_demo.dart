import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-dialog-stack: three vertically arranged typed answers.
class DialogStackDemo extends StatefulWidget {
  const DialogStackDemo({super.key});
  @override
  State<DialogStackDemo> createState() => _DialogStackDemoState();
}

enum _Answer { save, discard }

class _DialogStackDemoState extends State<DialogStackDemo> {
  _Answer? _answer;

  Future<void> _ask() async {
    final answer = await showLiquidDialog<_Answer>(
      context: context,
      barrierDismissible: false,
      builder: (context) => LiquidAlertDialog(
        title: const Text('Save the changes to “Spring launch”?'),
        content: const Text('If you don’t, they will be lost.'),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: () => Navigator.pop(context, _Answer.save),
                child: const Text('Save'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, _Answer.discard),
                child: const Text('Don’t Save'),
              ),
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ),
    );
    if (mounted && answer != null) setState(() => _answer = answer);
  }

  @override
  Widget build(BuildContext context) => LiquidButton.icon(
    onPressed: _answer == null ? _ask : () => setState(() => _answer = null),
    icon: Icon(_answer == null ? Icons.close : Icons.edit_note),
    label: Text(switch (_answer) {
      _Answer.save => 'Saved and closed',
      _Answer.discard => 'Closed without saving',
      null => 'Close Draft',
    }),
  );
}
