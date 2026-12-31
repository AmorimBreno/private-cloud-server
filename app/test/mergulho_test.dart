import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/estante.dart';

/// Compara, face por face, a conta do app com a cena gravada do design.
void main() {
  final cena = jsonDecode(File('dados/estante.json').readAsStringSync());
  final ref = jsonDecode(File('test/dados/mergulho.json').readAsStringSync());
  final v = ref['voo'] as Map<String, dynamic>;
  final pontos = Pontos(
    {
      for (final e in v['itens'] as List)
        e[0] as String: Ponto.json(e[1] as Map<String, dynamic>),
    },
    {
      for (final e in v['linhas'] as List)
        e[0] as int: PontoLinha(
          (e[1]['y'] as num).toDouble(),
          (e[1]['x0'] as num).toDouble(),
          (e[1]['x1'] as num).toDouble(),
        ),
    },
    (v['hy'] as num).toDouble(),
    (v['borda'] as num).toDouble(),
  );

  for (final q in ref['quadros'] as List) {
    final u = (q['u'] as num).toDouble();
    test('mergulho em u=${u.toStringAsFixed(2)}', () {
      final e = Estante.json(cena as Map<String, dynamic>);
      // Na gravação a rolagem rápida derrubou estes dois.
      for (final b in e.enfeites) {
        b.quebrado = ['@planta6', '@baleia10'].contains(b.chave);
      }
      expect(e.prepara(v['k'] as String, pontos), isTrue);
      e.mergulho(u, pontos);
      final meu = <int, List<List<double>>>{};
      for (final p in e.quadro()) {
        final (a, b, c) = p.face.o;
        final (d, f, g) = p.face.u;
        final (h, i, j) = p.face.v;
        final (r, s, t) = p.cor;
        meu.putIfAbsent(p.material.index, () => []).add([
          a, b, c, d, f, g, h, i, j, p.w, p.h, p.opacidade, //
          p.a0, p.a1, p.a2, p.a3, r, s, t, p.ca,
        ]);
      }
      final dele = <int, List<List<double>>>{};
      for (final l in q['q'] as List) {
        final x = (l as List).map((n) => (n as num).toDouble()).toList();
        if (x[0] == 13) continue; // número do volume vai na arte da lombada
        if (x[16] < -.5) x[16] = 0; // o reflexo tem parâmetro próprio
        if (x[12] <= .002) continue;
        dele.putIfAbsent(x[0].toInt(), () => []).add(x.sublist(1));
      }
      var pior = 0.0;
      dele.forEach((m, l) {
        final livres = [...?meu[m]?.where((x) => x[11] > .002)];
        expect(livres.length, l.length, reason: 'faces do material $m');
        for (final x in l) {
          var melhor = double.infinity, k = -1;
          for (var n = 0; n < livres.length; n++) {
            var d = 0.0;
            for (var c = 0; c < x.length; c++) {
              d = math.max(d, (x[c] - livres[n][c]).abs());
            }
            if (d < melhor) (melhor, k) = (d, n);
          }
          pior = math.max(pior, melhor);
          expect(
            melhor,
            lessThan(.02),
            reason: 'material $m: $x\n${livres[k]}',
          );
          livres.removeAt(k);
        }
      });
      // ignore: avoid_print
      print(
        'u=$u: ${dele.values.fold(0, (a, b) => a + b.length)} faces, '
        'pior diferença $pior',
      );
    });
  }
}
