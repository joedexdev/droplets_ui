// Analyzer-backed Dart source migration for the 0.1 -> 0.2 rename.
//
// The migration runs against the still-resolved 0.1 dependency/source tree so
// every symbol is checked by its resolved library element rather than by its
// spelling. That keeps unrelated user declarations, strings and comments
// untouched, while prefixed imports, type annotations, show/hide combinators
// and constructor calls are rewritten consistently.
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/session.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

const _libraries = {'droplets_ui', 'droplets_ui_gpu'};
const _legacyActionClasses = {'LiquidActionButton', 'LiquidSlideToConfirm'};
const _slotNames = {'pending', 'success', 'error', 'errorBuilder'};
const _skippedDirectories = {
  '.dart_tool',
  '.git',
  '.hg',
  '.svn',
  '.idea',
  '.vscode',
  '.droplet',
  '.liquid',
  '.symlinks',
  'build',
  'node_modules',
  'Pods',
  'DerivedData',
};

/// Migrate the project at [root] to the 0.2 Droplet names and source paths.
///
/// [renames] maps legacy public symbol names to their 0.2 spellings (the map
/// embedded in the CLI registry). Returns only changed Dart files, keyed by
/// POSIX-style paths relative to [root], with their complete new contents.
Future<Map<String, String>> migrateDart(
  Directory root,
  Map<String, String> renames,
) async {
  final rootPath = _canonicalRoot(root);
  final appName = _readAppName(rootPath);
  final files = _collectDartFiles(rootPath);
  if (files.isEmpty) return {};
  // A compiled CLI lives outside the SDK. Use the Flutter SDK that actually
  // resolved the consuming app, including projects using a version manager.
  final config = File(p.join(rootPath, '.dart_tool', 'package_config.json'));
  final flutter = config.existsSync()
      ? (jsonDecode(config.readAsStringSync()) as Map)['flutterRoot']
      : null;
  final sdk = flutter is String && Uri.parse(flutter).isScheme('file')
      ? p.join(Uri.parse(flutter).toFilePath(), 'bin', 'cache', 'dart-sdk')
      : null;
  final collection = AnalysisContextCollection(
    includedPaths: [rootPath],
    sdkPath: sdk,
  );
  try {
    final changes = <String, String>{};
    for (final path in files) {
      final context = collection.contextFor(path);
      final result = await context.currentSession.getResolvedUnit(path);
      if (result is! ResolvedUnitResult) {
        throw FormatException(
          'Cannot resolve $path. Run flutter pub get before migrating.',
        );
      }
      final migration = _FileMigration(
        path: path,
        rootPath: rootPath,
        originalRootPath: p.normalize(root.path),
        appName: appName,
        content: result.content,
        unit: result.unit,
        session: result.session,
        renames: renames,
      );
      final updated = migration.run();
      if (updated != null && updated != result.content) {
        final parsed = parseString(
          content: updated,
          path: path,
          featureSet: result.unit.featureSet,
          throwIfDiagnostics: false,
        );
        if (parsed.errors.isNotEmpty) {
          throw FormatException(
            'Migration would produce invalid Dart in $path. No files changed.',
            updated,
            parsed.errors.first.offset,
          );
        }
        changes[_relativePosix(rootPath, path)] = updated;
      }
    }
    return changes;
  } finally {
    await collection.dispose();
  }
}

String _canonicalRoot(Directory root) {
  try {
    return p.normalize(root.resolveSymbolicLinksSync());
  } on FileSystemException {
    return p.normalize(root.absolute.path);
  }
}

String? _readAppName(String rootPath) {
  final file = File(p.join(rootPath, 'pubspec.yaml'));
  if (!file.existsSync()) return null;
  try {
    final yaml = loadYaml(file.readAsStringSync());
    if (yaml is YamlMap && yaml['name'] is String) {
      return yaml['name'] as String;
    }
  } catch (_) {
    // A malformed pubspec is reported elsewhere; path-based checks still work.
  }
  return null;
}

List<String> _collectDartFiles(String rootPath) {
  final files = <String>[];
  void walk(Directory directory) {
    List<FileSystemEntity> entries;
    try {
      entries = directory.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final entity in entries) {
      if (entity is Link) continue;
      final name = p.basename(entity.path);
      if (entity is Directory) {
        if (name.startsWith('.') || _skippedDirectories.contains(name)) {
          continue;
        }
        final relative = _relativePosix(rootPath, entity.path);
        if (relative == 'lib/ui/liquid' || relative == 'lib/src/liquid') {
          continue;
        }
        walk(entity);
      } else if (entity is File && name.endsWith('.dart')) {
        final relative = _relativePosix(rootPath, entity.path);
        if (relative.startsWith('lib/ui/liquid/') ||
            relative.startsWith('lib/src/liquid/')) {
          continue;
        }
        files.add(p.normalize(entity.path));
      }
    }
  }

  walk(Directory(rootPath));
  files.sort();
  return files;
}

