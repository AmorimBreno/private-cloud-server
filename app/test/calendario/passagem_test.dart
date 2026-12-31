import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

/// Instantes da troca de vista, para pôr ao lado dos do design (só com
/// `SAIDA_FOTOS`).
void main() {
  testWidgets('troca de vista em 96, 192 e 336 ms', (t) async {
    final p = Palco(t);
    await p.monta();
    const teclas = {
      Vista.mes: LogicalKeyboardKey.keyM,
      Vista.semana: LogicalKeyboardKey.keyS,
      Vista.dia: LogicalKeyboardKey.keyD,
      Vista.agenda: LogicalKeyboardKey.keyA,
    };
    for (final (de, v) in [
      (Vista.mes, Vista.semana),
      (Vista.semana, Vista.dia),
      (Vista.dia, Vista.agenda),
      (Vista.agenda, Vista.dia),
      (Vista.dia, Vista.mes),
    ]) {
      await t.sendKeyEvent(teclas[v]!);
      var ms = 0.0;
      for (final x in [96.0, 192.0, 336.0]) {
        await p.passa(x - ms);
        ms = x;
        await p.foto('a-${de.name}-${v.name}-${x.round()}');
      }
      await p.passa(1600);
      expect(p.c.vista, v);
    }
    expect(t.takeException(), isNull);
  });
}
