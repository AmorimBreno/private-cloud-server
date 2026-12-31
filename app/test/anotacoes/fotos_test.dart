import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/secoes/anotacoes/cartoes.dart';
import 'package:meu_drive/secoes/anotacoes/editor/atomos.dart';
import 'package:meu_drive/secoes/anotacoes/navega.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/bloco.dart';

import 'apoio.dart';

/// As mesmas telas das fotos do design. Só roda com `FOTOS=pasta`.
void main() {
  if (Platform.environment['FOTOS'] == null) return;
  setUpAll(carregaFonte);

  Future<Mesa> abre(WidgetTester t, [String? nota]) async {
    final m = Mesa(t);
    await m.abre(densidade: 2);
    if (nota != null) {
      m.secao.abre(nota);
      await m.assenta(1800);
    }
    return m;
  }

  testWidgets('casa, caderno, rápida', (t) async {
    debugDisableShadows = false;
    var m = await abre(t);
    await m.foto('casa');
    final trab = m.loja.topo.firstWhere((p) => p.nome == 'Trabalho');
    m.secao.vai(Onde(Parte.pasta, trab.id));
    await m.assenta(1800);
    await m.foto('caderno');
    final s = m.loja.topo.firstWhere((p) => p.nome == 'Faculdade');
    m.secao.vai(Onde(Parte.pasta, s.id));
    await m.assenta(1800);
    await m.foto('fichario');
    m.secao.denovo();
    await m.assenta(1500);
    await t.tap(find.byType(CartaoRapida).at(1), kind: PointerDeviceKind.mouse);
    await m.assenta(1800);
    await m.foto('rapida');
    await m.fecha();
    debugDisableShadows = true;
  });

  testWidgets('páginas', (t) async {
    debugDisableShadows = false;
    final s = t.ensureSemantics();
    final m = await abre(t, 'compra');
    await m.foto('carros');
    await m.tocaRotulo('Galeria', espera: 1200);
    await m.foto('carros-galeria');
    await m.tocaRotulo('Quadro', espera: 1200);
    await m.foto('carros-quadro');
    await m.tocaRotulo('Tabela', espera: 1200);
    await m.tocaRotulo('Coluna Situação', espera: 600);
    await m.foto('carros-coluna');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    await m.tocaRotulo('Colunas', espera: 600);
    await m.foto('carros-colunas');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    await t.tapAt(const Offset(1070, 600), kind: PointerDeviceKind.mouse);
    await m.assenta(600);
    await m.foto('carros-opcao');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    t.state<TabelaNoTextoState>(find.byType(TabelaNoTexto)).abre('nxixauyr');
    await m.assenta(1800);
    await m.foto('linha');
    await t.sendEventToBinding(const PointerScrollEvent(position: Offset(700, 600), scrollDelta: Offset(0, 260)));
    await m.assenta(500);
    await m.foto('linha-rolada');
    m.secao.abre('app');
    await m.assenta(1800);
    await m.foto('ideias');
    await t.tap(find.byType(QuadroNaNota), kind: PointerDeviceKind.mouse);
    await m.assenta(1500);
    await m.foto('lousa');
    await m.fecha();
    s.dispose();
    debugDisableShadows = true;
  });
}
