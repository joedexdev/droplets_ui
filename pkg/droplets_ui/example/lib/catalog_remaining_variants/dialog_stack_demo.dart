import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-dialog-stack: three vertically arranged typed answers.
class DialogStackDemo extends StatefulWidget {
  const DialogStackDemo({super.key});
  @override
  State<DialogStackDemo> createState() => _DialogStackDemoState();
}

enum _Answer { save, discard }

class _DialogStackDemoState extends State<DialogStackDemo> {
  _Answer? _answer;

  Future<void> _ask(BuildContext routeContext) async {
    final answer = await showDropletDialog<_Answer>(
      context: routeContext,
      barrierDismissible: false,
      builder: (context) => DropletAlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        title: const Text('Save the changes to “Spring launch”?'),
        content: const Text('If you don’t, they will be lost.'),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropletDialogAction(
                role: DropletDialogActionRole.solid,
                onPressed: () => Navigator.pop(context, _Answer.save),
                child: const Text('Save'),
              ),
              const SizedBox(height: 10),
              DropletDialogAction(
                role: DropletDialogActionRole.destructive,
                onPressed: () => Navigator.pop(context, _Answer.discard),
                child: const Text('Don’t Save'),
              ),
              const SizedBox(height: 10),
              DropletDialogAction(
                role: DropletDialogActionRole.quiet,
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
  Widget build(BuildContext context) => ReferenceButtonStage(
    // Source demo's 22rem grid composition (glass-dialog-stack.tsx:34).
    height: 22 * 16,
    child: Builder(
      builder: (routeContext) => DropletButton.icon(
        style: const DropletButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 48)),
        ),
        onPressed: _answer == null
            ? () => _ask(routeContext)
            : () => setState(() => _answer = null),
        icon: DropletSymbol(
          _answer == null ? DropletGlyph.close : DropletGlyph.edit,
        ),
        label: Text(switch (_answer) {
          _Answer.save => 'Saved and closed',
          _Answer.discard => 'Closed without saving',
          null => 'Close Draft',
        }),
      ),
    ),
  );
}
