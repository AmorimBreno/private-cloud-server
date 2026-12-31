import 'dart:ui';

import '../../comum/icones.dart';
import '../../dados/anotacoes.dart';
import '../calendario/tipos.dart' show coresNota;

const _t = Pintura(Papel.atual);

/// Ícone de traço do design: caminhos soltos, e em [cheias] os preenchidos.
DadoIcone _i(List<String> tracos, {List<String> cheias = const [], double g = 1.9}) => DadoIcone(
  nome: '', largura: 24, altura: 24, espessura: g, //
  formas: [for (final d in tracos) Forma(d, tracado: _t), for (final d in cheias) Forma(d, preenchimento: _t)],
);

String _c(num x, num y, num r) => 'M${x - r} ${y}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0z';
String _r(num x, num y, num w, num h, num r) =>
    'M${x + r} ${y}h${w - 2 * r}a$r $r 0 0 1 $r ${r}v${h - 2 * r}a$r $r 0 0 1 ${-r} ${r}h${2 * r - w}a$r $r 0 0 1 ${-r} ${-r}v${2 * r - h}a$r $r 0 0 1 $r ${-r}z';

abstract final class IconesNotas {
  static final lixo = _i(['M5 7h14M9.5 7V4.5h5V7M7 7l.8 12.5h8.4L17 7']);
  static final mais3 = _i([], cheias: [_c(6, 12, 1.7), _c(12, 12, 1.7), _c(18, 12, 1.7)]);
  static final foto = _i([_r(3.5, 5, 17, 14, 3.5), _c(9, 10, 1.6), 'M4.5 17l5-4.5 3.5 3 2.5-2 4.5 3.5']);
  static final caderno = _i([_r(5, 3.5, 14, 17, 2.5), 'M9 3.5v17']);
  static final copia = _i([_r(8.5, 8.5, 11, 11, 2.5), 'M15.5 8.5V7A2.5 2.5 0 0 0 13 4.5H7A2.5 2.5 0 0 0 4.5 7v6A2.5 2.5 0 0 0 7 15.5h1.5']);
  static final amplia = _i(['M9 4.5H4.5V9M15 4.5h4.5V9M9 19.5H4.5V15M15 19.5h4.5V15']);
  static final folha = _i(['M7 3.5h7l4.5 4.5v10a2.5 2.5 0 0 1-2.5 2.5H7A2.5 2.5 0 0 1 4.5 18V6A2.5 2.5 0 0 1 7 3.5zM14 3.5V8h4.5']);
  static final lapis = _i(['M5 19l1-4.2L15.8 5l3.2 3.2L9.2 18z']);
  static final tira = _i(['M5 12h14M12 5l-7 7 7 7']);
  static final mais = _i(['M12 5v14M5 12h14']);
  static final alca = _i([], cheias: [for (final y in [6, 12, 18]) for (final x in [9, 15]) _c(x, y, 1.5)]);
  // vistas e ferramentas da tabela
  static final vistaTabela = _i([_r(4, 5, 16, 14, 3), 'M4 10h16M10 10v9']);
  static final vistaGaleria = _i([for (final (x, y) in [(4, 4), (13, 4), (4, 13), (13, 13)]) _r(x, y, 7, 7, 2)]);
  static final vistaQuadro = _i([_r(4, 4.5, 4.5, 15, 1.8), _r(10, 4.5, 4.5, 9, 1.8), _r(16, 4.5, 4.5, 12, 1.8)]);
  static final filtrar = _i(['M4 7h16M7 12h10M10 17h4']);
  static final ordenar = _i(['M8 6v12M4.5 14.5 8 18l3.5-3.5M16 18V6M12.5 9.5 16 6l3.5 3.5']);
  static final sobe = _i(['M8 18V6M4.5 9.5 8 6l3.5 3.5M14 8h6M14 12h4.5M14 16h3']);
  static final desce = _i(['M8 6v12M4.5 14.5 8 18l3.5-3.5M14 8h3M14 12h4.5M14 16h6']);
  static final sobeSo = _i(['M12 19V5M6 11l6-6 6 6']);
  static final desceSo = _i(['M12 5v14M6 13l6 6 6-6']);
  static final esconde = _i(['M4 4l16 16M9.5 6A9.5 9.5 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a17 17 0 0 1-3 3.7M6 8a17 17 0 0 0-3.5 4S6 18.5 12 18.5c1.5 0 2.8-.4 4-1']);
  static final formato = _i(['M15.5 8.5c-.6-1.3-1.8-2-3.5-2-2 0-3.5 1-3.5 2.7 0 3.8 7.2 1.8 7.2 5.6 0 1.7-1.6 2.7-3.7 2.7-1.9 0-3.3-.8-3.9-2.3M12 4v2.5M12 17.5V20']);
  // blocos do menu "/"
  static final texto = _i(['M5 6h14M5 11h14M5 16h9']);
  static final h1 = _i(['M6 5v14M16 5v14M6 12h10'], g: 2.3);
  static final h2 = _i(['M7 7v10M15 7v10M7 12h8'], g: 2.1);
  static final tarefas = _i([_r(4, 4, 16, 16, 5), 'M8.5 12.2l2.5 2.5 4.5-5']);
  static final lista = _i(['M10 7h9M10 12h9M10 17h9'], cheias: [_c(5.5, 7, 1.7), _c(5.5, 12, 1.7), _c(5.5, 17, 1.7)]);
  static final numeros = _i(['M10 7h9M10 12h9M10 17h9M4.5 6l1.5-1v5M4.5 15.2c.5-1 2.3-.8 2 .4L4.5 18.5h2.3']);
  static final quadro = _i([_r(3.5, 5, 17, 14, 3.5), 'M7.5 15c1.5-5 3-5 4-2s2.5 2 5-3']);
  static final tabela = _i([_r(4, 4.5, 16, 15, 3.5), 'M4 9.5h16M9.5 9.5v10M13 13h3.5M13 16h2']);
  static final citacao = _i(['M5 6v12M9 8h10M9 12h10M9 16h6']);
  static final codigo = _i(['M8.5 7.5 4 12l4.5 4.5M15.5 7.5 20 12l-4.5 4.5']);
  static final tabelaSimples = _i([_r(4, 5, 16, 14, 3), 'M4 10h16M10 5v14']);
  static final risco = _i(['M4 12h16']);
  static final marca = _i(['M9 15l-2-2 8.5-8.5 4 4L11 17zM7 13l-2.5 5 4.5-2M4 21h9']);
  // quadro branco
  static final seta = _i([], cheias: ['M6 3.5 18.5 11l-5.6 1.4L10 18z']);
  static final mao = _i([], cheias: ['M7.5 12V6.5a1.4 1.4 0 0 1 2.8 0V5a1.4 1.4 0 0 1 2.8 0v1a1.4 1.4 0 0 1 2.8 0v2a1.3 1.3 0 0 1 2.6 0v6c0 3.7-2.3 6-5.7 6-2.9 0-4.3-1.3-5.5-3.5L5 12.8c-.6-1.2 1-2.3 2.5-.8z']);
  static final borracha = _dois('M13.5 4.5l6 6-6.5 6.5-6-6z', 'M6 12l6 6-1 1H7.5L4.5 16a1.5 1.5 0 0 1 0-2z', 'M14 20h6');
  static final retangulo = _i([_r(4.5, 6, 15, 12, 3)]);
  static final oval = _i([_c(12, 12, 7.5)]);
  static final postit = _dois('M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5V14h-3.5a2.5 2.5 0 0 0-2.5 2.5V20H6.5A2.5 2.5 0 0 1 4 17.5z', 'M20 15.5 15.5 20v-3a1.5 1.5 0 0 1 1.5-1.5z');
  static final letra = _i(['M6 7V5h12v2M12 5v14M9.5 19h5'], g: 2.2);
  static final desfazer = _i(['M8 6 4 10l4 4M4.5 10H15a5 5 0 0 1 0 10h-3']);
  static final refazer = _i(['M16 6l4 4-4 4M19.5 10H9a5 5 0 0 0 0 10h3']);
  static final estrela = _i([], cheias: ['M12 3.2l2.6 5.6 6.1.7-4.5 4.2 1.2 6L12 16.7l-5.4 3 1.2-6L3.3 9.5l6.1-.7z']);

