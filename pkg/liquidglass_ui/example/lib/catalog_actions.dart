import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

import 'catalog_appearance.dart';

/// Style tokens shared by documentation actions and diagnostic controls.
LiquidButtonStyle catalogActionStyle({
  Color? foregroundColor,
  Color? disabledForegroundColor,
  Color? backgroundColor,
  Color? disabledBackgroundColor,
  Size? minimumSize,
  EdgeInsetsGeometry? padding,
  AlignmentGeometry? alignment,
  OutlinedBorder? shape,
  TextStyle? textStyle,
  BorderSide? side,
}) {
  WidgetStateProperty<Color?>? color(Color? enabled, Color? disabled) =>
      enabled == null && disabled == null
      ? null
      : WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.disabled) ? disabled ?? enabled : enabled,
        );
  return LiquidButtonStyle(
    foregroundColor: color(foregroundColor, disabledForegroundColor),
    backgroundColor: color(backgroundColor, disabledBackgroundColor),
    minimumSize: minimumSize == null
        ? null
        : WidgetStatePropertyAll(minimumSize),
    padding: padding == null ? null : WidgetStatePropertyAll(padding),
    textStyle: textStyle == null ? null : WidgetStatePropertyAll(textStyle),
    shape: shape == null ? null : WidgetStatePropertyAll(shape),
    side: side == null ? null : WidgetStatePropertyAll(side),
    alignment: alignment,
  );
}

/// Ordinary documentation controls: only Widgets paint their backgrounds,
/// borders and text. Optical demos retain the real Liquid widgets separately.
class CatalogChromeButton extends StatefulWidget {
  const CatalogChromeButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
    this.tooltip,
    this.bordered = false,
    this.iconOnly = false,
  });

  CatalogChromeButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    LiquidButtonStyle? style,
    bool bordered = true,
  }) : this(
         key: key,
         onPressed: onPressed,
         style: style,
         bordered: bordered,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             icon,
             const SizedBox(width: 7),
             Flexible(child: label),
           ],
         ),
       );

  final VoidCallback? onPressed;
  final Widget child;
  final LiquidButtonStyle? style;
  final String? tooltip;
  final bool bordered, iconOnly;

  @override
  State<CatalogChromeButton> createState() => _CatalogChromeButtonState();
}

class CatalogChromeIconButton extends CatalogChromeButton {
  const CatalogChromeIconButton({
    super.key,
    required super.onPressed,
    required Widget icon,
    super.tooltip,
    super.style,
    super.bordered,
  }) : super(iconOnly: true, child: icon);
}

class _CatalogChromeButtonState extends State<CatalogChromeButton> {
  bool _focused = false, _hovered = false, _pressed = false;
  bool get _enabled => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final states = <WidgetState>{
      if (!_enabled) WidgetState.disabled,
      if (_focused) WidgetState.focused,
      if (_hovered) WidgetState.hovered,
      if (_pressed) WidgetState.pressed,
    };
    final style = widget.style;
    final foreground =
        style?.foregroundColor?.resolve(states) ??
        (_enabled ? colors.foreground : colors.secondaryInk);
    final background =
        style?.backgroundColor?.resolve(states) ??
        (widget.bordered ? colors.surface : CatalogAppearance.transparent);
    final overlay =
        style?.overlayColor?.resolve(states) ??
        colors.foreground.withValues(
          alpha: _pressed
              ? .10
              : _hovered
              ? .055
              : 0,
        );
    final side = _enabled && _focused
        ? BorderSide(color: foreground.withValues(alpha: .70), width: 1.5)
        : style?.side?.resolve(states) ??
              (widget.bordered
                  ? BorderSide(color: colors.boundary)
                  : BorderSide.none);
    final shape =
        (style?.shape?.resolve(states) ??
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)))
            .copyWith(side: side);
    final size =
        style?.minimumSize?.resolve(states) ??
        (widget.iconOnly ? const Size(44, 44) : const Size(0, 40));
    final content = Semantics(
      button: true,
      enabled: _enabled,
      label: widget.tooltip,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: size.width,
              minHeight: size.height,
            ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: Color.alphaBlend(overlay, background),
                shape: shape,
              ),
              child: Padding(
                padding:
                    style?.padding?.resolve(states) ??
                    (widget.iconOnly
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          )),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  alignment: style?.alignment ?? Alignment.center,
                  child: IconTheme.merge(
                    data: IconThemeData(color: foreground),
                    child: DefaultTextStyle.merge(
                      style:
                          (style?.textStyle?.resolve(states) ??
                                  const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ))
                              .copyWith(color: foreground),
                      child: widget.tooltip == null
                          ? widget.child
                          : ExcludeSemantics(child: widget.child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.tooltip == null
        ? content
        : LiquidTooltip(label: widget.tooltip!, child: content);
  }
}

