import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import 'base.dart';

/// Escala em que um botão de [largura] para quando afundado: nunca mais que
/// 14 px no total, para o botão largo não parecer mole.
double fundoDoToque(double largura, [double fundo = .96]) =>
    math.max(fundo, 1 - 14 / math.max(1, largura));

/// Afunda com o dedo e volta com o embalo (`MOV.toque`).
///
/// Não disputa o gesto: o filho continua recebendo o clique. Solto, usa a mola
/// [Molas.soltaToque]; apertar de novo no meio continua de onde está.
class Toque extends StatefulWidget {
  const Toque({
    super.key,
    required this.child,
    this.fundo = .96,
    this.ativo = true,
  });

  final Widget child;

  /// Escala mínima; o design usa .96, .97 e .94.
  final double fundo;
  final bool ativo;

  @override
  State<Toque> createState() => ToqueState();
}

class ToqueState extends State<Toque> {
  final mola = Mola([1], rigidez: Molas.toque, eps: .0005);
  int? _dedo;
  Offset _onde = Offset.zero;

  double get escala => mola.visto[0];

  void _desce(PointerDownEvent e) {
    if (!widget.ativo || _dedo != null || e.buttons != kPrimaryButton) return;
    _dedo = e.pointer;
    _onde = e.position;
    final f = fundoDoToque(context.size?.width ?? 1, widget.fundo);
    mola.vai(
      [f],
      v: [math.min(mola.v[0], -.5 * (1 - f) / .04)],
      rigidez: Molas.toque,
      semMovimento: calmo(context),
    );
  }

  void _sobe(PointerEvent e) {
    if (e.pointer != _dedo) return;
    _dedo = null;
    mola.vai([1], rigidez: Molas.soltaToque, semMovimento: calmo(context));
  }

  // Na tela de toque, arrastar é rolar: o botão se solta.
  void _move(PointerMoveEvent e) {
    if (e.pointer == _dedo &&
        e.kind != PointerDeviceKind.mouse &&
        (e.position - _onde).distance > kTouchSlop) {
      _sobe(e);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      _dedo = null;
      if (mola.anda || mola.x[0] != 1) {
        mola.vai([1], semMovimento: true);
      }
    }
  }

  @override
  void dispose() {
    mola.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _desce,
    onPointerUp: _sobe,
    onPointerCancel: _sobe,
    onPointerMove: _move,
    child: Movido(
      repinta: mola,
      transforma: (s) => escala == 1
          ? null
          : matrizCss(sx: escala, centro: s.center(Offset.zero)),
      child: widget.child,
    ),
  );
}
