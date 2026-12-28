import 'package:flutter/services.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-dialog-basic: rename with a selected field and typed result.
class DialogBasicDemo extends StatefulWidget {
  const DialogBasicDemo({super.key});
  @override
  State<DialogBasicDemo> createState() => _DialogBasicDemoState();
}

class _DialogBasicDemoState extends State<DialogBasicDemo> {
  String _name = 'Spring launch';
  Future<void> _rename(BuildContext routeContext) async {
    final result = await showDropletDialog<String>(
      context: routeContext,
      builder: (context) => _RenameDialog(name: _name),
    );
    if (mounted && result != null) setState(() => _name = result);
  }

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    // Source demo's 22rem grid composition (glass-dialog-basic.tsx:25).
    height: 22 * 16,
    child: Builder(
      builder: (routeContext) => DropletButton.icon(
        style: const DropletButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 48)),
        ),
        onPressed: () => _rename(routeContext),
        icon: const DropletSymbol(DropletGlyph.edit),
        label: Text(_name),
      ),
    ),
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
  Widget build(BuildContext context) {
    final onSurface = DropletPalette.of(context).onSurface;
    return DropletAlertDialog(
      scrollable: true,
      contentPadding: const EdgeInsets.fromLTRB(15, 0, 15, 26),
      constraints: const BoxConstraints.tightFor(width: 448),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      title: const Text('Rename Board'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 7),
            child: Text('Everyone on the team will see the new name.'),
          ),
          const SizedBox(height: 16),
          DropletTextField(
            controller: _controller,
            clearable: false,
            material: DropletMaterial.solid(onSurface.withValues(alpha: .08)),
            autofocus: true,
            textInputAction: TextInputAction.done,
            style: TextStyle(fontSize: 15, color: onSurface),
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              if (_invalid) setState(() => _invalid = false);
            },
            decoration: DropletInputDecoration(
              hintText: 'Board name',
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              errorText: _invalid ? 'Enter a name' : null,
            ),
          ),
        ],
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: DropletDialogAction(
                role: DropletDialogActionRole.quiet,
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropletDialogAction(
                role: DropletDialogActionRole.solid,
                onPressed: _save,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
