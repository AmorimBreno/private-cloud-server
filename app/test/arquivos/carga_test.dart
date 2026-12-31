import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/arquivos.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/secoes/arquivos/aberto.dart';
import 'package:meu_drive/secoes/arquivos/celula.dart';

import 'package:pdfrx/pdfrx.dart';

import 'apoio.dart';

/// Um PDF de uma página, com o índice certo.
Uint8List pdf() {
  final partes = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>',
  ];
  final s = StringBuffer('%PDF-1.4\n');
  final onde = <int>[];
  for (final (i, p) in partes.indexed) {
    onde.add(s.length);
    s.write('${i + 1} 0 obj\n$p\nendobj\n');
  }
  final x = s.length;
  s.write('xref\n0 4\n0000000000 65535 f \n');
  for (final o in onde) {
    s.write('${'$o'.padLeft(10, '0')} 00000 n \n');
  }
  s.write('trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n$x\n%%EOF');
  return Uint8List.fromList(s.toString().codeUnits);
}

void main() {
  setUpAll(carregaFonte);

  testWidgets('10.000 itens, ida e volta muito rápida', (t) async {
    const n = 10000;
    final itens = [
      for (var i = 0; i < n; i++)
        ItemArquivo(
          fonte: 'servidor',
          id: 'i$i',
          pai: '',
          nome: '${i < 300 ? 'Pasta' : 'Foto'} ${'$i'.padLeft(5, '0')}${i < 300 ? '' : '.jpg'}',
          tipo: i < 300 ? TipoItem.pasta : TipoItem.imagem,
          itens: i < 300 ? 3 : null,
          largura: i.isEven ? 4000 : 3000,
          altura: i.isEven ? 3000 : 4000,
          mudadoEm: hoje,
        ),
    ];
    final m = Mesa(t, itens: itens);
    // A mesma foto pequena para todos: o que se mede é a lista.
    final png = await t.runAsync(() async {
      final g = ui.PictureRecorder();
      Canvas(g).drawColor(const Color(0xff4488aa), BlendMode.src);
      final im = await g.endRecording().toImage(320, 240);
      return (await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    for (var i = 300; i < n; i++) {
      m.nucleo.miniaturasPorId['i$i'] = Miniatura(bytes: png!, largura: 320, altura: 240);
    }
    m.nucleo.seguraMiniaturas = true;
    await m.abre(comRecentes: false);
    expect(m.quadro.lista.total, n);
    final rolo = t.state<ScrollableState>(find.byType(Scrollable).last).position;
    final fim = rolo.maxScrollExtent;
    final tempos = <int>[];
    var vivos = 0;
    Future<void> passeio(double passo) async {
      for (var y = 0.0, d = passo; y >= 0; y += d) {
        if (y > fim) {
          y = fim;
          d = -passo;
        }
        rolo.jumpTo(y.clamp(0, fim));
        final r = Stopwatch()..start();
        await t.pump(const Duration(milliseconds: 16));
        tempos.add(r.elapsedMicroseconds);
        final c = find.byType(Celula, skipOffstage: false).evaluate().length;
        if (c > vivos) vivos = c;
      }
    }

    await passeio(1500);
    tempos.clear();
    // Rolagem forte (1.500 px por quadro) e depois a de dedo (120 px).
    await passeio(1500);
    final forte = [...tempos]..sort();
    tempos.clear();
    for (var y = 5000.0; y < 5000 + 120 * 200; y += 120) {
      rolo.jumpTo(y);
      final r = Stopwatch()..start();
      await t.pump(const Duration(milliseconds: 16));
      tempos.add(r.elapsedMicroseconds);
    }
    final leve = [...tempos]..sort();
    final canceladas = m.nucleo.miniaturasCanceladas.length;
    String q(List<int> l) =>
        'mediana ${(l[l.length ~/ 2] / 1000).toStringAsFixed(1)} p95 ${(l[l.length * 95 ~/ 100] / 1000).toStringAsFixed(1)} pior ${(l.last / 1000).toStringAsFixed(1)} ms';
    // ignore: avoid_print
    print('NUM forte ${forte.length}q ${q(forte)} | dedo ${q(leve)} | vivos $vivos | canceladas $canceladas');
    expect(vivos, lessThan(90));
    expect(canceladas, greaterThan(300));
    // As que continuam à vista chegam quando a rolagem para.
    m.nucleo.seguraMiniaturas = false;
    await t.runAsync(() async {
      m.nucleo.soltaMiniaturas();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pump();
    final c = PaintingBinding.instance.imageCache;
    // ignore: avoid_print
    print('NUM cache ${c.currentSize} imagens, ${c.currentSizeBytes ~/ 1024} KB, vivas ${c.liveImageCount}');
    expect(c.liveImageCount, lessThan(120));
    await m.tecla(LogicalKeyboardKey.end);
    await m.assenta(300);
    expect(m.escolhidosNomes, {'Foto 09999.jpg'});
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    await m.assenta(300);
    expect(m.quadro.selecao.quantos, n);
    expect(t.takeException(), isNull);
  });

  testWidgets('cabe de 900 a 1920 de largura, na grade e na lista', (t) async {
    final m = Mesa(t);
    await m.abre(tamanho: const Size(900, 620));
    for (final w in [900.0, 1280.0, 1920.0]) {
      t.view.physicalSize = Size(w, w * .6);
      for (final g in [true, false]) {
        m.loja.mudaTela(grade: g, propriedades: true);
        await m.assenta(300);
        await m.entra('Downloads');
        await m.toca('Briefing.pdf');
        await m.assenta(200);
        expect(find.text('Início › Downloads'), findsOneWidget);
        m.casca.vai(const []);
        await m.assenta();
      }
      m.secao.novaPasta();
      await m.assenta(500);
      await m.tecla(LogicalKeyboardKey.escape);
      await m.assenta(400);
      expect(t.takeException(), isNull, reason: '$w');
    }
  });

  testWidgets('PDF de verdade abre com o motor real', (t) async {
    final d = Directory.systemTemp.createTempSync('arquivos_pdf_');
    addTearDown(() => d.deleteSync(recursive: true));
    final m = Mesa(t);
    m.nucleo.caminhos['Downloads/Briefing.pdf'] = (File('${d.path}/b.pdf')..writeAsBytesSync(pdf())).path;
    Pdfrx.cacheDirectoryPath = d.path;
    m.nucleo.semeia(m.itens);
    await t.runAsync(() async {
      final a = Aberto(m.loja, m.itens.firstWhere((i) => i.nome == 'Briefing.pdf'));
      for (var k = 0; k < 60 && a.buscando; k++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(a.pdf?.pages.length, 1);
      a.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  });
}
