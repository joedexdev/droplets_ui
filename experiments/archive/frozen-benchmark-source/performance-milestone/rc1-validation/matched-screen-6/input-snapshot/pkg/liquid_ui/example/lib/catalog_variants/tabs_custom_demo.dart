import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-tabs-custom. Native RawRadio options own selection
/// and keyboard focus. A public LiquidLens travels behind ordinary text.
class TabsCustomDemo extends StatefulWidget {
  const TabsCustomDemo({super.key});

  @override
  State<TabsCustomDemo> createState() => _TabsCustomDemoState();
}

class _TabsCustomDemoState extends State<TabsCustomDemo> {
  String _plan = 'Yearly';
  static const _plans = ['Monthly', 'Yearly'];
  final _focus = {for (final plan in _plans) plan: FocusNode()};

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: 288,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _plan == 'Yearly' ? r'$96' : r'$12',
            style: Theme.of(context).textTheme.displaySmall,
          ),
          Text(
            _plan == 'Yearly'
                ? 'Per year · four months free'
                : 'Per month · cancel any time',
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const inset = 4.0;
              final width = (constraints.maxWidth - 2 * inset) / 2;
              final index = _plans.indexOf(_plan);
              final physicalIndex =
                  Directionality.of(context) == TextDirection.rtl
                  ? 1 - index
                  : index;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: LiquidLens(
                  target: Rect.fromLTWH(
                    inset + physicalIndex * width,
                    inset,
                    width,
                    52,
                  ),
                  cornerRadius: 12,
                  material: .clear,
                  restingColor: colors.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(inset),
                    child: RadioGroup<String>(
                      groupValue: _plan,
                      onChanged: (value) {
                        if (value != null) setState(() => _plan = value);
                      },
                      child: Row(
                        children: [
                          for (final plan in _plans)
                            Expanded(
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
                                    height: 52,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border:
                                          state.states.contains(
                                            WidgetState.focused,
                                          )
                                          ? Border.all(
                                              color: colors.primary,
                                              width: 2,
                                            )
                                          : null,
                                    ),
                                    child: Text(
                                      plan,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const Text('Illustrative pricing; no purchase.'),
        ],
      ),
    );
  }
}
