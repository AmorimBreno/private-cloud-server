import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/tipo.dart';
import 'package:meu_drive/entrar/porta.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';

import '../casca/apoio.dart';

export '../casca/apoio.dart' show carregaFonte;

class Mesa {
  Mesa({this.conta = false, Duration demora = Duration.zero})
    : nucleo = NucleoFalso(conta: conta, demora: demora);
  final bool conta;
  final NucleoFalso nucleo;
  final banca = Banca();

  JanelaFalsa get janela => banca.janela;

  Widget app({bool calmo = false}) => WidgetsApp(
    color: const Color(0xffe8e9ed),
    debugShowCheckedModeBanner: false,
    textStyle: figtree(14),
    builder: (c, filho) => MediaQuery(
      data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
      child: filho!,
    ),
    pageRouteBuilder: <T>(a, monta) => PageRouteBuilder<T>(
      settings: a,
      transitionDuration: Duration.zero,
      pageBuilder: (c, _, _) => monta(c),
    ),
    home: PortaDeEntrada(
      nucleo: nucleo,
      janela: janela,
      aparelho: 'Galaxy Book3 360',
      child: Casca(controle: banca.controle, janela: janela),
    ),
  );
}

Finder campo(String rotulo) => find.descendant(
  of: find.bySemanticsLabel(rotulo),
  matching: find.byType(EditableText),
);

EditableText editavel(WidgetTester t, String rotulo) =>
    t.widget<EditableText>(campo(rotulo));

Future<void> tela(
  WidgetTester t, [
  Size tamanho = const Size(1280, 880),
]) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = tamanho;
  addTearDown(t.view.reset);
}

Future<void> escreve(WidgetTester t, String rotulo, String texto) async {
  await t.enterText(campo(rotulo), texto);
  await t.pump();
}

Future<void> toca(WidgetTester t, String rotulo) async {
  await t.tap(find.bySemanticsLabel(rotulo));
  await t.pumpAndSettle();
}

Future<void> enter(WidgetTester t) async {
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
}

Future<void> tecla(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyEvent(k);
  await t.pumpAndSettle();
}

/// Do endereço até o passo da conta.
Future<void> conecta(WidgetTester t, [String e = 'casa.exemplo.ts.net']) async {
  await escreve(t, 'Endereço do servidor', e);
  await toca(t, 'Conectar');
}
