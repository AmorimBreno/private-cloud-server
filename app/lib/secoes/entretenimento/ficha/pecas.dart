import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cores.dart';

/// Episódios ou volumes em fila. A de baixo do ponteiro cresce e empurra as
/// vizinhas; o que muda se enche em cadeia. Tudo é um desenho só.
class TiraPecas extends StatefulWidget {
  const TiraPecas({
    super.key,
    required this.nome,
    required this.cheio,
    required this.lancadas,
    required this.proxima,
    required this.tinta,
    required this.altura,
    required this.aoTocar,
    this.futura,
    this.alvo,
  });

  /// "Episódio" ou "Volume".
  final String nome;

  /// De 0 a 1 em cada peça.
  final List<double> cheio;
  final int lancadas;

  /// A peça marcada como a seguinte (1 em diante), ou 0.
  final int proxima;
  final TintaFicha tinta;
  final double altura;
  final ValueChanged<int> aoTocar;

  /// Quando sai o que ainda não saiu.
  final String? futura;

  /// Até onde ficaria cheio tocando em cada peça: mostra o que ganha e o que perde.
  final int Function(int)? alvo;

  static const vao = 6.0;

  /// Colunas para [n] peças em [w]: até 6 linhas, sem deixar a peça estreita demais.
  static int colunas(int n, double w) {
    var l = 1;
    double larga(int l) => (w - ((n / l).ceil() - 1) * vao) / (n / l).ceil();
    while (l < 6 && larga(l) < 42) {
      l++;
    }
    while (larga(l) < 30 && (n / l).ceil() > 1) {
      l++;
    }
    return math.max(1, (n / l).ceil());
  }

  @override
  State<TiraPecas> createState() => _TiraPecasState();
}

class _TiraPecasState extends State<TiraPecas> with SingleTickerProviderStateMixin {
  // 3 por peça: cheio, escala, empurrão
  late final _t = TransicoesCss(this, []);
  final _foco = FocusNode(debugLabel: 'peças');
  int _em = -1, _cursor = -1;
  bool _comFoco = false;
  late List<double> _antes = widget.cheio;

  @override
  void initState() {
    super.initState();
    _mede();
    for (final (i, v) in widget.cheio.indexed) {
      _t.vai(i * 3, v, seco: true);
    }
  }

  void _mede() => _t.mede(
    widget.cheio.length * 3,
    (i) => switch (i % 3) {
      0 => Transicao(duracao: 340, curva: const Cubic(.3, .9, .3, 1)),
      1 => Transicao(duracao: 320, curva: const Cubic(.25, 1.25, .4, 1), valor: 1),
      _ => Transicao(duracao: 320, curva: const Cubic(.25, 1.25, .4, 1)),
    },
  );

  @override
  void didUpdateWidget(TiraPecas old) {
    super.didUpdateWidget(old);
    _mede();
    final de = _antes.where((v) => v >= 1).length, para = widget.cheio.where((v) => v >= 1).length;
    for (final (i, v) in widget.cheio.indexed) {
      if (i < _antes.length && _antes[i] == v) continue;
      final double atraso = ((para >= de ? i - de : de - i - 1) * 26).clamp(0, 320).toDouble();
      _t.troca(
        i * 3,
        v,
        duracao: 340,
        atraso: atraso,
        curva: const Cubic(.3, .9, .3, 1),
        seco: calmo(context),
      );
    }
    _antes = widget.cheio;
  }

  @override
  void dispose() {
    _foco.dispose();
    _t.dispose();
    super.dispose();
  }

  void _passa(int i, double larg, int cols) {
    if (i == _em) return;
    setState(() => _em = i);
    final s = 1 + math.min(.13, 9 / larg), a = larg * (s - 1) / 2, linha = i < 0 ? -1 : i ~/ cols;
    for (var j = 0; j < widget.cheio.length; j++) {
      final na = linha == j ~/ cols;
      _t
        ..vai(j * 3 + 1, (na && j == i ? s : 1.0).toDouble(), seco: calmo(context))
        ..vai(j * 3 + 2, !na || j == i ? 0.0 : (j < i ? -a : a), seco: calmo(context));
    }
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final n = widget.cheio.length, k = e.logicalKey;
    final d = k == LogicalKeyboardKey.arrowRight ? 1 : (k == LogicalKeyboardKey.arrowLeft ? -1 : 0);
    if (d != 0) {
      setState(() => _cursor = (_cursor + d).clamp(0, n - 1));
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent &&
        (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.space)) {
      if (_cursor >= 0 && _cursor < widget.lancadas) widget.aoTocar(_cursor + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final n = widget.cheio.length, w = c.maxWidth, cols = TiraPecas.colunas(n, w), h = widget.altura;
      const vao = TiraPecas.vao;
      final larg = (w - (cols - 1) * vao) / cols, linhas = (n / cols).ceil();
      int em(Offset p) {
        final x = p.dx ~/ (larg + vao), y = p.dy ~/ (h + vao), i = y * cols + x;
        return p.dx < 0 || p.dy < 0 || x >= cols || i >= n || p.dy > linhas * (h + vao) ? -1 : i;
      }

      return Focus(
        focusNode: _foco,
        onKeyEvent: _tecla,
        onFocusChange: (v) => setState(() {
          _comFoco = v && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
          if (v && _cursor < 0) _cursor = math.max(0, widget.proxima - 1);
        }),
        child: MouseRegion(
          cursor: _em >= 0 && _em < widget.lancadas ? SystemMouseCursors.click : MouseCursor.defer,
          onHover: (e) => _passa(em(e.localPosition), larg, cols),
          onExit: (_) => _passa(-1, larg, cols),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (d) {
              final i = em(d.localPosition);
              if (i >= 0 && i < widget.lancadas) widget.aoTocar(i + 1);
            },
            child: CustomPaint(
              size: Size(w, linhas * h + (linhas - 1) * vao),
              painter: _Pecas(this, cols, larg, h, _em, _comFoco ? _cursor : -1),
            ),
          ),
        ),
      );
    },
  );
}

