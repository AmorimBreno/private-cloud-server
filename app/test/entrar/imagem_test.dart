import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

import 'apoio.dart';

/// Os quatro estados contra as fotos aprovadas. Com SAIDA, grava o PNG.
void main() {
  final saida = Platform.environment['SAIDA'];
  setUpAll(carregaFonte);

  for (final nome in ['Main', 'EntrarConta', 'EntrarErro', 'EntrarCriar']) {
    testWidgets('foto $nome', (t) async {
      final s = t.ensureSemantics();
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(2560, 1760);
      addTearDown(t.view.reset);
      final m = Mesa()..nucleo.conta.senhaCerta = 'outra-senha';
      if (nome == 'EntrarCriar') {
        m.nucleo.conta.servidor = const SituacaoServidor(
          endereco: 'https://casa.exemplo.ts.net',
          nome: 'Notebook de casa',
          versao: '0.7.0',
          temDono: false,
        );
      }
      final chave = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: chave, child: m.app()));
      await t.pumpAndSettle();
      await escreve(t, 'Endereço do servidor', 'casa.exemplo.ts.net');
      if (nome != 'Main') {
        await toca(t, 'Conectar');
        await escreve(t, 'Usuário', 'usuario');
        if (nome == 'EntrarErro') {
          await escreve(t, 'Senha', '12345678');
          await toca(t, 'Entrar');
        }
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();

      await t.runAsync(() async {
        final r =
            chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final im = await r.toImage(pixelRatio: 2);
        if (saida != null) {
          final png = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$saida/$nome.png').writeAsBytesSync(png!.buffer.asUint8List());
        }
        final codec = await ui.instantiateImageCodec(
          File('../design/telas-aprovadas/imagens/$nome.jpg').readAsBytesSync(),
        );
        final foto = (await codec.getNextFrame()).image;
        expect((foto.width, foto.height), (im.width, im.height));
        final a = (await im.toByteData())!, b = (await foto.toByteData())!;
        var soma = 0;
        for (var i = 0; i < a.lengthInBytes; i += 4) {
          for (var c = 0; c < 3; c++) {
            soma += (a.getUint8(i + c) - b.getUint8(i + c)).abs();
          }
        }
        final media = soma / (a.lengthInBytes * 3 / 4);
        // ignore: avoid_print
        print('$nome: diferença média $media');
        expect(media, lessThan(2.5));
      });
      s.dispose();
    });
  }
}
