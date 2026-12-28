import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_popup_primitives.dart';
import 'droplet_glyph.dart';
import 'droplet_popup_route.dart' show DropletPopupPanelMarker;

/// Placement is directional; explicit controller positions are physical offsets
/// within the trigger, as in RawMenuAnchor. The optical DropletMenuAnchor
/// owns its surface through its material, padding and shape parameters;
/// custom dropdown panels also honor this style's decoration fields.
class DropletMenuStyle {
  const DropletMenuStyle({
    this.alignment,
    this.panelAlignment,
    this.constraints,
    this.backgroundColor,
    this.padding,
    this.shape,
    this.elevation,
  });
  final AlignmentGeometry? alignment;

  /// Point on the panel placed at [alignment] on the trigger. When omitted,
  /// existing directional start-edge behavior is preserved.
  final AlignmentGeometry? panelAlignment;
  final BoxConstraints? constraints;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;
  final OutlinedBorder? shape;
  final double? elevation;
}

class _MenuTree extends InheritedWidget {
  const _MenuTree({required this.root, required super.child});
  final MenuController root;
  @override
  bool updateShouldNotify(_MenuTree old) => root != old.root;
}

/// Shared anchor and viewport-aware layout for the select, popover and menu.
/// RawMenuAnchor manages outside taps, nested menu lifetime and root overlay.
class DropletRawMenu extends StatefulWidget {
  const DropletRawMenu({
    super.key,
    required this.builder,
    required this.panel,
    this.controller,
    this.focusNode,
    this.child,
    this.onOpen,
    this.onClose,
    this.offset = Offset.zero,
    this.useRootOverlay = false,
    this.consumeOutsideTap = false,
    this.crossAxisUnconstrained = true,
    this.matchWidth = false,
    this.focusMenu = true,
    this.submenu = false,
    this.style,
    this.label,
    this.clip = Clip.none,
  });
  static void closeTree(BuildContext context, MenuController fallback) =>
      (context.getInheritedWidgetOfExactType<_MenuTree>()?.root ?? fallback)
          .close();
  final RawMenuAnchorChildBuilder? builder;
  final Widget? panel, child;
  final MenuController? controller;
  final FocusNode? focusNode;
  final VoidCallback? onOpen, onClose;
  final Offset offset;
  final DropletMenuStyle? style;
  final bool useRootOverlay,
      consumeOutsideTap,
      crossAxisUnconstrained,
      matchWidth,
      focusMenu,
      submenu;
  final String? label;
  final Clip clip;
  @override
  State<DropletRawMenu> createState() => _RawMenuState();
}

