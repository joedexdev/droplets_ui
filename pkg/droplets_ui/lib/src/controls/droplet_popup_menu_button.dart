import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_control_action.dart';
import 'droplet_overlay_labels.dart';
import 'droplet_popup_route.dart';
export 'droplet_popup_route.dart'
    show
        DropletPopupMenuEntry,
        DropletPopupMenuItem,
        DropletCheckedPopupMenuItem,
        DropletPopupMenuDivider,
        DropletPopupMenuPosition,
        DropletPopupSide;

import '../foundation/droplet_anchored_unfold_geometry.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_accessible_motion.dart';
import 'droplet_anchored_unfold.dart';
import 'droplet_menu_anchor.dart' show DropletPopupOpening;
import 'droplet_popup_primitives.dart';

DropletAnchoredUnfoldKind _unfoldKindFor(DropletPopupOpening opening) =>
    switch (opening) {
      DropletPopupOpening.morph => DropletAnchoredUnfoldKind.morph,
      DropletPopupOpening.grow => DropletAnchoredUnfoldKind.grow,
      DropletPopupOpening.stretch => DropletAnchoredUnfoldKind.stretch,
    };

/// A Widgets-only liquid-backed action menu. Its typed Navigator route preserves
/// typed item selection, cancellation, focus, viewport placement and
/// Navigator ownership. With a prepared explicit overlay source (or a
/// surrounding scene covering that overlay), the standard route's panel
/// participates in one optical unfold/return. Custom route colors, shadows,
/// animations and unsupported shapes keep their native presentation.
class DropletPopupMenuButton<T> extends StatelessWidget {
  const DropletPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.initialValue,
    this.onOpened,
    this.onSelected,
    this.onCanceled,
    this.tooltip,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.padding = const EdgeInsets.all(8),
    this.menuPadding,
    this.child,
    this.icon,
    this.iconSize,
    this.offset = Offset.zero,
    this.enabled = true,
    this.shape,
    this.color,
    this.iconColor,
    this.enableFeedback,
    this.constraints,
    this.position,
    this.alignment,
    this.clipBehavior = Clip.none,
    this.useRootNavigator = false,
    this.popUpAnimationStyle,
    this.routeSettings,
    this.style,
    this.requestFocus,
    this.material,
    this.triggerShape = const StadiumBorder(),
    this.source,
    this.groupBuilder,
    this.opening,
    this.preferredSide,
    this.matchWidth = false,
  }) : assert(child == null || icon == null),
       assert(groupBuilder == null || (child == null && icon == null));

  final List<DropletPopupMenuEntry<T>> Function(BuildContext context)
  itemBuilder;
  final T? initialValue;
  final VoidCallback? onOpened, onCanceled;
  final ValueChanged<T>? onSelected;
  final String? tooltip;
  final double? elevation, iconSize;
  final Color? shadowColor, surfaceTintColor, color, iconColor;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? menuPadding;
  final Widget? child, icon;
  final Offset offset;
  final bool enabled, useRootNavigator;
  final ShapeBorder? shape;
  final bool? enableFeedback, requestFocus;
  final BoxConstraints? constraints;
  final DropletPopupMenuPosition? position;

  /// Optional matching points on trigger and menu. With `over`, center
  /// places their actual measured centers together; with `under`, only the
  /// horizontal component is used and the menu starts below the trigger.
  /// Null retains edge-aware placement. [offset] is applied afterwards.
  final AlignmentGeometry? alignment;
  final Clip clipBehavior;
  final AnimationStyle? popUpAnimationStyle;
  final RouteSettings? routeSettings;
  final DropletButtonStyle? style;
  final DropletMaterial? material;
  final ShapeBorder triggerShape;

  /// Build one complete horizontal leaf group using the supplied material.
  /// Invoke the supplied callback from its native More item. The full padded
  /// group's layout, not the individual item, becomes the morph anchor.
  /// The native menu route still owns item selection and dismissal. Only
  /// the over/round-pill configuration uses optical group transfer; other
  /// configurations keep the ordinary native route.
  /// The builder owns the native item's accessible label and tooltip.
  final Widget Function(BuildContext, VoidCallback?, DropletMaterial)?
  groupBuilder;

  /// The image region maps to the selected Navigator's overlay.
  final DropletImageSource? source;

  /// Optical outline family. Null keeps the existing mapping: `under` uses
  /// [DropletPopupOpening.stretch] and `over` uses
  /// [DropletPopupOpening.morph].
  final DropletPopupOpening? opening;

  /// Preferred edge relative to the trigger. Null keeps the existing route
  /// placement. An explicit [alignment] owns placement.
  final DropletPopupSide? preferredSide;

  /// Give the panel the trigger's exact width, clamped by the viewport.
  final bool matchWidth;

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final defaultShape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(24)),
    );
    final panelRadius = dropletUnfoldUniformRadius(
      shape ?? defaultShape,
      Directionality.of(context),
    );
    final triggerRadius = triggerShape is StadiumBorder
        ? null
        : dropletUnfoldUniformRadius(triggerShape, Directionality.of(context));
    final effectivePosition = position ?? DropletPopupMenuPosition.over;
    final effectiveKind = opening == null
        ? (effectivePosition == DropletPopupMenuPosition.under
              ? DropletAnchoredUnfoldKind.stretch
              : DropletAnchoredUnfoldKind.morph)
        : _unfoldKindFor(opening!);
    final canAdapt =
        panelRadius != null &&
        (triggerShape is StadiumBorder || triggerRadius != null) &&
        (groupBuilder == null ||
            (effectivePosition == DropletPopupMenuPosition.over &&
                triggerShape is StadiumBorder)) &&
        color == null &&
        surfaceTintColor == null &&
        shadowColor == null &&
        elevation == null &&
        popUpAnimationStyle == null &&
        clipBehavior == Clip.none;
    // A group transfers the whole body. Preserve its explicit material
    // even when it is clear, so opening cannot swap its optical profile.
    final effectiveMaterial =
        material != null &&
            (groupBuilder != null ||
                material!.isSolid ||
                material!.blurSigma > 0.01)
        ? material!
        : DropletPopupGlass.cardEdgeMaterial(brightness);
    return DropletAnchoredUnfold.native(
      material: effectiveMaterial,
      // The reference surface has a hairline around the *changing* outline.
      // Do not outline an explicitly styled control or paint a static box.
      rim: material == null && shape == null
          ? DropletPopupGlass.hairlineSide(brightness)
          : BorderSide.none,
      source: source,
      kind: effectiveKind,
      panelRadius: canAdapt ? panelRadius : null,
      nativeTriggerRadius: triggerRadius,
      useRootOverlay: useRootNavigator,
      nativeBuilder: (context, handle) => _Launcher<T>(
        this,
        handle,
        canAdapt && handle.ready,
        effectiveMaterial,
      ),
    );
  }
}

