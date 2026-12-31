import 'package:flutter/widgets.dart';

import '../pele.dart';

/// Os quatro tons do botão de Assistir (`.te-b`).
enum TomBotao { claro, vidro, escuro, cinza }

class BotaoTe extends StatelessWidget {
  const BotaoTe({
    super.key,
    required this.rotulo,
    required this.icone,
    required this.aoTocar,
    this.texto,
    this.tom = TomBotao.claro,
    this.traco = 2.1,
    this.marcado,
  });
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback? aoTocar;
  final String? texto;
  final TomBotao tom;
  final double traco;
  final bool? marcado;

  @override
  Widget build(BuildContext context) {
    final (fundo, sobre, tinta, alto) = switch (tom) {
      TomBotao.claro => (const Color(0xffffffff), const Color(0xffe9ebf0), Cores.tinta, 42.0),
      TomBotao.vidro => (
        const Color.fromRGBO(255, 255, 255, .17),
        const Color.fromRGBO(255, 255, 255, .28),
        const Color(0xffffffff),
        42.0,
      ),
      TomBotao.escuro => (Cores.tinta, Cores.escuroSobre, const Color(0xffffffff), 38.0),
      TomBotao.cinza => (
        const Color.fromRGBO(22, 24, 29, .06),
        const Color.fromRGBO(22, 24, 29, .11),
        Cores.tinta,
        38.0,
      ),
    };
    final t = texto;
    return Clicavel(
      rotulo: rotulo,
      aoTocar: aoTocar,
      marcado: marcado,
      construtor: (context, c) => CustomPaint(
        painter: _Fundo(c, fundo, sobre),
        child: Container(
          height: alto,
          width: t == null ? alto : null,
          padding: t == null ? null : const EdgeInsets.only(left: 14, right: 18),
          alignment: t == null ? Alignment.center : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TrocaMacia(
                chave: icone.nome,
                child: Icone(icone, tamanho: 19, traco: traco, cor: tinta, cor2: tinta),
              ),
              if (t != null) ...[
                const SizedBox(width: 8),
                Rola(t, estilo: figtree(alto == 42 ? 15 : 14, peso: 700, cor: tinta, numerosIguais: true)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Fundo extends CustomPainter {
  _Fundo(this.c, this.fundo, this.sobre) : super(repaint: c.muda);
  final Clique c;
  final Color fundo, sobre;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawRRect(
    RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2)),
    Paint()..color = mistura(fundo, sobre, c.sobre),
  );
  @override
  bool shouldRepaint(_Fundo old) => old.fundo != fundo || old.sobre != sobre || old.c != c;
}

/// O que muda de desenho aparece no lugar do outro, em 140 ms.
class TrocaMacia extends StatelessWidget {
  const TrocaMacia({super.key, required this.chave, required this.child, this.ms = 140, this.alinha = Alignment.center, this.cheia = false});
  final Object chave;
  final Widget child;
  final int ms;
  final Alignment alinha;

  /// Ocupa a largura toda: o antigo não pode passar dela.
  final bool cheia;

  @override
  Widget build(BuildContext context) => calmo(context)
      ? child
      : AnimatedSwitcher(
          duration: Duration(milliseconds: ms),
          layoutBuilder: (atual, velhos) => Stack(
            alignment: alinha,
            children: [
              for (final v in velhos) Positioned.fill(child: cheia ? Align(alignment: alinha, child: v) : OverflowBox(maxWidth: double.infinity, alignment: alinha, child: v)),
              ?atual,
            ],
          ),
          child: KeyedSubtree(key: ValueKey(chave), child: child),
        );
}
