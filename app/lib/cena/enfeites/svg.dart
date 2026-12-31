/// Desenha o pedaço de SVG que os enfeites usam, direto no canvas.
///
/// O que nunca muda é montado uma vez por espécie (caminhos e tintas) e o que
/// é caro (desfoque, recorte, muitos traços) vira imagem uma vez por escala.
/// Cada instância guarda só o estado das peças que se mexem (`data-p`).
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_parsing/path_parsing.dart';

/// Transformação 2D montada na ordem do atributo `transform` do SVG.
class Af {
  double a = 1, b = 0, c = 0, d = 1, e = 0, f = 0;

  Af zera() {
    a = d = 1;
    b = c = e = f = 0;
    return this;
  }

  void _mult(double g, double h, double i, double j, double k, double l) {
    final na = a * g + c * h, nb = b * g + d * h;
    final nc = a * i + c * j, nd = b * i + d * j;
    final ne = a * k + c * l + e, nf = b * k + d * l + f;
    a = na;
    b = nb;
    c = nc;
    d = nd;
    e = ne;
    f = nf;
  }

  Af t(double x, [double y = 0]) {
    _mult(1, 0, 0, 1, x, y);
    return this;
  }

  Af r(double graus, [double cx = 0, double cy = 0]) {
    final g = graus * math.pi / 180, s = math.sin(g), k = math.cos(g);
    if (cx != 0 || cy != 0) t(cx, cy);
    _mult(k, s, -s, k, 0, 0);
    if (cx != 0 || cy != 0) t(-cx, -cy);
    return this;
  }

  Af s(double x, [double? y]) {
    _mult(x, 0, 0, y ?? x, 0, 0);
    return this;
  }

  Af skx(double graus) {
    _mult(1, 0, math.tan(graus * math.pi / 180), 1, 0, 0);
    return this;
  }

  void copia(Af o) {
    a = o.a;
    b = o.b;
    c = o.c;
    d = o.d;
    e = o.e;
    f = o.f;
  }

  bool igual(Af o) =>
      (a - o.a).abs() < 4e-4 &&
      (b - o.b).abs() < 4e-4 &&
      (c - o.c).abs() < 4e-4 &&
      (d - o.d).abs() < 4e-4 &&
      (e - o.e).abs() < .006 &&
      (f - o.f).abs() < .006;

  void _em(Float64List m) {
    m[0] = a;
    m[1] = b;
    m[4] = c;
    m[5] = d;
    m[12] = e;
    m[13] = f;
  }

  Float64List matriz() {
    final m = Float64List(16);
    m[10] = m[15] = 1;
    _em(m);
    return m;
  }
}

/// Estado de uma peça que se mexe. O que for `null` vale o que veio do desenho.
class Peca {
  Peca(this._dono);
  final Cena _dono;

  Af? _m;
  Float64List? _m4;
  double? opacidade;
  bool? visivel;
  ui.Path? caminho;
  Object? _chave;
  double? rx, ry;

  /// Quanto do traço aparece (`stroke-dashoffset` = 1 - fração).
  double? fracao;
  ui.Path? _corte;

  Af? get transforma => _m;

  void tr(Af n) {
    final m = _m;
    if (m != null && m.igual(n)) return;
    (_m ??= Af()).copia(n);
    n._em(_m4 ??= n.matriz());
    _dono.versao++;
  }

  void op(double v) {
    final n = (v * 100).round() / 100;
    if (n == opacidade) return;
    opacidade = n;
    _dono.versao++;
  }

  void ver(bool v) {
    if (v == visivel) return;
    visivel = v;
    _dono.versao++;
  }

  /// Troca o caminho; [chave] igual à anterior não refaz nada.
  void d(Object chave, ui.Path Function() faz) {
    if (chave == _chave) return;
    _chave = chave;
    caminho = faz();
    _dono.versao++;
  }

  /// Caminho refeito a cada chamada (rabo, hélice): quem chama só chama quando
  /// os pontos mudaram.
  void novo(ui.Path p) {
    caminho = p;
    _dono.versao++;
  }

