import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_motion.dart';

@immutable
class DropletThemeData with Diagnosticable {
  const DropletThemeData({
    this.material = DropletMaterial.clear,
    this.motion = DropletMotion.elastic,
    this.quality = DropletQuality.auto,
    this.buttonStyle,
    this.buttonMaterial,
    this.switchMaterial,
  });

  final DropletMaterial material;
  final DropletMotion motion;
  final DropletQuality quality;
  final DropletButtonStyle? buttonStyle;
  final DropletMaterial? buttonMaterial;
  final DropletMaterial? switchMaterial;

  DropletThemeData copyWith({
    DropletMaterial? material,
    DropletMotion? motion,
    DropletQuality? quality,
    DropletButtonStyle? buttonStyle,
    DropletMaterial? buttonMaterial,
    DropletMaterial? switchMaterial,
  }) => DropletThemeData(
    material: material ?? this.material,
    motion: motion ?? this.motion,
    quality: quality ?? this.quality,
    buttonStyle: buttonStyle ?? this.buttonStyle,
    buttonMaterial: buttonMaterial ?? this.buttonMaterial,
    switchMaterial: switchMaterial ?? this.switchMaterial,
  );

  static DropletThemeData lerp(
    DropletThemeData a,
    DropletThemeData b,
    double t,
  ) {
    if (t == 0) return a;
    if (t == 1) return b;
    return DropletThemeData(
      material: DropletMaterial.lerp(a.material, b.material, t),
      motion: DropletMotion.lerp(a.motion, b.motion, t),
      quality: t < 0.5 ? a.quality : b.quality,
      buttonStyle: DropletButtonStyle.lerp(a.buttonStyle, b.buttonStyle, t),
      buttonMaterial: a.buttonMaterial == null && b.buttonMaterial == null
          ? null
          : DropletMaterial.lerp(
              a.buttonMaterial ?? a.material,
              b.buttonMaterial ?? b.material,
              t,
            ),
      switchMaterial: a.switchMaterial == null && b.switchMaterial == null
          ? null
          : DropletMaterial.lerp(
              a.switchMaterial ?? a.material,
              b.switchMaterial ?? b.material,
              t,
            ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DropletThemeData &&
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
      ..add(DiagnosticsProperty<DropletMaterial>('material', material))
      ..add(DiagnosticsProperty<DropletMotion>('motion', motion))
      ..add(EnumProperty<DropletQuality>('quality', quality))
      ..add(DiagnosticsProperty<DropletButtonStyle>('buttonStyle', buttonStyle))
      ..add(
        DiagnosticsProperty<DropletMaterial>('buttonMaterial', buttonMaterial),
      )
      ..add(
        DiagnosticsProperty<DropletMaterial>('switchMaterial', switchMaterial),
      );
  }
}

/// Appearance scope independent of renderer resource ownership.
/// Place above the navigator to cover its overlays.
class DropletTheme extends InheritedTheme {
  const DropletTheme({super.key, required this.data, required super.child});

  final DropletThemeData data;

  static DropletThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DropletTheme>()?.data;

  static const _darkDefault = DropletThemeData(
    material: DropletMaterial(tint: Color(0x1F000000)),
  );

  /// Brightness shared by optical surfaces and controls.
  static Brightness brightnessOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DropletBrightness>()
          ?.brightness ??
      MediaQuery.maybePlatformBrightnessOf(context) ??
      Brightness.light;

  static DropletThemeData of(BuildContext context) {
    final inherited = maybeOf(context);
    if (inherited != null) return inherited;
    return brightnessOf(context) == Brightness.dark
        ? _darkDefault
        : const DropletThemeData();
  }

  @override
  bool updateShouldNotify(DropletTheme oldWidget) => data != oldWidget.data;

  @override
  Widget wrap(BuildContext context, Widget child) =>
      DropletTheme(data: data, child: child);
}

/// Overrides the platform appearance for a subtree without changing the
/// chosen optical materials. The scope follows captured navigator themes.
class DropletBrightness extends InheritedTheme {
  const DropletBrightness({
    super.key,
    required this.brightness,
    required super.child,
  });
  final Brightness brightness;
  @override
  bool updateShouldNotify(DropletBrightness oldWidget) =>
      oldWidget.brightness != brightness;
  @override
  Widget wrap(BuildContext context, Widget child) =>
      DropletBrightness(brightness: brightness, child: child);
}

/// State-aware typography, shape and ink shared by Droplet buttons.
///
/// A button resolves every field independently from its explicit `style`,
/// then the nearest [DropletThemeData.buttonStyle], then its size, variant and
/// component defaults. An omitted (`null`) field falls through to the next
/// level; specifying one field never replaces the rest of the cascade.
///
/// Use `DropletButton.styleFrom` for constant overrides, or construct this
/// class directly with [WidgetStateProperty] resolvers for state-dependent
/// values.
///
/// Field effects on a `DropletButton` (and, where noted, group items):
/// * Label content: [textStyle] sets typography, [foregroundColor] sets text
///   and default icon ink, [iconColor] overrides icon ink, [iconSize] sets the
///   default icon size, and [alignment] positions the label inside the face.
/// * Touch bounds and optical body geometry: [minimumSize], [fixedSize],
///   [maximumSize] and [padding] size the native hit region; the optical body
///   shares those bounds. [shape] is both the native face contour and the
///   optical contour.
/// * Native face paint above the optical body: [backgroundColor] and
///   [overlayColor] paint the native action face, while [side] draws its
///   border. `DropletButtonGroupItem` keeps the background transparent so the
///   shared group body remains visible and uses [overlayColor] only when the
///   item or theme explicitly supplies one.
///
/// Optical material (tint, blur, refraction and reflection) is selected by
/// `material` on the widget or theme, not by this style.
@immutable
class DropletButtonStyle {
  const DropletButtonStyle({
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

  DropletButtonStyle copyWith({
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
  }) => DropletButtonStyle(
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
  DropletButtonStyle merge(DropletButtonStyle? fallback) => fallback == null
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

  static DropletButtonStyle? lerp(
    DropletButtonStyle? a,
    DropletButtonStyle? b,
    double t,
  ) {
    if (a == b || t == 0) return a;
    if (t == 1) return b;
    return DropletButtonStyle(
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
      other is DropletButtonStyle &&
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
class DropletPalette {
  const DropletPalette._(this.dark);
  final bool dark;
  static DropletPalette of(BuildContext context) =>
      DropletTheme.brightnessOf(context) == Brightness.dark
      ? const DropletPalette._(true)
      : const DropletPalette._(false);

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
