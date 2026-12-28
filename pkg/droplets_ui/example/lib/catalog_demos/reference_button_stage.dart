import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// The pinned clear-button grid is 13 × 7 cells, 40 logical px each.
/// Paint it once as a real shared scene source, not as an illustration behind
/// a frosted fallback. The button samples this source on all supported
/// explicit runtime-effect backends, including Windows.
class ReferenceButtonStage extends StatefulWidget {
  const ReferenceButtonStage({
    super.key,
    required this.child,
    this.ruler = false,
    this.grid = true,
    this.height = 288,
    this.rows = 7,
    this.columns = 13,
    this.isolatedPopupRoutes = false,
  });
  final Widget child;
  final bool ruler, grid;
  final double height;
  final int rows, columns;

  /// Keep native popup routes inside the captured preview viewport, so the
  /// entire route overlay has a real, correctly mapped optical source.
  final bool isolatedPopupRoutes;

  @override
  State<ReferenceButtonStage> createState() => _ReferenceButtonStageState();
}

class _ReferenceButtonStageState extends State<ReferenceButtonStage> {
  _ReferenceLines? _lines;
  Widget? _background;

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final lines = _lines;
    if (lines == null ||
        _background == null ||
        dark != lines.dark ||
        widget.ruler != lines.ruler ||
        widget.grid != lines.grid ||
        widget.rows != lines.rows ||
        widget.columns != lines.columns) {
      _lines = _ReferenceLines(
        dark,
        widget.ruler,
        widget.grid,
        widget.rows,
        widget.columns,
      );
      _background = CustomPaint(
        painter: _lines,
        child: const SizedBox.expand(),
      );
    }
    return SizedBox(
      width: 576,
      height: widget.height,
      child: DropletTheme(
        data: DropletTheme.of(context).copyWith(
          buttonMaterial: DropletMaterial(
            tint: dark ? const Color(0x99000000) : const Color(0x99FFFFFF),
          ),
          buttonStyle: widget.ruler
              ? null
              : const DropletButtonStyle(
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(
                      fontFamily: 'Geist',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 24),
                  ),
                  iconSize: WidgetStatePropertyAll(18),
                ),
        ),
        child: DropletScene(
          maxPixels: 1200000,
          background: _background!,
          child: widget.isolatedPopupRoutes
              ? Navigator(
                  pages: [
                    ReferencePage(
                      key: const ValueKey('reference-preview'),
                      child: Center(child: widget.child),
                    ),
                  ],
                  onDidRemovePage: (_) {},
                )
              : Center(child: widget.child),
        ),
      ),
    );
  }
}

class _ReferenceLines extends CustomPainter {
  const _ReferenceLines(
    this.dark,
    this.ruler,
    this.grid,
    this.rows,
    this.columns,
  );
  final bool dark, ruler, grid;
  final int rows, columns;

  @override
  void paint(Canvas canvas, Size size) {
    // drawColor fills the entire canvas clip, not just this painter's
    // layout bounds. Bound the background as well as the grid so it cannot
    // overwrite adjacent preview chrome on a shared recording canvas.
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    canvas.drawColor(
      dark ? const Color(0xFF121315) : const Color(0xFFECECEE),
      BlendMode.src,
    );
    if (!grid && !ruler) {
      canvas.restore();
      return;
    }
    final ink = dark ? const Color(0xffffffff) : const Color(0xff000000);
    final paint = Paint()..strokeWidth = 1;
    if (ruler) {
      for (var i = 0; i < 61; i++) {
        final x = size.width / 2 + (i - 30) * 8;
        final h = i % 10 == 0
            ? 112.0
            : i % 5 == 0
            ? 80.0
            : 40.0;
        paint.color = ink.withValues(
          alpha: .15 * ((1 - (i - 30).abs() / 30) / .4).clamp(0.0, 1.0),
        );
        canvas.drawLine(
          Offset(x, (size.height - h) / 2),
          Offset(x, (size.height + h) / 2),
          paint,
        );
      }
      canvas.restore();
      return;
    }
    // Pinned grid stays 40px on narrow containers: it is cropped rather
    // than rescaled. That also preserves the actual lens/source wavelength.
    const cell = 40.0;
    final left = (size.width - columns * cell) / 2,
        top = (size.height - rows * cell) / 2;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < columns; col++) {
        final d = math.sqrt(
          math.pow((col - (columns - 1) / 2) / (columns / 2), 2) +
              math.pow((row - (rows - 1) / 2) / (rows / 2), 2),
        );
        final fade = ((1 - d) / .45).clamp(0.0, 1.0);
        paint.color = ink.withValues(alpha: .1 * fade);
        final p = Offset(left + col * cell, top + row * cell);
        // CSS draws 1px top/left rectangles, and applies opacity to the
        // cell as a group. Avoid the half-pixel phase of a centered stroke
        // and reproduce the two .1-alpha layers at their intersection.
        canvas.drawRect(Rect.fromLTWH(p.dx + 1, p.dy, cell - 1, 1), paint);
        canvas.drawRect(Rect.fromLTWH(p.dx, p.dy + 1, 1, cell - 1), paint);
        canvas.drawRect(
          Rect.fromLTWH(p.dx, p.dy, 1, 1),
          paint..color = ink.withValues(alpha: .19 * fade),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReferenceLines oldDelegate) =>
      dark != oldDelegate.dark ||
      ruler != oldDelegate.ruler ||
      grid != oldDelegate.grid ||
      columns != oldDelegate.columns ||
      rows != oldDelegate.rows;
}

/// The first page of an isolated preview navigator.
class ReferencePage extends Page<void> {
  const ReferencePage({required this.child, super.key});
  final Widget child;
  @override
  Route<void> createRoute(BuildContext context) => PageRouteBuilder<void>(
    settings: this,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, _, _) =>
        (ModalRoute.settingsOf(context)! as ReferencePage).child,
  );
}
