import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'generos.dart';

/// Os gêneros de Descobrir, com um fundo escuro só, que corre até o escolhido.
class TiraGeneros extends StatelessWidget {
  const TiraGeneros({super.key, required this.generos, required this.escolhido, required this.largura, required this.aoEscolher});
  final List<Genero> generos;
  final String escolhido;
  final double largura;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final estilo = figtree(13, peso: 600, altura: 1.2);
    double texto(String t) {
      final p = TextPainter(
        text: TextSpan(text: t, style: estilo),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    // flex: 1 0 auto, entre 86 e 132
    final base = [for (final g in generos) math.max(86.0, texto(g.nome) + 20)];
    final livre = largura - 56 - 6 * (base.length - 1) - base.fold(0.0, (a, b) => a + b);
    final sobra = math.max(0, livre) / math.max(1, base.length);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Gêneros',
          child: Pilula(
            ativo: escolhido,
            cor: Cores.tinta,
            raio: 18,
            child: Flip<(Genero, double)>(
              itens: [for (final (i, g) in generos.indexed) (g, math.min(132, base[i] + sobra))],
              id: (g) => g.$1.id,
              sobe: 0,
              cadeia: 0,
              item: (_, g) => PilulaAlvo(
                id: g.$1.id,
                child: _Genero(g.$1, g.$2, g.$1.id == escolhido, () => aoEscolher(g.$1.id)),
              ),
              monta: (_, filhos) => Row(spacing: 6, children: filhos),
            ),
          ),
        ),
      ),
    );
  }
}

class _Genero extends StatelessWidget {
  const _Genero(this.g, this.w, this.ligado, this.aoTocar);
  final Genero g;
  final double w;
  final bool ligado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: g.nome,
    escolhido: ligado,
    raio: 18,
    duracaoCor: 180,
    aoTocar: () {
      aoTocar();
      Scrollable.ensureVisible(
        context,
        duration: Duration(milliseconds: calmo(context) ? 0 : 300),
        alignment: .5,
        curve: Curves.easeInOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
    },
    construtor: (_, c) {
      final cor = ligado ? const Color(0xffffffff) : const Color(0xff454b57);
      return CustomPaint(
        painter: _Chao(c, ligado),
        child: SizedBox(
          width: w,
          height: 80,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 7,
            children: [
              Movido(
                repinta: c.muda,
                transforma: (s) => ligado
                    ? matrizCss(sx: 1.06, centro: s.center(Offset.zero))
                    : matrizCss(
                        dy: -2 * c.sobre,
                        sx: 1 + .1 * c.sobre,
                        graus: -4 * c.sobre,
                        centro: s.center(Offset.zero),
                      ),
                child: Icone(g.icone, tamanho: 28, cor: cor),
              ),
              Text(g.nome, style: figtree(13, peso: 600, altura: 1.2, cor: cor)),
            ],
          ),
        ),
      );
    },
  );
}

class _Chao extends CustomPainter {
  _Chao(this.c, this.ligado) : super(repaint: c.muda);
  final Clique c;
  final bool ligado;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawRRect(
    RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18)),
    Paint()..color = Color.fromRGBO(22, 24, 29, ligado ? .045 : .045 + .045 * c.sobre),
  );
  @override
  bool shouldRepaint(_Chao old) => old.ligado != ligado || old.c != c;
}
