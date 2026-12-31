import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/secoes/anotacoes/cartoes.dart';
import 'package:meu_drive/secoes/anotacoes/editor/blocos.dart';
import 'package:meu_drive/secoes/anotacoes/editor/controlador.dart';
import 'package:meu_drive/secoes/anotacoes/editor/editor.dart';
import 'package:meu_drive/secoes/anotacoes/editor/rico.dart';

import 'apoio.dart';

String ve(Editor e) => [for (final b in e.blocos) '${b.t.name}${b.cita ? '>' : ''}${b.feito ? 'x' : ''}:${b.r.t}'].join('|');
Doc doc(List<String> l) => [
  for (final x in l) {'type': 'paragraph', if (x.isNotEmpty) 'content': [{'type': 'text', 'text': x}]},
];

void main() {
  setUpAll(carregaFonte);

  late Mesa m;
  EditorNotasState ed(WidgetTester t) => t.state(find.byType(EditorNotas).last);
  Offset ponto(WidgetTester t, int b, int o) => ed(t).cursorNaJanela(Pos(b, o))!.centerLeft;

  Future<Nota> abre(WidgetTester t, List<String> l) async {
    m = Mesa(t);
    await m.abre(exemplos: false);
    final n = m.loja.nova(titulo: 'Teste', doc: doc(l));
    await m.assenta(200);
    m.secao.abre(n.id);
    await m.assenta(1500);
    return n;
  }

  testWidgets('nota rápida: abre do bilhete, escreve, cor, volta, vazia some', (t) async {
    final s = t.ensureSemantics();
    m = Mesa(t);
    await m.abre();
    final n = m.loja.rapidas.first, c = find.byWidgetPredicate((w) => w is CartaoRapida && w.n.id == n.id);
    await t.tap(c, kind: PointerDeviceKind.mouse);
    await m.assenta(1200);
    expect(ed(t).focado, isTrue);
    await m.digita(' mais');
    await m.tocaRotulo('Rosa');
    expect(m.loja.nota(n.id)!.cor, 'rosa');
    await m.digita(' ainda');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(1500);
    expect(find.byType(EditorNotas), findsNothing);
    expect(textoDe((await m.nucleo.documentos.le('notas', n.id))!.corpo['doc']), endsWith(' mais ainda'));

    m.secao.acoesNovo[1].aoTocar(Rect.zero);
    await m.assenta(1200);
    final quantas = m.loja.rapidas.length;
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(800);
    expect(m.loja.rapidas.length, quantas - 1);

    await t.tap(c, kind: PointerDeviceKind.mouse);
    await m.assenta(1200);
    await m.tocaRotulo('Abrir como nota', espera: 1600);
    expect(m.loja.nota(n.id)!.rapida, isFalse);
    expect(m.secao.navega.aberta, n.id);
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });

  testWidgets('escrever, atalhos, menu "/" e desfazer', (t) async {
    final s = t.ensureSemantics();
    final n = await abre(t, ['']);
    await t.tapAt(ponto(t, 0, 0) + const Offset(30, 0), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 50));
    await m.digita('# Olá, ação\n- um\ndois\n\n/tar');
    final e = ed(t).ed;
    expect(find.text('Lista para marcar'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.digita('comprar pão');
    expect(ve(e), 'h:Olá, ação|ul:um|ul:dois|tarefa:comprar pão');
    await m.tecla(LogicalKeyboardKey.enter, ctrl: true);
    expect(ve(e), endsWith('tarefax:comprar pão'));
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    await m.assenta(300);
    expect(find.bySemanticsLabel('Negrito'), findsOneWidget);
    await m.tocaRotulo('Negrito');
    expect(e.blocos[1].r.em(0), Rico.negrito);
    expect(ed(t).focado, isTrue);
    await m.tecla(LogicalKeyboardKey.keyZ, ctrl: true);
    expect(e.blocos[1].r.em(0), 0);
    await m.tecla(LogicalKeyboardKey.keyY, ctrl: true);
    expect(e.blocos[1].r.em(0), Rico.negrito);
    // Esc fecha o menu sem sair da nota; de novo, sai.
    await m.tecla(LogicalKeyboardKey.end, ctrl: true);
    await m.digita('\n\n/');
    await m.assenta(200);
    expect(find.text('Seção grande'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.arrowDown);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(300);
    expect(find.text('Seção grande'), findsNothing);
    await m.tecla(LogicalKeyboardKey.backspace);
    await m.assenta(2500);
    final g = (await m.nucleo.documentos.le('notas', n.id))!.corpo['doc'] as List;
    expect(ve(Editor(g.cast<Map>().map((x) => x.cast<String, Object?>()).toList())), startsWith('h:Olá, ação|ul:um|ul:dois|tarefax:comprar pão'));
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });

  testWidgets('mouse: clicar, duplo, triplo, arrastar entre blocos, copiar, colar, setas', (t) async {
    await abre(t, ['primeira linha aqui', 'segunda', 'terceira linha']);
    final e = ed(t).ed;
    String? prancheta;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') prancheta = (c.arguments as Map)['text'] as String;
      if (c.method == 'Clipboard.getData') return {'text': prancheta};
      return null;
    });
    Future<void> clica(Offset p) async {
      await t.tapAt(p, kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 40));
    }

    await clica(ponto(t, 0, 4));
    expect(e.ponta, const Pos(0, 4));
    await clica(ponto(t, 0, 4));
    expect((e.ini, e.fim), (const Pos(0), const Pos(0, 8)));
    await clica(ponto(t, 0, 4));
    expect((e.ini, e.fim), (const Pos(0), const Pos(0, 19)));
    await t.pump(const Duration(seconds: 1));
    await m.arrasta(ponto(t, 0, 9), ponto(t, 2, 8));
    expect((e.ini, e.fim), (const Pos(0, 9), const Pos(2, 8)));
    await m.tecla(LogicalKeyboardKey.keyC, ctrl: true);
    expect(prancheta, 'linha aqui\nsegunda\nterceira');
    await m.tecla(LogicalKeyboardKey.end, ctrl: true);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.tecla(LogicalKeyboardKey.keyV, ctrl: true);
    await t.pump();
    expect(ve(e), endsWith('p:linha aqui|p:segunda|p:terceira'));
    await m.tecla(LogicalKeyboardKey.home, ctrl: true);
    await m.tecla(LogicalKeyboardKey.arrowDown);
    expect(e.ponta, const Pos(1));
    await m.tecla(LogicalKeyboardKey.arrowRight, ctrl: true);
    await m.tecla(LogicalKeyboardKey.arrowUp, shift: true);
    expect((e.base!.b, e.ponta!.b), (1, 0));
    await m.direito(ponto(t, 3, 2));
    await m.tocaTexto('Selecionar tudo');
    expect(e.ini, const Pos(0));
    expect(t.takeException(), isNull);
    await m.fecha();
  });

  testWidgets('blocos: +, arrastar, duplicar, apagar, imagem, divisória, tabela simples, PDF', (t) async {
    final s = t.ensureSemantics();
    await abre(t, ['um', 'dois', 'três']);
    final e = ed(t).ed;
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: Offset.zero);
    Future<void> aponta(int i) async {
      await g.moveTo(ponto(t, i, 0) + const Offset(20, 0));
      await m.assenta(200);
    }

    await aponta(0);
    await m.tocaRotulo('Inserir bloco', espera: 300);
    // O + do bloco apontado é o que está à vista; todos existem para o teclado.
    expect(ve(e), contains('p:/'));
    await m.tecla(LogicalKeyboardKey.escape);
    e.desfaz();
    e.desfaz();
    await m.assenta(500);
    expect(ve(e), 'p:um|p:dois|p:três');

    await aponta(2);
    final al = t.getCenter(m.rotulo('Mover bloco').at(2));
    await m.arrasta(al, ponto(t, 0, 0) - const Offset(40, 10));
    expect(ve(e), 'p:três|p:um|p:dois');
    await t.tapAt(t.getCenter(m.rotulo('Mover bloco').at(1)), kind: PointerDeviceKind.mouse);
    await m.assenta(400);
    await m.tocaTexto('Duplicar bloco', espera: 600);
    expect(ve(e), 'p:três|p:um|p:um|p:dois');
    await t.tapAt(t.getCenter(m.rotulo('Mover bloco').at(0)), kind: PointerDeviceKind.mouse);
    await m.assenta(400);
    await m.tocaTexto('Apagar bloco', espera: 600);
    expect(ve(e), 'p:um|p:um|p:dois');

    await t.tapAt(ponto(t, 2, 4), kind: PointerDeviceKind.mouse);
    for (final (q, nome) in [('/imag', Tb.imagem), ('/divis', Tb.risco), ('/pdf', Tb.pdf), ('/tabela simp', Tb.tabela)]) {
      await m.tecla(LogicalKeyboardKey.end, ctrl: true);
      await m.digita('\n$q');
      await m.assenta(200);
      await m.tecla(LogicalKeyboardKey.enter);
      await m.assenta(500);
      expect(e.blocos.any((b) => b.t == nome), isTrue, reason: q);
      expect(t.takeException(), isNull, reason: q);
    }
    final i = e.blocos.indexWhere((b) => b.t == Tb.tabela);
    ed(t).filas[e.blocos[i].id]!.abreAtomo();
    await m.assenta(200);
    await m.digita('Nome');
    await m.tecla(LogicalKeyboardKey.tab);
    await m.digita('Idade');
    expect(textoDe(e.blocos[i].no), 'NomeIdade');
    ed(t).foco.requestFocus();
    e.seleciona(Pos(e.blocos.indexWhere((b) => b.t == Tb.pdf)));
    await m.assenta(400);
    await m.tocaRotulo('Página inteira', espera: 600);
    expect(e.blocos.firstWhere((b) => b.t == Tb.pdf).attrs['modo'], 'paginas');
    await m.tocaRotulo('Abrir página 1', espera: 600);
    expect(find.text('Aula 3.pdf'), findsWidgets);
    expect(m.rotulo('Voltar para a nota'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(600);
    expect(m.rotulo('Voltar para a nota'), findsNothing);
    expect(t.takeException(), isNull);
    await g.removePointer();
    await m.fecha();
    s.dispose();
  });

  testWidgets('toque: cursor, palavra; tarefa; teclado compondo acento', (t) async {
    final s = t.ensureSemantics();
    await abre(t, ['olá mundo', '']);
    final e = ed(t).ed;
    await t.tapAt(ponto(t, 0, 3));
    await t.pump(const Duration(milliseconds: 400));
    expect(e.ponta, const Pos(0, 3));
    await t.longPressAt(ponto(t, 0, 6));
    await m.assenta(400);
    expect((e.ini.o, e.fim.o), (4, 9));
    await t.tapAt(ponto(t, 1, 0));
    await t.pump(const Duration(milliseconds: 400));
    t.testTextInput.updateEditingValue(const TextEditingValue(text: '\u200bcafe´', selection: TextSelection.collapsed(offset: 6), composing: TextRange(start: 1, end: 6)));
    await t.pump();
    // Compondo, as teclas são do teclado do sistema.
    await m.tecla(LogicalKeyboardKey.enter);
    expect(e.blocos.length, 2);
    t.testTextInput.updateEditingValue(const TextEditingValue(text: '\u200bcafé', selection: TextSelection.collapsed(offset: 5)));
    await t.pump();
    expect(e.blocos[1].r.t, 'café');
    // O teclado do celular apaga o começo: junta com a linha de cima.
    e.seleciona(const Pos(1));
    await t.pump();
    t.testTextInput.updateEditingValue(const TextEditingValue(text: 'café', selection: TextSelection.collapsed(offset: 0)));
    await t.pump();
    expect(ve(e), 'p:olá mundocafé');
    e.poeTipo(Tb.tarefa);
    await m.assenta(200);
    await t.tapAt(t.getTopLeft(find.byType(EditorNotas).last) + (ponto(t, 0, 0) - t.getTopLeft(find.byType(EditorNotas).last)) - const Offset(20, 0));
    await m.assenta(500);
    expect(e.blocos[0].feito, isTrue);
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });
}
