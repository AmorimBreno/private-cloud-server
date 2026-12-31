import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

import 'anexos.dart';

/// Cada página de um PDF vira uma imagem guardada nos anexos, uma de cada vez
/// para a memória não crescer com o tamanho do documento.
Future<({String nome, List<String> paginas, List<double> proporcoes})>
paginasDoPdf(String caminho, Anexos anexos, {double largura = 1400}) async {
  await pdfrxFlutterInitialize();
  final d = await PdfDocument.openFile(caminho);
  final paginas = <String>[], proporcoes = <double>[];
  try {
    for (final p in d.pages) {
      final altura = largura * p.height / p.width;
      final i = await p.render(
        fullWidth: largura,
        fullHeight: altura,
        backgroundColor: 0xffffffff,
      );
      if (i == null) continue;
      final ui.Image foto;
      try {
        foto = await i.createImage();
      } finally {
        i.dispose();
      }
      final png = await foto.toByteData(format: ui.ImageByteFormat.png);
      foto.dispose();
      if (png == null) continue;
      paginas.add(await anexos.guardaBytes(png.buffer.asUint8List(), '.png'));
      proporcoes.add(p.height / p.width);
    }
  } finally {
    await d.dispose();
  }
  final nome = caminho.split(RegExp(r'[/\\]')).last;
  return (
    nome: nome.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ''),
    paginas: paginas,
    proporcoes: proporcoes,
  );
}
