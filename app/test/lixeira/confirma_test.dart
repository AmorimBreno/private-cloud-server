import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/confirma.dart';

import '../casca/apoio.dart' show carregaFonte;

void main() {
  setUpAll(carregaFonte);

  late FocusNode foco;
  late BuildContext pagina;

  Future<void> monta(WidgetTester t, {bool calmo = false}) async {
    foco = FocusNode();
    addTearDown(foco.dispose);
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xffe8e9ed),
        builder: (c, _) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
          child: Overlay.wrap(
            child: Builder(
              builder: (c) {
                pagina = c;
                return Focus(focusNode: foco, autofocus: true, child: const SizedBox.expand());
              },
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<bool> pergunta() => confirma(
    pagina,
    arte: const SizedBox(width: 150, height: 92),
    titulo: 'Excluir 7 itens de vez?',
    detalhe: 'Libera 322 MB. Não dá para desfazer.',
    acao: 'Excluir',
  );

  testWidgets('Esc cancela e o foco volta para onde estava', (t) async {
    await monta(t);
    expect(foco.hasPrimaryFocus, isTrue);
    bool? r;
    pergunta().then((v) => r = v);
    await t.pumpAndSettle();
    expect(foco.hasFocus, isFalse);
    expect(find.text('Excluir 7 itens de vez?'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(r, isFalse);
    expect(find.text('Excluir 7 itens de vez?'), findsNothing);
    expect(foco.hasPrimaryFocus, isTrue);
  });

  testWidgets('botões respondem e tocar fora não', (t) async {
    await monta(t);
    bool? r;
    pergunta().then((v) => r = v);
    await t.pumpAndSettle();
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(r, isNull);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(r, isFalse);
    pergunta().then((v) => r = v);
    await t.pumpAndSettle();
    await t.tap(find.text('Excluir'));
    await t.pumpAndSettle();
    expect(r, isTrue);
  });

  testWidgets('o foco fica preso entre os dois botões', (t) async {
    await monta(t);
    bool? r;
    pergunta().then((v) => r = v);
    await t.pumpAndSettle();
    // Cancelar, Excluir e de volta a Cancelar.
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(foco.hasFocus, isFalse);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(r, isFalse);
  });

  testWidgets('cresce de 90% e, com movimento reduzido, já nasce pronta', (t) async {
    await monta(t);
    double largura() {
      final botoes = t.getRect(find.text('Cancelar')), outro = t.getRect(find.text('Excluir'));
      return outro.center.dx - botoes.center.dx;
    }

    pergunta().ignore();
    await t.pump();
    final de = largura();
    await t.pumpAndSettle();
    expect(de / largura(), closeTo(.9, .001));
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();

    await monta(t, calmo: true);
    pergunta().ignore();
    await t.pump();
    final seco = largura();
    await t.pumpAndSettle();
    expect(seco, largura());
  });
}
