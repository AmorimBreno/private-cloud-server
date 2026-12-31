import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'css.dart';
import 'menu.dart';

/// Painel de vidro que nasce do pé da barra lateral: o do servidor, Envios. Ele
/// mesmo anima a entrada e a saída, prende o foco e fecha com Esc.
class PainelDoPe extends StatefulWidget {
  const PainelDoPe({
    super.key,
    required this.rotulo,
    required this.saindo,
    required this.aoFechar,
    required this.aoSumir,
    required this.child,
  });
  final String rotulo;
  final bool saindo;
  final VoidCallback aoFechar;

  /// Terminou de sair.
  final VoidCallback aoSumir;
  final Widget child;

  @override
  State<PainelDoPe> createState() => _PainelDoPeState();
}

class _PainelDoPeState extends State<PainelDoPe>
    with SingleTickerProviderStateMixin {
  late final _tempo = LinhaTempo(this);
  late final _foco = FocusScopeNode(debugLabel: widget.rotulo);
  FocusNode? _antes;
  bool _entrou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrou) return;
    _entrou = true;
    _antes = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foco.requestFocus();
    });
    if (!semMovimento(context)) _tempo.toca(340);
  }

  @override
  void didUpdateWidget(PainelDoPe v) {
    super.didUpdateWidget(v);
    if (!widget.saindo || v.saindo) return;
    if (semMovimento(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.aoSumir());
    } else {
      _tempo.toca(200, fim: widget.aoSumir);
    }
  }

  @override
  void dispose() {
    if (_foco.hasFocus) _antes?.requestFocus();
    _foco.dispose();
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    node: _foco,
    onKeyEvent: (_, e) {
      if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
        widget.aoFechar();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.rotulo,
      child: AnimatedBuilder(
        animation: _tempo,
        child: widget.child,
        builder: (_, filho) {
          final t = _tempo.value;
          final double v, s;
          if (widget.saindo) {
            v = 1 - trecho(t, 190, curva: curvaSaida);
            s = .92 + .08 * v;
          } else {
            v = trecho(t, 340, curva: curvaQuica);
            s = .88 + .12 * v;
          }
          return CustomSingleChildLayout(
            delegate: const _Pe(),
            child: _EscalaDoPe(
              escala: s,
              child: Vidro(
                raio: 28,
                fundo: const Color.fromRGBO(255, 255, 255, .78),
                opacidade: v,
                child: filho!,
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Encosta no canto de baixo à esquerda do espaço que recebe.
class _Pe extends SingleChildLayoutDelegate {
  const _Pe();
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();
  @override
  Offset getPositionForChild(Size size, Size filho) =>
      Offset(0, size.height - filho.height);
  @override
  bool shouldRelayout(_Pe v) => false;
}

/// Cresce a partir de 30 px acima do canto de baixo, na altura do cartão.
class _EscalaDoPe extends StatelessWidget {
  const _EscalaDoPe({required this.escala, required this.child});
  final double escala;
  final Widget child;
  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.bottomLeft,
    origin: const Offset(0, -30),
    transform: Matrix4.diagonal3Values(escala, escala, 1),
    child: child,
  );
}