  void raio(double x, double y) {
    x = (x * 100).round() / 100;
    y = (y * 100).round() / 100;
    if (x == rx && y == ry) return;
    rx = x;
    ry = y;
    _dono.versao++;
  }

  void traca(double t) {
    final f = (t * 100).round() / 100;
    ver(t > .01);
    if (f == fracao) return;
    fracao = f;
    _corte = null;
    _dono.versao++;
  }
}

// ---------------------------------------------------------------- leitura

class _No {
  _No(this.tag, this.a);
  final String tag;
  final Map<String, String> a;
  final filhos = <_No>[];
  int letras = 0; // tamanho da marcação, para decidir o que vira imagem
  String texto = '';
}

final _marca = RegExp(r'<(/?)([a-zA-Z]+)((?:\s+[\w-]+="[^"]*")*)\s*(/?)>');
final _atr = RegExp(r'([\w-]+)="([^"]*)"');

_No _le(String svg) {
  final raiz = _No('svg', {});
  final pilha = <_No>[raiz];
  final inicios = <int>[0];
  var fim = 0;
  for (final m in _marca.allMatches(svg)) {
    if (m.start > fim) pilha.last.texto += svg.substring(fim, m.start);
    fim = m.end;
    if (m[1] == '/') {
      final n = pilha.removeLast();
      n.letras = m.end - inicios.removeLast();
      continue;
    }
    final n = _No(m[2]!, {
      for (final a in _atr.allMatches(m[3]!)) a[1]!: a[2]!,
    });
    pilha.last.filhos.add(n);
    if (m[4] == '/') {
      n.letras = m.end - m.start;
    } else {
      pilha.add(n);
      inicios.add(m.start);
    }
  }
  return raiz;
}

class _Proxy extends PathProxy {
  final p = ui.Path();
  @override
  void moveTo(double x, double y) => p.moveTo(x, y);
  @override
  void lineTo(double x, double y) => p.lineTo(x, y);
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => p.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void close() => p.close();
}

/// Lê o atributo `d` de um caminho SVG.
ui.Path caminho(String d) {
  final p = _Proxy();
  if (d.isNotEmpty) writeSvgPathDataToPath(d, p);
  return p.p;
}

/// Lê o atributo `transform` de um elemento SVG.
Af? lerTransforma(String? s) {
  if (s == null || s.isEmpty) return null;
  final m = Af();
  for (final f in RegExp(r'(\w+)\(([^)]*)\)').allMatches(s)) {
    final v = [
      for (final n in f[2]!.split(RegExp(r'[ ,]+')))
        if (n.isNotEmpty) double.parse(n),
    ];
    switch (f[1]) {
      case 'translate':
        m.t(v[0], v.length > 1 ? v[1] : 0);
      case 'rotate':
        m.r(v[0], v.length > 1 ? v[1] : 0, v.length > 2 ? v[2] : 0);
      case 'scale':
        m.s(v[0], v.length > 1 ? v[1] : null);
      case 'skewX':
        m.skx(v[0]);
      default:
        throw FormatException('transform ${f[1]}');
    }
  }
  return m;
}

double _n(String? s, [double padrao = 0]) =>
    s == null ? padrao : double.parse(s);

ui.Color _cor(String s, [double alfa = 1]) {
  var h = s.substring(1);
  if (h.length == 3) h = '${h[0]}${h[0]}${h[1]}${h[1]}${h[2]}${h[2]}';
  final v = int.parse(h, radix: 16);
  return ui.Color.fromRGBO(v >> 16, (v >> 8) & 255, v & 255, alfa);
}

// ---------------------------------------------------------------- montagem

/// Tinta pronta e o alfa que ela tem por si.
class _Tinta {
  _Tinta(this.p, this.cor) : alfa = cor.a;
  final ui.Paint p;
  final ui.Color cor;
  final double alfa;

  ui.Paint com(double a) {
    p.color = cor.withValues(alpha: alfa * a);
    return p;
  }
}

enum _Tipo { caminho, elipse, circulo, retangulo, texto }

