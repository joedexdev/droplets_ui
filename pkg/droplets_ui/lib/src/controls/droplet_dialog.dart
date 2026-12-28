import 'dart:ui' show SemanticsRole;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_card.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_dialog_motion.dart';
import 'droplet_overlay_labels.dart';

/// A content-sized optical pane with keyboard-aware insets.
class DropletDialog extends StatelessWidget {
  const DropletDialog({
    super.key,
    this.child,
    this.shape,
    this.alignment,
    this.constraints,
    this.insetPadding,
    this.insetAnimationDuration = const Duration(milliseconds: 100),
    this.insetAnimationCurve = Curves.decelerate,
    this.clipBehavior,
    this.material,
    this.source,
  });

  final Widget? child;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;
  final EdgeInsets? insetPadding;
  final Duration insetAnimationDuration;
  final Curve insetAnimationCurve;
  final Clip? clipBehavior;
  final DropletMaterial? material;
  final DropletImageSource? source;

  static DropletMaterial referenceMaterial(Brightness brightness) =>
      DropletCard.referenceMaterial(brightness).copyWith(
        tint: brightness == Brightness.dark
            ? const Color(0x99000000)
            : const Color(0x99FFFFFF),
        blurSigma: 10.25,
        optics: const DropletOptics(
          bendMode: .radial,
          bendDepth: .7,
          bendCurve: 12,
          dispersion: 0,
          light: 0,
          saturation: 1.5,
          frostMix: .89,
          frostEdge: 1.15,
        ),
      );

  @override
  Widget build(BuildContext context) =>
      _glassDialog(context, this, child ?? const SizedBox.shrink());
}

/// Visual role for [DropletDialogAction] capsule buttons matching upstream
/// Apple HIG dialog actions (`quiet`, `solid`, `destructive`).
enum DropletDialogActionRole { quiet, solid, destructive }

