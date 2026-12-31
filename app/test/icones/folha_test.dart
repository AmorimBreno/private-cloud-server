import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/icones.dart';

/// Mesma folha que o navegador desenha em scratchpad/t/icones_navegador.js:
/// oito colunas, célula de 64, ícone de 40 centrado, densidade 2.
/// Com SAIDA definida, grava a folha para comparar imagem com imagem.
const _colunas = 8;
const _celula = 64.0;
const _tamanho = 40.0;

void main() {
  final saida = Platform.environment['SAIDA'];

  test('todos os ícones têm forma e caminho não vazio', () {
    expect(Icones.todos, isNotEmpty);
    for (final i in Icones.todos) {
      expect(i.formas, isNotEmpty, reason: i.nome);
      expect(i.largura, greaterThan(0), reason: i.nome);
      expect(i.altura, greaterThan(0), reason: i.nome);
    }
  });

  testWidgets('folha de ícones nos mesmos pixels do navegador', (t) async {
    final linhas = (Icones.todos.length / _colunas).ceil();
    final largura = _colunas * _celula;
    final altura = linhas * _celula;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = Size(largura, altura) * 2;
    addTearDown(t.view.reset);

    final chave = GlobalKey();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: chave,
          child: SizedBox(
            width: largura,
            height: altura,
            child: ColoredBox(
              color: const Color(0xffffffff),
              child: Stack(
                children: [
                  for (var i = 0; i < Icones.todos.length; i++)
                    Positioned(
                      left: (i % _colunas) * _celula + (_celula - _tamanho) / 2,
                      top: (i ~/ _colunas) * _celula + (_celula - _tamanho) / 2,
                      width: _tamanho,
                      height: _tamanho,
                      child: Icone(Icones.todos[i]),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saida != null) {
      await t.runAsync(() async {
        final b =
            chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final im = await b.toImage(pixelRatio: 2);
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$saida/app-icones.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }
  });
}
