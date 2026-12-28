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
      pressLight == other.pressLight;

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

  /// Light-page frosted glass, calibrated to the upstream `frosted` face
  /// (`glass-surface.tsx:84–95` FROSTED and `:134–163` faceOf; shader
  /// `engine.ts:1265–1282,1633–1700` faceFinish/faceGlass at 64e81488).
  ///
  /// Upstream blurs the backdrop with a 10 px gaussian and maps its luma
  /// through `lift + luma * (gain - curve * luma)` with `lift = 128 / 255`,
  /// `gain = 0.55`, `curve = 0.06` and `saturation = 1.2` (reduced on vivid
  /// colours). This edge-frost shader has no lift/gain/curve stage, so the
  /// same milky body is encoded as a 50.2% white tint (the upstream black
  /// point, 128 / 255) over the blurred backdrop, with [DropletOptics.light]
  /// and the shader's top reflection supplying the edge shading.
  ///
  /// [DropletOptics.saturation] is 1.8 because saturation is applied before
  /// the alpha tint: the effective chroma scale is
  /// `(1 - 128 / 255) * 1.8 = 0.90`, the middle of upstream's chroma-reduced
  /// range (about 0.74–1.2). The tint alone is within 3 levels (8-bit) of
  /// upstream's tone curve on neutral greys; the shader's top reflection at
  /// light 1.0 then lowers mid-to-white greys by another 8–11 levels.
  /// Saturated colours cannot go below the tint's 50% floor without a shader
  /// tone stage.
  static const frosted = DropletMaterial(
    tint: Color(0x80FFFFFF),
    blurSigma: 10,
    optics: DropletOptics(saturation: 1.8),
  );

  /// [frosted] with upstream `hybrid`'s brighter rim (`HYBRID.shine = 1.5`):
  /// the 10 px frost, 50.2% white body and saturation are the same, and the
  /// light multiplier is 1.5 so the rim line is half again as bright as
  /// [frosted]'s. Upstream's hybrid leans that light towards the pointer
  /// (`HYBRID.follow = 1`); this static surface keeps the shader's fixed
  /// studio light, while controls add their pointer-driven press light on top.
  /// This is the light-page reference; see [hybridFor] for the
  /// brightness-scoped equivalent that stays darker on a dark page.
  static const hybrid = DropletMaterial(
    tint: Color(0x80FFFFFF),
    blurSigma: 10,
    optics: DropletOptics(saturation: 1.8, light: 1.5),
  );

  /// The dark-page `hybrid`, calibrated to upstream `HYBRID.dark`
  /// (`glass-surface.tsx:114`: `gain: 0.62`, `curve: 0.34`) over
  /// `FROSTED.dark` (`:87–88`: `lift: 30 / 255`, `saturation: 1.3`,
  /// `gamma: 0.8`) with the kit's own light at normal strength (`kitLight`
  /// in `faceOf`, not the 1.5 light-page rim factor; `engine.ts:4192,4345`).
  ///
  /// Without a shader tone stage the dark tone curve is encoded as a 63.9%
  /// grey tint (#282828). `surface_edge_frost.frag` applies its `top` dim
  /// (`dimRG ≈ 0.905`, `dimB ≈ 0.932` at body centre for `light = 1.0`) before
  /// the alpha tint blend, so at body centre it lands at 26 / 67 / 109 over
  /// black / mid grey / white (flat pre-dim `Color.alphaBlend`: 25.6 / 71.8 /
  /// 117.6; upstream `HYBRID.dark` before kit dim: 30 / 88 / 101), while
  /// keeping white text at least 4.5:1 over white, pale yellow and saturated
  /// bright backdrops. Saturation 2.6 gives an effective chroma scale of
  /// `(1 - 163 / 255) * 2.6 = 0.94` pre-dim (`0.85` post-dim at body centre),
  /// inside upstream's dark range (0.81–1.3). The tint alpha stays below 0.70
  /// on purpose so button paths that treat opaque tints specially keep their
  /// existing behavior.
  static const hybridDark = DropletMaterial(
    tint: Color(0xA3282828),
    blurSigma: 10,
    optics: DropletOptics(saturation: 2.6, light: 1.0),
  );

  /// Dark-page frosted glass, calibrated separately from [hybridDark] to
  /// upstream `FROSTED.dark` (`glass-surface.tsx:87`: `lift: 30 / 255`,
  /// `gain: 0.83`, `curve: 0.405`, `saturation: 1.3`, `gamma: 0.8`).
  ///
  /// Upstream's `FROSTED.dark` is brighter than `HYBRID.dark` (`gain: 0.62`,
  /// `curve: 0.34`): at body centre it reaches 30 / 110 / 138 over black /
  /// mid grey / white (white contrast 3.44:1 over white, 3.38:1 over
  /// `#FFE082`). Because this edge-frost shader has no gamma/lift/gain/curve
  /// stage and applies its `top` dim (`dimRG ≈ 0.905`, `dimB ≈ 0.932` at body
  /// centre) before blending [tint], a flat grey tint cannot match both the
  /// black point and the curved midtones or saturated channel peaks.
  ///
  /// `0x94464646` (58.0% `#464646`) keeps `0.35 < alpha < 0.70` and matches
  /// upstream's white-text contrast floor over `#FFFFFF` (3.47:1 at body
  /// centre vs upstream 3.44:1; 3.09:1 at the bottom edge where `top` dim
  /// fades). At body centre it lands at 41 / 48 / 89 / 137 over black /
  /// `#121315` / mid grey / white (upstream 30 / 44 / 110 / 138), cutting
  /// 10-point grey RMSE from 32.89 (when aliased to [hybridDark]) to 13.68 and
  /// 15-colour saturated RMSE from 58.65 to 41.53. Saturation 2.3 gives an
  /// effective chroma scale of `(1 - 148 / 255) * 0.905 * 2.3 = 0.87` at body
  /// centre (inside upstream's 0.81–1.24 vivid-to-mild range). Callers that
  /// require 4.5:1 white text over arbitrary bright backdrops should use
  /// [hybridDark] / [hybridFor].
  static const frostedDark = DropletMaterial(
    tint: Color(0x94464646),
    blurSigma: 10,
    optics: DropletOptics(saturation: 2.3, light: 1.0),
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

  DropletMaterial copyWith({
    Color? tint,
    double? blurSigma,
    DropletOptics? optics,
    bool? isSolid,
  }) => DropletMaterial._(
    tint ?? this.tint,
    blurSigma ?? this.blurSigma,
    optics ?? this.optics,
    isSolid ?? this.isSolid,
    isTinted,
  );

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
