import 'package:flutter/widgets.dart';

import '../comum/efeitos.dart';

/// O fundo do app: seis manchas de cor sobre um cinza claro.
///
/// Desenhado uma vez numa camada própria; o resto da tela muda por cima.
class Fundo extends StatelessWidget {
  const Fundo({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: _PintorFundo(leves: Efeitos.saoLeves(context)),
          isComplex: true,
        ),
      ),
      child,
    ],
  );
}

class _PintorFundo extends CustomPainter {
  const _PintorFundo({required this.leves});

  /// Só o cinza, sem as manchas.
  final bool leves;

  // raio x, raio y, centro x, centro y, cor; a primeira fica por cima
  static const _manchas = [
    (460.0, 420.0, 0.0, 1.0, Color.fromRGBO(236, 102, 85, .34)),
    (400.0, 460.0, 0.0, .42, Color.fromRGBO(91, 151, 238, .32)),
    (520.0, 340.0, .12, 0.0, Color.fromRGBO(239, 185, 31, .26)),
    (620.0, 340.0, 1.0, 0.0, Color.fromRGBO(157, 127, 220, .28)),
    (760.0, 520.0, 1.0, 1.0, Color.fromRGBO(44, 173, 168, .24)),
    (620.0, 460.0, .56, .58, Color.fromRGBO(238, 120, 166, .13)),
  ];

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xffe8e9ed));
    if (leves) return;
    for (final (rx, ry, x, y, cor) in _manchas.reversed) {
      canvas.save();
      canvas.translate(x * s.width, y * s.height);
      canvas.scale(rx, ry);
      canvas.drawCircle(
        Offset.zero,
        .7,
        Paint()
          ..shader = RadialGradient(colors: [cor, cor.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: Offset.zero, radius: .7)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PintorFundo v) => v.leves != leves;
}
