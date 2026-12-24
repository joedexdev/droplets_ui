import '../catalog_appearance.dart';

import 'dart:ui' as ui;

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

/// The reference tinted action examples sit on an opaque neutral stage.
/// A constant texture is the exact source for that stage at every position;
/// there is no need to capture or reallocate the whole preview on each tick.
class ReferenceActionSource extends StatefulWidget {
  const ReferenceActionSource({super.key, required this.builder});

  final Widget Function(BuildContext, LiquidImageSource?) builder;

  @override
  State<ReferenceActionSource> createState() => _ReferenceActionSourceState();
}

class _ReferenceActionSourceState extends State<ReferenceActionSource> {
  ui.Image? _image;
  Color? _color;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final color = CatalogAppearance.of(context).isDark
        ? const Color(0xFF121315)
        : const Color(0xFFECECEE);
    if (color == _color) return;
    _color = color;
    final old = _image;
    _image = null;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(color, BlendMode.src);
    final picture = recorder.endRecording();
    try {
      _image = picture.toImageSync(16, 16);
    } catch (_) {
      // Unsupported texture preparation leaves the control's documented
      // non-refractive fallback. Do not pretend this is optical rendering.
    } finally {
      picture.dispose();
      // The old widget can retain its source through this frame.
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _image == null ? null : LiquidImageSource(_image!),
  );
}
