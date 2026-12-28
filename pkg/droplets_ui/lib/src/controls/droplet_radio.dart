import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../theme/droplet_theme.dart';
import 'droplet_control_surface.dart';

/// A glass-backed radio registered with the ancestor Flutter `RadioGroup<T>`.
/// The group owns selection, keyboard traversal and change notification.
/// No local groupValue/onChanged state is maintained.
class DropletRadio<T> extends StatefulWidget {
  const DropletRadio({
    super.key,
    required this.value,
    this.enabled,
    this.toggleable = false,
    this.activeColor,
    this.fillColor,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.material,
  });

  final T value;
  final bool? enabled;
  final bool toggleable, autofocus;
  final Color? activeColor;
  final WidgetStateProperty<Color?>? fillColor;
  final FocusNode? focusNode;
  final String? semanticLabel;
  final DropletMaterial? material;

  @override
  State<DropletRadio<T>> createState() => _DropletRadioState<T>();
}

class _DropletRadioState<T> extends State<DropletRadio<T>> {
  FocusNode? _owned;
  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final registry = RadioGroup.maybeOf<T>(context);
    final enabled = registry != null && (widget.enabled ?? true);
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final contrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final ink = dark ? const Color(0xffffffff) : const Color(0xff000000);
    final radio = RawRadio<T>(
      value: widget.value,
      enabled: enabled,
      toggleable: widget.toggleable,
      groupRegistry: registry,
      focusNode: widget.focusNode ?? (_owned ??= FocusNode()),
      autofocus: widget.autofocus,
      mouseCursor: WidgetStatePropertyAll(
        enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      ),
      builder: (context, state) {
        final states = state.states;
        final active = states.contains(WidgetState.selected);
        final color =
            widget.fillColor?.resolve(states) ??
            (!enabled
                ? ink.withValues(alpha: .38)
                : active
                ? widget.activeColor ??
                      (contrast ? ink : const Color(0xff3291ff))
                : ink.withValues(alpha: contrast ? 1 : .64));
        return SizedBox.square(
          dimension: 48,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: states.contains(WidgetState.hovered)
                  ? color.withValues(alpha: .08)
                  : null,
              shape: CircleBorder(
                side: states.contains(WidgetState.focused)
                    ? BorderSide(color: ink, width: 2)
                    : BorderSide.none,
              ),
            ),
            child: Center(
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
                alignment: Alignment.center,
                child: active
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
    return DropletControlSurface(
      material: widget.material,
      shape: const StadiumBorder(),
      child: widget.semanticLabel == null
          ? radio
          : MergeSemantics(
              child: Semantics(label: widget.semanticLabel, child: radio),
            ),
    );
  }
}
