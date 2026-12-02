import 'package:flutter/material.dart';

class CustomLineChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color lineColor;
  final Color gradientColor;

  const CustomLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.lineColor,
    required this.gradientColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      child: CustomPaint(
        painter: _LineChartPainter(
          values: values,
          labels: labels,
          lineColor: lineColor,
          gradientColor: gradientColor,
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color lineColor;
  final Color gradientColor;

  _LineChartPainter({
    required this.values,
    required this.labels,
    required this.lineColor,
    required this.gradientColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    final double minVal = values.reduce((a, b) => a < b ? a : b);
    final double maxVal = values.reduce((a, b) => a > b ? a : b);
    final double valRange = (maxVal - minVal) == 0 ? 1.0 : (maxVal - minVal);

    final double chartHeight = size.height - 30;
    final double chartWidth = size.width;
    final double dx = values.length > 1 ? chartWidth / (values.length - 1) : 0.0;

    List<Offset> points = [];
    for (int i = 0; i < values.length; i++) {
      double normalized = (values[i] - minVal) / valRange;
      double x = values.length > 1 ? i * dx : chartWidth / 2;
      double y = chartHeight - (normalized * (chartHeight - 20));
      points.add(Offset(x, y));
    }

    // Path for line
    final path = Path();
    path.moveTo(points[0].dx, points[0].dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    // Gradient fill path
    final fillPath = Path.from(path);
    fillPath.lineTo(chartWidth, chartHeight);
    fillPath.lineTo(0, chartHeight);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          gradientColor.withValues(alpha: 0.35),
          gradientColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, chartWidth, chartHeight));

    canvas.drawPath(fillPath, fillPaint);

    // Draw line
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, linePaint);

    // Draw dots and labels
    final dotPaint = Paint()..color = lineColor;
    final whiteDotPaint = Paint()..color = Colors.white;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int i = 0; i < points.length; i++) {
      // Point dots
      canvas.drawCircle(points[i], 5, dotPaint);
      canvas.drawCircle(points[i], 2.5, whiteDotPaint);

      // Day labels at bottom
      if (i < labels.length) {
        textPainter.text = TextSpan(
          text: labels[i],
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        );
        textPainter.layout();
        textPainter.paint(
          canvas,
          Offset(points[i].dx - (textPainter.width / 2), size.height - 18),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) => true;
}
