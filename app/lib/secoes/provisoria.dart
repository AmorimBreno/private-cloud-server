import 'package:flutter/widgets.dart';

import '../casca/casca.dart';
import '../comum/icones.dart';
import 'arte_provisoria.dart';
import 'item_pasta.dart';

/// Ocupa o lugar de uma seção que ainda não entrou no app.
class Provisoria extends Secao {
  Provisoria(this.id, this.nome, this.icone, {this.alta = true});
  @override
  final String id;
  @override
  final String nome;
  @override
  final DadoIcone icone;
  @override
  final bool alta;

  static List<Provisoria> get todas => [
    Provisoria('arquivos', 'Arquivos', Icones.pasta, alta: false),
    Provisoria('anotacoes', 'Anotações', Icones.nota),
    Provisoria('entretenimento', 'Entretenimento', Icones.serie),
    Provisoria('calendario', 'Calendário', Icones.evento),
  ];

  @override
  Widget pagina(BuildContext context, Aba aba) {
    final pastas = pastasExemplo();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(20),
          sliver: SliverGrid.builder(
            gridDelegate: const GradeAuto(),
            itemCount: 500,
            itemBuilder: (_, i) {
              final p = pastas[i % pastas.length];
              return ItemPasta(nome: p.nome, itens: p.itens, pele: p.pele);
            },
          ),
        ),
      ],
    );
  }
}
