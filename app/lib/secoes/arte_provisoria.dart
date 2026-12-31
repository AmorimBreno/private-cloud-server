import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../vidro/pasta.dart';

/// Papéis e figurinhas de mentira, até a arte original chegar. São os mesmos
/// retângulos usados na referência tirada do protótipo HTML.
const _papeis = {
  'azul': 223,
  'capa': 238,
  'laranja': 235,
  'mar': 262,
  'noite': 27,
  'por': 310,
  'verde': 55,
  'disco': 8,
  'poente': 256,
};
const _figurinhas = {
  'torii': 210,
  'japao': 349,
  'camera': 243,
  'paisagem': 114,
  'capelo': 340,
  'foguete': 62,
  'mala': 51,
  'vinil': 240,
  'codigo': 86,
  'livro': 231,
  'controle': 228,
  'coracao': 82,
  'estrela': 261,
  'tulipa': 274,
  'documento': 255,
};

final Map<int, ui.Image> _feitas = {};

ui.Image _arte(int matiz) => _feitas[matiz] ??= _desenha(matiz);

ui.Image _desenha(int matiz) {
  const w = 320.0, h = 384.0;
  final g = ui.PictureRecorder();
  final c = Canvas(g)..scale(w / 1200, h / 800);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 1200, 800),
    Paint()..color = HSLColor.fromAHSL(1, matiz.toDouble(), .45, .5).toColor(),
  );
  c.drawCircle(
    const Offset(860, 260),
    110,
    Paint()..color = const Color(0xffffffff).withValues(alpha: .7),
  );
  return g.endRecording().toImageSync(w.toInt(), h.toInt());
}

@immutable
class PastaExemplo {
  const PastaExemplo(this.nome, this.itens, this.pele);
  final String nome;
  final int itens;
  final PelePasta pele;
}

/// As oito pastas da tela inicial do design.
List<PastaExemplo> pastasExemplo() => [
  PastaExemplo(
    'Documentos',
    5,
    _pele(
      CorPasta.azul,
      false,
      ['azul', 'laranja', 'verde'],
      [('documento', 150, 128, 7)],
    ),
  ),
  PastaExemplo(
    'Imagens',
    12,
    _pele(
      CorPasta.rosa,
      true,
      ['mar', 'por', 'noite'],
      [('paisagem', 76, 112, -9), ('camera', 146, 130, 8)],
    ),
  ),
  PastaExemplo(
    'Faculdade',
    5,
    _pele(
      CorPasta.amarelo,
      false,
      ['azul', 'laranja', 'verde'],
      [('capelo', 80, 106, -10), ('livro', 148, 134, 9)],
    ),
  ),
  PastaExemplo(
    'Projetos',
    5,
    _pele(
      CorPasta.lilas,
      false,
      ['azul', 'laranja', 'verde'],
      [('foguete', 142, 116, 12)],
    ),
  ),
  PastaExemplo(
    'Viagens',
    5,
    _pele(
      CorPasta.turquesa,
      true,
      ['mar', 'por', 'noite'],
      [('japao', 66, 98, -8), ('torii', 112, 138, 4), ('mala', 160, 108, 10)],
    ),
  ),
  PastaExemplo(
    'Música',
    4,
    _pele(
      CorPasta.coral,
      true,
      ['capa', 'disco', 'poente'],
      [('vinil', 82, 116, -6), ('coracao', 150, 132, 12)],
    ),
  ),
  PastaExemplo(
    'Downloads',
    11,
    _pele(
      CorPasta.vidro,
      false,
      ['mar', 'azul', 'capa'],
      [('controle', 140, 122, -8)],
    ),
  ),
  PastaExemplo(
    'Código',
    5,
    _pele(
      CorPasta.verde,
      false,
      ['azul', 'laranja', 'verde'],
      [('codigo', 84, 120, -7)],
    ),
  ),
];

PelePasta _pele(
  CorPasta cor,
  bool tres,
  List<String> p,
  List<(String, double, double, double)> f,
) => PelePasta(
  cor: cor,
  papel1: _arte(_papeis[p[0]]!),
  papel2: tres ? _arte(_papeis[p[1]]!) : null,
  papel3: _arte(_papeis[p[2]]!),
  figurinhas: [
    for (final (n, x, y, g) in f) Figurinha(_arte(_figurinhas[n]!), x, y, g),
  ],
);
