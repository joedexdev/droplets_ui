import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() => runApp(
  WidgetsApp(
    color: const Color(0xff18181b),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: Center(
      child: LiquidButton(onPressed: () {}, child: const Text('Liquid Glass')),
    ),
  ),
);
