// Generates a reviewable public API contract from Dart's resolved element model.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:path/path.dart' as p;

const publicEntrypoints = [
  'advanced.dart',
  'diagnostics.dart',
  'liquidglass_ui.dart',
  'widgets.dart',
];
const _analyzerVersion = '14.8.0';

String _type(DartType type) => type.getDisplayString();

List<Object?> _typeParameters(TypeParameterizedElement element) => [
  for (final parameter in element.typeParameters)
    {
      'name': parameter.name,
      'bound': parameter.bound == null ? null : _type(parameter.bound!),
    },
];

Map<String, Object?> _parameter(FormalParameterElement element) => {
  'name': element.name,
  'type': _type(element.type),
  'kind': element.isRequiredNamed
      ? 'requiredNamed'
      : element.isOptionalNamed
      ? 'optionalNamed'
      : element.isOptionalPositional
      ? 'optionalPositional'
      : 'requiredPositional',
  if (element.isCovariant) 'covariant': true,
  // defaultValueCode includes an inherited default for a super formal.
  if (element.isOptional) 'default': element.defaultValueCode ?? 'null',
};

Map<String, Object?> _callable(ExecutableElement element, String kind) => {
  'kind': kind,
  'name': element.lookupName ?? element.displayName,
  if (element.isStatic) 'static': true,
  if (element.isAbstract) 'abstract': true,
  if (element.isExternal) 'external': true,
  if (element is ConstructorElement) ...{
    'name': element.name == 'new' ? '' : (element.name ?? ''),
    'const': element.isConst,
    'factory': element.isFactory,
  },
  if (element is MethodElement && element.isOperator) 'operator': true,
  if (element.metadata.hasDeprecated) 'deprecated': true,
  'typeParameters': _typeParameters(element),
  'parameters': element.formalParameters.map(_parameter).toList(),
  'returnType': _type(element.returnType),
};

Map<String, Object?> _variable(PropertyInducingElement element, String kind) =>
    {
      'kind': kind,
      'name': element.name,
      'type': _type(element.type),
      if (element.isStatic) 'static': true,
      if (element.isConst) 'const': true,
      if (element.isFinal) 'final': true,
      if (element.isLate) 'late': true,
      if (element is FieldElement && element.isAbstract) 'abstract': true,
      if (element is FieldElement && element.isCovariant) 'covariant': true,
      if (element.metadata.hasDeprecated) 'deprecated': true,
      'readable': element.getter != null,
      'writable': element.setter != null,
      if (element.isConst && element.constantInitializer != null)
        'constant': element.constantInitializer!.toSource(),
    };

List<Map<String, Object?>> _members(InstanceElement element) {
  final members = <Map<String, Object?>>[
    if (element is InterfaceElement)
      for (final constructor in element.constructors)
        if (constructor.isPublic) _callable(constructor, 'constructor'),
    for (final field in element.fields)
      if (field.isPublic && !field.isOriginGetterSetter)
        _variable(field, field.isEnumConstant ? 'enumConstant' : 'field'),
    for (final getter in element.getters)
      if (getter.isPublic && getter.isOriginDeclaration)
        _callable(getter, 'getter'),
    for (final setter in element.setters)
      if (setter.isPublic && setter.isOriginDeclaration)
        _callable(setter, 'setter'),
    for (final method in element.methods)
      if (method.isPublic && method.isOriginDeclaration)
        _callable(method, 'method'),
  ];
  members.sort(
    (a, b) =>
        '${a['kind']}:${a['name']}'.compareTo('${b['kind']}:${b['name']}'),
  );
  return members;
}

