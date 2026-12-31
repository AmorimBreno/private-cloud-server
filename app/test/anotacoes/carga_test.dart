import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/secoes/anotacoes/editor/atomos.dart';
import 'package:meu_drive/secoes/anotacoes/editor/controlador.dart';
import 'package:meu_drive/secoes/anotacoes/editor/editor.dart';
import 'package:meu_drive/secoes/anotacoes/editor/fila.dart';
import 'package:meu_drive/secoes/anotacoes/lousa/lousa.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/bloco.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/editores.dart' show Saida;
import 'package:meu_drive/secoes/anotacoes/tabela/grade_tabela.dart';

import 'apoio.dart';

/// Tempos em modo de teste (JIT, com as conferências ligadas): o aplicativo
/// compilado é várias vezes mais rápido. Servem de teto e de alarme.
void main() {
  setUpAll(carregaFonte);
  late Mesa m;
  late WidgetTester t;

  Future<(double, double)> mede(String nome, int n, Future<void> Function(int i) faz) async {
    final l = <double>[];
    for (var i = 0; i < n; i++) {
      final s = Stopwatch()..start();
      await faz(i);
      l.add(s.elapsedMicroseconds / 1000);
    }
    l.sort();
    final r = (l[n ~/ 2], l[(n * .95).floor()]);
    debugPrint('MED $nome: mediana ${r.$1.toStringAsFixed(1)} ms, p95 ${r.$2.toStringAsFixed(1)} ms, pior ${l.last.toStringAsFixed(1)} ms');
    return r;
  }

  Future<Nota> abre(WidgetTester w, Doc doc) async {
    t = w;
    m = Mesa(w);
    await m.abre(exemplos: false);
    final n = m.loja.nova(titulo: 'Grande', doc: doc);
    await m.assenta(200);
    await mede('abrir', 1, (_) async {
      m.secao.abre(n.id);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
    });
    await m.assenta(1500);
    return n;
  }

  Future<void> rola(String nome, Offset em, double d, int n) async {
    await mede(nome, n, (_) async {
      await t.sendEventToBinding(PointerScrollEvent(position: em, scrollDelta: Offset(0, d)));
      await t.pump(const Duration(milliseconds: 16));
    });
  }

  testWidgets('carga: página com 5.000 blocos', (w) async {
    const frase = 'Um parágrafo comum, com acentos e o tamanho de quem escreve de verdade numa página longa.';
    await abre(w, [
      for (var i = 0; i < 5000; i++)
        i % 20 == 0
            ? {'type': 'heading', 'attrs': {'level': 2}, 'content': [{'type': 'text', 'text': 'Parte $i'}]}
            : {'type': 'paragraph', 'content': [{'type': 'text', 'text': '$i $frase'}]},
    ]);
    const c = Offset(750, 500);
    await rola('rolar', c, 120, 60);
    final e = t.state<EditorNotasState>(find.byType(EditorNotas).last);
    expect(find.byType(FilaEditor).evaluate().length, lessThan(60));
    // Pula para o meio e escreve lá.
    e.widget.rola.jumpTo(e.widget.rola.position.maxScrollExtent / 2);
    await m.assenta(400);
    await t.tapAt(c, kind: PointerDeviceKind.mouse);
    await m.assenta(300);
    expect(e.focado, isTrue);
    final b = (e.ed.ponta!).b;
    expect(b, greaterThan(1500));
    final antes = e.ed.blocos[b].r.t.length;
    final r = await mede('digitar uma letra', 60, (_) => m.digita('é'));
    expect(e.ed.blocos[b].r.t.length, antes + 60);
    expect(r.$1, lessThan(40));
    await mede('Enter', 10, (_) => m.tecla(LogicalKeyboardKey.enter));
    e.ed.seleciona(const Pos(0));
    await m.fecha();
  });

  testWidgets('carga: tabela com 10.000 linhas', (w) async {
    t = w;
    m = Mesa(w);
    await m.abre(exemplos: false);
    final tab = m.loja.novaTabela(nome: 'Grande');
    final p = m.loja.novaColuna(tab, TipoColuna.numero, nome: 'Preço'), x = m.loja.novaColuna(tab, TipoColuna.texto, nome: 'Texto');
    m.loja.novaColuna(tab, TipoColuna.caixa, nome: 'Feito');
    m.loja.apagaLinhas(tab, tab.linhas.toSet());
    final rnd = math.Random(4);
    await mede('criar 10.000 linhas', 1, (_) async {
      for (var i = 0; i < 10000; i++) {
        m.loja.novaLinha(tab, titulo: 'Linha $i', props: {p.id: rnd.nextInt(90000), x.id: 'Observação de número $i${i % 7 == 0 ? ' que passa de uma linha só e quebra' : ''}'}, onde: i);
      }
    });
    final n = m.loja.nova(titulo: 'Com tabela', doc: [
      {'type': 'base', 'attrs': {'id': tab.id}},
      {'type': 'paragraph'},
    ]);
    await m.assenta(300);
    await mede('abrir', 1, (_) async {
      m.secao.abre(n.id);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
    });
    await m.assenta(1500);
    final d = t.state<TabelaNoTextoState>(find.byType(TabelaNoTexto));
    const c = Offset(750, 600);
    await rola('rolar', c, 160, 60);
    expect(find.byType(LinhaDaTabela).evaluate().length, lessThan(40));
    await mede('ordenar', 1, (_) async {
      m.loja.mudaTabela(tab, (t) => t.ordem = Ordem(p.id, true));
      await t.pump();
    });
    await m.assenta(800);
    m.loja.esqueceNovas(tab);
    await mede('filtrar', 1, (_) async {
      m.loja.mudaTabela(tab, (t) => t.filtros = [Filtro(x.id, 'tem', 'quebra')]);
      await t.pump();
    });
    expect(d.vistas.length, 1429);
    m.loja.mudaTabela(tab, (t) => t
      ..filtros = const []
      ..ordem = null);
    await m.assenta(800);
    await mede('ir à linha 9.000', 1, (_) async {
      d.poeCelula(d.vistas[9000].id, d.colunas.first.id);
      await t.pump();
      await t.pump();
    });
    await m.assenta(300);
    expect(d.ondeCelula(d.vistas[9000].id, d.colunas.first.id), isNotNull);
    await mede('andar com a seta', 20, (_) async {
      d.passo(Saida.baixo);
      await t.pump();
    });
    await mede('mudar um valor', 10, (i) async {
      m.loja.poe(d.vistas[9000 + i], tab.coluna(p.id)!, i);
      await t.pump();
    });
    await mede('mudar a largura', 20, (i) async {
      d.mede(x.id, 200.0 + i);
      await t.pump();
    });
    d.medeu();
    await m.fecha();
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('carga: quadro com 2.000 objetos', (w) async {
    final n = await abre(w, [
      {
        'type': 'lousa',
        'attrs': {
          'itens': [
            for (var i = 0; i < 2000; i++)
              i.isEven
                  ? {'t': 'post', 'x': (i % 50) * 200, 'y': (i ~/ 50) * 180, 'w': 170, 'h': 150, 'c': 'azul', 'txt': 'Bilhete $i', 'r': 1}
                  : {'t': 'forma', 'k': i % 4 == 1 ? 'ret' : 'oval', 'x': (i % 50) * 200, 'y': (i ~/ 50) * 180, 'w': 160, 'h': 120, 'c': '#4f86de'},
          ],
        },
      },
      {'type': 'paragraph'},
    ]);
    await mede('abrir o quadro', 1, (_) async {
      await t.tap(find.byType(QuadroNaNota), kind: PointerDeviceKind.mouse);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
    });
    await m.assenta(1500);
    final q = t.state<QuadroBrancoState>(find.byType(QuadroBranco));
    expect(q.itens.length, 2000);
    final c = t.getCenter(find.byType(QuadroBranco));
    await rola('mover a tela', c, 20, 60);
    final o = q.itens.indexWhere((x) => x.t == 'post' && (x.caixa.center - q.cam.mundo(const Offset(500, 380))).distance < 200);
    final g = await t.startGesture(t.getTopLeft(find.byType(QuadroBranco)) + Offset(q.itens[o].caixa.center.dx * q.cam.z + q.cam.tx, q.itens[o].caixa.center.dy * q.cam.z + q.cam.ty), kind: PointerDeviceKind.mouse);
    final era = q.itens[o].caixa.left;
    await mede('arrastar um objeto', 40, (_) async {
      await g.moveBy(const Offset(3, 1));
      await t.pump(const Duration(milliseconds: 16));
    });
    await g.up();
    await t.pump();
    expect(q.itens[o].caixa.left, greaterThan(era));
    expect(n.doc, isNotEmpty);
    await m.fecha();
  });
}
