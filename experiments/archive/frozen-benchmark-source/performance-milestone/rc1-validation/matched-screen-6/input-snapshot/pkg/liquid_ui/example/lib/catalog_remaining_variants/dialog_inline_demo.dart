import 'package:flutter/services.dart';
import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-dialog-inline: a bounded album with a local dim and pane.
/// Focus is requested within the pane; full modal focus trapping and the
/// upstream refractive dialog entrance are not provided.
class DialogInlineDemo extends StatefulWidget {
  const DialogInlineDemo({super.key});
  @override
  State<DialogInlineDemo> createState() => _DialogInlineDemoState();
}

class _DialogInlineDemoState extends State<DialogInlineDemo> {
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
  final _trigger = FocusNode();
  bool _open = false, _copied = false;

  void _close({bool copied = false}) {
    setState(() {
      _open = false;
      if (copied) _copied = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _trigger.requestFocus();
    });
  }

  @override
  void dispose() {
    _trigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 400),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: Stack(
              children: [
                ExcludeFocus(
                  excluding: _open,
                  child: ExcludeSemantics(
                    excluding: _open,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 4,
                            children: [Text('Lisbon, May'), Text('8 photos')],
                          ),
                          const SizedBox(height: 12),
                          for (var row = 0; row < 2; row++) ...[
                            Row(
                              children: [
                                for (var col = 0; col < 4; col++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(3),
                                      child: AspectRatio(
                                        aspectRatio: 1,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: _colors[row * 4 + col],
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          LiquidButton.icon(
                            focusNode: _trigger,
                            onPressed: () => setState(() => _open = true),
                            icon: const Icon(Icons.link),
                            label: Text(
                              _copied ? 'Link copied' : 'Share album',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_open)
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: _close,
                      child: ColoredBox(color: Colors.black45),
                    ),
                  ),
                if (_open)
                  Positioned.fill(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: CallbackShortcuts(
                          bindings: {
                            const SingleActivator(LogicalKeyboardKey.escape):
                                _close,
                          },
                          child: FocusScope(
                            autofocus: true,
                            child: LiquidCard(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Share This Album',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const Text(
                                      'Anyone with the link can see all 8 photos. You can turn it off at any time.',
                                    ),
                                    Wrap(
                                      spacing: 8,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        TextButton(
                                          autofocus: true,
                                          onPressed: _close,
                                          child: const Text('Not Now'),
                                        ),
                                        FilledButton(
                                          onPressed: () async {
                                            await Clipboard.setData(
                                              const ClipboardData(
                                                text: 'https://example.com/album/lisbon-may',
                                              ),
                                            );
                                            if (mounted) _close(copied: true);
                                          },
                                          child: const Text('Copy Link'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Text('Local album; example link. No full modal focus trap.'),
      ],
    ),
  );
}
