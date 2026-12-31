import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/secoes/entretenimento/pagina.dart';
import 'package:meu_drive/secoes/entretenimento/secao.dart';
import 'package:meu_drive/secoes/provisoria.dart';

import '../casca/apoio.dart' show JanelaFalsa;
import 'apoio.dart';

export 'apoio.dart';

/// A seção dentro da casca de verdade.
class AppEnt {
  AppEnt(this.loja, {bool estante = false, Future<String?> Function()? escolheImagem})
    : secao = SecaoEntretenimento(loja, comEstante: estante, escolheImagem: escolheImagem);
  final LojaEntretenimento loja;
  final SecaoEntretenimento secao;
  late final controle = ControleCasca(
    secoes: [Provisoria.todas.first, secao],
    servidor: ValueNotifier(EstadoServidor.desligado),
  );
  PaginaEntretenimentoState get tela => secao.tela!;

  Future<void> abre(WidgetTester t, {Size tela = const Size(1280, 880), bool calmo = false, VistaEnt vista = VistaEnt.assistir}) async {
    secao.vista = vista;
    controle.vaiSecao(secao.id);
    await monta(t, ScrollConfiguration(behavior: const RolagemDoDesign(), child: Casca(controle: controle, janela: JanelaFalsa())), tela: tela, calmo: calmo, painel: false);
    await passa(t, 900);
  }

  /// Solta tudo, para o teste acabar sem relógio pendente.
  Future<void> fecha(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 10));
    loja.dispose();
  }
}

Finder rotulo(Pattern p) => find.bySemanticsLabel(p);
