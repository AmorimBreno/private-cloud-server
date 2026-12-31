import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/controle.dart';
import 'package:meu_drive/casca/trilha.dart';

import 'apoio.dart';

/// O caminho cuspindo e engolindo nomes. Com SAIDA, grava os mesmos instantes
/// do código original.
void main() {
  final saida = Platform.environment['SAIDA'];
  setUpAll(carregaFonte);
  testWidgets('caminho vai, aprofunda e volta', (t) async {
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(960, 152);
    addTearDown(t.view.reset);
    final chave = GlobalKey();
    Future<void> poe(List<String> l) => t.pumpWidget(
      WidgetsApp(
        color: const Color(0xffffffff),
        debugShowCheckedModeBanner: false,
        builder: (_, _) => RepaintBoundary(
          key: chave,
          child: ColoredBox(
            color: const Color(0xfff4f4f6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(40, 20, 40, 20),
              child: Trilha(
                serie: 1,
                caminho: [for (final n in l) Passo(n, n)],
                aoTocar: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await poe([]);
    for (final (nome, l, instantes) in const [
      ('vai', ['Faculdade'], [100, 160, 200, 260, 1500]),
      ('mais', ['Faculdade', 'Ciência de Dados'], [180, 1500]),
      ('volta', ['Faculdade'], [80, 170, 230, 1500]),
    ]) {
      await poe(l);
      await t.pump();
      var agora = 0;
      for (final ms in instantes) {
        for (; agora < ms; agora += 10) {
          await t.pump(const Duration(milliseconds: 10));
        }
        if (saida == null) continue;
        await t.runAsync(() async {
          final r =
              chave.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final im = await r.toImage(pixelRatio: 2);
          final d = await im.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$saida/tapp-$nome-$ms.png',
          ).writeAsBytesSync(d!.buffer.asUint8List());
        });
      }
      await t.pumpAndSettle();
      expect(t.hasRunningAnimations, isFalse);
    }
  });
}
