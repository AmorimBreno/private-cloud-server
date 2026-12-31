import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cores.dart';

/// A barra que se arrasta: a linha do filme ou, com [folhas], o miolo de um
/// livro deitado, com as folhas lidas na cor da obra e a fita na página.
class BarraFicha extends StatefulWidget {
  const BarraFicha({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.maximo,
    required this.texto,
    required this.tinta,
    required this.aoMexer,
    required this.aoSoltar,
    this.folhas,
    this.aoSegurar,
  });
  final String rotulo;
  final int valor, maximo;
  final String Function(int) texto;
  final TintaFicha tinta;
  final ValueChanged<int> aoMexer, aoSoltar;

  /// A cor da obra, para a barra de folhas.
  final int? folhas;
  final ValueChanged<bool>? aoSegurar;

  @override
  State<BarraFicha> createState() => _BarraFichaState();
}

class _BarraFichaState extends State<BarraFicha> with TickerProviderStateMixin {
  final _x = MolaSolta(230, 27), _abre = MolaSolta(260, 26), _gira = MolaSolta(190, 13);
  final _muda = ValueNotifier<int>(0);
  late final Ticker _relogio = createTicker(_quadro);
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 240, curva: const Cubic(.3, 1.4, .5, 1), valor: 1),
    Transicao(duracao: 240, curva: const Cubic(.3, 1.4, .5, 1), valor: 1),
  ]);
  Duration? _antes;
  int? _pega, _v;
  bool _dentro = false, _foco = false;

  int get _valor => _v ?? widget.valor;
  bool get _fo => widget.folhas != null;

  @override
  void initState() {
    super.initState();
    _x.x = _x.alvo = widget.valor / math.max(1, widget.maximo) * 1000;
  }

  @override
  void didUpdateWidget(BarraFicha old) {
    super.didUpdateWidget(old);
    if (_pega == null) _mira(widget.valor);
  }

  void _mira(int n) {
    _x.alvo = (n / math.max(1, widget.maximo)).clamp(0, 1) * 1000;
    if (calmo(context)) {
      _x
        ..x = _x.alvo
        ..v = 0;
      _muda.value++;
      return;
    }
    if (_fo && _pega != null) _gira.v += ((_x.alvo - _x.x) * -.3).clamp(-60, 60);
    _liga();
  }

  void _liga() {
    if (_relogio.isActive) return;
    _antes = null;
    _relogio.start();
  }

  void _quadro(Duration t) {
    final ms = _antes == null ? 0.0 : (t - _antes!).inMicroseconds / 1000;
    _antes = t;
    final a = _x.passo(ms), b = _abre.passo(ms), c = _gira.passo(ms);
    if (!a && !b && !c) _relogio.stop();
    _muda.value++;
  }

  void _abriu() {
    _abre.alvo = _pega != null ? 1 : (_dentro ? .45 : 0);
    if (calmo(context)) _abre.x = _abre.alvo;
    if (_fo) _liga();
    _t
      ..vai(0, _pega != null ? 1.25 : 1, seco: calmo(context))
      ..vai(1, _pega != null ? 1.2 : (_dentro ? 1.14 : 1), seco: calmo(context));
  }

  int _em(double x, double w) {
    final g = _fo ? 6.0 : 0.0;
    return (((x - g) / (w - 2 * g)).clamp(0, 1) * widget.maximo).round();
  }

  void _comeca(double x, double w) {
    _pega = widget.valor;
    widget.aoSegurar?.call(true);
    _abriu();
    _anda(x, w);
  }

  void _anda(double x, double w) {
    final n = _em(x, w);
    if (n == _v) return;
    _v = n;
    _mira(n);
    widget.aoMexer(n);
  }

  void _fim(bool vale) {
    final a = _pega, v = _v;
    if (a == null) return;
    setState(() => _pega = _v = null);
    _abriu();
    widget.aoSegurar?.call(false);
    if (vale && v != null && v != a) {
      widget.aoSoltar(v);
    } else {
      _mira(a);
      widget.aoMexer(a);
    }
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final d = {
      LogicalKeyboardKey.arrowRight: 1,
      LogicalKeyboardKey.arrowUp: 1,
      LogicalKeyboardKey.arrowLeft: -1,
      LogicalKeyboardKey.arrowDown: -1,
      LogicalKeyboardKey.pageUp: 10,
      LogicalKeyboardKey.pageDown: -10,
    }[e.logicalKey];
    if (d == null) return KeyEventResult.ignored;
    _soma(d * (HardwareKeyboard.instance.isShiftPressed ? 10 : 1));
    return KeyEventResult.handled;
  }

  void _soma(int d) => widget.aoSoltar((widget.valor + d).clamp(0, widget.maximo));

  @override
  void dispose() {
    _relogio.dispose();
    _t.dispose();
    _muda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth, h = _fo ? 62.0 : 44.0;
      return Semantics(
        slider: true,
        label: widget.rotulo,
        value: widget.texto(_valor),
        increasedValue: widget.texto(math.min(widget.maximo, _valor + 1)),
        decreasedValue: widget.texto(math.max(0, _valor - 1)),
        onIncrease: () => _soma(1),
        onDecrease: () => _soma(-1),
        child: Focus(
          onKeyEvent: _tecla,
          onFocusChange: (v) => setState(() => _foco = v),
          child: MouseRegion(
            cursor: _pega != null ? SystemMouseCursors.grabbing : (_fo ? SystemMouseCursors.grab : SystemMouseCursors.click),
            onEnter: (_) {
              _dentro = true;
              _abriu();
            },
            onExit: (_) {
              _dentro = false;
              _abriu();
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _pega != null || e.buttons != kPrimaryButton ? null : _comeca(e.localPosition.dx, w),
              onPointerMove: (e) => _pega == null ? null : _anda(e.localPosition.dx, w),
              onPointerUp: (_) => _fim(true),
              onPointerCancel: (_) => _fim(false),
              child: Anel(
                aceso: _foco && FocusManager.instance.highlightMode == FocusHighlightMode.traditional,
                raio: 12,
                // fica com o arrasto de lado, para a página não rolar junto
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onHorizontalDragUpdate: (_) {},
                  child: CustomPaint(
                    size: Size(w, h),
                    painter: _fo ? _Folhas(this, corDe(widget.folhas!)) : _Linha(this),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Linha extends CustomPainter {
  _Linha(this.e) : super(repaint: Listenable.merge([e._muda, e._t]));
  final _BarraFichaState e;

  @override
  void paint(Canvas canvas, Size s) {
    final t = e.widget.tinta, x = s.width * e._x.x / 1000;
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(0, 15, s.width, 14), const Radius.circular(7));
    canvas
      ..drawRRect(rr, Paint()..color = t.pele2)
      ..save()
      ..clipRRect(rr)
      ..drawRect(Rect.fromLTWH(0, 15, x, 14), Paint()..color = t.cheio)
      ..restore();
    final sx = e._t[0], sy = e._t[1];
    final p = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x, 22), width: 8 * sx, height: 30 * sy),
      const Radius.circular(9),
    );
    canvas
      ..drawRRect(p.inflate(4), Paint()..color = t.base)
      ..drawRRect(p, Paint()..color = t.texto);
  }

  @override
  bool shouldRepaint(_Linha old) => true;
}

class _Folhas extends CustomPainter {
  _Folhas(this.e, this.c) : super(repaint: e._muda);
  final _BarraFichaState e;
  final Color c;

  @override
  void paint(Canvas canvas, Size s) {
    const preto = Color(0xff000000);
    final w = s.width, ab = e._abre.x, a = 5.0, z = w - 5, l = z - a;
    final xm = a + 1 + (l - 2) * (e._x.x / 1000).clamp(0, 1), amp = 2.5 + 9 * ab, la = 9 + 14 * ab;
    const y0 = 6.0, y1 = 36.0;
    double des(double q, double k) {
      final r = q - xm;
      return (q + (r < 0 ? -1 : 1) * amp * k * math.exp(-r.abs() / la)).clamp(a, z);
    }

    void pol(List<Offset> p, Color cor) => canvas.drawPath(Path()..addPolygon(p, true), Paint()..color = cor);
    canvas.drawRect(Rect.fromLTRB(a, y0, z, y1), Paint()..color = mistura(c, preto, .5)); // o vão entre as folhas
    final e0 = des(xm - .01, .25), e1 = des(xm - .01, 1), d0 = des(xm + .01, .25), d1 = des(xm + .01, 1);
    pol([const Offset(5, y0), Offset(e0, y0), Offset(e1, y1), const Offset(5, y1)], e.widget.tinta.lida);
    pol([Offset(d0, y0), Offset(z, y0), Offset(z, y1), Offset(d1, y1)], papel);
    final n = (l / 3.2).round();
    for (var d = 0; d < 2; d++) {
      final p = Path();
      for (var i = 1; i < n; i++) {
        final q = a + l * i / n;
        if ((q > xm ? 1 : 0) != d) continue;
        p
          ..moveTo(des(q, .25), y0)
          ..lineTo(des(q, 1), y1);
      }
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = d == 1 ? const Color.fromRGBO(112, 90, 58, .36) : mistura(c, papel, .2).withValues(alpha: .6),
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(a, y0, z, y1),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, y0),
          const Offset(0, y1),
          const [Color.fromRGBO(30, 20, 10, .2), Color.fromRGBO(30, 20, 10, 0), Color.fromRGBO(30, 20, 10, .12)],
          const [0, .35, 1],
        ),
    );
    final capa = Paint()..color = mistura(c, preto, .1);
    const r = Radius.circular(3);
    canvas
      ..drawRRect(RRect.fromLTRBAndCorners(0, y0 - 3, 5, y1 + 3, topLeft: r, bottomLeft: r), capa)
      ..drawRRect(RRect.fromLTRBAndCorners(z, y0 - 3, w, y1 + 3, topRight: r, bottomRight: r), capa);
    final fw = 13 + 3 * ab, y2 = 53 + 5 * ab;
    final fita = Path()
      ..addPolygon([
        Offset(-fw / 2, 0),
        Offset(fw / 2, 0),
        Offset(fw / 2, y2),
        Offset(0, y2 - 6),
        Offset(-fw / 2, y2),
      ], true);
    canvas
      ..save()
      ..translate(xm.clamp(fw / 2, w - fw / 2), 1)
      ..rotate(e._gira.x.clamp(-16, 16) * math.pi / 180)
      ..drawPath(
        fita.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color.fromRGBO(20, 16, 30, .35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawPath(fita, Paint()..color = fitaDe(e.widget.folhas!))
      ..drawPath(
        fita,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(-fw / 2, 0),
            Offset(fw / 2, 0),
            const [Color.fromRGBO(0, 0, 0, .16), Color.fromRGBO(255, 255, 255, .22), Color.fromRGBO(0, 0, 0, .14)],
            const [0, .5, 1],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Folhas old) => true;
}
