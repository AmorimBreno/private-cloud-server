import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app.dart';

/// Fotos da seção inteira, para comparar com o design. Só com SAIDA_FOTOS.
void main() {
  setUpAll(carregaFonte);
  testWidgets('fotos', (t) async {
    final a = AppEnt(await lojaDeExemplo());
    await a.abre(t);
    await foto(t, 'app-assistir');
    for (final id in ['frieren', 'orbita', 'dracula', 'berserk']) {
      a.tela.abre(id);
      await passa(t, 1200);
      await foto(t, 'app-f-$id');
      expect(t.takeException(), isNull);
      a.tela.fechaTudo();
      await passa(t, 700);
    }
    a.tela.lancamentos();
    await passa(t, 900);
    await foto(t, 'app-cal');
    a.tela.fechaTudo();
    await passa(t, 700);
    a.tela.adiciona();
    await passa(t, 900);
    await foto(t, 'app-add');
    await a.fecha(t);
  }, skip: saidaDeFotos == null);
}
