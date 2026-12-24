import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() => runApp(
  WidgetsApp(
    color: const Color(0xff18181b),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: const GlassDemo(),
  ),
);

class GlassDemo extends StatelessWidget {
  const GlassDemo({super.key});

  @override
  Widget build(BuildContext context) {
    return LiquidTheme(
      data: const LiquidThemeData(material: LiquidMaterial.clear),
      child: LiquidScene(
        background: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xffc6dffd), Color(0xffffd8ec)],
            ),
          ),
        ),
        child: Center(
          child: LiquidButton(
            onPressed: () {},
            child: const Text('Droplets UI'),
          ),
        ),
      ),
    );
  }
}
