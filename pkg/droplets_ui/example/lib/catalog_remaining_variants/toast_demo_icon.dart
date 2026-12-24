import 'package:flutter/widgets.dart';

// Bell and envelope outlines: pinned Hugeicons 4.4.0, MIT (assets/licenses/hugeicons.txt).
// Status outlines match TypeIcon in the pinned React glass-toast.tsx.
enum ToastGlyph { bell, mail, success, info, warning, error }

class ToastDemoIcon extends StatelessWidget {
  const ToastDemoIcon(this.glyph, {super.key, this.color});
  final ToastGlyph glyph;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return SizedBox.square(
      dimension: theme.size ?? 20,
      child: CustomPaint(
        painter: _ToastPainter(
          glyph,
          color ?? theme.color ?? const Color(0xff171717),
        ),
      ),
    );
  }
}

class _ToastPainter extends CustomPainter {
  const _ToastPainter(this.glyph, this.color);
  final ToastGlyph glyph;
  final Color color;
  static final _icons = <ToastGlyph, List<Path>>{
    ToastGlyph.bell: [
      Path()
        ..moveTo(15.5, 18)
        ..cubicTo(15.5, 19.933, 13.933, 21.5, 12, 21.5)
        ..cubicTo(10.067, 21.5, 8.5, 19.933, 8.5, 18),
      Path()
        ..moveTo(19.2311, 18)
        ..lineTo(4.76887, 18)
        ..cubicTo(3.79195, 18, 3, 17.208, 3, 16.2311)
        ..cubicTo(3, 15.762, 3.18636, 15.3121, 3.51809, 14.9803)
        ..lineTo(4.12132, 14.3771)
        ..cubicTo(4.68393, 13.8145, 5, 13.0514, 5, 12.2558)
        ..lineTo(5, 9.5)
        ..cubicTo(5, 5.63401, 8.13401, 2.5, 12, 2.5)
        ..cubicTo(15.866, 2.5, 19, 5.634, 19, 9.5)
        ..lineTo(19, 12.2558)
        ..cubicTo(19, 13.0514, 19.3161, 13.8145, 19.8787, 14.3771)
        ..lineTo(20.4819, 14.9803)
        ..cubicTo(20.8136, 15.3121, 21, 15.762, 21, 16.2311)
        ..cubicTo(21, 17.208, 20.208, 18, 19.2311, 18)
        ..close(),
    ],
    ToastGlyph.mail: [
      Path()
        ..moveTo(2, 6)
        ..lineTo(8.91302, 9.91697)
        ..cubicTo(11.4616, 11.361, 12.5384, 11.361, 15.087, 9.91697)
        ..lineTo(22, 6),
      Path()
        ..moveTo(2.01577, 13.4756)
        ..cubicTo(2.08114, 16.5412, 2.11383, 18.0739, 3.24496, 19.2094)
        ..cubicTo(4.37608, 20.3448, 5.95033, 20.3843, 9.09883, 20.4634)
        ..cubicTo(11.0393, 20.5122, 12.9607, 20.5122, 14.9012, 20.4634)
        ..cubicTo(18.0497, 20.3843, 19.6239, 20.3448, 20.7551, 19.2094)
        ..cubicTo(21.8862, 18.0739, 21.9189, 16.5412, 21.9842, 13.4756)
        ..cubicTo(22.0053, 12.4899, 22.0053, 11.5101, 21.9842, 10.5244)
        ..cubicTo(21.9189, 7.45886, 21.8862, 5.92609, 20.7551, 4.79066)
        ..cubicTo(19.6239, 3.65523, 18.0497, 3.61568, 14.9012, 3.53657)
        ..cubicTo(12.9607, 3.48781, 11.0393, 3.48781, 9.09882, 3.53656)
        ..cubicTo(5.95033, 3.61566, 4.37608, 3.65521, 3.24495, 4.79065)
        ..cubicTo(2.11382, 5.92608, 2.08114, 7.45885, 2.01576, 10.5244)
        ..cubicTo(1.99474, 11.5101, 1.99475, 12.4899, 2.01577, 13.4756)
        ..close(),
    ],

    ToastGlyph.success: [
      Path()
        ..moveTo(8, 12.5)
        ..lineTo(10.75, 15.25)
        ..lineTo(16, 9.5),
    ],
    ToastGlyph.info: [
      Path()
        ..moveTo(12, 11)
        ..lineTo(12, 16.5)
        ..moveTo(12, 7.75)
        ..lineTo(12, 7.76),
    ],
    ToastGlyph.warning: [
      Path()
        ..moveTo(12, 10.5)
        ..lineTo(12, 14.25)
        ..moveTo(12, 16.9)
        ..lineTo(12, 16.91),
    ],
    ToastGlyph.error: [
      Path()
        ..moveTo(9, 9)
        ..lineTo(15, 15)
        ..moveTo(15, 9)
        ..lineTo(9, 15),
    ],
  };
  static final _warning = Path()
    ..moveTo(12, 4.5)
    ..lineTo(20.5, 19)
    ..lineTo(3.5, 19)
    ..close();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final status = glyph != ToastGlyph.bell && glyph != ToastGlyph.mail;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = status ? 2 : 1.5;
    if (status) {
      ink.color = color.withValues(alpha: .35 * color.a);
      if (glyph == ToastGlyph.warning) {
        canvas.drawPath(_warning, ink);
      } else {
        canvas.drawCircle(const Offset(12, 12), 9, ink);
      }
    }
    ink.color = color;
    for (final p in _icons[glyph]!) {
      canvas.drawPath(p, ink);
    }
  }

  @override
  bool shouldRepaint(_ToastPainter old) =>
      old.color != color || old.glyph != glyph;
}