class _Forma {
  _Forma(this.tipo);
  final _Tipo tipo;
  ui.Path? p;
  double cx = 0, cy = 0, rx = 0, ry = 0;
  ui.Rect r = ui.Rect.zero;
  double canto = 0;
  _Tinta? cheio, traco;
  ui.Paragraph? texto;
  ui.Offset onde = ui.Offset.zero;
  List<double>? tracejado;

  ui.Rect get caixa => switch (tipo) {
    _Tipo.caminho => p!.getBounds(),
    _Tipo.elipse || _Tipo.circulo => ui.Rect.fromLTRB(
      cx - rx,
      cy - ry,
      cx + rx,
      cy + ry,
    ),
    _Tipo.retangulo => r,
    _Tipo.texto => onde & ui.Size(texto!.longestLine, texto!.height),
  };
}

class _Item {
  int peca = -1;
  Float64List? m;
  double op = 1;
  bool escondido = false;
  ui.Path? recorte;
  double desfoque = 0;
  ui.Rect? regiao; // limite do filtro
  ui.Paint? filtro;
  _Forma? forma;
  List<_Item>? filhos;
  _Camada? camada;

  /// Onde desenha, no espaço do pai.
  ui.Rect caixa = ui.Rect.zero;
}

/// Um trecho parado que vira imagem.
class _Camada {
  _Camada(this.itens, this.caixa);
  final List<_Item> itens;
  final ui.Rect caixa;
  final imagens = <int, (ui.Image, ui.Rect, ui.Rect)>{};
}

class _Estilo {
  const _Estilo({
    this.fill = 'none',
    this.stroke = 'none',
    this.largura = 1,
    this.ponta = 'butt',
    this.junta = 'miter',
    this.regra = 'nonzero',
  });
  final String fill, stroke, ponta, junta, regra;
  final double largura;

  _Estilo com(Map<String, String> a) => _Estilo(
    fill: a['fill'] ?? fill,
    stroke: a['stroke'] ?? stroke,
    largura: _n(a['stroke-width'], largura),
    ponta: a['stroke-linecap'] ?? ponta,
    junta: a['stroke-linejoin'] ?? junta,
    regra: a['fill-rule'] ?? regra,
  );
}

/// O desenho de uma espécie, compartilhado entre as instâncias.
class Modelo {
  Modelo._(String svg, this._vivasPorClasse) {
    final raiz = _le(svg);
    _junta(raiz);
    _itens = _filhos(raiz, const _Estilo());
  }

  static final _feitos = <String, Modelo>{};
  static final _usos = <Modelo, int>{};

  static Modelo de(String nome, String svg) {
    final m = _feitos[nome] ??= Modelo._(svg, nome == 'xicara');
    _usos[m] = (_usos[m] ?? 0) + 1;
    return m;
  }

  void _larga() {
    final n = (_usos[this] ?? 1) - 1;
    _usos[this] = n;
    if (n > 0) return;
    for (final c in _camadas) {
      for (final i in c.imagens.values) {
        i.$1.dispose();
      }
      c.imagens.clear();
    }
  }

  /// Quantas imagens guardadas há agora (para teste e medida de memória).
  int get imagens => _camadas.fold(0, (s, c) => s + c.imagens.length);
  int get bytes => _camadas.fold(
    0,
    (s, c) => s + c.imagens.values.fold(0, (t, i) => t + i.$1.width * i.$1.height * 4),
  );

  final bool _vivasPorClasse;
  final _defs = <String, _No>{};
  final _nomes = <String, int>{};
  final _camadas = <_Camada>[];
  late final List<_Item> _itens;

  void _junta(_No n) {
    final id = n.a['id'];
    if (id != null) _defs[id] = n;
    for (final f in n.filhos) {
      _junta(f);
    }
  }

  String? _nome(_No n) {
    final p = n.a['data-p'];
    if (p != null) return p;
    final c = n.a['class'];
    if (_vivasPorClasse && c != null) {
      return 'vap${n.filhos.first.a['d']!.substring(1, 3)}';
    }
    return null;
  }

  bool _parado(_No n) =>
      _nome(n) == null &&
      n.tag != 'defs' &&
      n.tag != 'style' &&
      n.tag != 'text' &&
      n.filhos.every(_parado);

  int _conta(_No n) => 1 + n.filhos.fold(0, (s, f) => s + _conta(f));

