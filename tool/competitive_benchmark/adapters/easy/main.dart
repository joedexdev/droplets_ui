import 'package:flutter/widgets.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';

import 'fixture.dart';

void main(List<String> args) => launch(args, EasyAdapter());

class EasyAdapter extends Adapter {
  @override
  String get id => 'liquid_glass_easy';
  @override
  Map<String, Object?> get configuration => {
    'version': '5.2.0',
    'commit': 'ba732aa38927a05c2a8604f843fa4bb54b87fb14',
    'quality': 'full capture lens, no lite fallback requested',
    'capture': 'explicit Skia capture path, full view, sync; realTimeCapture only for scroll; default refresh rate',
    'settings': 'rounded rectangle, default refraction index 1.1/width 12, transparent tint, blur 0',
  };
  @override
  Future<void> initialize() async {
    LiquidGlassEngine.liteGlassOnSkia = false;
    LiquidGlassEngine.liteGlassOnImpeller = false;
  }

  @override
  Widget scene(FixtureFrame f) => LiquidGlassView(
    key: ValueKey(f.scroll),
    backgroundWidget: f.source,
    pixelRatio: f.dpr,
    realTimeCapture: f.scroll,
    useSync: true,
    useImpellerBackdrop: false,
    child: Stack(
      children: [
        f.position(
          LiquidGlassLens(
            style: LiquidGlassStyle(
              shape: LiquidGlassShape.roundedRectangle(cornerRadius: f.radius),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    ),
  );
}
