import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import 'base.dart';

/// `estica`: largura e altura mudam separadas. `janela`: escala única e o
/// excesso é recortado (capa que vira ficha sem deformar).
enum ModoViagem { estica, janela }

/// O que desenhar num quadro da viagem.
typedef QuadroViagem = ({
  double dx,
  double dy,
  double sx,
  double sy,
  double graus,
  RRect? recorte,
});

/// A conta de `MOV.viaja`: [x] é [x, y, largura, altura, raio] da mola, [base]
/// o lugar do elemento no layout e [vx] a velocidade horizontal.
QuadroViagem quadroViagem(
  List<double> x,
  Rect base, {
  ModoViagem modo = ModoViagem.estica,
  bool topo = false,
  double inclina = 0,
  double vx = 0,
}) {
  final w = math.max(1.0, x[2]), h = math.max(1.0, x[3]);
  final jan = modo == ModoViagem.janela;
  final s = math.max(w / base.width, h / base.height);
  final sx = jan ? s : w / base.width, sy = jan ? s : h / base.height;
  final fx = jan ? (base.width * s - w) / 2 / s : 0.0;
  final fy = jan ? (base.height * s - h) / s : 0.0;
  final cy = jan && topo ? x[1] + base.height * s / 2 : x[1] + h / 2;
  double n(double q) => math.max(0, q);
  return (
    dx: x[0] + w / 2 - base.left - base.width / 2,
    dy: cy - base.top - base.height / 2,
    sx: sx,
    sy: sy,
    graus: inclina == 0 ? 0 : (vx / 1000 * inclina).clamp(-9.0, 9.0),
    recorte: jan
        ? RRect.fromRectAndRadius(
            Rect.fromLTRB(
              n(fx),
              n(topo ? 0 : fy / 2),
              base.width - n(fx),
              base.height - n(topo ? fy : fy / 2),
            ),
            Radius.circular(n(x[4]) / s),
          )
        : null,
  );
}

/// Retângulo de um widget em coordenadas da janela, para usar como `de`/`para`.
Rect? retanguloGlobal(BuildContext? context) {
  final r = context?.findRenderObject();
  if (r is! RenderBox || !r.attached || !r.hasSize) return null;
  return MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.size);
}

class _Pedido {
  _Pedido(this.de, this.para, this.velocidade, this.rigidez, this.fim);
  final Rect? de;
  final Rect? para;
  final Offset? velocidade;
  final Rigidez? rigidez;
  final Completer<bool> fim;
}

/// Comanda um [Viaja]. Retângulos em coordenadas da janela.
class ViajaControle {
  _RenderViaja? _render;
  _Pedido? _pedido;
  ModoViagem modo = ModoViagem.estica;
  bool topo = false;
  (double, double) raio = (0, 0);
  double inclina = 0;

  bool get anda => _pedido != null || (_render?._mola?.anda ?? false);

  /// Posição atual [x, y, largura, altura, raio] em coordenadas do elemento, ou
  /// `null` quando ele está no próprio lugar.
  List<double>? get estado {
    final x = _render?._mola?.visto;
    return x == null ? null : List.unmodifiable(x);
  }

  /// O elemento aparece em [de] e viaja até [para] (`null`: o próprio lugar).
  /// Chamado no meio, redireciona de onde está (e [de] é ignorado). Devolve
  /// `true` quando chega, `false` se interrompido. Chegando em outro lugar, o
  /// elemento fica lá até [solta].
  Future<bool> vai({
    Rect? de,
    Rect? para,
    ModoViagem? modo,
    bool? topo,
    (double, double)? raio,
    double? inclina,
    Rigidez? rigidez,
    Offset? velocidade,
  }) {
    this.modo = modo ?? this.modo;
    this.topo = topo ?? this.topo;
    this.raio = raio ?? this.raio;
    this.inclina = inclina ?? this.inclina;
    _pedido?.fim.complete(false);
    // a mola em voo segue até a pintura, que a redireciona sem perder o passo
    final p = _pedido = _Pedido(de, para, velocidade, rigidez, Completer<bool>());
    _render?.markNeedsPaint();
    return p.fim.future;
  }

  /// Congela onde está.
  void para() {
    _pedido?.fim.complete(false);
    _pedido = null;
    _render?._mola?.para();
  }