/// Concentric `48px` full-capsule action button for [DropletDialog] and
/// [DropletAlertDialog], with upstream `active:scale-[0.97]` feedback.
class DropletDialogAction extends StatefulWidget {
  const DropletDialogAction({
    super.key,
    required this.onPressed,
    required this.child,
    this.role = DropletDialogActionRole.quiet,
    this.autofocus = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final DropletDialogActionRole role;
  final bool autofocus;

  @override
  State<DropletDialogAction> createState() => _DropletDialogActionState();
}

class _DropletDialogActionState extends State<DropletDialogAction> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final onSurface = DropletPalette.of(context).onSurface;
    final Color bg;
    final Color hoverBg;
    final Color fg;
    switch (widget.role) {
      case DropletDialogActionRole.solid:
        bg = dark ? const Color(0xFF0091FF) : const Color(0xFF0088FF);
        hoverBg = dark ? const Color(0xFF1A9CFF) : const Color(0xFF007AE6);
        fg = const Color(0xffffffff);
      case DropletDialogActionRole.destructive:
        bg = dark ? const Color(0x1AFFFFFF) : const Color(0x1A171717);
        hoverBg = dark ? const Color(0x26FFFFFF) : const Color(0x26171717);
        fg = dark ? const Color(0xFFFF4245) : const Color(0xFFFF383C);
      case DropletDialogActionRole.quiet:
        bg = onSurface.withValues(alpha: 0.10);
        hoverBg = onSurface.withValues(alpha: 0.15);
        fg = onSurface;
    }
    return Listener(
      onPointerDown: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = true),
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed && widget.onPressed != null ? .97 : 1,
        duration: dropletReducedMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: DropletActionTarget(
          autofocus: widget.autofocus,
          onPressed: widget.onPressed,
          style: DropletButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 18),
            ),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.hovered) ? hoverBg : bg,
            ),
            foregroundColor: WidgetStatePropertyAll(
              widget.onPressed == null ? fg.withValues(alpha: .38) : fg,
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// A scrollable alert with a fixed action row that wraps vertically.
class DropletAlertDialog extends DropletDialog {
  const DropletAlertDialog({
    super.key,
    this.icon,
    this.iconPadding,
    this.iconColor,
    this.title,
    this.titlePadding,
    this.titleTextStyle,
    this.content,
    this.contentPadding,
    this.contentTextStyle,
    this.actions,
    this.actionsPadding,
    this.actionsAlignment,
    this.actionsOverflowAlignment,
    this.actionsOverflowDirection,
    this.actionsOverflowButtonSpacing,
    this.buttonPadding,
    this.semanticLabel,
    super.insetPadding,
    super.clipBehavior,
    super.shape,
    super.alignment,
    super.constraints,
    this.scrollable = false,
    super.material,
    super.source,
  });
  final Widget? icon, title, content;
  final EdgeInsetsGeometry? iconPadding,
      titlePadding,
      contentPadding,
      actionsPadding,
      buttonPadding;
  final Color? iconColor;
  final TextStyle? titleTextStyle, contentTextStyle;
  final List<Widget>? actions;
  final MainAxisAlignment? actionsAlignment;
  final OverflowBarAlignment? actionsOverflowAlignment;
  final VerticalDirection? actionsOverflowDirection;
  final double? actionsOverflowButtonSpacing;
  final String? semanticLabel;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final ink = DropletPalette.of(context).onSurface;
    final header = <Widget>[
      if (icon != null)
        Padding(
          padding: iconPadding ?? const EdgeInsets.fromLTRB(22, 22, 22, 12),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ink.withValues(alpha: .08),
              ),
              alignment: Alignment.center,
              child: IconTheme.merge(
                data: IconThemeData(size: 24, color: iconColor ?? ink),
                child: icon!,
              ),
            ),
          ),
        ),
      if (title != null)
        Padding(
          padding:
              titlePadding ??
              EdgeInsets.fromLTRB(22, icon == null ? 23 : 0, 22, 6),
          child: Semantics(
            namesRoute: semanticLabel == null,
            container: true,
            child: DefaultTextStyle(
              style:
                  titleTextStyle ??
                  TextStyle(
                    fontSize: 17,
                    height: 22 / 17,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
              child: title!,
            ),
          ),
        ),
    ];
    final body = content == null
        ? null
        : Padding(
            padding: contentPadding ?? const EdgeInsets.fromLTRB(22, 0, 22, 18),
            child: DefaultTextStyle(
              style:
                  contentTextStyle ??
                  TextStyle(
                    fontSize: 15,
                    height: 20 / 15,
                    color: ink.withValues(alpha: .72),
                  ),
              child: content!,
            ),
          );
    final panel = IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scrollable)
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...header, ?body],
                ),
              ),
            )
          else ...[
            ...header,
            if (body != null) Flexible(child: body),
          ],
          if (actions?.isNotEmpty == true)
            Padding(
              padding:
                  actionsPadding ?? const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: OverflowBar(
                alignment: actionsAlignment ?? MainAxisAlignment.end,
                overflowAlignment:
                    actionsOverflowAlignment ?? OverflowBarAlignment.end,
                overflowDirection:
                    actionsOverflowDirection ?? VerticalDirection.down,
                overflowSpacing: actionsOverflowButtonSpacing ?? 10,
                children: [
                  for (final action in actions!)
                    Padding(
                      padding: buttonPadding ?? EdgeInsets.zero,
                      child: action,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    return _glassDialog(context, this, panel);
  }
}

Widget _glassDialog(BuildContext context, DropletDialog dialog, Widget body) {
  final alert = dialog is DropletAlertDialog;
  final label = dialog is DropletAlertDialog ? dialog.semanticLabel : null;
  final material = dialog.material;
  final source = dialog.source;
  final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
  final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
  final inherited = DropletTheme.maybeOf(context)?.material;
  final reference = DropletDialog.referenceMaterial(
    DropletTheme.brightnessOf(context),
  );
  // Without a scene the backdrop filter samples the already dimmed barrier.
  final dimmedBackdrop =
      source == null && DropletSceneFrame.maybeOf(context) == null;
  final effectiveMaterial =
      material ??
      (inherited != null && inherited != DropletMaterial.clear
          ? inherited
          : dimmedBackdrop && !dark
          ? reference.copyWith(tint: const Color(0xEAFFFFFF))
          : reference);
  final shape =
      dialog.shape ??
      RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(38)),
        side: highContrast || effectiveMaterial.isSolid
            ? BorderSide.none
            : BorderSide(
                color: dark ? const Color(0xC9FFFFFF) : const Color(0x14000000),
                width: 0.3,
              ),
      );
  final radius = shape is RoundedRectangleBorder ? shape.borderRadius : null;
  final card = DropletCard(
    shape: shape,
    material: effectiveMaterial,
    shadows: false,
    source: source,
    child: dialog.clipBehavior == null || dialog.clipBehavior == Clip.none
        ? body
        : ClipPath(
            clipper: ShapeBorderClipper(
              shape: shape,
              textDirection: Directionality.of(context),
            ),
            clipBehavior: dialog.clipBehavior!,
            child: body,
          ),
  );
  final pane = highContrast || effectiveMaterial.isSolid || radius == null
      ? card
      : DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x29000000),
                blurRadius: 70,
                offset: Offset(0, 28),
              ),
            ],
          ),
          child: card,
        );
  return AnimatedPadding(
    duration: dropletReducedMotion(context)
        ? Duration.zero
        : dialog.insetAnimationDuration,
    curve: dialog.insetAnimationCurve,
    padding:
        MediaQuery.viewInsetsOf(context) +
        (dialog.insetPadding ??
            const EdgeInsets.symmetric(horizontal: 40, vertical: 24)),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeTop: true,
      removeLeft: true,
      removeRight: true,
      removeBottom: true,
      child: Align(
        alignment: dialog.alignment ?? Alignment.center,
        child: ConstrainedBox(
          constraints:
              dialog.constraints ??
              BoxConstraints(minWidth: 280, maxWidth: alert ? 320 : 448),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            role: alert ? SemanticsRole.alertDialog : SemanticsRole.dialog,
            namesRoute: label != null,
            label: label,
            child: pane,
          ),
        ),
      ),
    ),
  );
}

