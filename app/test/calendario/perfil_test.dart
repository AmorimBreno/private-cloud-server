import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/secoes/calendario/vista/fluxo.dart' show CartaoVivo;
import 'package:meu_drive/secoes/calendario/exemplos.dart';

import 'dart:developer';
import 'package:flutter/widgets.dart';
import 'apoio.dart';
import 'perfil.dart';

/// 5.000 eventos em dois anos e meses trocados depressa, ida e volta. O tempo
/// é de depuração (sem a otimização da versão final): serve de teto.
void main() {
  testWidgets('5.000 eventos: trocar de mês, ida e volta', (t) async {
    final p = Palco(t);
    await p.monta(
      mais: (n) async {
        final modelos = [
          for (final m in exemplosDaAgenda())
            if (m.colecao == Colecoes.notas && m.corpo!['base'] == 'agenda') m.corpo!,
        ];
        final s = Random(5);
        await n.documentos.lote([
          for (var i = 0; i < 5000; i++)
            () {
              final m = modelos[i % modelos.length], d = mais('2026-01-01', s.nextInt(730)), h = 7 + s.nextInt(13);
              return MudancaDocumento.grava(Colecoes.notas, 'carga-$i', {
                ...m,
                'titulo': '${m['titulo']} $i',
                'props': {...m['props']! as Map, 'quando': '${d}T${z2(h)}:00/${d}T${z2(h + 1)}:00'},
              });
            }(),
        ]);
      },
    );
    expect(p.loja.dia('2026-12-15').length, greaterThan(2));
    print('dia 15: ${p.loja.dia('2026-12-15').length}, mês ${p.loja.entre('2026-12-01','2026-12-31').length}');
    final quadros = <int>[]; final lista = <(int, int, int)>[]; final quantos = <int>[];
    Future<void> anda(LogicalKeyboardKey k, int vezes, int espera) async {
      for (var i = 0; i < vezes; i++) {
        await t.sendKeyEvent(k);
        for (var x = 0; x < espera; x += 16) {
          final c = Stopwatch()..start(); final q0 = Timeline.now;
          await t.pump(const Duration(milliseconds: 16));
          quadros.add(c.elapsedMicroseconds); lista.add((c.elapsedMicroseconds, q0, lista.length)); if (lista.length < 9) quantos.add(find.byType(CartaoVivo).evaluate().length);
        }
      }
    }

    void relata(String nome) {
      quadros.sort();
      String ms(double f) => (quadros[(quadros.length * f).floor().clamp(0, quadros.length - 1)] / 1000).toStringAsFixed(1);
      // ignore: avoid_print
      print('$nome: ${quadros.length} quadros, metade ${ms(.5)} ms, 95% ${ms(.95)} ms, pior ${ms(1)} ms, '
          'cartões na tela ${find.byType(CartaoVivo).evaluate().length}');
      quadros.clear();
    }

    final feitos = <String, int>{};
    debugOnRebuildDirtyWidget = (e, b) => feitos.update('${e.widget.runtimeType}${b ? '' : '*'}', (v) => v + 1, ifAbsent: () => 1);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    final cedo = p.c.d; var t0 = Timeline.now;
    Future<void> perf(String n) async { final a = t0, z = Timeline.now; await t.runAsync(() => perfil(a, z, n)); t0 = Timeline.now; }
    // cada troca atropela a anterior
    await anda(LogicalKeyboardKey.arrowRight, 12, 96);
    await anda(LogicalKeyboardKey.arrowLeft, 12, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 900);
    relata('primeira ida e volta'); feitos.clear(); lista.clear();
    expect(p.c.d, cedo);
    await anda(LogicalKeyboardKey.arrowRight, 12, 96);
    await anda(LogicalKeyboardKey.arrowLeft, 12, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 900);
    relata('segunda ida e volta'); print('FEITOS ${(feitos.entries.toList()..sort((a, b) => b.value - a.value)).take(60).map((e) => '${e.key} ${e.value}').join(' | ')}');debugOnRebuildDirtyWidget = null;{ final pi = [...lista]..sort((a, b) => b.$1 - a.$1); print('PIORES MES ${pi.take(16).map((e) => '${e.$3}:${e.$1 ~/ 1000}').join(' ')}'); final b = pi.where((e) => e.$3 % 6 != 0).first; for (final x in [pi[0], b]) { await t.runAsync(() => perfil(x.$2, x.$2 + x.$1, 'QUADRO${x.$3 % 6}')); } } await perf('MES');
    final antes = find.byType(CartaoVivo).evaluate().length;
    await anda(LogicalKeyboardKey.arrowRight, 6, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 1200);
    expect(find.byType(CartaoVivo).evaluate().length, antes, reason: 'nada sobra montado');
    quadros.clear();
    for (final k in [LogicalKeyboardKey.keyS, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyM]) {
      lista.clear(); quantos.clear(); t0 = Timeline.now; await anda(k, 1, 900); final pi = [...lista]..sort((a, b) => b.$1 - a.$1); print('PIORES $quantos ${pi.take(8).map((e) => '${e.$3}:${e.$1 ~/ 1000}').join(' ')}'); if (k == LogicalKeyboardKey.keyA) { t0 = pi.first.$2; final z = t0 + pi.first.$1; await t.runAsync(() => perfil(t0, z, 'AGENDA')); }
      relata('vista ${p.c.vista.nome}');
    }
    for (final k in [LogicalKeyboardKey.keyS, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyM]) {
      feitos.clear(); debugOnRebuildDirtyWidget = (e, b) => feitos.update('${e.widget.runtimeType}', (v) => v + 1, ifAbsent: () => 1); t0 = Timeline.now; await anda(k, 1, 16); debugOnRebuildDirtyWidget = null; if (k == LogicalKeyboardKey.keyA) { print('FEITOS ${(feitos.entries.toList()..sort((a, b) => b.value - a.value)).take(50).map((e) => '${e.key} ${e.value}').join(' | ')}'); } lista.clear(); quantos.clear(); await anda(k, 1, 900); final pi = [...lista]..sort((a, b) => b.$1 - a.$1); print('PIORES $quantos ${pi.take(8).map((e) => '${e.$3}:${e.$1 ~/ 1000}').join(' ')}'); 
      relata('vista de novo ${p.c.vista.nome}');
    }
    expect(t.takeException(), isNull);
  }, semanticsEnabled: false);
}