String _relativePosix(String rootPath, String path) =>
    p.posix.joinAll(p.split(p.relative(path, from: rootPath)));

String _toPosix(String path) => p.posix.joinAll(p.split(path));

class _Edit {
  const _Edit(this.offset, this.end, this.replacement);
  final int offset;
  final int end;
  final String replacement;
}

class _Range {
  const _Range(this.start, this.end);
  final int start;
  final int end;

  bool contains(_Edit edit) => edit.offset >= start && edit.end <= end;
}

class _SlotArgument {
  const _SlotArgument(this.node, this.expression, this.isNull);
  final NamedArgument node;
  final Expression expression;
  final bool isNull;
}

class _SlotCall {
  const _SlotCall(this.node, this.className, this.args);
  final InstanceCreationExpression node;
  final String className;
  final List<_SlotArgument> args;
}

class _FileMigration {
  _FileMigration({
    required this.path,
    required this.rootPath,
    required this.originalRootPath,
    required this.appName,
    required this.content,
    required this.unit,
    required this.session,
    required this.renames,
  });

  final String path;
  final String rootPath;
  final String originalRootPath;
  final String? appName;
  final String content;
  final CompilationUnit unit;
  final AnalysisSession session;
  final Map<String, String> renames;

  final Map<String, _Edit> _leafEdits = {};
  final List<_SlotCall> _calls = [];
  final Map<Uri, bool> _legacyLibraryCache = {};
  final Set<int> _phasePromotedImports = {};
  final Set<int> _phaseHiddenImports = {};

  String? run() {
    unit.accept(_Collector(this));
    if (_leafEdits.isEmpty && _calls.isEmpty) return null;

    final callEdits = <_Edit>[];
    final consumed = <_Range>[];
    for (final call in _calls.reversed) {
      final rendered = <String, String>{};
      final usedIdentifiers = <String>{};
      for (final slot in call.args) {
        final text = _renderRange(
          slot.expression.offset,
          slot.expression.end,
          callEdits,
        );
        rendered[slot.node.name.lexeme] = text;
        usedIdentifiers.addAll(_identifiers(text));
      }
      final pending = _nonNullValue(rendered, call.args, 'pending');
      final success = _nonNullValue(rendered, call.args, 'success');
      final error = _nonNullValue(rendered, call.args, 'error');
      final errorBuilder = _nonNullValue(rendered, call.args, 'errorBuilder');
      final hasBuilder =
          pending != null ||
          success != null ||
          error != null ||
          errorBuilder != null;

      final edits = <_Edit>[];
      var first = true;
      String? builder;
      if (hasBuilder) {
        if (call.node.inConstantContext) {
          throw FormatException(
            'Cannot insert a content builder in a constant context in $path. '
            'Remove the enclosing const first. No files changed.',
            content,
            call.node.offset,
          );
        }
        builder = _buildBuilder(
          call,
          pending: pending,
          success: success,
          error: error,
          errorBuilder: errorBuilder,
          usedIdentifiers: usedIdentifiers,
        );
        final keyword = call.node.keyword;
        if (keyword != null && keyword.lexeme == 'const') {
          var end = keyword.end;
          while (end < content.length &&
              (content.codeUnitAt(end) == 0x20 ||
                  content.codeUnitAt(end) == 0x09)) {
            end++;
          }
          edits.add(_Edit(keyword.offset, end, ''));
        }
      }
      for (final slot in call.args) {
        final removalEnd = _removalEnd(slot.node);
        final range = _Range(slot.node.offset, removalEnd);
        consumed.add(range);
        if (first) {
          edits.add(
            _Edit(
              range.start,
              range.end,
              builder == null ? '' : 'contentBuilder: $builder,',
            ),
          );
          first = false;
        } else {
          edits.add(_Edit(range.start, range.end, ''));
        }
      }
      if (builder != null) {
        _ensurePhaseVisible(call, edits);
      }
      callEdits.addAll(edits);
    }

    final edits = <_Edit>[];
    for (final edit in _leafEdits.values) {
      if (consumed.any((range) => range.contains(edit))) continue;
      edits.add(edit);
    }
    edits.addAll(callEdits);
    if (edits.isEmpty) return null;
    return _applyEdits(content, edits);
  }

