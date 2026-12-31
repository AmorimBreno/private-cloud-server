import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/main.dart';
import 'package:meu_drive/montagem.dart';

import 'casca/apoio.dart' show carregaFonte;

class _Janela extends ChangeNotifier implements Janela {
  @override
  bool get maximizada => false;
  @override
  void minimiza() {}
  @override
  void alterna() {}
  @override
  void fecha() {}
  @override
  void arrasta() {}
}

void main() {
  setUpAll(carregaFonte);
  testWidgets('o app abre e passa por todas as seções', (t) async {
    t.view.physicalSize = const Size(1280, 880);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = Montagem(await nucleoDeMostra());
    final c = m.controle;
    await t.pumpWidget(MeuDrive(controle: c, janela: _Janela()));
    await t.pump(const Duration(seconds: 1));
    for (final s in c.secoes.reversed) {
      c.vaiSecao(s.id);
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(c.secao, s);
    }
    expect(t.takeException(), isNull);
  });
}
