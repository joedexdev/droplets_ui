import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../physics/liquid_motion.dart';

@immutable
class LiquidThemeData with Diagnosticable {
  const LiquidThemeData({
    this.material = LiquidMaterial.clear,
    this.motion = LiquidMotion.elastic,
    this.quality = LiquidQuality.auto,
    this.buttonStyle,
    this.buttonMaterial,
    this.switchMaterial,
  });

  final LiquidMaterial material;
  final LiquidMotion motion;
  final LiquidQuality quality;
  final ButtonStyle? buttonStyle;
  final LiquidMaterial? buttonMaterial;
  final LiquidMaterial? switchMaterial;

  LiquidThemeData copyWith({
    LiquidMaterial? material,
    LiquidMotion? motion,
    LiquidQuality? quality,
    ButtonStyle? buttonStyle,
    LiquidMaterial? buttonMaterial,
    LiquidMaterial? switchMaterial,
  }) => LiquidThemeData(
    material: material ?? this.material,
    motion: motion ?? this.motion,
    quality: quality ?? this.quality,
    buttonStyle: buttonStyle ?? this.buttonStyle,
    buttonMaterial: buttonMaterial ?? this.buttonMaterial,
    switchMaterial: switchMaterial ?? this.switchMaterial,
  );

  static LiquidThemeData lerp(LiquidThemeData a, LiquidThemeData b, double t) {
    if (t == 0) return a;
    if (t == 1) return b;
    return LiquidThemeData(
      material: LiquidMaterial.lerp(a.material, b.material, t),
      motion: LiquidMotion.lerp(a.motion, b.motion, t),
      quality: t < 0.5 ? a.quality : b.quality,
      buttonStyle: ButtonStyle.lerp(a.buttonStyle, b.buttonStyle, t),
      buttonMaterial: a.buttonMaterial == null && b.buttonMaterial == null
          ? null
          : LiquidMaterial.lerp(
              a.buttonMaterial ?? a.material,
              b.buttonMaterial ?? b.material,
              t,
            ),
      switchMaterial: a.switchMaterial == null && b.switchMaterial == null
          ? null
          : LiquidMaterial.lerp(
              a.switchMaterial ?? a.material,
              b.switchMaterial ?? b.material,
              t,
            ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidThemeData &&
      material == other.material &&
      motion == other.motion &&
      quality == other.quality &&
      buttonStyle == other.buttonStyle &&
      buttonMaterial == other.buttonMaterial &&
      switchMaterial == other.switchMaterial;

  @override
  int get hashCode => Object.hash(
    material,
    motion,
    quality,
    buttonStyle,
    buttonMaterial,
    switchMaterial,
  );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DiagnosticsProperty<LiquidMaterial>('material', material))
      ..add(DiagnosticsProperty<LiquidMotion>('motion', motion))
      ..add(EnumProperty<LiquidQuality>('quality', quality))
      ..add(DiagnosticsProperty<ButtonStyle>('buttonStyle', buttonStyle))
      ..add(
        DiagnosticsProperty<LiquidMaterial>('buttonMaterial', buttonMaterial),
      )
      ..add(
        DiagnosticsProperty<LiquidMaterial>('switchMaterial', switchMaterial),
      );
  }
}

/// Appearance scope independent of renderer resource ownership.
/// Place in MaterialApp.builder to cover navigator overlays as well.
class LiquidTheme extends InheritedTheme {
  const LiquidTheme({super.key, required this.data, required super.child});

  final LiquidThemeData data;

  static LiquidThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidTheme>()?.data;

  static const _darkDefault = LiquidThemeData(
    material: LiquidMaterial(tint: Color(0x1F000000)),
  );

  /// Compatibility boundary for the existing app theme. Keep Material's
  /// exact brightness resolution (including Cupertino-derived themes) here,
  /// rather than importing a design system in passive optical widgets.
  @internal
  static Brightness brightnessOf(BuildContext context) =>
      Theme.of(context).brightness;

  static LiquidThemeData of(BuildContext context) {
    final inherited = maybeOf(context);
    if (inherited != null) return inherited;
    return brightnessOf(context) == Brightness.dark
        ? _darkDefault
        : const LiquidThemeData();
  }

  @override
  bool updateShouldNotify(LiquidTheme oldWidget) => data != oldWidget.data;

  @override
  Widget wrap(BuildContext context, Widget child) =>
      LiquidTheme(data: data, child: child);
}