  String? _nonNullValue(
    Map<String, String> rendered,
    List<_SlotArgument> args,
    String name,
  ) {
    if (!rendered.containsKey(name)) return null;
    for (final arg in args) {
      if (arg.node.name.lexeme == name && arg.isNull) return null;
    }
    return rendered[name];
  }

  String _buildBuilder(
    _SlotCall call, {
    required String? pending,
    required String? success,
    required String? error,
    required String? errorBuilder,
    required Set<String> usedIdentifiers,
  }) {
    final prefix = call.node.constructorName.type.importPrefix?.name.lexeme;
    final used = {...usedIdentifiers, ?prefix};
    String pick(String base) {
      var candidate = base;
      while (used.contains(candidate)) {
        candidate = '${candidate}_';
      }
      used.add(candidate);
      return candidate;
    }

    final contextName = pick('context');
    final stateName = pick('state');
    final childName = pick('child');
    final phase = prefix == null
        ? 'DropletActionPhase'
        : '$prefix.DropletActionPhase';
    final newline = content.contains('\r\n') ? '\r\n' : '\n';

    final branches = <String>[];
    if (pending != null) {
      branches.add('$phase.running => $pending');
    }
    if (success != null) {
      branches.add('$phase.completed => $success');
    }
    if (errorBuilder != null) {
      branches.add(
        '$phase.failed => ($errorBuilder)'
        '($contextName, $stateName.error!, $stateName.stackTrace!)',
      );
    } else if (error != null) {
      branches.add('$phase.failed => $error');
    }
    branches.add('_ => $childName');

    final body =
        '($contextName, $stateName, $childName) => '
        'switch ($stateName.phase) {$newline'
        '${branches.map((branch) => '  $branch,').join(newline)}$newline'
        '}';
    return body;
  }

  int _removalEnd(NamedArgument argument) {
    final next = argument.endToken.next;
    if (next != null && next.lexeme == ',') return next.end;
    return argument.end;
  }

  Set<String> _identifiers(String source) =>
      RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*')
          .allMatches(source)
          .map((match) => match.group(0)!)
          .toSet();

  String _renderRange(int start, int end, List<_Edit> callEdits) {
    final slice = content.substring(start, end);
    final edits = <_Edit>[];
    for (final edit in [..._leafEdits.values, ...callEdits]) {
      if (edit.offset < start || edit.end > end) continue;
      edits.add(_Edit(edit.offset - start, edit.end - start, edit.replacement));
    }
    if (edits.isEmpty) return slice;
    return _applyEdits(slice, edits);
  }

  String? renamedElement(Element element, String lexeme) {
    final replacement = renames[lexeme];
    if (replacement == null || replacement == lexeme) return null;
    if (!_isLegacyElement(element)) return null;
    final elementName = element.name;
    if (elementName != null && elementName != lexeme) return null;
    return replacement;
  }

  bool _isLegacyElement(Element element) {
    final uri = element.library?.uri;
    return _isLegacyLibraryUri(uri);
  }

  bool _isLegacyLibraryUri(Uri? uri) {
    if (uri == null) return false;
    final cached = _legacyLibraryCache[uri];
    if (cached != null) return cached;
    var result = false;
    if (uri.scheme == 'package') {
      final segments = uri.pathSegments;
      if (segments.isNotEmpty && _libraries.contains(segments.first)) {
        result = true;
      }
    }
    if (!result) {
      String? filePath;
      if (uri.scheme == 'file') {
        try {
          filePath = uri.toFilePath();
        } catch (_) {}
      } else if (uri.scheme == 'package') {
        try {
          filePath = session.uriConverter.uriToPath(uri);
        } catch (_) {}
      }
      if (filePath != null) {
        result = _isLegacyAbsolutePath(filePath);
      }
    }
    _legacyLibraryCache[uri] = result;
    return result;
  }

  bool _isLegacyAbsolutePath(String filePath) {
    final canonical = _canonicalizeIfPossible(filePath);
    for (final root in {rootPath, originalRootPath}) {
      for (final legacy in [
        p.join(root, 'lib', 'ui', 'liquid'),
        p.join(root, 'lib', 'src', 'liquid'),
      ]) {
        final normalizedLegacy = p.normalize(legacy);
        if (canonical == normalizedLegacy ||
            p.isWithin(normalizedLegacy, canonical)) {
          return true;
        }
      }
    }
    return false;
  }

