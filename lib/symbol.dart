import 'dart:math' as math;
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
        path
          ..moveTo(4, 20)
          ..lineTo(20, 4)
          ..moveTo(6, 4)
          ..lineTo(20, 4)
          ..lineTo(20, 18);
      case 3:
        for (var i=0;i<32;i++) {
          final angle=i*math.pi/16-math.pi/2;
          final radius=i%4==0||i%4==3?7.4:10.0;
          final x=12+radius*math.cos(angle);
          final y=12+radius*math.sin(angle);
          if(i==0){path.moveTo(x,y);}else{path.lineTo(x,y);}
        }
        path.close();
        path.addOval(Rect.fromCircle(center:const Offset(12,12),radius:3.3));
    }
    canvas.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(LifeSymbol oldDelegate) =>
      index != oldDelegate.index || color != oldDelegate.color;
}
