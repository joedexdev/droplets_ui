import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../theme/droplet_theme.dart';
import '../physics/droplet_motion.dart';
import 'droplet_layout_observer.dart';
import 'droplet_reference_track.dart' show referenceAccent;
import 'droplet_tabs_optical_lens.dart';

/// Controlled segmented selection with a single optical traveling lens.
/// RawRadio and RadioGroup provide native radio semantics and roving focus.
/// The lens follows measured segment bounds, including RTL and reordering.
/// A drag previews without changing [groupValue]; only release requests a
/// selection. While moving, the lens samples an explicit bounded local
/// snapshot of the actual rendered options, including labels and icons.
/// The row is never duplicated for capture. At rest (or when capture is
/// unavailable) a flat highlight is drawn behind the live foreground.
/// The local track is composited against the theme surface color; this
/// does not capture arbitrary surrounding widgets or guarantee continuous
/// freshness of independently animated descendant repaint layers.
class DropletSlidingSegmentedControl<T extends Object> extends StatefulWidget {
  DropletSlidingSegmentedControl({
    super.key,
    required this.children,
    required this.onValueChanged,
    this.groupValue,
    this.disabledChildren = const <Never>{},
    this.thumbColor,
    this.backgroundColor,
    this.padding = const EdgeInsets.all(4),
    this.material,
    this.motion,
    this.semanticLabel,
  }) : assert(children.length >= 2),
       assert(groupValue == null || children.containsKey(groupValue));

  final Map<T, Widget> children;
  final T? groupValue;
  final ValueChanged<T?>? onValueChanged;
  final Set<T> disabledChildren;
  final Color? thumbColor, backgroundColor;
  final EdgeInsetsGeometry padding;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final String? semanticLabel;

  @override
  State<DropletSlidingSegmentedControl<T>> createState() =>
      _DropletSlidingSegmentedControlState<T>();
}

