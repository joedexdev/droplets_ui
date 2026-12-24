import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';
import 'liquid_action_target.dart';
import 'liquid_input_decoration.dart';
import 'liquid_raw_menu.dart';
import 'liquid_glyph.dart';

import '../foundation/liquid_anchored_unfold_geometry.dart';
import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import 'liquid_anchored_unfold.dart';
import 'liquid_popup_primitives.dart';

/// Native editable/select-only dropdown with an optical field backing.
/// Filtering, initial selection, text controller, keyboard navigation,
/// focus and menu dismissal use EditableText, Focus and RawMenuAnchor. A standard
/// select-only menu with a suitable captured overlay can stretch out on
/// a cohesive optical neck. Editable fields and caller-defined filtering,
/// search or menu styling keep the unmodified native panel.
class LiquidDropdownMenu<T> extends StatefulWidget {
  const LiquidDropdownMenu({
    super.key,
    required this.dropdownMenuEntries,
    this.enabled = true,
    this.width,
    this.menuHeight,
    this.leadingIcon,
    this.trailingIcon,
    this.showTrailingIcon = true,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.selectedTrailingIcon,
    this.enableFilter = false,
    this.enableSearch = true,
    this.selectOnly = false,
    this.keyboardType,
    this.textStyle,
    this.textAlign = TextAlign.start,
    this.inputDecorationTheme,
    this.menuStyle,
    this.controller,
    this.initialSelection,
    this.onSelected,
    this.focusNode,
    this.requestFocusOnTap,
    this.expandedInsets,
    this.filterCallback,
    this.searchCallback,
    this.alignmentOffset,
    this.inputFormatters,
    this.closeBehavior = LiquidDropdownMenuCloseBehavior.all,
    this.maxLines = 1,
    this.textInputAction,
    this.restorationId,
    this.menuController,
    this.material,
    this.shape = const StadiumBorder(),
    this.source,
  });

  final List<LiquidDropdownMenuEntry<T>> dropdownMenuEntries;
  final bool enabled, showTrailingIcon, enableFilter, enableSearch, selectOnly;
  final double? width, menuHeight;
  final Widget? leadingIcon, trailingIcon, label, selectedTrailingIcon;
  final String? hintText, helperText, errorText, restorationId;
  final TextInputType? keyboardType;
  final TextStyle? textStyle;
  final TextAlign textAlign;
  final LiquidInputDecoration? inputDecorationTheme;
  final LiquidMenuStyle? menuStyle;
  final TextEditingController? controller;
  final T? initialSelection;
  final ValueChanged<T?>? onSelected;
  final FocusNode? focusNode;
  final bool? requestFocusOnTap;
  final EdgeInsetsGeometry? expandedInsets;
  final LiquidDropdownFilter<T>? filterCallback;
  final LiquidDropdownSearch<T>? searchCallback;
  final Offset? alignmentOffset;
  final List<TextInputFormatter>? inputFormatters;
  final LiquidDropdownMenuCloseBehavior closeBehavior;
  final int maxLines;
  final TextInputAction? textInputAction;
  final MenuController? menuController;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  /// Optional captured image region mapped to the selected overlay.
  final LiquidImageSource? source;

  @override
  State<LiquidDropdownMenu<T>> createState() => _DropdownState<T>();
}

/// Typed Widgets dropdown row. No SDK design-system package is required.
class LiquidDropdownMenuEntry<T> {
  const LiquidDropdownMenuEntry({
    required this.value,
    required this.label,
    this.labelWidget,
    this.leadingIcon,
    this.trailingIcon,
    this.enabled = true,
    this.style,
  });
  final T value;
  final String label;
  final Widget? labelWidget, leadingIcon, trailingIcon;
  final bool enabled;
  final LiquidButtonStyle? style;
}

enum LiquidDropdownMenuCloseBehavior { all, self, none }

typedef LiquidDropdownFilter<T> = List<LiquidDropdownMenuEntry<T>> Function(
  List<LiquidDropdownMenuEntry<T>>,
  String,
);
typedef LiquidDropdownSearch<T> = int? Function(
  List<LiquidDropdownMenuEntry<T>>,
  String,
);

