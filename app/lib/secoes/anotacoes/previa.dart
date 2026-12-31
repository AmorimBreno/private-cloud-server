import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import 'editor/blocos.dart';
import 'editor/rico.dart';
import 'lousa/itens.dart';
import 'pecas.dart';

/// O começo de uma nota em miniatura: tudo proporcional ao tamanho da letra.
/// Mede uma vez e depois só pinta.
class FolhaPronta {
  FolhaPronta(this.doc, {required this.largura, required this.fs, String titulo = '', double linha = 1.62, this.entre = .95, Color cor = const Color(0xff5a5e6a), LojaAnotacoes? loja, int blocos = 9, double ate = double.infinity}) {
    final base = figtree(fs, altura: linha, cor: cor);
    var y = 0.0, sobra = 0.0;
    if (titulo.isNotEmpty) {
      final t = _tp(TextSpan(text: titulo, style: figtree(fs * 1.52, peso: 500, altura: 1.24, espaco: -.018)), largura);
      _faz.add((c) => t.paint(c, Offset.zero));
      y = t.height;
      sobra = fs * 1.52 * .7;
    }
    final bs = leBlocos(doc.length > blocos ? doc.sublist(0, blocos) : doc, limite: 60);
    final contas = <int, int>{};
    for (var i = 0; i < bs.length && y < ate; i++) {
      final b = bs[i], ant = i == 0 ? null : bs[i - 1];
      final titu = b.t == Tb.h;
      final bilhete = entre < .5, meia = bilhete && b.t == Tb.tarefa;
      var acima = b.lista || (b.fundo > 0) ? (bilhete ? 0.0 : fs * .18) : titu ? fs * 1.16 * 1.3 : 0.0;
      if (b.t == Tb.lousa) acima = fs * .7;
      y += i == 0 && titulo.isEmpty ? 0 : math.max(sobra, acima);
      sobra = titu ? fs * 1.16 * .5 : b.lista && i + 1 < bs.length && (bs[i + 1].lista || bs[i + 1].fundo > 0) ? (bilhete ? 0 : fs * .18) : fs * (entre < .5 ? entre : .95);
      final recuo = (b.fundo + (b.t == Tb.ul || b.t == Tb.ol ? 1 : 0)) * fs * 1.2 + (b.t == Tb.tarefa ? fs * 1.8 : 0);
      if (b.t == Tb.ol) {
        contas[b.fundo] = ant != null && (ant.t == Tb.ol || ant.fundo > b.fundo) ? (contas[b.fundo] ?? 0) + 1 : 1;
      }
      final y0 = y;
      switch (b.t) {
        case Tb.p || Tb.h || Tb.ul || Tb.ol || Tb.tarefa:
          final st = titu
              ? figtree(fs * 1.16, peso: 500, altura: 1.3)
              : b.cita
              ? figtree(fs, peso: 500, altura: linha)
              : b.feito
              ? base.copyWith(color: const Color(0xff6d727e), height: meia ? 1.38 : null)
              : meia
              ? base.copyWith(height: 1.38)
              : base;
          final t = _tp(b.r.semNada ? TextSpan(text: ' ', style: st) : b.r.span(st, feito: b.feito), largura - recuo);
          _faz.add((c) => pintaFundosDoTexto(c, t, b.r, Offset(recuo, y0), fs, codigo: true));
          _faz.add((c) => t.paint(c, Offset(recuo, y0)));
          final meio = y0 + fs * (meia ? 1.38 : linha) / 2;
          if (b.t == Tb.ul) _faz.add((c) => c.drawCircle(Offset(recuo - fs * .62, meio), fs * .17, Paint()..color = const Color(0xffa3a7b3)));
          if (b.t == Tb.ol) {
            final m = _tp(TextSpan(text: '${contas[b.fundo]}.', style: base.copyWith(color: const Color(0xffa3a7b3))), 99);
            _faz.add((c) => m.paint(c, Offset(recuo - m.width - fs * .28, y0)));
          }
          if (b.t == Tb.tarefa) _faz.add((c) => pintaCaixaTarefa(c, Rect.fromLTWH(recuo - fs * 1.8, meio - fs * .6, fs * 1.2, fs * 1.2), b.feito ? 1 : 0));
          y += t.height;
        case Tb.codigo:
          final t = _tp(TextSpan(text: b.r.t, style: TextStyle(fontFamily: 'Menlo', fontFamilyFallback: monoespacadas, fontSize: fs * .82, height: 1.5, color: cor)), largura - fs * 1.56);
          final r = Rect.fromLTWH(0, y0, largura, t.height + fs * 1.31);
          _faz.add((c) => c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(fs * .74)), Paint()..color = const Color(0xfff6f7f9)));
          _faz.add((c) => t.paint(c, Offset(fs * .78, y0 + fs * .66)));
          y += r.height;
        case Tb.risco:
          _faz.add((c) => c.drawRect(Rect.fromLTWH(0, y0, largura, 1), Paint()..color = tinta(.1)));
          y += 1;
        case Tb.lousa:
          final l = leItens(b.attrs['itens']), v = vistaLousa(l), r = Rect.fromLTWH(0, y0, largura, largura * v.height / v.width);
          _faz.add((c) {
            c.save();
            c.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(fs * .7)));
            c.drawRect(r, Paint()..color = const Color(0xfff8f9fb));
            pintaPontos(c, r, 20, r.topLeft + const Offset(10, 10));
            pintaVistaLousa(c, l, r);
            c.restore();
          });
          y += r.height;
        case Tb.pdf:
          final p = b.attrs['paginas'] as List? ?? const [];
          final w = largura * .46, h = w * 1.41;
          for (var k = 0; k < p.length && k < 3; k++) {
            final r = RRect.fromRectAndRadius(Rect.fromLTWH(k * (w + fs * .6), y0, w, h), Radius.circular(fs * .4));
            _faz.add((c) {
              c.drawRRect(r, Paint()..color = const Color(0xffffffff));
              c.drawRRect(r, Paint()..style = PaintingStyle.stroke..color = const Color(0x14161828));
            });
          }
          if (p.isNotEmpty) y += h;
        case Tb.imagem:
          final h = largura / 1.5, r = RRect.fromRectAndRadius(Rect.fromLTWH(0, y0, largura, h), Radius.circular(fs * .5));
          final m = FotoNota.matiz('${b.attrs['src']}');
          _faz.add((c) => c.drawRRect(r, Paint()..color = m == null ? const Color(0xffe9ebf0) : HSLColor.fromAHSL(1, m, .45, .5).toColor()));
          y += h;
        case Tb.base:
          y += _mini(loja, loja?.tabela('${b.attrs['id']}'), y0 + fs * .4) + fs * .4;
        case Tb.tabela:
          for (final l in (b.no!['content'] as List? ?? const []).whereType<Map>()) {
            final cs = (l['content'] as List? ?? const []).whereType<Map>().toList();
            if (cs.isEmpty) continue;
            final w = largura / cs.length, a = y;
            for (final (k, x) in cs.indexed) {
              final t = _tp(TextSpan(text: textoDe(x), style: figtree(fs * .85, altura: 1.5, cor: cor)), w - fs, linhas: 2);
              _faz.add((c) => t.paint(c, Offset(k * w + fs * .4, a + fs * .3)));
            }
            y += fs * .85 * 1.5 + fs * .6;
            final z = y;
            _faz.add((c) => c.drawRect(Rect.fromLTWH(0, z, largura, 1), Paint()..color = tinta(.075)));
          }
        case Tb.outro:
          break;
      }
    }
    altura = y;
  }

  final Doc doc;
  final double largura, fs, entre;
  late final double altura;
  final _faz = <void Function(Canvas)>[];

  static TextPainter _tp(InlineSpan s, double w, {int? linhas}) =>
      TextPainter(text: s, textDirection: TextDirection.ltr, maxLines: linhas, ellipsis: linhas == null ? null : '…')..layout(maxWidth: math.max(1, w));

  double _mini(LojaAnotacoes? loja, Tabela? t, double y) {
    if (loja == null || t == null) return 0;
    final n = _tp(TextSpan(text: t.nome.isEmpty ? 'Tabela' : t.nome, style: figtree(fs, peso: 500, altura: 1.62)), largura, linhas: 1);
    _faz.add((c) => n.paint(c, Offset(0, y)));
    var a = y + n.height + fs * .3;
    final cols = [for (final c in t.visiveis) if (c.tipo != TipoColuna.foto) c].take(3).toList(), g = fs * .4;
    final w = (largura - 2 * g) / 3.25, ls = [1.25 * w, .9 * w, 1.1 * w];
    for (final l in t.linhas.take(6).map(loja.nota).nonNulls) {
      final y0 = a;
      _faz.add((c) => c.drawRect(Rect.fromLTWH(0, y0, largura, 1), Paint()..color = tinta(.08)));
      var x = 0.0;
      for (final (i, c) in cols.indexed) {
        final v = valorDe(l, c), op = c.tipo.comOpcoes ? opcoesDe(v, c).firstOrNull : null, x0 = x;
        final s = c.tipo == TipoColuna.caixa ? (vazio(v) ? '' : '✓') : op?.nome ?? (c.tipo == TipoColuna.nota ? '${v ?? ''}' : valorTexto(v, c));
        final k = op == null ? null : corNota(op.cor);
        final p = _tp(
          TextSpan(text: s, style: figtree(fs * .9, peso: k == null ? 400 : 500, altura: 1.6, cor: k != null ? mistura(k, .5, Cores.tinta) : i == 0 ? Cores.tinta : const Color(0xff5a5e6a))),
          ls[i] - (k == null ? 0 : fs * .9),
          linhas: 1,
        );
        final yt = y0 + (fs * 2.3 - p.height) / 2;
        if (k != null) {
          _faz.add((c) => c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x0, yt, p.width + fs * .9, p.height), Radius.circular(fs * .4)), Paint()..color = mistura(k, .16, const Color(0xffffffff))));
        }
        _faz.add((c) => p.paint(c, Offset(x0 + (k == null ? 0 : fs * .45), yt)));
        x += ls[i] + g;
      }
      a += fs * 2.3;
    }
    return a - y;
  }

  void pinta(Canvas c) {
    for (final f in _faz) {
      f(c);
    }
  }
}

