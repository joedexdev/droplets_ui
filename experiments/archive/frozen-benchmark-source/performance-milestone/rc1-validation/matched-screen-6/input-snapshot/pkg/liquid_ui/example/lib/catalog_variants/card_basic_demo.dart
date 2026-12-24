import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-card-basic. The user moves actual painted color
/// rows behind a real LiquidCard. This finite motion replaces the upstream
/// continuous marquee in the preview; live optical parity is unverified.
class CardBasicDemo extends StatefulWidget {
  const CardBasicDemo({super.key});

  @override
  State<CardBasicDemo> createState() => _CardBasicDemoState();
}

class _CardBasicDemoState extends State<CardBasicDemo> {
  bool _shifted = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final material = LiquidMaterial(
      tint: theme.colorScheme.surface.withValues(alpha: .72),
      blurSigma: 3,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _shifted ? 88 : 0),
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 700),
                  builder: (_, phase, _) => CustomPaint(
                    painter: _Bands(phase, theme.colorScheme.surface),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 8,
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 152,
                      child: LiquidCard(
                        material: material,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Cairo'),
                              Text('21°', style: theme.textTheme.displaySmall),
                              const Icon(Icons.cloud_outlined),
                              const Text('Partly cloudy'),
                              const Text('H 23° / L 14°'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 152,
                      child: LiquidCard(
                        material: material,
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Today',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 12),
                              Text('Design review'),
                              Text('10:00 · Studio'),
                              SizedBox(height: 12),
                              Text('Team standup'),
                              Text('14:30 · Room 4'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LiquidButton(
          onPressed: () => setState(() => _shifted = !_shifted),
          child: const Text('Move color rows'),
        ),
        const Text('Sample data. Live optics depend on the renderer.'),
      ],
    );
  }
}

class _Bands extends CustomPainter {
  const _Bands(this.phase, this.background);
  final double phase;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(background, BlendMode.src);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    const colors = [
      Color(0xFF0A84FF),
      Color(0xFFFF6B3D),
      Color(0xFF30D158),
      Color(0xFFFF375F),
      Color(0xFFFFD60A),
      Color(0xFFBF5AF2),
    ];
    final paint = Paint();
    for (var row = 0; row < 2; row++) {
      final shift = row == 0 ? phase : 88 - phase;
      final y = size.height * (row == 0 ? .27 : .60);
      for (var i = -2; i * 88 < size.width + 88; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(i * 88.0 + shift, y, 76, 38),
            const Radius.circular(19),
          ),
          paint..color = colors[(i + row * 3) % colors.length],
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Bands oldDelegate) =>
      phase != oldDelegate.phase || background != oldDelegate.background;
}
