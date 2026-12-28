import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import 'droplet_input_decoration.dart';
import 'droplet_input_shell.dart';
import 'droplet_input_feedback.dart';
import 'droplet_selection.dart';
import '../theme/droplet_theme.dart';

/// Glass-backed native text editing. Controllers, selection, IME, focus,
/// input formatters and submission use the Flutter EditableText.
class DropletTextField extends StatefulWidget {
  const DropletTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration = const DropletInputDecoration(),
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.readOnly = false,
    this.enabled,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.inputFormatters,
    this.style,
    this.enableInteractiveSelection,
    this.material,
    this.shape = const StadiumBorder(),
    this.clearable = true,
    this.clearLabel = 'Clear',
    this.source,
    this.rejections,
    this.validationError,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final DropletInputDecoration? decoration;
  final ValueChanged<String>? onChanged, onSubmitted;
  final VoidCallback? onEditingComplete;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText, readOnly, autofocus;
  final bool? enabled, enableInteractiveSelection;
  final int? maxLines, minLines, maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;
  final DropletMaterial? material;
  final ShapeBorder shape;
  final bool clearable;
  final String clearLabel;

  /// Optional source mapped to the full editor body (excluding helper/error
  /// and counter rows). A surrounding DropletScene supplies it otherwise.
  final DropletImageSource? source;

  /// Optional trigger notified on repeated invalid submits to replay the
  /// horizontal shake and floating error pill animation.
  final Listenable? rejections;

  /// The current form error, which takes precedence over decoration feedback.
  final String? validationError;

  @override
  State<DropletTextField> createState() => _FieldState();
}

class _FieldGestures extends TextSelectionGestureDetectorBuilder {
  _FieldGestures(_FieldState state) : super(delegate: state);
}

