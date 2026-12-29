import 'dart:ui' as ui;

import 'droplet_material.dart';
import 'droplet_prefilter.dart' show warmUpPrefilterGamma;

/// Internal, process-scoped program cache. Programs are immutable; surfaces
/// retain their own mutable fragment shaders.
abstract final class DropletShaderPrograms {
  static final _programs = <String, Future<ui.FragmentProgram>>{};
  static final _resolved = <String, ui.FragmentProgram>{};

  /// Synchronous cache lookup so newly mounted surfaces reuse already-loaded
  /// programs on their very first frame without a fallback flash or extra build.
  static ui.FragmentProgram? cachedAsset(String asset) => _resolved[asset];

  /// Whether [material] can use the 1-read prefiltered Gaussian frost program
  /// for explicit/scene sources.
  static bool canPrefilter(DropletMaterial material, {required bool explicit}) {
    if (!explicit ||
        material.isSolid ||
        material.isTinted ||
        material.blurSigma <= .01) {
      return false;
    }
    final o = material.optics;
    if (o.reflection != 0 || (o.frostEdge - 1.0).abs() > 0.001) return false;
    if (o.pressLight != null && o.bendMode != .edge) return false;
    return true;
  }

  static String assetFor(
    DropletMaterial material, {
    required bool explicit,
    bool prefiltered = false,
  }) {
    final mode = material.optics.bendMode;
    if (material.isTinted && mode == .edge) {
      final press = material.optics.pressLight == null ? '' : '_press';
      final live = explicit ? '' : '_live';
      return 'packages/droplets_ui/shaders/surface_edge_tinted$press$live.frag';
    }
    final frost = material.blurSigma > .01 ? 'frost' : 'clear';
    final reflection = explicit && material.optics.reflection > 0;
    final live = explicit ? '' : '_live';
    final usePrefilter =
        prefiltered && canPrefilter(material, explicit: explicit);
    if (material.optics.pressLight != null) {
      if (mode != .edge) {
        throw ArgumentError('Press lighting requires edge optics');
      }
      if (reflection) {
        return 'packages/droplets_ui/shaders/surface_edge_${frost}_press_reflection.frag';
      }
      final pre = usePrefilter ? '_prefiltered' : '';
      return 'packages/droplets_ui/shaders/surface_edge_${frost}_press$pre$live.frag';
    }
    if (reflection && mode != .edge) {
      return 'packages/droplets_ui/shaders/surface.frag';
    }
    if (usePrefilter) {
      return 'packages/droplets_ui/shaders/surface_${mode.name}_frost_prefiltered.frag';
    }
    final suffix = reflection ? '_reflection' : '';
    return 'packages/droplets_ui/shaders/surface_${mode.name}_$frost$suffix$live.frag';
  }

  static Future<ui.FragmentProgram> load(
    DropletMaterial material, {
    required bool explicit,
    bool prefiltered = false,
  }) => loadAsset(
    assetFor(material, explicit: explicit, prefiltered: prefiltered),
  );

  static Future<ui.FragmentProgram> loadAsset(String asset) {
    final cached = _resolved[asset];
    if (cached != null) return Future<ui.FragmentProgram>.value(cached);
    return _programs.putIfAbsent(asset, () async {
      try {
        if (asset.contains('_frost') && asset.contains('_prefiltered')) {
          await warmUpPrefilterGamma();
        }
        final program = await ui.FragmentProgram.fromAsset(asset);
        _resolved[asset] = program;
        return program;
      } catch (_) {
        _programs.remove(asset);
        rethrow;
      }
    });
  }
}
