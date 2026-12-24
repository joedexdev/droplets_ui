import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-card-widgets. Native progress and controls on
/// actual LiquidCards over a static wallpaper. Values are sample/local,
/// not health, device battery, or media service readings.
class CardWidgetsDemo extends StatefulWidget {
  const CardWidgetsDemo({super.key});

  @override
  State<CardWidgetsDemo> createState() => _CardWidgetsDemoState();
}

class _CardWidgetsDemoState extends State<CardWidgetsDemo> {
  double _position = .38;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final material = LiquidMaterial(
      tint: theme.colorScheme.surface.withValues(alpha: .82),
      blurSigma: 3,
    );
    Widget card(Widget child) => LiquidCard(
      material: material,
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A84FF),
              Color(0xFF5E5CE6),
              Color(0xFFBF5AF2),
              Color(0xFFFF375F),
              Color(0xFFFF9F0A),
            ],
            stops: [0, .24, .46, .66, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columnWidth = width >= 330 ? (width - 10) / 2 : width;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: columnWidth,
                        child: card(
                          const Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox.square(
                                dimension: 44,
                                child: CircularProgressIndicator(
                                  value: .7,
                                  semanticsLabel: 'Sample movement',
                                  semanticsValue: '70',
                                  strokeWidth: 6,
                                ),
                              ),
                              SizedBox(height: 10),
                              Text('420 / 600'),
                              Text('Move · kcal'),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: columnWidth,
                        child: card(
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (name, level) in const [
                                ('Phone', .82),
                                ('Earbuds', .64),
                                ('Watch', .18),
                              ]) ...[
                                Row(
                                  children: [
                                    Expanded(child: Text(name)),
                                    Text('${(level * 100).round()}%'),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: level,
                                  semanticsLabel: name,
                                ),
                                const SizedBox(height: 6),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  card(
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sample track'),
                        const Text(
                          'Slow Liquid',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Slider(
                          value: _position,
                          semanticFormatterCallback: (value) =>
                              '${(value * 100).round()} percent',
                          onChanged: (value) =>
                              setState(() => _position = value),
                        ),
                        Text('Position: ${(_position * 100).round()}%'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sample values; local seek only',
                    style: TextStyle(
                      color: Colors.black,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
