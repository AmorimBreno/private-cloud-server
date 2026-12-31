/// O que muda com a rolagem na agenda: o número que acompanha o dia, o cartão
/// que se assenta ao chegar pela borda de baixo e o título que some no topo.
library;


import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/pecas/base.dart';
import '../cartoes/base.dart';
import 'cota.dart';

/// A altura de um cartão inteiro antes de ele existir, para a lista não pular.
double altoProvavel(Evento e) => switch (e.tipo) {
  'viagem' || 'treino' || 'filme' || 'show' || 'lancamento' => 220,
  'reuniao' || 'compras' || 'restaurante' || 'aniversario' => 180,
  'feriado' || 'lembrete' => 64,
  _ => 120,
};

/// Um lugar com a altura provável até a peça ter vez de ser montada.
class AosPoucos extends StatefulWidget {
  const AosPoucos({super.key, required this.alto, required this.monta});
  final double alto;
  final WidgetBuilder monta;
  @override
  State<AosPoucos> createState() => _AosPoucosState();
}

class _AosPoucosState extends State<AosPoucos> with MontaAosPoucos {
  @override
  Widget build(BuildContext context) {
    if (!podeMontar) return SizedBox(height: widget.alto);
    if (!_veio) {
      _veio = true;
      remedeRolados();
    }
    return widget.monta(context);
  }

  bool _veio = false;
}

/// Linhas de altura igual dentro de um trecho da lista: só existem as que estão
/// na janela da rolagem, com uma folga.
class SoAsVistas extends StatefulWidget {
  const SoAsVistas({super.key, required this.alto, required this.quantas, required this.monta});
  final double alto;
  final int quantas;
  final Widget Function(int) monta;
  @override
  State<SoAsVistas> createState() => _SoAsVistasState();
}

class _SoAsVistasState extends State<SoAsVistas> {
  ScrollPosition? _rola;
  int _a = 0, _z = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rola?.removeListener(_confere);
    _rola = Scrollable.of(context).position..addListener(_confere);
    _z = _z == 0 ? 24 : _z;
  }

  @override
  void dispose() {
    _rola?.removeListener(_confere);
    super.dispose();
  }

  void _confere() {
    if (widget.quantas <= 24) return;
    final r = context.findRenderObject() as RenderBox?, v = RenderAbstractViewport.maybeOf(r);
    if (r == null || v == null || !r.hasSize) return;
    final y = MatrixUtils.transformPoint(r.getTransformTo(v), Offset.zero).dy;
    // de dez em dez, para não refazer a cada passo
    final a = (-y / widget.alto / 10).floor() * 10 - 10;
    if (a == _a) return;
    setState(() {
      _a = a;
      _z = a + (_rola!.viewportDimension / widget.alto).ceil() + 40;
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.alto * widget.quantas,
    child: Stack(
      children: [
        for (var i = max(0, _a); i < min(widget.quantas, max(_z, 24)); i++)
          Positioned(key: ValueKey(i), top: i * widget.alto, left: 0, right: 0, height: widget.alto, child: widget.monta(i)),
      ],
    ),
  );
}

bool _vaiRemedir = false;

/// Algo mudou de altura: quem depende do lugar na janela confere o seu.
void remedeRolados() {
  if (_vaiRemedir) return;
  _vaiRemedir = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _vaiRemedir = false;
    for (final r in _RenderRolado._vivos) {
      final antes = r._fixo;
      r._mede();
      if ((antes - r._fixo).abs() > .5) r.markNeedsPaint();
    }
  });
}

/// Pinta conforme o lugar na janela da rolagem. O lugar é medido ao pintar; ao
/// rolar, só pede nova pintura se a conta der outro resultado.
abstract class _RenderRolado extends RenderMovido {
  _RenderRolado(this._rola) : super(null, null, null, null);
  ScrollPosition _rola;
  set rola(ScrollPosition p) {
    if (p == _rola) return;
    if (attached) {
      _rola.removeListener(_rolou);
      p.addListener(_rolou);
    }
    _rola = p;
    markNeedsPaint();
  }

  static final _vivos = <_RenderRolado>{};
  double _fixo = 0, _visto = double.nan;

  /// Onde o começo dele está na janela.
  double get y => _fixo - _rola.pixels;
  double get janela => _rola.viewportDimension;

  /// Um número que resume como ele deve ser pintado.
  double get conta;

