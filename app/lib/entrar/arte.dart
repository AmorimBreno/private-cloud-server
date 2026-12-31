import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../comum/cores.dart';
import '../movimento/pecas/base.dart';

/// As duas gavetas com o selo de sinal, no desenho de 58×62 ampliado.
class ArteServidor extends StatefulWidget {
  const ArteServidor({super.key, required this.ligado, required this.buscando});

  /// O servidor respondeu.
  final bool ligado;
  final bool buscando;

  @override
  State<ArteServidor> createState() => _ArteState();
}

class _ArteState extends State<ArteServidor> with TickerProviderStateMixin {
  late final _brilho = ValorCss(this, widget.ligado ? 1 : 0);
  late final _pisca = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _anda();
  }

  @override
  void didUpdateWidget(ArteServidor v) {
    super.didUpdateWidget(v);
    _anda();
  }

  void _anda() {
    final seco = calmo(context);
    _brilho.vai(widget.ligado ? 1 : 0, ms: 500, curva: Curves.ease, pula: seco);
    if (widget.buscando && !seco) {
      if (!_pisca.isAnimating) _pisca.repeat();
    } else {
      _pisca.reset();
    }
  }

  @override
  void dispose() {
    _brilho.dispose();
    _pisca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size(150, 160),
        painter: _Gavetas(widget.ligado, widget.buscando, _brilho, _pisca),
      ),
    ),
  );
}

const _verde = Color(0xff4bb08a);

class _Gavetas extends CustomPainter {
  _Gavetas(this.ligado, this.buscando, this.brilho, this.pisca)
    : super(repaint: Listenable.merge([brilho, pisca]));
  final bool ligado, buscando;
  final ValorCss brilho;
  final Animation<double> pisca;

  /// 1 → .35 → 1, com `ease` em cada metade.
  double get _luz {
    final t = pisca.value * 2;
    return t <= 1
        ? 1 - .65 * curvaEase.transform(t)
        : .35 + .65 * curvaEase.transform(t - 1);
  }

  static RRect _caixa(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(2.586);
    if (brilho.value > 0) {
      const area = Rect.fromLTWH(-1, 40, 60, 26);
      // o desfoque é igual nos dois eixos: vai na camada, não no círculo
      // achatado
      canvas.saveLayer(
        area.inflate(15),
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
      );
      canvas.translate(area.center.dx, area.center.dy);
      canvas.scale(1, 26 / 60);
      canvas.drawCircle(
        Offset.zero,
        30,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, 30, [
            _verde.withValues(alpha: .4 * brilho.value),
            _verde.withValues(alpha: 0),
          ]),
      );
      canvas.restore();
    }
    _gavetas(canvas);
    _selo(canvas);
  }

  void _gavetas(Canvas canvas) {
    canvas.save();
    canvas.translate(2, 10);
    canvas.scale(48 / 56);
    // drop-shadow(0 3px 5px), em medida de tela antes da ampliação
    final sombra = Paint()
      ..color = const Color.fromRGBO(30, 34, 50, .09)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5 * 56 / 48);
    for (final y in const [5.0, 30.0]) {
      canvas.drawRRect(
        _caixa(4, y, 48, 21, 8).shift(const Offset(0, 3 * 56 / 48)),
        sombra,
      );
    }
    final traco = Paint()..style = PaintingStyle.stroke;
    for (final y in const [5.0, 30.0]) {
      canvas.drawRRect(
        _caixa(4, y, 48, 21, 8),
        Paint()..color = const Color.fromRGBO(255, 255, 255, .72),
      );
      canvas.drawRRect(
        _caixa(4, y, 48, 21, 8),
        traco
          ..strokeWidth = 1.5
          ..color = const Color(0xffffffff),
      );
      canvas.drawRRect(
        _caixa(4.75, y + .75, 46.5, 19.5, 7.3),
        traco
          ..strokeWidth = 1
          ..color = const Color.fromRGBO(22, 24, 29, .16),
      );
      final led = ligado || buscando ? _verde : const Color(0xffc3c8d2);
      canvas.drawCircle(
        Offset(16, y + 10.5),
        2.6,
        Paint()..color = led.withValues(alpha: buscando ? _luz : 1),
      );
      canvas.drawRRect(
        _caixa(26, y + 8.5, 19, 4, 2),
        Paint()..color = const Color.fromRGBO(22, 24, 29, .12),
      );
    }
    canvas.restore();
  }

  void _selo(Canvas canvas) {
    // 24 de miolo mais o fio de 1: o CSS soma a borda à caixa
    const centro = Offset(49, 13);
    canvas.drawCircle(
      centro + const Offset(0, 1),
      13,
      Paint()
        ..color = const Color.fromRGBO(30, 34, 50, .14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawCircle(
      centro,
      13,
      Paint()..color = const Color.fromRGBO(255, 255, 255, .9),
    );
    canvas.drawCircle(
      centro,
      12.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xffffffff),
    );
    canvas.save();
    canvas.translate(centro.dx - 7.5, centro.dy - 7.5);
    canvas.scale(15 / 24);
    final cor = ligado ? _verde : Cores.icone2;
    final onda = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = cor;
    for (final p in [
      Path()
        ..moveTo(2.5, 9.2)
        ..relativeArcToPoint(
          const Offset(19, 0),
          radius: const Radius.circular(14),
        ),
      Path()
        ..moveTo(5.6, 12.6)
        ..relativeArcToPoint(
          const Offset(12.8, 0),
          radius: const Radius.circular(9.4),
        ),
      Path()
        ..moveTo(8.8, 16)
        ..relativeArcToPoint(
          const Offset(6.4, 0),
          radius: const Radius.circular(4.7),
        ),
    ]) {
      canvas.drawPath(p, onda);
    }
    canvas.drawCircle(const Offset(12, 19.6), 1.6, Paint()..color = cor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Gavetas v) =>
      v.ligado != ligado || v.buscando != buscando;
}
