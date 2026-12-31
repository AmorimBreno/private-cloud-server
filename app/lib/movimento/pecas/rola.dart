import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import 'base.dart';

/// Número ou texto que rola só no trecho que mudou (`MOV.rola`). Número maior
/// sobe, menor desce; [direcao] (1 ou -1) força o sentido (nome de mês).
class Rola extends StatelessWidget {
  const Rola(this.texto, {super.key, this.estilo, this.direcao});

  final String texto;
  final TextStyle? estilo;
  final int? direcao;

  @override
  Widget build(BuildContext context) => _Rola(
    texto,
    DefaultTextStyle.of(context).style.merge(estilo),
    direcao,
    MediaQuery.textScalerOf(context),
    Directionality.maybeOf(context) ?? TextDirection.ltr,
    calmo(context) || !TickerMode.valuesOf(context).enabled,
  );
}

class _Rola extends LeafRenderObjectWidget {
  const _Rola(
    this.texto,
    this.estilo,
    this.direcao,
    this.escala,
    this.sentido,
    this.seco,
  );
  final String texto;
  final TextStyle estilo;
  final int? direcao;
  final TextScaler escala;
  final TextDirection sentido;
  final bool seco;

  @override
  RenderRola createRenderObject(BuildContext context) =>
      RenderRola(texto, estilo, escala, sentido)..seco = seco;

  @override
  void updateRenderObject(BuildContext context, RenderRola r) => r
    ..seco = seco
    ..veste(estilo, escala, sentido)
    ..muda(texto, direcao);
}

class _Faixa {
  _Faixa(this.texto, this.y);
  final String texto;
  double y;
}

/// Número no começo do texto, à moda do design ("1.234,5 GB" vale 1234.5).
double? _numero(String t) {
  final s = t.replaceAll('.', '').replaceFirst(',', '.');
  final m = RegExp(r'^\s*[+-]?(\d+(\.\d*)?|\.\d+)').firstMatch(s);
  return m == null ? null : double.tryParse(m[0]!.trim());
}

class RenderRola extends RenderBox {
  RenderRola(this._texto, this._estilo, this._escala, this._sentido) {
    _monta();
  }

  String _texto;
  TextStyle _estilo;
  TextScaler _escala;
  TextDirection _sentido;
  bool _seco = false;

  List<_Faixa> _fita = [];
  Mola? _mola;
  double _larguraMeio = 0;

  // Desenhos prontos: nenhum quadro calcula texto.
  TextPainter? _antes, _depois;
  List<TextPainter> _meio = [];

  String get texto => _texto;
  bool get anda => _mola != null;

  /// Trecho de cada faixa (o meio que mudou) e o quanto ela está fora do lugar.
  List<(String, double)> get faixas => [
    for (var i = 0; i < _fita.length; i++)
      (_meio[i].text!.toPlainText(), _fita[i].y - (_mola?.visto[0] ?? 0)),
  ];
  double get sobraDoFim => _mola?.visto[1] ?? 0;

  double get _linha => math.max(10, _escala.scale(_estilo.fontSize ?? 14) * .95);

  set seco(bool v) {
    _seco = v;
    if (v && _mola != null) _descansa();
  }

  void veste(TextStyle estilo, TextScaler escala, TextDirection sentido) {
    if (estilo == _estilo && escala == _escala && sentido == _sentido) return;
    _estilo = estilo;
    _escala = escala;
    _sentido = sentido;
    _descansa();
  }