class _RawMenuState extends State<DropletRawMenu> {
  final _local = MenuController();
  final _scope = FocusScopeNode(
    debugLabel: 'Liquid menu',
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  MenuController get _menu => widget.controller ?? _local;
  bool _disposed = false;
  void _close() {
    if (_disposed) return;
    if (widget.focusMenu && _scope.hasFocus) widget.focusNode?.requestFocus();
    widget.onClose?.call();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final parent = context.dependOnInheritedWidgetOfExactType<_MenuTree>();
    return RawMenuAnchor(
      controller: _menu,
      childFocusNode: widget.focusNode,
      useRootOverlay: widget.useRootOverlay,
      consumeOutsideTaps: widget.consumeOutsideTap,
      onOpen: () {
        widget.onOpen?.call();
        if (widget.focusMenu) {
          final keyboardOpen =
              HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _menu.isOpen && !_scope.hasFocus) {
              final nodes = _scope.traversalDescendants;
              if (keyboardOpen && nodes.isNotEmpty) {
                nodes.first.requestFocus();
              } else {
                _scope.requestFocus();
              }
            }
          });
        }
      },
      onClose: _close,
      builder: widget.builder,
      child: widget.child,
      overlayBuilder: (context, info) {
        final style = widget.style;
        final insets =
            MediaQuery.paddingOf(context) + MediaQuery.viewInsetsOf(context);
        final clip = widget.clip;
        Widget content = IntrinsicWidth(
          child: widget.panel ?? const SizedBox.shrink(),
        );
        if (clip != Clip.none) {
          content = ClipRect(clipBehavior: clip, child: content);
        }
        return CustomSingleChildLayout(
          delegate: _MenuPlacement(
            info,
            widget.offset,
            direction,
            widget.submenu ? insets + const EdgeInsets.all(8) : insets,
            widget.submenu,
            widget.crossAxisUnconstrained,
            widget.matchWidth,
            style?.alignment,
            style?.panelAlignment,
          ),
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            consumeOutsideTaps: widget.consumeOutsideTap,
            onTapOutside: (_) => _menu.close(),
            child: _MenuTree(
              root: parent?.root ?? _menu,
              child: Semantics(
                label: widget.label,
                role: SemanticsRole.menu,
                explicitChildNodes: true,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape):
                        _menu.close,
                    if (widget.focusMenu) ...{
                      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                          _scope.nextFocus(),
                      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                          _scope.previousFocus(),
                      if (widget.submenu)
                        SingleActivator(
                          direction == TextDirection.ltr
                              ? LogicalKeyboardKey.arrowLeft
                              : LogicalKeyboardKey.arrowRight,
                        ): _menu.close,
                    },
                  },
                  child: FocusScope(
                    node: _scope,
                    skipTraversal: true,
                    child: FocusTraversalGroup(
                      policy: WidgetOrderTraversalPolicy(),
                      child: DropletPopupPanelMarker(
                        child: ConstrainedBox(
                          constraints:
                              style?.constraints ?? const BoxConstraints(),
                          child: SingleChildScrollView(
                            primary: false,
                            clipBehavior: clip,
                            child: content,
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
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _scope.dispose();
    super.dispose();
  }
}

class _MenuPlacement extends SingleChildLayoutDelegate {
  const _MenuPlacement(
    this.info,
    this.offset,
    this.dir,
    this.insets,
    this.submenu,
    this.unconstrained,
    this.matchWidth,
    this.alignment,
    this.panelAlignment,
  );
  final RawMenuOverlayInfo info;
  final Offset offset;
  final TextDirection dir;
  final EdgeInsets insets;
  final bool submenu, unconstrained, matchWidth;
  final AlignmentGeometry? alignment, panelAlignment;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) {
    final safe = c.loosen().deflate(insets);
    if (matchWidth) {
      final width = math.min(safe.maxWidth, info.anchorRect.width);
      return safe.copyWith(minWidth: width, maxWidth: width);
    }
    return unconstrained
        ? safe
        : safe.copyWith(
            maxWidth: math.min(safe.maxWidth, info.anchorRect.width),
          );
  }

  @override
  Offset getPositionForChild(Size size, Size panel) {
    final a = info.anchorRect;
    final rtl = dir == TextDirection.rtl;
    final align =
        alignment ??
        (submenu
            ? AlignmentDirectional.topEnd
            : AlignmentDirectional.bottomStart);
    final p = info.position != null
        ? a.topLeft + info.position!
        : align.resolve(dir).withinRect(a);
    final panelPoint = panelAlignment?.resolve(dir).alongSize(panel);
    double x = info.position != null
        ? p.dx
        : p.dx -
              (panelPoint?.dx ?? (rtl ? panel.width : 0)) +
              (rtl && align is AlignmentDirectional ? -offset.dx : offset.dx);
    double y = info.position != null
        ? p.dy
        : p.dy + offset.dy - (panelPoint?.dy ?? 0);
    final maxX = math.max(insets.left, size.width - insets.right - panel.width),
        maxY = math.max(insets.top, size.height - insets.bottom - panel.height);
    if (submenu && (x < insets.left || x > maxX)) {
      final other = rtl
          ? a.right + offset.dx
          : a.left - panel.width - offset.dx;
      if (other >= insets.left && other <= maxX) x = other;
    }
    // A submenu near the bottom is pushed up on the same side of its row.
    // A vertically opening root flips to the opposite edge when its preferred
    // edge overflows the viewport. Only flip panels that actually sit beyond
    // the trigger; centred or custom overlapping placements keep their anchor.
    if (!submenu) {
      final sitsBelow = y >= a.bottom - .5;
      final sitsAbove = y + panel.height <= a.top + .5;
      if (sitsBelow &&
          y > maxY &&
          a.top - panel.height - offset.dy >= insets.top) {
        y = a.top - panel.height - offset.dy;
      } else if (sitsAbove &&
          y < insets.top &&
          a.bottom - offset.dy + panel.height <= size.height - insets.bottom) {
        y = a.bottom - offset.dy;
      }
    }
    return Offset(x.clamp(insets.left, maxX), y.clamp(insets.top, maxY));
  }

  @override
  bool shouldRelayout(_MenuPlacement old) =>
      info.anchorRect != old.info.anchorRect ||
      info.position != old.info.position ||
      offset != old.offset ||
      dir != old.dir ||
      insets != old.insets ||
      submenu != old.submenu ||
      unconstrained != old.unconstrained ||
      matchWidth != old.matchWidth ||
      alignment != old.alignment ||
      panelAlignment != old.panelAlignment;
}

class DropletMenuItemButton extends StatelessWidget {
  const DropletMenuItemButton({
    super.key,
    required this.child,
    this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.closeOnActivate = true,
    this.checked,
    this.inMutuallyExclusiveGroup = false,
    this.leadingIcon,
    this.trailingIcon,
    this.style,
    this.shortcut,
    this.onHover,
  });
  final Widget child;
  final Widget? leadingIcon, trailingIcon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool autofocus, closeOnActivate;

  /// A checked menu row is exposed as a checkbox, or as a radio option when
  /// mutually exclusive. Ordinary action rows leave [checked] null.
  final bool? checked;
  final bool inMutuallyExclusiveGroup;
  final DropletButtonStyle? style;
  final MenuSerializableShortcut? shortcut;
  final ValueChanged<bool>? onHover;
  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final defaults = DropletButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14),
      ),
      alignment: AlignmentDirectional.centerStart,
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      textStyle: const WidgetStatePropertyAll(DropletPopupGlass.rowTextStyle),
      foregroundColor: WidgetStatePropertyAll(
        DropletPopupGlass.rowInk(dark, onPressed != null),
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.any(
              (v) =>
                  v == WidgetState.pressed ||
                  v == WidgetState.focused ||
                  v == WidgetState.hovered,
            )
            ? (dark ? const Color(0x1fffffff) : const Color(0x14000000))
            : const Color(0x00000000),
      ),
    );
    final binding = shortcut;
    final shortcutLabel = binding is SingleActivator
        ? [
            if (binding.control) 'Ctrl',
            if (binding.meta) '⌘',
            if (binding.alt) 'Alt',
            if (binding.shift) 'Shift',
            binding.trigger.keyLabel,
          ].join('+')
        : null;
    return Semantics(
      role: checked == null
          ? SemanticsRole.menuItem
          : inMutuallyExclusiveGroup
          ? SemanticsRole.menuItemRadio
          : SemanticsRole.menuItemCheckbox,
      checked: checked,
      inMutuallyExclusiveGroup: checked == null
          ? null
          : inMutuallyExclusiveGroup,
      child: DropletActionTarget(
        onHover: onHover,
        onPressed: onPressed == null
            ? null
            : () {
                if (closeOnActivate) {
                  (context.getInheritedWidgetOfExactType<_MenuTree>()?.root ??
                          MenuController.maybeOf(context))
                      ?.close();
                }
                onPressed?.call();
              },
        focusNode: focusNode,
        autofocus: autofocus,
        style: style?.merge(defaults) ?? defaults,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingIcon != null) ...[
              leadingIcon!,
              const SizedBox(width: 10),
            ],
            Flexible(
              // Grow only when a finite panel width exists. This leaves the
              // check/shortcut on the trailing edge without requiring a
              // bounded flex when the row is intrinsically measured.
              child: trailingIcon != null || shortcutLabel != null
                  ? Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: child,
                    )
                  : child,
            ),
            if (trailingIcon != null || shortcutLabel != null) ...[
              const SizedBox(width: 12),
              if (trailingIcon != null) trailingIcon! else Text(shortcutLabel!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Uses native pointer hover timing but never schedules a delayed open from a
/// touch focus event. A tap that already opened the panel cannot reopen it.
class DropletSubmenuButton extends StatefulWidget {
  const DropletSubmenuButton({
    super.key,
    required this.child,
    this.panel,
    this.menuChildren = const [],
    this.controller,
    this.focusNode,
    this.leadingIcon,
    this.offset = Offset.zero,
    this.hoverOpenDelay = const Duration(milliseconds: 180),
    this.onOpen,
    this.onClose,
  });
  final Widget child;
  final Widget? panel;
  final List<Widget> menuChildren;
  final Widget? leadingIcon;
  final MenuController? controller;
  final FocusNode? focusNode;
  final Offset offset;
  final Duration hoverOpenDelay;
  final VoidCallback? onOpen, onClose;
  @override
  State<DropletSubmenuButton> createState() => _SubmenuButtonState();
}

class _SubmenuButtonState extends State<DropletSubmenuButton> {
  final _local = MenuController();
  final _focus = FocusNode(debugLabel: 'Liquid submenu trigger');
  Timer? _timer;
  void _open() {
    final menu = widget.controller ?? _local;
    if (mounted && !menu.isOpen) menu.open();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return DropletRawMenu(
      controller: widget.controller ?? _local,
      focusNode: widget.focusNode ?? _focus,
      onOpen: widget.onOpen,
      onClose: widget.onClose,
      submenu: true,
      panel:
          widget.panel ??
          DecoratedBox(
            decoration: BoxDecoration(
              color: DropletPalette.of(context).surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.menuChildren,
              ),
            ),
          ),
      offset: widget.offset,
      builder: (context, menu, child) => CallbackShortcuts(
        bindings: {
          SingleActivator(
            rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight,
          ): _open,
        },
        child: DropletMenuItemButton(
          focusNode: widget.focusNode ?? _focus,
          closeOnActivate: false,
          onPressed: _open,
          onHover: (inside) {
            _timer?.cancel();
            if (inside && !menu.isOpen) {
              _timer = Timer(widget.hoverOpenDelay, _open);
            }
          },
          leadingIcon: widget.leadingIcon,
          trailingIcon: DropletSymbol(
            rtl ? DropletGlyph.left : DropletGlyph.right,
            size: 16,
          ),
          child: widget.child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }
}
