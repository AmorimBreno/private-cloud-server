import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';

/// O papel do quadro, que clareia enquanto abre.
class FundoDaLousa extends CustomPainter {
  FundoDaLousa(this.m) : super(repaint: m);
  final Mola m;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(Offset.zero & size, Paint()..color = Color.lerp(const Color(0xfff8f9fb), const Color(0xffffffff), m.valor.clamp(0.0, 1.0))!);
  @override
  bool shouldRepaint(FundoDaLousa old) => false;
}

class BolaDeCor extends CustomPainter {
  const BolaDeCor(this.cor, this.on);
  final Color cor;
  final bool on;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    if (on) c.drawCircle(o, r + 3.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Cores.tinta);
    c.drawCircle(o, r, Paint()..color = cor);
    if (!on) c.drawCircle(o, r - .5, Paint()..style = PaintingStyle.stroke..color = const Color(0x240a0c18));
  }

  @override
  bool shouldRepaint(BolaDeCor old) => old.cor != cor || old.on != on;
}

/// As cores descem 10 px e somem quando não há o que colorir.
class Surge extends StatefulWidget {
  const Surge({required this.sim, required this.child});
  final bool sim;
  final Widget child;
  @override
  State<Surge> createState() => _SurgeState();
}

class _SurgeState extends State<Surge> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 160), Transicao(duracao: 220, curva: const Cubic(.25, 1, .5, 1))]);

  void _vai(bool seco) {
    final p = widget.sim ? 1.0 : 0.0;
    _t
      ..vai(0, p, seco: seco)
      ..vai(1, p, seco: seco);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _vai(true);
  }

  @override
  void didUpdateWidget(Surge old) {
    super.didUpdateWidget(old);
    if (old.sim != widget.sim) _vai(calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !widget.sim,
    child: ExcludeFocus(
      excluding: !widget.sim,
      child: ExcludeSemantics(
        excluding: !widget.sim,
        child: Movido(repinta: _t, opacidade: () => _t[0], transforma: (_) => Matrix4.translationValues(0, 10 * (1 - _t[1]), 0), child: widget.child),
      ),
    ),
  );
}

/// O papel do texto aberto; o post-it novo pousa.
class Pousa extends StatefulWidget {
  const Pousa({super.key, required this.sim, required this.cor, required this.child});
  final bool sim;
  final Color? cor;
  final Widget child;
  @override
  State<Pousa> createState() => _PousaState();
}

class _PousaState extends State<Pousa> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 240, curva: const Cubic(.25, 1, .5, 1))]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _t.vai(0, 1, seco: !widget.sim || calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Movido(
    repinta: _t,
    transforma: (s) {
      final k = 1.06 - .06 * _t[0];
      return Matrix4.translationValues(s.width / 2, s.height / 2, 0)
        ..scaleByDouble(k, k, 1, 1)
        ..multiply(Matrix4.translationValues(-s.width / 2, -s.height / 2, 0));
    },
    child: widget.cor == null ? widget.child : DecoratedBox(decoration: BoxDecoration(color: widget.cor, borderRadius: BorderRadius.circular(16)), child: widget.child),
  );
}
