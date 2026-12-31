import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/secoes/calendario/vista/fluxo.dart' show CartaoVivo;
import 'package:meu_drive/secoes/calendario/exemplos.dart';

import 'dart:developer';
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
    final quadros = <int>[];
    Future<void> anda(LogicalKeyboardKey k, int vezes, int espera) async {
      for (var i = 0; i < vezes; i++) {
        await t.sendKeyEvent(k);
        for (var x = 0; x < espera; x += 16) {
          final c = Stopwatch()..start();
          await t.pump(const Duration(milliseconds: 16));
          quadros.add(c.elapsedMicroseconds);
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

    final cedo = p.c.d; var t0 = Timeline.now;
    Future<void> perf(String n) async { final a = t0, z = Timeline.now; await t.runAsync(() => perfil(a, z, n)); t0 = Timeline.now; }
    // cada troca atropela a anterior
    await anda(LogicalKeyboardKey.arrowRight, 12, 96);
    await anda(LogicalKeyboardKey.arrowLeft, 12, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 900);
    relata('primeira ida e volta');
    expect(p.c.d, cedo);
    await anda(LogicalKeyboardKey.arrowRight, 12, 96);
    await anda(LogicalKeyboardKey.arrowLeft, 12, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 900);
    relata('segunda ida e volta'); await perf('MES');
    final antes = find.byType(CartaoVivo).evaluate().length;
    await anda(LogicalKeyboardKey.arrowRight, 6, 96);
    await anda(LogicalKeyboardKey.keyT, 1, 1200);
    expect(find.byType(CartaoVivo).evaluate().length, antes, reason: 'nada sobra montado');
    quadros.clear();
    for (final k in [LogicalKeyboardKey.keyS, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyM]) {
      t0 = Timeline.now; await anda(k, 1, 900); if (k == LogicalKeyboardKey.keyA) await perf('AGENDA');
      relata('vista ${p.c.vista.nome}');
    }
    expect(t.takeException(), isNull);
  });
}