  /// Volta a ficar no próprio lugar, sem animação.
  void solta() {
    para();
    _render?._solta();
  }
}

/// Elemento compartilhado (`MOV.viaja`): o filho fica no lugar dele no layout e
/// é desenhado a caminho, sem reconstruir nada.
class Viaja extends StatelessWidget {
  const Viaja({super.key, required this.controle, required this.child});
  final ViajaControle controle;
  final Widget child;

  @override
  Widget build(BuildContext context) => _Viajante(
    controle: controle,
    seco: calmo(context) || !TickerMode.valuesOf(context).enabled,
    child: child,
  );
}

class _Viajante extends SingleChildRenderObjectWidget {
  const _Viajante({required this.controle, required this.seco, super.child});
  final ViajaControle controle;
  final bool seco;

  @override
  _RenderViaja createRenderObject(BuildContext context) =>
      _RenderViaja(controle)..seco = seco;

  @override
  void updateRenderObject(BuildContext context, _RenderViaja r) => r
    ..seco = seco
    ..controle = controle
    ..markNeedsPaint();
}

class _RenderViaja extends RenderMovido {
  _RenderViaja(this._controle) : super(null, null, null, null) {
    transforma = (s) {
      final q = _quadro(s);
      if (q == null) return null;
      return matrizCss(
        dx: q.dx,
        dy: q.dy,
        sx: q.sx,
        sy: q.sy,
        graus: q.graus,
        centro: s.center(Offset.zero),
      );
    };
    recorte = (s) => _quadro(s)?.recorte;
  }

  ViajaControle _controle;
  bool seco = false;
  Mola? _mola;

  set controle(ViajaControle c) {
    if (c == _controle) return;
    if (_controle._render == this) _controle._render = null;
    _solta();
    _controle = c;
    if (attached) c._render = this;
  }

  QuadroViagem? _quadro(Size s) {
    final m = _mola;
    if (m == null || s.isEmpty) return null;
    return quadroViagem(
      m.visto,
      Offset.zero & s,
      modo: _controle.modo,
      topo: _controle.topo,
      inclina: _controle.inclina,
      vx: m.v[0],
    );
  }

  void _solta() {
    repinta = null;
    _mola?.dispose();
    _mola = null;
    if (attached) markNeedsPaint();
  }

  /// Na pintura, com o layout pronto: não pode notificar na hora.
  void _atende() {
    final p = _controle._pedido;
    if (p == null) return;
    _controle._pedido = null;
    final inv = Matrix4.tryInvert(getTransformTo(null));
    if (inv == null || size.isEmpty) {
      p.fim.complete(false);
      return;
    }
    final base = Offset.zero & size;
    Rect? local(Rect? r) =>
        r == null ? null : MatrixUtils.transformRect(inv, r);
    final d = local(p.para) ?? base;
    final alvo = [d.left, d.top, d.width, d.height, _controle.raio.$2];
    final casa =
        (d.left - base.left).abs() +
            (d.top - base.top).abs() +
            (d.width - base.width).abs() +
            (d.height - base.height).abs() <
        1;
    var m = _mola;
    if (m == null) {
      final o = local(p.de) ?? base;
      m = _mola = Mola([
        o.left,
        o.top,
        o.width,
        o.height,
        _controle.raio.$1,
      ], v: [p.velocidade?.dx ?? 0, p.velocidade?.dy ?? 0, 0, 0, 0]);
    }
    if (p.rigidez != null) m.rigidez = p.rigidez!;
    final mola = m;
    void chegou(bool b) {
      p.fim.complete(b);
      if (b && casa && _mola == mola) _solta();
    }

    if (seco) {
      mola.x.setAll(0, alvo);
      mola.visto.setAll(0, alvo);
      mola.v.fillRange(0, 5, 0);
      mola.alvo = alvo;
      scheduleMicrotask(() => chegou(true));
    } else {
      repinta = mola;
      mola.vai(alvo).then(chegou);
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _controle._render = this;
  }

  @override
  void detach() {
    if (_controle._render == this) _controle._render = null;
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _atende();
    super.paint(context, offset);
  }

  @override
  void dispose() {
    _mola?.dispose();
    _mola = null;
    super.dispose();
  }
}
