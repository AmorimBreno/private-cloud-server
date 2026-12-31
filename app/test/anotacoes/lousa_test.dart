import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/secoes/anotacoes/editor/atomos.dart';
import 'package:meu_drive/secoes/anotacoes/editor/editor.dart';
import 'package:meu_drive/secoes/anotacoes/lousa/lousa.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregaFonte);
  late Mesa m;
  late WidgetTester t;
  QuadroBrancoState q() => t.state(find.byType(QuadroBranco));
  Offset noMundo(double x, double y) => t.getTopLeft(find.byType(QuadroBranco)) + Offset(x * q().cam.z + q().cam.tx, y * q().cam.z + q().cam.ty);
  Offset meio(int i) => noMundo(q().itens[i].caixa.center.dx, q().itens[i].caixa.center.dy);
  List salvos(String nota) => [for (final b in m.loja.nota(nota)!.doc) if (b['type'] == 'lousa') ...((b['attrs'] as Map)['itens'] as List)];

  testWidgets('quadro: abre da nota, move, cor, apaga, desfaz, zoom, volta', (w) async {
    final s = w.ensureSemantics();
    t = w;
    m = Mesa(w);
    await m.abre();
    m.secao.abre('app');
    await m.assenta(1500);
    await t.ensureVisible(find.byType(QuadroNaNota));
    await m.assenta(300);
    final eram = salvos('app').length;
    await t.tap(find.byType(QuadroNaNota), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 60));
      await m.foto('l-abre$i');
    }
    await m.assenta(1200);
    expect(q().itens.length, eram);
    final i = q().itens.indexWhere((x) => x.t == 'post'), era = q().itens[i].caixa;
    await m.arrasta(meio(i), meio(i) + const Offset(60, 40));
    expect((q().itens[i].caixa.left - era.left) * q().cam.z, closeTo(60, 1));
    expect(q().sel, i);
    await m.foto('l-sel');
    await m.tocaRotulo('Lilás', espera: 300);
    expect(q().itens[i].m['c'], 'lilas');
    await m.tecla(LogicalKeyboardKey.delete);
    expect(q().itens.length, eram - 1);
    await m.tecla(LogicalKeyboardKey.keyZ, ctrl: true);
    await m.tocaRotulo('Desfazer', espera: 200);
    await m.tocaRotulo('Desfazer', espera: 200);
    expect(q().itens[i].caixa, era);
    await m.tocaRotulo('Refazer', espera: 200);
    expect(q().itens[i].caixa, isNot(era));
    // Zoom pelos botões e pela roda, com o ponto parado.
    final z = q().cam.z;
    await m.tocaRotulo('Aumentar', espera: 900);
    expect(q().cam.z, closeTo(z * 1.25, .001));
    await m.tocaRotulo('Diminuir', espera: 900);
    final c = t.getCenter(find.byType(QuadroBranco)), mundo = q().cam.mundo(c - t.getTopLeft(find.byType(QuadroBranco)));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendEventToBinding(PointerScrollEvent(position: c, scrollDelta: const Offset(0, -40)));
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(q().cam.z, greaterThan(z * 1.3));
    expect((q().cam.mundo(c - t.getTopLeft(find.byType(QuadroBranco))) - mundo).distance, lessThan(.01));
    final ty = q().cam.ty;
    await t.sendEventToBinding(PointerScrollEvent(position: c, scrollDelta: const Offset(0, 50)));
    await t.pump();
    expect(q().cam.ty, ty - 50);
    await m.tocaRotulo('Mover a tela', espera: 200);
    final tx = q().cam.tx;
    await m.arrasta(c, c + const Offset(80, 0));
    expect(q().cam.tx, closeTo(tx + 80, .1));
    await m.tocaRotulo('Voltar para a nota', espera: 1500);
    expect(find.byType(QuadroBranco), findsNothing);
    final p = q;
    expect(p, isNotNull);
    expect((salvos('app')[i] as Map)['x'], isNot(era.left));
    // Uma ida ao quadro se desfaz de uma vez na nota.
    t.state<EditorNotasState>(find.byType(EditorNotas).last).ed.desfaz();
    await m.assenta(300);
    expect((salvos('app')[i] as Map)['x'], era.left);
    await m.fecha();
    s.dispose();
  });

  testWidgets('quadro: vazio, formas, post-it, texto, borracha, toque', (w) async {
    final s = w.ensureSemantics();
    t = w;
    m = Mesa(w);
    await m.abre(exemplos: false);
    final n = m.loja.nova(titulo: 'Novo', doc: [
      {'type': 'lousa', 'attrs': {'itens': []}},
      {'type': 'paragraph'},
    ]);
    await m.assenta(200);
    m.secao.abre(n.id);
    await m.assenta(1500);
    await t.tap(find.byType(QuadroNaNota), kind: PointerDeviceKind.mouse);
    await m.assenta(1500);
    // Vazio começa no post-it.
    final o = t.getCenter(find.byType(QuadroBranco));
    await t.tapAt(o, kind: PointerDeviceKind.mouse);
    await m.assenta(400);
    await m.digita('Olá, você');
    await m.foto('l-post');
    // Já está salvo sem fechar nada.
    await m.assenta(500);
    expect((salvos(n.id).single as Map)['txt'], 'Olá, você');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(100);
    await m.tocaRotulo('Retângulo', espera: 300);
    await m.tocaRotulo('Vermelho', espera: 100);
    await m.arrasta(o + const Offset(-350, -200), o + const Offset(-200, -100));
    expect(q().itens.last.m['k'], 'ret');
    expect(q().itens.last.m['c'], '#e0634f');
    expect(q().f, Ferramenta.sel);
    await m.tocaRotulo('Círculo', espera: 300);
    await t.tapAt(o + const Offset(200, -200), kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    expect(q().itens.last.caixa.size, const Size(160, 110));
    await m.tocaRotulo('Texto', espera: 300);
    await t.tapAt(o + const Offset(-300, 100), kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    await m.digita('Ação');
    await t.tapAt(o + const Offset(-300, 250), kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    expect(q().itens.last.txt, 'Ação');
    expect(q().itens.length, 4);
    // Texto vazio some.
    await m.tocaRotulo('Texto', espera: 300);
    await t.tapAt(o + const Offset(300, 100), kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(100);
    expect(q().itens.length, 4);
    // Clique duplo reabre o texto.
    await m.tocaRotulo('Selecionar', espera: 300);
    await t.tapAt(meio(0), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(meio(0), kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    await m.digita('Outro');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(100);
    expect(q().itens.first.txt, 'Outro');
    await m.tocaRotulo('Borracha', espera: 300);
    await m.arrasta(meio(1) - const Offset(150, 0), meio(1), passos: 6);
    expect(q().itens.length, 3);
    // Pinça com dois dedos.
    final z = q().cam.z, a = await t.startGesture(o + const Offset(-60, 200)), b = await t.startGesture(o + const Offset(60, 200));
    await a.moveBy(const Offset(-60, 0));
    await b.moveBy(const Offset(60, 0));
    await t.pump();
    expect(q().cam.z, closeTo(z * 2, .05));
    await a.up();
    await b.up();
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(1500);
    expect(find.byType(QuadroBranco), findsNothing);
    await m.fecha();
    final g = await m.nucleo.documentos.le('notas', n.id);
    expect(((((g!.corpo['doc'] as List).first as Map)['attrs'] as Map)['itens'] as List).length, 3);
    s.dispose();
  });
}