/// O realce do marca-texto e o fundo do código, atrás das letras.
void pintaFundosDoTexto(Canvas c, TextPainter t, Rico r, Offset o, double fs, {bool codigo = false}) {
  if (r.m == null) return;
  r.cada((a, z, k) {
    if (k & (Rico.marca | Rico.codigo) == 0) return;
    final m = k & Rico.marca != 0;
    for (final b in t.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: z))) {
      final h = fs * 1.24, y = (b.top + b.bottom) / 2;
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(b.left - (m ? 3 : 4), y - h / 2, b.right + (m ? 3 : 4), y + h / 2).shift(o), Radius.circular(m ? fs * .24 : fs * .32)),
        Paint()..color = m ? const Color(0xffffe894) : tinta(.07),
      );
    }
  });
}

/// A caixinha de tarefa. [p] de 0 a 1 enche e desenha o visto.
void pintaCaixaTarefa(Canvas c, Rect r, double p) {
  final e = r.width / 1.2, q = RRect.fromRectAndRadius(r, Radius.circular(e * .38));
  if (p < 1) c.drawRRect(q.deflate(e * .055), Paint()..style = PaintingStyle.stroke..strokeWidth = e * .11..color = const Color(0xff8c919e));
  if (p <= 0) return;
  c.drawRRect(q, Paint()..color = Cores.tinta.withValues(alpha: math.min(1, p * 3)));
  final o = r.topLeft;
  Offset em(double x, double y) => o + Offset(x * e, y * e);
  final a = em(.34, .63), b = em(.54, .83), z = em(.88, .39);
  final k1 = math.min(1.0, p / .34), k2 = ((p - .34) / .66).clamp(0.0, 1.0);
  final v = Path()..moveTo(a.dx, a.dy)..lineTo(a.dx + (b.dx - a.dx) * k1, a.dy + (b.dy - a.dy) * k1);
  if (k2 > 0) v.lineTo(b.dx + (z.dx - b.dx) * k2, b.dy + (z.dy - b.dy) * k2);
  c.drawPath(v, Paint()..style = PaintingStyle.stroke..strokeWidth = e * .14..color = const Color(0xffffffff));
}