  bool _temEfeito(_No n) =>
      n.a.containsKey('filter') ||
      n.a.containsKey('clip-path') ||
      n.filhos.any(_temEfeito);

  bool _pesa(List<_No> r) =>
      r.any(_temEfeito) ||
      r.fold(0, (s, n) => s + _conta(n)) >= 4 ||
      r.fold(0, (s, n) => s + n.letras) > 900;

  List<_Item> _filhos(_No pai, _Estilo e) {
    final saida = <_Item>[];
    var trecho = <_No>[];
    void fecha() {
      if (trecho.isEmpty) return;
      final itens = [for (final n in trecho) _item(n, e)];
      if (_pesa(trecho)) {
        saida.add(_emCamada(itens));
      } else {
        saida.addAll(itens);
      }
      trecho = [];
    }

    for (final n in pai.filhos) {
      if (n.tag == 'defs' || n.tag == 'style') continue;
      if (_parado(n)) {
        trecho.add(n);
      } else {
        fecha();
        saida.add(_item(n, e));
      }
    }
    fecha();
    return saida;
  }

  _Item _emCamada(List<_Item> itens) {
    var caixa = itens.first.caixa;
    for (final i in itens.skip(1)) {
      caixa = caixa.expandToInclude(i.caixa);
    }
    final c = _Camada(itens, caixa);
    _camadas.add(c);
    return _Item()
      ..camada = c
      ..caixa = caixa;
  }

  String? _ref(String? v) {
    if (v == null || !v.startsWith('url(#')) return null;
    return v.substring(5, v.length - 1);
  }

