import 'dart:ui';

/// Preserve the established notification foreground on translucent midtones.
bool noticeUsesLightInk(Color tint, Color backdrop) {
  final luminance = Color.alphaBlend(tint, backdrop).computeLuminance() + .05;
  return luminance * luminance <= .15;
}
