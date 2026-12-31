import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' show TextPainter, TextSpan;

import '../comum/tipo.dart';
import 'obra.dart';

/// Busca a capa de verdade de uma obra (ou de um volume), já decodificada com
/// mais ou menos [largura] pixels. `null` se não há: fica a arte provisória.
typedef CapaReal = Future<ui.Image?> Function(
  Obra obra,
  int volume,
  int largura,
);

/// Um pedaço de folha com a arte de um lado do livro.
class Arte {
  Arte._(this._folha, this.x, this.y, this.w, this.h, this.pixels);
  final _Folha _folha;

  /// Recorte na folha, em frações.
  final double x, y, w, h;

  /// Altura em pixels.
  final int pixels;
  ui.Image get imagem => _folha.imagem;
}

class _Folha {
  _Folha(this.imagem) : bytes = imagem.width * imagem.height * 4;
  final ui.Image imagem;
  final int bytes;
  final List<(_Guarda, int)> donos = [];
  int usada = 0;

  /// Ninguém mais aponta para ela: tudo foi refeito em outra folha.
  bool get morta => !donos.any((d) => identical(d.$1.artes[d.$2]?._folha, this));
}

enum LadoDaArte { capa, lombada, fatia }

/// Tudo o que existe de um livro: três lados, em tamanho de estante e de
/// prateleira aberta.
class _Guarda {
  _Guarda(this.obra);
  Obra obra;
  final List<Arte?> artes = List.filled(6, null);
  final List<ui.Image?> reais = List.filled(6, null);
  int procuradas = 0;
  bool comCapa = false;

  bool vale(Obra o) =>
      identical(o, obra) ||
      (o.titulo == obra.titulo &&
          o.autor == obra.autor &&
          o.cor == obra.cor &&
          identical(o.cores, obra.cores));
}

class _Pedido {
  _Pedido(this.g, this.volume, this.vaga, this.w, this.h);
  final _Guarda g;
  final int volume, vaga, w, h;
}

/// As capas e lombadas da estante, em folhas do tamanho em que aparecem.
///
/// Cada quadro pede o que está à vista; o que falta entra na fila e é feito
/// aos poucos, com um pedaço de degradê no lugar enquanto isso. As folhas
/// menos usadas saem quando passam de [limite] bytes.
class Capas {
  Capas({this.capaReal, this.limite = 40 << 20});

  final CapaReal? capaReal;
  final int limite;

  /// Chegou uma capa de verdade: precisa de um quadro.
  void Function()? aoChegar;

  final Map<String, _Guarda> _guardas = {};
  final Map<int, Arte> _degrades = {};
  final List<_Folha> _folhas = [];
  final List<_Pedido> _pedidos = [];
  int _quadro = 0, _bytes = 0;
  bool _solta = false, _mudou = false;

  int get bytes => _bytes;
  int get folhas => _folhas.length;
  int get faltam => _pedidos.length;

  /// Começa um quadro: só vale o que for pedido de novo.
  void comeca() {
    _quadro++;
    _pedidos.clear();
  }

  /// A arte de um lado de [o] para aparecer com [alto] pixels de altura e
  /// [largo] de largura. Enquanto não existe, a melhor que houver.
  Arte pega(
    String chave,
    Obra o,
    int volume,
    LadoDaArte lado,
    double largo,
    double alto, {
    required bool aberta,
  }) {
    var g = _guardas[chave];
    if (g == null) {
      g = _guardas[chave] = _Guarda(o);
    } else if (!g.vale(o)) {
      g
        ..obra = o
        ..artes.fillRange(0, 6, null)
        ..procuradas = 0;
    }
    if (lado == LadoDaArte.fatia && g.artes[0] == null && g.artes[3] == null) {
      // A fatia é a capa espremida: primeiro a capa.
      return pega(
        chave,
        o,
        volume,
        LadoDaArte.capa,
        largo,
        alto,
        aberta: aberta,
      );
    }
    final vaga = lado.index + (aberta ? 3 : 0), a = g.artes[vaga];
    final h = alto.ceil();
    if (lado == LadoDaArte.fatia) largo /= 8;
    if (a != null) a._folha.usada = _quadro;
    if (a == null || (a.pixels - h).abs() > a.pixels * .03 + 1) {
      _pedidos.add(_Pedido(g, volume, vaga, math.max(1, largo.ceil()), h));
    }
    if (a != null) return a;
    final b = g.artes[(vaga + 3) % 6];
    if (b != null) {
      b._folha.usada = _quadro;
      return b;
    }
    return _degrade(o.corDo(volume));
  }

  Arte _degrade(int cor) {
    final a = _degrades[cor];
    if (a != null) {
      a._folha.usada = _quadro;
      return a;
    }
    if (_degrades.length > 600) {
      _degrades.removeWhere((_, a) {
        if (a._folha.usada >= _quadro - 1) return false;
        a.imagem.dispose();
        return true;
      });
    }
    const w = 16, h = 24;
    final r = ui.PictureRecorder(), c = ui.Canvas(r);
    _fundo(c, const ui.Rect.fromLTWH(0, 0, w + .0, h + .0), cor);
    final p = r.endRecording();
    final f = _Folha(p.toImageSync(w, h))..usada = _quadro;
    p.dispose();
    return _degrades[cor] = Arte._(f, 0, 0, 1, 1, h);
  }

