import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../transicao.dart';

/// Movimento reduzido pedido pelo sistema.
bool calmo(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// A curva `ease` do CSS, padrão quando o design não diz outra.
const curvaEase = Cubic(.25, .1, .25, 1);

/// A curva de saída de menus e janelas: `cubic-bezier(.32,0,.67,0)`.
const curvaSaida = Cubic(.32, 0, .67, 0);

/// Várias [Transicao] de CSS num relógio só, que dorme quando todas chegam.
///
/// Quem pinta escuta este objeto; nada é reconstruído por quadro. O relógio é
/// um [Ticker], então para junto com o `TickerMode` da página.
class TransicoesCss extends ChangeNotifier {
  TransicoesCss(TickerProvider vsync, this._t, {this.aoParar}) {
    _relogio = vsync.createTicker(_tique);
  }

  final List<Transicao> _t;
  final VoidCallback? aoParar;
  late final Ticker _relogio;
  double _agora = 0;
  double _base = 0;

  int get quantas => _t.length;
  bool get anda => _relogio.isActive;

  double operator [](int i) => _t[i].em(_agora);

  /// Leva o valor [i] até [para]; com [seco], sem transição.
  void vai(int i, double para, {bool seco = false}) {
    final t = _t[i];
    if (seco) {
      if (t.destino == para && !t.anda(_agora)) return;
      _t[i] = Transicao(
        duracao: t.duracao,
        atraso: t.atraso,
        curva: t.curva,
        valor: para,
      );
      notifyListeners();
      return;
    }
    if (t.destino == para) return;
    t.vai(para, _agora);
    _liga();
  }

  /// Troca a regra de [i] (outra duração, curva ou atraso) partindo de onde o
  /// valor está. É o caso de entrada e saída diferentes.
  void troca(
    int i,
    double para, {
    required double duracao,
    double atraso = 0,
    Curve curva = curvaPadrao,
    double? de,
    bool seco = false,
  }) {
    _t[i] = Transicao(
      duracao: duracao,
      atraso: atraso,
      curva: curva,
      valor: seco ? para : de ?? this[i],
    );
    if (seco) {
      notifyListeners();
    } else {
      _t[i].vai(para, _agora);
      _liga();
    }
  }

  /// Ajusta a quantidade de valores; os novos nascem de [novo].
  void mede(int n, Transicao Function(int) novo) {
    if (n < _t.length) _t.length = n;
    while (_t.length < n) {
      _t.add(novo(_t.length));
    }
  }

  void _liga() {
    if (_relogio.isActive) return;
    _base = _agora;
    _relogio.start();
  }

  void _tique(Duration d) {
    _agora = _base + d.inMicroseconds / 1000;
    final parou = !_t.any((t) => t.anda(_agora));
    if (parou) _relogio.stop();
    notifyListeners();
    if (parou) aoParar?.call();
  }

  @override
  void dispose() {
    _relogio.dispose();
    super.dispose();
  }
}

/// Desloca, escala, apaga e recorta o filho na pintura, sem reconstruir nada.
///
/// As funções são lidas a cada pintura; [repinta] avisa quando mudaram. O
/// toque segue a transformação, como no navegador.
class Movido extends SingleChildRenderObjectWidget {
  const Movido({
    super.key,
    required this.repinta,
    this.transforma,
    this.opacidade,
    this.recorte,
    super.child,
  });

  final Listenable? repinta;

  /// Matriz em coordenadas locais (origem no canto de cima, à esquerda).
  final Matrix4? Function(Size)? transforma;
  final double Function()? opacidade;

  /// Recorte em coordenadas locais, aplicado antes da transformação.
  final RRect? Function(Size)? recorte;

  @override
  RenderMovido createRenderObject(BuildContext context) =>
      RenderMovido(repinta, transforma, opacidade, recorte);

  @override
  void updateRenderObject(BuildContext context, RenderMovido renderObject) => renderObject
    ..repinta = repinta
    ..transforma = transforma
    ..opacidade = opacidade
    ..recorte = recorte
    ..markNeedsPaint();
}

class RenderMovido extends RenderProxyBox {
  RenderMovido(this._repinta, this.transforma, this.opacidade, this.recorte);

  Listenable? _repinta;
  Matrix4? Function(Size)? transforma;
  double Function()? opacidade;
  RRect? Function(Size)? recorte;

  set repinta(Listenable? l) {
    if (l == _repinta) return;
    if (attached) {
      _repinta?.removeListener(markNeedsPaint);
      l?.addListener(markNeedsPaint);
    }
    _repinta = l;
  }

  final _op = LayerHandle<OpacityLayer>();
  final _tr = LayerHandle<TransformLayer>();
  final _cr = LayerHandle<ClipRRectLayer>();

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
    _op.layer = null;
    _tr.layer = null;
    _cr.layer = null;
    super.dispose();
  }

  Matrix4? get _matriz => transforma?.call(size);

  /// Com opacidade vira camada; os de cima precisam saber para mover junto.
  @override
  bool get alwaysNeedsCompositing => child != null && opacidade != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final a = ((opacidade?.call() ?? 1) * 255).round().clamp(0, 255);
    if (a == 0) return;
    void recortado(PaintingContext c, Offset o) {
      final r = recorte?.call(size);
      if (r == null) {
        _cr.layer = null;
        c.paintChild(child!, o);
      } else {
        _cr.layer = c.pushClipRRect(
          needsCompositing,
          o,
          r.outerRect,
          r,
          (c, o) => c.paintChild(child!, o),
          oldLayer: _cr.layer,
        );
      }
    }

    void movido(PaintingContext c, Offset o) {
      final m = _matriz;
      if (m == null) {
        _tr.layer = null;
        recortado(c, o);
      } else {
        _tr.layer = c.pushTransform(
          needsCompositing,
          o,
          m,
          recortado,
          oldLayer: _tr.layer,
        );
      }
    }

    if (a == 255) {
      _op.layer = null;
      movido(context, offset);
    } else {
      _op.layer = context.pushOpacity(offset, a, movido, oldLayer: _op.layer);
    }
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _matriz,
      position: position,
      hitTest: (r, p) => child!.hitTest(r, position: p),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final m = _matriz;
    if (m != null) transform.multiply(m);
  }
}

/// `translate` + `rotate` + `scale` do CSS em torno de [centro].
Matrix4 matrizCss({
  double dx = 0,
  double dy = 0,
  double sx = 1,
  double? sy,
  double graus = 0,
  Offset centro = Offset.zero,
}) {
  final m = Matrix4.translationValues(dx + centro.dx, dy + centro.dy, 0);
  if (graus != 0) m.rotateZ(graus * 3.141592653589793 / 180);
  m
    ..scaleByDouble(sx, sy ?? sx, 1, 1)
    ..translateByDouble(-centro.dx, -centro.dy, 0, 1);
  return m;
}
