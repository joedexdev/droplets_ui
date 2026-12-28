import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';

/// Keyboard and assistive input shared by the single and interval thumbs.
/// The optical body is a sibling, independent of this action surface.
class DropletThumbInput extends StatelessWidget {
  const DropletThumbInput({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onStep,
    required this.focusNode,
    this.autofocus = false,
    this.divisions,
    this.format,
    this.label,
    this.showLabel = false,
    this.child,
  });
  final double value, min, max;
  final int? divisions;
  final bool autofocus, showLabel;
  final FocusNode focusNode;
  final ValueChanged<double>? onStep;
  final String Function(double)? format;
  final String? label;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final enabled = onStep != null && max > min;
    double next(int step) {
      final count = divisions ?? 20;
      final unit = (value - min) / (max - min);
      final index = divisions == null
          ? unit * count
          : (unit * count).roundToDouble();
      return min + (max - min) * ((index + step) / count).clamp(0.0, 1.0);
    }

    String name(double x) =>
        format?.call(x) ??
        (min == max ? '0%' : '${((x - min) * 100 / (max - min)).round()}%');
    void step(int amount) {
      if (enabled) onStep!(next(amount));
    }

    final colors = DropletPalette.of(context);
    return Semantics(
      container: true,
      slider: true,
      enabled: enabled,
      value: name(value),
      increasedValue: enabled ? name(next(1)) : null,
      decreasedValue: enabled ? name(next(-1)) : null,
      onIncrease: enabled ? () => step(1) : null,
      onDecrease: enabled ? () => step(-1) : null,
      child: CallbackShortcuts(
        bindings: enabled
            ? {
                const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                    step(rtl ? 1 : -1),
                const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                    step(rtl ? -1 : 1),
                const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                    step(-1),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                    step(1),
                const SingleActivator(LogicalKeyboardKey.home): () =>
                    onStep!(min),
                const SingleActivator(LogicalKeyboardKey.end): () =>
                    onStep!(max),
                const SingleActivator(LogicalKeyboardKey.pageUp): () =>
                    step(math.max(1, (divisions ?? 20) ~/ 10)),
                const SingleActivator(LogicalKeyboardKey.pageDown): () =>
                    step(-math.max(1, (divisions ?? 20) ~/ 10)),
              }
            : const {},
        child: Focus(
          focusNode: focusNode,
          autofocus: autofocus && enabled,
          canRequestFocus: enabled,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              child ?? const SizedBox.expand(),
              if (showLabel && label != null)
                Positioned(
                  bottom: 42,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: const StadiumBorder(),
                          color: colors.onSurface,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            label!,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.surface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

double sliderValueAt(
  double x,
  double width,
  bool rtl,
  double min,
  double max,
  int? divisions,
) {
  final ratio = width <= 0 ? 0.0 : (x / width).clamp(0.0, 1.0);
  final fraction = rtl ? 1 - ratio : ratio;
  final step = divisions == null
      ? fraction
      : (fraction * divisions).round() / divisions;
  return min + (max - min) * step;
}