  /// Desenha o que falta, gastando no máximo [ms]. `true` se ainda falta.
  bool faz({double ms = 2}) {
    if (_pedidos.isEmpty) {
      _despeja();
      return false;
    }
    final t = Stopwatch()..start(), limiteUs = ms * 1000;
    // Os pixels por vez também têm teto: a folha vira textura neste quadro.
    const larga = 2040, teto = 700000;
    var x = 1, y = 1, linha = 0, maxX = 0, area = 0;
    final r = ui.PictureRecorder(), c = ui.Canvas(r);
    final feitos = <(_Pedido, int, int)>[];
    var resta = false;
    for (final p in _pedidos) {
      if (feitos.isNotEmpty &&
          (area + p.w * p.h > teto || t.elapsedMicroseconds > limiteUs)) {
        resta = true;
        break;
      }
      if (x + p.w + 1 > larga) {
        x = 1;
        y += linha + 2;
        linha = 0;
      }
      if (y + p.h + 1 > larga) {
        resta = true;
        break;
      }
      c.save();
      c.translate(x + .0, y + .0);
      // Um pixel a mais em volta: a amostra da beirada não pega a vizinha.
      c.clipRect(ui.Rect.fromLTRB(-1, -1, p.w + 1, p.h + 1));
      _desenha(c, p);
      c.restore();
      feitos.add((p, x, y));
      area += p.w * p.h;
      x += p.w + 2;
      maxX = math.max(maxX, x);
      linha = math.max(linha, p.h);
    }
    final pic = r.endRecording();
    final w = maxX, h = y + linha + 1;
    final f = _Folha(pic.toImageSync(w, h))..usada = _quadro;
    pic.dispose();
    _folhas.add(f);
    _bytes += f.bytes;
    _mudou = true;
    for (final (p, x, y) in feitos) {
      p.g.artes[p.vaga] = Arte._(f, x / w, y / h, p.w / w, p.h / h, p.h);
      f.donos.add((p.g, p.vaga));
      _procura(p);
    }
    _pedidos.clear();
    _despeja();
    return resta;
  }

  void _despeja() {
    if (_mudou) {
      _mudou = false;
      for (final f in _folhas.where((f) => f.morta).toList()) {
        // A que está no quadro de agora sai na próxima vez.
        f.usada < _quadro ? _tira(f) : _mudou = true;
      }
    }
    while (_bytes > limite) {
      _Folha? velha;
      for (final f in _folhas) {
        if (f.usada < _quadro && (velha == null || f.usada < velha.usada)) {
          velha = f;
        }
      }
      if (velha == null) return;
      _tira(velha);
    }
  }

  /// A estante saiu da tela: fica só o que o último quadro mostrou, para a
  /// volta ser igual.
  void descansa() {
    for (final f in _folhas.where((f) => f.usada < _quadro).toList()) {
      _tira(f);
    }
  }

  void _tira(_Folha f) {
    _folhas.remove(f);
    _bytes -= f.bytes;
    for (final (g, vaga) in f.donos) {
      if (!identical(g.artes[vaga]?._folha, f)) continue;
      g
        ..artes[vaga] = null
        ..procuradas &= ~(1 << vaga);
    }
    f.imagem.dispose();
    if (_guardas.length > 4000) {
      _guardas.removeWhere(
        (_, g) =>
            g.artes.every((a) => a == null) && g.reais.every((r) => r == null),
      );
    }
  }

  void _procura(_Pedido p) {
    final busca = capaReal, bit = 1 << p.vaga;
    if (busca == null || p.vaga % 3 != 0 || p.g.procuradas & bit != 0) return;
    p.g.procuradas |= bit;
    final g = p.g, o = g.obra;
    unawaited(
      busca(o, p.volume, p.w).then((im) {
        if (im == null) return;
        if (_solta || !identical(g.obra, o)) return im.dispose();
        // Refaz a arte com a capa de verdade no próximo quadro.
        g.reais[p.vaga] = im;
        g.artes[p.vaga] = g.artes[p.vaga + 2] = null;
        aoChegar?.call();
      }, onError: (_) {}),
    );
  }

  // ---------- o desenho

  void _desenha(ui.Canvas c, _Pedido p) {
    final o = p.g.obra, w = p.w.toDouble(), h = p.h.toDouble();
    final fora = ui.Rect.fromLTRB(-1, -1, w + 1, h + 1);
    final cor = o.corDo(p.volume);
    switch (LadoDaArte.values[p.vaga % 3]) {
      case LadoDaArte.capa:
        final real = p.g.reais[p.vaga];
        p.g.comCapa = real != null;
        if (real != null) {
          _enche(c, real, fora);
          real.dispose();
          p.g.reais[p.vaga] = null;
          return;
        }
        _fundo(c, fora, cor);
        _capa(c, o, w, h, cor);
      case LadoDaArte.fatia:
        final a = p.g.artes[p.vaga - 2] ?? p.g.artes[p.vaga == 2 ? 3 : 0];
        // De lado, letra vira risco: só a capa de verdade se espreme.
        if (a == null || !p.g.comCapa) return _fundo(c, fora, cor);
        final im = a.imagem;
        c.drawImageRect(
          im,
          ui.Rect.fromLTWH(
            a.x * im.width,
            a.y * im.height,
            a.w * im.width,
            a.h * im.height,
          ),
          fora,
          ui.Paint()..filterQuality = ui.FilterQuality.medium,
        );
      case LadoDaArte.lombada:
        _fundo(c, fora, cor);
        _lombada(c, o, p.volume, w, h, cor);
    }
  }

