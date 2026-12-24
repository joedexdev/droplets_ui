import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart';

import 'fixture.dart';

// Mobile API scaffold. Native mobile argument/output plumbing is not implemented.
void main(List<String> args) => launch(args, LiquidumAdapter());

class LiquidumAdapter extends Adapter {
  @override
  String get id => 'liquidum';
  @override
  Map<String, Object?> get configuration => {
    'version': '1.0.3',
    'commit': 'a0541304526209c00b9a62a98cac5a29793bda14',
    'quality': 'clear, mobile Impeller required',
  };
  @override
  Future<void> initialize() async {
    if (!(Platform.isIOS || Platform.isAndroid) ||
        !ui.ImageFilter.isShaderFilterSupported)
      throw UnsupportedError('Liquidum declares iOS/Android Impeller only');
  }

  @override
  Widget scene(FixtureFrame f) => Stack(
    fit: StackFit.expand,
    children: [
      GlassBackdrop(child: f.source),
      f.position(
        Glass(
          style: GlassStyle.clear,
          radius: f.radius,
          child: const SizedBox.expand(),
        ),
      ),
    ],
  );
}
