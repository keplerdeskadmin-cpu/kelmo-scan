import 'package:flutter/material.dart';
import 'plan.dart';

/// Metro-style lines: one per card over the next 7 weeks; ring = bill made, dot = pay by.
class Timeline extends StatelessWidget {
  const Timeline({super.key, required this.plan, required this.today});
  final Plan plan;
  final DateTime today;
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: plan.cards.length * 78.0 + 22, width: double.infinity, child: CustomPaint(painter: _P(plan, today)));
}

class _P extends CustomPainter {
  _P(this.p, this.today);
  final Plan p;
  final DateTime today;
  static const span = 49;

  void _text(Canvas c, String t, Offset at, {double size = 11, FontWeight w = FontWeight.w500, Color col = const Color(0xFF111111), bool center = true}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: w, color: col)), textDirection: TextDirection.ltr)..layout();
    var x = center ? at.dx - tp.width / 2 : at.dx;
    x = x.clamp(0.0, double.infinity);
    tp.paint(c, Offset(x, at.dy));
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width - 8;
    double x(DateTime d) => 4 + (days(today, d) / span).clamp(0.0, 1.0) * w;
    final end = today.add(const Duration(days: span));
    for (var i = 0; i < p.cards.length; i++) {
      final card = p.cards[i], y = i * 78.0 + 40;
      _text(c, card.name, Offset(0, y - 38), size: 12, w: FontWeight.w700, center: false);
      c.drawLine(Offset(4, y), Offset(4 + w, y), Paint()..color = card.col..strokeWidth = 8..strokeCap = StrokeCap.round);
      final labels = <double>[];
      for (var m = -2; m < 3; m++) {
        final st = onDay(today.year, today.month + m, card.stmt), du = p.dueAfter(card, st);
        if (!st.isBefore(today) && !st.isAfter(end)) {
          c.drawCircle(Offset(x(st), y), 8, Paint()..color = Colors.white);
          c.drawCircle(Offset(x(st), y), 8, Paint()..color = card.col..style = PaintingStyle.stroke..strokeWidth = 4);
          _text(c, 'bill ${fmt(st)}', Offset(x(st), y + 12), col: const Color(0xFF5B6170));
        }
        if (!du.isBefore(today) && !du.isAfter(end)) {
          c.drawCircle(Offset(x(du), y), 11, Paint()..color = card.col);
          c.drawCircle(Offset(x(du), y), 4, Paint()..color = Colors.white);
          final lx = x(du);
          if (labels.every((l) => (l - lx).abs() > 50)) _text(c, 'dena ${fmt(du)}', Offset(lx, y - 26), w: FontWeight.w800);
          labels.add(lx);
        }
      }
    }
    // today marker + axis
    c.drawLine(const Offset(4, 0), Offset(4, s.height - 18), Paint()..color = const Color(0xFF111111)..strokeWidth = 2);
    for (final k in [0, 14, 28, 42]) {
      final d = today.add(Duration(days: k));
      _text(c, k == 0 ? 'Today' : fmt(d), Offset(x(d), s.height - 14), col: const Color(0xFF5B6170), center: k != 0);
    }
  }

  @override
  bool shouldRepaint(_P old) => true;
}
