import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_control_action.dart';

/// Selection handles and a localized menu for Widgets-only editors.
/// Flutter's editor provides the enabled operations and owns the clipboard.
class DropletSelectionControls extends TextSelectionControls
    with TextSelectionHandleControls {
  static final instance = DropletSelectionControls._();
  DropletSelectionControls._();

  @override
  Size getHandleSize(double textLineHeight) => const Size.square(18);

  @override
  Offset getHandleAnchor(TextSelectionHandleType type, double textLineHeight) =>
      const Offset(9, 0);

  @override
  Widget buildHandle(
    BuildContext context,
    TextSelectionHandleType type,
    double textLineHeight, [
    VoidCallback? onTap,
  ]) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: const SizedBox.square(
      dimension: 18,
      child: Center(
        child: SizedBox.square(
          dimension: 13,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xff3291ff),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ),
  );

  /// Pass to [EditableText.contextMenuBuilder] with [instance] as the
  /// selection controls. Respect the platform's available operations.
  static Widget menu(BuildContext context, EditableTextState editor) {
    final strings = WidgetsLocalizations.of(context);
    String? label(ContextMenuButtonItem item) =>
        item.label ??
        switch (item.kind) {
          ContextMenuButtonKind.cut => strings.cutButtonLabel,
          ContextMenuButtonKind.copy => strings.copyButtonLabel,
          ContextMenuButtonKind.paste => strings.pasteButtonLabel,
          ContextMenuButtonKind.selectAll => strings.selectAllButtonLabel,
          ContextMenuButtonKind.lookUp => strings.lookUpButtonLabel,
          ContextMenuButtonKind.searchWeb => strings.searchWebButtonLabel,
          ContextMenuButtonKind.share => strings.shareButtonLabel,
          ContextMenuButtonKind.delete => 'Delete',
          ContextMenuButtonKind.liveTextInput => 'Scan text',
          ContextMenuButtonKind.translate => 'Translate',
          _ => null,
        };
    final anchors = editor.contextMenuAnchors;
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final items = [
      for (final item in editor.contextMenuButtonItems)
        if (label(item) case final text?)
          DropletControlAction(
            onPressed: item.onPressed,
            minHeight: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: const StadiumBorder(),
            child: Text(text, style: const TextStyle(fontSize: 14)),
          ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return TextFieldTapRegion(
      groupId: editor.widget.groupId,
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: anchors.primaryAnchor - const Offset(0, 8),
          anchorBelow:
              (anchors.secondaryAnchor ?? anchors.primaryAnchor) +
              const Offset(0, 20),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: dark ? const Color(0xff212124) : const Color(0xffffffff),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: dark ? const Color(0x48ffffff) : const Color(0x30000000),
            ),
          ),
          child: Wrap(children: items),
        ),
      ),
    );
  }
}
