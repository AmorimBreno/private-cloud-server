import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';

/// O estado de um controle, para quem o desenha.
///
/// [sobre] e [aperto] andam de 0 a 1 com a transição do CSS: pintores escutam
/// [muda] e leem. Os booleanos mudam na hora e reconstroem o controle.
class Clique {
  Clique._(this._t);
  final TransicoesCss _t;
  bool apontado = false;
  bool apertado = false;
  bool foco = false;

  Listenable get muda => _t;
  double get sobre => _t[0];
  double get aperto => _t[1];
}

/// A base de tudo que se clica: ponteiro, aperto, teclado (Enter e espaço),
/// anel de foco e semântica.
class Clicavel extends StatefulWidget {
  const Clicavel({
    super.key,
    required this.rotulo,
    required this.aoTocar,
    required this.construtor,
    this.raio = 999,
    this.escala = .96,
    this.duracaoCor = 150,
    this.anel = true,
    this.botao = true,
    this.marcado,
    this.ligado,
    this.escolhido,
    this.aberto,
    this.aoApontar,
    this.focusNode,
    this.autofocus = false,
  });

  final String rotulo;

  /// `null` desliga o controle.
  final VoidCallback? aoTocar;
  final Widget Function(BuildContext, Clique) construtor;

  /// Raio do anel de foco.
  final double raio;

  /// Escala enquanto apertado (`:active{scale:.96}`); 1 não encolhe.
  final double escala;
  final double duracaoCor;
  final bool anel;
  final bool botao;
  final bool? marcado;
  final bool? ligado;
  final bool? escolhido;
  final bool? aberto;
  final ValueChanged<bool>? aoApontar;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<Clicavel> createState() => _ClicavelState();
}

class _ClicavelState extends State<Clicavel> with TickerProviderStateMixin {
  late final Clique _c = Clique._(
    TransicoesCss(this, [
      Transicao(duracao: widget.duracaoCor, curva: curvaEase),
      Transicao(duracao: 120),
    ]),
  );
  bool _seco = false;
  int? _dedo;

  bool get _ligado => widget.aoTocar != null;

  void _aponta(bool v) {
    if (v == _c.apontado) return;
    setState(() => _c.apontado = v);
    _c._t.vai(0, v && _ligado ? 1 : 0, seco: _seco);
    widget.aoApontar?.call(v);
  }

  void _aperta(bool v) {
    _c.apertado = v;
    _c._t.vai(1, v ? 1 : 0, seco: _seco);
  }

  void _desce(PointerDownEvent e) {
    if (!_ligado || _dedo != null || e.buttons != kPrimaryButton) return;
    _dedo = e.pointer;
    _aperta(true);
  }

  void _sobe(PointerEvent e) {
    if (e.pointer != _dedo) return;
    _dedo = null;
    _aperta(false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _seco = calmo(context);
    if (!TickerMode.valuesOf(context).enabled) {
      _dedo = null;
      _c.apontado = _c.apertado = false;
      _c._t
        ..vai(0, 0, seco: true)
        ..vai(1, 0, seco: true);
    }
  }

  @override
  void didUpdateWidget(Clicavel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ligado) _c._t.vai(0, 0, seco: _seco);
  }

  @override
  void dispose() {
    _c._t.dispose();
    super.dispose();
  }

  void _toca() => widget.aoTocar?.call();

  @override
  Widget build(BuildContext context) {
    Widget w = widget.construtor(context, _c);
    if (widget.anel) {
      w = CustomPaint(
        foregroundPainter: _c.foco ? _Anel(widget.raio) : null,
        child: w,
      );
    }
    if (widget.escala != 1) {
      w = Movido(
        repinta: _c._t,
        transforma: (s) => _c.aperto == 0
            ? null
            : matrizCss(
                sx: 1 - (1 - widget.escala) * _c.aperto,
                centro: s.center(Offset.zero),
              ),
        child: w,
      );
    }
    return FocusableActionDetector(
      enabled: _ligado,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      mouseCursor: _ligado ? SystemMouseCursors.click : MouseCursor.defer,
      includeFocusSemantics: false,
      onShowFocusHighlight: (v) => setState(() => _c.foco = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _toca(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => _toca(),
        ),
      },
      child: MouseRegion(
        onEnter: (_) => _aponta(true),
        onExit: (_) => _aponta(false),
        child: Semantics(
          container: true,
          button: widget.botao,
          enabled: _ligado,
          focusable: _ligado,
          label: widget.rotulo,
          checked: widget.marcado,
          toggled: widget.ligado,
          selected: widget.escolhido,
          expanded: widget.aberto,
          onTap: widget.aoTocar,
          excludeSemantics: true,
          child: Listener(
            onPointerDown: _desce,
            onPointerUp: _sobe,
            onPointerCancel: _sobe,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: widget.aoTocar,
              child: w,
            ),
          ),
        ),
      ),
    );
  }
}

/// `outline: 2px solid #16181d; outline-offset: 2px`.
class _Anel extends CustomPainter {
  const _Anel(this.raio);
  final double raio;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio)).inflate(3),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Cores.tinta,
  );

  @override
  bool shouldRepaint(_Anel old) => old.raio != raio;
}
