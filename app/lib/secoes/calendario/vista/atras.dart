import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import 'agenda_rola.dart';
import 'controle.dart';
import 'pecas.dart';

/// O que passou sem ser feito: concluir ali mesmo, ou trazer para hoje.
class FicouParaTras extends StatelessWidget {
  const FicouParaTras(this.c, {super.key});
  final ControleCalendario c;

  @override
  Widget build(BuildContext context) {
    final l = c.loja.pendentes;
    if (l.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Txt('Ficou para trás', 14, linha: 20, peso: 600, cor: Color(0xffa8382d)),
          ),
          SoAsVistas(alto: 42, quantas: l.length, monta: (i) => _linha(l[i])),
        ],
      ),
    );
  }

  void _conclui(Evento e) {
    c.loja.conclui(e, true);
    c.avisa('“${e.titulo}” ${e.tipo == 'conta' ? 'paga' : 'feito'}', () {
      final x = c.loja.evento(e.id);
      if (x != null) c.loja.conclui(x, false);
    });
  }

  void _traz(Evento e) {
    final volta = c.volta(e);
    c.loja.move(e, Agora.hoje);
    c.avisa('Trazido para hoje', volta);
  }

  Widget _linha(Evento e) {
    final v = e.numero('valor');
    return SizedBox(
      height: 42,
      child: Row(
        children: [
          Clicavel(
            rotulo: 'Concluir ${e.titulo}',
            marcado: e.feito,
            botao: false,
            raio: 7,
            aoTocar: () => _conclui(e),
            construtor: (_, _) => const CaixaCartao(marcada: false, tamanho: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Clicavel(
              rotulo: '${e.titulo}, ${longe(e.d)}',
              raio: 13,
              escala: 1,
              aoTocar: () => c.espia(e),
              construtor: (_, _) => Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tonsCartao(e.cor).fundo, borderRadius: BorderRadius.circular(9)),
                    child: Icone(e.t.icone, tamanho: 17, cor: tonsCartao(e.cor).tinta),
                  ),
                  const SizedBox(width: 9),
                  Flexible(child: Txt(e.titulo, 15, peso: 600, linhas: 1)),
                  const SizedBox(width: 9),
                  Txt([if (v != null) reais(v), longe(e.d)].join(', '), 13.5, cor: Cores.apagado, linhas: 1),
                ],
              ),
            ),
          ),
          BotaoTexto(
            'Hoje',
            () => _traz(e),
            rotulo: 'Trazer ${e.titulo} para hoje',
            icone: Icones.trazerParaHoje,
            lado: 9,
          ),
        ],
      ),
    );
  }
}
