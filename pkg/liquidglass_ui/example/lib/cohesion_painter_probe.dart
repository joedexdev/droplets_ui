// Internal optical witness for native integration tests and profiling only.
// ignore: implementation_imports
import 'package:liquidglass_ui/src/foundation/liquid_cohesion_painter.dart';

bool isActualCohesionPainter(Object? painter) =>
    // ignore: invalid_use_of_internal_member
    painter is LiquidCohesionPainter;
