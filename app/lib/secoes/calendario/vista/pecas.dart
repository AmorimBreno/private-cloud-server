import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';

/// Botão redondo só com o ícone; o fundo aparece com o ponteiro.
class BotaoRedondo extends StatelessWidget {
  const BotaoRedondo(
    this.rotulo,
    this.icone,
    this.aoTocar, {
    super.key,
    this.casa = 36,
    this.tamanho = 20,
    this.fundo = 0,
    this.cor = tintaForte,
    this.dica = true,
    this.foco,
  });
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback aoTocar;
  final double casa, tamanho, fundo;
  final Color cor;
  final bool dica;
  final FocusNode? foco;

  @override
  Widget build(BuildContext context) {
    final f = Clicavel(
      rotulo: rotulo,
      aoTocar: aoTocar,
      focusNode: foco,
      construtor: (_, q) => CustomPaint(
        painter: Pinta(
          (c, z) => c.drawCircle(
            z.center(Offset.zero),
            z.width / 2,
            Paint()..color = Color.fromRGBO(22, 24, 29, fundo + (fundo > 0 ? .055 : .07) * q.sobre),
          ),
          fundo,
          repaint: q.muda,
        ),
        child: SizedBox.square(dimension: casa, child: Center(child: Icone(icone, tamanho: tamanho, cor: cor))),
      ),
    );
    return dica ? Dica(rotulo, child: f) : f;
  }
}

/// Botão com texto e cantos redondos.
class BotaoTexto extends StatelessWidget {
  const BotaoTexto(
    this.texto,
    this.aoTocar, {
    super.key,
    this.rotulo,
    this.icone,
    this.altura = 34,
    this.escuro = false,
    this.fundo = 0,
    this.cor,
    this.lado = 13,
  });
  final String texto;
  final String? rotulo;
  final DadoIcone? icone;
  final VoidCallback? aoTocar;
  final double altura, fundo, lado;
  final bool escuro;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final tinta = cor ?? (escuro ? branco : tintaForte);
    return Clicavel(
      rotulo: rotulo ?? texto,
      aoTocar: aoTocar,
      construtor: (_, q) => Opacity(
        opacity: aoTocar == null ? .4 : 1,
        child: CustomPaint(
          painter: Pinta(
            (c, z) => c.drawRRect(
              RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(99)),
              Paint()
                ..color = escuro
                    ? Color.lerp(tintaForte, const Color(0xff2a2d36), q.sobre)!
                    : Color.fromRGBO(22, 24, 29, fundo + .06 * q.sobre),
            ),
            (escuro, fundo),
            repaint: q.muda,
          ),
          child: SizedBox(
            height: altura,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: lado),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 7,
                children: [
                  if (icone != null) Icone(icone!, tamanho: 17, cor: tinta),
                  if (texto.isNotEmpty) Txt(texto, 14, linha: 20, peso: 600, cor: tinta, linhas: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
