import 'dart:ui' as ui;

import 'liquid_material.dart';

/// Internal, process-scoped program cache. Programs are immutable; surfaces
/// retain their own mutable fragment shaders.
abstract final class LiquidShaderPrograms {
  static final _programs = <String, Future<ui.FragmentProgram>>{};

  static String assetFor(LiquidMaterial material, {required bool explicit}) {
    final mode = material.optics.bendMode;
    final frost = material.blurSigma > .01 ? 'frost' : 'clear';
    final reflection = explicit && material.optics.reflection > 0;
    final live = explicit ? '' : '_live';
    if (material.optics.pressLight != null) {
      if (mode != .edge || material.optics.reflection != 0) {
        throw ArgumentError(
          'Press lighting requires edge optics without reflection',
        );
      }
      return 'packages/liquid_ui/shaders/surface_edge_${frost}_press$live.frag';
    }
    if (reflection && mode != .edge) {
      return 'packages/liquid_ui/shaders/surface.frag';
    }
    final suffix = reflection ? '_reflection' : '';
    return 'packages/liquid_ui/shaders/surface_${mode.name}_$frost$suffix$live.frag';
  }

  static Future<ui.FragmentProgram> load(
    LiquidMaterial material, {
    required bool explicit,
  }) => loadAsset(assetFor(material, explicit: explicit));

  static Future<ui.FragmentProgram> loadAsset(String asset) {
    return _programs.putIfAbsent(asset, () async {
      try {
        return await ui.FragmentProgram.fromAsset(asset);
      } catch (_) {
        _programs.remove(asset);
        rethrow;
      }
    });
  }
}