  static DadoIcone _dois(String cheia, String meia, [String? traco]) => DadoIcone(
    nome: '', largura: 24, altura: 24, espessura: 1.9, //
    formas: [Forma(cheia, preenchimento: _t), Forma(meia, preenchimento: _t, opacidade: .55), if (traco != null) Forma(traco, tracado: _t)],
  );

  static final _tipos = <TipoColuna, DadoIcone>{
    TipoColuna.nome: _i(['M5 7V5.5h14V7M12 5.5v13M9.5 18.5h5']),
    TipoColuna.texto: _i(['M5 6.5h14M5 11.5h14M5 16.5h8']),
    TipoColuna.numero: _i(['M9.5 4.5 8 19.5M16 4.5l-1.5 15M5 9.5h15M4 14.5h15']),
    TipoColuna.selecao: _i([_c(12, 12, 8), 'M8.8 10.8 12 14l3.2-3.2']),
    TipoColuna.multi: _i(['M10 6.5h10M10 12h10M10 17.5h10', _c(5, 6.5, 1.5), _c(5, 12, 1.5), _c(5, 17.5, 1.5)]),
    TipoColuna.status: _i([_c(12, 12, 8), 'M12 8v4l2.5 1.5']),
    TipoColuna.data: _i([_r(4, 5.5, 16, 14.5, 3), 'M4 10h16M8.5 3.5v4M15.5 3.5v4']),
    TipoColuna.evento: _i(['M4 8.5A2.5 2.5 0 0 1 6.5 6h11A2.5 2.5 0 0 1 20 8.5v1.7a1.9 1.9 0 0 0 0 3.6v1.7a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 15.5v-1.7a1.9 1.9 0 0 0 0-3.6z']),
    TipoColuna.caixa: _i([_r(4.5, 4.5, 15, 15, 4), 'M8.5 12.2l2.5 2.5 4.5-5']),
    TipoColuna.link: _i(['M10 14a4 4 0 0 0 5.7 0l3-3A4 4 0 0 0 13 5.3l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3A4 4 0 0 0 11 18.7l1-1']),
    TipoColuna.email: _i([_r(3.5, 5.5, 17, 13, 3), 'M4.5 8 12 13l7.5-5']),
    TipoColuna.fone: _i(['M6.5 4.5h3l1.5 4-2 1.5a11 11 0 0 0 5 5l1.5-2 4 1.5v3a2 2 0 0 1-2.2 2A15.5 15.5 0 0 1 4.5 6.7a2 2 0 0 1 2-2.2z']),
    TipoColuna.foto: foto,
    TipoColuna.nota: _i(['M12 4l2.4 5.2 5.6.6-4.2 3.8 1.2 5.6L12 16.4 7 19.2l1.2-5.6L4 9.8l5.6-.6z']),
    TipoColuna.criada: _i([_c(12, 12, 8), 'M12 7.5V12l3 2']),
  };
  static DadoIcone tipo(TipoColuna t) => _tipos[t]!;

