import 'package:material_ui/material_ui.dart';

import 'component_catalog.dart';

/// Standalone interactive documentation target; the example's diagnostic
/// gallery and Motion Studio retain their original entry point.
void main() => runApp(const LiquidDocsApp());

class LiquidDocsApp extends StatefulWidget {
  const LiquidDocsApp({super.key});

  @override
  State<LiquidDocsApp> createState() => _LiquidDocsAppState();
}

class _LiquidDocsAppState extends State<LiquidDocsApp> {
  ThemeMode _mode = ThemeMode.system;

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF577F78),
      brightness: brightness,
    ),
    visualDensity: VisualDensity.standard,
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Liquid UI — Interactive documentation',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    themeMode: _mode,
    home: ComponentCatalog(
      onToggleTheme: () => setState(() {
        _mode = switch (_mode) {
          ThemeMode.system => ThemeMode.light,
          ThemeMode.light => ThemeMode.dark,
          ThemeMode.dark => ThemeMode.system,
        };
      }),
    ),
  );
}
