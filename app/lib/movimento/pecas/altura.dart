import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import 'base.dart';

/// Abre e fecha um bloco (`MOV.altura`). O layout muda uma vez só (ao abrir,
/// no começo; ao fechar, no fim); o bloco é recortado e o que vem depois
/// desliza preso à mesma borda.
///
/// Para os irmãos seguintes acompanharem, o [Altura] precisa ser filho direto
/// de uma [ColunaAltura]; o espaço até o próximo vai dentro do [child].
class Altura extends StatefulWidget {
  const Altura({super.key, required this.aberto, required this.child});
  final bool aberto;
  final Widget child;

  @override
  State<Altura> createState() => _AlturaState();
}

class _AlturaState extends State<Altura> {
  late bool _montado = widget.aberto;

  void _fechou() {
    if (mounted && !widget.aberto) setState(() => _montado = false);
  }

  @override
  Widget build(BuildContext context) {
    final seco = calmo(context) || !TickerMode.valuesOf(context).enabled;
    if (widget.aberto) _montado = true;
    if (!widget.aberto && seco) _montado = false;
    return _Bloco(
      aberto: widget.aberto,
      seco: seco,
      aoFechar: _fechou,
      child: _montado
          ? ExcludeFocus(
              excluding: !widget.aberto,
              child: IgnorePointer(
                ignoring: !widget.aberto,
                child: widget.child,
              ),
            )
          : null,
    );
  }
}

class _Bloco extends SingleChildRenderObjectWidget {
  const _Bloco({
    required this.aberto,
    required this.seco,
    required this.aoFechar,
    super.child,
  });
  final bool aberto;
  final bool seco;
  final VoidCallback aoFechar;

  @override
  RenderBlocoAltura createRenderObject(BuildContext context) =>
      RenderBlocoAltura(aberto, aoFechar)..seco = seco;

  @override
  void updateRenderObject(BuildContext context, RenderBlocoAltura r) => r
    ..aoFechar = aoFechar
    ..seco = seco
    ..aberto = aberto;
}

class RenderBlocoAltura extends RenderProxyBox {
  RenderBlocoAltura(this._aberto, this.aoFechar);

  bool _aberto;
  bool seco = false;
  VoidCallback aoFechar;
  Mola? _mola;
  bool _abrindo = false;

  /// Altura do bloco inteiro, medida no layout.
  double cheia = 0;

  final _cr = LayerHandle<ClipRectLayer>();
  final _op = LayerHandle<OpacityLayer>();

  /// Altura à vista neste quadro.
  double get altura => _mola?.visto[0] ?? (_aberto ? cheia : 0);

  /// Quanto o que vem depois sobe em relação ao lugar no layout.
  double get deslocamento => _mola == null ? 0 : altura - cheia;

  bool get anda => _mola?.anda ?? false;

  set aberto(bool v) {
    if (v == _aberto) return;
    _aberto = v;
    if (seco) {
      _solta();
    } else if (v) {
      if (_mola == null) {
        _abrindo = true;
      } else {
        _vai(cheia);
      }
    } else {
      _abrindo = false;
      if (cheia > 0) {
        _mola ??= _nova(cheia);
        _vai(0);
      }
    }
    markNeedsLayout();
  }

  Mola _nova(double de) =>
      Mola([de], rigidez: Molas.altura)..addListener(markNeedsPaint);

  void _vai(double para) {
    final m = _mola!;
    m.vai([para]).then((chegou) {
      if (!chegou || _mola != m) return;
      if (_aberto) {
        _solta();
      } else {
        aoFechar();
      }
    });
  }

  void _solta() {
    _abrindo = false;
    _mola?.dispose();
    _mola = null;
    if (attached) markNeedsPaint();
  }

  @override
  void performLayout() {
    if (child == null) {
      size = constraints.constrain(Size.zero);
      cheia = 0;
      if (_mola != null) {
        _mola!.dispose();
        _mola = null;
      }
      return;
    }
    super.performLayout();
    cheia = size.height;
    if (_abrindo) {
      _abrindo = false;
      _mola = _nova(0);
      _vai(cheia);
    } else if (_mola != null && _aberto && _mola!.alvo[0] != cheia) {
      _vai(cheia);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_mola == null) {
      _cr.layer = null;
      _op.layer = null;
      super.paint(context, offset);
      return;
    }
    final h = altura;
    final a = cheia == 0 ? 0.0 : (h / cheia * 1.6 - .1).clamp(0.0, 1.0);
    if (a == 0 || h <= 0) return;
    void recorta(PaintingContext c, Offset o) {
      _cr.layer = c.pushClipRect(
        needsCompositing,
        o,
        Rect.fromLTRB(-40, 0, size.width + 40, h),
        super.paint,
        oldLayer: _cr.layer,
      );
    }

    _op.layer = context.pushOpacity(
      offset,
      (a * 255).round(),
      recorta,
      oldLayer: _op.layer,
    );
  }

  @override
  void detach() {
    // fora da árvore não há mais o que animar
    _solta();
    super.detach();
  }

  @override
  void dispose() {
    _mola?.dispose();
    _mola = null;
    _cr.layer = null;
    _op.layer = null;
    super.dispose();
  }
}

/// Uma [Column] em que o que vem depois de um [Altura] desliza junto com ele.
class ColunaAltura extends Column {
  const ColunaAltura({
    super.key,
    super.mainAxisAlignment,
    super.mainAxisSize = MainAxisSize.min,
    super.crossAxisAlignment,
    super.children,
  });

  @override
  RenderFlex createRenderObject(BuildContext context) => _RenderColuna(
    direction: direction,
    mainAxisAlignment: mainAxisAlignment,
    mainAxisSize: mainAxisSize,
    crossAxisAlignment: crossAxisAlignment,
    textDirection: getEffectiveTextDirection(context),
    verticalDirection: verticalDirection,
    textBaseline: textBaseline,
    clipBehavior: clipBehavior,
    spacing: spacing,
  );
}

class _RenderColuna extends RenderFlex {
  _RenderColuna({
    super.direction,
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
    super.spacing,
  });

  /// Cada filho com o deslocamento que os blocos anteriores lhe dão.
  List<(RenderBox, Offset)> get _filhos {
    final l = <(RenderBox, Offset)>[];
    var sobe = 0.0;
    for (var f = firstChild; f != null; f = childAfter(f)) {
      final p = (f.parentData! as FlexParentData).offset;
      l.add((f, p.translate(0, sobe)));
      if (f is RenderBlocoAltura) sobe += f.deslocamento;
    }
    return l;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final (f, o) in _filhos) {
      context.paintChild(f, offset + o);
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    for (final (f, o) in _filhos) {
      if (f == child) transform.translateByDouble(o.dx, o.dy, 0, 1);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final (f, o) in _filhos.reversed) {
      final bateu = result.addWithPaintOffset(
        offset: o,
        position: position,
        hitTest: (r, p) => f.hitTest(r, position: p),
      );
      if (bateu) return true;
    }
    return false;
  }
}
