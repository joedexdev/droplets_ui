// Standalone fixture; no Flutter or package production source is modified.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'snapshot.dart';

void expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main(List<String> args) async {
  if (args.length != 1 || !Directory(args.single).existsSync()) {
    throw ArgumentError('Pass an existing scratch directory (e.g. D:/Temp).');
  }
  final root = Directory(args.single).createTempSync('liquid-api-fixture-');
  try {
    void write(String path, String contents) {
      final file = File(p.join(root.path, path));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(contents);
    }

    write(
      'pubspec.yaml',
      'name: contract_fixture\nenvironment:\n  sdk: ^3.14.4\n',
    );
    write(
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'contract_fixture',
            'rootUri': '../',
            'packageUri': 'lib/',
            'languageVersion': '3.14',
          },
        ],
      }),
    );
    write('lib/main.dart', """
export 'models.dart' show Base, Child, Choice, Maker, answer, identity, current;
export 'models.dart' hide Hidden, Excluded;
""");
    write('lib/alternate.dart', "export 'models.dart' show Choice;");
    write('lib/models.dart', """
part 'part.dart';
class Base {
  const Base({this.count = 7});
  final int count;
}
class Child<T extends num> extends Base {
  const Child({super.count, required this.value, this.callback});
  factory Child.named(T value) => Child(value: value);
  final T value;
  final String Function(T)? callback;
  static final inferred = 3;
  int get length => 1;
  set length(int value) {}
  R convert<R>(R Function(T) converter) => converter(value);
  void _private() {}
}
enum Choice { second, first }
typedef Maker<T> = T Function({required int count});
const answer = 42;
T identity<T>(T value) => value;
int current = 0;
class Hidden {}
class Excluded {}
""");
    write('lib/part.dart', """
part of 'models.dart';
class PartType {}
""");
    Future<Map<String, Object?>> generate() => buildSnapshot(
      packageRoot: root.path,
      packageName: 'contract_fixture',
      entrypoints: ['main.dart', 'alternate.dart'],
    );
    final snapshot = await generate();
    final libraries = snapshot['libraries'] as Map;
    final main = libraries['package:contract_fixture/main.dart'] as Map;
    final alternate =
        libraries['package:contract_fixture/alternate.dart'] as Map;
    expect(main.containsKey('PartType'), 'Part declaration missing.');
    expect(
      !main.containsKey('Hidden') && !main.containsKey('Excluded'),
      'Export hide ignored.',
    );
    expect(alternate.keys.join(',') == 'Choice', 'Export show ignored.');
    final child = main['Child'] as Map;
    expect(
      child['definedIn'] == 'package:contract_fixture/models.dart',
      'Origin library missing: ${child['definedIn']}',
    );
    final members = child['members'] as List;
    Map member(String kind, String name) => members.cast<Map>().singleWhere(
      (m) => m['kind'] == kind && m['name'] == name,
    );
    final constructor = member('constructor', '');
    expect(constructor['const'] == true, 'Const constructor missing.');
    final parameters = constructor['parameters'] as List;
    Map param(String name) =>
        parameters.cast<Map>().singleWhere((m) => m['name'] == name);
    expect(
      param('count')['type'] == 'int' && param('count')['default'] == '7',
      'Super formal type/default missing: ${param('count')}',
    );
    expect(
      param('value')['type'] == 'T' &&
          param('value')['kind'] == 'requiredNamed',
      'Field formal missing.',
    );
    expect(
      param('callback')['type'] == 'String Function(T)?',
      'Nullable callback type missing: ${param('callback')}',
    );
    expect(
      member('constructor', 'named')['factory'] == true,
      'Factory missing.',
    );
    expect(member('field', 'inferred')['type'] == 'int', 'Inference missing.');
    expect(
      member('getter', 'length')['returnType'] == 'int',
      'Getter missing.',
    );
    expect(
      member('setter', 'length=')['returnType'] == 'void',
      'Setter missing.',
    );
    expect(
      member('method', 'convert')['returnType'] == 'R',
      'Generic return missing.',
    );
    expect(
      !members.cast<Map>().any((m) => m['name'] == '_private'),
      'Private member leaked.',
    );
    expect(
      (main['Choice'] as Map)['enumOrder'].join(',') == 'second,first',
      'Enum order missing.',
    );
    expect(
      (main['answer'] as Map)['type'] == 'int',
      'Top-level const missing.',
    );
    expect(
      (main['current'] as Map)['writable'] == true,
      'Mutable top-level variable missing.',
    );
    expect(
      (main['Maker'] as Map)['aliasedType'].toString().contains('Function'),
      'Typedef missing.',
    );
    expect(
      encodeSnapshot(snapshot) == encodeSnapshot(await generate()),
      'Snapshot is not deterministic.',
    );
    final models = File(p.join(root.path, 'lib/models.dart'));
    models.writeAsStringSync(
      models.readAsStringSync().replaceFirst('count = 7', 'count = 9'),
    );
    expect(
      encodeSnapshot(snapshot) != encodeSnapshot(await generate()),
      'Default change did not affect snapshot.',
    );
    models.writeAsStringSync(
      models.readAsStringSync().replaceFirst('T value;', 'UnknownType value;'),
    );
    var failed = false;
    try {
      await generate();
    } on StateError {
      failed = true;
    }
    expect(failed, 'Invalid API was accepted.');
    stdout.writeln('API snapshot fixture passed.');
  } finally {
    root.deleteSync(recursive: true);
  }
}
