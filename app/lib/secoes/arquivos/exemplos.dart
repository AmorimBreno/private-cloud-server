import '../../dados/arquivos.dart';

typedef _Pasta = (String nome, String cor, List<String?> papeis, List<(String, double, double, double)> figurinhas);
typedef _Arquivo = (String nome, String tamanho, String quando, String medidas);

const _doc = ['azul', null, 'verde'];
const _foto = ['mar', 'por', 'noite'];

const List<_Pasta> _raiz = [
  ('Documentos', 'azul', _doc, [('documento', 150, 128, 7)]),
  ('Imagens', 'rosa', _foto, [('paisagem', 76, 112, -9), ('camera', 146, 130, 8)]),
  ('Faculdade', 'amarelo', _doc, [('capelo', 80, 106, -10), ('livro', 148, 134, 9)]),
  ('Projetos', 'lilas', _doc, [('foguete', 142, 116, 12)]),
  ('Viagens', 'turquesa', _foto, [('japao', 66, 98, -8), ('torii', 112, 138, 4), ('mala', 160, 108, 10)]),
  ('Música', 'coral', ['capa', 'disco', 'poente'], [('vinil', 82, 116, -6), ('coracao', 150, 132, 12)]),
  ('Downloads', 'vidro', ['mar', null, 'capa'], [('controle', 140, 122, -8)]),
  ('Código', 'verde', _doc, [('codigo', 84, 120, -7)]),
];

const _antigo = '12 dez 2026';

const Map<String, (List<_Pasta>, List<_Arquivo>)> _dentro = {
  'Downloads': (
    [
      ('Instaladores', 'vidro', _doc, []),
      ('Stickers', 'rosa', _foto, [('estrela', 120, 120, 8)]),
    ],
    [
      ('Night Run painel.jpg', '570 KB', 'hoje 09:12', '2576x1932'),
      ('Capa do relatório.pdf', '2,3 MB', 'ontem', ''),
      ('Demo do app.mp4', '48 MB', 'ontem', '1920x1080'),
      ('Figurinhas.zip', '6,4 MB', _antigo, ''),
      ('Mural neon.jpg', '1,0 MB', '10 dez 2026', '1932x2576'),
      ('Mural neon 2.jpg', '910 KB', '9 dez 2026', '1932x2576'),
      ('Briefing.pdf', '420 KB', '8 dez 2026', ''),
      ('Orçamento.xlsx', '88 KB', '7 dez 2026', ''),
      ('Mural neon 3.jpg', '930 KB', '5 dez 2026', '1932x2576'),
    ],
  ),
  'Documentos': (
    [('Contratos', 'azul', _doc, [])],
    [
      ('Currículo.pdf', '310 KB', _antigo, ''),
      ('Relatório anual.pdf', '1,9 MB', _antigo, ''),
      ('Gastos.xlsx', '64 KB', _antigo, ''),
      ('Carta.docx', '28 KB', _antigo, ''),
    ],
  ),
  'Imagens': (
    [('Wallpapers', 'azul', _foto, []), ('Prints', 'lilas', _foto, [])],
    [
      ('Night Run 01.jpg', '570 KB', '4 mai 2024', '2576x1932'),
      ('Night Run 02.jpg', '450 KB', '4 mai 2024', '2576x1932'),
      ('Night Run 03.jpg', '960 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 04.jpg', '910 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 05.jpg', '740 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 06.jpg', '2,3 MB', '4 mai 2024', '3072x4096'),
      ('Night Run 07.jpg', '520 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 08.jpg', '890 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 09.jpg', '930 KB', '4 mai 2024', '1932x2576'),
      ('Night Run 10.jpg', '1,0 MB', '4 mai 2024', '1932x2576'),
    ],
  ),
  'Faculdade': (
    [('TCC', 'coral', _doc, [('documento', 120, 120, 6)]), ('Ciência de Dados', 'turquesa', _doc, [])],
    [
      ('Horários.pdf', '180 KB', 'ontem', ''),
      ('Gestão Financeira.xlsx', '96 KB', _antigo, ''),
      ('Relatório TCC.docx', '2,4 MB', 'hoje 10:42', ''),
    ],
  ),
  'Projetos': (
    [
      ('App drive', 'lilas', _doc, [('foguete', 130, 115, 10)]),
      ('Portfólio', 'coral', _foto, []),
      ('Homelab', 'verde', _doc, [('codigo', 110, 118, -6)]),
    ],
    [('Ideias.docx', '36 KB', _antigo, ''), ('server.py', '12 KB', _antigo, '')],
  ),
  'Viagens': (
    [
      ('Japão', 'vidro', _foto, [('japao', 80, 105, -8), ('torii', 140, 128, 6)]),
      ('Litoral', 'turquesa', _foto, [('paisagem', 120, 118, -5)]),
    ],
    [
      ('Passagens.pdf', '240 KB', _antigo, ''),
      ('Foto da viagem.jpg', '960 KB', _antigo, '1932x2576'),
      ('Vídeo da praia.mp4', '126 MB', _antigo, '1920x1080'),
    ],
  ),
  'Música': (
    [('Playlists', 'coral', ['capa', 'disco', 'poente'], [])],
    [
      ('Faixa 01.mp3', '8,2 MB', _antigo, ''),
      ('Faixa 02.mp3', '7,6 MB', _antigo, ''),
      ('Ensaio.mp3', '11 MB', _antigo, ''),
    ],
  ),
  'Código': (
    [('site-pessoal', 'verde', _doc, []), ('scripts', 'azul', _doc, [])],
    [
      ('main.py', '6 KB', _antigo, ''),
      ('server.js', '9 KB', _antigo, ''),
      ('README.md', '4 KB', _antigo, ''),
    ],
  ),
};

