import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';
import 'interacao.dart';

const _mola = Cubic(.3, 1.35, .45, 1);

/// Interruptor: o da ficha de caderno (`.fc-e`, 42 x 25) ou, [pequeno], o do
/// calendário (`.cf-sw`, 38 x 23, o botão estica enquanto apertado).
class Interruptor extends StatefulWidget {
  const Interruptor({
    super.key,
    required this.rotulo,
    required this.ligado,
    required this.aoMudar,
    this.pequeno = false,
  });

  final String rotulo;
  final bool ligado;
  final ValueChanged<bool>? aoMudar;
  final bool pequeno;

  @override
  State<Interruptor> createState() => _InterruptorState();
}

class _InterruptorState extends State<Interruptor>
    with TickerProviderStateMixin {
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(
      duracao: widget.pequeno ? 280 : 240,
      curva: _mola,
      valor: widget.ligado ? 1 : 0,
    ),
    Transicao(duracao: 200, curva: curvaEase, valor: widget.ligado ? 1 : 0),
    Transicao(duracao: 160, curva: curvaEase),
  ]);

  @override
  void didUpdateWidget(Interruptor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final v = widget.ligado ? 1.0 : 0.0;
    final seco = calmo(context) || !TickerMode.valuesOf(context).enabled;
    _t
      ..vai(0, v, seco: seco)
      ..vai(1, v, seco: seco);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: widget.rotulo,
    botao: false,
    ligado: widget.ligado,
    escala: 1,
    aoTocar: widget.aoMudar == null
        ? null
        : () => widget.aoMudar!(!widget.ligado),
    construtor: (context, c) {
      if (widget.pequeno) _t.vai(2, c.apertado ? 1 : 0);
      return CustomPaint(
        size: widget.pequeno ? const Size(38, 23) : const Size(42, 25),
        painter: _Pintor(_t, c, widget.pequeno),
      );
    },
  );
}

class _Pintor extends CustomPainter {
  _Pintor(this.t, this.c, this.pequeno)
    : super(repaint: Listenable.merge([t, c.muda]));
  final TransicoesCss t;
  final Clique c;
  final bool pequeno;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
      Paint()
        ..color = Color.lerp(
          const Color.fromRGBO(22, 24, 29, .2),
          Cores.tinta,
          t[1],
        )!,
    );
    final d = pequeno ? 17.0 : 19.0;
    // apertado, o botão pequeno ganha 3 px para o lado de dentro
    final estica = pequeno ? 3 * (c.apertado ? 1.0 : 0.0) : 0.0;
    final x = 3 + (pequeno ? 15 : 17) * t[0] - estica * t[0].clamp(0, 1);
    final bola = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, 3, d + estica, d),
      Radius.circular(d / 2),
    );
    if (pequeno) {
      canvas.drawRRect(
        bola.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color.fromRGBO(20, 24, 40, .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
    canvas.drawRRect(bola, Paint()..color = const Color(0xffffffff));
  }

  @override
  bool shouldRepaint(_Pintor old) => old.pequeno != pequeno;
}
