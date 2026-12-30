import 'dart:ui' show Brightness, lerpDouble;

import 'package:flutter/widgets.dart';

/// The three distinct refraction fields of the pinned reference engine.
enum DropletBendMode { edge, radial, bezel }

/// A local light spot. Coordinates and radius are logical pixels, measured
/// relative to the body's center (positive y is down).
@immutable
final class DropletLightSpot {
  const DropletLightSpot({
    this.center = Offset.zero,
    this.radius = 1,
    this.amount = 0,
  }) : assert(radius > 0 && radius < double.infinity),
       assert(amount >= 0 && amount <= 16);

  final Offset center;
  final double radius, amount;

  static const none = DropletLightSpot();

  DropletLightSpot copyWith({Offset? center, double? radius, double? amount}) =>
      DropletLightSpot(
        center: center ?? this.center,
        radius: radius ?? this.radius,
        amount: amount ?? this.amount,
      );

  static DropletLightSpot lerp(
    DropletLightSpot a,
    DropletLightSpot b,
    double t,
  ) => DropletLightSpot(
    center: Offset.lerp(a.center, b.center, t)!,
    radius: lerpDouble(a.radius, b.radius, t)!,
    amount: lerpDouble(a.amount, b.amount, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is DropletLightSpot &&
      center == other.center &&
      radius == other.radius &&
      amount == other.amount;
  @override
  int get hashCode => Object.hash(center, radius, amount);
}

/// Opt-in edge-profile interaction light. Keep this object present with zero
/// strengths at rest to retain the same specialized shader across animations.
@immutable
final class DropletPressLight {
  const DropletPressLight({
    this.direction = const Offset(1, 0),
    this.directionalMix = 0,
    this.glow = DropletLightSpot.none,
    this.white = DropletLightSpot.none,
  }) : assert(directionalMix >= 0 && directionalMix <= 1);

  final Offset direction;
  final double directionalMix;
  final DropletLightSpot glow, white;

  /// Direction supplied to the shader; a degenerate direction uses +x.
  Offset get normalizedDirection {
    final length = direction.distance;
    return length.isFinite && length > 1e-6
        ? direction / length
        : const Offset(1, 0);
  }

  static const none = DropletPressLight();

  DropletPressLight copyWith({
    Offset? direction,
    double? directionalMix,
    DropletLightSpot? glow,
    DropletLightSpot? white,
  }) => DropletPressLight(
    direction: direction ?? this.direction,
    directionalMix: directionalMix ?? this.directionalMix,
    glow: glow ?? this.glow,
    white: white ?? this.white,
  );

  /// Preserve positions and radii when interpolating to an absent light.
  DropletPressLight get unlit => copyWith(
    directionalMix: 0,
    glow: glow.copyWith(amount: 0),
    white: white.copyWith(amount: 0),
  );

  static DropletPressLight? lerp(
    DropletPressLight? a,
    DropletPressLight? b,
    double t,
  ) {
    if (t == 0) return a;
    if (t == 1) return b;
    if (a == null && b == null) return null;
    final start = a ?? b!.unlit;
    final end = b ?? a!.unlit;
    return DropletPressLight(
      direction: Offset.lerp(
        start.normalizedDirection,
        end.normalizedDirection,
        t,
      )!,
      directionalMix: lerpDouble(start.directionalMix, end.directionalMix, t)!,
      glow: DropletLightSpot.lerp(start.glow, end.glow, t),
      white: DropletLightSpot.lerp(start.white, end.white, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DropletPressLight &&
      direction == other.direction &&
      directionalMix == other.directionalMix &&
      glow == other.glow &&
      white == other.white;
  @override
  int get hashCode => Object.hash(direction, directionalMix, glow, white);
}

/// Source-derived optical face and tone-mapping profile for frosted and hybrid
/// surfaces (`glass-surface.tsx` FROSTED/HYBRID and `engine.ts` `faceFrost`,
/// `faceGlass`, `faceFinish`, and `faceHairline` at `64e81488`).
///
/// When attached to [DropletOptics.face] on an edge-frost material, the
/// surface shader evaluates the upstream face pipeline directly:
/// - `tabProfile` bezel bend (`bezel = min(20, shorter * 0.25)`,
///   `pull = min(1, 120 / shorter)`),
/// - gamma-weighted Gaussian frost (`pow(c, gamma)` averaged and inverted) on
///   full explicit and live programs (the 1-read prefiltered explicit shader
///   reuses the separable linear blur sampler),
/// - chroma-compressed saturation
///   (`saturation * (1 - 0.38 * smoothstep(0.12, 0.72, chroma))`),
/// - nonlinear lift/gain/curve tone mapping
///   (`lift + luma * (gain - curve * luma)`),
/// - outer edge bleed within 1 logical px of the rim (`0.6 * (1 - within)`),
/// - optional [dye] tint blend (`mix(seen, dye * (0.75 + 0.5 * luma), alpha)`),
/// - post-tone `faceFinish` top/directional rim sheen and bevel highlight (or
///   the kit's edge lighting at [kitLight] when `[kitLight] >= 0`, matching
///   upstream `HYBRID.dark`),
/// - exterior `faceHairline` stroke painted outside the surface clip when
///   [hairline] > 0.
@immutable
final class DropletFaceProfile {
  const DropletFaceProfile({
    required this.gamma,
    required this.lift,
    required this.gain,
    required this.curve,
    required this.saturation,
    required this.shine,
    required this.sheen,
    this.hairline = 0,
    this.hairlineCap = 0,
    this.follow = 0,
    this.kitLight = -1,
    this.spill = 1,
    this.dye,
    this.share = 1,
  }) : assert(gamma > 0 && gamma <= 4),
       assert(lift >= 0 && lift <= 1),
       assert(gain >= 0 && gain <= 4),
       assert(curve >= -2 && curve <= 4),
       assert(saturation >= 0 && saturation <= 4),
       assert(shine >= 0 && shine <= 4),
       assert(sheen >= 0 && sheen <= 4),
       assert(hairline >= 0 && hairline <= 2),
       assert(hairlineCap >= 0 && hairlineCap <= 1),
       assert(follow >= 0 && follow <= 1),
       assert(kitLight == -1 || (kitLight >= 0 && kitLight <= 2)),
       assert(spill >= 0 && spill <= 1),
       assert(share >= 0 && share <= 1);

  final double gamma;
  final double lift;
  final double gain;
  final double curve;
  final double saturation;
  final double shine;
  final double sheen;
  final double hairline;
  final double hairlineCap;

  /// Pointer-direction follow share (`0` = straight from above, `1` = follow).
  final double follow;

  /// When `>= 0`, suppresses `faceFinish` and rim spill and applies the kit's
  /// own edge lighting at this strength (upstream `HYBRID.dark`: `0.6`).
  final double kitLight;

  /// Rim surround color-spill factor (`0` disables, `1` matches upstream).
  final double spill;

  /// Optional dye applied after tone mapping (`uFaceTint` in `engine.ts`).
  final Color? dye;

  /// Share of this face blended over the underlying clear lens (`uFaceMore.x`
  /// in `engine.ts:1965,2378`). `1` renders the face alone (default); `0`
  /// renders the lens alone; values between blend `mix(lens, face, share)`
  /// in a single shader pass.
  final double share;

  /// Upstream `FROSTED.light` (`glass-surface.tsx:86`).
  static const frostedLight = DropletFaceProfile(
    gamma: 1.4,
    lift: 128 / 255,
    gain: 0.55,
    curve: 0.06,
    saturation: 1.2,
    shine: 0.198,
    sheen: 0.099,
    hairline: 0.38,
    hairlineCap: 0.3,
  );

  /// Upstream `FROSTED.dark` (`glass-surface.tsx:87`).
  static const frostedDark = DropletFaceProfile(
    gamma: 0.8,
    lift: 30 / 255,
    gain: 0.83,
    curve: 0.405,
    saturation: 1.3,
    shine: 0.275,
    sheen: 0.0825,
    hairline: 0.46,
    hairlineCap: 0.0,
  );

  /// Upstream `HYBRID.light` (`glass-surface.tsx:114,147-150`).
  static const hybridLight = DropletFaceProfile(
    gamma: 1.4,
    lift: 128 / 255,
    gain: 0.55,
    curve: 0.06,
    saturation: 1.2,
    shine: 0.198 * 1.5,
    sheen: 0.099,
    hairline: 0.38,
    hairlineCap: 0.3,
    follow: 1.0,
  );

  /// Upstream `HYBRID.dark` (`glass-surface.tsx:114,146,152`).
  static const hybridDark = DropletFaceProfile(
    gamma: 0.8,
    lift: 30 / 255,
    gain: 0.62,
    curve: 0.34,
    saturation: 1.3,
    shine: 0.275 * 1.5,
    sheen: 0.0825,
    hairline: 0.0,
    hairlineCap: 0.0,
    kitLight: 0.6,
  );

  /// Resolves the upstream `FROSTED` face profile for [brightness].
  static DropletFaceProfile frostedFor(Brightness brightness) =>
      brightness == Brightness.dark ? frostedDark : frostedLight;

  /// Resolves the upstream `HYBRID` face profile for [brightness].
  static DropletFaceProfile hybridFor(Brightness brightness) =>
      brightness == Brightness.dark ? hybridDark : hybridLight;

  /// Evaluates upstream's chroma-compressed lift/gain/curve tone stage
  /// (`engine.ts:1639-1651`) on an sRGB-domain input color.
  Color toneMap(Color input) {
    final r = input.r, g = input.g, b = input.b;
    final luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final hi = r > g ? (r > b ? r : b) : (g > b ? g : b);
    final lo = r < g ? (r < b ? r : b) : (g < b ? g : b);
    final chroma = hi - lo;
    final s = ((chroma - 0.12) / (0.72 - 0.12)).clamp(0.0, 1.0);
    final smooth = s * s * (3.0 - 2.0 * s);
    final effectiveSat = saturation * (1.0 - 0.38 * smooth);
    double outR = r, outG = g, outB = b;
    if (lift > 0) {
      final base = lift + luma * (gain - curve * luma);
      outR = (base + (r - luma) * effectiveSat).clamp(0.0, 1.0);
      outG = (base + (g - luma) * effectiveSat).clamp(0.0, 1.0);
      outB = (base + (b - luma) * effectiveSat).clamp(0.0, 1.0);
    }
    final tint = dye;
    if (tint != null && tint.a > 0) {
      final seenLuma = 0.2126 * outR + 0.7152 * outG + 0.0722 * outB;
      final k = 0.75 + 0.5 * seenLuma;
      outR = outR + ((tint.r * k).clamp(0.0, 1.0) - outR) * tint.a;
      outG = outG + ((tint.g * k).clamp(0.0, 1.0) - outG) * tint.a;
      outB = outB + ((tint.b * k).clamp(0.0, 1.0) - outB) * tint.a;
    }
    return Color.from(alpha: input.a, red: outR, green: outG, blue: outB);
  }

  /// Evaluates upstream's exterior `faceHairline` opacity (`engine.ts:1286`),
  /// capped at `0.9` before scaling by [share] (`engine.ts:1910`) so the rim
  /// fades smoothly as the face yields to a lens.
  double hairlineAlpha({required double pageLuma, required double normalY}) {
    if (hairline <= 0 || !share.isFinite || share <= 0) return 0;
    final clampedShare = share > 1 ? 1.0 : share;
    final edge = hairlineCap + (1.0 - hairlineCap) * (1.0 - normalY.abs());
    final denom = pageLuma > 0.35 ? pageLuma : 0.35;
    final v = hairline * edge / denom;
    return (v > 0.9 ? 0.9 : v) * clampedShare;
  }

  DropletFaceProfile copyWith({
    double? gamma,
    double? lift,
    double? gain,
    double? curve,
    double? saturation,
    double? shine,
    double? sheen,
    double? hairline,
    double? hairlineCap,
    double? follow,
    double? kitLight,
    double? spill,
    Color? dye,
    bool clearDye = false,
    double? share,
  }) => DropletFaceProfile(
    gamma: gamma ?? this.gamma,
    lift: lift ?? this.lift,
    gain: gain ?? this.gain,
    curve: curve ?? this.curve,
    saturation: saturation ?? this.saturation,
    shine: shine ?? this.shine,
    sheen: sheen ?? this.sheen,
    hairline: hairline ?? this.hairline,
    hairlineCap: hairlineCap ?? this.hairlineCap,
    follow: follow ?? this.follow,
    kitLight: kitLight ?? this.kitLight,
    spill: spill ?? this.spill,
    dye: clearDye ? null : dye ?? this.dye,
    share: share ?? this.share,
  );

  static DropletFaceProfile? lerp(
    DropletFaceProfile? a,
    DropletFaceProfile? b,
    double t,
  ) {
    if (t == 0) return a;
    if (t == 1) return b;
    if (a == null || b == null) return t < 0.5 ? a : b;
    final sameKitMode = (a.kitLight < 0) == (b.kitLight < 0);
    final kitLight = sameKitMode
        ? lerpDouble(a.kitLight, b.kitLight, t)!
        : (t < 0.5 ? a.kitLight : b.kitLight);
    final hairline = !sameKitMode && kitLight >= 0
        ? 0.0
        : lerpDouble(a.hairline, b.hairline, t)!;
    final shareA = a.share.isFinite ? a.share.clamp(0.0, 1.0) : 1.0;
    final shareB = b.share.isFinite ? b.share.clamp(0.0, 1.0) : 1.0;
    return DropletFaceProfile(
      gamma: lerpDouble(a.gamma, b.gamma, t)!,
      lift: lerpDouble(a.lift, b.lift, t)!,
      gain: lerpDouble(a.gain, b.gain, t)!,
      curve: lerpDouble(a.curve, b.curve, t)!,
      saturation: lerpDouble(a.saturation, b.saturation, t)!,
      shine: lerpDouble(a.shine, b.shine, t)!,
      sheen: lerpDouble(a.sheen, b.sheen, t)!,
      hairline: hairline,
      hairlineCap: lerpDouble(a.hairlineCap, b.hairlineCap, t)!,
      follow: lerpDouble(a.follow, b.follow, t)!,
      kitLight: kitLight,
      spill: lerpDouble(a.spill, b.spill, t)!,
      dye: (a.dye == null && b.dye == null)
          ? null
          : Color.lerp(
              a.dye ?? b.dye!.withValues(alpha: 0),
              b.dye ?? a.dye!.withValues(alpha: 0),
              t,
            ),
      share: lerpDouble(shareA, shareB, t)!.clamp(0.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DropletFaceProfile &&
      gamma == other.gamma &&
      lift == other.lift &&
      gain == other.gain &&
      curve == other.curve &&
      saturation == other.saturation &&
      shine == other.shine &&
      sheen == other.sheen &&
      hairline == other.hairline &&
      hairlineCap == other.hairlineCap &&
      follow == other.follow &&
      kitLight == other.kitLight &&
      spill == other.spill &&
      dye == other.dye &&
      share == other.share;

  @override
  int get hashCode => Object.hash(
    gamma,
    lift,
    gain,
    curve,
    saturation,
    shine,
    sheen,
    hairline,
    hairlineCap,
    follow,
    kitLight,
    spill,
    dye,
    share,
  );
}

/// Optical controls. Distances are logical pixels except [refraction] and
/// [bendDepth], which are multipliers of the selected reference profile.
@immutable
final class DropletOptics {
  const DropletOptics({
    this.refraction = 1,
    this.dispersion = 0.12,
    this.magnify = 0,
    this.thickness = 0,
    this.saturation = 1,
    this.light = 1,
    this.bendCurve = 1.6,
    this.bendDepth = 1,
    this.frostMix = 1,
    this.bendMode = .edge,
    this.clearBlur = 0,
    this.clearBlurEdge = 0,
    this.frostEdge = 1,
    this.bezelDepth = 0,
    this.bezelZoom = 1,
    this.bezelShine = 0,
    this.reflection = 0,
    this.reflectionReach = 0,
    this.pressLight,
    this.face,
  }) : assert(refraction >= 0 && refraction <= 4),
       assert(dispersion >= 0 && dispersion <= 4),
       assert(magnify >= 0 && magnify <= 4),
       assert(thickness >= 0 && thickness <= 128),
       assert(saturation >= 0 && saturation <= 4),
       assert(light >= 0 && light <= 2),
       assert(bendCurve >= 0.05 && bendCurve <= 16),
       assert(bendDepth >= 0.05 && bendDepth <= 4),
       assert(frostMix >= 0 && frostMix <= 1),
       assert(clearBlur >= 0 && clearBlur <= 8),
       assert(clearBlurEdge >= 0 && clearBlurEdge <= 8),
       assert(frostEdge >= 0.05 && frostEdge <= 4),
       assert(bezelDepth >= 0 && bezelDepth <= 128),
       assert(bezelZoom >= 0.25 && bezelZoom <= 8),
       assert(bezelShine >= 0 && bezelShine <= 1),
       assert(reflection >= 0 && reflection <= 1),
       assert(reflectionReach >= 0 && reflectionReach <= 128);

  static const none = DropletOptics(refraction: 0, dispersion: 0, light: 0);

  final double refraction, dispersion, magnify, thickness, saturation, light;
  final double bendCurve, bendDepth, frostMix;
  final DropletBendMode bendMode;

  /// Reference mip-level controls. Runtime effects approximate the footprint.
  final double clearBlur, clearBlurEdge;
  final double frostEdge;

  /// Zero chooses the reference default min(30% of short side, 36 px).
  final double bezelDepth;
  final double bezelZoom, bezelShine;

  /// Reflection of the supplied explicit/scene image around the lens. A live
  /// backdrop filter cannot provide a separately captured surrounding image.
  final double reflection;

  /// Zero derives reach from height, clamped to 24–96 logical pixels.
  final double reflectionReach;

  /// Optional localized press light, supported only by specialized clear and
  /// frosted edge programs with [reflection] equal to zero. Unsupported
  /// combinations are rejected when the optical program is selected, rather
  /// than silently falling back to another shader. Keep both animation
  /// endpoints non-null (use [DropletPressLight.unlit] at rest) to retain the
  /// press program without visible light. To change profiles, remove the
  /// press configuration first with `copyWith(clearPressLight: true)`.
  /// This describes an interior light, not an exterior halo or shadow.
  final DropletPressLight? pressLight;

  /// Optional upstream face/tone profile for edge-frost surfaces. When non-null
  /// on an edge-frost material, the surface shader executes the source-derived
  /// `faceFrost` / `faceGlass` / `faceFinish` pipeline instead of the legacy
  /// flat alpha-tint approximation.
  final DropletFaceProfile? face;

  DropletOptics copyWith({
    double? refraction,
    double? dispersion,
    double? magnify,
    double? thickness,
    double? saturation,
    double? light,
    double? bendCurve,
    double? bendDepth,
    double? frostMix,
    DropletBendMode? bendMode,
    double? clearBlur,
    double? clearBlurEdge,
    double? frostEdge,
    double? bezelDepth,
    double? bezelZoom,
    double? bezelShine,
    double? reflection,
    double? reflectionReach,
    DropletPressLight? pressLight,
    bool clearPressLight = false,
    DropletFaceProfile? face,
    bool clearFace = false,
  }) => DropletOptics(
    refraction: refraction ?? this.refraction,
    dispersion: dispersion ?? this.dispersion,
    magnify: magnify ?? this.magnify,
    thickness: thickness ?? this.thickness,
    saturation: saturation ?? this.saturation,
    light: light ?? this.light,
    bendCurve: bendCurve ?? this.bendCurve,
    bendDepth: bendDepth ?? this.bendDepth,
    frostMix: frostMix ?? this.frostMix,
    bendMode: bendMode ?? this.bendMode,
    clearBlur: clearBlur ?? this.clearBlur,
    clearBlurEdge: clearBlurEdge ?? this.clearBlurEdge,
    frostEdge: frostEdge ?? this.frostEdge,
    bezelDepth: bezelDepth ?? this.bezelDepth,
    bezelZoom: bezelZoom ?? this.bezelZoom,
    bezelShine: bezelShine ?? this.bezelShine,
    reflection: reflection ?? this.reflection,
    reflectionReach: reflectionReach ?? this.reflectionReach,
    pressLight: clearPressLight ? null : pressLight ?? this.pressLight,
    face: clearFace ? null : face ?? this.face,
  );

  static DropletOptics lerp(DropletOptics a, DropletOptics b, double t) =>
      DropletOptics(
        refraction: lerpDouble(a.refraction, b.refraction, t)!,
        dispersion: lerpDouble(a.dispersion, b.dispersion, t)!,
        magnify: lerpDouble(a.magnify, b.magnify, t)!,
        thickness: lerpDouble(a.thickness, b.thickness, t)!,
        saturation: lerpDouble(a.saturation, b.saturation, t)!,
        light: lerpDouble(a.light, b.light, t)!,
        bendCurve: lerpDouble(a.bendCurve, b.bendCurve, t)!,
        bendDepth: lerpDouble(a.bendDepth, b.bendDepth, t)!,
        frostMix: lerpDouble(a.frostMix, b.frostMix, t)!,
        bendMode: t < 0.5 ? a.bendMode : b.bendMode,
        clearBlur: lerpDouble(a.clearBlur, b.clearBlur, t)!,
        clearBlurEdge: lerpDouble(a.clearBlurEdge, b.clearBlurEdge, t)!,
        frostEdge: lerpDouble(a.frostEdge, b.frostEdge, t)!,
        bezelDepth: lerpDouble(a.bezelDepth, b.bezelDepth, t)!,
        bezelZoom: lerpDouble(a.bezelZoom, b.bezelZoom, t)!,
        bezelShine: lerpDouble(a.bezelShine, b.bezelShine, t)!,
        reflection: lerpDouble(a.reflection, b.reflection, t)!,
        reflectionReach: lerpDouble(a.reflectionReach, b.reflectionReach, t)!,
        pressLight: DropletPressLight.lerp(a.pressLight, b.pressLight, t),
        face: DropletFaceProfile.lerp(a.face, b.face, t),
      );

  @override
  bool operator ==(Object other) =>
      other is DropletOptics &&
      refraction == other.refraction &&
      dispersion == other.dispersion &&
      magnify == other.magnify &&
      thickness == other.thickness &&
      saturation == other.saturation &&
      light == other.light &&
      bendCurve == other.bendCurve &&
      bendDepth == other.bendDepth &&
      frostMix == other.frostMix &&
      bendMode == other.bendMode &&
      clearBlur == other.clearBlur &&
      clearBlurEdge == other.clearBlurEdge &&
      frostEdge == other.frostEdge &&
      bezelDepth == other.bezelDepth &&
      bezelZoom == other.bezelZoom &&
      bezelShine == other.bezelShine &&
      reflection == other.reflection &&
      reflectionReach == other.reflectionReach &&
      pressLight == other.pressLight &&
      face == other.face;

  @override
  int get hashCode => Object.hash(
    refraction,
    dispersion,
    magnify,
    thickness,
    saturation,
    light,
    bendCurve,
    bendDepth,
    frostMix,
    bendMode,
    clearBlur,
    clearBlurEdge,
    frostEdge,
    bezelDepth,
    bezelZoom,
    bezelShine,
    reflection,
    reflectionReach,
    pressLight,
    face,
  );
}

/// Appearance of a surface. The clear profile bends the backdrop; a solid
/// material avoids capture and optical shading.
@immutable
final class DropletMaterial {
  const DropletMaterial({
    required this.tint,
    this.blurSigma = 0,
    this.optics = const DropletOptics(),
    this.isSolid = false,
  }) : isTinted = false,
       assert(blurSigma >= 0 && blurSigma <= 64);

  static const clear = DropletMaterial(tint: Color(0x1FFFFFFF));

  /// Light-page frosted glass using upstream `FROSTED.light`
  /// (`glass-surface.tsx:86` and `engine.ts:1616-1686` at `64e81488`).
  ///
  /// The edge-frost surface shader evaluates [DropletFaceProfile.frostedLight]
  /// (`lift: 128/255, gain: 0.55, curve: 0.06, saturation: 1.2, gamma: 1.4`),
  /// chroma compression, outer edge bleed, `faceFinish`, and exterior hairline.
  /// [tint] (`0x80FFFFFF`) and legacy [DropletOptics.saturation] (`1.8`) /
  /// [DropletOptics.light] (`1.0`) stay at their calibrated legacy values so
  /// cohesion, radial/bezel, fallback, and high-contrast consumers are
  /// unaffected.
  static const frosted = DropletMaterial(
    tint: Color(0x80FFFFFF),
    blurSigma: 10,
    optics: DropletOptics(
      saturation: 1.8,
      light: 1.0,
      face: DropletFaceProfile.frostedLight,
    ),
  );

  /// [frosted] with upstream `HYBRID.light` (`HYBRID.shine = 1.5`,
  /// `HYBRID.follow = 1`): identical tone curve and frost to [frosted], with
  /// brighter rim light that leans toward an active pointer press light.
  /// Legacy [DropletOptics.saturation] (`1.8`) / [DropletOptics.light] (`1.5`)
  /// stay calibrated for cohesion and non-face renderers.
  static const hybrid = DropletMaterial(
    tint: Color(0x80FFFFFF),
    blurSigma: 10,
    optics: DropletOptics(
      saturation: 1.8,
      light: 1.5,
      face: DropletFaceProfile.hybridLight,
    ),
  );

  /// Dark-page `hybrid` using upstream `HYBRID.dark` (`glass-surface.tsx:114`:
  /// `gain: 0.62, curve: 0.34`, `kitLight: 0.6`, `hairline: 0`) over
  /// `FROSTED.dark` (`lift: 30/255, saturation: 1.3, gamma: 0.8`).
  ///
  /// [tint] (`0xA3282828`) and legacy [DropletOptics.saturation] (`2.6`) /
  /// [DropletOptics.light] (`1.0`) stay calibrated for cohesion, fallback
  /// (4.6:1 white contrast), and high-contrast opaque mode (14.8:1).
  static const hybridDark = DropletMaterial(
    tint: Color(0xA3282828),
    blurSigma: 10,
    optics: DropletOptics(
      saturation: 2.6,
      light: 1.0,
      face: DropletFaceProfile.hybridDark,
    ),
  );

  /// Dark-page frosted glass using upstream `FROSTED.dark`
  /// (`glass-surface.tsx:87`: `lift: 30/255, gain: 0.83, curve: 0.405,
  /// saturation: 1.3, gamma: 0.8, shine: 0.275, sheen: 0.0825,
  /// hairline: 0.46, hairlineCap: 0.0`).
  ///
  /// [tint] (`0x94464646`) and legacy [DropletOptics.saturation] (`2.3`) /
  /// [DropletOptics.light] (`1.0`) stay calibrated for cohesion, fallback,
  /// and high-contrast opaque mode (9.4:1 white contrast).
  static const frostedDark = DropletMaterial(
    tint: Color(0x94464646),
    blurSigma: 10,
    optics: DropletOptics(
      saturation: 2.3,
      light: 1.0,
      face: DropletFaceProfile.frostedDark,
    ),
  );

  /// Frosted glass for the brightness of its background.
  static DropletMaterial frostedFor(Brightness brightness) =>
      brightness == Brightness.dark ? frostedDark : frosted;

  /// [hybrid] resolved for the given page [brightness], so a single call site
  /// keeps bright-content contrast on either page.
  static DropletMaterial hybridFor(Brightness brightness) =>
      brightness == Brightness.dark ? hybridDark : hybrid;

  const DropletMaterial.tinted(Color color)
    : tint = color,
      blurSigma = 3,
      optics = const DropletOptics(),
      isSolid = false,
      isTinted = true;

  const DropletMaterial._(
    this.tint,
    this.blurSigma,
    this.optics,
    this.isSolid,
    this.isTinted,
  );
  const DropletMaterial.solid(Color color)
    : this(tint: color, optics: DropletOptics.none, isSolid: true);

  final Color tint;
  final double blurSigma;
  final DropletOptics optics;
  final bool isSolid;

  /// Own-color glass with a translucent rim and surface lighting.
  /// Set by [DropletMaterial.tinted] and preserved by copies.
  final bool isTinted;

  static Color? _defaultTintForFace(DropletFaceProfile face) {
    if (face.lift == DropletFaceProfile.frostedLight.lift &&
        face.gain == DropletFaceProfile.frostedLight.gain &&
        face.curve == DropletFaceProfile.frostedLight.curve &&
        face.gamma == DropletFaceProfile.frostedLight.gamma) {
      return const Color(0x80FFFFFF);
    }
    if (face.lift == DropletFaceProfile.frostedDark.lift &&
        face.gain == DropletFaceProfile.frostedDark.gain &&
        face.curve == DropletFaceProfile.frostedDark.curve &&
        face.gamma == DropletFaceProfile.frostedDark.gamma) {
      return const Color(0x94464646);
    }
    if (face.lift == DropletFaceProfile.hybridDark.lift &&
        face.gain == DropletFaceProfile.hybridDark.gain &&
        face.curve == DropletFaceProfile.hybridDark.curve &&
        face.gamma == DropletFaceProfile.hybridDark.gamma) {
      return const Color(0xA3282828);
    }
    return null;
  }

  /// Creates a copy. Pass [dye] / [clearDye] to control `DropletFaceProfile.dye`
  /// explicitly. When neither is given on a face material whose dye tracks
  /// [tint] (absent or equal to the previous `tint`), updating [tint] keeps
  /// [DropletFaceProfile.dye] synchronized and clears it when [tint] returns
  /// to the preset's fallback tint.
  DropletMaterial copyWith({
    Color? tint,
    double? blurSigma,
    DropletOptics? optics,
    bool? isSolid,
    Color? dye,
    bool clearDye = false,
  }) {
    var nextOptics = optics ?? this.optics;
    final face = nextOptics.face;
    if (face != null) {
      if (clearDye) {
        nextOptics = nextOptics.copyWith(face: face.copyWith(clearDye: true));
      } else if (dye != null) {
        nextOptics = nextOptics.copyWith(face: face.copyWith(dye: dye));
      } else if (tint != null &&
          optics == null &&
          (face.dye == null || face.dye == this.tint)) {
        final fallback = _defaultTintForFace(face);
        nextOptics = nextOptics.copyWith(
          face: fallback != null && tint == fallback
              ? face.copyWith(clearDye: true)
              : face.copyWith(dye: tint),
        );
      }
    }
    return DropletMaterial._(
      tint ?? this.tint,
      blurSigma ?? this.blurSigma,
      nextOptics,
      isSolid ?? this.isSolid,
      isTinted,
    );
  }

  static DropletMaterial lerp(DropletMaterial a, DropletMaterial b, double t) =>
      DropletMaterial._(
        Color.lerp(a.tint, b.tint, t)!,
        lerpDouble(a.blurSigma, b.blurSigma, t)!,
        DropletOptics.lerp(a.optics, b.optics, t),
        t < 0.5 ? a.isSolid : b.isSolid,
        t < 0.5 ? a.isTinted : b.isTinted,
      );

  @override
  bool operator ==(Object other) =>
      other is DropletMaterial &&
      tint == other.tint &&
      blurSigma == other.blurSigma &&
      optics == other.optics &&
      isSolid == other.isSolid &&
      isTinted == other.isTinted;

  @override
  int get hashCode => Object.hash(tint, blurSigma, optics, isSolid, isTinted);
}
