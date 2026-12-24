import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-sweep-options: five directions and editable four-color palettes.
/// This is the public non-distorting band fallback over local pages.
class SweepOptionsDemo extends StatefulWidget {
  const SweepOptionsDemo({super.key});
  @override
  State<SweepOptionsDemo> createState() => _SweepOptionsDemoState();
}

class _SweepOptionsDemoState extends State<SweepOptionsDemo>
    with SingleTickerProviderStateMixin {
  static const _sets = {
    'Kit': [
      Color(0xFF35D6F2),
      Color(0xFF2F7DFF),
      Color(0xFF5A4BFF),
      Color(0xFF9A4DFF),
    ],
    'Green': [
      Color(0xFF0D4D1E),
      Color(0xFF3FAE2A),
      Color(0xFF86D44A),
      Color(0xFFE4F5DC),
    ],
    'Ocean': [
      Color(0xFF18C8FF),
      Color(0xFF2F6BFF),
      Color(0xFF5B3DFF),
      Color(0xFF19E0C4),
    ],
    'Sunset': [
      Color(0xFFFFC233),
      Color(0xFFFF7A2F),
      Color(0xFFFF3D6E),
      Color(0xFFB45CFF),
    ],
    'Candy': [
      Color(0xFFFF5AC8),
      Color(0xFFFFC233),
      Color(0xFF30D5FF),
      Color(0xFF8A5CFF),
    ],
    'Mono': [
      Color(0xFFF0F0F5),
      Color(0xFFB9BCC8),
      Color(0xFFF0F0F5),
      Color(0xFF8F93A3),
    ],
  };
  static const _directions = {
    LiquidSweepFrom.top: 'Top',
    LiquidSweepFrom.bottom: 'Bottom',
    LiquidSweepFrom.left: 'Left',
    LiquidSweepFrom.right: 'Right',
    LiquidSweepFrom.center: 'Button',
  };
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  LiquidSweepFrom _from = .top;
  String _palette = 'Ocean';
  late List<Color> _colors = List.of(_sets['Ocean']!);
  bool _turned = false, _busy = false;

  String _hex(Color color) =>
      '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

  Future<void> _edit(int index) async {
    final edited = await showLiquidDialog<Color>(
      context: context,
      builder: (context) =>
          _ColorDialog(color: _colors[index], label: 'Colour ${index + 1}'),
    );
    if (edited == null || !mounted) return;
    setState(() {
      _colors[index] = edited;
      _palette = 'Custom';
    });
  }

  Future<void> _play() async {
    if (_busy) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    if (MediaQuery.of(context).disableAnimations) {
      _animation.value = 1;
    } else {
      try {
        await _animation.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _turned = !_turned;
      _busy = false;
      _animation.value = 0;
    });
  }

  Widget _page(BuildContext context, bool second) => ColoredBox(
    color: second
        ? const Color(0xFF254D80)
        : Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Center(
      child: Text(
        second ? 'Page two' : 'Page one',
        style: TextStyle(fontSize: 20, color: second ? Colors.white : null),
      ),
    ),
  );

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 4,
          alignment: WrapAlignment.center,
          children: [
            for (final entry in _directions.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _from == entry.key,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _from = entry.key),
              ),
          ],
        ),
        Wrap(
          spacing: 4,
          alignment: WrapAlignment.center,
          children: [
            for (final name in _sets.keys)
              ChoiceChip(
                label: Text(name),
                selected: _palette == name,
                onSelected: _busy
                    ? null
                    : (_) => setState(() {
                        _palette = name;
                        _colors = List.of(_sets[name]!);
                      }),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (var index = 0; index < 4; index++)
              Tooltip(
                message: 'Colour ${index + 1}: ${_hex(_colors[index])}',
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _edit(index),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(42, 42),
                    padding: EdgeInsets.zero,
                    backgroundColor: _colors[index],
                    shape: const CircleBorder(),
                  ),
                  child: const SizedBox.shrink(),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            width: 320,
            height: 110,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _page(context, _turned),
                LiquidSweepTransition(
                  animation: _animation,
                  from: _from,
                  colors: List.of(_colors),
                  child: _page(context, !_turned),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        LiquidButton(
          onPressed: _busy ? null : _play,
          child: Text(
            _busy
                ? 'Playing…'
                : _turned
                ? 'Play it back'
                : 'Play',
          ),
        ),
        Text(
          'from: ${_from.name}, colors: [${_colors.map(_hex).join(', ')}]',
          textAlign: TextAlign.center,
        ),
        const Text(
          'Local non-distorting band; no page gather, refraction or route transition.',
        ),
      ],
    ),
  );
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late final _controller = TextEditingController(
    text: (widget.color.toARGB32() & 0xffffff)
        .toRadixString(16)
        .padLeft(6, '0'),
  );
  String? _error;

  void _apply() {
    final hex = _controller.text.trim().replaceFirst('#', '');
    final value = int.tryParse(hex, radix: 16);
    if (hex.length != 6 || value == null || value < 0) {
      setState(() => _error = 'Enter six hexadecimal digits.');
      return;
    }
    Navigator.pop(context, Color(0xFF000000 | value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LiquidAlertDialog(
    title: Text(widget.label),
    content: LiquidTextField(
      controller: _controller,
      autofocus: true,
      onSubmitted: (_) => _apply(),
      decoration: InputDecoration(
        labelText: 'Hex color',
        prefixText: '#',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Apply')),
    ],
  );
}
