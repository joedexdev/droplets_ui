import 'package:flutter/services.dart';

import '../catalog_demos/reference_button_stage.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// The pinned album, with a scene capture that excludes both the dim and
/// the trigger. A local Navigator confines the route, focus and barrier to
/// the album's viewport and reuses the reference dialog motion.
class DialogInlineDemo extends StatefulWidget {
  const DialogInlineDemo({super.key});
  @override
  State<DialogInlineDemo> createState() => _DialogInlineDemoState();
}

class _DialogInlineDemoState extends State<DialogInlineDemo> {
  final _trigger = FocusNode();
  bool _copied = false;

  Future<void> _share(BuildContext routeContext) async {
    final result = await showDropletDialog<bool>(
      context: routeContext,
      useRootNavigator: false,
      builder: (context) => DropletDialog(
        material: DropletDialog.referenceMaterial(
          DropletTheme.brightnessOf(context),
        ),
        insetPadding: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 23, 22, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Share This Album',
                style: TextStyle(
                  color: DropletPalette.of(context).onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Anyone with the link can see all 8 photos. You can turn it off at any time.',
                style: TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cancel = DropletDialogAction(
                    autofocus: true,
                    onPressed: () => Navigator.pop(context, false),

                    child: const Text('Not Now'),
                  );
                  final copy = DropletDialogAction(
                    onPressed: () => Navigator.pop(context, true),
                    role: DropletDialogActionRole.solid,
                    child: const Text('Copy Link'),
                  );
                  if (constraints.maxWidth < 210) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [copy, const SizedBox(height: 10), cancel],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: cancel),
                      const SizedBox(width: 10),
                      Expanded(child: copy),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      // Preserve the existing example's local clipboard behavior.
      await Clipboard.setData(
        const ClipboardData(text: 'https://example.com/album/lisbon-may'),
      );
      if (!mounted) return;
      setState(() => _copied = true);
    }
    _trigger.requestFocus();
  }

  @override
  void dispose() {
    _trigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 576,
    height: 416,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DropletScene(
        maxPixels: 1200000,
        background: const ExcludeSemantics(child: _AlbumBackground()),
        child: Navigator(
          pages: [
            ReferencePage(
              key: const ValueKey('inline-album'),
              child: Builder(
                builder: (routeContext) => Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: DropletButton.icon(
                      focusNode: _trigger,
                      onPressed: () => _share(routeContext),
                      icon: const DropletSymbol(DropletGlyph.link),
                      label: Text(_copied ? 'Link copied' : 'Share album'),
                    ),
                  ),
                ),
              ),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
      ),
    ),
  );
}

class _AlbumBackground extends StatelessWidget {
  const _AlbumBackground();
  static const _colors = [
    Color(0xFF0A84FF),
    Color(0xFFFF6B3D),
    Color(0xFFFFD60A),
    Color(0xFF30D158),
    Color(0xFFBF5AF2),
    Color(0xFFFF375F),
    Color(0xFF64D2FF),
    Color(0xFFFF9F0A),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final ink = dark ? const Color(0xffffffff) : const Color(0xFF171717);
    return ColoredBox(
      color: dark ? const Color(0xFF171717) : const Color(0xffffffff),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Lisbon, May',
                      style: TextStyle(
                        color: ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '8 photos',
                    style: TextStyle(
                      color: ink.withValues(alpha: .6),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            for (var row = 0; row < 2; row++) ...[
              if (row > 0) const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < 4; col++) ...[
                      if (col > 0) const SizedBox(width: 12),
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _colors[row * 4 + col],
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
