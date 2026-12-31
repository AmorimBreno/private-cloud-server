import 'dart:typed_data';

import '../../nucleo/nucleo.dart';
import '../../nucleo/nucleo_falso.dart';

/// Os sete itens de `Lixeira.dc.html`, datados a partir de [agora].
List<ItemLixeira> exemplos(DateTime agora) {
  ItemLixeira i(
    String id,
    String nome,
    TipoItem item,
    String onde,
    int atras,
    int h,
    int m,
    int bytes, {
    String? cor,
    bool foto = false,
  }) {
    final em = DateTime(agora.year, agora.month, agora.day - atras, h, m);
    return ItemLixeira(
      id: 'lixo-$id',
      tipo: TipoLixo.arquivo,
      nome: nome,
      item: item,
      tamanho: bytes,
      apagadoEm: em,
      somaEm: em.add(const Duration(days: 30)),
      onde: onde,
      hash: foto ? 'lixo-$id' : null,
      estilo: {'color': ?cor},
    );
  }

  return [
    i('a', 'Skyline R34.jpg', TipoItem.imagem, 'Imagens', 0, 14, 20, 4100000, foto: true),
    i('b', 'Rascunho do relatório.docx', TipoItem.texto, 'Faculdade', 0, 10, 5, 1200000),
    i('c', 'Prints antigos', TipoItem.pasta, 'Imagens', 1, 21, 47, 210000000, cor: 'rosa'),
    i('d', 'Nuvens.png', TipoItem.imagem, 'Downloads', 1, 18, 30, 3800000, foto: true),
    i('e', 'Trabalho de redes', TipoItem.pasta, 'Faculdade', 9, 9, 12, 96000000, cor: 'amarelo'),
    i('f', 'Horários antigos.pdf', TipoItem.pdf, 'Documentos', 9, 9, 10, 900000),
    i('g', 'Monte Fuji.jpg', TipoItem.imagem, 'Viagens', 9, 8, 55, 5600000, foto: true),
  ];
}

/// Põe os exemplos e as três fotos deles no núcleo falso.
void gravaExemplosDaLixeira(NucleoFalso n, DateTime agora) {
  n.lixeira.semeados.addAll(exemplos(agora));
  for (final (id, cima, baixo) in const [
    ('lixo-a', 0xd9a63a, 0x5c4a2a),
    ('lixo-d', 0x8a5a3a, 0xd98a4a),
    ('lixo-g', 0x2a1216, 0xa5262e),
  ]) {
    n.miniaturasPorId[id] = _paisagem(cima, baixo);
  }
}

/// As fotos provisórias do design (degradê, sol e morros), num quadro de
/// 480×320. Em BMP porque se monta sem esperar o motor gráfico.
Miniatura _paisagem(int cima, int baixo) {
  const w = 240, h = 160, cabeca = 54;
  const morros = [(0, 235), (120, 150), (215, 220), (300, 165), (480, 275)];
  final b = ByteData(cabeca + w * h * 4)
    ..setUint16(0, 0x424d)
    ..setUint32(2, cabeca + w * h * 4, Endian.little)
    ..setUint32(10, cabeca, Endian.little)
    ..setUint32(14, 40, Endian.little)
    ..setInt32(18, w, Endian.little)
    ..setInt32(22, -h, Endian.little) // de cima para baixo
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 32, Endian.little);
  var p = cabeca;
  for (var j = 0; j < h; j++) {
    for (var i = 0; i < w; i++) {
      final x = i * 2 + 1, y = j * 2 + 1;
      var k = 1;
      while (k < morros.length - 1 && x > morros[k].$1) {
        k++;
      }
      final (x0, y0) = morros[k - 1];
      final (x1, y1) = morros[k];
      final sol = (x - 350) * (x - 350) + (y - 95) * (y - 95) <= 38 * 38;
      final morro = y >= y0 + (y1 - y0) * (x - x0) / (x1 - x0);
      for (final c in const [0, 8, 16]) {
        final de = (cima >> c) & 255, ate = (baixo >> c) & 255;
        var v = de + (ate - de) * y / 320;
        if (sol) v += (255 - v) * .5;
        if (morro) v *= .72;
        b.setUint8(p++, v.round());
      }
      b.setUint8(p++, 255);
    }
  }
  return Miniatura(bytes: b.buffer.asUint8List(), largura: w, altura: h);
}
