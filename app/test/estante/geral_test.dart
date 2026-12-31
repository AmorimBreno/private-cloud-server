import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/cena/geral.dart';

import 'apoio.dart';

EstanteGeral _nova(double w, double h) => EstanteGeral(
  w: w,
  h: h,
  obras: obrasDeExemplo(),
  arrumacao: arrumacaoDeExemplo,
  loja: const LojaDosEnfeites(),
);

/// Anda até parar. Devolve quantos quadros levou.
int _assenta(EstanteGeral e, [double ms = 16]) {
  for (var n = 1; n < 2000; n++) {
    if (!e.passo(ms)) return n;
  }
  fail('a estante não para');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ref = json('test/estante/dados/arrumacao.json');
  for (final MapEntry(key: nome, value: r) in ref.entries) {
    test('arrumação igual à do design em $nome', () {
      final m = r['med'] as Map;
      double n(String k) => (m[k] as num).toDouble();
      final e = _nova(n('LG'), n('AL'));
      expect(e.u, n('U'));
      expect(e.horizonte, n('HY'));
      expect(e.escala, closeTo(n('ESC'), 1e-9));
      expect(e.fim, closeTo(n('fim'), 1e-6));
      final p = r['P'] as List;
      expect(e.prateleiras.length, p.length);
      for (var i = 0; i < p.length; i++) {
        final a = e.prateleiras[i], b = p[i] as Map;
        final onde = '${b['sec']} ${b['k']}';
        expect(a.secao.name, b['sec'], reason: onde);
        expect(a.k, b['k'], reason: onde);
        expect(a.y, closeTo((b['Y'] as num).toDouble(), 1e-6), reason: onde);
        final its = b['its'] as List;
        expect(
          [for (final c in a.corpos) c.chave],
          [for (final t in its) t['k']],
          reason: onde,
        );
        for (var j = 0; j < its.length; j++) {
          final c = a.corpos[j], t = its[j] as Map;
          final q = '$onde ${c.chave}';
          expect(c.cx, closeTo((t['cx'] as num).toDouble(), 2e-6), reason: q);
          expect(c.xA, closeTo((t['x'] as num).toDouble(), 1e-6), reason: q);
          expect(c.deCapa, t['p'] == 'capa', reason: q);
          expect(c.altura, closeTo((t['H'] as num).toDouble(), 1e-6));
          expect(c.grossura, closeTo((t['w'] as num).toDouble(), 1e-6));
        }
      }
      final f = e.fileiras(), g = r['fil'] as Map;
      final linhas = g['linhas'] as List;
      expect(f.linhas.length, linhas.length);
      for (var i = 0; i < linhas.length; i++) {
        final a = f.linhas[i], b = linhas[i] as Map;
        expect(a.i, b['i']);
        expect(a.fim, closeTo((b['fim'] as num).toDouble(), 1e-6));
        final its = b['its'] as List;
        for (var j = 0; j < its.length; j++) {
          expect(
            a.lugares[j].vao,
            closeTo(((its[j] as List)[1] as num).toDouble(), 1e-6),
          );
        }
      }
    });
  }

  test('a rolagem anda igual à do design, quadro a quadro', () {
    final r = json('test/estante/dados/rolagem.json');
    final e = _nova(1047, 823)..entra();
    _assenta(e);
    final ks = (r['ks'] as List).cast<String>();
    final passos = r['passos'] as List, q = r['q'] as List;
    var pior = 0.0, piorCorpo = 0.0;
    var qual = '';
    for (var i = 0; i < passos.length; i++) {
      final [d as num, ms as num] = passos[i] as List;
      if (d != 0) e.rola(d.toDouble());
      e.passo(ms.toDouble());
      final g = [for (final x in q[i]['g'] as List) (x as num).toDouble()];
      final meu = e.sonda();
      for (var j = 0; j < g.length; j++) {
        final dif = (meu[j] - g[j]).abs() / (1 + g[j].abs());
        if (dif > pior) {
          pior = dif;
          qual = 'quadro $i, medida $j: ${meu[j]} e ${g[j]}';
        }
      }
      final cs = q[i]['c'] as List;
      for (var j = 0; j < ks.length; j++) {
        final c = e.sondaCorpo(ks[j]), l = cs[j] as List?;
        expect(c == null, l == null, reason: 'quadro $i ${ks[j]}');
        if (l == null) continue;
        for (final k in const [0, 1, 5, 6, 7]) {
          final dif = (c![k] - (l[k] as num)).abs() / (1 + (l[k] as num).abs());
          if (dif > piorCorpo) {
            piorCorpo = dif;
            qual = 'quadro $i ${ks[j]} $k: ${c[k]} e ${l[k]}';
          }
        }
      }
    }
    printOnFailure(qual);
    // ignore: avoid_print
    print('pior: geral $pior, corpo $piorCorpo ($qual)');
    expect(pior, lessThan(1e-4));
    expect(piorCorpo, lessThan(1e-3));
  });
}
