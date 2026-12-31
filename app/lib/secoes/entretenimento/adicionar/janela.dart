import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';

ui.ImageFilter _desfoque(double s) => ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.mirror);

/// A janela por cima do app inteiro, barra lateral incluída. Nasce do botão que
/// a chamou.
class JanelaInteira extends StatefulWidget {
  const JanelaInteira({super.key, required this.rotulo, required this.child, required this.aoSumir, required this.aoEsc, this.origem});
  final String rotulo;
  final Widget child;

  /// Já saiu da tela.
  final VoidCallback aoSumir;
  final VoidCallback aoEsc;

  /// O botão que a abriu, na janela do app.
  final Rect? origem;

  @override
  State<JanelaInteira> createState() => JanelaInteiraState();
}

class JanelaInteiraState extends State<JanelaInteira> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 240, curva: curvaEase), Transicao(duracao: 200, curva: curvaEase), Transicao(duracao: 300)], aoParar: _parou);
  final _foco = FocusScopeNode(debugLabel: 'adicionar');
  FocusNode? _antes;
  bool _saindo = false, _entregou = false;

  @override
  void initState() {
    super.initState();
    _antes = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = calmo(context);
      for (var i = 0; i < 3; i++) {
        _t.vai(i, 1, seco: s);
      }
      if (!_foco.hasFocus) _foco.requestFocus();
    });
  }

  /// [entrega]: o fundo some devagar e deixa só a capa que está indo.
  void sai({bool entrega = false}) {
    if (_saindo) return;
    setState(() {
      _saindo = true;
      _entregou = entrega;
    });
    final s = calmo(context);
    _t
      ..troca(0, 0, duracao: entrega ? 300 : 240, curva: curvaEase, seco: s)
      ..troca(1, 0, duracao: entrega ? 300 : 180, curva: curvaEase, seco: s)
      ..troca(2, 0, duracao: entrega ? 400 : 200, curva: entrega ? const Cubic(.4, 0, .6, 1) : const Cubic(.32, 0, .67, 0), seco: s);
    final f = _antes;
    if (!entrega && f?.context != null) f!.requestFocus();
    if (s) _parou();
  }

  void _parou() {
    if (_saindo && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.aoSumir() : null);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final area = c.biggest;
      final j = Rect.fromCenter(
        center: area.center(Offset.zero),
        width: (area.width - 48).clamp(0, 1080),
        height: (area.height - 48).clamp(0, 760),
      );
      final centro = (widget.origem?.center ?? j.center) - j.topLeft;
      return IgnorePointer(
        ignoring: _saindo,
        child: ExcludeSemantics(
          excluding: _saindo,
          child: BlockSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: widget.aoEsc,
                  child: AnimatedBuilder(
                    animation: _t,
                    builder: (_, filho) => _t[0] <= 0
                        ? const SizedBox.expand()
                        : BackdropFilter(filter: _desfoque(8 * _t[0].clamp(0, 1).toDouble()), child: filho),
                    child: Movido(
                      repinta: _t,
                      opacidade: () => _t[0].clamp(0, 1),
                      child: const ColoredBox(color: Color.fromRGBO(226, 228, 236, .5), child: SizedBox.expand()),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: j,
                  child: Movido(
                    repinta: _t,
                    opacidade: () => _t[1].clamp(0, 1),
                    transforma: (z) => _entregou
                        ? matrizCss(sx: .985 + .015 * _t[2], centro: z.center(Offset.zero))
                        : _t[2] == 1
                        ? null
                        : matrizCss(sx: .94 + .06 * _t[2], centro: centro),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        color: const Color.fromRGBO(252, 252, 254, .9),
                        boxShadow: const [
                          BoxShadow(color: Color.fromRGBO(30, 34, 50, .22), offset: Offset(0, 24), blurRadius: 64),
                        ],
                      ),
                      child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        explicitChildNodes: true,
                        label: widget.rotulo,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: FocusScope(
                            node: _foco,
                            autofocus: true,
                            onKeyEvent: (_, e) {
                              if (e is KeyUpEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
                              widget.aoEsc();
                              return KeyEventResult.handled;
                            },
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Botão redondo de 44 no canto da janela.
class FechaJanela extends StatelessWidget {
  const FechaJanela({super.key, required this.aoTocar});
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Fechar',
    escala: .94,
    aoTocar: aoTocar,
    construtor: (_, c) => Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.fromRGBO(255, 255, 255, c.apontado ? 1 : .72),
        boxShadow: const [BoxShadow(color: Color.fromRGBO(30, 34, 50, .12), offset: Offset(0, 2), blurRadius: 8)],
      ),
      child: const Icone(Icones.fechar, tamanho: 20, traco: 1.9),
    ),
  );
}