class _DropdownState<T> extends State<LiquidDropdownMenu<T>>
    with RestorationMixin {
  final _localMenu = MenuController();
  final _localFocus = FocusNode(debugLabel: 'Liquid dropdown');
  late final RestorableTextEditingController _localText;
  String _value = '';
  int? _active;
  final _activeKey = GlobalKey();
  bool _changing = false;
  Object? _widthInputs;
  double _measuredWidth = 0;
  MenuController get _menu => widget.menuController ?? _localMenu;
  FocusNode get _focus => widget.focusNode ?? _localFocus;
  TextEditingController get _text => widget.controller ?? _localText.value;
  @override
  String? get restorationId => widget.restorationId;
  String? _initial() => widget.dropdownMenuEntries
      .where((e) => e.value == widget.initialSelection)
      .firstOrNull
      ?.label;
  @override
  void initState() {
    super.initState();
    _localText = RestorableTextEditingController(text: _initial() ?? '');
    if (widget.controller case final c?) {
      if (_initial() case final t?) c.text = t;
      _value = c.text;
      c.addListener(_listen);
    }
  }

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_localText, 'text');
    if (widget.controller == null) {
      _value = _localText.value.text;
      _localText.value.removeListener(_listen);
      _localText.value.addListener(_listen);
    }
  }

  @override
  void didUpdateWidget(LiquidDropdownMenu<T> old) {
    super.didUpdateWidget(old);
    if (widget.controller != old.controller) {
      final previous = old.controller ?? _localText.value;
      previous.removeListener(_listen);
      if (widget.controller == null) _localText.value.value = previous.value;
      _value = _text.text;
      _text.addListener(_listen);
    }
    if (widget.initialSelection != old.initialSelection &&
        widget.initialSelection != null) {
      if (_initial() case final t?) _write(t);
    }
  }

  List<LiquidDropdownMenuEntry<T>> get _entries {
    if (!widget.enableFilter || !_menu.isOpen || _value.isEmpty) {
      return widget.dropdownMenuEntries;
    }
    return widget.filterCallback?.call(widget.dropdownMenuEntries, _value) ??
        widget.dropdownMenuEntries
            .where((e) => e.label.toLowerCase().contains(_value.toLowerCase()))
            .toList();
  }

  void _write(String value) {
    _value = value;
    _changing = true;
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _changing = false;
  }

  void _listen() {
    if (!mounted || _changing || _text.text == _value) return;
    setState(() {
      _value = _text.text;
      _active = _defaultActive(_entries);
    });
  }

  int? _defaultActive(List<LiquidDropdownMenuEntry<T>> entries) {
    if (!widget.enableSearch) return null;
    final i =
        widget.searchCallback?.call(entries, _value) ??
        (widget.searchCallback != null
            ? -1
            : entries.indexWhere(
                (e) =>
                    e.enabled &&
                    (_value.isEmpty ||
                        e.label.toLowerCase().contains(_value.toLowerCase())),
              ));
    return i >= 0 && i < entries.length && entries[i].enabled ? i : null;
  }

  void _scrollToActive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _activeKey.currentContext;
      if (context != null && context.mounted) {
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  void _choose(LiquidDropdownMenuEntry<T> entry) {
    if (!widget.enabled || !entry.enabled) return;
    _write(entry.label);
    switch (widget.closeBehavior) {
      case LiquidDropdownMenuCloseBehavior.all:
        LiquidRawMenu.closeTree(context, _menu);
      case LiquidDropdownMenuCloseBehavior.self:
        _menu.close();
      case LiquidDropdownMenuCloseBehavior.none:
        break;
    }
    setState(() {
      _active = _defaultActive(_entries);
    });
    widget.onSelected?.call(entry.value);
  }

  void _move(int d) {
    if (!widget.enabled) return;
    if (!_menu.isOpen) {
      _menu.open();
      return;
    }
    final entries = _entries;
    final n = entries.length;
    for (int step = 1; step <= n; step++) {
      final i = ((_active ?? (d > 0 ? -1 : 0)) + d * step) % n;
      if (entries[i].enabled) {
        setState(() => _active = i);
        _scrollToActive();
        break;
      }
    }
  }

  void _enter() {
    if (!_menu.isOpen) {
      _menu.open();
      return;
    }
    final entries = _entries, i = _active;
    if (i != null && i >= 0 && i < entries.length) {
      _choose(entries[i]);
    } else {
      _menu.close();
    }
  }

  void _toggle() {
    if (!widget.enabled) return;
    if (_menu.isOpen) {
      _menu.close();
    } else {
      _menu.open();
    }
  }

  Widget _field(
    BuildContext context,
    double width,
    LiquidNativeUnfoldHandle handle,
  ) {
    final p = LiquidPalette.of(context), dec = widget.inputDecorationTheme;
    final style =
        widget.textStyle ??
        TextStyle(
          color: p.onSurface,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        );
    final hint =
        dec?.hint ??
        Text(
          widget.hintText ?? dec?.hintText ?? '',
          style: dec?.hintStyle ?? style,
        );
    final label = widget.label ?? dec?.label;
    final trailing = widget.showTrailingIcon
        ? (_menu.isOpen ? widget.selectedTrailingIcon : null) ??
              widget.trailingIcon ??
              LiquidSymbol(
                LiquidGlyph.down,
                size: 18,
                color: p.onSurface.withValues(alpha: .6),
              )
        : null;
    Widget center;
    if (widget.selectOnly) {
      center = _value.isEmpty
          ? hint
          : Text(
              _value,
              style: style,
              textAlign: widget.textAlign,
              overflow: TextOverflow.ellipsis,
            );
    } else {
      center = Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          if (_value.isEmpty) IgnorePointer(child: hint),
          EditableText(
            controller: _text,
            focusNode: _focus,
            style: style,
            cursorColor: p.onSurface,
            backgroundCursorColor: p.outline,
            maxLines: widget.maxLines,
            textAlign: widget.textAlign,
            inputFormatters: widget.inputFormatters,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            readOnly: !widget.enabled,
            onChanged: (_) {
              if (widget.enabled && !_menu.isOpen) _menu.open();
            },
            onSubmitted: (_) => _enter(),
          ),
        ],
      );
    }
    final row = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: 48,
        minWidth: width,
        maxWidth: width,
      ),
      child: Padding(
        padding:
            dec?.padding ?? const EdgeInsetsDirectional.fromSTEB(20, 8, 14, 8),
        child: Row(
          children: [
            if (widget.leadingIcon != null) ...[
              widget.leadingIcon!,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [?label, center],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              if (widget.selectOnly)
                trailing
              else
                LiquidActionTarget(
                  onPressed: widget.enabled ? _toggle : null,
                  style: const LiquidButtonStyle(
                    minimumSize: WidgetStatePropertyAll(Size(32, 32)),
                  ),
                  child: trailing,
                ),
            ],
          ],
        ),
      ),
    );
    Widget trigger = widget.selectOnly
        ? Semantics(
            button: true,
            enabled: widget.enabled,
            expanded: _menu.isOpen,
            value: _value.isEmpty ? widget.hintText : _value,
            onExpand: widget.enabled && !_menu.isOpen ? _toggle : null,
            onCollapse: widget.enabled && _menu.isOpen ? _toggle : null,
            onTap: widget.enabled ? _toggle : null,
            child: FocusableActionDetector(
              enabled: widget.enabled,
              focusNode: _focus,
              mouseCursor: widget.enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.numpadEnter):
                    ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              },
              actions: {
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    _enter();
                    return null;
                  },
                ),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: !widget.enabled
                    ? null
                    : () {
                        if (widget.requestFocusOnTap ?? true) {
                          _focus.requestFocus();
                        }
                        _toggle();
                      },
                child: ExcludeSemantics(child: row),
              ),
            ),
          )
        : GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: !widget.enabled
                ? null
                : () {
                    if (widget.requestFocusOnTap ?? true) _focus.requestFocus();
                    if (!_menu.isOpen) _menu.open();
                  },
            child: row,
          );
    trigger = handle.trigger(
      child: trigger,
      shape: widget.shape,
      material: widget.material?.isSolid == true ? widget.material : null,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        if (_menu.isOpen) ...{
          const SingleActivator(LogicalKeyboardKey.escape): _menu.close,
          const SingleActivator(LogicalKeyboardKey.enter): _enter,
        },
      },
      child: trigger,
    );
  }

  Widget _panel(
    BuildContext context,
    double width,
    List<LiquidDropdownMenuEntry<T>> entries,
    LiquidNativeUnfoldHandle h,
    bool optical,
  ) {
    final palette = LiquidPalette.of(context);
    final bright = LiquidTheme.brightnessOf(context);
    final s = widget.menuStyle;
    final shape =
        s?.shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: optical
              ? BorderSide.none
              : LiquidPopupGlass.hairlineSide(bright),
        );
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: optical
              ? const Color(0x00000000)
              : s?.backgroundColor ??
                    (palette.dark
                        ? const Color(0xd90e0f11)
                        : const Color(0xe8ffffff)),
          shadows: optical
              ? null
              : switch (s?.elevation) {
                  null => LiquidPopupGlass.boxShadows(bright),
                  <= 0 => null,
                  final elevation => [
                    BoxShadow(
                      color: const Color(0x26000000),
                      offset: Offset(0, elevation / 2),
                      blurRadius: elevation,
                    ),
                  ],
                },
        ),
        child: Padding(
          padding: s?.padding ?? const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, e) in entries.indexed)
                LiquidMenuItemButton(
                  key: i == _active ? _activeKey : null,
                  style: (e.style ?? const LiquidButtonStyle()).merge(
                    LiquidButtonStyle(
                      backgroundColor: i == _active
                          ? WidgetStatePropertyAll(
                              palette.onSurface.withValues(
                                alpha:
                                    (palette.dark ? .12 : .08) *
                                    (optical ? h.rowOpacity(i) : 1),
                              ),
                            )
                          : null,
                      textStyle: WidgetStatePropertyAll(
                        TextStyle(
                          fontSize: 15,
                          letterSpacing: 0,
                          fontWeight: i == _active
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  closeOnActivate: false,
                  onPressed: e.enabled ? () => _choose(e) : null,
                  leadingIcon: e.leadingIcon == null
                      ? null
                      : optical
                      ? h.probe(
                          e.leadingIcon!,
                          menuItem: true,
                          index: i,
                          measurePanel: false,
                        )
                      : e.leadingIcon,
                  trailingIcon: e.trailingIcon == null
                      ? null
                      : optical
                      ? h.probe(
                          e.trailingIcon!,
                          menuItem: true,
                          index: i,
                          measurePanel: false,
                        )
                      : e.trailingIcon,
                  child: optical
                      ? h.probe(
                          e.labelWidget ??
                              Text(e.label, overflow: TextOverflow.ellipsis),
                          menuItem: true,
                          index: i,
                        )
                      : e.labelWidget ??
                            Text(e.label, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final custom =
        widget.material != null &&
        (widget.material!.isSolid || widget.material!.blurSigma > .01);
    final bright = LiquidTheme.brightnessOf(context);
    final radius = widget.shape is StadiumBorder
        ? null
        : liquidUnfoldUniformRadius(widget.shape, Directionality.of(context));
    final canAdapt =
        widget.selectOnly &&
        !widget.enableFilter &&
        widget.filterCallback == null &&
        widget.searchCallback == null &&
        widget.menuStyle == null &&
        widget.helperText == null &&
        widget.errorText == null &&
        (widget.shape is StadiumBorder || radius != null);
    final entries = _entries;
    return Padding(
      padding: widget.expandedInsets ?? EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = widget.expandedInsets != null && bounds.hasBoundedWidth
              ? bounds.maxWidth
              : bounds.constrainWidth(
                  widget.width ?? math.max(152, _preferredWidth(context)),
                );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiquidAnchoredUnfold.native(
                source: widget.source,
                material: custom
                    ? widget.material!
                    : LiquidPopupGlass.cardEdgeMaterial(bright),
                rim: custom
                    ? BorderSide.none
                    : LiquidPopupGlass.hairlineSide(bright),
                kind: LiquidAnchoredUnfoldKind.stretch,
                nativeTriggerRadius: radius,
                panelRadius: canAdapt ? 24 : null,
                controller: _menu,
                nativeIsOpen: () => _menu.isOpen,
                nativeBuilder: (context, h) {
                  h.setEntryCount(entries.length);
                  final optical = canAdapt && (h.active || h.ready);
                  return LiquidRawMenu(
                    controller: _menu,
                    focusNode: _focus,
                    focusMenu: false,
                    offset: widget.alignmentOffset ?? const Offset(0, 12),
                    style: LiquidMenuStyle(
                      alignment: widget.menuStyle?.alignment,
                      constraints:
                          (widget.menuStyle?.constraints ??
                                  const BoxConstraints())
                              .copyWith(
                                maxHeight:
                                    widget.menuHeight ??
                                    widget.menuStyle?.constraints?.maxHeight,
                              ),
                    ),
                    onOpen: () {
                      if (mounted) {
                        setState(() => _active = _defaultActive(_entries));
                      }
                    },
                    onClose: () {
                      if (mounted) setState(() => _active = null);
                    },
                    builder: (context, menu, child) =>
                        _field(context, width, h),
                    panel: _panel(context, width, entries, h, optical),
                  );
                },
              ),
              if (widget.errorText ?? widget.inputDecorationTheme?.errorText
                  case final text?)
                Text(
                  text,
                  style: TextStyle(color: LiquidPalette.of(context).error),
                ),
              if (widget.errorText == null &&
                  (widget.helperText ??
                          widget.inputDecorationTheme?.helperText) !=
                      null)
                Text(
                  (widget.helperText ??
                      widget.inputDecorationTheme?.helperText)!,
                ),
            ],
          );
        },
      ),
    );
  }

  double _preferredWidth(BuildContext context) {
    final style =
        widget.textStyle ??
        const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        );
    final inputs = (
      widget.dropdownMenuEntries,
      style,
      Directionality.of(context),
      MediaQuery.textScalerOf(context),
    );
    if (_widthInputs == inputs) return _measuredWidth;
    double max = 0;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      for (final e in widget.dropdownMenuEntries) {
        painter.text = TextSpan(text: e.label, style: style);
        painter.layout();
        max = math.max(max, painter.width);
      }
    } finally {
      painter.dispose();
    }
    _widthInputs = inputs;
    return _measuredWidth = max + 68;
  }

  @override
  void dispose() {
    _text.removeListener(_listen);
    _localText.dispose();
    _localFocus.dispose();
    super.dispose();
  }
}
