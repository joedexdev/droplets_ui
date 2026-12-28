import 'dart:io';

import 'package:droplets_ui_cli/droplets_ui_cli.dart';

import 'package:droplets_ui_cli/src/migration.dart';

Future<void> main(List<String> args) async {
  try {
    exitCode = args.firstOrNull == 'migrate'
        ? await migrate(args.sublist(1), stdout.writeln)
        : dispatch(args, stdout.writeln);
  } catch (error) {
    stderr.writeln('droplet: $error');
    exitCode = 1;
  }
}