  _Item _item(_No n, _Estilo pai) {
    final a = n.a;
    final e = pai.com(a);
    final item = _Item();
    final nome = _nome(n);
    if (nome != null) item.peca = _nomes[nome] ??= _nomes.length;
    item.op = _n(a['opacity'], 1);
    item.escondido = a['visibility'] == 'hidden';
    final m = lerTransforma(a['transform']);
    item.m = m?.matriz();

    ui.Rect caixa;
    if (n.tag == 'g') {
      item.filhos = _filhos(n, e);
      caixa = ui.Rect.zero;
      var primeiro = true;
      for (final f in item.filhos!) {
        if (f.caixa.isEmpty) continue;
        caixa = primeiro ? f.caixa : caixa.expandToInclude(f.caixa);
        primeiro = false;
      }
    } else {
      final f = item.forma = _forma(n, e);
      caixa = f.caixa;
    }
    final geometria = caixa;
    if (item.forma?.traco != null) {
      // canto em ponta passa mais da linha que canto redondo
      final sobra = e.largura * (e.junta == 'round' ? .5 : 1.5);
      caixa = caixa.inflate(sobra);
    }

    final filtro = _ref(a['filter']);
    if (filtro != null) {
      final s = _n(_defs[filtro]!.filhos.first.a['stdDeviation']);
      item.desfoque = s;
      // a região do filtro do design: caixa da forma e 40% para cada lado
      item.regiao = ui.Rect.fromLTRB(
        geometria.left - geometria.width * .4,
        geometria.top - geometria.height * .4,
        geometria.right + geometria.width * .4,
        geometria.bottom + geometria.height * .4,
      );
      item.filtro = ui.Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: s,
          sigmaY: s,
          tileMode: ui.TileMode.decal,
        );
      caixa = caixa.inflate(s * 3).intersect(item.regiao!);
    }
    final recorte = _ref(a['clip-path']);
    if (recorte != null) {
      final forma = _forma(_defs[recorte]!.filhos.first, const _Estilo());
      item.recorte = forma.tipo == _Tipo.caminho
          ? forma.p
          : forma.tipo == _Tipo.retangulo
          ? (ui.Path()..addRRect(
              ui.RRect.fromRectAndRadius(
                forma.r,
                ui.Radius.circular(forma.canto),
              ),
            ))
          : (ui.Path()..addOval(forma.caixa));
      caixa = caixa.intersect(item.recorte!.getBounds());
    }
    if (caixa.width < 0 || caixa.height < 0) caixa = ui.Rect.zero;
    if (m != null && !caixa.isEmpty) caixa = _transformada(m, caixa);
    item.caixa = caixa;
    // desfoque parado numa peça que se mexe: a forma desfocada vira imagem
    if (item.filtro != null && item.peca >= 0 && item.filhos == null) {
      final dentro = _Item()
        ..forma = item.forma
        ..desfoque = item.desfoque
        ..filtro = item.filtro
        ..regiao = item.regiao
        ..caixa = geometria.inflate(item.desfoque * 3).intersect(item.regiao!);
      item
        ..forma = null
        ..filtro = null
        ..regiao = null
        ..filhos = [
          _emCamada([dentro]),
        ];
    }
    return item;
  }

  ui.Rect _transformada(Af m, ui.Rect r) {
    var x0 = double.infinity, y0 = x0, x1 = -x0, y1 = -x0;
    for (final p in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      final x = m.a * p.dx + m.c * p.dy + m.e, y = m.b * p.dx + m.d * p.dy + m.f;
      x0 = math.min(x0, x);
      y0 = math.min(y0, y);
      x1 = math.max(x1, x);
      y1 = math.max(y1, y);
    }
    return ui.Rect.fromLTRB(x0, y0, x1, y1);
  }

  _Forma _forma(_No n, _Estilo e) {
    final a = n.a;
    late final _Forma f;
    switch (n.tag) {
      case 'path':
        f = _Forma(_Tipo.caminho)..p = caminho(a['d'] ?? '');
        if (e.regra == 'evenodd') f.p!.fillType = ui.PathFillType.evenOdd;
      case 'circle':
        f = _Forma(_Tipo.circulo)
          ..cx = _n(a['cx'])
          ..cy = _n(a['cy'])
          ..rx = _n(a['r'])
          ..ry = _n(a['r']);
      case 'ellipse':
        f = _Forma(_Tipo.elipse)
          ..cx = _n(a['cx'])
          ..cy = _n(a['cy'])
          ..rx = _n(a['rx'])
          ..ry = _n(a['ry']);
      case 'rect':
        f = _Forma(_Tipo.retangulo)
          ..r = ui.Rect.fromLTWH(
            _n(a['x']),
            _n(a['y']),
            _n(a['width']),
            _n(a['height']),
          )
          ..canto = _n(a['rx']);
      case 'text':
        return _letras(n, e);
      default:
        throw FormatException('elemento ${n.tag}');
    }
    final caixa = f.caixa;
    f.cheio = _tinta(e.fill, _n(a['fill-opacity'], 1), caixa);
    f.traco = _tinta(e.stroke, _n(a['stroke-opacity'], 1), caixa);
    final t = f.traco?.p;
    if (t != null) {
      t
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = e.largura
        ..strokeMiterLimit = 4
        ..strokeCap = switch (e.ponta) {
          'round' => ui.StrokeCap.round,
          'square' => ui.StrokeCap.square,
          _ => ui.StrokeCap.butt,
        }
        ..strokeJoin = switch (e.junta) {
          'round' => ui.StrokeJoin.round,
          'bevel' => ui.StrokeJoin.bevel,
          _ => ui.StrokeJoin.miter,
        };
    }
    final d = a['stroke-dasharray'];
    if (d != null && !a.containsKey('pathLength')) {
      f.tracejado = [for (final v in d.split(' ')) double.parse(v)];
      f.p = _tracejado(f.p!, f.tracejado!);
    }
    return f;
  }

  ui.Path _tracejado(ui.Path p, List<double> t) {
    final s = ui.Path();
    for (final m in p.computeMetrics()) {
      var x = 0.0;
      var i = 0;
      while (x < m.length) {
        final l = t[i % t.length];
        if (i.isEven) s.addPath(m.extractPath(x, x + l), ui.Offset.zero);
        x += l;
        i++;
      }
    }
    return s;
  }

  _Forma _letras(_No n, _Estilo e) {
    final a = n.a;
    final tam = _n(a['font-size']);
    final peso = _n(a['font-weight'], 400);
    final b =
        ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: ui.TextDirection.ltr))
          ..pushStyle(
            ui.TextStyle(
              color: _cor(a['fill']!),
              fontFamily: 'Figtree',
              fontSize: tam,
              fontWeight: ui.FontWeight.values[(peso / 100).round() - 1],
              fontVariations: [ui.FontVariation.weight(peso)],
            ),
          )
          ..addText(n.texto);
    final par = b.build()..layout(const ui.ParagraphConstraints(width: 200));
    return _Forma(_Tipo.texto)
      ..texto = par
      ..onde = ui.Offset(
        _n(a['x']) - par.longestLine / 2,
        _n(a['y']) - par.alphabeticBaseline,
      );
  }

  _Tinta? _tinta(String v, double alfa, ui.Rect caixa) {
    if (v == 'none') return null;
    final id = _ref(v);
    final p = ui.Paint();
    if (id == null) return _Tinta(p, _cor(v, alfa));
    final g = _defs[id]!;
    final cores = <ui.Color>[];
    final paradas = <double>[];
    for (final s in g.filhos) {
      cores.add(_cor(s.a['stop-color']!, _n(s.a['stop-opacity'], 1)));
      paradas.add(math.max(_n(s.a['offset']), paradas.isEmpty ? 0 : paradas.last));
    }
    Float64List? caixaUnidade;
    final usuario = g.a['gradientUnits'] == 'userSpaceOnUse';
    if (!usuario) {
      caixaUnidade = (Af()
            ..t(caixa.left, caixa.top)
            ..s(caixa.width, caixa.height))
          .matriz();
    }
    if (g.tag == 'linearGradient') {
      p.shader = ui.Gradient.linear(
        ui.Offset(_n(g.a['x1']), _n(g.a['y1'])),
        ui.Offset(_n(g.a['x2'], usuario ? 0 : 1), _n(g.a['y2'])),
        cores,
        paradas,
        ui.TileMode.clamp,
        caixaUnidade,
      );
    } else {
      p.shader = ui.Gradient.radial(
        ui.Offset(_n(g.a['cx'], .5), _n(g.a['cy'], .5)),
        _n(g.a['r'], .5),
        cores,
        paradas,
        ui.TileMode.clamp,
        caixaUnidade,
      );
    }
    return _Tinta(p, ui.Color.fromRGBO(255, 255, 255, alfa));
  }
}

