import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import 'controle.dart';

/// O aviso embaixo, com o desfazer. Some em 5 s; com o ponteiro ou o foco em
/// cima, espera.
class AvisoDoCalendario extends StatefulWidget {
  const AvisoDoCalendario(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<AvisoDoCalendario> createState() => _AvisoDoCalendarioState();
}

class _AvisoDoCalendarioState extends State<AvisoDoCalendario> with TickerProviderStateMixin {
  late final _tempo = AnimationController(vsync: this, duration: const Duration(seconds: 5))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.c.aviso.value = null;
    });
  late final _v = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 160),
  )..addStatusListener((s) {
    if (s == AnimationStatus.dismissed) setState(() => _a = null);
  });
  Aviso? _a;
  bool _em = false, _foco = false;

  @override
  void initState() {
    super.initState();
    widget.c.aviso.addListener(_muda);
  }

  void _muda() {
    final a = widget.c.aviso.value;
    if (a == null) {
      _tempo.stop();
      _v.reverse();
      return;
    }
    setState(() => _a = a);
    _v.forward();
    _tempo.value = 0;
    _anda();
  }

  void _anda() => _em || _foco ? _tempo.stop() : _tempo.forward();

  @override
  void dispose() {
    widget.c.aviso.removeListener(_muda);
    _tempo.dispose();
    _v.dispose();
    super.dispose();
  }

  void _faz(VoidCallback f) {
    widget.c.aviso.value = null;
    f();
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a == null) return const SizedBox();
    return MouseRegion(
      onEnter: (_) {
        _em = true;
        _anda();
      },
      onExit: (_) {
        _em = false;
        if (_a != null) _anda();
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) {
          _foco = f;
          if (_a != null) _anda();
        },
        child: FadeTransition(
          opacity: _v,
          child: SlideTransition(
            position: _v.drive(CurveTween(curve: curvaPadrao)).drive(Tween(begin: const Offset(0, .33), end: Offset.zero)),
            child: Semantics(
              liveRegion: true,
              child: Container(
                height: 48,
                padding: EdgeInsets.only(left: 20, right: a.desfaz == null && a.todos == null ? 20 : 8),
                decoration: BoxDecoration(
                  color: tintaForte,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [
                    BoxShadow(color: Color.fromRGBO(20, 24, 50, .28), offset: Offset(0, 12), blurRadius: 34),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Txt(a.texto, 14.5, peso: 500, cor: branco, linhas: 1),
                    ),
                    if (a.todos case final t?) ...[const SizedBox(width: 12), _botao(t.texto, t.faz)],
                    if (a.desfaz case final d?) ...[SizedBox(width: a.todos == null ? 14 : 6), _botao('Desfazer', d)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _botao(String t, VoidCallback f) => Clicavel(
    rotulo: t,
    aoTocar: () => _faz(f),
    construtor: (_, q) => AnimatedBuilder(
      animation: q.muda,
      builder: (_, filho) => Container(
        height: 34,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Color.fromRGBO(255, 255, 255, .16 + .1 * q.sobre),
          borderRadius: BorderRadius.circular(99),
        ),
        child: filho,
      ),
      child: Txt(t, 14, linha: 20, peso: 600, cor: branco, linhas: 1),
    ),
  );
}