/// Push a typed Widgets dialog. Return a result with Navigator.pop.
Future<T?> showDropletDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
  bool fullscreenDialog = false,
  bool? requestFocus,
  AnimationStyle? animationStyle,
}) {
  final reduced = dropletReducedMotion(context);
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(
    _DropletDialogRoute<T>(
      style: animationStyle ?? (reduced ? AnimationStyle.noAnimation : null),
      builder: builder,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? const Color(0x4D000000),
      barrierLabel: barrierLabel ?? DropletOverlayLabels.of(context).dismiss,
      useSafeArea: useSafeArea,
      settings: routeSettings,
      anchorPoint: anchorPoint,
      traversalEdgeBehavior:
          traversalEdgeBehavior ?? TraversalEdgeBehavior.closedLoop,
      fullscreenDialog: fullscreenDialog,
      requestFocus: requestFocus,
    ),
  );
}

// The scrim arrives in 200 ms while the pane continues its 600 ms bounce.
// Keep the native modal barrier, including its dismissal and semantics.
class _DialogDim extends Curve {
  const _DialogDim(this.reverseFrom);
  final double? Function() reverseFrom;

  @override
  double transformInternal(double t) {
    final start = reverseFrom();
    if (start == null) return Curves.easeOut.transform((3 * t).clamp(0, 1));
    if (start == 0) return 0;
    final opacity = Curves.easeOut.transform((3 * start).clamp(0, 1));
    return opacity *
        (1 - Curves.easeOut.transform((1 - t / start).clamp(0, 1)));
  }
}

class _DropletDialogRoute<T> extends RawDialogRoute<T> {
  _DropletDialogRoute({
    required this.style,
    required WidgetBuilder builder,
    required CapturedThemes themes,
    required bool useSafeArea,
    super.barrierDismissible,
    super.barrierColor,
    super.barrierLabel,
    super.settings,
    super.anchorPoint,
    super.traversalEdgeBehavior,
    super.fullscreenDialog,
    super.requestFocus,
  }) : super(
         transitionDuration:
             style?.duration ?? DropletDialogMotion.enterDuration,
         pageBuilder: (context, _, _) {
           final page = themes.wrap(Builder(builder: builder));
           return useSafeArea ? SafeArea(child: page) : page;
         },
       );

  final AnimationStyle? style;
  @override
  Duration get reverseTransitionDuration =>
      style?.reverseDuration ??
      style?.duration ??
      DropletDialogMotion.exitDuration;

  @override
  late final Curve barrierCurve = _DialogDim(() => _exitStart);

  double? _lastScale;
  double _lastOpacity = 0;
  double? _exitStart;
  double _exitScale = 1, _exitOpacity = 1;

  static const _exitCurve = Cubic(0.23, 1, 0.32, 1);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final page = super.buildPage(context, animation, secondaryAnimation);
    // Upstream glass-dialog.tsx:197-201: Cmd+. cancels on all dialogs,
    // including non-barrier-dismissible alert dialogs.
    return CallbackShortcuts(
      bindings: {
        if (barrierDismissible)
          const SingleActivator(LogicalKeyboardKey.escape): () {
            final editor = FocusManager.instance.primaryFocus?.context
                ?.findAncestorStateOfType<EditableTextState>();
            if (editor != null) {
              if (!editor.widget.controller.value.composing.isCollapsed) return;
            }
            Navigator.of(context).maybePop();
          },
        const SingleActivator(LogicalKeyboardKey.period, meta: true): () =>
            Navigator.of(context).maybePop(),
      },
      child: page,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final exiting = animation.status == AnimationStatus.reverse;
      final p = animation.value;
      if (style != null) {
        final curve = exiting
            ? style!.reverseCurve ?? style!.curve
            : style!.curve;
        return Opacity(
          opacity: (curve ?? Curves.easeOut).transform(p).clamp(0.0, 1.0),
          child: child,
        );
      }
      // Reverse from the currently displayed pose even on a quick dismissal.
      if (exiting && _exitStart == null) {
        _exitStart = p;
        _exitScale = _lastScale ?? 1;
        _exitOpacity = _lastOpacity;
      } else if (!exiting) {
        _exitStart = null;
      }
      final remaining = !exiting || _exitStart == 0
          ? 0.0
          : 1 - _exitCurve.transform((1 - p / _exitStart!).clamp(0.0, 1.0));
      final opacity = exiting
          ? _exitOpacity * remaining
          : Curves.easeOut.transform((p * 3).clamp(0.0, 1.0));
      _lastOpacity = opacity;
      final scale = exiting
          ? .97 + (_exitScale - .97) * remaining
          : DropletDialogMotion.enterScale(p);
      // The route retains its pane while Transform.scale changes. Scene
      // sampling depends on that ancestor transform, so request a repaint
      // before the new transform is painted, including the final rest frame.
      // A scene without an external controller has the same geometry signal.
      final frame = DropletSceneFrame.maybeOf(context)?.value;
      if (_lastScale != scale) {
        _lastScale = scale;
        frame?.invalidateGeometry();
      }
      return Opacity(
        opacity: opacity,
        child: Transform.scale(scale: scale, child: child),
      );
    },
  );
}