// ---------------------------------------------------------------- desenho

/// O desenho de uma instância: o modelo e o estado das peças.
class Cena {
  Cena(this.modelo);
  final Modelo modelo;
  final _pecas = <int, Peca>{};
  int versao = 0;

  Peca p(String nome) {
    final i = modelo._nomes[nome];
    if (i == null) throw StateError('sem peça $nome');
    return _pecas[i] ??= Peca(this);
  }

  Peca? talvez(String nome) => modelo._nomes.containsKey(nome) ? p(nome) : null;

  /// Peças já usadas, por nome (para conferência).
  Map<String, Peca> get pecas => {
    for (final e in modelo._nomes.entries) e.key: ?_pecas[e.value],
  };

  bool _solta = false;
  void solta() {
    if (_solta) return;
    _solta = true;
    modelo._larga();
  }

  static final _camadaOp = ui.Paint();
  static final _imagem = ui.Paint()..filterQuality = ui.FilterQuality.medium;

  /// [escala] em pixels por unidade do desenho.
  void pinta(ui.Canvas c, double escala) {
    // degraus de 1/4 para não refazer imagem a cada mudança pequena
    final q = (escala * 4 - .01).ceil().clamp(2, 16);
    for (final i in modelo._itens) {
      _desenha(c, i, q, 1);
    }
  }

