import 'package:flutter/widgets.dart';

import 'css.dart';
import 'lateral.dart';
import 'menu.dart';
import 'topo.dart';
import 'toque.dart';
import 'troca.dart';

/// O botão Novo. Pequeno na linha de comandos, grande na barra lateral; na
/// troca de seção ele vai de um lugar ao outro.
class BotaoNovo extends StatelessWidget {
  const BotaoNovo({
    super.key,
    required this.alta,
    required this.troca,
    required this.tempo,
    required this.menu,
  });
  final bool alta;
  final Troca? troca;
  final LinhaTempo tempo;
  final ControleMenu menu;

  static final double largura = larguraNovoPequeno();
  static Rect get pequeno => Rect.fromLTWH(12, 104, largura, 28);
  static Rect grande(double lado) =>
      Rect.fromLTWH(12, Medidas.alto, larguraLado(lado) - 24, 44);

  void _abre(BuildContext context) {
    final r = context.findRenderObject()! as RenderBox;
    menu.alterna('novo', r.localToGlobal(Offset.zero) & r.size);
  }

  @override
  Widget build(BuildContext context) {
    final lado = Recolhe.de(context).largura;
    return ListenableBuilder(
      listenable: menu,
      builder: (context, _) {
        final aberto = menu.abertoEm('novo');
        return AnimatedBuilder(
          animation: Listenable.merge([tempo, lado]),
          builder: (context, _) {
            final g = grande(lado.value);
            final t = tempo.value;
            final jeito = tempo.anda ? troca?.jeito : null;
            if (alta) {
              if (jeito != Jeito.sobe) return _grande(g, 1, 1, aberto);
              const c = Cubic(.3, 0, .3, 1);
              final p = trecho(t, 500);
              final caixa = c.transform(p) >= .5 ? 1.0 : 0.0;
              final baixo = pequeno.shift(const Offset(0, 7));
              if (p < .26) {
                final u = c.transform(p / .26);
                return _grande(
                  Rect.lerp(pequeno, baixo, u)!,
                  .3 / .72 * u,
                  caixa,
                  aberto,
                );
              }
              final u = const Cubic(.6, 0, .2, 1).transform((p - .26) / .74);
              return _grande(
                Rect.lerp(baixo, g, u)!,
                mistura(.3 / .72, 1, u),
                caixa,
                aberto,
              );
            }
            if (jeito != Jeito.desce) return _pequeno(1, aberto);
            // O design mede o destino com a linha ainda 8 px acima do lugar.
            final fim = pequeno.shift(const Offset(0, -8));
            final p = trecho(t, 480, curva: const Cubic(.65, 0, .25, 1));
            final u = (p / .97).clamp(0.0, 1.0);
            return Stack(
              children: [
                _pequeno(
                  ((trecho(t, 470) - .96) / .04).clamp(0.0, 1.0),
                  aberto,
                ),
                IgnorePointer(
                  child: ExcludeFocus(
                    child: ExcludeSemantics(
                      child: _grande(
                        Rect.lerp(g, fim, u)!,
                        1 - u,
                        u < .5 ? 1 : 0,
                        false,
                        letra: mistura(15, 13, u),
                        opacidade: 1 - ((p - .97) / .03).clamp(0.0, 1.0),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _pequeno(double opacidade, bool aberto) => Stack(
    children: [
      Positioned.fromRect(
        rect: pequeno,
        child: Opacity(
          opacity: opacidade,
          child: TapRegion(
            groupId: ControleMenu,
            child: Builder(
              builder: (context) => BotaoCasca(
                rotulo: 'Novo',
                raio: 14,
                aberto: aberto,
                aoTocar: () => _abre(context),
                filho: (_, _) => Padding(
                  padding: const EdgeInsets.only(left: 9),
                  child: Row(
                    spacing: 6,
                    children: [
                      MaisGira(aberto: aberto, tamanho: 17),
                      const Flexible(
                        child: Linha('Novo', tamanho: 13, peso: 700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _grande(
    Rect r,
    double fundo,
    double caixa,
    bool aberto, {
    double letra = 15,
    double opacidade = 1,
  }) => Stack(
    children: [
      Positioned.fromRect(
        rect: r,
        child: Opacity(
          opacity: opacidade,
          child: TapRegion(
            groupId: ControleMenu,
            child: Builder(
              builder: (context) => BotaoCasca(
                rotulo: 'Novo',
                raio: 14,
                repouso: Color.fromRGBO(255, 255, 255, .72 * fundo),
                sobre: Color.fromRGBO(255, 255, 255, .95 * fundo),
                afunda: .97,
                aberto: aberto,
                aoTocar: () => _abre(context),
                caixa: (c) => PintorCaixa(
                  raio: 14,
                  fundo: c,
                  fio: Color.fromRGBO(255, 255, 255, caixa),
                  sombra: Color.fromRGBO(30, 34, 50, .1 * caixa),
                ),
                filho: (context, _) => _MioloGrande(aberto, letra),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _MioloGrande extends StatelessWidget {
  const _MioloGrande(this.aberto, this.letra);
  final bool aberto;
  final double letra;
  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return ClipRect(
      child: AnimatedBuilder(
        animation: r.largura,
        child: FadeListenable(
          opacidade: r.rotulos,
          child: Linha('Novo', tamanho: letra, peso: 700),
        ),
        builder: (_, nome) {
          final p = r.largura.value;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              MaisGira(aberto: aberto, tamanho: 19),
              SizedBox(width: 8 * (1 - p)),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 160 * (1 - p)),
                  child: nome,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
