import 'package:material_ui/material_ui.dart';

const pine = Color(0xFF106553);
const paper = Color(0xFFF5F8F7);
const mint = Color(0xFFAAEFCA);
const ink = Color(0xFF142F2C);

/// Two overlapping study cards, matching the launcher at any screen density.
class StudyMark extends StatelessWidget {
  const StudyMark({super.key, this.size = 92});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _Cards()),
    ),
  );
}

class _Cards extends CustomPainter {
  const _Cards();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final paint = Paint();
    void card(double x, double tilt, Color color) {
      canvas.save();
      canvas.translate(x, 52);
      canvas.rotate(tilt);
      canvas.drawRRect(
        RRect.fromLTRBR(-29, -36, 29, 36, const Radius.circular(8)),
        paint..color = color,
      );
      canvas.restore();
    }

    card(38, -.23, mint);
    card(56, .13, const Color(0xFFFFFBE9));
    canvas.drawLine(
      const Offset(41, 71),
      const Offset(67, 74),
      paint
        ..color = const Color(0xFFACDACC)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      Path()
        ..moveTo(40, 43)
        ..lineTo(51, 55)
        ..lineTo(75, 35),
      paint
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 8
        ..color = pine,
    );
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFFFFDF8A);
    for (final (x, y, r) in [(87.0, 15.0, 12.0), (12.0, 85.0, 6.0)]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r, y)
          ..quadraticBezierTo(x, y, x, y - r),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Cards oldDelegate) => false;
}
