import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';
import 'liquid_raw_menu.dart';
export 'liquid_raw_menu.dart'
    show LiquidMenuStyle, LiquidMenuItemButton, LiquidSubmenuButton;

import '../foundation/liquid_anchored_unfold_geometry.dart';
import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import 'liquid_anchored_unfold.dart';
import 'liquid_popup_primitives.dart';

/// Widgets-native anchored menu with one optical panel. [LiquidMenuItemButton]
/// and [LiquidSubmenuButton] share focus, selection and dismissal through
/// RawMenuAnchor. Menu content must support intrinsic width measurement.
///
/// With a suitable captured background, one optical outline grows in the
/// direction of the actual native panel. Without it the panel samples its
/// own overlay backdrop. Nested submenus are independent Widgets overlays.
class LiquidMenuAnchor extends StatelessWidget {
  const LiquidMenuAnchor({
    super.key,
    required this.menuChildren,
    this.controller,
    this.childFocusNode,
    this.builder,
    this.child,
    this.style,
    this.alignmentOffset = Offset.zero,
    this.consumeOutsideTap = false,
    this.useRootOverlay = false,
    this.crossAxisUnconstrained = true,
    this.onOpen,
    this.onClose,
    this.semanticLabel,
    this.material,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(24)),
    ),
    this.padding = const EdgeInsets.all(6),
    this.source,
  });

  final List<Widget> menuChildren;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final RawMenuAnchorChildBuilder? builder;
  final Widget? child;
  final LiquidMenuStyle? style;
  final Offset alignmentOffset;
  final bool consumeOutsideTap, useRootOverlay, crossAxisUnconstrained;
  final VoidCallback? onOpen, onClose;
  final String? semanticLabel;
  final LiquidMaterial? material;
  final OutlinedBorder shape;
  final EdgeInsetsGeometry padding;

  /// Optional image region mapped to the selected overlay. Otherwise the
  /// surrounding LiquidScene must cover both anchor and menu.
  final LiquidImageSource? source;

  @override
  Widget build(BuildContext context) {
    final brightness = LiquidTheme.brightnessOf(context);
    final panelMaterial =
        material ?? LiquidPopupGlass.cardEdgeMaterial(brightness);
    return LiquidAnchoredUnfold(
      controller: controller,
      childFocusNode: childFocusNode,
      builder: builder,
      alignmentOffset: alignmentOffset,
      consumeOutsideTap: consumeOutsideTap,
      useRootOverlay: useRootOverlay,
      crossAxisUnconstrained: crossAxisUnconstrained,
      onOpen: onOpen,
      onClose: onClose,
      semanticLabel: semanticLabel,
      style: style,
      shape: shape,
      padding: padding,
      material: panelMaterial,
      rim: material == null
          ? LiquidPopupGlass.hairlineSide(brightness)
          : BorderSide.none,
      source: source,
      kind: LiquidAnchoredUnfoldKind.grow,
      panelRadius: liquidUnfoldUniformRadius(shape, Directionality.of(context)),
      content: menuChildren.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: menuChildren,
            ),
      child: child,
    );
  }
}

/// A non-modal anchored glass panel for arbitrary content. Uses the same
/// Widgets viewport placement and outside/Escape dismissal.
/// The caller may close it with its MenuController. For forms that require
/// modal focus trapping or a keyboard-aware full route, use LiquidDialog.
/// A finite maximum width becomes the preferred panel content width, clamped
/// by the native overlay viewport. Give scrollable content a bounded height.
/// With a surrounding LiquidScene whose capture covers the native panel,
/// or an explicit [source] mapped to the selected overlay, one cohesive
/// optical body unfolds from the trigger and returns after dismissal.
/// Unsupported materials, transforms, source bounds and reduced motion keep
/// the native anchored panel. No foreground content is captured as glass.
class LiquidPopover extends StatelessWidget {
  const LiquidPopover({
    super.key,
    required this.builder,
    required this.content,
    this.controller,
    this.childFocusNode,
    this.child,
    this.constraints = const BoxConstraints(maxWidth: 320),
    this.padding = const EdgeInsets.all(16),
    this.material,
    this.alignmentOffset = Offset.zero,
    this.onOpen,
    this.onClose,
    this.consumeOutsideTap = false,
    this.useRootOverlay = false,
    this.semanticLabel,
    this.source,
  });

  final RawMenuAnchorChildBuilder builder;
  final Widget content;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final Widget? child;
  final BoxConstraints constraints;
  final EdgeInsetsGeometry padding;
  final LiquidMaterial? material;
  final Offset alignmentOffset;
  final VoidCallback? onOpen, onClose;
  final bool consumeOutsideTap, useRootOverlay;
  final String? semanticLabel;
  final LiquidImageSource? source;

  @override
  Widget build(BuildContext context) {
    final brightness = LiquidTheme.brightnessOf(context);
    return LiquidAnchoredUnfold(
      builder: builder,
      controller: controller,
      childFocusNode: childFocusNode,
      alignmentOffset: alignmentOffset,
      onOpen: onOpen,
      onClose: onClose,
      consumeOutsideTap: consumeOutsideTap,
      useRootOverlay: useRootOverlay,
      semanticLabel: semanticLabel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(26)),
      ),
      material: material ?? LiquidPopupGlass.cardEdgeMaterial(brightness),
      rim: material == null
          ? LiquidPopupGlass.hairlineSide(brightness)
          : BorderSide.none,
      padding: padding,
      source: source,
      content: ConstrainedBox(
        constraints: constraints.hasBoundedWidth
            ? constraints.tighten(width: constraints.maxWidth)
            : constraints,
        child: content,
      ),
      child: child,
    );
  }
}
