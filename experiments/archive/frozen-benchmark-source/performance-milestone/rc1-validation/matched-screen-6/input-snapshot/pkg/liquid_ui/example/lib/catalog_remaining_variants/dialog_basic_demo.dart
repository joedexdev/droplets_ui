import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-dialog-basic: rename with a selected field and typed result.
class DialogBasicDemo extends StatefulWidget {
  const DialogBasicDemo({super.key});
  @override
  State<DialogBasicDemo> createState() => _DialogBasicDemoState();
}

class _DialogBasicDemoState extends State<DialogBasicDemo> {
  String _name = 'Spring launch';
  Future<void> _rename() async {
    final result = await showLiquidDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(name: _name),
    );
    if (mounted && result != null) setState(() => _name = result);
  }

  @override
  Widget build(BuildContext context) => LiquidButton.icon(
    onPressed: _rename,
    icon: const Icon(Icons.edit_outlined),
    label: Text(_name),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});
  final String name;
  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.name,
      selection: TextSelection(baseOffset: 0, extentOffset: widget.name.length),
    ),
  );
  bool _invalid = false;

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LiquidAlertDialog(
    title: const Text('Rename Board'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Everyone on the team will see the new name.'),
        const SizedBox(height: 12),
        LiquidTextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          onChanged: (_) {
            if (_invalid) setState(() => _invalid = false);
          },
          decoration: InputDecoration(
            labelText: 'Board name',
            errorText: _invalid ? 'Enter a name' : null,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
