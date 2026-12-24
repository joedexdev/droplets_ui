import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class AccordionDemo extends StatelessWidget {
  const AccordionDemo({super.key});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidExpansionTile(
          title: Text('Materials'),
          childrenPadding: EdgeInsets.all(16),
          children: [Text('Clear, frosted and tinted glass.')],
        ),
        SizedBox(height: 8),
        LiquidExpansionTile(
          title: Text('Motion'),
          childrenPadding: EdgeInsets.all(16),
          children: [
            Text('Spring-driven interaction and reduced-motion support.'),
          ],
        ),
      ],
    ),
  );
}
