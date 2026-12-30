import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shiki_flutter/engine.dart';
import 'package:shiki_flutter/langs.dart' show CodeLanguages;

import 'catalog_appearance.dart';
import 'catalog_text.dart';
import 'catalog_reference_content.dart' show CatalogCodeLanguage;

/// The only colors we map to token scopes are the ones in the pinned site's
/// styles.css (54339a38). It displays TSX; types and named arguments are the
/// Dart equivalents of its tags and attributes, not a copy of its JS lexer.
ShikiTheme _theme(CatalogAppearance a) {
  final dark = a.isDark;
  final base = dark ? '#F4F4F5' : '#0B0B0C';
  Map<String, dynamic> rule(
    String scope,
    String color, {
    bool italic = false,
  }) => {
    'scope': scope.split(', '),
    'settings': {'foreground': color, if (italic) 'fontStyle': 'italic'},
  };
  final name = 'liquid-docs-${a.name}';
  return ShikiTheme(
    id: name,
    type: a.name,
    json: jsonEncode({
      'name': name,
      'type': a.name,
      'colors': {
        'editor.foreground': base,
        'editor.background': dark ? '#0D0E10' : '#F6F6F7',
      },
      'tokenColors': [
        {
          'settings': {'foreground': base},
        },
        rule(
          'keyword, storage, constant.language, support.function.builtin.shell, entity.name.command.shell, entity.name.function.call.shell, meta.statement.command.name.basic.shell',
          dark ? '#F37AC2' : '#B4237E',
        ),
        rule('string', dark ? '#6FD3A3' : '#0A7D55'),
        rule(
          'entity.name.type, support.class, support.type, storage.type.primitive.dart',
          dark ? '#7CB0FF' : '#2463D6',
        ),
        rule(
          'variable.parameter, entity.other.attribute-name, entity.name.tag.yaml, meta.mapping.key.yaml string',
          dark ? '#F2C27B' : '#8A4F00',
        ),
        rule(
          'comment, punctuation.definition.comment',
          dark ? '#7B7B85' : '#707078',
          italic: true,
        ),
      ],
    }),
  );
}

final _engine = ShikiHighlighter();
final _themes = {for (final a in CatalogAppearance.values) a: _theme(a)};
CodeLanguage? _grammar(CatalogCodeLanguage language) => switch (language) {
  CatalogCodeLanguage.dart => CodeLanguages.dart,
  CatalogCodeLanguage.yaml => CodeLanguages.yaml,
  CatalogCodeLanguage.shell => CodeLanguages.shellscript,
  CatalogCodeLanguage.plain => null,
};

/// Keep raw UTF-16 offsets (and omitted CRLF, blank lines and final newline)
/// intact; concatenating token lines with a guessed newline loses information.
TextSpan _span(String source, List<List<ThemedToken>> lines) {
  final spans = <TextSpan>[];
  final styles = <(String?, bool), TextStyle>{};
  var cursor = 0;
  for (final line in lines) {
    for (final t in line) {
      if (t.offset > cursor) {
        spans.add(TextSpan(text: source.substring(cursor, t.offset)));
      }
      if (t.content.isEmpty) continue;
      final end = t.offset + t.content.length;
      final style = styles.putIfAbsent((t.color, t.fontStyle & 1 != 0), () {
        final hex = t.color;
        final c = hex == null || hex.isEmpty
            ? null
            : Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
        return TextStyle(
          color: c,
          fontStyle: t.fontStyle & 1 != 0 ? FontStyle.italic : null,
        );
      });
      spans.add(TextSpan(text: source.substring(t.offset, end), style: style));
      cursor = end;
    }
  }
  if (cursor < source.length) {
    spans.add(TextSpan(text: source.substring(cursor)));
  }
  return TextSpan(children: spans);
}

/// One native selectable paragraph; the surrounding gallery owns copy, scroll
/// and the selection menu. No Material/FFI/JS widget enters the Flutter tree.
class CatalogCodeText extends StatefulWidget {
  const CatalogCodeText(
    this.source, {
    super.key,
    this.textKey,
    this.language = CatalogCodeLanguage.dart,
  });
  final String source;
  final Key? textKey;
  final CatalogCodeLanguage language;
  @override
  State<CatalogCodeText> createState() => _CatalogCodeTextState();
}

class _CatalogCodeTextState extends State<CatalogCodeText> {
  (String, CatalogCodeLanguage, CatalogAppearance)? _key;
  late TextSpan _current;
  void _update(CatalogAppearance a) {
    final key = (widget.source, widget.language, a);
    if (key == _key) return;
    _key = key;
    final source = widget.source, lang = _grammar(widget.language);
    _current = TextSpan(text: source);
    if (lang == null || source.isEmpty) return;
    final theme = _themes[a]!;
    _engine.ensureLanguage(lang);
    _engine.ensureShikiTheme(theme);
    final args = TokenizeOptions(lang: lang.id, theme: theme.id);
    if (source.length <= 4096) {
      _current = _span(source, _engine.codeToTokens(source, args));
      return;
    }
    final cached = _engine.peekTokens(source, args);
    if (cached != null) {
      _current = _span(source, cached);
      return;
    }
    // Long live demo files stay visible immediately. Ignore a late result
    // after navigating to a different file or changing theme.
    _engine
        .codeToTokensAsync(source, args)
        .then(
          (tokens) {
            if (mounted && _key == key) {
              setState(() => _current = _span(source, tokens));
            }
          },
          onError: (Object error, StackTrace stack) {
            if (mounted && _key == key) {
              FlutterError.reportError(
                FlutterErrorDetails(
                  exception: error,
                  stack: stack,
                  library: 'gallery code highlighting',
                ),
              );
            }
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final a = CatalogAppearance.of(context);
    _update(a);
    return Text.rich(
      _current,
      key: widget.textKey,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontFamily: 'Geist Mono',
        fontFamilyFallback: catalogFontFallback,
        fontSize: 13,
        height: 1.55,
        color: a.foreground,
      ),
    );
  }
}
