import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../pecas.dart';
import '../previa.dart';
import 'blocos.dart';
import 'rico.dart';

/// As medidas do texto: uma para a página, outra para a folhinha rápida.
class EstiloNota {
  const EstiloNota.pagina() : fs = 17, linha = 1.82, espaco = .004, cor = const Color(0xff4b4f5a), sob = 1.64, li = .5, rapida = false;
  const EstiloNota.rapida() : fs = 18, linha = 1.65, espaco = .004, cor = const Color(0xff33363f), sob = .6, li = .25, rapida = true;
  final double fs, linha, espaco, sob, li;
  final Color cor;
  final bool rapida;

  TextStyle de(Bloco b) => switch (b.t) {
    Tb.h => figtree(const [32.0, 25.0, 19.0][b.nivel - 1], peso: 500, altura: const [1.24, 1.3, 1.4][b.nivel - 1], espaco: -.016),
    Tb.codigo => const TextStyle(fontFamily: 'Menlo', fontFamilyFallback: monoespacadas, fontSize: 14.5, height: 1.8, color: Color(0xff33363f)),
    _ when b.cita => figtree(21, altura: 1.6, espaco: -.008, cor: const Color(0xff2f323b)),
    _ => figtree(fs, altura: linha, espaco: espaco, cor: b.feito ? const Color(0xff6d727e) : cor),
  };

  (double, double) _margem(Bloco b) {
    final (c, z) = switch (b.t) {
      _ when b.cita => (39.9, 39.9),
      Tb.h => (const [70.4, 62.0, 41.8][b.nivel - 1], const [19.84, 16.0, 9.5][b.nivel - 1]),
      Tb.codigo => (0.0, 28.0),
      Tb.risco => (44.4, 44.4),
      Tb.imagem => (44.2, 44.2),
      Tb.lousa || Tb.pdf => (49.3, 49.3),
      Tb.base => (45.0, 51.0),
      Tb.tabela => (17.0, 17.0),
      _ => (0.0, fs * sob),
    };
    return rapida ? (math.min(c, 28), (b.t == Tb.h ? de(b).fontSize! : fs) * .6) : (c, z);
  }

  /// O vão entre [a] e [b].
  double entre(Bloco? a, Bloco b) {
    if (a == null) return 0;
    if (a.cita && b.cita) return 10.5;
    if (b.fundo > 0 || (a.lista && b.lista) || (a.fundo > 0 && b.lista)) return b.lista ? fs * li : 0;
    if (a.t == Tb.h && b.t == Tb.h && b.nivel > a.nivel) return _margem(a).$2;
    return math.max(_margem(a).$2, _margem(b).$1);
  }

  double recuo(Bloco b) =>
      b.fundo * fs * 1.65 +
      switch (b.t) {
        Tb.ul => fs * 1.65,
        Tb.ol => fs * 2.05,
        Tb.tarefa => fs * 1.8,
        _ => 0,
      };
}

/// Uma linha do documento: texto, marcador, seleção e cursor, tudo pintado
/// num objeto só.
class LinhaTexto extends LeafRenderObjectWidget {
  const LinhaTexto({super.key, required this.bloco, required this.estilo, this.numero = 0, this.abreCita = false, this.faixa, this.cursor, this.pisca, this.compoe = TextRange.empty, this.dica, this.visto, this.focado = true});
  final Bloco bloco;
  final EstiloNota estilo;
  final int numero;

  /// É a primeira linha de uma citação: leva as aspas.
  final bool abreCita;
  final (int, int)? faixa;
  final int? cursor;
  final ValueNotifier<bool>? pisca;
  final TextRange compoe;
  final String? dica;

  /// O visto da tarefa sendo desenhado; sem ele, parado.
  final Animation<double>? visto;
  final bool focado;

  @override
  RenderLinha createRenderObject(BuildContext context) => RenderLinha(this);
  @override
  void updateRenderObject(BuildContext context, RenderLinha o) => o.veste(this);
}

class RenderLinha extends RenderBox {
  RenderLinha(this._w);
  LinhaTexto _w;
  final _tp = TextPainter(textDirection: TextDirection.ltr);
  TextPainter? _marca, _dica;
  bool _refaz = true;

  Bloco get bloco => _w.bloco;
  bool get _codigo => bloco.t == Tb.codigo;
  Offset get _o => Offset(_w.estilo.recuo(bloco) + (_codigo ? 28 : 0), _codigo ? 24 : 0);
  double get _alturaLinha => _tp.preferredLineHeight;

