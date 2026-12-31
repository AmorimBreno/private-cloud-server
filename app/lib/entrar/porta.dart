import 'dart:async';

import 'package:flutter/widgets.dart';

import '../casca/janela.dart';
import '../movimento/pecas/base.dart';
import '../nucleo/nucleo.dart';
import 'entrar.dart';

/// Escolhe entre a entrada e a casca, e faz a passagem entre as duas.
class PortaDeEntrada extends StatefulWidget {
  const PortaDeEntrada({
    super.key,
    required this.nucleo,
    required this.janela,
    required this.child,
    this.aparelho,
  });
  final Nucleo nucleo;
  final Janela janela;

  /// A casca.
  final Widget child;

  /// Nome deste computador; nulo pergunta ao sistema.
  final String? aparelho;

  @override
  State<PortaDeEntrada> createState() => _PortaState();
}

class _PortaState extends State<PortaDeEntrada>
    with SingleTickerProviderStateMixin {
  // a sessão guardada é lida na hora: quem já entrou não vê a entrada piscar
  late bool _dentro = widget.nucleo.conta.sessao != null;
  bool _passando = false;

  // o `surge` do design
  late final _surge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final StreamSubscription<Sessao?> _conta;

  @override
  void initState() {
    super.initState();
    _conta = widget.nucleo.conta.observa().listen((_) {
      // só a saída vem por aqui: quem avisa da entrada é a própria tela, depois
      // de mostrar o visto
      if (_dentro && widget.nucleo.conta.sessao == null) _vai(false);
    });
  }

  @override
  void dispose() {
    unawaited(_conta.cancel());
    _surge.dispose();
    super.dispose();
  }

  void _vai(bool dentro) {
    if (!mounted || dentro == _dentro) return;
    final seco = calmo(context);
    setState(() {
      _dentro = dentro;
      _passando = !seco;
    });
    if (seco) return;
    _surge.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _passando = false);
    });
  }

  Widget _camada(String nome, bool chega, Widget child) => KeyedSubtree(
    key: ValueKey(nome),
    child: ExcludeFocus(
      excluding: !chega,
      child: IgnorePointer(
        ignoring: !chega,
        child: ExcludeSemantics(
          excluding: !chega,
          child: FadeTransition(
            opacity: chega
                ? CurvedAnimation(parent: _surge, curve: curvaEase)
                : kAlwaysCompleteAnimation,
            child: child,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final entrar = !_dentro || _passando
        ? _camada(
            'entrar',
            !_dentro,
            Entrar(
              conta: widget.nucleo.conta,
              documentos: widget.nucleo.documentos,
              janela: widget.janela,
              aparelho: widget.aparelho,
              aoEntrar: () => _vai(true),
            ),
          )
        : null;
    final casca = _dentro || _passando
        ? _camada('casca', _dentro, widget.child)
        : null;
    // quem chega fica por cima
    return Stack(
      fit: StackFit.expand,
      children: _dentro ? [?entrar, ?casca] : [?casca, ?entrar],
    );
  }
}
