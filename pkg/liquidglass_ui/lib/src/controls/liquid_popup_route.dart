import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';
import 'liquid_action_target.dart';
import 'liquid_glyph.dart';
import 'liquid_popup_primitives.dart';

enum LiquidPopupMenuPosition { over, under }

/// A menu entry keeps its stable identity and can provide custom contents.
abstract class LiquidPopupMenuEntry<T> extends StatelessWidget {
  const LiquidPopupMenuEntry({super.key});
  double get height;
  bool represents(T? value);
}

class LiquidPopupMenuItem<T> extends LiquidPopupMenuEntry<T> {
  const LiquidPopupMenuItem({
    super.key,
    this.value,
    this.enabled = true,
    this.height = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.onTap,
    this.child,
  });
  final T? value;
  final bool enabled;
  @override
  final double height;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Widget? child;
  @override
  bool represents(T? other) => value == other;
  Widget body(BuildContext context) => child ?? const SizedBox.shrink();
  @override
  Widget build(BuildContext context) {
    final row = context.dependOnInheritedWidgetOfExactType<_EntryScope>();
    final dark = LiquidTheme.brightnessOf(context) == Brightness.dark;
    return Semantics(
      role: SemanticsRole.menuItem,
      selected: row?.selected,
      child: LiquidActionTarget(
        autofocus: row?.autofocus ?? false,
        onPressed: !enabled
            ? null
            : () {
                Navigator.pop<T>(context, value);
                onTap?.call();
              },
        style: LiquidButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, height)),
          padding: WidgetStatePropertyAll(padding),
          alignment: AlignmentDirectional.centerStart,
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
          textStyle: const WidgetStatePropertyAll(
            LiquidPopupGlass.rowTextStyle,
          ),
          foregroundColor: WidgetStatePropertyAll(
            LiquidPopupGlass.rowInk(dark, enabled),
          ),
          overlayColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.pressed)
                ? (dark ? const Color(0x1fffffff) : const Color(0x14000000))
                : const Color(0x00000000),
          ),
        ),
        child: body(context),
      ),
    );
  }
}

class LiquidCheckedPopupMenuItem<T> extends LiquidPopupMenuItem<T> {
  const LiquidCheckedPopupMenuItem({
    super.key,
    super.value,
    super.enabled,
    super.height,
    super.padding,
    super.onTap,
    super.child,
    this.checked = false,
  });
  final bool checked;
  @override
  Widget body(BuildContext context) => Semantics(
    checked: checked,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 32,
          child: checked
              ? const LiquidSymbol(LiquidGlyph.check, size: 18)
              : null,
        ),
        Flexible(child: super.body(context)),
      ],
    ),
  );
}

class LiquidPopupMenuDivider extends LiquidPopupMenuEntry<Never> {
  const LiquidPopupMenuDivider({super.key, this.height = 16});
  @override
  final double height;
  @override
  bool represents(Object? value) => false;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: Center(
        child: Container(
          height: 1,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          color: LiquidPalette.of(context).onSurface.withValues(alpha: .15),
        ),
      ),
    ),
  );
}

class _EntryScope extends InheritedWidget {
  const _EntryScope({
    required this.selected,
    required this.autofocus,
    required super.child,
  });
  final bool? selected;
  final bool autofocus;
  @override
  bool updateShouldNotify(_EntryScope old) =>
      old.selected != selected || old.autofocus != autofocus;
}

