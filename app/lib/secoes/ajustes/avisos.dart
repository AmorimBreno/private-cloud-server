import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../comum/icones_pe.dart';
import '../../dados/ajustes.dart';
import 'pecas.dart';

class TelaAvisos extends StatelessWidget {
  const TelaAvisos(this.ajustes, {super.key});
  final Ajustes ajustes;

  static const _tipos = [
    (TipoAviso.eventos, 'Eventos e lembretes', Icones.evento),
    (TipoAviso.lancamentos, 'Lançamentos', Icones.serie),
    (TipoAviso.envios, 'Envios terminados', IconesPe.envios),
    (TipoAviso.atualizacoes, 'Atualizações', IconesPe.atualizacao),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ajustes,
    builder: (_, _) => PaginaAjustes(
      titulo: 'Avisos',
      filhos: [
        Cartao(
          filhos: [
            for (final (t, nome, icone) in _tipos)
              LinhaLiga(
                icone: icone,
                rotulo: nome,
                ligado: ajustes.avisa(t),
                aoMudar: (v) => ajustes.poeAviso(t, v),
                ultima: t == TipoAviso.values.last,
              ),
          ],
        ),
        Cartao(
          filhos: [
            LinhaLiga(
              desenho: const Icone(_relogio, tamanho: 24, cor: Cores.apagado),
              rotulo: 'Silêncio',
              sub: '22h às 7h',
              ligado: ajustes.silencio,
              aoMudar: (v) => ajustes.silencio = v,
              ultima: true,
            ),
          ],
        ),
      ],
    ),
  );
}

const _relogio = DadoIcone(
  nome: 'silêncio',
  largura: 24,
  altura: 24,
  espessura: 1.8,
  formas: [
    Forma('M4 12A8 8 0 1 0 20 12A8 8 0 1 0 4 12Z', tracado: Pintura(Papel.atual)),
    Forma('M12 7.5V12l3 2', tracado: Pintura(Papel.atual)),
  ],
);
