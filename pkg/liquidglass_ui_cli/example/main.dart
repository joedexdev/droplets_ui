import 'dart:io';

import 'package:liquidglass_ui_cli/liquidglass_ui_cli.dart';

/// Lists the available editable widget and shared optics recipes.
void main() {
  exitCode = dispatch(['list'], stdout.writeln);
}
