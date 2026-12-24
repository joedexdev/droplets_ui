import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

/// The three distinct refraction fields of the pinned reference engine.
enum LiquidBendMode { edge, radial, bezel }

/// A local light spot. Coordinates and radius are logical pixels, measured
/// relative to the body's center (positive y is down).
@immutable
final class LiquidLightSpot {
  const LiquidLightSpot({
    this.center = Offset.zero,
    this.radius = 1,
    this.amount = 0,
  }) : assert(radius > 0 && radius < double.infinity),
       assert(amount >= 0 && amount <= 16);

  final Offset center;
  final double radius, amount;

  static const none = LiquidLightSpot();

  LiquidLightSpot copyWith({Offset? center, double? radius, double? amount}) =>
      LiquidLightSpot(
        center: center ?? this.center,
        radius: radius ?? this.radius,
        amount: amount ?? this.amount,
      );

  static LiquidLightSpot lerp(LiquidLightSpot a, LiquidLightSpot b, double t) =>
      LiquidLightSpot(
        center: Offset.lerp(a.center, b.center, t)!,
        radius: lerpDouble(a.radius, b.radius, t)!,
        amount: lerpDouble(a.amount, b.amount, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is LiquidLightSpot &&
      center == other.center &&
      radius == other.radius &&
      amount == other.amount;
  @override
  int get hashCode => Object.hash(center, radius, amount);
}

/// Opt-in edge-profile interaction light. Keep this object present with zero
/// strengths at rest to retain the same specialized shader across animations.
@immutable
final class LiquidPressLight {
  const LiquidPressLight({
    this.direction = const Offset(1, 0),
    this.directionalMix = 0,
    this.glow = LiquidLightSpot.none,
    this.white = LiquidLightSpot.none,
  }) : assert(directionalMix >= 0 && directionalMix <= 1);

  final Offset direction;
  final double directionalMix;
  final LiquidLightSpot glow, white;

  /// Direction supplied to the shader; a degenerate direction uses +x.
  Offset get normalizedDirection {
    final length = direction.distance;
    return length.isFinite && length > 1e-6
        ? direction / length
        : const Offset(1, 0);
  }

  static const none = LiquidPressLight();

  LiquidPressLight copyWith({
    Offset? direction,
    double? directionalMix,
    LiquidLightSpot? glow,
    LiquidLightSpot? white,
  }) => LiquidPressLight(
    direction: direction ?? this.direction,
    directionalMix: directionalMix ?? this.directionalMix,
    glow: glow ?? this.glow,
    white: white ?? this.white,
  );

  /// Preserve positions and radii when interpolating to an absent light.
  LiquidPressLight get unlit => copyWith(
    directionalMix: 0,
    glow: glow.copyWith(amount: 0),
    white: white.copyWith(amount: 0),
  );

  static LiquidPressLight? lerp(
    LiquidPressLight? a,
    LiquidPressLight? b,
    double t,
  ) {
    if (t == 0) return a;
    if (t == 1) return b;
    if (a == null && b == null) return null;
    final start = a ?? b!.unlit;
    final end = b ?? a!.unlit;
    return LiquidPressLight(
      direction: Offset.lerp(
        start.normalizedDirection,
        end.normalizedDirection,
        t,
      )!,
      directionalMix: lerpDouble(start.directionalMix, end.directionalMix, t)!,
      glow: LiquidLightSpot.lerp(start.glow, end.glow, t),
      white: LiquidLightSpot.lerp(start.white, end.white, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidPressLight &&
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
final class LiquidOptics {
  const LiquidOptics({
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

  static const none = LiquidOptics(refraction: 0, dispersion: 0, light: 0);

  final double refraction, dispersion, magnify, thickness, saturation, light;
  final double bendCurve, bendDepth, frostMix;
  final LiquidBendMode bendMode;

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
  /// endpoints non-null (use [LiquidPressLight.unlit] at rest) to retain the
  /// press program without visible light. To change profiles, remove the
  /// press configuration first with `copyWith(clearPressLight: true)`.
  /// This describes an interior light, not an exterior halo or shadow.
  final LiquidPressLight? pressLight;

  LiquidOptics copyWith({
    double? refraction,
    double? dispersion,
    double? magnify,
    double? thickness,
    double? saturation,
    double? light,
    double? bendCurve,
    double? bendDepth,
    double? frostMix,
    LiquidBendMode? bendMode,
    double? clearBlur,
    double? clearBlurEdge,
    double? frostEdge,
    double? bezelDepth,
    double? bezelZoom,
    double? bezelShine,
    double? reflection,
    double? reflectionReach,
    LiquidPressLight? pressLight,
    bool clearPressLight = false,
  }) => LiquidOptics(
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

  static LiquidOptics lerp(LiquidOptics a, LiquidOptics b, double t) =>
      LiquidOptics(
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
        pressLight: LiquidPressLight.lerp(a.pressLight, b.pressLight, t),
      );

  @override
  bool operator ==(Object other) =>
      other is LiquidOptics &&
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
final class LiquidMaterial {
  const LiquidMaterial({
    required this.tint,
    this.blurSigma = 0,
    this.optics = const LiquidOptics(),
    this.isSolid = false,
  }) : isTinted = false,
       assert(blurSigma >= 0 && blurSigma <= 64);

  static const clear = LiquidMaterial(tint: Color(0x1FFFFFFF));
  static const frosted = LiquidMaterial(tint: Color(0x60FFFFFF), blurSigma: 12);
  const LiquidMaterial.tinted(Color color)
    : tint = color,
      blurSigma = 3,
      optics = const LiquidOptics(),
      isSolid = false,
      isTinted = true;

  const LiquidMaterial._(
    this.tint,
    this.blurSigma,
    this.optics,
    this.isSolid,
    this.isTinted,
  );
  const LiquidMaterial.solid(Color color)
    : this(tint: color, optics: LiquidOptics.none, isSolid: true);

  final Color tint;
  final double blurSigma;
  final LiquidOptics optics;
  final bool isSolid;

  /// Own-color glass with a translucent rim and surface lighting.
  /// Set by [LiquidMaterial.tinted] and preserved by copies.
  final bool isTinted;

  LiquidMaterial copyWith({
    Color? tint,
    double? blurSigma,
    LiquidOptics? optics,
    bool? isSolid,
  }) => LiquidMaterial._(
    tint ?? this.tint,
    blurSigma ?? this.blurSigma,
    optics ?? this.optics,
    isSolid ?? this.isSolid,
    isTinted,
  );

  static LiquidMaterial lerp(LiquidMaterial a, LiquidMaterial b, double t) =>
      LiquidMaterial._(
        Color.lerp(a.tint, b.tint, t)!,
        lerpDouble(a.blurSigma, b.blurSigma, t)!,
        LiquidOptics.lerp(a.optics, b.optics, t),
        t < 0.5 ? a.isSolid : b.isSolid,
        t < 0.5 ? a.isTinted : b.isTinted,
      );

  @override
  bool operator ==(Object other) =>
      other is LiquidMaterial &&
      tint == other.tint &&
      blurSigma == other.blurSigma &&
      optics == other.optics &&
      isSolid == other.isSolid &&
      isTinted == other.isTinted;

  @override
  int get hashCode => Object.hash(tint, blurSigma, optics, isSolid, isTinted);
}
