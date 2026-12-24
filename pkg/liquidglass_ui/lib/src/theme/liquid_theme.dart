import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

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
  final LiquidButtonStyle? buttonStyle;
  final LiquidMaterial? buttonMaterial;
  final LiquidMaterial? switchMaterial;

  LiquidThemeData copyWith({
    LiquidMaterial? material,
    LiquidMotion? motion,
    LiquidQuality? quality,
    LiquidButtonStyle? buttonStyle,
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
      buttonStyle: LiquidButtonStyle.lerp(a.buttonStyle, b.buttonStyle, t),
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
      ..add(DiagnosticsProperty<LiquidButtonStyle>('buttonStyle', buttonStyle))
      ..add(
        DiagnosticsProperty<LiquidMaterial>('buttonMaterial', buttonMaterial),
      )
      ..add(
        DiagnosticsProperty<LiquidMaterial>('switchMaterial', switchMaterial),
      );
  }
}

/// Appearance scope independent of renderer resource ownership.
/// Place above the navigator to cover its overlays.
class LiquidTheme extends InheritedTheme {
  const LiquidTheme({super.key, required this.data, required super.child});

  final LiquidThemeData data;

  static LiquidThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidTheme>()?.data;

  static const _darkDefault = LiquidThemeData(
    material: LiquidMaterial(tint: Color(0x1F000000)),
  );

  /// Brightness shared by optical surfaces and controls.
  static Brightness brightnessOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<LiquidBrightness>()
          ?.brightness ??
      MediaQuery.maybePlatformBrightnessOf(context) ??
      Brightness.light;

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

/// Overrides the platform appearance for a subtree without changing the
/// chosen optical materials. The scope follows captured navigator themes.
class LiquidBrightness extends InheritedTheme {
  const LiquidBrightness({
    super.key,
    required this.brightness,
    required super.child,
  });
  final Brightness brightness;
  @override
  bool updateShouldNotify(LiquidBrightness oldWidget) =>
      oldWidget.brightness != brightness;
  @override
  Widget wrap(BuildContext context, Widget child) =>
      LiquidBrightness(brightness: brightness, child: child);
}

/// State-aware typography, shape and ink shared by Liquid buttons.
@immutable
class LiquidButtonStyle {
  const LiquidButtonStyle({
    this.textStyle,
    this.foregroundColor,
    this.backgroundColor,
    this.overlayColor,
    this.iconColor,
    this.iconSize,
    this.padding,
    this.shape,
    this.side,
    this.minimumSize,
    this.fixedSize,
    this.maximumSize,
    this.alignment,
  });
  final WidgetStateProperty<TextStyle?>? textStyle;
  final WidgetStateProperty<Color?>? foregroundColor;
  final WidgetStateProperty<Color?>? backgroundColor;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<Color?>? iconColor;
  final WidgetStateProperty<double?>? iconSize;
  final WidgetStateProperty<EdgeInsetsGeometry?>? padding;
  final WidgetStateProperty<OutlinedBorder?>? shape;
  final WidgetStateProperty<BorderSide?>? side;

  final WidgetStateProperty<Size?>? minimumSize;
  final WidgetStateProperty<Size?>? fixedSize;
  final WidgetStateProperty<Size?>? maximumSize;
  final AlignmentGeometry? alignment;

  LiquidButtonStyle copyWith({
    WidgetStateProperty<TextStyle?>? textStyle,
    WidgetStateProperty<Color?>? foregroundColor,
    WidgetStateProperty<Color?>? backgroundColor,
    WidgetStateProperty<Color?>? overlayColor,
    WidgetStateProperty<Color?>? iconColor,
    WidgetStateProperty<double?>? iconSize,
    WidgetStateProperty<EdgeInsetsGeometry?>? padding,
    WidgetStateProperty<OutlinedBorder?>? shape,
    WidgetStateProperty<BorderSide?>? side,
    WidgetStateProperty<Size?>? minimumSize,
    WidgetStateProperty<Size?>? fixedSize,
    WidgetStateProperty<Size?>? maximumSize,
    AlignmentGeometry? alignment,
  }) => LiquidButtonStyle(
    textStyle: textStyle ?? this.textStyle,
    foregroundColor: foregroundColor ?? this.foregroundColor,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    overlayColor: overlayColor ?? this.overlayColor,
    iconColor: iconColor ?? this.iconColor,
    iconSize: iconSize ?? this.iconSize,
    padding: padding ?? this.padding,
    shape: shape ?? this.shape,
    side: side ?? this.side,
    minimumSize: minimumSize ?? this.minimumSize,
    fixedSize: fixedSize ?? this.fixedSize,
    maximumSize: maximumSize ?? this.maximumSize,
    alignment: alignment ?? this.alignment,
  );

