import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'fixture.dart';

void main(List<String> args) {
  const blur = bool.fromEnvironment('COMPETITIVE_BLUR');
  launch(args, StockAdapter(blur));
}

class StockAdapter extends Adapter {
  StockAdapter(this.blur);
  final bool blur;
  @override
  String get id => blur ? 'stock-blur' : 'stock-no-glass';
  @override
  bool get expectsEffect => blur;
  @override
  Map<String, Object?> get configuration => {
    'blurSigma': blur ? 8 : 0,
    'qualityEquivalence': false,
  };
  @override
  Widget scene(FixtureFrame f) => f.overlay(
    blur
        ? ClipRRect(
            borderRadius: f.radii,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: const SizedBox.expand(),
            ),
          )
        : const SizedBox.expand(),
  );
}
