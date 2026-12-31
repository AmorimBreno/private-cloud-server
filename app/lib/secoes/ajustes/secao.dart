import 'package:flutter/widgets.dart';

import '../../casca/casca.dart';
import '../../comum/icones.dart';
import '../../comum/icones_pe.dart';
import '../../dados/ajustes.dart';
import '../../dados/atualizacao.dart';
import '../../dados/sistema.dart';
import '../../nucleo/nucleo.dart';
import 'aparelhos.dart';
import 'atualizacao.dart';
import 'avisos.dart';
import 'geral.dart';
import 'neste_pc.dart';
import 'servidor.dart';

enum Subtela {
  geral('Geral', IconesPe.geral),
  nestePc('Neste PC', IconesPe.nestePc),
  avisos('Avisos', IconesPe.avisos),
  aparelhos('Aparelhos', IconesPe.aparelhos),
  atualizacao('Atualização', IconesPe.atualizacao),
  servidor('Servidor', IconesPe.servidor);

  const Subtela(this.nome, this.icone);
  final String nome;
  final DadoIcone icone;
}

/// Os Ajustes: uma lista ao lado e uma tela por assunto. Cada aba lembra a sua.
class SecaoAjustes extends Secao {
  SecaoAjustes(this.nucleo, {required this.ajustes, required this.atualizacao, required this.servidor, this.abertura});
  final Nucleo nucleo;
  final Ajustes ajustes;
  final LojaAtualizacao atualizacao;
  final FonteServidor servidor;

  /// Nula onde não dá para abrir junto com o sistema: a opção não aparece.
  final AberturaComSistema? abertura;

  final _telas = PorAba<ValueNotifier<Subtela>>((_) => ValueNotifier(Subtela.geral), (v) => v.dispose());

  @override
  String get id => 'ajustes';
  @override
  String get nome => 'Ajustes';
  @override
  DadoIcone get icone => IconesPe.ajustes;

  Subtela tela(Aba a) => _telas.de(a).value;

  /// Mostra [t] na aba à vista.
  void mostra(Subtela t) {
    _telas.de(moldura.aba).value = t;
    notifyListeners();
  }

  @override
  Widget lateral(BuildContext context) => ListaLateral(
    ativo: tela(moldura.aba),
    grupos: [
      [
        for (final t in Subtela.values) ItemLista(id: t, nome: t.nome, icone: t.icone, aoTocar: () => mostra(t)),
      ],
    ],
  );

  @override
  Widget pagina(BuildContext context, Aba aba) => ValueListenableBuilder(
    valueListenable: _telas.de(aba),
    builder: (_, t, _) => switch (t) {
      Subtela.geral => TelaGeral(ajustes: ajustes, abertura: abertura, secoes: moldura.secoes),
      Subtela.nestePc => TelaNestePc(nucleo.cache),
      Subtela.avisos => TelaAvisos(ajustes),
      Subtela.aparelhos => TelaAparelhos(nucleo.aparelhos),
      Subtela.atualizacao => TelaAtualizacao(atualizacao),
      Subtela.servidor => TelaServidor(nucleo, servidor),
    },
  );

  @override
  void fechouAba(Aba aba) => _telas.fecha(aba);

  @override
  void dispose() {
    _telas.solta();
    super.dispose();
  }
}