  void _rolou() {
    if (hasSize && !debugNeedsLayoutSeguro && conta != _visto) markNeedsPaint();
  }

  bool get debugNeedsLayoutSeguro {
    var r = false;
    assert(() {
      r = debugNeedsLayout;
      return true;
    }());
    return r;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _rola.addListener(_rolou);
    _vivos.add(this);
  }

  @override
  void detach() {
    _vivos.remove(this);
    _rola.removeListener(_rolou);
    super.detach();
  }

  void _mede() {
    final v = RenderAbstractViewport.maybeOf(this);
    if (v != null && parent != null) {
      // pela régua do pai, sem o próprio movimento
      final p = parent! as RenderBox, d = parentData;
      final o = MatrixUtils.transformPoint(p.getTransformTo(v), d is BoxParentData ? d.offset : Offset.zero);
      _fixo = o.dy + _rola.pixels;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _mede();
    _visto = conta;
    super.paint(context, offset);
  }
}

/// O cartão que chega pela borda de baixo sobe, cresce e acende.
class PelaBase extends SingleChildRenderObjectWidget {
  const PelaBase({super.key, required this.rola, required this.calmo, required super.child});
  final ScrollPosition rola;
  final bool calmo;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPelaBase(rola)..calmo = calmo;
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderPelaBase)
    ..rola = rola
    ..calmo = calmo;
}

class _RenderPelaBase extends _RenderRolado {
  _RenderPelaBase(super.rola) {
    transforma = (s) {
      final e = conta;
      return e == 1 ? null : matrizCss(dy: (1 - e) * 26, sx: .97 + .03 * e, centro: Offset(s.width / 2, 0));
    };
    opacidade = () => .25 + .75 * conta;
  }
  bool calmo = false;

  @override
  double get conta {
    if (calmo) return 1;
    final q = 1 - ((janela - y) / 150).clamp(0.0, 1.0);
    return 1 - q * q;
  }
}

/// O nome do mês apaga ao chegar no cabeçalho.
class SomeNoTopo extends SingleChildRenderObjectWidget {
  const SomeNoTopo({super.key, required this.rola, required super.child});
  final ScrollPosition rola;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSome(rola);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderSome).rola = rola;
}

class _RenderSome extends _RenderRolado {
  _RenderSome(super.rola) {
    opacidade = () => conta;
  }
  // o pé do trecho fica 14 abaixo do nome
  @override
  double get conta => ((y + size.height + 14 - 136) / 46).clamp(0.0, 1.0);
}

/// `position: sticky`: o número acompanha a rolagem enquanto o dia durar.
/// Empurrado pelo dia seguinte, resiste no lugar e apaga antes de encostar.
class Grudado extends SingleChildRenderObjectWidget {
  const Grudado({
    super.key,
    required this.rola,
    required this.topo,
    required this.alto,
    required this.calmo,
    required super.child,
  });
  final ScrollPosition rola;
  final double topo, alto;
  final bool calmo;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGrudado(rola, topo, alto, calmo);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderGrudado)
    ..rola = rola
    ..topo = topo
    ..alto = alto
    ..calmo = calmo;
}

class _RenderGrudado extends _RenderRolado {
  _RenderGrudado(super.rola, this.topo, this.alto, this.calmo) {
    transforma = (s) {
      final (dy, k) = _onde;
      if (dy == 0 && k == 0) return null;
      final d = k == 0 || calmo ? 0.0 : _empurra * .72;
      return matrizCss(dy: dy + d, sx: calmo ? 1 : 1 - k * .1, centro: Offset(0, s.height * .3));
    };
    opacidade = () => 1 - _onde.$2;
  }
  double topo, alto;
  bool calmo;

  double get _linha {
    var l = parent;
    while (l != null && l is! RenderFlex) {
      l = l.parent;
    }
    return l is RenderFlex && l.hasSize ? l.size.height : size.height;
  }

  double get _alto => max(alto, size.height);
  double get _empurra => max(0, topo + _alto - (y + _linha));

  /// O quanto desce para ficar grudado, e o quanto já apagou.
  (double, double) get _onde =>
      ((topo - y).clamp(0.0, max(0.0, _linha - _alto)), (_empurra / (_alto * .62)).clamp(0.0, 1.0));

  @override
  double get conta => _onde.$1 + _onde.$2 * 10000;
}
