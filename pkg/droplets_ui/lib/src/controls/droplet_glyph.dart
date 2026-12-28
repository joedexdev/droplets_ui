import 'package:flutter/widgets.dart';

enum DropletGlyph {
  up,
  down,
  left,
  right,
  plusCircle,
  close,
  check,
  pending,
  forward,
  edit,
  trash,
  restore,
  link,
  search,
}

class DropletSymbol extends StatelessWidget {
  const DropletSymbol(this.glyph, {super.key, this.size, this.color});
  final DropletGlyph glyph;
  final double? size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return SizedBox.square(
      dimension: size ?? theme.size ?? 20,
      child: CustomPaint(
        painter: _GlyphPainter(
          glyph,
          color ??
              theme.color ??
              DefaultTextStyle.of(context).style.color ??
              const Color(0xff17171a),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final DropletGlyph glyph;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    switch (glyph) {
      case DropletGlyph.search:
        canvas.drawCircle(const Offset(10, 10), 7, ink);
        path
          ..moveTo(15, 15)
          ..lineTo(21, 21);
      case DropletGlyph.trash:
        path
          ..moveTo(3, 6)
          ..lineTo(21, 6)
          ..moveTo(9, 6)
          ..lineTo(9, 3)
          ..lineTo(15, 3)
          ..lineTo(15, 6)
          ..moveTo(5, 6)
          ..lineTo(6, 21)
          ..lineTo(18, 21)
          ..lineTo(19, 6)
          ..moveTo(10, 10)
          ..lineTo(10, 17)
          ..moveTo(14, 10)
          ..lineTo(14, 17);
      case DropletGlyph.edit:
        path
          ..moveTo(3, 21)
          ..lineTo(4, 16)
          ..lineTo(17, 3)
          ..lineTo(21, 7)
          ..lineTo(8, 20)
          ..close()
          ..moveTo(14, 6)
          ..lineTo(18, 10);
      case DropletGlyph.restore:
        path
          ..moveTo(3, 4)
          ..lineTo(3, 10)
          ..lineTo(9, 10)
          ..moveTo(3, 10)
          ..cubicTo(7, -2, 23, 3, 21, 14)
          ..cubicTo(19, 23, 8, 23, 5, 17)
          ..moveTo(12, 7)
          ..lineTo(12, 12)
          ..lineTo(16, 14);
      case DropletGlyph.link:
        path
          ..moveTo(10, 7)
          ..lineTo(7, 7)
          ..cubicTo(.5, 7, .5, 17, 7, 17)
          ..lineTo(10, 17)
          ..moveTo(14, 7)
          ..lineTo(17, 7)
          ..cubicTo(23.5, 7, 23.5, 17, 17, 17)
          ..lineTo(14, 17)
          ..moveTo(8, 12)
          ..lineTo(16, 12);
      case DropletGlyph.up:
        path
          ..moveTo(6, 15)
          ..lineTo(12, 9)
          ..lineTo(18, 15);
      case DropletGlyph.down:
        path
          ..moveTo(6, 9)
          ..lineTo(12, 15)
          ..lineTo(18, 9);
      case DropletGlyph.left:
        path
          ..moveTo(15, 6)
          ..lineTo(9, 12)
          ..lineTo(15, 18);
      case DropletGlyph.right:
        path
          ..moveTo(9, 6)
          ..lineTo(15, 12)
          ..lineTo(9, 18);
      case DropletGlyph.forward:
        path
          ..moveTo(4, 12)
          ..lineTo(20, 12)
          ..moveTo(13, 5)
          ..lineTo(20, 12)
          ..lineTo(13, 19);
      case DropletGlyph.plusCircle:
        canvas.drawCircle(const Offset(12, 12), 10, ink);
        path
          ..moveTo(8, 12)
          ..lineTo(16, 12)
          ..moveTo(12, 8)
          ..lineTo(12, 16);
      case DropletGlyph.close:
        path
          ..moveTo(6, 6)
          ..lineTo(18, 18)
          ..moveTo(18, 6)
          ..lineTo(6, 18);
      case DropletGlyph.check:
        path
          ..moveTo(4, 12)
          ..lineTo(10, 18)
          ..lineTo(20, 6);
      case DropletGlyph.pending:
        canvas.drawCircle(const Offset(12, 12), 9, ink);
        path
          ..moveTo(12, 7)
          ..lineTo(12, 12)
          ..lineTo(16, 14);
    }
    canvas.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      glyph != oldDelegate.glyph || color != oldDelegate.color;
}
