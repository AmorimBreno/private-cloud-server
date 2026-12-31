
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

/// Com `SAIDA_FOTOS` grava as telas, para comparar com o design; sem ela, só
/// prova que cada vista monta, em várias larguras, sem estourar.
void main() {
  for (final w in [900.0, 1280.0, 1920.0]) {
    testWidgets('as quatro vistas a ${w.toInt()} px', (t) async {
      final p = Palco(t);
      await p.monta(tela: Size(w, w == 1920 ? 1080 : 880));
      for (final (k, v) in [
        (LogicalKeyboardKey.keyM, Vista.mes),
        (LogicalKeyboardKey.keyS, Vista.semana),
        (LogicalKeyboardKey.keyD, Vista.dia),
        (LogicalKeyboardKey.keyA, Vista.agenda),
      ]) {
        await p.tecla(k, espera: 1500);
        expect(p.c.vista, v);
        final e = t.takeException();
        await p.foto('${v.name}-${w.toInt()}');
        expect(e, isNull, reason: v.nome);
      }
    });
  }
}
