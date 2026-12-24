import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../theme/liquid_theme.dart';

/// Native anchored menu with a single optical panel. MenuItemButton and
/// SubmenuButton retain their native focus traversal, selection and dismissal.
/// Native collision handling, scrolling and overlay ownership are unchanged.
/// Like MenuAnchor, menu content must support intrinsic width measurement.
///
/// The shared panel samples its actual overlay backdrop; it does not borrow
/// a scene captured inside the anchor's subtree. Nested submenus use their
/// native Material panels unless separately composed with liquid surfaces.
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
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
    this.padding = const EdgeInsets.all(4),
  });

  final List<Widget> menuChildren;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final MenuAnchorChildBuilder? builder;
  final Widget? child;
  final MenuStyle? style;
  final Offset alignmentOffset;
  final bool consumeOutsideTap, useRootOverlay, crossAxisUnconstrained;
  final VoidCallback? onOpen, onClose;
  final String? semanticLabel;
  final LiquidMaterial? material;
  final OutlinedBorder shape;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final liquidTheme = LiquidTheme.of(context);
    final colors = Theme.of(context).colorScheme;
    final panelMaterial =
        material ??
        LiquidMaterial.frosted.copyWith(
          tint: colors.surfaceContainerHigh.withValues(alpha: .86),
        );
    return MenuAnchor(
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
      style: (style ?? const MenuStyle()).copyWith(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(shape),
      ),
      // The native panel computes intrinsic width before layout. Avoid a
      // LayoutBuilder here; LiquidSurface's normal layout supports this path.
      menuChildren: [
        if (menuChildren.isNotEmpty)
          LiquidTheme(
            data: liquidTheme,
            child: LiquidSurface(
              shape: shape,
              material: panelMaterial,
              renderer: .backdrop,
              padding: padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: menuChildren,
              ),
            ),
          ),
      ],
      child: child,
    );
  }
}

/// A non-modal anchored glass panel for arbitrary content. Uses the same
/// native MenuAnchor viewport placement and outside/Escape dismissal.
/// The caller may close it with its MenuController. For forms that require
/// modal focus trapping or a keyboard-aware full route, use LiquidDialog.
/// A finite maximum width becomes the preferred panel content width, clamped
/// by the native overlay viewport. Give scrollable content a bounded height.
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
  });

  final MenuAnchorChildBuilder builder;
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

  @override
  Widget build(BuildContext context) => LiquidMenuAnchor(
    builder: builder,
    controller: controller,
    childFocusNode: childFocusNode,
    alignmentOffset: alignmentOffset,
    onOpen: onOpen,
    onClose: onClose,
    consumeOutsideTap: consumeOutsideTap,
    useRootOverlay: useRootOverlay,
    semanticLabel: semanticLabel,
    material: material,
    padding: padding,
    menuChildren: [
      ConstrainedBox(
        constraints: constraints.hasBoundedWidth
            ? constraints.tighten(width: constraints.maxWidth)
            : constraints,
        child: content,
      ),
    ],
    child: child,
  );
}