  void muda(String novo, int? direcao) {
    if (novo == _texto) return;
    final velho = _texto;
    _texto = novo;
    if (_seco || !attached) {
      _descansa();
      return;
    }
    final m = _mola;
    var y = 0.0, vy = 0.0, dx = 0.0, vx = 0.0;
    if (m == null) {
      _fita = [_Faixa(velho, 0)];
    } else {
      [y, dx] = m.x;
      [vy, vx] = m.v;
      m.para();
    }
    final de = _numero(novo), ate = _numero(velho);
    final d = direcao ?? (de != null && ate != null && de < ate ? -1 : 1);
    final l = _linha;
    final w0 = m == null ? 0.0 : _larguraMeio;
    _fita = [
      for (final f in _fita)
        if ((f.y - y).abs() < l) f,
    ];
    _fita.add(_Faixa(novo, (_fita.isEmpty ? y : _fita.last.y) + d * l));
    _monta();
    final w = _meio.last.width;
    final wv = _meio.length > 1 ? _meio[_meio.length - 2].width : w;
    _larguraMeio = w;
    final sobra = dx + (w0 == 0 ? wv : w0) - w;
    final mola = _mola ??= Mola([0, 0], rigidez: Molas.numero)
      ..addListener(markNeedsPaint);
    mola.x.setAll(0, [y, sobra]);
    mola.visto.setAll(0, [y, sobra]);
    mola.vai([_fita.last.y, 0], v: [vy, vx]).then((chegou) {
      if (chegou && _mola == mola) _descansa();
    });
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  void _descansa() {
    _mola?.dispose();
    _mola = null;
    _fita = [];
    _monta();
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  TextPainter _pintor(String t) => TextPainter(
    text: TextSpan(text: t, style: _estilo),
    textDirection: _sentido,
    textScaler: _escala,
    maxLines: 1,
  )..layout();

  void _solta() {
    _antes?.dispose();
    _depois?.dispose();
    for (final p in _meio) {
      p.dispose();
    }
    _antes = _depois = null;
    _meio = [];
  }

  void _monta() {
    _solta();
    if (_fita.isEmpty) {
      _antes = _pintor(_texto);
      return;
    }
    final novo = _texto.characters.toList();
    final todos = [for (final f in _fita) f.texto.characters.toList()];
    final menor = todos.map((t) => t.length).reduce(math.min);
    var p = 0, s = 0;
    while (p < menor && todos.every((t) => t[p] == novo[p])) {
      p++;
    }
    while (s < menor - p &&
        todos.every((t) => t[t.length - 1 - s] == novo[novo.length - 1 - s])) {
      s++;
    }
    _antes = _pintor(novo.sublist(0, p).join());
    _meio = [for (final t in todos) _pintor(t.sublist(p, t.length - s).join())];
    _depois = s > 0 ? _pintor(novo.sublist(novo.length - s).join()) : null;
  }

  Size get _medida {
    final a = _antes!;
    return Size(
      a.width + (_meio.isEmpty ? 0 : _meio.last.width) + (_depois?.width ?? 0),
      a.height,
    );
  }

  @override
  void performLayout() => size = constraints.constrain(_medida);
  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_medida);
  @override
  double computeMinIntrinsicWidth(double height) => _medida.width;
  @override
  double computeMaxIntrinsicWidth(double height) => _medida.width;
  @override
  double computeMinIntrinsicHeight(double width) => _medida.height;
  @override
  double computeMaxIntrinsicHeight(double width) => _medida.height;
  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) =>
      _antes!.computeDistanceToActualBaseline(baseline);
  @override
  double computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _antes!.computeDistanceToActualBaseline(baseline);

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final antes = _antes!;
    antes.paint(canvas, offset);
    final mola = _mola;
    if (mola == null || _meio.isEmpty) return;
    final y = mola.visto[0], l = _linha;
    final x = offset.dx + antes.width;
    for (var i = 0; i < _meio.length; i++) {
      final q = _fita[i].y - y;
      final a = (1 - q.abs() / l * 1.15).clamp(0.0, 1.0);
      if (a <= 0) continue;
      final onde = Offset(x, offset.dy + q * .7);
      canvas.saveLayer(
        (onde & _meio[i].size).inflate(4),
        Paint()..color = Color.fromRGBO(0, 0, 0, a),
      );
      _meio[i].paint(canvas, onde);
      canvas.restore();
    }
    _depois?.paint(
      canvas,
      Offset(x + _meio.last.width + mola.visto[1], offset.dy),
    );
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..label = _texto
      ..textDirection = _sentido;
  }

  @override
  void detach() {
    if (_mola != null) _descansa();
    super.detach();
  }

  @override
  void dispose() {
    _mola?.dispose();
    _mola = null;
    _solta();
    super.dispose();
  }
}