  void veste(LinhaTexto w) {
    final v = _w;
    _w = w;
    if (attached && v.pisca != w.pisca) {
      v.pisca?.removeListener(markNeedsPaint);
      w.pisca?.addListener(markNeedsPaint);
    }
    if (attached && v.visto != w.visto) {
      v.visto?.removeListener(markNeedsPaint);
      w.visto?.addListener(markNeedsPaint);
    }
    if (!identical(v.bloco, w.bloco) || v.numero != w.numero || v.compoe != w.compoe || v.dica != w.dica || v.estilo.fs != w.estilo.fs) {
      _refaz = true;
      markNeedsLayout();
      markNeedsSemanticsUpdate();
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _w.pisca?.addListener(markNeedsPaint);
    _w.visto?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _w.pisca?.removeListener(markNeedsPaint);
    _w.visto?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _tp.dispose();
    _marca?.dispose();
    _dica?.dispose();
    super.dispose();
  }

  void _arruma() {
    if (!_refaz) return;
    _refaz = false;
    final b = bloco, st = _w.estilo.de(b);
    _tp
      ..text = b.r.span(st, feito: b.t == Tb.tarefa && b.feito, compoe: _w.compoe)
      ..strutStyle = StrutStyle.fromTextStyle(st, forceStrutHeight: true);
    _marca?.dispose();
    _marca = b.t == Tb.ol
        ? (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: '${_w.numero}.', style: st.copyWith(color: const Color(0xff6a6f7b), fontFeatures: const [FontFeature.tabularFigures()])))..layout())
        : _w.abreCita
        ? (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: '“', style: figtree(38, altura: 1, cor: const Color(0xffc3c6cf))))..layout())
        : null;
    _dica?.dispose();
    _dica = _w.dica == null ? null : (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: _w.dica, style: st.copyWith(color: _w.estilo.rapida ? Cores.apagado : const Color(0xff757a87)))));
  }

  Size _mede(BoxConstraints c) {
    _arruma();
    final w = c.maxWidth, livre = math.max(20.0, w - _o.dx - (_codigo ? 28 : 0));
    _tp.layout(maxWidth: livre);
    _dica?.layout(maxWidth: livre);
    return c.constrain(Size(w, math.max(_tp.height, _dica?.height ?? 0) + (_codigo ? 48 : 0)));
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) => _mede(constraints);
  @override
  void performLayout() => size = _mede(constraints);
  @override
  bool hitTestSelf(Offset position) => true;

  // ---- geometria, em coordenadas da linha
  int posEm(Offset p) => _tp.getPositionForOffset(p - _o).offset.clamp(0, bloco.r.n);

  Rect cursorEm(int o) {
    final q = _tp.getOffsetForCaret(TextPosition(offset: o), Rect.zero), h = _alturaLinha;
    final alto = (_w.estilo.de(bloco).fontSize! * 1.24).roundToDouble();
    return Rect.fromLTWH(_o.dx + q.dx, _o.dy + q.dy + (h - alto) / 2, 2, alto);
  }

  Rect? caixaDe(int a, int z) {
    final l = _tp.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: z));
    return l.isEmpty ? null : l.map((b) => b.toRect()).reduce((x, y) => x.expandToInclude(y)).shift(_o);
  }

  /// O fim da linha visual de [o].
  (int, int) linhaDe(int o) {
    final r = _tp.getLineBoundary(TextPosition(offset: o));
    return (r.start, r.end);
  }

  /// O ponto uma linha visual acima ou abaixo, na coluna [x]; nulo: sai do bloco.
  int? naVertical(int o, double x, bool desce) {
    final c = cursorEm(o), y = c.center.dy + (desce ? _alturaLinha : -_alturaLinha);
    if (y < _o.dy || y > _o.dy + _tp.height) return null;
    return posEm(Offset(x, y));
  }

  int naBorda(double x, bool emCima) => posEm(Offset(x, emCima ? _o.dy + 4 : _o.dy + _tp.height - 4));

  String? linkEm(Offset p) {
    final o = posEm(p), r = bloco.r;
    for (final i in [o, o - 1]) {
      if (i < 0 || i >= r.n) continue;
      if (Rico.linkDe(r.em(i)) case final u? when caixaDe(i, i + 1)?.contains(p) ?? false) return u;
    }
    return null;
  }

  Rect get caixinha {
    final fs = _w.estilo.fs, l = fs * 1.2;
    return Rect.fromLTWH(_o.dx - fs * 1.8, _o.dy + (_alturaLinha - l) / 2, l, l);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..textDirection = TextDirection.ltr
      ..isHeader = bloco.t == Tb.h
      ..label = bloco.r.t.isEmpty ? _w.dica ?? '' : bloco.r.t;
    if (bloco.t == Tb.tarefa) config.isChecked = bloco.feito;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = context.canvas, b = bloco, fs = _w.estilo.fs, o = offset + _o;
    if (_codigo) c.drawRRect(RRect.fromRectAndRadius(offset & size, const Radius.circular(22)), Paint()..color = tinta(.045));
    final meio = o.dy + _alturaLinha / 2;
    switch (b.t) {
      case Tb.ul:
        final p = Offset(o.dx - fs * .72, meio), k = Paint()..color = const Color(0xffa3a7b3);
        switch (b.fundo % 3) {
          case 0:
            c.drawCircle(p, fs * .17, k);
          case 1:
            c.drawCircle(p, fs * .15, k..style = PaintingStyle.stroke..strokeWidth = 1.1);
          case _:
            c.drawRect(Rect.fromCircle(center: p, radius: fs * .15), k);
        }
      case Tb.ol:
        _marca!.paint(c, Offset(o.dx - fs * .3 - _marca!.width - fs * .22, o.dy));
      case Tb.tarefa:
        pintaCaixaTarefa(c, caixinha.shift(offset), _w.visto?.value ?? (b.feito ? 1 : 0));
      case _:
        if (_w.abreCita) _marca?.paint(c, Offset(offset.dx - 12 - _marca!.width, offset.dy + 1.5));
    }
    if (_w.faixa case (final a, final z)?) {
      final k = Paint()..color = _w.focado ? const Color(0x594f86de) : const Color(0x2616181d);
      if (b.r.semNada || a == z) {
        c.drawRect(Rect.fromLTWH(o.dx, o.dy, fs * .4, _alturaLinha), k);
      } else {
        for (final x in _tp.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: z))) {
          c.drawRect(x.toRect().shift(o), k);
        }
      }
    }
    pintaFundosDoTexto(c, _tp, b.r, o, _w.estilo.de(b).fontSize!);
    _tp.paint(c, o);
    _dica?.paint(c, o);
    if (_w.cursor != null && (_w.pisca?.value ?? true)) {
      c.drawRect(cursorEm(_w.cursor!.clamp(0, b.r.n)).shift(offset), Paint()..color = Cores.tinta);
    }
  }
}
