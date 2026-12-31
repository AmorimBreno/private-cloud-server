import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Os poucos traços que as peças comuns desenham (grade 24 x 24 do design).
/// O conjunto de ícones do app fica em `icones.dart`.
abstract final class Tracos {
  static Path get lupa => Path()
    ..addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 6.5))
    ..moveTo(16, 16)
    ..relativeLineTo(4, 4);

  static Path get x => Path()
    ..moveTo(6, 6)
    ..lineTo(18, 18)
    ..moveTo(18, 6)
    ..lineTo(6, 18);

  static Path get certo => Path()
    ..moveTo(5, 12.5)
    ..lineTo(9.5, 17)
    ..lineTo(19, 7.5);

  static final estrela = Path()
    ..moveTo(12, 3.2)
    ..relativeLineTo(2.6, 5.6)
    ..relativeLineTo(6.1, .7)
    ..relativeLineTo(-4.5, 4.2)
    ..relativeLineTo(1.2, 6)
    ..lineTo(12, 16.7)
    ..relativeLineTo(-5.4, 3)
    ..relativeLineTo(1.2, -6)
    ..lineTo(3.3, 9.5)
    ..relativeLineTo(6.1, -.7)
    ..close();
}

/// Traço de ícone na cor do `IconTheme`.
class Traco extends StatelessWidget {
  const Traco(this.caminho, {super.key, this.tamanho = 20, this.grossura = 1.8});
  final Path caminho;
  final double tamanho;
  final double grossura;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(math.max(0, tamanho)),
    painter: _Pintor(
      caminho,
      IconTheme.of(context).color ?? const Color(0xff16181d),
      grossura,
    ),
  );
}

class _Pintor extends CustomPainter {
  _Pintor(this.caminho, this.cor, this.grossura);
  final Path caminho;
  final Color cor;
  final double grossura;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 24)
      ..drawPath(
        caminho,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = grossura
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = cor,
      );
  }

  @override
  bool shouldRepaint(_Pintor old) => old.cor != cor || old.grossura != grossura;
}
