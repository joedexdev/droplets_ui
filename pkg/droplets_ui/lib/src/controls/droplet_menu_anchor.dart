import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_raw_menu.dart';
export 'droplet_raw_menu.dart'
    show DropletMenuStyle, DropletMenuItemButton, DropletSubmenuButton;

import '../foundation/droplet_anchored_unfold_geometry.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import 'droplet_anchored_unfold.dart';
import 'droplet_popup_primitives.dart';
import 'droplet_popup_route.dart' show DropletPopupSide;
export 'droplet_popup_route.dart' show DropletPopupSide;

/// How an anchored popup's optical body opens, mirrored from the pinned
/// popup engine's three outline families.
enum DropletPopupOpening { morph, grow, stretch }

DropletAnchoredUnfoldKind _unfoldKind(DropletPopupOpening opening) =>
    switch (opening) {
      DropletPopupOpening.morph => DropletAnchoredUnfoldKind.morph,
      DropletPopupOpening.grow => DropletAnchoredUnfoldKind.grow,
      DropletPopupOpening.stretch => DropletAnchoredUnfoldKind.stretch,
    };

/// Merge a preferred side into an explicit style without discarding the
/// caller's other decoration fields. The panel is anchored at the trigger's
/// facing edge: its top at the trigger's bottom for [DropletPopupSide.bottom]
/// and its bottom at the trigger's top for [DropletPopupSide.top]. An explicit
/// [DropletMenuStyle.alignment] owns placement and is left untouched.
DropletMenuStyle _sideStyle(DropletMenuStyle? style, DropletPopupSide side) {
  final top = side == DropletPopupSide.top;
  final explicitAlignment = style?.alignment != null;
  return DropletMenuStyle(
    alignment:
        style?.alignment ??
        (top
            ? AlignmentDirectional.topStart
            : AlignmentDirectional.bottomStart),
    panelAlignment:
        style?.panelAlignment ??
        (explicitAlignment
            ? null
            : (top
                  ? AlignmentDirectional.bottomStart
                  : AlignmentDirectional.topStart)),
    constraints: style?.constraints,
    backgroundColor: style?.backgroundColor,
    padding: style?.padding,
    shape: style?.shape,
    elevation: style?.elevation,
  );
}

/// Widgets-native anchored menu with one optical panel. [DropletMenuItemButton]
/// and [DropletSubmenuButton] share focus, selection and dismissal through
/// RawMenuAnchor. Menu content must support intrinsic width measurement.
///
/// With a suitable captured background, one optical outline grows in the
/// direction of the actual native panel. Without it the panel samples its
/// own overlay backdrop. Nested submenus are independent Widgets overlays.
class DropletMenuAnchor extends StatelessWidget {
  const DropletMenuAnchor({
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
    this.opening = DropletPopupOpening.grow,
    this.preferredSide = DropletPopupSide.bottom,
    this.matchWidth = false,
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
  final DropletMenuStyle? style;
  final Offset alignmentOffset;
  final bool consumeOutsideTap, useRootOverlay, crossAxisUnconstrained;
  final VoidCallback? onOpen, onClose;
  final String? semanticLabel;
  final DropletMaterial? material;
  final OutlinedBorder shape;
  final EdgeInsetsGeometry padding;

  /// The outline family the panel grows with; [DropletPopupOpening.grow]
  /// keeps the current default menu behaviour.
  final DropletPopupOpening opening;

  /// Preferred edge, flipped by the overlay when there is no room.
  final DropletPopupSide preferredSide;

  /// Constrain the panel to the trigger's width (edge-on-edge), like an
  /// `over`-edge popover. Purely a size hint; the viewport still wins.
  final bool matchWidth;

  /// Optional image region mapped to the selected overlay. Otherwise the
  /// surrounding DropletScene must cover both anchor and menu.
  final DropletImageSource? source;

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final panelMaterial =
        material ?? DropletPopupGlass.cardEdgeMaterial(brightness);
    return DropletAnchoredUnfold(
      controller: controller,
      childFocusNode: childFocusNode,
      builder: builder,
      alignmentOffset: alignmentOffset,
      consumeOutsideTap: consumeOutsideTap,
      useRootOverlay: useRootOverlay,
      crossAxisUnconstrained: crossAxisUnconstrained,
      matchWidth: matchWidth,
      onOpen: onOpen,
      onClose: onClose,
      semanticLabel: semanticLabel,
      style: _sideStyle(style, preferredSide),
      shape: shape,
      padding: padding,
      material: panelMaterial,
      rim: material == null
          ? DropletPopupGlass.hairlineSide(brightness)
          : BorderSide.none,
      source: source,
      kind: _unfoldKind(opening),
      panelRadius: dropletUnfoldUniformRadius(
        shape,
        Directionality.of(context),
      ),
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
/// modal focus trapping or a keyboard-aware full route, use DropletDialog.
/// A finite maximum width becomes the preferred panel content width, clamped
/// by the native overlay viewport. Give scrollable content a bounded height.
/// With a surrounding DropletScene whose capture covers the native panel,
/// or an explicit [source] mapped to the selected overlay, one cohesive
/// optical body unfolds from the trigger and returns after dismissal.
/// Unsupported materials, transforms, source bounds and reduced motion keep
/// the native anchored panel. No foreground content is captured as glass.
class DropletPopover extends StatelessWidget {
  const DropletPopover({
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
    this.opening = DropletPopupOpening.morph,
    this.preferredSide = DropletPopupSide.bottom,
    this.matchWidth = false,
    this.cornerRadius = 26,
  }) : assert(cornerRadius >= 0 && cornerRadius < double.infinity);

  final RawMenuAnchorChildBuilder builder;
  final Widget content;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final Widget? child;
  final BoxConstraints constraints;
  final EdgeInsetsGeometry padding;
  final DropletMaterial? material;
  final Offset alignmentOffset;
  final VoidCallback? onOpen, onClose;
  final bool consumeOutsideTap, useRootOverlay;
  final String? semanticLabel;
  final DropletImageSource? source;

  /// The outline family the body grows with; [DropletPopupOpening.morph]
  /// keeps the current default popover behaviour.
  final DropletPopupOpening opening;

  /// Preferred edge, flipped by the overlay when there is no room.
  final DropletPopupSide preferredSide;

  /// Constrain the popover to the trigger's width (edge-on-edge).
  final bool matchWidth;

  /// Radius shared by the popup outline and its optical panel.
  final double cornerRadius;

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    return DropletAnchoredUnfold(
      builder: builder,
      controller: controller,
      childFocusNode: childFocusNode,
      alignmentOffset: alignmentOffset,
      onOpen: onOpen,
      onClose: onClose,
      consumeOutsideTap: consumeOutsideTap,
      useRootOverlay: useRootOverlay,
      crossAxisUnconstrained: !matchWidth,
      matchWidth: matchWidth,
      style: _sideStyle(null, preferredSide),
      semanticLabel: semanticLabel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(cornerRadius)),
      ),
      panelRadius: cornerRadius,
      material: material ?? DropletPopupGlass.cardEdgeMaterial(brightness),
      rim: material == null
          ? DropletPopupGlass.hairlineSide(brightness)
          : BorderSide.none,
      padding: padding,
      source: source,
      kind: _unfoldKind(opening),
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