/// A prévia como widget: a altura é a do que cabe em [maximo].
class Previa extends LeafRenderObjectWidget {
  const Previa(this.nota, {super.key, required this.loja, required this.letra, this.linha = 1.62, this.entre = .95, this.cor = const Color(0xff5a5e6a), this.maximo = double.infinity, this.apaga = 0});
  final Nota nota;
  final LojaAnotacoes loja;

  /// Tamanho da letra para a largura que houver.
  final double Function(double largura) letra;
  final double linha, entre, maximo;
  final Color cor;

  /// Altura do esmaecer embaixo, quando passa do [maximo].
  final double apaga;

  @override
  RenderPrevia createRenderObject(BuildContext context) => RenderPrevia(this, nota.rosto);
  @override
  void updateRenderObject(BuildContext context, RenderPrevia o) => o.veste(this, nota.rosto);
}

class RenderPrevia extends RenderBox {
  RenderPrevia(this._w, this._rosto);
  Previa _w;
  Object _rosto;
  FolhaPronta? _f;

  void veste(Previa w, Object rosto) {
    final mudou = rosto != _rosto || w.nota.id != _w.nota.id || w.entre != _w.entre || w.linha != _w.linha || w.maximo != _w.maximo || w.nota.doc.any((b) => b['type'] == 'base');
    _w = w;
    _rosto = rosto;
    if (mudou) {
      _f = null;
      markNeedsLayout();
    }
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  void performLayout() {
    final w = constraints.maxWidth, teto = math.min(_w.maximo, constraints.maxHeight);
    if (_f?.largura != w) {
      _f = FolhaPronta(_w.nota.doc, titulo: _w.nota.titulo, largura: w, fs: _w.letra(w), linha: _w.linha, entre: _w.entre, cor: _w.cor, loja: _w.loja, blocos: 9, ate: teto);
    }
    size = constraints.constrain(Size(w, math.min(_f!.altura, teto)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = context.canvas, corta = _f!.altura > size.height + .5;
    final r = offset & size;
    if (corta) _w.apaga > 0 ? c.saveLayer(r, Paint()) : c.save();
    if (corta) c.clipRect(r);
    c
      ..save()
      ..translate(offset.dx, offset.dy);
    _f!.pinta(c);
    c.restore();
    if (corta) {
      if (_w.apaga > 0) {
        c.drawRect(
          Rect.fromLTRB(r.left, r.bottom - _w.apaga, r.right, r.bottom),
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: const [Color(0xff000000), Color(0x00000000)]).createShader(Rect.fromLTRB(r.left, r.bottom - _w.apaga, r.right, r.bottom)),
        );
      }
      c.restore();
    }
  }
}
