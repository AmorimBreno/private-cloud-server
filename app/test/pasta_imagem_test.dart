import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/movimento/transicao.dart';
import 'package:meu_drive/secoes/arte_provisoria.dart';
import 'package:meu_drive/vidro/pasta.dart';

/// Com SAIDA definida, grava a grade de pastas nos mesmos instantes da
/// referência do navegador, para comparar imagem com imagem.
void main() {
  final saida = Platform.environment['SAIDA'];

  testWidgets('pastas nos instantes da referência', (t) async {
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(1408, 820);
    addTearDown(t.view.reset);
    final pastas = pastasExemplo();
    final chave = GlobalKey();
    for (final ms in [0.0, 60.0, 120.0, 220.0, 470.0]) {
      double em(double atraso) =>
          (Transicao(duracao: 400, atraso: atraso)..vai(1, 0)).em(ms);
      final a = Abertura(em(0), em(35), em(70), em(0));
      await t.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: chave,
            child: ColoredBox(
              color: const Color(0xfff4f4f6),
              child: Stack(
                children: [
                  for (var i = 0; i < 8; i++)
                    Positioned(
                      left: 8 + (i % 4) * 173,
                      top: 16 + (i ~/ 4) * 200.890625,
                      width: 165,
                      height: 132,
                      child: CustomPaint(
                        key: ValueKey((i, ms)),
                        painter: PintorPasta(
                          pele: pastas[i].pele,
                          abertura: () => a,
                          densidade: 2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      if (saida != null) {
        await t.runAsync(() async {
          final b =
              chave.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final im = await b.toImage(pixelRatio: 2);
          final d = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$saida/app-${ms.round()}.png')
              .writeAsBytesSync(d!.buffer.asUint8List());
        });
      }
    }
    expect(CachePastas.instancia.quantas, 8);
  });

  test('transição encurta quando volta no meio, como no CSS', () {
    final x = Transicao(duracao: 400)..vai(1, 0);
    final meio = x.em(40);
    x.vai(0, 40);
    expect(x.em(40), closeTo(meio, 1e-9));
    expect(x.anda(40 + 400 * meio - 1), isTrue);
    expect(x.anda(40 + 400 * meio + 1), isFalse);
  });
}
