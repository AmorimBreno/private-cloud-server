import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

/// Com SAIDA definida, grava a moldura nos mesmos estados e instantes das fotos
/// do design, para comparar imagem com imagem.
void main() {
  final saida = Platform.environment['SAIDA'];
  setUpAll(carregaFonte);

  final roteiro = <String, (List<String>, List<int>)>{
    'repouso': ([], [0]),
    'recolher': (['Recolher barra lateral'], [180, 700]),
    'novo': (['Novo'], [90, 900]),
    'servidor': (['Notebook de casa: conectado, 246 de 512 GB usados'], [900]),
    'sobe': (['Anotações'], [100, 190, 300, 420, 900]),
    'desce': (['Anotações', 'Arquivos'], [150, 300]),
    'simples': (['Anotações', 'Calendário'], [60, 120]),
    'filtros': (['Entretenimento'], [900]),
    'trilha': (['Faculdade'], [100, 160, 220, 900]),
  };

  for (final MapEntry(key: nome, value: (toques, instantes))
      in roteiro.entries) {
    testWidgets('fotos de $nome', (t) async {
      final s = t.ensureSemantics();
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(2560, 1760);
      addTearDown(t.view.reset);
      final chave = GlobalKey();
      final b = Banca();
      await t.pumpWidget(RepaintBoundary(key: chave, child: b.app()));
      await t.pumpAndSettle();
      for (final (i, x) in toques.indexed) {
        await t.tap(find.bySemanticsLabel(x).first);
        if (i < toques.length - 1) await t.pumpAndSettle();
      }
      await t.pump();
      var agora = 0;
      for (final ms in instantes) {
        while (agora < ms) {
          await t.pump(const Duration(milliseconds: 10));
          agora += 10;
        }
        expect(t.takeException(), isNull);
        if (saida == null) continue;
        await t.runAsync(() async {
          final r =
              chave.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final im = await r.toImage(pixelRatio: 2);
          final d = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$saida/app-$nome-$ms.png')
              .writeAsBytesSync(d!.buffer.asUint8List());
        });
      }
      await t.pumpAndSettle();
      s.dispose();
    });
  }
}
