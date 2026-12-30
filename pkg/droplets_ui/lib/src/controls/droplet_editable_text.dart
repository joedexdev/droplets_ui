import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import 'droplet_input_shell.dart';

/// Glass and clear action around a caller-configured Flutter [EditableText].
/// The caller retains its controller, focus node, selection controls, input
/// formatters and submission policy. The clear action calls its onChanged once.
class DropletEditableText extends StatelessWidget {
  const DropletEditableText({
    super.key,
    required this.editor,
    this.leading,
    this.hint,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    this.shape = const StadiumBorder(),
    this.clearable = true,
    this.clearLabel = 'Clear',
    this.invalid = false,
    this.rejections,
    this.source,
    this.material,
  });

  final EditableText editor;
  final Widget? leading, hint;
  final EdgeInsetsGeometry padding;
  final ShapeBorder shape;
  final bool clearable, invalid;
  final String clearLabel;
  final Listenable? rejections;
  final DropletImageSource? source;
  final DropletMaterial? material;

  @override
  Widget build(BuildContext context) => DropletInputShell(
    editor: editor,
    material: material,
    shape: shape,
    clearable: clearable,
    clearLabel: clearLabel,
    enabled: true,
    readOnly: editor.readOnly,
    onClear: () => editor.onChanged?.call(''),
    invalid: invalid,
    rejections: rejections,
    source: source,
    // Match Flutter TextField / DropletTextField: RenderEditable leaves
    // isEnabled unset (Tristate.none), which Flutter Web maps to disabled.
    child: Semantics(
      enabled: true,
      child: TextFieldTapRegion(
        groupId: editor.groupId,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onTap: editor.focusNode.requestFocus,
          child: Padding(
            padding: padding,
            child: Row(
              children: [
                ?leading,
                Expanded(
                  child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      if (hint != null)
                        ValueListenableBuilder(
                          valueListenable: editor.controller,
                          child: IgnorePointer(child: hint),
                          builder: (_, value, child) => value.text.isEmpty
                              ? child!
                              : const SizedBox.shrink(),
                        ),
                      editor,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
