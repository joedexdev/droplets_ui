import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-tabs-icons. Change the actual block layout using
/// icon-and-label segments. Foreground widgets are not optically warped.
class TabsIconsDemo extends StatefulWidget {
  const TabsIconsDemo({super.key});

  @override
  State<TabsIconsDemo> createState() => _TabsIconsDemoState();
}

class _TabsIconsDemoState extends State<TabsIconsDemo> {
  String _layout = 'Grid';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final columns = _layout == 'Grid' ? 3 : 1;
    final count = _layout == 'Grid'
        ? 6
        : _layout == 'List'
        ? 4
        : 2;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 116,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var row = 0; row < count ~/ columns; row++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        for (var column = 0; column < columns; column++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Container(
                                height: _layout == 'List' ? 20 : 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: colors.surfaceContainerHighest,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          LiquidSlidingSegmentedControl<String>(
            semanticLabel: 'Layout',
            groupValue: _layout,
            onValueChanged: (value) {
              if (value != null) setState(() => _layout = value);
            },
            children: {
              for (final (name, icon) in const [
                ('List', Icons.view_list),
                ('Grid', Icons.grid_view),
                ('Rows', Icons.table_rows),
              ])
                name: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [Icon(icon, size: 18), Text(name)],
                ),
            },
          ),
          Semantics(
            liveRegion: true,
            child: Text('Layout: $_layout · $count blocks'),
          ),
        ],
      ),
    );
  }
}