  String _canonicalizeIfPossible(String filePath) {
    try {
      final file = File(filePath);
      if (file.existsSync()) {
        return p.normalize(file.resolveSymbolicLinksSync());
      }
    } catch (_) {}
    return p.normalize(filePath);
  }

  void addLeafEdit(int offset, int end, String replacement) {
    if (offset < 0 || end > content.length || end < offset) return;
    final key = '$offset:$end';
    final existing = _leafEdits[key];
    if (existing != null) return;
    _leafEdits[key] = _Edit(offset, end, replacement);
  }

  void recordCall(InstanceCreationExpression node) {
    final invokedClass = _invokedClass(node);
    if (invokedClass == null || !_isLegacyElement(invokedClass)) return;
    final className = invokedClass.name;
    if (className == null || !_legacyActionClasses.contains(className)) {
      return;
    }
    final slots = <_SlotArgument>[];
    for (final argument in node.argumentList.arguments) {
      if (argument is! NamedArgument) continue;
      if (!_slotNames.contains(argument.name.lexeme)) continue;
      final expression = argument.argumentExpression;
      slots.add(_SlotArgument(argument, expression, expression is NullLiteral));
    }
    if (slots.isEmpty) return;
    _calls.add(_SlotCall(node, className, slots));
  }

  Element? _invokedClass(InstanceCreationExpression node) {
    final type = node.staticType;
    if (type is InterfaceType) return type.element;
    return node.constructorName.element?.enclosingElement;
  }

  void recordDirective(StringLiteral literal) {
    final value = literal.stringValue;
    if (value == null) return;
    final replacement = _rewriteUri(value);
    if (replacement == null || replacement == value) return;
    final token = literal.beginToken;
    final lexeme = token.lexeme;
    final quoteIndex = lexeme.indexOf(RegExp('["\']'));
    if (quoteIndex < 0) return;
    final quote = lexeme[quoteIndex];
    final closingIndex = lexeme.lastIndexOf(quote);
    if (closingIndex <= quoteIndex) return;
    addLeafEdit(
      token.offset + quoteIndex + 1,
      token.offset + closingIndex,
      replacement,
    );
  }

  String? _rewriteUri(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    if (uri.scheme == 'package') {
      final segments = uri.pathSegments;
      if (segments.isEmpty) return null;
      final package = segments.first;
      final rest = segments.sublist(1);
      if (_libraries.contains(package)) {
        if (rest.length == 1 && rest.first == '$package.dart') return null;
        final mapped = _mapPathSegments(rest);
        if (_sameSegments(rest, mapped)) return null;
        return _withUriSuffix('package:$package/${mapped.join('/')}', uri);
      }
      if (!_isAppLegacyPackageUri(uri, package, rest)) return null;
      final mapped = _mapPathSegments(rest);
      if (_sameSegments(rest, mapped)) return null;
      return _withUriSuffix('package:$package/${mapped.join('/')}', uri);
    }
    if (!uri.hasScheme) {
      final resolved = p.normalize(p.join(p.dirname(path), uri.path));
      final mapped = _mapLegacyAbsolutePath(resolved);
      if (mapped == null) return null;
      var relative = p.posix.relative(
        _toPosix(mapped),
        from: _toPosix(p.dirname(path)),
      );
      if (raw.startsWith('./') && !relative.startsWith('./')) {
        relative = './$relative';
      }
      return _withUriSuffix(relative, uri);
    }
    if (uri.scheme == 'file') {
      String filePath;
      try {
        filePath = uri.toFilePath();
      } catch (_) {
        return null;
      }
      final mapped = _mapLegacyAbsolutePath(filePath);
      if (mapped == null) return null;
      return _withUriSuffix(Uri.file(mapped).toString(), uri);
    }
    return null;
  }

  bool _isAppLegacyPackageUri(Uri uri, String package, List<String> rest) {
    if (rest.length < 2 || rest[1] != 'liquid') return false;
    if (rest[0] != 'ui' && rest[0] != 'src') return false;
    if (package == appName) return true;
    try {
      final resolved = session.uriConverter.uriToPath(uri);
      if (resolved != null && _isLegacyAbsolutePath(resolved)) return true;
    } catch (_) {}
    return false;
  }