  /// Fill only unspecified properties from the next level of the cascade.
  LiquidButtonStyle merge(LiquidButtonStyle? fallback) => fallback == null
      ? this
      : fallback.copyWith(
          textStyle: textStyle,
          foregroundColor: foregroundColor,
          backgroundColor: backgroundColor,
          overlayColor: overlayColor,
          iconColor: iconColor,
          iconSize: iconSize,
          padding: padding,
          shape: shape,
          side: side,
          minimumSize: minimumSize,
          fixedSize: fixedSize,
          maximumSize: maximumSize,
          alignment: alignment,
        );

  static BorderSide? _side(BorderSide? a, BorderSide? b, double t) =>
      a == null && b == null
      ? null
      : BorderSide.lerp(a ?? BorderSide.none, b ?? BorderSide.none, t);

  static LiquidButtonStyle? lerp(
    LiquidButtonStyle? a,
    LiquidButtonStyle? b,
    double t,
  ) {
    if (a == b || t == 0) return a;
    if (t == 1) return b;
    return LiquidButtonStyle(
      textStyle: WidgetStateProperty.lerp<TextStyle?>(
        a?.textStyle,
        b?.textStyle,
        t,
        TextStyle.lerp,
      ),
      foregroundColor: WidgetStateProperty.lerp<Color?>(
        a?.foregroundColor,
        b?.foregroundColor,
        t,
        Color.lerp,
      ),
      backgroundColor: WidgetStateProperty.lerp<Color?>(
        a?.backgroundColor,
        b?.backgroundColor,
        t,
        Color.lerp,
      ),
      overlayColor: WidgetStateProperty.lerp<Color?>(
        a?.overlayColor,
        b?.overlayColor,
        t,
        Color.lerp,
      ),
      iconColor: WidgetStateProperty.lerp<Color?>(
        a?.iconColor,
        b?.iconColor,
        t,
        Color.lerp,
      ),
      iconSize: WidgetStateProperty.lerp<double?>(
        a?.iconSize,
        b?.iconSize,
        t,
        lerpDouble,
      ),
      padding: WidgetStateProperty.lerp<EdgeInsetsGeometry?>(
        a?.padding,
        b?.padding,
        t,
        EdgeInsetsGeometry.lerp,
      ),
      shape: WidgetStateProperty.lerp<OutlinedBorder?>(
        a?.shape,
        b?.shape,
        t,
        OutlinedBorder.lerp,
      ),
      minimumSize: WidgetStateProperty.lerp<Size?>(
        a?.minimumSize,
        b?.minimumSize,
        t,
        Size.lerp,
      ),
      fixedSize: WidgetStateProperty.lerp<Size?>(
        a?.fixedSize,
        b?.fixedSize,
        t,
        Size.lerp,
      ),
      maximumSize: WidgetStateProperty.lerp<Size?>(
        a?.maximumSize,
        b?.maximumSize,
        t,
        Size.lerp,
      ),
      alignment: AlignmentGeometry.lerp(a?.alignment, b?.alignment, t),
      side: WidgetStateProperty.lerp<BorderSide?>(a?.side, b?.side, t, _side),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidButtonStyle &&
      textStyle == other.textStyle &&
      foregroundColor == other.foregroundColor &&
      backgroundColor == other.backgroundColor &&
      overlayColor == other.overlayColor &&
      iconColor == other.iconColor &&
      iconSize == other.iconSize &&
      padding == other.padding &&
      shape == other.shape &&
      minimumSize == other.minimumSize &&
      fixedSize == other.fixedSize &&
      maximumSize == other.maximumSize &&
      alignment == other.alignment &&
      side == other.side;
  @override
  int get hashCode => Object.hash(
    textStyle,
    foregroundColor,
    backgroundColor,
    overlayColor,
    iconColor,
    iconSize,
    padding,
    shape,
    side,
    minimumSize,
    fixedSize,
    maximumSize,
    alignment,
  );
}

/// Optical foreground and backplate colors shared by interactive controls.
class LiquidPalette {
  const LiquidPalette._(this.dark);
  final bool dark;
  static LiquidPalette of(BuildContext context) =>
      LiquidTheme.brightnessOf(context) == Brightness.dark
      ? const LiquidPalette._(true)
      : const LiquidPalette._(false);

  Color get onSurface =>
      dark ? const Color(0xfff4f4f5) : const Color(0xff18181b);
  Color get surface => dark ? const Color(0xff18181b) : const Color(0xffffffff);
  Color get surfaceContainerHigh =>
      dark ? const Color(0xff303034) : const Color(0xffededf0);
  Color get primary => dark ? const Color(0xff94bcff) : const Color(0xff155dfc);
  Color get onPrimary =>
      dark ? const Color(0xff08265c) : const Color(0xffffffff);
  Color get secondaryContainer =>
      dark ? const Color(0xff303d5a) : const Color(0xffdce6ff);
  Color get onSecondaryContainer =>
      dark ? const Color(0xffe3eaff) : const Color(0xff14254c);
  Color get outline => dark ? const Color(0xffa1a1aa) : const Color(0xff71717a);
  Color get outlineVariant =>
      dark ? const Color(0xff52525b) : const Color(0xffd4d4d8);
  Color get error => dark ? const Color(0xffff9595) : const Color(0xffb91c1c);
}
