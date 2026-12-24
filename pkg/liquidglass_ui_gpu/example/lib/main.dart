import 'package:flutter/widgets.dart';

void main() => runApp(
  const Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: Text(
        'Run lib/production_benchmark.dart or the integration tests.',
      ),
    ),
  ),
);
