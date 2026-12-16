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
          ..moveTo(2.5, 11)
          ..lineTo(12, 3)
          ..lineTo(21.5, 11)
          ..moveTo(5, 9)
          ..lineTo(5, 21)
          ..lineTo(10, 21)
          ..lineTo(10, 14)
          ..lineTo(14, 14)
          ..lineTo(14, 21)
          ..lineTo(19, 21)
          ..lineTo(19, 9);
      case 1:
        path
          ..moveTo(3, 8)
          ..lineTo(21, 8)
          ..moveTo(16, 3)
          ..lineTo(21, 8)
          ..lineTo(16, 13)
          ..moveTo(21, 16)
          ..lineTo(3, 16)
          ..moveTo(8, 11)
          ..lineTo(3, 16)
          ..lineTo(8, 21);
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
