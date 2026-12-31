import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';
import 'interacao.dart';

/// Caixa de marcar (`.bs-cx`): 20 px (ou 17), fundo em .15 s, visto na hora.
class Caixa extends StatefulWidget {
  const Caixa({
    super.key,
    required this.rotulo,
    required this.marcada,
    required this.aoMudar,
    this.tamanho = 20,
  });

  final String rotulo;
  final bool marcada;
  final ValueChanged<bool>? aoMudar;
  final double tamanho;

  @override
  State<Caixa> createState() => _CaixaState();
}

class _CaixaState extends State<Caixa> with TickerProviderStateMixin {
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 150, curva: curvaEase, valor: widget.marcada ? 1 : 0),
  ]);

  @override
  void didUpdateWidget(Caixa oldWidget) {
    super.didUpdateWidget(oldWidget);
    _t.vai(
      0,
      widget.marcada ? 1 : 0,
      seco: calmo(context) || !TickerMode.valuesOf(context).enabled,
    );
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final raio = widget.tamanho >= 20 ? 7.0 : 6.0;
    return Clicavel(
      rotulo: widget.rotulo,
      botao: false,
      marcado: widget.marcada,
      raio: raio,
      escala: 1,
      aoTocar: widget.aoMudar == null
          ? null
          : () => widget.aoMudar!(!widget.marcada),
      construtor: (_, _) => CustomPaint(
        size: Size.square(widget.tamanho),
        painter: _Pintor(_t, widget.marcada, raio),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.t, this.marcada, this.raio) : super(repaint: t);
  final TransicoesCss t;
  final bool marcada;
  final double raio;

  @override
  void paint(Canvas canvas, Size size) {
    final caixa = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(raio),
    );
    canvas.drawRRect(
      caixa,
      Paint()..color = Cores.tinta.withValues(alpha: t[0].clamp(0, 1)),
    );
    if (!marcada) {
      canvas.drawRRect(
        caixa.deflate(.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xff9a9fac),
      );
      return;
    }
    // o `::after` do CSS: um L (bordas direita e de baixo) girado 42 graus
    final grande = size.width >= 20;
    final o = grande ? const Offset(7, 3.5) : const Offset(6, 3);
    final w = grande ? 4.5 : 4.0, h = grande ? 9.0 : 8.0;
    final centro = o + Offset((w + 2) / 2, (h + 2) / 2);
    canvas
      ..translate(centro.dx, centro.dy)
      ..rotate(42 * math.pi / 180)
      ..translate(-centro.dx, -centro.dy);
    final branco = Paint()..color = const Color(0xffffffff);
    canvas
      ..drawRect(Rect.fromLTWH(o.dx + w, o.dy, 2, h + 2), branco)
      ..drawRect(Rect.fromLTWH(o.dx, o.dy + h, w + 2, 2), branco);
  }

  @override
  bool shouldRepaint(_Pintor old) => old.marcada != marcada;
}
