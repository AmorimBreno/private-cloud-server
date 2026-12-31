import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import '../transicao.dart';
import 'base.dart';

/// Recorte do fundo da pílula num quadro (`MOV.pilula`, `poe`).
///
/// [r] é o retângulo da mola, [v] a velocidade em px/s e [grupo] o tamanho do
/// grupo. A cauda estica para trás do movimento e o outro eixo afina um pouco.
Rect recortePilula(Rect r, Offset v, Size grupo) {
  final ex = (v.dx * .012).clamp(-16.0, 16.0);
  final ey = (v.dy * .012).clamp(-12.0, 12.0);
  final ax = ey.abs() * .12, ay = ex.abs() * .12;
  double n(double q) => math.max(0, q);
  return Rect.fromLTRB(
    n(r.left - math.max(0, ex) + ax),
    n(r.top - math.max(0, ey) + ay),
    grupo.width - n(grupo.width - r.right + math.min(0, ex) + ax),
    grupo.height - n(grupo.height - r.bottom + math.min(0, ey) + ay),
  );
}

/// Um fundo só para um grupo de botões, que corre de um para o outro.
///
/// Cada botão vai dentro de um [PilulaAlvo] (por fora de `Toque`, para a
/// escala do toque não entrar na medida). Trocar [ativo] faz a pílula correr;
/// mudança só de tamanho (janela) reposiciona na hora.
class Pilula extends StatefulWidget {
  const Pilula({
    super.key,
    required this.ativo,
    required this.child,
    this.cor = const Color(0xffffffff),
    this.raio = 999,
    this.borda,
    this.sombra = const [],
  });

  /// `id` do [PilulaAlvo] marcado; `null` esconde a pílula.
  final Object? ativo;
  final Widget child;
  final Color cor;
  final double raio;

  /// Anel de 1 px por dentro.
  final Color? borda;
  final List<BoxShadow> sombra;

  @override
  State<Pilula> createState() => PilulaState();
}

class PilulaState extends State<Pilula> with SingleTickerProviderStateMixin {
  final _alvos = <Object, RenderBox>{};
  final mola = Mola([0, 0, 0, 0], rigidez: Molas.pilula);
  late final TransicoesCss _troca = TransicoesCss(this, [
    Transicao(duracao: 200, curva: curvaEase, valor: 1),
  ]);
  late Color _de = widget.cor;
  _RenderPilula? _render;
  Object? _posta; // o ativo em que a pílula está (ou para onde vai)
  bool _calmo = false;

  /// Retângulo atual da pílula, sem a cauda.
  Rect get retangulo => Rect.fromLTWH(
    mola.visto[0],
    mola.visto[1],
    mola.visto[2],
    mola.visto[3],
  );

  Color get _cor => Color.lerp(_de, widget.cor, _troca[0])!;

  @override
  void didUpdateWidget(Pilula oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cor != widget.cor) {
      _de = Color.lerp(_de, oldWidget.cor, _troca[0])!;
      _troca.troca(0, 1, de: 0, duracao: 200, curva: curvaEase, seco: _calmo);
    }
    _render?.markNeedsPaint();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calmo = calmo(context) || !TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    mola.dispose();
    _troca.dispose();
    super.dispose();
  }

  /// Chamado durante a pintura, com o layout já pronto: não pode notificar.
  void _acompanha(RenderBox grupo) {
    final id = widget.ativo;
    final alvo = id == null ? null : _alvos[id];
    if (alvo == null || !alvo.attached || !alvo.hasSize) {
      if (id == null) {
        mola.para();
        _posta = null;
      }
      return;
    }
    final r = MatrixUtils.transformRect(
      alvo.getTransformTo(grupo),
      Offset.zero & alvo.size,
    );
    final d = [r.left, r.top, r.width, r.height];
    final mudou = [
      for (var i = 0; i < 4; i++) (d[i] - mola.alvo[i]).abs() > .01,
    ].contains(true);
    final corre = _posta != null && (_posta != id || mola.anda) && !_calmo;
    if (_posta == null || (mudou && !corre)) {
      mola.para();
      mola.x.setAll(0, d);
      mola.visto.setAll(0, d);
      mola.v.fillRange(0, 4, 0);
      mola.alvo = d;
    } else if (mudou) {
      mola.vai(d);
    }
    _posta = id;
  }

  @override
  Widget build(BuildContext context) =>
      _FundoPilula(estado: this, child: _EscopoPilula(this, widget.child));
}

class _EscopoPilula extends InheritedWidget {
  const _EscopoPilula(this.estado, Widget child) : super(child: child);
  final PilulaState estado;

  @override
  bool updateShouldNotify(_EscopoPilula old) => old.estado != estado;
}

class _FundoPilula extends SingleChildRenderObjectWidget {
  const _FundoPilula({required this.estado, super.child});
  final PilulaState estado;

  @override
  _RenderPilula createRenderObject(BuildContext context) =>
      _RenderPilula(estado);
}

class _RenderPilula extends RenderProxyBox {
  _RenderPilula(this.estado);
  final PilulaState estado;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    estado._render = this;
    estado.mola.addListener(markNeedsPaint);
    estado._troca.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    estado._render = null;
    estado.mola.removeListener(markNeedsPaint);
    estado._troca.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final w = estado.widget;
    estado._acompanha(this);
    if (estado._posta != null) {
      final m = estado.mola;
      final r = recortePilula(
        estado.retangulo,
        Offset(m.v[0], m.v[1]),
        size,
      );
      if (r.width > 0 && r.height > 0) {
        final rr = RRect.fromRectAndRadius(
          r.shift(offset),
          Radius.circular(w.raio),
        );
        final canvas = context.canvas;
        for (final s in w.sombra) {
          canvas.drawRRect(rr.shift(s.offset).inflate(s.spreadRadius), s.toPaint());
        }
        canvas.drawRRect(rr, Paint()..color = estado._cor);
        if (w.borda != null) {
          canvas.drawRRect(
            rr.deflate(.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = w.borda!,
          );
        }
      }
    }
    super.paint(context, offset);
  }
}

/// Marca um botão de dentro de uma [Pilula].
class PilulaAlvo extends SingleChildRenderObjectWidget {
  const PilulaAlvo({super.key, required this.id, super.child});
  final Object id;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAlvo(_de(context), id);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderAlvo).muda(_de(context), id);

  static PilulaState _de(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_EscopoPilula>()!
      .estado;
}

class _RenderAlvo extends RenderProxyBox {
  _RenderAlvo(this._estado, this._id);
  PilulaState _estado;
  Object _id;

  void muda(PilulaState estado, Object id) {
    if (estado == _estado && id == _id) return;
    _sai();
    _estado = estado;
    _id = id;
    if (attached) _entra();
  }

  void _entra() {
    _estado._alvos[_id] = this;
    _estado._render?.markNeedsPaint();
  }

  void _sai() {
    if (_estado._alvos[_id] == this) _estado._alvos.remove(_id);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _entra();
  }

  @override
  void detach() {
    _sai();
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    _estado._render?.markNeedsPaint();
  }
}
