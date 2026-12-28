// Check the actual text displayed in articles. The harness supplies only
// caller-owned state/callbacks; no copied widget declarations or fake APIs.
// Run from pkg/droplets_ui/example: dart run tool/check_catalog_snippets.dart
import 'dart:convert';
import 'dart:io';

import 'package:droplets_ui_example/catalog_reference_content.dart';

Future<void> main() async {
  // The reviewed public API snapshot separates library-owned parameters from
  // helper types (e.g. DropletButtonGroupItem.reveal or DropletToastHandle.close).
  final snapshot = jsonDecode(
    await File('../../../docs/public-api-snapshot.json').readAsString(),
  ) as Map;
  final library =
      (snapshot['libraries'] as Map)['package:droplets_ui/droplets_ui.dart']
          as Map;
  Set<String> propertiesFor(String name) {
    final declaration = library[name] as Map?;
    if (declaration == null) {
      throw StateError('Not exported by droplets_ui: $name');
    }
    final result = <String>{};
    void addParams(Map item) {
      for (final parameter in item['parameters'] as List? ?? const []) {
        result.add((parameter as Map)['name'] as String);
      }
    }

    addParams(declaration);
    for (final m in declaration['members'] as List? ?? const []) {
      final member = m as Map;
      result.add(member['name'] as String);
      if (member['kind'] == 'constructor') addParams(member);
    }
    return result;
  }

  var properties = 0;
  for (final page in catalogReferenceContent.values) {
    final defaults = page.apiName
        .split(' / ')
        .map((t) => t.split(RegExp(r'[<.]')).first);
    for (final row in page.properties) {
      var targets = defaults;
      for (final part in row.name.split(' / ')) {
        final identifier = part.split('.');
        if (identifier.length > 1) targets = [identifier.first];
        if (!targets.any((t) => propertiesFor(t).contains(identifier.last))) {
          throw StateError('Unknown property in ${page.apiName}: ${row.name}');
        }
        properties++;
      }
    }
  }
  stdout.writeln(
    'PASS: $properties documented property identifiers resolve in the reviewed public API.',
  );
  final scratch = await Directory('tool').createTemp('catalog_snippet_audit_');
  final fixture = File('${scratch.path}/usage.dart');
  try {
    final source = StringBuffer('''
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

class AppInputs {
  void onPlay() {}
  void onPause() {}
  void onStart() {}
  void showDeployed() {}
  void showStopped() {}
  Future<void> deploy() async {}
  String period = 'day';
  void onPeriodChanged(String? value) {}
  Future<void> stopAlarm() async {}
  double brightness = 75;
  void onBrightnessChanged(double value) {}
  bool notifications = true;
  void onNotificationsChanged(bool value) {}
  bool agreed = false;
  void onAgreementChanged(bool? value) {}
  void onDeliverySelected(String? value) {}
  void onAction(String value) {}
  void onRename() {}
  void onMove() {}
  void openResult(String value) {}
  final emailController = TextEditingController();
  String? validateEmail(String? value) => null;
  DateTime appointment = DateTime(2026, 12, 24, 10);
  void onAppointmentChanged(DateTime value) {}
  late final PageWaveField waveField;
  late final PageSweepTextures preparedTextures;
  final elapsed = Duration.zero;
  final Widget nextPage = const SizedBox.shrink();
  final Widget yourScreen = const SizedBox.shrink();
  DropletRangeValues priceRange = const DropletRangeValues(30, 80);
  void onPriceRangeChanged(DropletRangeValues value) {}
''');
    var checked = 0;
    void check(String label, String snippet) {
      final id = checked++;
      source.writeln('// $label');
      if (snippet.startsWith('final confirmed = await ')) {
        source.writeln(
          'Future<bool?> example$id(BuildContext context) async {\n$snippet\nreturn confirmed;\n}',
        );
      } else {
        // Guide snippets can show the same imports as the common fixture.
        final body = snippet
            .split('\n')
            .where((l) => !l.startsWith('import '))
            .join('\n')
            .trim();
        source.writeln('Widget example$id(BuildContext context) => $body;');
      }
    }

    for (final page in catalogReferenceContent.entries) {
      final content = page.value;
      if (content.usage case final snippet?) check(page.key, snippet);
      for (final s in content.notes) {
        if (s.language == CatalogCodeLanguage.dart && s.code != null) {
          check('${page.key}/${s.title}', s.code!);
        }
      }
    }
    for (final guide in catalogReferenceGuides.entries) {
      for (final section in guide.value.sections) {
        if (section.language == CatalogCodeLanguage.dart &&
            section.code != null) {
          check('${guide.key}/${section.title}', section.code!);
        }
      }
    }
    source.writeln('}');
    await fixture.writeAsString(source.toString());
    final result = await Process.run(Platform.resolvedExecutable, [
      'analyze',
      fixture.path,
    ]);
    if (result.exitCode != 0) {
      stdout.write(result.stdout);
      stderr.write(result.stderr);
      exitCode = result.exitCode;
    } else {
      stdout.writeln(
        'PASS: $checked displayed Dart snippets (all ${catalogReferenceContent.length} component articles, plus Dart guide snippets) compile against the current public Flutter APIs.',
      );
    }
  } finally {
    await scratch.delete(recursive: true);
  }
}