/// O que há nas pastas sem conteúdo próprio.
const List<_Arquivo> _qualquer = [
  ('Anotações.docx', '22 KB', _antigo, ''),
  ('Resumo.pdf', '640 KB', _antigo, ''),
  ('Arquivo.zip', '3,2 MB', _antigo, ''),
];

/// Os abertos por último, na ordem do design: pasta, arquivo, dias atrás.
const recentesExemplo = [
  ('Faculdade/Relatório TCC.docx', 0, 10, 42), ('Downloads/Night Run painel.jpg', 0, 9, 12), //
  ('Downloads/Capa do relatório.pdf', 1, 18, 0), ('Downloads/Demo do app.mp4', 1, 17, 0), //
  ('Faculdade/Horários.pdf', 1, 16, 0), ('Viagens/Foto da viagem.jpg', 3, 12, 0), //
  ('Downloads/Mural neon.jpg', 5, 12, 0),
];

/// As pastas e os arquivos do design. O id é o próprio caminho.
List<ItemArquivo> exemplos(DateTime agora) => [
  for (final p in _raiz) ..._monta('', p, agora),
];

Iterable<ItemArquivo> _monta(String pai, _Pasta p, DateTime agora) sync* {
  final id = pai.isEmpty ? p.$1 : '$pai/${p.$1}';
  final (pastas, arquivos) = _dentro[id] ?? (const <_Pasta>[], _qualquer);
  yield ItemArquivo(
    fonte: 'servidor',
    id: id,
    pai: pai,
    nome: p.$1,
    tipo: TipoItem.pasta,
    mudadoEm: DateTime.utc(2026, 12, 12, 15),
    itens: pastas.length + arquivos.length,
    estilo: {
      'color': p.$2,
      'papers': p.$3,
      'stickers': [
        for (final (f, x, y, g) in p.$4) {'sticker_id': f, 'x': x, 'y': y, 'rotation': g},
      ],
    },
  );
  for (final f in pastas) {
    yield* _monta(id, f, agora);
  }
  for (final (nome, tam, quando, medidas) in arquivos) {
    final m = medidas.split('x');
    yield ItemArquivo(
      fonte: 'servidor',
      id: '$id/$nome',
      pai: id,
      nome: nome,
      tipo: _tipo(nome),
      tamanho: _bytes(tam),
      mudadoEm: _quando(quando, agora),
      largura: medidas.isEmpty ? null : int.parse(m[0]),
      altura: medidas.isEmpty ? null : int.parse(m[1]),
    );
  }
}

TipoItem _tipo(String nome) => switch (nome.split('.').last) {
  'jpg' => TipoItem.imagem,
  'mp4' => TipoItem.video,
  'mp3' => TipoItem.audio,
  'pdf' => TipoItem.pdf,
  'xlsx' => TipoItem.planilha,
  'zip' => TipoItem.compactado,
  _ => TipoItem.texto,
};

int _bytes(String t) {
  final [n, u] = t.split(' ');
  return (double.parse(n.replaceAll(',', '.')) * (u == 'MB' ? 1e6 : 1e3)).round();
}

DateTime _quando(String t, DateTime agora) {
  final p = t.split(' ');
  if (p.first == 'hoje' || p.first == 'ontem') {
    final h = p.length > 1 ? p[1].split(':') : ['12', '0'];
    return DateTime(agora.year, agora.month, agora.day - (p.first == 'ontem' ? 1 : 0), int.parse(h[0]), int.parse(h[1]));
  }
  return DateTime(int.parse(p[2]), p[1] == 'mai' ? 5 : 12, int.parse(p[0]), 20, 14);
}

/// Preenche recentes e fixados da loja com os do design.
Future<void> usaExemplos(LojaArquivos loja, List<ItemArquivo> itens) async {
  final por = {for (final i in itens) i.id: i};
  final hoje = loja.agora();
  for (final (id, dias, h, m) in recentesExemplo.reversed) {
    await loja.usou(por[id]!, DateTime(hoje.year, hoje.month, hoje.day - dias, h, m));
  }
  for (final id in ['Faculdade', 'Faculdade/Horários.pdf']) {
    await loja.fixa(por[id]!, fixo: true);
  }
}