  void _desenha(ui.Canvas c, _Item i, int q, double alfa) {
    final camada = i.camada;
    if (camada != null) {
      _imagemDe(c, camada, q, alfa);
      return;
    }
    final peca = i.peca < 0 ? null : _pecas[i.peca];
    if (!(peca?.visivel ?? !i.escondido)) return;
    final op = peca?.opacidade ?? i.op;
    var a = alfa * op.clamp(0, 1);
    if (a <= .002) return;
    final m = peca?._m4 ?? i.m;
    final salva = m != null || i.recorte != null || i.filtro != null;
    if (salva) {
      c.save();
      if (m != null) c.transform(m);
      if (i.recorte != null) c.clipPath(i.recorte!);
    }
    var camadaAlfa = false;
    final f = i.forma;
    final precisa =
        a < .998 &&
        (f != null
            ? f.cheio != null && f.traco != null
            : (i.filhos!.length > 1 || i.filhos!.first.camada == null));
    if (precisa) {
      _camadaOp.color = ui.Color.fromRGBO(0, 0, 0, a);
      c.saveLayer(null, _camadaOp);
      camadaAlfa = true;
      a = 1;
    }
    if (i.filtro != null) {
      c.clipRect(i.regiao!);
      c.saveLayer(null, i.filtro!);
    }
    if (f != null) {
      _forma(c, f, peca, a);
    } else {
      for (final filho in i.filhos!) {
        _desenha(c, filho, q, a);
      }
    }
    if (i.filtro != null) c.restore();
    if (camadaAlfa) c.restore();
    if (salva) c.restore();
  }

  void _forma(ui.Canvas c, _Forma f, Peca? peca, double a) {
    if (f.tipo == _Tipo.texto) {
      c.drawParagraph(f.texto!, f.onde);
      return;
    }
    for (final t in [f.cheio, f.traco]) {
      if (t == null) continue;
      final p = t.com(a);
      switch (f.tipo) {
        case _Tipo.caminho:
          var caminho = peca?.caminho ?? f.p!;
          final fr = peca?.fracao;
          if (fr != null && fr < .999) {
            caminho = peca!._corte ??= _parte(caminho, fr);
          }
          c.drawPath(caminho, p);
        case _Tipo.circulo:
          c.drawCircle(ui.Offset(f.cx, f.cy), f.rx, p);
        case _Tipo.elipse:
          c.drawOval(
            ui.Rect.fromCenter(
              center: ui.Offset(f.cx, f.cy),
              width: 2 * (peca?.rx ?? f.rx),
              height: 2 * (peca?.ry ?? f.ry),
            ),
            p,
          );
        case _Tipo.retangulo:
          if (f.canto > 0) {
            c.drawRRect(
              ui.RRect.fromRectAndRadius(f.r, ui.Radius.circular(f.canto)),
              p,
            );
          } else {
            c.drawRect(f.r, p);
          }
        case _Tipo.texto:
          break;
      }
    }
  }

  ui.Path _parte(ui.Path p, double fr) {
    var total = 0.0;
    for (final m in p.computeMetrics()) {
      total += m.length;
    }
    final s = ui.Path();
    var resta = total * fr;
    for (final m in p.computeMetrics()) {
      if (resta <= 0) break;
      s.addPath(m.extractPath(0, math.min(resta, m.length)), ui.Offset.zero);
      resta -= m.length;
    }
    return s;
  }

  void _imagemDe(ui.Canvas c, _Camada k, int q, double alfa) {
    if (k.caixa.isEmpty) return;
    var g = k.imagens[q];
    if (g == null) {
      // guarda no máximo duas escalas (a da estante e a da miniatura)
      if (k.imagens.length >= 2) {
        k.imagens.remove(k.imagens.keys.first)!.$1.dispose();
      }
      final s = q / 4;
      final x = (k.caixa.left * s).floor() - 1, y = (k.caixa.top * s).floor() - 1;
      final w = (k.caixa.right * s).ceil() + 1 - x,
          h = (k.caixa.bottom * s).ceil() + 1 - y;
      final gr = ui.PictureRecorder();
      final cv = ui.Canvas(gr)
        ..translate(-x.toDouble(), -y.toDouble())
        ..scale(s);
      for (final i in k.itens) {
        _desenha(cv, i, q, 1);
      }
      final pic = gr.endRecording();
      final im = pic.toImageSync(w, h);
      pic.dispose();
      g = k.imagens[q] = (
        im,
        ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        ui.Rect.fromLTWH(x / s, y / s, w / s, h / s),
      );
    }
    _imagem.color = ui.Color.fromRGBO(0, 0, 0, alfa);
    c.drawImageRect(g.$1, g.$2, g.$3, _imagem);
  }
}
