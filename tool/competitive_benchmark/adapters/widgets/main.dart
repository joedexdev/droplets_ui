import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'fixture.dart';

void main(List<String> args) => launch(args, WidgetsAdapter());

class WidgetsAdapter extends Adapter {
  @override
  String get id => 'liquid_glass_widgets';
  @override
  Map<String, Object?> get configuration => {
    'version': '1.26.1',
    'commit': '7f6370053d5562356c6a677e6ade81d54a2431ae',
    'quality': 'standard lightweight, explicit backgroundKey capture',
    'settings':
        'default optical model, clear tint, blur 5, no shadow elevation',
    'freshnessLimitation': 'Pinned lightweight capture refreshes on lens position/size changes, not on source-only motion; static lens scroll may retain stale captured pixels.',
    'premiumWindows': 'unsupported; no claim of premium refraction',
  };
  @override
  Future<void> initialize() =>
      LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  @override
  Widget scene(FixtureFrame f) => f.overlay(
    LightweightLiquidGlass(
      shape: LiquidRoundedRectangle(borderRadius: f.radius),
      backgroundKey: f.sourceKey,
      settings: const LiquidGlassSettings(
        glassColor: Color(0x00000000),
        blur: 5,
        shadowElevation: 0,
      ),
      child: const SizedBox.expand(),
    ),
  );
}