  bool _sameSegments(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  List<String> _mapPathSegments(List<String> segments) => [
    for (final segment in segments)
      if (segment == 'liquid')
        'droplet'
      else if (segment.startsWith('liquid_'))
        'droplet_${segment.substring('liquid_'.length)}'
      else
        segment,
  ];

  String? _mapLegacyAbsolutePath(String filePath) {
    final canonical = _canonicalizeIfPossible(filePath);
    for (final root in {rootPath, originalRootPath}) {
      for (final pair in [
        (
          p.normalize(p.join(root, 'lib', 'ui', 'liquid')),
          p.normalize(p.join(root, 'lib', 'ui', 'droplet')),
        ),
        (
          p.normalize(p.join(root, 'lib', 'src', 'liquid')),
          p.normalize(p.join(root, 'lib', 'src', 'droplet')),
        ),
      ]) {
        final legacy = pair.$1;
        if (canonical == legacy || p.isWithin(legacy, canonical)) {
          final relative = p.relative(canonical, from: legacy);
          final mapped = _mapPathSegments(p.posix.split(_toPosix(relative)));
          return p.normalize(p.joinAll([pair.$2, ...mapped]));
        }
      }
    }
    return null;
  }

  String _withUriSuffix(String value, Uri original) {
    final buffer = StringBuffer(value);
    if (original.hasQuery) buffer.write('?${original.query}');
    if (original.hasFragment) buffer.write('#${original.fragment}');
    return buffer.toString();
  }

  bool isLegacyImportUri(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return false;
    if (uri.scheme == 'package') {
      final segments = uri.pathSegments;
      if (segments.isEmpty) return false;
      if (_libraries.contains(segments.first)) return true;
      final rest = segments.sublist(1);
      return _isAppLegacyPackageUri(uri, segments.first, rest);
    }
    if (!uri.hasScheme) {
      final resolved = p.normalize(p.join(p.dirname(path), uri.path));
      return _isLegacyAbsolutePath(resolved);
    }
    if (uri.scheme == 'file') {
      try {
        return _isLegacyAbsolutePath(uri.toFilePath());
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  String _importPrefix(ImportDirective directive) {
    final keyword = directive.asKeyword;
    return keyword?.next?.lexeme ?? '';
  }

  bool _likelyExposesAction(ImportDirective directive) {
    final raw = directive.uri.stringValue;
    if (raw == null) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null) return false;
    final path = uri.path;
    return path.endsWith('/droplets_ui.dart') ||
        path.endsWith('/widgets.dart') ||
        path.endsWith('/action_button.dart') ||
        path.endsWith('/slide_to_confirm.dart') ||
        path.endsWith('/liquid_action_button.dart') ||
        path.endsWith('/droplet_action_button.dart') ||
        path.endsWith('/liquid_slide_to_confirm.dart') ||
        path.endsWith('/droplet_slide_to_confirm.dart');
  }

  void _ensurePhaseVisible(_SlotCall call, List<_Edit> edits) {
    final inlinePrefix =
        call.node.constructorName.type.importPrefix?.name.lexeme ?? '';
    ImportDirective? candidate;
    ImportDirective? fallback;

    for (final directive in unit.directives) {
      if (directive is! ImportDirective) continue;
      final raw = directive.uri.stringValue;
      if (raw == null || !isLegacyImportUri(raw)) continue;
      final prefix = _importPrefix(directive);
      if (inlinePrefix.isNotEmpty && prefix != inlinePrefix) continue;
      if (inlinePrefix.isEmpty && prefix.isNotEmpty) continue;
      if (_showCombinatorFor(directive, call.className) != null) {
        candidate = directive;
        break;
      }
      if (!directive.combinators.any((c) => c is ShowCombinator) &&
          !_directiveHides(directive, call.className) &&
          !_directiveHides(
            directive,
            renames[call.className] ?? call.className,
          )) {
        if (_likelyExposesAction(directive)) {
          fallback ??= directive;
        }
      }
    }
    candidate ??= fallback;
    if (candidate == null) {
      throw FormatException(
        'Cannot verify DropletActionPhase visibility in $path. '
        'Import the action directly before migrating. No files changed.',
        content,
        call.node.offset,
      );
    }
    final show = _showCombinatorFor(candidate, call.className);
    if (show != null) {
      final names = show.shownNames;
      if (!names.any((name) => name.token.lexeme == 'DropletActionPhase') &&
          _phasePromotedImports.add(candidate.offset)) {
        final last = names.lastOrNull;
        if (last != null) {
          edits.add(_Edit(last.end, last.end, ', DropletActionPhase'));
        }
      }
    }
    _removeHiddenPhase(candidate, edits);
  }

  bool _directiveHides(ImportDirective directive, String name) {
    for (final combinator in directive.combinators) {
      if (combinator is! HideCombinator) continue;
      for (final hidden in combinator.hiddenNames) {
        if (hidden.token.lexeme == name) return true;
      }
    }
    return false;
  }

  void _removeHiddenPhase(ImportDirective directive, List<_Edit> edits) {
    final combinators = <HideCombinator>[
      for (final combinator in directive.combinators)
        if (combinator is HideCombinator &&
            combinator.hiddenNames.any(
              (name) => name.token.lexeme == 'DropletActionPhase',
            ))
          combinator,
    ];
    if (combinators.isEmpty || !_phaseHiddenImports.add(directive.offset)) {
      return;
    }
    for (final combinator in combinators) {
      final hidden = combinator.hiddenNames;
      // Delete tokens separately so commas and newlines in comments survive.
      void remove(Token token, {int? start}) {
        var end = token.end;
        while (end < content.length &&
            (content.codeUnitAt(end) == 32 || content.codeUnitAt(end) == 9)) {
          end++;
        }
        edits.add(_Edit(start ?? token.offset, end, ''));
      }

      var retained = false;
      for (var i = 0; i < hidden.length; i++) {
        final token = hidden[i].token;
        final drop = token.lexeme == 'DropletActionPhase';
        if (i > 0 && (drop || !retained)) {
          final comma = token.previous!;
          if (comma.lexeme != ',') {
            throw FormatException(
              'Invalid hide clause in $path. No files changed.',
            );
          }
          remove(comma);
        }
        if (drop) {
          remove(token);
        } else {
          retained = true;
        }
      }
      if (!retained) {
        var start = combinator.offset;
        while (start > 0 &&
            (content.codeUnitAt(start - 1) == 32 ||
                content.codeUnitAt(start - 1) == 9)) {
          start--;
        }
        remove(combinator.keyword, start: start);
      }
    }
  }

  ShowCombinator? _showCombinatorFor(
    ImportDirective directive,
    String oldClassName,
  ) {
    for (final combinator in directive.combinators) {
      if (combinator is! ShowCombinator) continue;
      for (final name in combinator.shownNames) {
        final lexeme = name.token.lexeme;
        if (lexeme == oldClassName ||
            lexeme == renames[oldClassName] ||
            renames[lexeme] == renames[oldClassName]) {
          return combinator;
        }
      }
    }
    return null;
  }
}

class _Collector extends RecursiveAstVisitor<void> {
  _Collector(this.migration);
  final _FileMigration migration;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    if (element != null) {
      final replacement = migration.renamedElement(element, node.token.lexeme);
      if (replacement != null) {
        migration.addLeafEdit(
          node.token.offset,
          node.token.offset + node.token.length,
          replacement,
        );
      }
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    final element = node.element;
    if (element != null) {
      final replacement = migration.renamedElement(element, node.name.lexeme);
      if (replacement != null) {
        migration.addLeafEdit(
          node.name.offset,
          node.name.offset + node.name.length,
          replacement,
        );
      }
    }
    super.visitNamedType(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    migration.recordCall(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitImportDirective(ImportDirective node) {
    migration.recordDirective(node.uri);
    for (final configuration in node.configurations) {
      migration.recordDirective(configuration.uri);
    }
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    migration.recordDirective(node.uri);
    for (final configuration in node.configurations) {
      migration.recordDirective(configuration.uri);
    }
    super.visitExportDirective(node);
  }

  @override
  void visitPartDirective(PartDirective node) {
    migration.recordDirective(node.uri);
    super.visitPartDirective(node);
  }

  @override
  void visitPartOfDirective(PartOfDirective node) {
    final uri = node.uri;
    if (uri != null) migration.recordDirective(uri);
    super.visitPartOfDirective(node);
  }
}

String _applyEdits(String source, List<_Edit> edits) {
  final sorted = [...edits]
    ..sort((a, b) {
      final offsetCompare = a.offset.compareTo(b.offset);
      if (offsetCompare != 0) return offsetCompare;
      return a.end.compareTo(b.end);
    });
  final buffer = StringBuffer();
  var cursor = 0;
  for (final edit in sorted) {
    if (edit.offset < cursor ||
        edit.offset > source.length ||
        edit.end > source.length ||
        edit.end < edit.offset) {
      continue;
    }
    buffer.write(source.substring(cursor, edit.offset));
    buffer.write(edit.replacement);
    cursor = edit.end;
  }
  buffer.write(source.substring(cursor));
  return buffer.toString();
}