/// The exact panel bounds used by optics; no ancestor type guessing.
class LiquidPopupPanelMarker extends StatelessWidget {
  const LiquidPopupPanelMarker({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// A typed Widgets route. Actual entry widgets own selection. The Navigator
/// handles escape, barrier taps, platform back, local/root choice and focus.
class LiquidPopupRoute<T> extends PopupRoute<T> {
  LiquidPopupRoute({
    required this.entries,
    required this.anchor,
    required this.position,
    required this.alignment,
    required this.offset,
    required this.direction,
    required this.themes,
    required this.barrierLabel,
    required this.initialValue,
    required this.menuPadding,
    required this.constraints,
    required this.shape,
    required this.fill,
    required this.shadowColor,
    required this.elevation,
    required this.clip,
    required this.animationStyle,
    required this.rowBuilder,
    required this.keyboardOpen,
    required this.launchTextStyle,
    super.settings,
    super.requestFocus,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final List<LiquidPopupMenuEntry<T>> entries;
  final Rect Function() anchor;
  final LiquidPopupMenuPosition position;
  final AlignmentGeometry? alignment;
  final Offset offset;
  final TextDirection direction;
  final T? initialValue;
  final EdgeInsetsGeometry menuPadding;
  final BoxConstraints constraints;
  final ShapeBorder shape;
  final Color fill, shadowColor;
  final double elevation;
  final Clip clip;
  final AnimationStyle animationStyle;
  final CapturedThemes themes;
  final bool keyboardOpen;
  final TextStyle launchTextStyle;
  final Widget Function(int, Widget) rowBuilder;
  @override
  final String barrierLabel;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  Duration get transitionDuration =>
      animationStyle.duration ?? const Duration(milliseconds: 180);
  @override
  Duration get reverseTransitionDuration =>
      animationStyle.reverseDuration ?? transitionDuration;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final selected = initialValue == null
        ? -1
        : entries.indexWhere((e) => e.represents(initialValue));
    final first = entries.indexWhere(
      (e) => e is LiquidPopupMenuItem<T> && e.enabled,
    );
    final preferred =
        selected >= 0 &&
            entries[selected] is LiquidPopupMenuItem<T> &&
            (entries[selected] as LiquidPopupMenuItem<T>).enabled
        ? selected
        : first;
    final padding = menuPadding.resolve(direction);
    final alignHeight = selected < 0
        ? 0.0
        : padding.top +
              entries.take(selected).fold<double>(0, (v, e) => v + e.height) +
              entries[selected].height / 2;
    final viewPadding =
        MediaQuery.paddingOf(context) +
        MediaQuery.viewInsetsOf(context) +
        const EdgeInsets.all(8);
    return Directionality(
      textDirection: direction,
      child: themes.wrap(
        CustomSingleChildLayout(
          delegate: _PanelLayout(
            anchor(),
            offset,
            position,
            alignment,
            direction,
            viewPadding,
            selected >= 0 ? alignHeight : null,
          ),
          child: LiquidPopupPanelMarker(
            child: ConstrainedBox(
              constraints: constraints,
              child: PhysicalShape(
                clipper: ShapeBorderClipper(
                  shape: shape,
                  textDirection: direction,
                ),
                clipBehavior: clip,
                color: fill,
                elevation: elevation,
                shadowColor: shadowColor,
                child: DecoratedBox(
                  decoration: ShapeDecoration(shape: shape),
                  child: Semantics(
                    scopesRoute: true,
                    explicitChildNodes: true,
                    role: SemanticsRole.menu,
                    child: DefaultTextStyle(
                      style: launchTextStyle,
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(
                            LogicalKeyboardKey.arrowDown,
                          ): () =>
                              FocusManager.instance.primaryFocus?.nextFocus(),
                          const SingleActivator(
                            LogicalKeyboardKey.arrowUp,
                          ): () => FocusManager.instance.primaryFocus
                              ?.previousFocus(),
                        },
                        child: Focus(
                          skipTraversal: true,
                          autofocus: requestFocus && !keyboardOpen,
                          child: SingleChildScrollView(
                            padding: padding,
                            child: IntrinsicWidth(
                              stepWidth: 56,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final (i, e) in entries.indexed)
                                    _EntryScope(
                                      selected: initialValue == null
                                          ? null
                                          : i == selected,
                                      autofocus:
                                          requestFocus &&
                                          keyboardOpen &&
                                          i == preferred,
                                      child: rowBuilder(i, e),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(
      CurveTween(
        curve: animation.status == AnimationStatus.reverse
            ? animationStyle.reverseCurve ?? Curves.easeIn
            : animationStyle.curve ?? Curves.easeOut,
      ),
    ),
    child: child,
  );
}

class _PanelLayout extends SingleChildLayoutDelegate {
  const _PanelLayout(
    this.anchor,
    this.offset,
    this.position,
    this.alignment,
    this.direction,
    this.insets,
    this.selectionOffset,
  );
  final Rect anchor;
  final Offset offset;
  final LiquidPopupMenuPosition position;
  final AlignmentGeometry? alignment;
  final TextDirection direction;
  final EdgeInsets insets;
  final double? selectionOffset;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(insets);
  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final a = anchor.shift(offset);
    final left = a.left - insets.left,
        right = size.width - insets.right - a.right;
    final anchorAlign = alignment?.resolve(direction);
    final aligned = anchorAlign == null
        ? null
        : anchorAlign.withinRect(a) - anchorAlign.alongSize(childSize);
    final x =
        aligned?.dx ??
        (left > right || (left == right && direction == TextDirection.rtl)
            ? a.right - childSize.width
            : a.left);
    final y =
        selectionOffset != null && position == LiquidPopupMenuPosition.over
        ? a.center.dy - selectionOffset!
        : position == LiquidPopupMenuPosition.under
        ? a.bottom
        : aligned?.dy ?? a.top;
    return Offset(
      x.clamp(
        insets.left,
        math.max(insets.left, size.width - insets.right - childSize.width),
      ),
      y.clamp(
        insets.top,
        math.max(insets.top, size.height - insets.bottom - childSize.height),
      ),
    );
  }

  @override
  bool shouldRelayout(_PanelLayout old) =>
      anchor != old.anchor ||
      offset != old.offset ||
      position != old.position ||
      alignment != old.alignment ||
      direction != old.direction ||
      insets != old.insets ||
      selectionOffset != old.selectionOffset;
}
