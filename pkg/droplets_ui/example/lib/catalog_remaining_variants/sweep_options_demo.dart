import '../catalog_choice.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/optical_page_demo.dart';

/// Pinned glass-sweep-options: five directions and editable four-color palettes.
/// Real Gather/Sweep on a bounded local grid viewport.
class SweepOptionsDemo extends StatefulWidget {
  const SweepOptionsDemo({super.key});
  @override
  State<SweepOptionsDemo> createState() => _SweepOptionsDemoState();
}

class _SweepOptionsDemoState extends State<SweepOptionsDemo> {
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
    PageWaveFrom.top: 'Top',
    PageWaveFrom.bottom: 'Bottom',
    PageWaveFrom.left: 'Left',
    PageWaveFrom.right: 'Right',
    PageWaveFrom.center: 'Button',
  };
  PageWaveFrom _from = .top;
  String _palette = 'Ocean';
  late List<Color> _colors = List.of(_sets['Ocean']!);

  String _hex(Color color) =>
      '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

  Future<void> _edit(int index) async {
    final edited = await showDropletDialog<Color>(
      context: context,
      builder: (context) =>
          _ColorDialog(color: _colors[index], label: 'Colour ${index + 1}'),
    );
    if (edited == null || !mounted) return;
    setState(() {
      _colors = List.of(_colors)..[index] = edited;
      _palette = 'Custom';
    });
  }

  Widget _options(BuildContext context, bool busy) => LayoutBuilder(
    builder: (context, constraints) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The native segmented control has minimum 48px targets and 28px
        // text padding. Use wrapping choices when five won't fit comfortably.
        if (constraints.maxWidth >= 376 &&
            MediaQuery.textScalerOf(context).scale(13) <= 16)
          DropletSlidingSegmentedControl<PageWaveFrom>(
            semanticLabel: 'Where the wave comes from',
            groupValue: _from,
            children: {
              for (final entry in _directions.entries)
                entry.key: Text(entry.value),
            },
            onValueChanged: busy
                ? null
                : (value) {
                    if (value != null) setState(() => _from = value);
                  },
          )
        else
          Wrap(
            spacing: 4,
            runSpacing: 2,
            alignment: WrapAlignment.center,
            children: [
              for (final entry in _directions.entries)
                CatalogChoice(
                  key: ValueKey('sweep-direction-${entry.key.name}'),
                  label: Text(entry.value),
                  selected: _from == entry.key,
                  onSelected: busy
                      ? null
                      : (_) => setState(() => _from = entry.key),
                ),
            ],
          ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width < 640
                ? 208
                : double.infinity,
          ),
          child: Semantics(
            container: true,
            label: 'Colours',
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                for (final name in _sets.keys)
                  _PalettePill(
                    name: name,
                    selected: _palette == name,
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            _palette = name;
                            _colors = List.of(_sets[name]!);
                          }),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (var index = 0; index < 4; index++)
              DropletTooltip(
                label: 'Colour ${index + 1}: ${_hex(_colors[index])}',
                child: DropletActionTarget(
                  onPressed: busy ? null : () => _edit(index),
                  style: DropletButtonStyle(
                    minimumSize: const WidgetStatePropertyAll(Size(36, 36)),
                    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                    backgroundColor: WidgetStatePropertyAll(_colors[index]),
                    shape: const WidgetStatePropertyAll(CircleBorder()),
                  ),
                  child: const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = _palette == 'Kit'
        ? 'null'
        : "[${_colors.map((c) => "'${_hex(c)}'").join(', ')}]";
    final code =
        "sweepPage({ ...sweepFrom(button, '${_from.name}'), "
        "colors: $colors, work, change })";
    return OpticalPageDemo(
      kind: OpticalPageKind.options,
      from: _from,
      width: 576,
      height: 360,
      compact: true,
      work: const Duration(milliseconds: 300),
      palette: _palette == 'Kit' ? null : _colors,
      optionsBuilder: _options,
      optionsCode: code,
    );
  }
}

class _PalettePill extends StatelessWidget {
  const _PalettePill({
    required this.name,
    required this.selected,
    required this.onPressed,
  });
  final String name;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final background = selected
        ? (dark ? const Color(0xffffffff) : const Color(0xff171717))
        : (dark ? const Color(0x14ffffff) : const Color(0x0d000000));
    final ink = selected
        ? (dark ? const Color(0xff171717) : const Color(0xffffffff))
        : (dark ? const Color(0xffa3a3a3) : const Color(0xff525252));
    return DropletActionTarget(
      selected: selected,
      style: DropletButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        minimumSize: const WidgetStatePropertyAll(Size(0, 28)),
        backgroundColor: WidgetStatePropertyAll(background),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12),
        ),
      ),
      onPressed: onPressed,
      child: Text(
        name,
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
      ),
    );
  }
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
  static final _hexColor = RegExp(r'^#?[0-9a-fA-F]{6}$');
  String? _error;

  void _apply() {
    final text = _controller.text.trim();
    if (!_hexColor.hasMatch(text)) {
      setState(() => _error = 'Enter six hexadecimal digits.');
      return;
    }
    final hex = text.startsWith('#') ? text.substring(1) : text;
    final value = int.parse(hex, radix: 16);
    Navigator.pop(context, Color(0xFF000000 | value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DropletAlertDialog(
    title: Text(widget.label),
    content: DropletTextField(
      controller: _controller,
      autofocus: true,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _apply(),
      decoration: DropletInputDecoration(
        labelText: 'Hex color',
        prefixText: '#',
        errorText: _error,
      ),
    ),
    actions: [
      DropletDialogAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      DropletDialogAction(
        role: DropletDialogActionRole.solid,
        onPressed: _apply,
        child: const Text('Apply'),
      ),
    ],
  );
}