/// Documentation header with a solid background, not an optical stage.
class CatalogChromeHeader extends StatelessWidget {
  const CatalogChromeHeader({
    super.key,
    this.leading,
    required this.title,
    this.actions = const [],
    this.toolbarHeight = 64,
  });
  final Widget? leading;
  final Widget title;
  final List<Widget> actions;
  final double toolbarHeight;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.boundary)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: toolbarHeight,
          child: NavigationToolbar(
            centerMiddle: false,
            middleSpacing: 16,
            leading: leading == null
                ? null
                : SizedBox(width: 56, child: leading),
            middle: DefaultTextStyle.merge(
              style: TextStyle(
                color: colors.foreground,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
              child: title,
            ),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
        ),
      ),
    );
  }
}

class CatalogIndexLink extends StatelessWidget {
  const CatalogIndexLink({
    super.key,
    required this.title,
    this.trailing,
    this.subtitle,
    this.onTap,
  });
  final Widget title;
  final Widget? trailing, subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => CatalogChromeButton(
    onPressed: onTap,
    style: catalogActionStyle(
      minimumSize: const Size(double.infinity, 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, ?subtitle],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class CatalogToggle extends StatelessWidget {
  const CatalogToggle({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, ?subtitle],
          ),
        ),
        LiquidSwitch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

class CatalogRule extends StatelessWidget {
  const CatalogRule({
    super.key,
    this.vertical = false,
    this.color,
    this.extent = 1,
    this.thickness = 1,
  });
  final bool vertical;
  final double extent, thickness;
  final Color? color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: vertical ? extent : null,
    height: vertical ? null : extent,
    child: Center(
      child: SizedBox(
        width: vertical ? thickness : double.infinity,
        height: vertical ? double.infinity : thickness,
        child: ColoredBox(
          color: color ?? CatalogAppearance.of(context).boundary,
        ),
      ),
    ),
  );
}

/// The selectable Markdown view uses real SelectableRegion operations; keyboard
/// shortcuts remain managed by Flutter and the same toolbar is available on tap.
class CatalogSelectionMenu extends StatelessWidget {
  const CatalogSelectionMenu({super.key, required this.region});
  final SelectableRegionState region;
  @override
  Widget build(BuildContext context) {
    final anchors = region.contextMenuAnchors;
    return CustomSingleChildLayout(
      delegate: TextSelectionToolbarLayoutDelegate(
        anchorAbove: anchors.primaryAnchor,
        anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: CatalogAppearance.of(context).surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: CatalogAppearance.of(context).boundary),
        ),
        child: Wrap(
          children: [
            for (final item in region.contextMenuButtonItems)
              CatalogChromeButton(
                onPressed: item.onPressed,
                child: Text(
                  item.label ??
                      switch (item.type) {
                        ContextMenuButtonType.copy => 'Copy',
                        ContextMenuButtonType.selectAll => 'Select all',
                        _ => item.type.name,
                      },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