Map<String, Object?> _declaration(Element element) {
  if (element is InstanceElement) {
    final kind = switch (element) {
      ClassElement() => 'class',
      EnumElement() => 'enum',
      MixinElement() => 'mixin',
      ExtensionElement() => 'extension',
      ExtensionTypeElement() => 'extensionType',
      _ => throw StateError('Unsupported instance: ${element.kind}'),
    };
    return {
      'kind': kind,
      'name': element.name,
      if (element.metadata.hasDeprecated) 'deprecated': true,
      'typeParameters': _typeParameters(element),
      if (element is ClassElement) ...{
        'abstract': element.isAbstract,
        'base': element.isBase,
        'final': element.isFinal,
        'interface': element.isInterface,
        'sealed': element.isSealed,
        'mixinClass': element.isMixinClass,
      },
      if (element is InterfaceElement) ...{
        'supertype': element.supertype == null
            ? null
            : _type(element.supertype!),
        'mixins': element.mixins.map(_type).toList(),
        'interfaces': element.interfaces.map(_type).toList()..sort(),
      },
      if (element is MixinElement) ...{
        'base': element.isBase,
        'on': element.superclassConstraints.map(_type).toList(),
      },
      if (element is ExtensionElement) 'on': _type(element.extendedType),
      if (element is ExtensionTypeElement)
        'representation': _variable(element.representation, 'representation'),
      // Enum declaration order affects .index.
      if (element is EnumElement)
        'enumOrder': element.constants.map((e) => e.name).toList(),
      'members': _members(element),
    };
  }
  if (element is TypeAliasElement) {
    return {
      'kind': 'typedef',
      'name': element.name,
      'typeParameters': _typeParameters(element),
      'aliasedType': _type(element.aliasedType),
    };
  }
  if (element is PropertyAccessorElement && element.isOriginVariable) {
    return _variable(element.variable, 'variable');
  }
  if (element is ExecutableElement) {
    final kind = switch (element) {
      GetterElement() => 'getter',
      SetterElement() => 'setter',
      TopLevelFunctionElement() => 'function',
      _ => throw StateError('Unsupported executable: ${element.kind}'),
    };
    return _callable(element, kind);
  }
  if (element is TopLevelVariableElement) return _variable(element, 'variable');
  throw StateError(
    'Unsupported exported element: ${element.kind} ${element.name}',
  );
}

void _validate(ResolvedLibraryResult library) {
  for (final unit in library.units) {
    final errors = unit.diagnostics.where((d) => d.severity == Severity.error);
    if (errors.isNotEmpty) {
      throw StateError(
        'Cannot snapshot invalid library ${unit.path}:\n'
        '${errors.map((d) => d.message).join('\n')}',
      );
    }
  }
}

// Walk private imports as well as exports. A public declaration inventory
// alone misses dependencies pulled in by paint and layout implementations.
void _validateWidgets(LibraryElement root) {
  final visited = <Uri>{};
  void visit(LibraryElement library) {
    if (!visited.add(library.uri)) return;
    for (final dependency in {
      ...library.exportedLibraries,
      for (final fragment in library.fragments) ...fragment.importedLibraries,
    }) {
      final uri = dependency.uri.toString();
      if (uri.startsWith('dart:') ||
          uri == 'package:intl/intl.dart' ||
          const {
            'package:flutter/widgets.dart',
            'package:flutter/foundation.dart',
            'package:flutter/gestures.dart',
            'package:flutter/painting.dart',
            'package:flutter/rendering.dart',
            'package:flutter/scheduler.dart',
            'package:flutter/services.dart',
            'package:flutter/animation.dart',
            'package:flutter/physics.dart',
          }.contains(uri)) {
        continue;
      }
      if (!uri.startsWith('package:liquidglass_ui/')) {
        throw StateError(
          'Unexpected widgets dependency in ${library.uri}: $uri',
        );
      }
      visit(dependency);
    }
  }

  visit(root);
}

