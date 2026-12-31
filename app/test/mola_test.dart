import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/movimento/mola.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dados =
      jsonDecode(File('test/dados/molas.json').readAsStringSync()) as Map;

  for (final caso in dados['casos'] as List) {
    test('mola ${caso['tipo']} em ${caso['nome']} igual ao design', () {
      Relogio.instancia.zera();
      final k = caso['k'] as List;
      final tempos = (caso['tempos'] as List).cast<num>();
      final visto = caso['visto'] as List;
      final m = Mola([
        0,
        40,
      ], rigidez: Rigidez((k[0] as num).toDouble(), (k[1] as num).toDouble()));
      m.vai([200, -10], espera: 20);
      for (var n = 0; n < visto.length; n++) {
        Relogio.instancia.avanca(tempos[n].toDouble());
        for (var d = 0; d < 2; d++) {
          expect(
            m.visto[d],
            closeTo((visto[n][d] as num).toDouble(), 1e-6),
            reason: 'quadro $n, eixo $d',
          );
        }
        if (n == 11) m.vai([-80, 90]);
      }
      expect(m.anda, isFalse);
      expect(m.x, [-80, 90]);
    });
  }

  test('mola solta igual a ENT.mola', () {
    final m = MolaSolta(210, 24, 3)..alvo = 90;
    final solta = dados['solta'] as List;
    for (var n = 0; n < solta.length; n++) {
      m.passo([16.0, 7.0, 50.0, 9.5][n % 4]);
      expect(m.x, closeTo((solta[n] as num).toDouble(), 1e-9));
    }
    expect(m.x, 90);
  });
}