class _Launcher<T> extends StatefulWidget {
  const _Launcher(
    this.control,
    this.handle,
    this.optical,
    this.effectiveMaterial,
  );
  final DropletPopupMenuButton<T> control;
  final DropletNativeUnfoldHandle handle;
  final bool optical;
  final DropletMaterial effectiveMaterial;
  @override
  State<_Launcher<T>> createState() => _LauncherState<T>();
}

class _LauncherState<T> extends State<_Launcher<T>> {
  final _triggerFocus = FocusNode(debugLabel: 'Liquid popup trigger');
  bool _pushed = false;
  @override
  void dispose() {
    _triggerFocus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final c = widget.control, handle = widget.handle, optical = widget.optical;
    if (_pushed || !c.enabled || (c.groupBuilder != null && handle.active)) {
      return;
    }
    final entries = c.itemBuilder(context);
    if (entries.isEmpty) return;
    final navigator = Navigator.of(context, rootNavigator: c.useRootNavigator);
    final target = navigator.overlay!.context.findRenderObject()! as RenderBox;
    Rect? measure() {
      if (!mounted || !target.attached) return null;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      return MatrixUtils.transformRect(
        box.getTransformTo(target),
        Offset.zero & box.size,
      );
    }

    final initial = measure();
    if (initial == null) return;
    final colors = DropletPalette.of(context);
    final light = !colors.dark;
    final defaultColor = light
        ? const Color(0xe8ffffff)
        : const Color(0xd90e0f11);
    final surface = c.color ?? defaultColor;
    final fill = c.surfaceTintColor == null
        ? surface
        : Color.alphaBlend(c.surfaceTintColor!, surface);
    final route = DropletPopupRoute<T>(
      entries: entries,
      // Pointer-open action menus start neutral; the first arrow enters the list.
      keyboardOpen: HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty,
      anchor: () => measure() ?? initial,
      position: c.position ?? DropletPopupMenuPosition.over,
      alignment: c.alignment,
      preferredSide: c.preferredSide,
      matchWidth: c.matchWidth,
      offset: c.offset,
      direction: Directionality.of(context),
      initialValue: c.initialValue,
      menuPadding: c.menuPadding ?? const EdgeInsets.all(6),
      constraints:
          c.constraints ?? const BoxConstraints(minWidth: 112, maxWidth: 280),
      shape:
          c.shape ??
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: optical
                ? BorderSide.none
                : DropletPopupGlass.hairlineSide(
                    DropletTheme.brightnessOf(context),
                  ),
          ),
      fill: optical ? const Color(0x00000000) : fill,
      elevation: optical ? 0 : c.elevation ?? 8,
      shadowColor: c.shadowColor ?? const Color(0x26000000),
      clip: c.clipBehavior,
      settings: c.routeSettings,
      requestFocus: c.requestFocus,
      launchTextStyle: DefaultTextStyle.of(context).style,
      barrierLabel: DropletOverlayLabels.of(context).dismiss,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      animationStyle:
          c.popUpAnimationStyle ??
          (optical || dropletReducedMotion(context)
              ? AnimationStyle.noAnimation
              : const AnimationStyle()),
      rowBuilder: (i, entry) => optical
          ? handle.probe(
              entry,
              menuItem: false,
              fallback: colors.surfaceContainerHigh,
              index: i,
            )
          : entry,
    );
    // A group leaf requests focus in the same tap callback that opens
    // its popup. Snapshot the resolved leaf, not the previously used sibling.
    if (c.groupBuilder != null) {
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    final returnFocus = c.groupBuilder == null
        ? _triggerFocus
        : FocusManager.instance.primaryFocus;
    _pushed = true;
    if (c.enableFeedback == true) {
      SystemSound.play(SystemSoundType.click);
    }
    if (optical) {
      handle.setEntryCount(entries.length);
      handle.opened();
    }
    c.onOpened?.call();
    try {
      final value = await navigator.push<T>(route);
      if (!mounted) return;
      handle.closed();
      if (widget.control.enabled && returnFocus?.context?.mounted == true) {
        returnFocus!.requestFocus();
      }
      if (value == null) {
        widget.control.onCanceled?.call();
      } else {
        widget.control.onSelected?.call(value);
      }
    } finally {
      _pushed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.control;
    if (c.groupBuilder case final group?) {
      return group(context, c.enabled ? _open : null, widget.effectiveMaterial);
    }
    Widget target = DropletActionTarget(
      onPressed: c.enabled ? _open : null,
      focusNode: _triggerFocus,
      style:
          c.style ??
          DropletButtonStyle(
            minimumSize: WidgetStatePropertyAll(
              c.child == null ? const Size.square(48) : Size.zero,
            ),
            padding: WidgetStatePropertyAll(
              c.child == null ? c.padding : EdgeInsets.zero,
            ),
            overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
          ),
      child:
          c.child ??
          IconTheme.merge(
            data: IconThemeData(size: c.iconSize, color: c.iconColor),
            child:
                c.icon ??
                ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: c.iconSize ?? 24,
                    child: CustomPaint(
                      painter: _MorePainter(
                        c.iconColor ?? DropletPalette.of(context).onSurface,
                      ),
                    ),
                  ),
                ),
          ),
    );
    final tooltip = c.tooltip ?? (c.child == null ? 'Show menu' : '');
    if (tooltip.isNotEmpty) {
      target = DropletTooltip(label: tooltip, child: target);
    }
    return widget.handle.trigger(
      shape: c.triggerShape,
      material: c.material,
      child: target,
    );
  }
}

class _MorePainter extends CustomPainter {
  const _MorePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()..color = color;
    for (final x in [.25, .5, .75]) {
      canvas.drawCircle(
        Offset(s.width * x, s.height * .5),
        s.shortestSide * .08,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_MorePainter old) => color != old.color;
}
