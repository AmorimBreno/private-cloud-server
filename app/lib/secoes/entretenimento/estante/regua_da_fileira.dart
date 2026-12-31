import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/estante.dart' show Estante, ItemFila;
import '../../../cena/lente.dart';
import '../../../cena/motor.dart';
import '../../../cena/obra.dart';
import '../../../comum/cores.dart';
import '../../../comum/tipo.dart';

/// A fileira inteira em miniatura, com a janela do que está à vista. Quando
/// não cabe na tela, ela desliza junto com a posição.
class ReguaDaFileira extends StatefulWidget {
  const ReguaDaFileira({super.key, required this.motor});
  final MotorEstante motor;

  @override
  State<ReguaDaFileira> createState() => _ReguaDaFileiraState();
}

class _ReguaDaFileiraState extends State<ReguaDaFileira> {
  final FocusNode _foco = FocusNode(debugLabel: 'fileira');
  bool _pega = false;
  Estante get b => widget.motor.aberta;

  static const _nomes = ['Terminados', 'Lendo', 'Na fila'];
  static final List<TextPainter> _textos = [
    for (final n in _nomes)
      TextPainter(
        text: TextSpan(
          text: n,
          style: figtree(12, peso: 500, cor: Cores.apagado, altura: 16 / 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  @override
  void initState() {
    super.initState();
    b.larguraDoNome = [for (final t in _textos) t.width];
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  void _vai(Offset p, double largura) {
    if (b.fila.isEmpty) return;
    b.vai(b.indiceNaRegua(p.dx + deslize(b, largura)));
    widget.motor.acorda();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (d == 0) return KeyEventResult.ignored;
    b.vai(b.rumo + d);
    widget.motor.acorda();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, l) {
      final w = math.min(l.maxWidth, b.larguraRegua.roundToDouble());
      final f = b.foco, k = b.rumo, n = b.fila.length;
      return Center(
        child: SizedBox(
          width: w,
          height: 48,
          child: Focus(
            focusNode: _foco,
            onKeyEvent: _tecla,
            child: Semantics(
              slider: true,
              label: 'Fileira inteira',
              value: f?.obra.titulo ?? '',
              increasedValue: k + 1 < n ? b.fila[k + 1].obra.titulo : null,
              decreasedValue: k > 0 ? b.fila[k - 1].obra.titulo : null,
              onIncrease: k + 1 < n ? () => _pula(1) : null,
              onDecrease: k > 0 ? () => _pula(-1) : null,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (e.buttons & kPrimaryButton == 0) return;
                    _pega = true;
                    _vai(e.localPosition, w);
                  },
                  onPointerMove: (e) {
                    if (_pega) _vai(e.localPosition, w);
                  },
                  onPointerUp: (_) => _pega = false,
                  onPointerCancel: (_) => _pega = false,
                  child: ListenableBuilder(
                    listenable: _foco,
                    builder: (_, _) => CustomPaint(
                      size: Size(w, 48),
                      painter: _PintorDaRegua(
                        widget.motor,
                        _textos,
                        foco:
                            _foco.hasPrimaryFocus &&
                            FocusManager.instance.highlightMode ==
                                FocusHighlightMode.traditional,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  void _pula(int d) {
    b.vai(b.rumo + d);
    widget.motor.acorda();
  }
}

/// Quanto da régua ficou para trás quando ela é maior que a tela.
double deslize(Estante b, double largura) {
  final sobra = b.larguraRegua - largura;
  if (sobra <= 1) return 0;
  final j = b.larguraJanela, util = b.larguraRegua - j;
  return sobra * prende((b.xDaJanela - j / 2) / math.max(1, util), 0, 1);
}

class _PintorDaRegua extends CustomPainter {
  _PintorDaRegua(this.motor, this.textos, {required this.foco})
    : super(repaint: motor.quadros);
  final MotorEstante motor;
  final List<TextPainter> textos;
  final bool foco;

  static final Paint _tinta = Paint();
  static const _sombra = [
    BoxShadow(color: Color.fromRGBO(30, 34, 50, .07), spreadRadius: 1),
    BoxShadow(
      color: Color.fromRGBO(30, 34, 50, .13),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final b = motor.aberta;
    if (motor.modo != ModoEstante.fileira || b.fila.isEmpty) return;
    final x0 = deslize(b, size.width), meia = b.larguraJanela / 2;
    final xj = b.xDaJanela;
    canvas.save();
    if (b.larguraRegua > size.width + 1) {
      canvas.clipRect(
        Rect.fromLTRB(-12, -12, size.width + 12, size.height + 12),
      );
    }
    canvas.translate(-x0, 0);
    final jan = RRect.fromRectAndRadius(
      Rect.fromLTWH(xj - meia, 0, meia * 2, 34),
      const Radius.circular(10),
    );
    for (final s in _sombra) {
      canvas.drawRRect(
        jan.shift(s.offset).inflate(s.spreadRadius),
        s.toPaint(),
      );
    }
    canvas
      ..drawRRect(jan, _tinta..color = const Color.fromRGBO(255, 255, 255, .66))
      ..drawRRect(
        jan.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color.fromRGBO(255, 255, 255, .95),
      );
    // Só os riscos que cabem na tela.
    var a = 0, z = b.fila.length;
    while (a < z) {
      final m = (a + z) >> 1;
      if (b.fila[m].m1 < x0 - 12) {
        a = m + 1;
      } else {
        z = m;
      }
    }
    for (var k = a; k < b.fila.length; k++) {
      final i = b.fila[k];
      if (i.m0 > x0 + size.width + 12) break;
      _riscos(canvas, b, i, (b.xNaRegua(i) - xj).abs() < meia + 6);
    }
    for (var g = 0; g < 3; g++) {
      final x = b.inicioDoGrupo[g];
      if (x == null) continue;
      // O nome acompanha o grupo até onde ele vai.
      final fim = _fimDoGrupo(b, g) - textos[g].width;
      final px = prende(x0 + 10, x, math.max(x, fim));
      if (px > x0 + size.width || px + textos[g].width < x0) continue;
      textos[g].paint(canvas, Offset(px, 32));
    }
    canvas.restore();
    if (foco) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).inflate(1),
          const Radius.circular(14),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Cores.tinta,
      );
    }
  }

  static double _fimDoGrupo(Estante b, int g) {
    for (var h = g + 1; h < 3; h++) {
      if (b.inicioDoGrupo[h] case final x?) return x - 22;
    }
    return b.fila.last.m1;
  }

  void _riscos(Canvas c, Estante b, ItemFila i, bool dentro) {
    final o = i.obra, eu = identical(i, b.foco), v = i.volumeAlvo.round();
    final h = (24 * o.altura * o.altura).roundToDouble();
    final w = o.volumes != null ? 4.0 : 8.0;
    final cor = luzDaCor(o.cor) > .75 ? misturaCor(o.cor, 0x5a3c1e, .3) : o.cor;
    _tinta.color = Color(0xff000000 | cor).withValues(alpha: dentro ? 1 : .5);
    for (final x in i.caixas) {
      final alto = h * (eu && (o.volumes == null || x.j == v) ? 1.22 : 1);
      c.drawRRect(
        RRect.fromLTRBAndCorners(
          x.mx,
          30 - alto,
          x.mx + w,
          30,
          topLeft: const Radius.circular(1.5),
          topRight: const Radius.circular(1.5),
        ),
        _tinta,
      );
    }
  }

  @override
  bool shouldRepaint(_PintorDaRegua velho) =>
      velho.motor != motor || velho.foco != foco;
}