  // ---- barra lateral
  static DadoIcone _l(List<(String, Color)> f) => DadoIcone(
    nome: '', largura: 24, altura: 24, espessura: null, //
    formas: [for (final (d, c) in f) Forma(d, preenchimento: Pintura.fixa(c.toARGB32()))],
  );
  static const _claro = Color(0xffa7abb5), _escuro = Color(0xff22252d);
  static final todas = _l([
    (_r(3.5, 3, 14, 18, 3.2), _claro),
    ('M18 6.4a1.8 1.8 0 0 1 2.6 2.6l-7.7 7.7-3.6 1 1-3.6z', _escuro),
  ]);
  static final rapidas = _l([
    ('M4 6.5A3.5 3.5 0 0 1 7.5 3h9A3.5 3.5 0 0 1 20 6.5V14h-3.5a2.5 2.5 0 0 0-2.5 2.5V21H7.5A3.5 3.5 0 0 1 4 17.5z', _claro),
    ('M20 14.5 14.5 21v-4.2a2.3 2.3 0 0 1 2.3-2.3z', _escuro),
  ]);
  static final nota = _l([(_r(5, 3.5, 14, 17, 3), _claro), ('M8.3 8.2h7.4v1.7H8.3zM8.3 12h5v1.7h-5z', _escuro)]);
  static final _pastas = <(FormaPasta, String), DadoIcone>{};
  static DadoIcone pasta(Pasta p) => _pastas.putIfAbsent((p.forma, p.cor), () {
    final c = coresNota[p.cor] ?? coresNota['azul']!;
    if (p.forma == FormaPasta.divisoria) {
      return _l([('M4 8a2 2 0 0 1 2-2h4l2 2.5h6a2 2 0 0 1 2 2V17a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 17z', c)]);
    }
    return _l([
      (_r(4.5, 3, 15.5, 18, 3), c),
      if (p.forma == FormaPasta.espiral)
        (([for (final y in [7.0, 10.5, 14.0, 17.5]) _r(2.2, y - .8, 5.6, 1.6, .8)]).join(), _escuro)
      else
        ('M4.5 6a3 3 0 0 1 3-3H9v18H7.5a3 3 0 0 1-3-3z', const Color(0x6b10121e)),
      if (p.forma == FormaPasta.fichario) (_c(6.8, 16.5, 1.2), const Color(0xffffffff)),
    ]);
  });
}