Future<Map<String, Object?>> buildSnapshot({
  required String packageRoot,
  required String packageName,
  required List<String> entrypoints,
}) async {
  final lib = p.normalize(p.absolute(packageRoot, 'lib'));
  final config = File(p.join(packageRoot, '.dart_tool', 'package_config.json'));
  if (!config.existsSync()) {
    throw StateError(
      'Missing ${config.path}; resolve the target package first.',
    );
  }
  final collection = AnalysisContextCollection(includedPaths: [lib]);
  try {
    final libraries = <String, Object?>{};
    final checked = <Uri>{};
    for (final entrypoint in [...entrypoints]..sort()) {
      final file = p.join(lib, entrypoint);
      if (!File(file).existsSync())
        throw StateError('Missing entrypoint: $file');
      final session = collection.contextFor(file).currentSession;
      final uri = 'package:$packageName/$entrypoint';
      final result = await session.getLibraryByUri(uri);
      if (result is! LibraryElementResult) {
        throw StateError('Cannot resolve $uri: ${result.runtimeType}');
      }
      final library = result.element;
      if (uri == 'package:liquidglass_ui/widgets.dart')
        _validateWidgets(library);
      final exports = library.exportNamespace.definedNames2;
      // Validate entrypoint plus all defining libraries. Fail closed rather than
      // generating dynamic/error-recovery types from an unresolved dependency.
      final defining = <LibraryElement>{library};
      for (final element in exports.values) {
        final origin = element.library;
        if (origin == null) {
          throw StateError('Missing defining library for ${element.name}');
        }
        defining.add(origin);
      }
      for (final origin in defining) {
        if (!checked.add(origin.uri)) continue;
        final resolved = await session.getResolvedLibraryByElement(origin);
        if (resolved is! ResolvedLibraryResult) {
          throw StateError(
            'Cannot validate ${origin.uri}: ${resolved.runtimeType}',
          );
        }
        _validate(resolved);
      }
      final names = exports.keys.toList()..sort();
      final declarations = <String, Object?>{};
      for (final name in names) {
        final element = exports[name]!;
        // A variable is one declaration even though namespace has getter and setter.
        if (element is SetterElement && element.isOriginVariable) continue;
        declarations[name] = {
          'definedIn': element.library!.uri.toString(),
          ..._declaration(element),
        };
      }
      libraries[uri] = declarations;
    }
    return {
      'schemaVersion': 1,
      'dartSdk': Platform.version.split(' ').first,
      'analyzer': _analyzerVersion,
      'libraries': libraries,
    };
  } finally {
    await collection.dispose();
  }
}

String encodeSnapshot(Map<String, Object?> snapshot) =>
    '${const JsonEncoder.withIndent('  ').convert(snapshot)}\n';

Future<void> main(List<String> args) async {
  if (!(args.length == 1 ||
          (args.length == 3 && args[1] == '--package-root')) ||
      !['--write', '--check'].contains(args.firstOrNull)) {
    stderr.writeln(
      'Usage (repository root): dart <snapshot.dart> --write|--check [--package-root <resolved-package>]',
    );
    exitCode = 64;
    return;
  }
  final dartVersion = Platform.version.split(' ').first;
  if (!dartVersion.startsWith('3.14.')) {
    stderr.writeln('Expected Dart 3.14.x; got ${Platform.version}');
    exitCode = 1;
    return;
  }
  try {
    final actual = encodeSnapshot(
      await buildSnapshot(
        packageRoot: args.length == 3
            ? p.absolute(args[2])
            : p.absolute('pkg', 'liquidglass_ui'),
        packageName: 'liquidglass_ui',
        entrypoints: publicEntrypoints,
      ),
    );
    final baseline = File(p.join('docs', 'public-api-snapshot.json'));
    if (args.first == '--write') {
      baseline.writeAsStringSync(actual);
      stdout.writeln('Wrote ${baseline.path}');
    } else {
      final expected = baseline.existsSync()
          ? baseline.readAsStringSync().replaceAll('\r\n', '\n')
          : null;
      if (expected != actual) {
        stderr.writeln(
          'Public API snapshot differs or is missing. '
          'Review by running --write and git diff -- docs/public-api-snapshot.json.',
        );
        exitCode = 1;
      } else {
        stdout.writeln('Public API snapshot matches.');
      }
    }
  } catch (error, stack) {
    stderr.writeln('$error\n$stack');
    exitCode = 1;
  }
}
