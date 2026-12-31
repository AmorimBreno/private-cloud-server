import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

/// Compara com a tela aprovada. Com SAIDA definida, grava também o PNG.
void main() {
  setUpAll(carregaFonte);

  Future<double> compara(WidgetTester t, Mesa m, String nome, {Rect? so}) async {
    var diferenca = 0.0;
    await t.runAsync(() async {
      final r = m.chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final feita = await r.toImage(pixelRatio: 2);
      if (Platform.environment['SAIDA'] case final s?) {
        final png = await feita.toByteData(format: ui.ImageByteFormat.png);
        File('$s/$nome.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
      final codec = await ui.instantiateImageCodec(File('../design/telas-aprovadas/imagens/$nome.jpg').readAsBytesSync());
      final aprovada = (await codec.getNextFrame()).image;
      final a = (await feita.toByteData())!, b = (await aprovada.toByteData())!;
      diferenca = _media(a, b, feita.width, so ?? Rect.fromLTWH(0, 0, 1280, 880));
      feita.dispose();
      aprovada.dispose();
    });
    // ignore: avoid_print
    print('$nome: diferença média ${diferenca.toStringAsFixed(2)}');
    return diferenca;
  }

  /// O miolo do painel, sem a barra lateral nem o topo.
  const painel = Rect.fromLTRB(234, 146, 1280, 880);

  /// Os testes pintam sombra sem desfoque; a foto precisa dela de verdade.
  void foto(String nome, Future<void> Function(WidgetTester) corpo) => testWidgets(nome, (t) async {
    debugDisableShadows = false;
    try {
      await corpo(t);
    } finally {
      debugDisableShadows = true;
    }
  });

  Future<Mesa> monta(WidgetTester t, {bool vazia = false}) async {
    final m = Mesa(t);
    await m.abre(densidade: 2, itens: vazia ? const [] : null);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await m.assenta();
    return m;
  }

  foto('Lixeira', (t) async {
    final m = await monta(t);
    await m.toca('Skyline R34.jpg');
    await m.assenta(400);
    expect(await compara(t, m, 'Lixeira', so: painel), lessThan(3));
    await compara(t, m, 'Lixeira');
  });

  foto('LixeiraEsvaziar', (t) async {
    final s = t.ensureSemantics();
    final m = await monta(t);
    await m.toca('Skyline R34.jpg');
    await m.comando('Esvaziar lixeira');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await m.assenta();
    expect(await compara(t, m, 'LixeiraEsvaziar'), lessThan(3));
    s.dispose();
  });

  foto('LixeiraVazia', (t) async {
    final m = await monta(t, vazia: true);
    expect(await compara(t, m, 'LixeiraVazia', so: painel), lessThan(2));
    await compara(t, m, 'LixeiraVazia');
  });
}

double _media(ByteData a, ByteData b, int largura, Rect r) {
  var soma = 0, n = 0;
  for (var y = (r.top * 2).round(); y < (r.bottom * 2).round(); y++) {
    for (var x = (r.left * 2).round(); x < (r.right * 2).round(); x++) {
      final i = (y * largura + x) * 4;
      for (var c = 0; c < 3; c++) {
        soma += (a.getUint8(i + c) - b.getUint8(i + c)).abs();
        n++;
      }
    }
  }
  return soma / n;
}
