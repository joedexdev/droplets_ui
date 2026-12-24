import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'fixture.dart';

// Portable API scaffold. Native mobile argument/output plumbing is not implemented.
void main(List<String> args) => launch(args, RendererAdapter());

class RendererAdapter extends Adapter {
  @override
  String get id => 'liquid_glass_renderer';
  @override
  Map<String, Object?> get configuration => {
    'version': '1.0.0-dev.3',
    'commit': '9292da98aa1b07953cab098b725a988546f22414',
    'quality': 'real Impeller + Flutter GPU required; defaults',
  };
  @override
  Future<void> initialize() async {
    if (!(Platform.isMacOS || Platform.isIOS || Platform.isAndroid) ||
        !ui.ImageFilter.isShaderFilterSupported)
      throw UnsupportedError(
        'Real renderer unavailable on this platform/backend',
      );
  }

  @override
  Widget scene(FixtureFrame f) => f.overlay(
    LiquidGlass.withOwnLayer(
      shape: LiquidRoundedRectangle(borderRadius: f.radius),
      child: const SizedBox.expand(),
    ),
  );
}