class _DropletSlidingSegmentedControlState<T extends Object>
    extends State<DropletSlidingSegmentedControl<T>> {
  final _layoutKey = GlobalKey();
  final _keys = <T, GlobalKey>{};
  Map<T, Rect> _rects = {};
  bool _measurementPending = false;
  bool _keyboard = false;
  bool _keyboardResetQueued = false;
  bool _dragging = false;
  int? _pointer;
  Timer? _hold;
  Timer? _grace;
  bool _settle = false;
  T? _pressedValue;
  T? _previewValue;
  Offset? _dragPosition;
  double? _downX, _appearX;
  Widget? _foreground;
  bool _foregroundDirty = true;

  // Upstream md visual pill is 32px high. Keep the native radio's at
  // least 48px hit region and grow both for large text.
  Rect? _visualRect(Rect? rect) => rect == null
      ? null
      : Rect.fromCenter(
          center: rect.center,
          width: rect.width,
          height: (rect.height - 16).clamp(1.0, rect.height),
        );

  bool _enabled(T value) =>
      widget.onValueChanged != null &&
      !widget.disabledChildren.contains(value) &&
      widget.children.containsKey(value);

  @override
  void didUpdateWidget(DropletSlidingSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _keys.removeWhere((value, _) => !widget.children.containsKey(value));
    if (oldWidget.groupValue != widget.groupValue && _previewValue != null) {
      // The click that follows an apart release chose the option: the lens
      // settles on the new selection instead of running out its grace.
      _grace?.cancel();
      _grace = null;
      _settle = false;
      _clearGesture();
    }
    if (!identical(oldWidget.children, widget.children) ||
        oldWidget.groupValue != widget.groupValue ||
        oldWidget.padding != widget.padding ||
        !setEquals(oldWidget.disabledChildren, widget.disabledChildren) ||
        (oldWidget.onValueChanged == null) != (widget.onValueChanged == null)) {
      _foregroundDirty = true;
    }
    if (_pressedValue != null && !_enabled(_pressedValue!)) _clearGesture();
    if (_previewValue != null && !_enabled(_previewValue!)) _clearGesture();
  }

  void _scheduleMeasure() {
    if (_measurementPending) return;
    _measurementPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementPending = false;
      if (!mounted) return;
      final root = _layoutKey.currentContext?.findRenderObject();
      if (root is! RenderBox || !root.hasSize) return;
      final next = <T, Rect>{};
      for (final value in widget.children.keys) {
        final box = _keys[value]?.currentContext?.findRenderObject();
        if (box is RenderBox && box.hasSize && box.attached) {
          final offset = box.localToGlobal(Offset.zero, ancestor: root);
          if (offset.isFinite && !box.size.isEmpty) {
            next[value] = offset & box.size;
          }
        }
      }
      if (next.length != _rects.length ||
          next.entries.any((entry) => _rects[entry.key] != entry.value)) {
        setState(() => _rects = next);
      }
    });
  }

  Offset? _local(Offset global) {
    final root = _layoutKey.currentContext?.findRenderObject();
    return root is RenderBox && root.hasSize
        ? root.globalToLocal(global)
        : null;
  }

  T? _at(Offset? position, {bool nearest = false}) {
    if (position == null) return null;
    T? best;
    double distance = double.infinity;
    for (final entry in _rects.entries) {
      if (!_enabled(entry.key)) continue;
      if (entry.value.contains(position)) return entry.key;
      if (nearest) {
        final delta = (entry.value.center.dx - position.dx).abs();
        if (delta < distance) {
          distance = delta;
          best = entry.key;
        }
      }
    }
    return best;
  }

  List<double> _enabledCenters() {
    final centers =
        _rects.entries
            .where((entry) => _enabled(entry.key))
            .map((entry) => entry.value.center.dx)
            .toList()
          ..sort();
    return centers;
  }

  void _down(PointerDownEvent event) {
    _grace?.cancel();
    _grace = null;
    _settle = false;
    if (_pointer != null) return;
    final local = _local(event.position);
    final value = _at(local);
    if (value == null || local == null) return;
    _pointer = event.pointer;
    _pressedValue = value;
    _dragPosition = local;
    _downX = local.dx;
    _appearX = null;
    if (value == widget.groupValue) {
      setState(() => _previewValue = value);
    } else {
      _hold = Timer(const Duration(milliseconds: 100), () {
        if (mounted && _pressedValue == value && _enabled(value)) {
          setState(() {
            _previewValue = value;
            _appearX = _dragPosition?.dx ?? _downX;
          });
        }
      });
    }
  }

  // Glass appears where the press is, not snapped to the option's centre.
  // Before the horizontal drag recognizer wins, follow the held pointer and
  // open early once it travels past the 4 px drag threshold (GlassLens:596).
  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || _dragging) return;
    final local = _local(event.position);
    final downX = _downX;
    if (local == null || downX == null) return;
    if ((local.dx - downX).abs() < 4) return;
    final pressed = _pressedValue;
    if (pressed == null || !_enabled(pressed)) return;
    if (_previewValue == null && pressed != widget.groupValue) {
      _hold?.cancel();
      _hold = null;
      setState(() {
        _previewValue = pressed;
        _appearX = local.dx;
        _dragPosition = local;
      });
    } else if (_previewValue != null && _previewValue != widget.groupValue) {
      setState(() {
        _appearX = local.dx;
        _dragPosition = local;
      });
    }
  }

  void _clearGesture() {
    _hold?.cancel();
    _hold = null;
    _grace?.cancel();
    _grace = null;
    _pointer = null;
    _pressedValue = null;
    _previewValue = null;
    _dragPosition = null;
    _downX = null;
    _appearX = null;
    _dragging = false;
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    // Drag recognizer owns release and callback after the pointer-up event.
    if (_dragging && event is PointerUpEvent) return;
    final pressed = _pressedValue;
    final preview = _previewValue;
    final apart =
        preview != null &&
        pressed != widget.groupValue &&
        preview != widget.groupValue;
    if (event is PointerCancelEvent || !apart) {
      // A cancelled press chooses nothing: the apart glass shrinks back at once.
      _settle = false;
      setState(_clearGesture);
      return;
    }
    // GlassLens GRACE = 80 ms: the click that chooses follows pointer-up; if
    // no click arrives, the glass that appeared returns into the press point.
    _hold?.cancel();
    _hold = null;
    // Keep _pressedValue and _appearX through the grace so the apart lens
    // holds its press-point position, clear, while pressed is now false.
    setState(() {
      _pointer = null;
      _downX = null;
    });
    _grace?.cancel();
    _grace = Timer(const Duration(milliseconds: 80), () {
      _grace = null;
      if (!mounted || _dragging) return;
      if (_previewValue != widget.groupValue) {
        _settle = false;
        setState(_clearGesture);
      }
    });
  }

  void _dragStart(DragStartDetails details) {
    if (_pressedValue == null) return;
    _hold?.cancel();
    _grace?.cancel();
    _grace = null;
    _settle = false;
    final local = _local(details.globalPosition);
    setState(() {
      _dragging = true;
      _dragPosition = local;
      _previewValue = _at(local, nearest: true) ?? _pressedValue;
      _appearX = null;
    });
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final local = _local(details.globalPosition);
    setState(() {
      _dragPosition = local;
      _previewValue = _at(local, nearest: true);
    });
  }

  void _dragEnd(DragEndDetails details) {
    if (!_dragging) return;
    final value = _previewValue;
    final wasApart =
        _pressedValue != null && _pressedValue != widget.groupValue;
    final settleBack = wasApart && value == widget.groupValue;
    setState(() {
      _settle = settleBack;
      _clearGesture();
    });
    if (settleBack) return; // dragged back over the selected option: settle
    _settle = false;
    if (value != null && value != widget.groupValue && _enabled(value)) {
      widget.onValueChanged!(value);
    }
  }

  void _dragCancel() {
    _settle = false;
    if (_pointer != null || _dragging) setState(_clearGesture);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _keyboard = true;
      if (!_keyboardResetQueued) {
        _keyboardResetQueued = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _keyboardResetQueued = false;
          _keyboard = false;
        });
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _hold?.cancel();
    _grace?.cancel();
    super.dispose();
  }

  Widget _buildForeground() => DropletLayoutObserver(
    key: _layoutKey,
    onLayout: _scheduleMeasure,
    child: Padding(
      padding: widget.padding,
      child: RadioGroup<T>(
        groupValue: widget.groupValue,
        onChanged: (value) {
          if (value != null && _enabled(value)) {
            widget.onValueChanged!(value);
          }
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (final entry in widget.children.entries)
                Flexible(
                  key: ValueKey(entry.key),
                  child: _Segment<T>(
                    key: _keys.putIfAbsent(entry.key, GlobalKey.new),
                    value: entry.key,
                    enabled: _enabled(entry.key),
                    selected: entry.key == widget.groupValue,
                    child: entry.value,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_foregroundDirty || _foreground == null) {
      _foreground = _buildForeground();
      _foregroundDirty = false;
    }
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final ink = dark ? const Color(0xffffffff) : const Color(0xff000000);
    final surfaceColor = dark
        ? const Color(0xff0d0e10)
        : const Color(0xffffffff);
    final trackColor = Color.alphaBlend(
      widget.backgroundColor ?? ink.withValues(alpha: dark ? .08 : .05),
      surfaceColor,
    );
    final preview = _previewValue;
    Rect? target = _rects[preview ?? widget.groupValue];
    final drag = _dragPosition;
    if (target != null &&
        (_dragging && drag != null ||
            !_dragging &&
                preview != null &&
                preview != widget.groupValue &&
                _appearX != null)) {
      final centers = _enabledCenters();
      if (centers.isNotEmpty) {
        target = Rect.fromCenter(
          center: Offset(
            (_dragging ? drag!.dx : _appearX!).clamp(
              centers.first,
              centers.last,
            ),
            target.center.dy,
          ),
          width: target.width,
          height: target.height,
        );
      }
    }
    return Semantics(
      label: widget.semanticLabel,
      child: Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: GestureDetector(
          excludeFromSemantics: true,
          onHorizontalDragStart: widget.onValueChanged == null
              ? null
              : _dragStart,
          onHorizontalDragUpdate: _dragUpdate,
          onHorizontalDragEnd: _dragEnd,
          onHorizontalDragCancel: _dragCancel,
          child: DropletTabsOpticalLens(
            target: _visualRect(target),
            selectedTarget: _visualRect(_rects[widget.groupValue]),
            trackColor: trackColor,
            surfaceColor: surfaceColor,
            material: widget.material,
            motion: widget.motion,
            restingColor:
                widget.thumbColor ??
                (dark ? const Color(0xff131416) : const Color(0xffffffff)),
            pressed: preview != null && _pointer != null,
            dragging: _dragging,
            apart: preview != null && _pressedValue != widget.groupValue,
            settle: _settle,
            snap: _keyboard && !_dragging,
            child: _foreground!,
          ),
        ),
      ),
    );
  }
}

class _Segment<T extends Object> extends StatefulWidget {
  const _Segment({
    super.key,
    required this.value,
    required this.enabled,
    required this.selected,
    required this.child,
  });
  final T value;
  final bool enabled, selected;
  final Widget child;
  @override
  State<_Segment<T>> createState() => _SegmentState<T>();
}

class _SegmentState<T extends Object> extends State<_Segment<T>> {
  final _focus = FocusNode();
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    // GlassTabs md: text-neutral-900 / dark:text-white, unselected
    // text-neutral-500 / dark:text-neutral-400, hover ink. The focus ring is
    // 2 px #3291FF around the visual pill, not the 48 px hit region.
    final ink = dark ? const Color(0xffffffff) : const Color(0xff171717);
    final muted = dark ? const Color(0xffa1a1a1) : const Color(0xff737373);
    return RawRadio<T>(
      value: widget.value,
      mouseCursor: WidgetStatePropertyAll(
        widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      ),
      toggleable: false,
      focusNode: _focus,
      autofocus: false,
      groupRegistry: RadioGroup.maybeOf<T>(context),
      enabled: widget.enabled,
      builder: (context, state) {
        final focused = state.states.contains(WidgetState.focused);
        final hovered = state.states.contains(WidgetState.hovered);
        final color = !widget.enabled
            ? ink.withValues(alpha: 0.38)
            : widget.selected || hovered
            ? ink
            : muted;
        return Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                    child: IconTheme.merge(
                      data: IconThemeData(size: 16, color: color),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
              if (focused)
                Positioned.fill(
                  top: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: StadiumBorder(
                          side: BorderSide(color: referenceAccent, width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
