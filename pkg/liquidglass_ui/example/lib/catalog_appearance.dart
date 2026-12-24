import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/widgets.dart' show LiquidTheme;

/// Semantic colors of the reference documentation page, not the colors of an
/// arbitrary Material surface. The native previews and their surrounding page
/// use the same tokens in light, dark and system modes.
enum CatalogAppearance {
  light,
  dark;

  static CatalogAppearance of(BuildContext context) =>
      LiquidTheme.brightnessOf(context) == Brightness.dark ? dark : light;

  bool get isDark => this == dark;
  Brightness get brightness => isDark ? Brightness.dark : Brightness.light;
  Color get background =>
      isDark ? const Color(0xff08090a) : const Color(0xfffbfbfc);
  Color get surface => isDark ? const Color(0xff0d0e10) : white;
  Color get foreground =>
      isDark ? const Color(0xfff4f4f5) : const Color(0xff0b0b0c);
  Color get mutedSurface =>
      isDark ? const Color(0xff131416) : const Color(0xfff3f3f5);
  Color get secondaryInk =>
      isDark ? const Color(0xff8e8f98) : const Color(0xff66666e);

  Color get panel => isDark ? const Color(0xff0d0e10) : const Color(0xfff6f6f7);
  Color get outline => foreground.withValues(alpha: .14);
  Color get boundary => foreground.withValues(alpha: isDark ? .075 : .08);
  static const white60 = Color(0x99ffffff);
  static const white = Color(0xffffffff);
  static const white10 = Color(0x1affffff);
  static const white70 = Color(0xb3ffffff);
  static const black = Color(0xff000000);
  static const transparent = Color(0x00000000);
}
