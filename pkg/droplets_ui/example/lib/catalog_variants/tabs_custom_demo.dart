import '../catalog_appearance.dart';

import 'dart:async';

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_rolling_number.dart';

/// Pinned example: glass-tabs-custom. Native RawRadio options own selection
/// and keyboard focus. A public DropletAnimatedLens travels behind ordinary text.
class TabsCustomDemo extends StatefulWidget {
  const TabsCustomDemo({super.key});

  @override
  State<TabsCustomDemo> createState() => _TabsCustomDemoState();
}

class _TabsCustomDemoState extends State<TabsCustomDemo> {
  String _plan = 'Yearly';
  static const _plans = ['Monthly', 'Yearly'];
  final _focus = {for (final plan in _plans) plan: FocusNode()};
  Timer? _hold;
  int? _pointer;
  String? _preview;

  // Observe the hold without joining the radio's gesture arena.
  void _begin(PointerDownEvent event, String plan) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    _pointer = event.pointer;
    void preview() => setState(() => _preview = plan);
    if (_plan == plan) {
      preview();
    } else {
      _hold = Timer(const Duration(milliseconds: 100), preview);
    }
  }

  void _end(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _hold?.cancel();
    _pointer = null;
    if (_preview != null) setState(() => _preview = null);
  }

  @override
  void dispose() {
    _hold?.cancel();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    final widths = [
      for (final plan in _plans)
        (() {
          final painter = TextPainter(
            text: TextSpan(text: plan, style: labelStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final width = painter.width + 56;
          painter.dispose();
          return width;
        })(),
    ];
    return SizedBox(
      width: widths.reduce((a, b) => a + b) + 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReferenceRollingNumber(
            text: _plan == 'Yearly' ? r'$96' : r'$12',
            style: TextStyle(
              fontFamily: 'Geist',
              fontSize: 60,
              height: 1,
              color: CatalogAppearance.of(context).isDark
                  ? CatalogAppearance.white
                  : const Color(0xff171717),
              fontWeight: FontWeight.w600,
              letterSpacing: -1.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _plan == 'Yearly'
                ? 'per year, four months free'
                : 'per month, cancel any time',
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: CatalogAppearance.of(context).isDark
                  ? const Color(0xffa1a1a1)
                  : const Color(0xff525252),
            ),
          ),
          const SizedBox(height: 32),
          LayoutBuilder(
            builder: (context, constraints) {
              const inset = 6.0;
              final scale =
                  (constraints.maxWidth - 2 * inset - 4) /
                  widths.reduce((a, b) => a + b);
              final itemWidths = [for (final w in widths) w * scale];
              final preview =
                  MediaQuery.disableAnimationsOf(context) ||
                      MediaQuery.accessibleNavigationOf(context) ||
                      !DropletTheme.of(context).motion.enabled
                  ? null
                  : _preview;
              final index = _plans.indexOf(preview ?? _plan);
              final rtl = Directionality.of(context) == TextDirection.rtl;
              final left = rtl
                  ? (index == 1 ? 0.0 : itemWidths[1] + 4)
                  : (index == 0 ? 0.0 : itemWidths[0] + 4);
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xff171717),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: DropletAnimatedLens<dynamic>(
                  target: Rect.fromLTWH(
                    inset + left,
                    inset,
                    itemWidths[index],
                    44,
                  ),
                  cornerRadius: 12,
                  pressed: preview != null,
                  material: .clear,
                  restingColor: CatalogAppearance.white,
                  child: Padding(
                    padding: const EdgeInsets.all(inset),
                    child: RadioGroup<String>(
                      groupValue: _plan,
                      onChanged: (value) {
                        if (value != null) setState(() => _plan = value);
                      },
                      child: Row(
                        children: [
                          for (final plan in _plans) ...[
                            if (plan != _plans.first) const SizedBox(width: 4),
                            SizedBox(
                              width: itemWidths[_plans.indexOf(plan)],
                              child: Listener(
                                onPointerDown: (event) => _begin(event, plan),
                                onPointerUp: _end,
                                onPointerCancel: _end,
                                child: Builder(
                                  builder: (context) => RawRadio<String>(
                                    value: plan,
                                    focusNode: _focus[plan]!,
                                    autofocus: false,
                                    toggleable: false,
                                    enabled: true,
                                    groupRegistry: RadioGroup.maybeOf<String>(
                                      context,
                                    ),
                                    mouseCursor: const WidgetStatePropertyAll(
                                      SystemMouseCursors.click,
                                    ),
                                    builder: (context, state) => Container(
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border:
                                            state.states.contains(
                                              WidgetState.focused,
                                            )
                                            ? Border.all(
                                                color: const Color(0xff3291ff),
                                                width: 2,
                                              )
                                            : null,
                                      ),
                                      child: Text(
                                        plan,
                                        textAlign: TextAlign.center,
                                        style: labelStyle.copyWith(
                                          color:
                                              _plan == plan &&
                                                  !DropletAnimatedLens.isTravelingOf(
                                                    context,
                                                  )
                                              ? const Color(0xff171717)
                                              : const Color(0x99ffffff),
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
