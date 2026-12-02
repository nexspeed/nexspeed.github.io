import 'dart:math';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'engine.dart';

class C {
  static const bg = Color(0xFF0A0E13);
  static const card = Color(0xFF111820);
  static const tile = Color(0xFF0D131A);
  static const line = Color(0xFF1D2833);
  static const ink = Color(0xFFE8EEF4);
  static const mut = Color(0xFF8696A7);
  static const dl = Color(0xFF22D3EE);
  static const up = Color(0xFFA3E635);
  static const pg = Color(0xFFFBBF24);
  static const bad = Color(0xFFF87171);
}

const gap = SizedBox(height: 10, width: 10);

class Box extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? action;
  const Box({super.key, this.title, required this.child, this.action});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: C.card,
          border: Border.all(color: C.line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Expanded(
                      child: Text(title!,
                          style: const TextStyle(
                              color: C.mut, fontSize: 13, fontWeight: FontWeight.w700))),
                  if (action != null) action!,
                ]),
              ),
            child,
          ],
        ),
      );
}

// ---------------------------------------------------------------- gauge
double gaugeScale(double v) =>
    min(1.0, log(1 + max(0.0, v)) / log(1001)); // log scale, 0 … 1 Gbps

class Gauge extends StatelessWidget {
  final double value;
  final Color color;
  final String phase;
  const Gauge({super.key, required this.value, required this.color, required this.phase});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 300),
        builder: (ctx, v, _) => AspectRatio(
          aspectRatio: 300 / 220,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _GaugePainter(v, color))),
            Align(
              alignment: const Alignment(0, 0.1),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                FittedBox(
                  child: Text(v < 0.05 ? '0' : fmtMbps(v),
                      style: const TextStyle(
                          fontSize: 48,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          fontFeatures: [FontFeature.tabularFigures()])),
                ),
                const Text('Mbps', style: TextStyle(color: C.mut, fontSize: 13)),
                const SizedBox(height: 2),
                Text(phase,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      );
}

class _GaugePainter extends CustomPainter {
  final double v;
  final Color color;
  _GaugePainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height * 0.58;
    final r = min(size.width / 2, size.height * 0.58) * 0.86;
    final sw = r * 0.13;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    const a0 = 135 * pi / 180, sweep = 270 * pi / 180;
    final track = Paint()
      ..color = C.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, a0, sweep, false, track);
    final f = gaugeScale(v);
    if (f > 0.002) {
      final p = Paint()
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: 2 * pi,
          colors: [color.withAlpha(115), color],
          transform: const GradientRotation(a0),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, a0, sweep * f, false, p);
    }
    for (final t in [0, 1, 5, 10, 50, 100, 500, 1000]) {
      final a = a0 + sweep * gaugeScale(t.toDouble());
      final tp = TextPainter(
        text: TextSpan(
            text: t >= 1000 ? '1G' : '$t',
            style: TextStyle(color: C.mut, fontSize: max(9.0, r * 0.085))),
        textDirection: TextDirection.ltr,
      )..layout();
      final rr = r - sw * 1.7;
      tp.paint(canvas,
          Offset(cx + rr * cos(a) - tp.width / 2, cy + rr * sin(a) - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.v != v || o.color != color;
}

// ---------------------------------------------------------------- sparkline
class Spark extends StatelessWidget {
  final List<double> dl, up;
  const Spark({super.key, required this.dl, required this.up});
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 46, child: CustomPaint(painter: _SparkPainter(dl, up)));
}

class _SparkPainter extends CustomPainter {
  final List<double> dl, up;
  _SparkPainter(this.dl, this.up);
  @override
  void paint(Canvas canvas, Size s) {
    final all = [...dl, ...up];
    final mx = all.isEmpty ? 1.0 : max(1.0, all.reduce(max));
    for (final (List<double> d, Color col) in [(dl, C.dl), (up, C.up)]) {
      if (d.length < 2) continue;
      final n = max(d.length, 40) - 1;
      final path = Path();
      for (var i = 0; i < d.length; i++) {
        final x = i / n * s.width, y = s.height - 2 - d[i] / mx * (s.height - 4);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter o) => true;
}

// ---------------------------------------------------------------- stat tile & rows
class StatTile extends StatelessWidget {
  final String label, unit;
  final String? value;
  final Color color;
  final double width;
  const StatTile(
      {super.key,
      required this.label,
      required this.value,
      required this.unit,
      required this.width,
      this.color = C.ink});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
            color: C.tile,
            border: Border.all(color: C.line),
            borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(color: C.mut, fontSize: 12, fontWeight: FontWeight.w600)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: value ?? '—',
                  style: TextStyle(
                      color: color,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              TextSpan(text: ' $unit', style: const TextStyle(color: C.mut, fontSize: 12)),
            ])),
          ),
        ]),
      );
}

class KV extends StatelessWidget {
  final String k, v;
  const KV(this.k, this.v, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 120,
              child: Text(k, style: const TextStyle(color: C.mut, fontSize: 13))),
          Expanded(
              child: SelectableText(v.isEmpty ? '…' : v,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 13, fontFamily: 'monospace'))),
        ]),
      );
}
