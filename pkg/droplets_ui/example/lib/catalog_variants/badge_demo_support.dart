import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Hover belongs to the entire positioned parent, not the moving letters.
class BadgeDemoHover extends StatefulWidget {
  const BadgeDemoHover({super.key, required this.builder});
  final Widget Function(BuildContext, bool) builder;
  @override
  State<BadgeDemoHover> createState() => _BadgeDemoHoverState();
}

class _BadgeDemoHoverState extends State<BadgeDemoHover> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onEnter: (event) {
      if (event.kind == ui.PointerDeviceKind.mouse && !_hovered) {
        setState(() => _hovered = true);
      }
    },
    onExit: (_) {
      if (_hovered) setState(() => _hovered = false);
    },
    child: widget.builder(context, _hovered),
  );
}

/// Small local sample of known demo geometry; never captures arbitrary widgets.
class BadgeDemoBackdrop extends StatefulWidget {
  const BadgeDemoBackdrop({
    super.key,
    required this.sampleKey,
    required this.badgeSize,
    required this.paint,
    required this.builder,
  });
  final Object sampleKey;
  final Size badgeSize;
  final void Function(Canvas) paint;
  final Widget Function(DropletImageSource?) builder;
  @override
  State<BadgeDemoBackdrop> createState() => _BadgeDemoBackdropState();
}

class _BadgeDemoBackdropState extends State<BadgeDemoBackdrop> {
  ui.Image? _image;
  double _dpr = 1.0;
  static const _pad = 32.0;

  void _prepare(double dpr) {
    final old = _image;
    _image = null;
    if (old != null) {
      // The previous frame's layer can still reference this handle.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _dpr = dpr;
    final size = widget.badgeSize;
    final logicalW = size.width + _pad * 2;
    final logicalH = size.height + _pad * 2;
    final pixelW = (logicalW * dpr).ceil();
    final pixelH = (logicalH * dpr).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(pixelW / logicalW, pixelH / logicalH)
      ..translate(_pad, _pad);
    ui.Picture? picture;
    try {
      widget.paint(canvas);
      picture = recorder.endRecording();
      _image = picture.toImageSync(pixelW, pixelH);
    } catch (_) {
      // A renderer without local image support uses the badge's palette.
    } finally {
      (picture ?? recorder.endRecording()).dispose();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0)
        .clamp(1.0, 3.0)
        .toDouble();
    if (_image == null || _dpr != dpr) {
      _prepare(dpr);
    }
  }

  @override
  void didUpdateWidget(BadgeDemoBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sampleKey != widget.sampleKey ||
        oldWidget.badgeSize != widget.badgeSize) {
      _prepare(_dpr);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return widget.builder(null);
    final logicalW = widget.badgeSize.width + _pad * 2;
    final logicalH = widget.badgeSize.height + _pad * 2;
    final sx = image.width / logicalW;
    final sy = image.height / logicalH;
    return widget.builder(
      DropletImageSource(
        image,
        rect: Rect.fromLTWH(
          _pad * sx,
          _pad * sy,
          widget.badgeSize.width * sx,
          widget.badgeSize.height * sy,
        ),
      ),
    );
  }
}
