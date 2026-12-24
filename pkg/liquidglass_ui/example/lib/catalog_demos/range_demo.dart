import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

class RangeDemo extends StatefulWidget {
  const RangeDemo({super.key});

  @override
  State<RangeDemo> createState() => _RangeDemoState();
}

class _RangeDemoState extends State<RangeDemo> {
  LiquidRangeValues _values = const LiquidRangeValues(20, 70);
  bool _rangeFocused = false;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The native web accessibility range inputs are disabled by the
        // engine in pointer-gesture mode, even while Flutter owns focus.
        // Expose the actual descendant Focus state without replacing the
        // native thumb semantics or changing the visible stage geometry.
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: _rangeFocused
              ? 'Range keyboard focus active'
              : 'Range keyboard focus inactive',
          child: Text('${_values.start.round()} – ${_values.end.round()}'),
        ),
        const SizedBox(height: 12),
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (focused) {
            if (mounted && _rangeFocused != focused) {
              setState(() => _rangeFocused = focused);
            }
          },
          child: LiquidRangeSlider(
            values: _values,
            min: 0,
            max: 100,
            divisions: 20,
            labels: LiquidRangeLabels(
              '${_values.start.round()}',
              '${_values.end.round()}',
            ),
            onChanged: (value) => setState(() => _values = value),
          ),
        ),
      ],
    ),
  );
}
