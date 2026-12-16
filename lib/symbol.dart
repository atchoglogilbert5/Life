import 'package:material_ui/material_ui.dart';

class LifeSymbol extends CustomPainter {
  const LifeSymbol(this.index, this.color);
  final int index;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    switch (index) {
      case 0:
        path
          ..addRRect(RRect.fromLTRBR(3, 5, 21, 21, const Radius.circular(3)))
          ..moveTo(3, 10)
          ..lineTo(21, 10)
          ..moveTo(8, 3)
          ..lineTo(8, 7)
          ..moveTo(16, 3)
          ..lineTo(16, 7);
      case 1:
        path
          ..moveTo(9, 7)
          ..lineTo(6.8, 3)
          ..lineTo(17.2, 3)
          ..lineTo(15, 7)
          ..close()
          ..moveTo(9, 7)
          ..cubicTo(1, 13, 0, 21, 9, 21)
          ..lineTo(15, 21)
          ..cubicTo(24, 21, 23, 13, 15, 7)
          ..moveTo(12, 11)
          ..lineTo(12, 18)
          ..moveTo(14, 12)
          ..lineTo(11.4, 12)
          ..cubicTo(9.4, 12, 9.4, 14.5, 11.4, 14.5)
          ..lineTo(12.6, 14.5)
          ..cubicTo(14.6, 14.5, 14.6, 17, 12.6, 17)
          ..lineTo(10, 17);
      case 2:
        canvas.drawCircle(const Offset(9, 6), 2.7, ink);
        canvas.drawCircle(const Offset(17, 4), 2.5, ink);
        path
          ..addRRect(RRect.fromLTRBR(2, 12, 5, 21, const Radius.circular(0.8)))
          ..moveTo(5, 13)
          ..lineTo(8, 11)
          ..lineTo(13, 11)
          ..cubicTo(16, 11, 16, 15, 13, 15)
          ..lineTo(10, 15)
          ..moveTo(13, 15)
          ..lineTo(19, 12)
          ..cubicTo(21.5, 10.8, 23, 14, 21, 15.5)
          ..lineTo(14, 20.5)
          ..quadraticBezierTo(12, 22, 10, 21)
          ..lineTo(5, 19);
      case 3:
        canvas.drawCircle(const Offset(12, 7), 4.6, Paint()..color = color);
        path
          ..moveTo(3, 21)
          ..cubicTo(4, 12, 20, 12, 21, 21);
    }
    canvas.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(LifeSymbol oldDelegate) =>
      index != oldDelegate.index || color != oldDelegate.color;
}
