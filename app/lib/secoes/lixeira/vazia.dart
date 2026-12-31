import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/tipo.dart';
import '../../movimento/pecas/pecas.dart';

/// `LixeiraVazia`: a lata aberta, aparecendo em 260 ms.
class Vazia extends StatelessWidget {
  const Vazia({super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: calmo(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 260),
    curve: curvaEase,
    builder: (_, v, c) => Opacity(opacity: v, child: c),
    child: Padding(
      padding: const EdgeInsets.only(bottom: 40),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 20,
            children: [
              const ExcludeSemantics(child: CustomPaint(size: Size(170, 170), painter: _Lata())),
              Semantics(header: true, child: Text('Lixeira vazia', style: figtree(22, peso: 800, espaco: -.02))),
            ],
          ),
        ),
      ),
    ),
  );
}

/// O SVG do design, num quadro de 160.
class _Lata extends CustomPainter {
  const _Lata();

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 160);
    const branco = Color(0xffffffff);
    Color tinta(double a) => Color.fromRGBO(22, 24, 29, a);
    Paint traco(Color cor, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = cor;
    c.drawOval(
      Rect.fromCenter(center: const Offset(80, 145), width: 92, height: 16),
      Paint()..color = const Color.fromRGBO(30, 34, 50, .1),
    );
    final corpo = Path()
      ..moveTo(38, 56)
      ..relativeLineTo(84, 0)
      ..relativeLineTo(-8, 74)
      ..relativeArcToPoint(const Offset(-14, 12), radius: const Radius.circular(14))
      ..lineTo(60, 142)
      ..relativeArcToPoint(const Offset(-14, -12), radius: const Radius.circular(14))
      ..close();
    c
      ..drawPath(corpo, Paint()..color = const Color.fromRGBO(255, 255, 255, .75))
      ..drawPath(corpo, traco(branco, 2));
    final dentro = Path()
      ..moveTo(39, 57)
      ..relativeLineTo(82, 0)
      ..relativeLineTo(-8, 73)
      ..relativeArcToPoint(const Offset(-13, 11), radius: const Radius.circular(13))
      ..lineTo(60, 141)
      ..relativeArcToPoint(const Offset(-13, -11), radius: const Radius.circular(13))
      ..close();
    c.drawPath(dentro, traco(tinta(.14), 1));
    final risco = traco(tinta(.13), 5);
    for (final (de, ate) in const [(64.0, 68.0), (80.0, 80.0), (96.0, 92.0)]) {
      c.drawLine(Offset(de, 74), Offset(ate, 124), risco);
    }
    // a tampa, torta
    c
      ..translate(40, 50)
      ..rotate(-11 * math.pi / 180)
      ..translate(-40, -50);
    final tampa = RRect.fromLTRBR(32, 38, 128, 51, const Radius.circular(6.5));
    final alca = Path()
      ..moveTo(66, 38)
      ..relativeLineTo(0, -4)
      ..relativeArcToPoint(const Offset(6, -6), radius: const Radius.circular(6))
      ..relativeLineTo(16, 0)
      ..relativeArcToPoint(const Offset(6, 6), radius: const Radius.circular(6))
      ..relativeLineTo(0, 4);
    c
      ..drawRRect(tampa, Paint()..color = branco)
      ..drawRRect(tampa, traco(tinta(.14), 1))
      ..drawPath(alca, traco(tinta(.2), 5)..strokeCap = StrokeCap.butt);
  }

  @override
  bool shouldRepaint(_Lata v) => false;
}
