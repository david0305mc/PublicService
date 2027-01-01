part of 'main.dart';

// The stem also describes the full network, including open-circuit variants.
class _CircuitView extends StatelessWidget {
  const _CircuitView(this.circuit);
  final List circuit;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AspectRatio(
            aspectRatio: 2,
            child: CustomPaint(
              key: const ValueKey('practice-circuit'),
              painter: _CircuitPainter(
                circuit,
                Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CircuitPainter extends CustomPainter {
  const _CircuitPainter(this.values, this.color);
  final List values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320);
    final wire = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    void line(double x, double y, double u, double v) =>
        canvas.drawLine(Offset(x, y), Offset(u, v), wire);
    void label(String s, double x, double y) {
      final p = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: color,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(x - p.width / 2, y - p.height / 2));
      p.dispose();
    }

    String ohm(Object value) => value is int ? '$value Ω' : 'Rₗ';
    void resistor(double x, Object value) {
      line(x, 34, x, 66);
      canvas.drawRect(Rect.fromLTWH(x - 8, 66, 16, 44), wire);
      line(x, 110, x, 142);
      label(ohm(value), x + 38, 88);
    }

    void top(double x, Object value) {
      canvas.drawRect(Rect.fromLTWH(x - 22, 26, 44, 16), wire);
      label(ohm(value), x, 12);
    }

    line(42, 34, 42, 69);
    line(42, 107, 42, 142);
    canvas.drawCircle(const Offset(42, 88), 19, wire);
    label('+', 42, 81);
    label('−', 42, 96);
    label('${values[0]} V', 84, 88);
    final series = values.length == 5;
    if (values[1] != 0) {
      line(42, 34, 82, 34);
      top(104, values[1]);
      line(126, 34, 158, 34);
    } else {
      line(42, 34, 158, 34);
    }
    if (series) {
      top(180, values[2]);
      line(202, 34, 244, 34);
    } else {
      line(158, 34, 244, 34);
      if (values[2] != 0) {
        resistor(158, values[2]);
        for (final y in [34.0, 142.0]) {
          canvas.drawCircle(Offset(158, y), 3.5, Paint()..color = color);
        }
      }
    }
    resistor(244, values[3]);
    line(244, 142, 42, 142);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CircuitPainter old) =>
      values != old.values || color != old.color;
}
