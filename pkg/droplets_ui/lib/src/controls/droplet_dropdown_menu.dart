import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_input_decoration.dart';
import 'droplet_raw_menu.dart';
import 'droplet_glyph.dart';

import '../foundation/droplet_anchored_unfold_geometry.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import 'droplet_anchored_unfold.dart';
import 'droplet_popup_primitives.dart';

/// Native editable/select-only dropdown with an optical field backing.
/// Filtering, initial selection, text controller, keyboard navigation,
/// focus and menu dismissal use EditableText, Focus and RawMenuAnchor. A standard
/// select-only menu with a suitable captured overlay can stretch out on
/// a cohesive optical neck. Editable fields and caller-defined filtering,
/// search or menu styling keep the unmodified native panel.
class DropletDropdownMenu<T> extends StatefulWidget {
  const DropletDropdownMenu({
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
    this.closeBehavior = DropletDropdownMenuCloseBehavior.all,
    this.maxLines = 1,
    this.textInputAction,
    this.restorationId,
    this.menuController,
    this.material,
    this.shape = const StadiumBorder(),
    this.source,
  });

  final List<DropletDropdownMenuEntry<T>> dropdownMenuEntries;
  final bool enabled, showTrailingIcon, enableFilter, enableSearch, selectOnly;
  final double? width, menuHeight;
  final Widget? leadingIcon, trailingIcon, label, selectedTrailingIcon;
  final String? hintText, helperText, errorText, restorationId;
  final TextInputType? keyboardType;
  final TextStyle? textStyle;
  final TextAlign textAlign;
  final DropletInputDecoration? inputDecorationTheme;
  final DropletMenuStyle? menuStyle;
  final TextEditingController? controller;
  final T? initialSelection;
  final ValueChanged<T?>? onSelected;
  final FocusNode? focusNode;
  final bool? requestFocusOnTap;
  final EdgeInsetsGeometry? expandedInsets;
  final DropletDropdownFilter<T>? filterCallback;
  final DropletDropdownSearch<T>? searchCallback;
  final Offset? alignmentOffset;
  final List<TextInputFormatter>? inputFormatters;
  final DropletDropdownMenuCloseBehavior closeBehavior;
  final int maxLines;
  final TextInputAction? textInputAction;
  final MenuController? menuController;
  final DropletMaterial? material;
  final ShapeBorder shape;

  /// Optional captured image region mapped to the selected overlay.
  final DropletImageSource? source;

  @override
  State<DropletDropdownMenu<T>> createState() => _DropdownState<T>();
}

