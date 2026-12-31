import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/main.dart';
import 'package:meu_drive/secoes/provisoria.dart';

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
  testWidgets('o app abre e passa pelas quatro seções', (t) async {
    t.view.physicalSize = const Size(1280, 880);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ControleCasca(
      secoes: Provisoria.todas,
      servidor: ValueNotifier(EstadoServidor.desligado),
    );
    await t.pumpWidget(MeuDrive(controle: c, janela: _Janela()));
    await t.pump(const Duration(seconds: 1));
    for (final s in c.secoes.reversed) {
      c.vaiSecao(s.id);
      await t.pumpAndSettle();
      expect(c.secao, s);
    }
    expect(t.takeException(), isNull);
  });
}
