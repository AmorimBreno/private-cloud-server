import 'dart:async';

import 'package:flutter/widgets.dart';

import 'cores.dart';
import 'superficie.dart';
import 'tipo.dart';

/// A dica do `title=` do design. No navegador ela é a do próprio sistema, então
/// aqui imita a do Windows: espera parada, aparece sem animação, some ao sair
/// ou clicar. Precisa de um [Overlay] acima.
class Dica extends StatefulWidget {
  const Dica(this.texto, {super.key, required this.child});
  final String texto;
  final Widget child;

  static const espera = Duration(milliseconds: 500);

  @override
  State<Dica> createState() => _DicaState();
}

class _DicaState extends State<Dica> {
  final _portal = OverlayPortalController();
  Timer? _conta;
  Offset _onde = Offset.zero;

  void _arma(Offset onde) {
    _onde = onde;
    if (_portal.isShowing) return;
    _conta?.cancel();
    _conta = Timer(Dica.espera, () {
      if (mounted) setState(_portal.show);
    });
  }

  void _some() {
    _conta?.cancel();
    _conta = null;
    if (_portal.isShowing) setState(_portal.hide);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      _conta?.cancel();
      if (_portal.isShowing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _some();
        });
      }
    }
  }

  @override
  void dispose() {
    _conta?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: (context) {
      final camada = Overlay.of(this.context).context.findRenderObject()!;
      final onde = (camada as RenderBox).globalToLocal(_onde);
      return Positioned.fill(
        child: IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _Junto(onde),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xffffffff),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Cores.linha),
                boxShadow: [sombraCss(2, 8, .12)],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Text(
                  widget.texto,
                  style: figtree(12.5, cor: Cores.tinta2),
                ),
              ),
            ),
          ),
        ),
      );
    },
    child: Semantics(
      tooltip: widget.texto,
      child: MouseRegion(
        onEnter: (e) => _arma(e.position),
        onHover: (e) => _arma(e.position),
        onExit: (_) => _some(),
        child: Listener(onPointerDown: (_) => _some(), child: widget.child),
      ),
    ),
  );
}

/// Logo abaixo do ponteiro, sem sair da janela.
class _Junto extends SingleChildLayoutDelegate {
  _Junto(this.ponteiro);
  final Offset ponteiro;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size tela, Size filho) {
    var y = ponteiro.dy + 20;
    if (y + filho.height > tela.height - 4) y = ponteiro.dy - filho.height - 8;
    final maximo = tela.width - filho.width - 4;
    return Offset(ponteiro.dx.clamp(4, maximo < 4 ? 4 : maximo), y);
  }

  @override
  bool shouldRelayout(_Junto old) => old.ponteiro != ponteiro;
}
