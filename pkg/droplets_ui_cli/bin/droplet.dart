import 'dart:io';

import 'package:droplets_ui_cli/droplets_ui_cli.dart';

void main(List<String> args) {
  try {
    exitCode = dispatch(args, stdout.writeln);
  } on Exception catch (error) {
    stderr.writeln('droplet: $error');
    exitCode = 1;
  }
}
