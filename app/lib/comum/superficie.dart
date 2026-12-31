import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'cores.dart';
import 'efeitos.dart';

/// Sombra de `box-shadow` (sigma = desfoque / 2, como no CSS).
BoxShadow sombraCss(double y, double desfoque, double alfa, [Color? cor]) =>
    BoxShadow(
      color: (cor ?? Cores.sombra).withValues(alpha: alfa),
      offset: Offset(0, y),
      // o inverso de Shadow.convertRadiusToSigma
      blurRadius: desfoque > 1 ? (desfoque / 2 - .5) / .57735 : 0,
    );

/// Sombra só por fora da caixa, como no CSS: embaixo de um fundo translúcido
/// ela escureceria o vidro.
void pintaSombraFora(
  Canvas canvas,
  RRect caixa,
  List<BoxShadow> sombras, [
  double opacidade = 1,
]) {
  if (sombras.isEmpty || opacidade <= 0) return;
  canvas
    ..save()
    ..clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(caixa.outerRect.inflate(200))
        ..addRRect(caixa),
    );
  for (final s in sombras) {
    final p = s.toPaint();
    p.color = p.color.withValues(alpha: p.color.a * opacidade);
    canvas.drawRRect(caixa.shift(s.offset).inflate(s.spreadRadius), p);
  }
  canvas.restore();
}

List<double> _saturacaoEAlfa(double s, double a) => [
  .213 + .787 * s, .715 - .715 * s, .072 - .072 * s, 0, 0, //
  .213 - .213 * s, .715 + .285 * s, .072 - .072 * s, 0, 0, //
  .213 - .213 * s, .715 - .715 * s, .072 + .928 * s, 0, 0, //
  0, 0, 0, a, 0, //
];

/// Painel de vidro (`.ent-menu`): desfoca o que está atrás, com borda, sombra,
/// opacidade e transformação animáveis sem reconstruir.
///
/// A opacidade entra no próprio filtro: um `Opacity` por fora faria o desfoque
/// olhar para uma camada vazia.
class Vidro extends SingleChildRenderObjectWidget {
  const Vidro({
    super.key,
    super.child,
    this.raio = 20,
    this.cor = Cores.menu,
    this.borda = Cores.contorno,
    this.sombras,
    this.desfoque = 24,
    this.saturacao = 1.5,
    this.repinta,
    this.opacidade,
    this.transforma,
  });

  final double raio;
  final Color cor;
  final Color? borda;
  final List<BoxShadow>? sombras;

  /// Sigma do desfoque do fundo (o número do CSS); 0 desliga.
  final double desfoque;
  final double saturacao;
  final Listenable? repinta;
  final double Function()? opacidade;
  final Matrix4? Function(Size)? transforma;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderVidro(this)..veste(
        this,
        BackdropGroup.of(context)?.backdropKey,
        Efeitos.saoLeves(context),
      );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderVidro).veste(
        this,
        BackdropGroup.of(context)?.backdropKey,
        Efeitos.saoLeves(context),
      );
}

class _RenderVidro extends RenderProxyBox {
  _RenderVidro(this._v);
  Vidro _v;
  BackdropKey? _chave;
  Listenable? _repinta;

  final _tr = LayerHandle<TransformLayer>();
  final _cr = LayerHandle<ClipRRectLayer>();
  final _bd = LayerHandle<BackdropFilterLayer>();
  final _op = LayerHandle<OpacityLayer>();

  /// Com efeitos leves, 0 e uma cor que dispensa o desfoque.
  double _desfoque = 0;
  Color _cor = Cores.menu;

  void veste(Vidro v, BackdropKey? chave, bool leves) {
    _v = v;
    _desfoque = leves ? 0 : v.desfoque;
    _cor = leves && v.desfoque > 0 ? Efeitos.semVidro(v.cor) : v.cor;
    _chave = chave;
    if (v.repinta != _repinta) {
      if (attached) {
        _repinta?.removeListener(markNeedsPaint);
        v.repinta?.addListener(markNeedsPaint);
      }
      _repinta = v.repinta;
    }
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _desfoque > 0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repinta?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repinta?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _tr.layer = null;
    _cr.layer = null;
    _bd.layer = null;
    _op.layer = null;
    super.dispose();
  }

  Matrix4? get _matriz => _v.transforma?.call(size);

  @override
  void paint(PaintingContext context, Offset offset) {
    final a = (_v.opacidade?.call() ?? 1).clamp(0.0, 1.0);
    if (a <= 0) return;
    final m = _matriz;
    if (m == null) {
      _tr.layer = null;
      _pinta(context, offset, a);
    } else {
      _tr.layer = context.pushTransform(
        needsCompositing,
        offset,
        m,
        (c, o) => _pinta(c, o, a),
        oldLayer: _tr.layer,
      );
    }
  }

  void _pinta(PaintingContext context, Offset offset, double a) {
    final r = Radius.circular(_v.raio);
    final caixa = RRect.fromRectAndRadius(offset & size, r);
    pintaSombraFora(
      context.canvas,
      caixa,
      _v.sombras ?? [sombraCss(8, 24, .12)],
      a,
    );
    void conteudo(PaintingContext c, Offset o) {
      c.canvas.drawRRect(
        RRect.fromRectAndRadius(o & size, r),
        Paint()..color = _cor.withValues(alpha: _cor.a * a),
      );
      if (child == null) return;
      if (a >= 1) {
        _op.layer = null;
        c.paintChild(child!, o);
      } else {
        _op.layer = c.pushOpacity(
          o,
          (a * 255).round(),
          super.paint,
          oldLayer: _op.layer,
        );
      }
    }

    if (_desfoque > 0) {
      _cr.layer = context.pushClipRRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        RRect.fromRectAndRadius(Offset.zero & size, r),
        (c, o) {
          final camada = _bd.layer ??= BackdropFilterLayer();
          camada
            ..filter = ui.ImageFilter.compose(
              // Cor por dentro: por cima do desfoque ela vira quadrados de 8 px
              // no Impeller.
              outer: ui.ImageFilter.blur(
                sigmaX: _desfoque,
                sigmaY: _desfoque,
                tileMode: TileMode.mirror,
              ),
              inner: ColorFilter.matrix(_saturacaoEAlfa(_v.saturacao, a)),
            )
            ..backdropKey = _chave;
          c.pushLayer(camada, conteudo, o);
        },
        oldLayer: _cr.layer,
      );
    } else {
      conteudo(context, offset);
    }
    final borda = _v.borda;
    if (borda != null) {
      context.canvas.drawRRect(
        caixa.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = borda.withValues(alpha: borda.a * a),
      );
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _matriz,
        position: position,
        hitTest: (r, p) {
          if (!size.contains(p)) return false;
          hitTestChildren(r, position: p);
          r.add(BoxHitTestEntry(this, p));
          return true;
        },
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final m = _matriz;
    if (m != null) transform.multiply(m);
  }
}