class _Pecas extends CustomPainter {
  _Pecas(this.e, this.cols, this.larg, this.h, this.em, this.cursor) : w = e.widget, super(repaint: e._t);
  final _TiraPecasState e;
  final TiraPecas w;
  final int cols, em, cursor;
  final double larg, h;

  Rect _onde(int i) =>
      Rect.fromLTWH(i % cols * (larg + TiraPecas.vao), i ~/ cols * (h + TiraPecas.vao), larg, h);

  static final _numeros = <(int, Color), TextPainter>{};
  static TextPainter _numero(int n, Color c) {
    if (_numeros.length > 600) {
      for (final p in _numeros.values) {
        p.dispose();
      }
      _numeros.clear();
    }
    return _numeros[(n, c)] ??= TextPainter(
      text: TextSpan(text: '$n', style: figtree(14, peso: 700, cor: c)),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = w.tinta, n = w.cheio.length;
    final inteiras = w.cheio.where((v) => v >= 1).length;
    final alvo = em >= 0 && em < w.lancadas ? w.alvo?.call(em + 1) : null;
    for (var i = 0; i < n; i++) {
      final r = _onde(i), rr = RRect.fromRectAndRadius(r, const Radius.circular(11));
      final esc = e._t[i * 3 + 1], dx = e._t[i * 3 + 2], cheio = e._t[i * 3];
      canvas
        ..save()
        ..translate(r.center.dx + dx, r.center.dy)
        ..scale(esc)
        ..translate(-r.center.dx, -r.center.dy);
      if (i >= w.lancadas) {
        canvas
          ..save()
          ..clipRRect(rr);
        final p = Paint()
          ..color = t.pele
          ..strokeWidth = 1.5;
        for (var x = r.left - r.height; x < r.right + r.height; x += 7 / math.sin(55 * math.pi / 180)) {
          canvas.drawLine(Offset(x, r.top), Offset(x + r.height / math.tan(55 * math.pi / 180), r.bottom), p);
        }
        canvas
          ..restore()
          ..drawRRect(
            rr.deflate(.5),
            Paint()
              ..color = t.pele
              ..style = PaintingStyle.stroke,
          );
      } else {
        final ganha = alvo != null && i >= inteiras && i < alvo, perde = alvo != null && i < inteiras && i >= alvo;
        canvas.drawRRect(rr, Paint()..color = ganha || (alvo == null && em == i) ? t.pele2 : t.pele);
        if (cheio > .001) {
          canvas
            ..save()
            ..clipRRect(rr)
            ..drawRect(
              r.translate(r.width * 1.03 * (cheio - 1), 0),
              Paint()..color = t.cheio.withValues(alpha: perde ? .55 : 1),
            )
            ..restore();
        }
        if (w.proxima == i + 1) {
          canvas.drawRRect(
            rr.deflate(1),
            Paint()
              ..color = t.texto
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
      final cor = i >= w.lancadas ? t.segundo : (cheio > .6 ? t.sobreCheio : t.texto);
      if (r.width >= 14) {
        final p = _numero(i + 1, cor);
        p.paint(canvas, r.center - Offset(p.width / 2, p.height / 2));
      }
      canvas.restore();
      if (cursor == i) {
        canvas.drawRRect(
          rr.inflate(3),
          Paint()
            ..color = t.texto
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (_) => [
    for (var i = 0; i < w.cheio.length; i++)
      CustomPainterSemantics(
        rect: _onde(i),
        properties: SemanticsProperties(
          button: true,
          textDirection: TextDirection.ltr,
          enabled: i < w.lancadas,
          selected: w.cheio[i] >= 1,
          label: i < w.lancadas
              ? '${w.nome} ${i + 1}'
              : '${w.nome} ${i + 1}, ainda não saiu${w.futura == null ? '' : ', sai ${w.futura}'}',
          onTap: i < w.lancadas ? () => w.aoTocar(i + 1) : null,
        ),
      ),
  ];

  @override
  bool shouldRepaint(_Pecas old) =>
      old.w != w || old.em != em || old.cursor != cursor || old.cols != cols || old.larg != larg;
  @override
  bool shouldRebuildSemantics(_Pecas old) => old.w != w || old.larg != larg || old.cols != cols;
}
