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
  static const frosted = DropletMaterial(
    tint: Color(0x60FFFFFF),
    blurSigma: 12,
  );

  /// `frosted` with a brighter, directional rim light. The body blurs the
  /// backdrop and draws its tones towards the tint exactly as [frosted] does;
  /// the light on the edge is stronger and comes from the side instead of
  /// straight above, so the surface reads as lit glass rather than a flat
  /// sheet of frost. This is the light-page reference; see [hybridFor] for the
  /// brightness-scoped equivalent that stays darker on a dark page.
  static const hybrid = DropletMaterial(
    tint: Color(0x60FFFFFF),
    blurSigma: 12,
    optics: DropletOptics(light: 1.5),
  );

  /// The dark-page `hybrid`: the same frosted body and directional light, with
  /// a deeper, darker body and slightly stronger colour so light content keeps
  /// 4.5:1 contrast over it.
  static const hybridDark = DropletMaterial(
    tint: Color(0x99111318),
    blurSigma: 12,
    optics: DropletOptics(saturation: 1.35, light: 1.5),
  );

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