/// Typed Widgets dropdown row. No SDK design-system package is required.
class DropletDropdownMenuEntry<T> {
  const DropletDropdownMenuEntry({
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
  final DropletButtonStyle? style;
}

enum DropletDropdownMenuCloseBehavior { all, self, none }

typedef DropletDropdownFilter<T> = List<DropletDropdownMenuEntry<T>> Function(
  List<DropletDropdownMenuEntry<T>>,
  String,
);
typedef DropletDropdownSearch<T> = int? Function(
  List<DropletDropdownMenuEntry<T>>,
  String,
);

class _DropdownState<T> extends State<DropletDropdownMenu<T>>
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
  int _measuredCount = 0;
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
  void didUpdateWidget(DropletDropdownMenu<T> old) {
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

  List<DropletDropdownMenuEntry<T>> get _entries {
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

  int? _defaultActive(List<DropletDropdownMenuEntry<T>> entries) {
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

  void _choose(DropletDropdownMenuEntry<T> entry) {
    if (!widget.enabled || !entry.enabled) return;
    _write(entry.label);
    switch (widget.closeBehavior) {
      case DropletDropdownMenuCloseBehavior.all:
        DropletRawMenu.closeTree(context, _menu);
      case DropletDropdownMenuCloseBehavior.self:
        _menu.close();
      case DropletDropdownMenuCloseBehavior.none:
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
    DropletNativeUnfoldHandle handle,
  ) {
    final p = DropletPalette.of(context), dec = widget.inputDecorationTheme;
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
              DropletSymbol(
                DropletGlyph.down,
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
                DropletActionTarget(
                  onPressed: widget.enabled ? _toggle : null,
                  style: const DropletButtonStyle(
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
    List<DropletDropdownMenuEntry<T>> entries,
    DropletNativeUnfoldHandle h,
    bool optical,
  ) {
    final palette = DropletPalette.of(context);
    final bright = DropletTheme.brightnessOf(context);
    final s = widget.menuStyle;
    final shape =
        s?.shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: optical
              ? BorderSide.none
              : DropletPopupGlass.hairlineSide(bright),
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
                  null => DropletPopupGlass.boxShadows(bright),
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
                DropletMenuItemButton(
                  key: i == _active ? _activeKey : null,
                  style: (e.style ?? const DropletButtonStyle()).merge(
                    DropletButtonStyle(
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
    final bright = DropletTheme.brightnessOf(context);
    final radius = widget.shape is StadiumBorder
        ? null
        : dropletUnfoldUniformRadius(widget.shape, Directionality.of(context));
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
          final width = _resolveWidth(context, bounds);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropletAnchoredUnfold.native(
                source: widget.source,
                material: custom
                    ? widget.material!
                    : DropletPopupGlass.cardEdgeMaterial(bright),
                rim: custom
                    ? BorderSide.none
                    : DropletPopupGlass.hairlineSide(bright),
                kind: DropletAnchoredUnfoldKind.stretch,
                nativeTriggerRadius: radius,
                panelRadius: canAdapt ? 24 : null,
                controller: _menu,
                nativeIsOpen: () => _menu.isOpen,
                nativeBuilder: (context, h) {
                  h.setEntryCount(entries.length);
                  final optical = canAdapt && (h.active || h.ready);
                  return DropletRawMenu(
                    controller: _menu,
                    focusNode: _focus,
                    focusMenu: false,
                    offset: widget.alignmentOffset ?? const Offset(0, 12),
                    style: DropletMenuStyle(
                      alignment: widget.menuStyle?.alignment,
                      panelAlignment: widget.menuStyle?.panelAlignment,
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
                    panel: Builder(
                      builder: (panelContext) =>
                          _panel(panelContext, width, entries, h, optical),
                    ),
                  );
                },
              ),
              if (widget.errorText ?? widget.inputDecorationTheme?.errorText
                  case final text?)
                Text(
                  text,
                  style: TextStyle(color: DropletPalette.of(context).error),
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

  double _resolveWidth(BuildContext context, BoxConstraints bounds) {
    const minimum = 152.0;
    if (bounds.hasBoundedWidth &&
        (bounds.hasTightWidth || widget.expandedInsets != null)) {
      return bounds.maxWidth;
    }
    if (widget.width case final width?) return bounds.constrainWidth(width);
    if (bounds.maxWidth <= minimum) return bounds.maxWidth;
    return bounds.constrainWidth(
      math.max(minimum, _preferredWidth(context, bounds.maxWidth)),
    );
  }

  double _preferredWidth(BuildContext context, double maxWidth) {
    final entries = widget.dropdownMenuEntries;
    final direction = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final style =
        widget.textStyle ??
        const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
        );
    final inputs = (entries, style, direction, textScaler);
    if (_widthInputs != inputs) {
      _widthInputs = inputs;
      _measuredWidth = 68;
      _measuredCount = 0;
    }
    // The widest label seen so far is enough until the parent allows more room.
    if (_measuredWidth >= maxWidth || _measuredCount >= entries.length) {
      return _measuredWidth;
    }
    final painter = TextPainter(
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 1,
    );
    try {
      while (_measuredCount < entries.length) {
        painter.text = TextSpan(
          text: entries[_measuredCount].label,
          style: style,
        );
        painter.layout();
        final width = painter.width + 68;
        if (width > _measuredWidth) _measuredWidth = width;
        _measuredCount++;
        if (_measuredWidth >= maxWidth) return _measuredWidth;
      }
    } finally {
      painter.dispose();
    }
    return _measuredWidth;
  }

  @override
  void dispose() {
    _text.removeListener(_listen);
    _localText.dispose();
    _localFocus.dispose();
    super.dispose();
  }
}
