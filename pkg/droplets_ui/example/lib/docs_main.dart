import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'catalog_text.dart';
import 'catalog_page.dart';

import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;

import 'catalog_appearance.dart';
import 'component_catalog.dart';

/// Standalone interactive documentation target, with optional local diagnostics.
void main() => runApp(const DropletDocsApp());

class DropletDocsApp extends StatefulWidget {
  const DropletDocsApp({super.key, this.diagnosticsBuilder, this.homeBuilder});

  final WidgetBuilder? diagnosticsBuilder;

  /// Alternate content for a documentation page (optics, theme and Navigator
  /// remain the same as the ordinary catalog). Used by visual regression.
  final WidgetBuilder? homeBuilder;

  @override
  State<DropletDocsApp> createState() => _DropletDocsAppState();
}

enum _AppearanceMode { system, light, dark }

class _DropletDocsAppState extends State<DropletDocsApp> {
  _AppearanceMode _mode = _AppearanceMode.system;
  static bool _licensesRegistered = false;

  @override
  void initState() {
    super.initState();
    if (!_licensesRegistered) {
      _licensesRegistered = true;
      LicenseRegistry.addLicense(() async* {
        for (final (name, file) in const [
          ('Geist', 'Geist-OFL.txt'),
          ('Geist Mono', 'GeistMono-OFL.txt'),
          ('Cal Sans', 'CalSans-OFL.txt'),
          ('Noto Sans Symbols', 'NotoSansSymbols-OFL.txt'),
          ('Noto Sans Symbols 2', 'NotoSansSymbols2-OFL.txt'),
        ]) {
          yield LicenseEntryWithLineBreaks([
            name,
          ], await rootBundle.loadString('assets/fonts/$file'));
        }
        yield LicenseEntryWithLineBreaks([
          'Hugeicons',
        ], await rootBundle.loadString('assets/licenses/hugeicons.txt'));
        yield LicenseEntryWithLineBreaks([
          'NumberFlow',
        ], await rootBundle.loadString('assets/licenses/number-flow.txt'));
        yield LicenseEntryWithLineBreaks([
          'Shiki Flutter',
          'Shiki Flutter Dart Engine',
          'Shiki Flutter Engine Interface',
        ], await rootBundle.loadString('assets/licenses/shiki-flutter.txt'));
        yield LicenseEntryWithLineBreaks(
          ['Shiki Flutter bundled grammars and themes'],
          await rootBundle.loadString(
            'assets/licenses/shiki-flutter-third-party-notices.txt',
          ),
        );
      });
    }
  }

  void _toggleTheme() => setState(() {
    _mode = switch (_mode) {
      _AppearanceMode.system => _AppearanceMode.light,
      _AppearanceMode.light => _AppearanceMode.dark,
      _AppearanceMode.dark => _AppearanceMode.system,
    };
  });

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Droplets UI — Interactive documentation',
    debugShowCheckedModeBanner: false,
    color: const Color(0xfffbfbfc),
    pageRouteBuilder: catalogRouteFactory,
    onGenerateRoute: catalogInboundDocsRoute,
    textStyle: CatalogType.bodyMedium,
    builder: (context, child) {
      final brightness = switch (_mode) {
        _AppearanceMode.light => Brightness.light,
        _AppearanceMode.dark => Brightness.dark,
        _AppearanceMode.system => MediaQuery.platformBrightnessOf(context),
      };
      final colors = brightness == Brightness.dark
          ? CatalogAppearance.dark
          : CatalogAppearance.light;
      return CatalogThemeAction(
        toggle: _toggleTheme,
        child: DropletBrightness(
          brightness: brightness,
          child: DefaultTextStyle(
            style: CatalogType.bodyMedium.copyWith(color: colors.foreground),
            child: IconTheme(
              data: IconThemeData(color: colors.foreground, size: 24),
              child: DropletNotificationHost(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
    },
    // Gather captures and paints the page, never the Navigator's overlay.
    home: DropletPageOpticsHost(
      child: widget.homeBuilder == null
          ? ComponentCatalog(
              diagnosticsBuilder: widget.diagnosticsBuilder,
              onToggleTheme: _toggleTheme,
            )
          : Builder(builder: widget.homeBuilder!),
    ),
  );
}