class _FieldState extends State<DropletTextField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  bool get _enabled => widget.enabled ?? widget.decoration?.enabled ?? true;
  @override
  bool get selectionEnabled =>
      _enabled &&
      (widget.enableInteractiveSelection ??
          !(widget.readOnly && widget.obscureText));
  late final _gestures = _FieldGestures(this);
  TextEditingController? _local;
  FocusNode? _focus;
  TextEditingController get _controller =>
      widget.controller ?? (_local ??= TextEditingController());
  FocusNode get _node => widget.focusNode ?? (_focus ??= FocusNode());
  bool _handles = false;

  @override
  void didUpdateWidget(DropletTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _local?.dispose();
      _local = widget.controller == null
          ? TextEditingController.fromValue(oldWidget.controller!.value)
          : null;
    }
    if (widget.focusNode != null && oldWidget.focusNode == null) {
      _focus?.dispose();
      _focus = null;
    }
  }

  @override
  void dispose() {
    _local?.dispose();
    _focus?.dispose();
    super.dispose();
  }

  void _selection(TextSelection value, SelectionChangedCause? cause) {
    final show =
        selectionEnabled &&
        _gestures.shouldShowSelectionHandles &&
        cause != null &&
        cause != SelectionChangedCause.keyboard &&
        !value.isCollapsed;
    if (_handles != show) setState(() => _handles = show);
  }

  @override
  Widget build(BuildContext context) {
    final d =
        widget.decoration ??
        const DropletInputDecoration(padding: EdgeInsets.zero);
    final palette = DropletPalette.of(context);
    final muted = palette.onSurface.withValues(alpha: _enabled ? .62 : .38);
    final style = TextStyle(
      fontSize: 16,
      color: _enabled ? palette.onSurface : muted,
    ).merge(widget.style);
    final length = widget.maxLength;
    final editor = EditableText(
      key: editableTextKey,
      controller: _controller,
      focusNode: _node,
      style: style,
      cursorColor: palette.primary,
      backgroundCursorColor: muted,
      selectionColor: palette.primary.withValues(alpha: .28),
      rendererIgnoresPointer: true,
      selectionControls: selectionEnabled
          ? DropletSelectionControls.instance
          : null,
      contextMenuBuilder: selectionEnabled
          ? DropletSelectionControls.menu
          : null,
      enableInteractiveSelection: selectionEnabled,
      showSelectionHandles: selectionEnabled && _handles,
      onSelectionChanged: _selection,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      onEditingComplete: widget.onEditingComplete,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      obscureText: widget.obscureText,
      readOnly: widget.readOnly || !_enabled,
      autofocus: widget.autofocus && _enabled,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      inputFormatters: [
        ...?widget.inputFormatters,
        if (length != null && length > 0)
          LengthLimitingTextInputFormatter(length),
      ],
    );
    final error = widget.validationError ?? d.errorText;
    final invalid = error != null || d.error != null;
    final caption = TextStyle(
      fontSize: 12,
      color: invalid ? palette.error : muted,
    );
    final hint =
        d.hint ??
        (d.hintText == null
            ? null
            : Text(
                d.hintText!,
                style: style.copyWith(color: muted).merge(d.hintStyle),
                maxLines: d.hintMaxLines ?? widget.maxLines,
                overflow: TextOverflow.ellipsis,
              ));
    final label =
        d.label ??
        (d.labelText == null
            ? null
            : Text(d.labelText!, style: caption.merge(d.labelStyle)));
    final body = DropletInputShell(
      editor: editor,
      material: widget.material,
      shape: widget.shape,
      clearable: widget.clearable,
      clearLabel: widget.clearLabel,
      source: widget.source,
      enabled: _enabled,
      readOnly: widget.readOnly,
      invalid: invalid,
      rejections: widget.rejections,
      onClear: () => widget.onChanged?.call(''),
      child: Semantics(
        enabled: _enabled,
        hint: d.labelText != null || d.label != null ? d.hintText : null,
        child: ExcludeFocus(
          excluding: !_enabled,
          child: IgnorePointer(
            ignoring: !_enabled,
            child: TextFieldTapRegion(
              groupId: editor.groupId,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => editableTextKey.currentState?.requestKeyboard(),
                child: DefaultTextStyle(
                  style: style,
                  child: Padding(
                    padding: d.padding,
                    child: Row(
                      children: [
                        if (d.leading != null) ...[
                          d.leading!,
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ?label,
                              Row(
                                children: [
                                  ?d.prefix,
                                  if (d.prefixText != null) Text(d.prefixText!),
                                  Expanded(
                                    child: _gestures.buildGestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      child: Stack(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        children: [
                                          if (hint != null)
                                            ValueListenableBuilder(
                                              valueListenable: _controller,
                                              child: ExcludeSemantics(
                                                child: hint,
                                              ),
                                              builder: (_, value, child) =>
                                                  value.text.isEmpty
                                                  ? child!
                                                  : const SizedBox.shrink(),
                                            ),
                                          // Expose a name on the editable node itself, not solely a
                                          // hint on an ancestor alongside other row actions. Flutter
                                          // web maps that name to the browser textbox.
                                          Semantics(
                                            label:
                                                d.labelText ??
                                                (d.label == null
                                                    ? d.hintText
                                                    : null),
                                            child: editor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  ?d.suffix,
                                  if (d.suffixText != null) Text(d.suffixText!),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (d.trailing != null) ...[
                          const SizedBox(width: 8),
                          d.trailing!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final support = error != null
        ? DropletInputErrorPill(
            error,
            rejections: widget.rejections,
            style: d.errorStyle,
            maxLines: d.errorMaxLines,
          )
        : d.error ??
              d.helper ??
              (d.helperText == null
                  ? null
                  : Text(
                      d.helperText!,
                      style: caption.merge(d.helperStyle),
                      maxLines: d.helperMaxLines,
                    ));
    final counter =
        d.counter ??
        (d.counterText != null
            ? (d.counterText!.isEmpty
                  ? null
                  : Text(d.counterText!, style: caption.merge(d.counterStyle)))
            : length == null
            ? null
            : ValueListenableBuilder(
                valueListenable: _controller,
                builder: (_, value, _) => Text(
                  length < 0
                      ? value.text.characters.length.toString()
                      : '${value.text.characters.length}/$length',
                  style: caption.merge(d.counterStyle),
                ),
              ));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        body,
        if (support != null || counter != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: support ?? const SizedBox.shrink()),
                ?counter,
              ],
            ),
          ),
      ],
    );
  }
}
