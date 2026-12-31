import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregaFonte);

  testWidgets('10 mil itens: só monta o que está à vista', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre(itens: [
      for (var i = 0; i < 10000; i++)
        ItemLixeira(
          id: '$i',
          tipo: TipoLixo.arquivo,
          nome: 'Arquivo $i.txt',
          item: TipoItem.texto,
          tamanho: 1000,
          apagadoEm: hoje.subtract(Duration(minutes: i * 4)),
          somaEm: hoje.add(const Duration(days: 30)),
        ),
    ]);
    int montadas() => find.textContaining(RegExp(r'^Arquivo \d+\.txt$')).evaluate().length;
    expect(montadas(), inInclusiveRange(10, 30));

    await m.toca('Arquivo 0.txt');
    await m.tecla(LogicalKeyboardKey.end);
    await t.pump();
    expect(find.text('Arquivo 9999.txt').hitTestable(), findsOneWidget);
    expect(montadas(), lessThan(40));
    await m.tecla(LogicalKeyboardKey.arrowUp);
    expect(m.escolhidos, {'Arquivo 9998.txt'});
    await m.tecla(LogicalKeyboardKey.home);
    await t.pump();
    expect(find.text('Arquivo 0.txt').hitTestable(), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    expect(m.quadro.selecao.ids.length, 10000);
    expect(find.text('10000 itens selecionados · 10 MB'), findsOneWidget);
    s.dispose();
  });
}
