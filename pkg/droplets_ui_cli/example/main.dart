import 'dart:io';

import 'package:droplets_ui_cli/droplets_ui_cli.dart';

/// Lists the available editable widget and shared optics recipes.
void main() {
  exitCode = dispatch(['list'], stdout.writeln);
}
