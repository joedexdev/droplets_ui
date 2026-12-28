import '../catalog_appearance.dart';
import '../catalog_icons.dart';
import '../catalog_demos/reference_button_icon.dart';

import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-button-scrim. Actual flat color and scrim paint
/// beneath the controls; local actions do not book travel or play a film.
class ButtonScrimDemo extends StatefulWidget {
  const ButtonScrimDemo({super.key});

  @override
  State<ButtonScrimDemo> createState() => _ButtonScrimDemoState();
}

class _ButtonScrimDemoState extends State<ButtonScrimDemo> {
  String _status = 'Choose a preview';
  static const _background = CustomPaint(
    painter: _Scene(),
    child: SizedBox.expand(),
  );
  static const _eyebrowStyle = TextStyle(
    fontFamily: 'Geist',
    height: 16 / 12,
    color: CatalogAppearance.white70,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.16,
  );
  static const _titleStyle = TextStyle(
    fontFamily: 'Geist',
    color: CatalogAppearance.white,
    fontSize: 36,
    height: 1.05,
    fontWeight: FontWeight.w600,
    letterSpacing: -.9,
  );
  static const _actionStyle = TextStyle(
    fontFamily: 'Geist',
    height: 1.5,
    letterSpacing: 0,
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  // The pinned scene is 384px. Larger text or an unusually narrow preview
  // may need more space; measure the actual copy instead of clipping it.
  double _sceneHeight(BuildContext context, double width) {
    final inner = math.max(1.0, width - 64);
    Size measure(String text, TextStyle style, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: maxWidth);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final eyebrow = measure('TROMSØ · WINTER SEASON', _eyebrowStyle, inner);
    final title = measure(
      'Chase the northern lights',
      _titleStyle,
      math.min(384.0, inner),
    );
    final actionWidth = math.max(1.0, inner - 74);
    final trip = measure('Plan the trip', _actionStyle, actionWidth);
    final film = measure('Watch the film', _actionStyle, actionWidth);
    final actionsHeight = trip.width + film.width + 148 + 12 <= inner
        ? math.max(48.0, math.max(trip.height, film.height))
        : math.max(48.0, trip.height) + math.max(48.0, film.height) + 12;
    return math.max(
      384.0,
      64 + eyebrow.height + 8 + title.height + 24 + actionsHeight,
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    liveRegion: true,
    label: _status,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 672),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            width: double.infinity,
            height: _sceneHeight(context, constraints.maxWidth),
            child: DropletScene(
              background: _background,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TROMSØ · WINTER SEASON',
                        style: _eyebrowStyle,
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 384),
                        child: const Text(
                          'Chase the northern lights',
                          style: _titleStyle,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          DropletButton(
                            material: const DropletMaterial(
                              // The fixed scene is dark in both document themes. The
                              // reference glass samples it and chooses black, not white.
                              tint: Color(0x59000000),
                            ),
                            style: const DropletButtonStyle(
                              minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                              padding: WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 24),
                              ),
                              textStyle: WidgetStatePropertyAll(_actionStyle),
                              iconSize: WidgetStatePropertyAll(18),
                              foregroundColor: WidgetStatePropertyAll(
                                CatalogAppearance.white,
                              ),
                            ),
                            onPressed: () => setState(
                              () => _status = 'Trip preview selected',
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: Text('Plan the trip')),
                                SizedBox(width: 8),
                                ReferenceIcon(
                                  CatalogIcons.arrow_forward,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                          DropletButton.icon(
                            material: const DropletMaterial(
                              tint: Color(0x26000000),
                            ),
                            style: const DropletButtonStyle(
                              minimumSize: WidgetStatePropertyAll(Size(0, 48)),
                              padding: WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 24),
                              ),
                              textStyle: WidgetStatePropertyAll(_actionStyle),
                              iconSize: WidgetStatePropertyAll(18),
                              foregroundColor: WidgetStatePropertyAll(
                                CatalogAppearance.white,
                              ),
                            ),
                            onPressed: () => setState(
                              () => _status = 'Film preview selected',
                            ),
                            icon: const ReferenceIcon(
                              CatalogIcons.play_arrow,
                              size: 18,
                            ),
                            label: const Text('Watch the film'),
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
  );
}

class _Scene extends CustomPainter {
  const _Scene();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(const Color(0xFF0B1030), BlendMode.src);
    for (final (center, radius, color) in [
      (const Offset(96, 64), 160.0, const Color(0xFF22D3EE)),
      (Offset(size.width - 160, 16), 144.0, const Color(0xFFA855F7)),
      (
        Offset(size.width - 112, size.height - 80),
        192.0,
        const Color(0xFFEC4899),
      ),
      (Offset(256, size.height), 160.0, const Color(0xFF1D4ED8)),
    ]) {
      canvas.drawCircle(center, radius, paint..color = color);
    }
    canvas.drawRect(Offset.zero & size, paint..color = const Color(0x59000000));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Scene oldDelegate) => false;
}
