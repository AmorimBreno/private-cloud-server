import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Dois pedaços lado a lado com a mesma altura: o da direita diz a largura
/// dele, o da esquerda fica com o resto.
class LadoALado extends MultiChildRenderObjectWidget {
  LadoALado({super.key, required Widget esquerda, required Widget direita, required this.larguraMax, this.fixa = false})
    : super(children: [esquerda, direita]);
  final double larguraMax;
  final bool fixa;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLado(larguraMax, fixa);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderLado)
    ..larguraMax = larguraMax
    ..fixa = fixa
    ..markNeedsLayout();
}

class _Dados extends ContainerBoxParentData<RenderBox> {}

class _RenderLado extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _Dados>, RenderBoxContainerDefaultsMixin<RenderBox, _Dados> {
  _RenderLado(this.larguraMax, this.fixa);
  double larguraMax;
  bool fixa;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Dados) child.parentData = _Dados();
  }

  @override
  void performLayout() {
    final w = constraints.maxWidth, e = firstChild!, d = lastChild!;
    d.layout(BoxConstraints(minWidth: fixa ? larguraMax : 0, maxWidth: larguraMax), parentUsesSize: true);
    final wd = d.size.width;
    e.layout(BoxConstraints(minWidth: w - wd, maxWidth: w - wd, minHeight: d.size.height), parentUsesSize: true);
    // a folga cobre a sobra de arredondamento da segunda conta
    final h = math.max(e.size.height, d.size.height) + .01;
    if (e.size.height != h) e.layout(BoxConstraints.tight(Size(w - wd, h)), parentUsesSize: true);
    if (d.size.height != h) d.layout(BoxConstraints.tight(Size(wd, h)), parentUsesSize: true);
    (d.parentData! as _Dados).offset = Offset(w - wd, 0);
    size = Size(w, h);
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Coluna que só mostra o que cabe inteiro na altura; o que passa some, nunca
/// aparece pela metade. Com [ultimoEmbaixo], o último encosta no fundo.
class ColunaInteira extends MultiChildRenderObjectWidget {
  const ColunaInteira({super.key, this.vao = 5, this.ultimoEmbaixo = false, super.children});
  final double vao;
  final bool ultimoEmbaixo;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInteira(vao, ultimoEmbaixo);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderInteira)
    ..vao = vao
    ..embaixo = ultimoEmbaixo
    ..markNeedsLayout();
}

class _RenderInteira extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Dados> {
  _RenderInteira(this.vao, this.embaixo);
  double vao;
  bool embaixo;
  int _cabem = 0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Dados) child.parentData = _Dados();
  }

  @override
  void performLayout() {
    final w = constraints.maxWidth, h = constraints.maxHeight;
    var y = 0.0;
    _cabem = 0;
    var cheio = false;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      c.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
      if (cheio || y + c.size.height > h + .01) {
        cheio = true;
        continue;
      }
      final ultimo = embaixo && c == lastChild && h.isFinite;
      (c.parentData! as _Dados).offset = Offset(0, ultimo ? h - c.size.height : y);
      y += c.size.height + vao;
      _cabem++;
    }
    size = constraints.constrain(Size(w, h.isFinite ? h : math.max(0, y - vao)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var c = firstChild;
    for (var i = 0; i < _cabem && c != null; i++, c = childAfter(c)) {
      context.paintChild(c, offset + (c.parentData! as _Dados).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var c = firstChild;
    for (var i = 0; i < _cabem && c != null; i++, c = childAfter(c)) {
      final f = c;
      final bateu = result.addWithPaintOffset(
        offset: (f.parentData! as _Dados).offset,
        position: position,
        hitTest: (r, p) => f.hitTest(r, position: p),
      );
      if (bateu) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    var c = firstChild;
    for (var i = 0; i < _cabem && c != null; i++, c = childAfter(c)) {
      visitor(c);
    }
  }
}
