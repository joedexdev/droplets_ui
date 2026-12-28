part of 'droplet_search_bar.dart';

// Keep both search variants on one editor and one selection gesture policy.
class _SearchEditor extends StatefulWidget {
  const _SearchEditor({
    super.key,
    required this.owner,
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.hintStyle,
    required this.groupId,
    this.onSubmitted,
  });
  final DropletSearchBar owner;
  final TextEditingController controller;
  final FocusNode focusNode;
  final TextStyle style, hintStyle;
  final Object groupId;
  final ValueChanged<String>? onSubmitted;
  @override
  State<_SearchEditor> createState() => _SearchEditorState();
}

class _SearchGestures extends TextSelectionGestureDetectorBuilder {
  _SearchGestures(this.state) : super(delegate: state);
  final _SearchEditorState state;
  @override
  void onUserTap() => state.widget.owner.onTap?.call();
}

class _SearchEditorState extends State<_SearchEditor>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => widget.owner.enabled;
  late final _gestures = _SearchGestures(this);
  bool _handles = false;

  void _selectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    final show =
        _gestures.shouldShowSelectionHandles &&
        cause != SelectionChangedCause.keyboard &&
        cause != null &&
        !selection.isCollapsed;
    if (show != _handles) setState(() => _handles = show);
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.owner;
    final hint = owner.hintText;
    final layered = owner._layered != null;
    return Semantics(
      enabled: owner.enabled,
      hint: layered ? null : hint,
      child: ExcludeFocus(
        excluding: !owner.enabled,
        child: IgnorePointer(
          ignoring: !owner.enabled,
          child: _gestures.buildGestureDetector(
            behavior: HitTestBehavior.opaque,
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                if (hint != null)
                  ValueListenableBuilder(
                    valueListenable: widget.controller,
                    child: ExcludeSemantics(
                      child: Text(
                        hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: widget.hintStyle,
                      ),
                    ),
                    builder: (_, value, child) =>
                        value.text.isEmpty ? child! : const SizedBox.shrink(),
                  ),
                EditableText(
                  key: editableTextKey,
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  groupId: widget.groupId,
                  style: widget.style,
                  cursorColor: const Color(0xff3291ff),
                  backgroundCursorColor: const Color(0xff86868b),
                  selectionColor: const Color(0x553291ff),
                  rendererIgnoresPointer: true,
                  selectionControls: DropletSelectionControls.instance,
                  contextMenuBuilder: DropletSelectionControls.menu,
                  showSelectionHandles: _handles,
                  onSelectionChanged: _selectionChanged,
                  readOnly: !owner.enabled || owner.readOnly,
                  autofocus: owner.enabled && owner.autoFocus,
                  enableInteractiveSelection: owner.enabled,
                  onTapOutside: owner.onTapOutside,
                  onChanged: owner.onChanged,
                  onSubmitted: widget.onSubmitted,
                  keyboardType: owner.keyboardType,
                  textCapitalization:
                      owner.textCapitalization ?? TextCapitalization.none,
                  textInputAction: owner.textInputAction,
                  scrollPadding: owner.scrollPadding,
                  autocorrect: !layered,
                  enableSuggestions: !layered,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlainSearch extends StatefulWidget {
  const _PlainSearch({required this.owner});
  final DropletSearchBar owner;
  @override
  State<_PlainSearch> createState() => _PlainSearchState();
}

class _PlainSearchState extends State<_PlainSearch> {
  TextEditingController? _ownedEditor;
  FocusNode? _ownedFocus;
  bool _hover = false, _pressed = false;

  @override
  void didUpdateWidget(_PlainSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.owner.controller;
    if (previous != null && widget.owner.controller == null) {
      (_ownedEditor ??= TextEditingController()).value = previous.value;
    }
    if (!widget.owner.enabled) _pressed = _hover = false;
  }

  @override
  void dispose() {
    _ownedEditor?.dispose();
    _ownedFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.owner;
    final editor =
        owner.controller ?? (_ownedEditor ??= TextEditingController());
    final focus = owner.focusNode ?? (_ownedFocus ??= FocusNode());
    final colors = _searchColors(context);
    return ConstrainedBox(
      constraints:
          owner.constraints ??
          const BoxConstraints(minHeight: 56, maxWidth: 800),
      child: TextFieldTapRegion(
        groupId: this,
        child: IgnorePointer(
          ignoring: !owner.enabled,
          child: ExcludeFocus(
            excluding: !owner.enabled,
            child: MouseRegion(
              cursor: SystemMouseCursors.text,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: Listener(
                onPointerDown: (_) => setState(() => _pressed = true),
                onPointerCancel: (_) => setState(() => _pressed = false),
                onPointerUp: (_) => setState(() => _pressed = false),
                child: ListenableBuilder(
                  listenable: focus,
                  builder: (context, _) {
                    final states = <WidgetState>{
                      if (!owner.enabled) WidgetState.disabled,
                      if (_hover) WidgetState.hovered,
                      if (_pressed) WidgetState.pressed,
                      if (focus.hasFocus) WidgetState.focused,
                    };
                    final text = DefaultTextStyle.of(context).style
                        .copyWith(
                          fontSize: 16,
                          color: owner.enabled
                              ? colors.onSurface
                              : colors.onSurface.withValues(alpha: .38),
                        )
                        .merge(owner.textStyle?.resolve(states));
                    final side = owner.side?.resolve(states);
                    return DecoratedBox(
                      decoration: ShapeDecoration(
                        color: owner.overlayColor?.resolve(states),
                        shape: side == null
                            ? owner.shape
                            : owner.shape.copyWith(side: side),
                      ),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: () {
                          focus.requestFocus();
                          owner.onTap?.call();
                        },
                        child: Padding(
                          padding:
                              owner.padding?.resolve(states) ??
                              const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              if (owner.leading != null) ...[
                                owner.leading!,
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: _SearchEditor(
                                  owner: owner,
                                  controller: editor,
                                  focusNode: focus,
                                  groupId: this,
                                  style: text,
                                  hintStyle: text
                                      .copyWith(color: colors.onSurfaceVariant)
                                      .merge(owner.hintStyle?.resolve(states)),
                                  onSubmitted: owner.onSubmitted,
                                ),
                              ),
                              ...?owner.trailing,
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

({Color onSurface, Color onSurfaceVariant, Color surface}) _searchColors(
  BuildContext context,
) => DropletTheme.brightnessOf(context) == Brightness.dark
    ? const (
        onSurface: Color(0xfff4f4f5),
        onSurfaceVariant: Color(0xff8e8f98),
        surface: Color(0xff0d0e10),
      )
    : const (
        onSurface: Color(0xff0b0b0c),
        onSurfaceVariant: Color(0xff66666e),
        surface: Color(0xffffffff),
      );
