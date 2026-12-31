import 'package:flutter/widgets.dart';

import '../../../movimento/pecas/base.dart';

/// Olha um valor a cada aviso e só se refaz quando ele muda.
class Olho<T> extends StatefulWidget {
  const Olho({
    super.key,
    required this.em,
    required this.ve,
    required this.construtor,
  });
  final Listenable em;
  final T Function() ve;
  final Widget Function(BuildContext context, T valor) construtor;

  @override
  State<Olho<T>> createState() => _OlhoState<T>();
}

class _OlhoState<T> extends State<Olho<T>> {
  late T _v = widget.ve();

  @override
  void initState() {
    super.initState();
    widget.em.addListener(_olha);
  }

  @override
  void didUpdateWidget(Olho<T> velho) {
    super.didUpdateWidget(velho);
    if (velho.em != widget.em) {
      velho.em.removeListener(_olha);
      widget.em.addListener(_olha);
    }
    _v = widget.ve();
  }

  void _olha() {
    final n = widget.ve();
    if (n != _v) setState(() => _v = n);
  }

  @override
  void dispose() {
    widget.em.removeListener(_olha);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.construtor(context, _v);
}

/// Aparece e some por opacidade; sumido, não recebe toque, foco nem leitura.
class Some extends StatelessWidget {
  const Some({
    super.key,
    required this.visivel,
    required this.child,
    this.entra = 200,
    this.sai = 200,
    this.curva = curvaEase,
  });
  final bool visivel;
  final int entra, sai;
  final Curve curva;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visivel,
    child: ExcludeFocus(
      excluding: !visivel,
      child: ExcludeSemantics(
        excluding: !visivel,
        child: AnimatedOpacity(
          opacity: visivel ? 1 : 0,
          curve: curva,
          duration: Duration(
            milliseconds: calmo(context) ? 0 : (visivel ? entra : sai),
          ),
          child: child,
        ),
      ),
    ),
  );
}
