import 'package:flutter/widgets.dart';

/// Typography specified by the documentation page and its bundled typefaces.
/// These are documentation roles, independent of the host app's theme.
abstract final class CatalogType {
  static const headlineLarge = TextStyle(
    fontFamily: 'Cal Sans',
    fontSize: 40,
    height: 1.05,
    fontWeight: FontWeight.w400,
    letterSpacing: -.4,
  );
  static const headlineMedium = TextStyle(
    fontFamily: 'Geist',
    fontSize: 28,
    height: 1.28,
  );
  static const headlineSmall = TextStyle(
    fontFamily: 'Cal Sans',
    fontSize: 26,
    height: 1.15,
    fontWeight: FontWeight.w400,
  );
  static const titleLarge = TextStyle(
    fontFamily: 'Geist',
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );
  static const titleMedium = TextStyle(
    fontFamily: 'Geist',
    fontSize: 17,
    height: 1.6,
    fontWeight: FontWeight.w500,
  );
  static const titleSmall = TextStyle(
    fontFamily: 'Geist',
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );
  static const bodyLarge = TextStyle(
    fontFamily: 'Geist',
    fontSize: 15,
    height: 1.7,
  );
  static const bodyMedium = bodyLarge;
  static const bodySmall = TextStyle(
    fontFamily: 'Geist',
    fontSize: 14,
    height: 1.5,
  );
  static const labelLarge = TextStyle(
    fontFamily: 'Geist',
    fontSize: 13,
    height: 1.5,
    fontWeight: FontWeight.w500,
  );
  static const labelMedium = TextStyle(
    fontFamily: 'Geist',
    fontSize: 12,
    height: 1.5,
  );
  static const labelSmall = TextStyle(
    fontFamily: 'Geist',
    fontSize: 11,
    height: 1.5,
  );
}
