import 'dart:io';

import 'package:liquidglass_ui_cli/liquidglass_ui_cli.dart';

void main(List<String> args) {
  try {
    exitCode = dispatch(args, stdout.writeln);
  } on Exception catch (error) {
    stderr.writeln('liquid: $error');
    exitCode = 1;
  }
}
