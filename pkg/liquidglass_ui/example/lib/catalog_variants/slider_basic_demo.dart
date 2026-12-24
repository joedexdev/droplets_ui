import '../catalog_icons.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

class SliderBasicDemo extends StatefulWidget {
  const SliderBasicDemo({super.key});

  @override
  State<SliderBasicDemo> createState() => _SliderBasicDemoState();
}

class _SliderBasicDemoState extends State<SliderBasicDemo> {
  double _value = 40;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 384,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderCaption('Brightness', _value),
        Row(
          children: [
            const Icon(
              CatalogIcons.dark_mode_outlined,
              size: 16,
              color: Color(0xff737373),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: LiquidSlider(
                value: _value,
                max: 100,
                semanticFormatterCallback: (v) =>
                    'Brightness ${v.round()} percent',
                onChanged: (v) => setState(() => _value = v),
              ),
            ),
            const SizedBox(width: 16),
            const Icon(
              CatalogIcons.light_mode_outlined,
              size: 16,
              color: Color(0xff737373),
            ),
          ],
        ),
      ],
    ),
  );
}