  /// A imagem cobre o retângulo inteiro, cortando o que sobra.
  static void _enche(ui.Canvas c, ui.Image im, ui.Rect r) {
    final k = math.max(r.width / im.width, r.height / im.height);
    final w = r.width / k, h = r.height / k;
    c.drawImageRect(
      im,
      ui.Rect.fromLTWH((im.width - w) / 2, (im.height - h) / 2, w, h),
      r,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  }

  static ui.Color _cor(int c) => ui.Color(0xff000000 | c);

  static void _fundo(ui.Canvas c, ui.Rect r, int cor) {
    const a = 160 * math.pi / 180;
    final dx = math.sin(a), dy = -math.cos(a);
    final l = (r.width * dx.abs() + r.height * dy.abs()) / 2;
    final d = ui.Offset(dx * l, dy * l);
    c.drawRect(
      r,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          r.center - d,
          r.center + d,
          [
            _cor(misturaCor(cor, 0xffffff, .22)),
            _cor(cor),
            _cor(misturaCor(cor, 0, .3)),
          ],
          const [0, .55, 1],
        ),
    );
  }

  static ui.Color _tinta(int cor) => luzDaCor(cor) > .62
      ? const ui.Color(0xff16181d)
      : const ui.Color(0xffffffff);

  static TextPainter _texto(
    String t,
    double tam,
    double peso,
    ui.Color cor,
    double largo, {
    int linhas = 1,
    double altura = 1,
  }) => TextPainter(
    text: TextSpan(
      text: t,
      style: figtree(tam, peso: peso, cor: cor, altura: altura),
    ),
    textDirection: ui.TextDirection.ltr,
    maxLines: linhas,
    ellipsis: '…',
  )..layout(maxWidth: largo);

  static void _capa(ui.Canvas c, Obra o, double w, double h, int cor) {
    final tinta = _tinta(cor), util = w * .82;
    var tam = w * .105;
    // Uma palavra maior que a capa encolhe em vez de quebrar no meio.
    final t = _texto(o.titulo, tam, 800, tinta, util, linhas: 6, altura: 1.1);
    final maior = t.minIntrinsicWidth;
    var titulo = t;
    if (maior > util) {
      tam *= math.max(.5, util / maior);
      titulo = _texto(o.titulo, tam, 800, tinta, util, linhas: 6, altura: 1.1);
      t.dispose();
    }
    titulo.paint(c, ui.Offset(w * .09, w * .1));
    if (o.autor.isNotEmpty) {
      final a = _texto(
        o.autor,
        w * .066,
        600,
        tinta.withValues(alpha: .82),
        util,
        linhas: 2,
        altura: 1.15,
      );
      final y = h - w * .1 - a.height;
      if (y > w * .1 + titulo.height + w * .05) {
        a.paint(c, ui.Offset(w * .09, y));
      }
      a.dispose();
    }
    titulo.dispose();
  }

  static void _lombada(
    ui.Canvas c,
    Obra o,
    int volume,
    double w,
    double h,
    int cor,
  ) {
    final tinta = _tinta(cor);
    var base = h;
    if (volume > 0) {
      final n = _texto('$volume', w * .52, 800, tinta, w * 2);
      final k = math.min(1.0, w * .92 / n.width);
      c
        ..save()
        ..translate(w / 2, h - h * .045 - n.height * k)
        ..scale(k);
      n.paint(c, ui.Offset(-n.width / 2, 0));
      c.restore();
      base = h - h * .045 - n.height;
      n.dispose();
    }
    final util = (volume > 0 ? 2 * base - h : h) * .94;
    var t = _texto(o.titulo, w * .38, 700, tinta, double.infinity);
    if (t.width > util) {
      final k = math.max(.72, util / t.width);
      t.dispose();
      t = _texto(o.titulo, w * .38 * k, 700, tinta, util);
    }
    c
      ..save()
      ..translate(w / 2, h / 2)
      ..rotate(math.pi / 2);
    t.paint(c, ui.Offset(-t.width / 2, -t.height / 2));
    c.restore();
    t.dispose();
  }

  void solta() {
    _solta = true;
    for (final f in _folhas) {
      f.imagem.dispose();
    }
    for (final a in _degrades.values) {
      a.imagem.dispose();
    }
    for (final g in _guardas.values) {
      for (final r in g.reais) {
        r?.dispose();
      }
    }
    _folhas.clear();
    _degrades.clear();
    _guardas.clear();
    _bytes = 0;
  }
}
