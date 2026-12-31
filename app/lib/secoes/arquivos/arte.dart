import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Papéis e figurinhas do design. As imagens originais não vieram: até elas
/// chegarem, cada nome é um retângulo de cor fixa. Troque [imagemArte].
abstract final class ArteArquivos {
  /// Nome e como se chama, na ordem da bandeja de Nova pasta.
  static const figurinhas = {
    'torii': 'Torii',
    'japao': 'Selo do Japão',
    'camera': 'Câmera',
    'paisagem': 'Paisagem',
    'capelo': 'Capelo',
    'foguete': 'Foguete',
    'mala': 'Mala',
    'vinil': 'Disco',
    'codigo': 'Código',
    'livro': 'Livro',
    'controle': 'Controle',
    'coracao': 'Coração',
    'estrela': 'Estrela',
    'tulipa': 'Tulipa',
    'documento': 'Documento',
  };

  static ui.Image figurinha(String nome) => _pega(_matizes[nome] == null ? 'documento' : nome);
  static ui.Image papel(String nome) => _pega('p.$nome');
}

const _matizes = {
  'p.azul': 223, 'p.capa': 238, 'p.laranja': 235, 'p.mar': 262, 'p.noite': 27, 'p.por': 310, //
  'p.verde': 55, 'p.disco': 8, 'p.poente': 256,
  'torii': 210, 'japao': 349, 'camera': 243, 'paisagem': 114, 'capelo': 340, 'foguete': 62, //
  'mala': 51, 'vinil': 240, 'codigo': 86, 'livro': 231, 'controle': 228, 'coracao': 82, //
  'estrela': 261, 'tulipa': 274, 'documento': 255,
};

final Map<String, ui.Image> _feitas = {};
ui.Image _pega(String nome) => _feitas[nome] ??= _desenha(_matizes[nome]!, nome.startsWith('p.'));

ui.Image _desenha(int matiz, bool papel) {
  final w = papel ? 160.0 : 256.0, h = papel ? 192.0 : 256.0;
  final g = ui.PictureRecorder();
  final c = Canvas(g);
  // As figurinhas do protótipo guardam a proporção 3:2 dentro do quadrado.
  c.scale(w / 1200, h / 800);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 1200, 800),
    Paint()..color = HSLColor.fromAHSL(1, matiz.toDouble(), .45, .5).toColor(),
  );
  c.drawCircle(const Offset(860, 260), 110, Paint()..color = const Color.fromRGBO(255, 255, 255, .7));
  return g.endRecording().toImageSync(w.toInt(), h.toInt());
}
