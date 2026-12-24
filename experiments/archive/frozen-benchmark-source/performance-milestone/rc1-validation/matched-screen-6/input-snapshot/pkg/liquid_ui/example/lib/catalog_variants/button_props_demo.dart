import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-props. Shows real material/tint/size/icon
/// controls. Pull, adjacent-body merging and label-morph tempo are not
/// exposed by LiquidButton yet; the motion switch controls press/hover only.
class ButtonPropsDemo extends StatefulWidget {
  const ButtonPropsDemo({super.key});

  @override
  State<ButtonPropsDemo> createState() => _ButtonPropsDemoState();
}

class _ButtonPropsDemoState extends State<ButtonPropsDemo> {
  double _tint = .5;
  double _height = 48;
  bool _iconEnd = false;
  bool _elastic = true;
  bool _disabled = false;
  bool _tinted = false;
  int _activations = 0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidButton(
          onPressed: _disabled ? null : () => setState(() => _activations++),
          material: LiquidMaterial(
            tint: (_tinted ? colors.primaryContainer : colors.surface)
                .withValues(alpha: _tint),
            blurSigma: _tinted ? 3 : 0,
          ),
          motion: _elastic ? LiquidMotion.elastic : LiquidMotion.none,
          style: ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(100, _height)),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_iconEnd) const Icon(Icons.add),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('Add'),
              ),
              if (_iconEnd) const Icon(Icons.add),
            ],
          ),
        ),
        Text('Activations: $_activations'),
        Text('Tint: ${(_tint * 100).round()}%'),
        Slider(
          value: _tint,
          divisions: 4,
          onChanged: (value) => setState(() => _tint = value),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final height in [32.0, 40.0, 48.0, 64.0])
              ChoiceChip(
                label: Text('${height.round()}'),
                selected: _height == height,
                onSelected: (_) => setState(() => _height = height),
              ),
          ],
        ),
        const Text('Minimum height; native tap target retained.'),
        Wrap(
          spacing: 6,
          children: [
            FilterChip(
              label: const Text('Tinted'),
              selected: _tinted,
              onSelected: (value) => setState(() => _tinted = value),
            ),
            FilterChip(
              label: const Text('End icon'),
              selected: _iconEnd,
              onSelected: (value) => setState(() => _iconEnd = value),
            ),
            FilterChip(
              label: const Text('Elastic'),
              selected: _elastic,
              onSelected: (value) => setState(() => _elastic = value),
            ),
            FilterChip(
              label: const Text('Disabled'),
              selected: _disabled,
              onSelected: (value) => setState(() => _disabled = value),
            ),
          ],
        ),
      ],
    );
  }
}
