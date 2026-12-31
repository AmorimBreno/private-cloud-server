import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../comum/icones.dart';
import 'controle.dart';
import 'css.dart';
import 'lateral.dart';
import 'toque.dart';

/// Envios, Lixeira e Ajustes, acima do cartão do servidor. Com a barra
/// recolhida ficam um embaixo do outro.
class Acessos extends StatelessWidget {
  const Acessos({
    super.key,
    required this.controle,
    required this.aberto,
    required this.aoAbrir,
  });
  final ControleCasca controle;

  /// O painel de Envios está à vista.
  final bool aberto;
  final VoidCallback aoAbrir;

  static bool temAlgum(ControleCasca c) =>
      c.envios != null || c.extras.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final c = controle;
    final botoes = [
      if (c.envios case final e?)
        _Botao(
          rotulo: e.rotulo,
          icone: e.icone,
          selo: e.selo,
          aberto: aberto,
          aoTocar: aoAbrir,
        ),
      for (final s in c.extras)
        _Botao(
          rotulo: s.nome,
          icone: s.icone,
          marcado: s == c.secao,
          aoPousar: () => c.prepara(s),
          aoTocar: () => c.tocaItem(s),
        ),
    ];
    final n = botoes.length;
    final lado = Recolhe.de(context).largura;
    return LayoutBuilder(
      builder: (_, cx) => AnimatedBuilder(
        animation: lado,
        builder: (_, _) {
          final v = lado.value.clamp(0.0, 1.0);
          // De lado a lado (vão 4) para um por linha.
          final largo = (cx.maxWidth - 4 * (n - 1)) / n;
          return SizedBox(
            height: mistura(40, 40.0 * n + 4 * (n - 1), v),
            child: Stack(
              children: [
                for (final (i, b) in botoes.indexed)
                  Positioned(
                    left: mistura(i * (largo + 4), 0, v),
                    top: mistura(0, i * 44, v),
                    width: mistura(largo, cx.maxWidth, v),
                    height: 40,
                    child: b,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Botao extends StatelessWidget {
  const _Botao({
    required this.rotulo,
    required this.icone,
    required this.aoTocar,
    this.aoPousar,
    this.marcado,
    this.aberto,
    this.selo,
  });
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback aoTocar;
  final VoidCallback? aoPousar;
  final bool? marcado, aberto;
  final ValueListenable<bool>? selo;

  @override
  Widget build(BuildContext context) {
    final m = marcado ?? false;
    return BotaoCasca(
      rotulo: rotulo,
      dica: true,
      marcado: marcado,
      aberto: aberto,
      sobre: m ? const Color(0x00000000) : const Color.fromRGBO(255, 255, 255, .34),
      msSobre: 200,
      afunda: 1,
      aoPousar: aoPousar,
      aoTocar: aoTocar,
      filho: (_, _) => CustomPaint(
        painter: m
            ? const PintorCaixa(raio: 12, fundo: Color.fromRGBO(255, 255, 255, .72))
            : null,
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icone(icone, tamanho: 22),
                if (selo case final s?)
                  Positioned(
                    right: -5,
                    top: -2,
                    child: ValueListenableBuilder(
                      valueListenable: s,
                      builder: (_, v, _) => AnimatedOpacity(
                        opacity: v ? 1 : 0,
                        duration: Duration(milliseconds: semMovimento(context) ? 0 : 300),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xff2f63c6),
                            boxShadow: [
                              BoxShadow(color: Color(0xfff1f2f6), spreadRadius: 2),
                            ],
                          ),
                          child: SizedBox.square(dimension: 8),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
