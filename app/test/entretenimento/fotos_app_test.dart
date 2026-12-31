import 'package:flutter_test/flutter_test.dart';

import 'package:meu_drive/secoes/entretenimento/secao.dart';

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

  testWidgets('fotos da estante', (t) async {
    final a = AppEnt(await lojaDeExemplo(), estante: true);
    await a.abre(t, vista: VistaEnt.estante);
    for (var i = 0; i < 30; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await passa(t, 48);
    }
    await passa(t, 1500);
    await foto(t, 'app-estante');
    a.tela.abre('dracula');
    await passa(t, 1200);
    await foto(t, 'app-estante-ficha');
    await a.fecha(t);
  }, skip: saidaDeFotos == null);
}
