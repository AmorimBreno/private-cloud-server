import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../casca/toque.dart' show PintorCaixa;
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../comum/interacao.dart';
import '../movimento/pecas/base.dart' show Movido, matrizCss;
import 'icones.dart';

const corVerde = Color(0xff4bb08a);

/// `nasce`: cresce de .9 e aparece em 340 ms, uma vez. Com [cresce] falso só
/// aparece, em 260 ms (`surge`).
class Nasce extends StatefulWidget {
  const Nasce({super.key, this.cresce = true, required this.child});
  final bool cresce;
  final Widget child;
  @override
  State<Nasce> createState() => _NasceState();
}

class _NasceState extends State<Nasce> with SingleTickerProviderStateMixin {
  late final _t = LinhaTempo(this);
  bool _foi = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_foi) return;
    _foi = true;
    if (!semMovimento(context)) _t.toca(widget.cresce ? 340 : 260);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  double get _v => trecho(_t.value, widget.cresce ? 340 : 260, curva: widget.cresce ? curvaQuica : Curves.ease);

  @override
  Widget build(BuildContext context) => Movido(
    repinta: _t,
    opacidade: () => _t.anda ? _v.clamp(0, 1) : 1,
    transforma: (s) =>
        widget.cresce && _t.anda ? matrizCss(sx: .9 + .1 * _v, centro: s.center(Offset.zero)) : null,
    child: widget.child,
  );
}

/// Dá voltas de 1,1 s enquanto [anda].
class Gira extends StatefulWidget {
  const Gira({super.key, required this.anda, required this.child});
  final bool anda;
  final Widget child;
  @override
  State<Gira> createState() => _GiraState();
}

class _GiraState extends State<Gira> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  void _liga() {
    if (widget.anda && !semMovimento(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _liga();
  }

  @override
  void didUpdateWidget(Gira v) {
    super.didUpdateWidget(v);
    if (v.anda != widget.anda) _liga();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _c, child: widget.child);
}

/// O botão redondo de 44, cor de tinta.
class BotaoRedondo extends StatelessWidget {
  const BotaoRedondo({super.key, required this.rotulo, required this.aoTocar, required this.child});
  final String rotulo;
  final VoidCallback? aoTocar;
  final Widget child;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    construtor: (_, _) => DecoratedBox(
      decoration: const BoxDecoration(color: Cores.tinta, shape: BoxShape.circle),
      child: SizedBox.square(dimension: 44, child: Center(child: child)),
    ),
  );
}

/// O X de 32 das linhas.
class BotaoX extends StatelessWidget {
  const BotaoX({super.key, required this.rotulo, required this.aoTocar});
  final String rotulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    escala: 1,
    construtor: (_, c) => CustomPaint(
      painter: _Luz(c),
      child: SizedBox.square(
        dimension: 32,
        child: Center(child: Icone(IconesEnvios.fecha, tamanho: 19, cor: Cores.apagado)),
      ),
    ),
  );
}

class _Luz extends CustomPainter {
  _Luz(this.c) : super(repaint: c.muda);
  final Clique c;
  @override
  void paint(Canvas canvas, Size s) {
    if (c.sobre == 0) return;
    canvas.drawCircle(
      s.center(Offset.zero),
      s.shortestSide / 2,
      Paint()..color = Color.fromRGBO(22, 24, 29, .07 * c.sobre),
    );
  }

  @override
  bool shouldRepaint(_Luz v) => v.c != c;
}

/// O círculo verde com o certo.
class CertoVerde extends StatelessWidget {
  const CertoVerde({super.key, required this.lado, required this.icone, this.sombra});
  final double lado, icone;

  /// `box-shadow`: descida, desfoque e cor.
  final (double, double, Color)? sombra;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PintorCaixa(
      raio: lado / 2,
      fundo: corVerde,
      fio: const Color(0x00000000),
      desce: sombra?.$1 ?? 0,
      desfoque: sombra?.$2 ?? 0,
      sombra: sombra?.$3 ?? const Color(0x00000000),
    ),
    child: SizedBox.square(
      dimension: lado,
      child: Center(child: Icone(IconesEnvios.certo, tamanho: icone, cor: Color(0xffffffff))),
    ),
  );
}
