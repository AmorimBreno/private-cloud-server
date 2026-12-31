/// A pergunta antes de apagar (`LixeiraEsvaziar`, `DispositivosDesconectar`).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';
import 'interacao.dart';
import 'superficie.dart';
import 'tipo.dart';

/// Abre por cima da janela inteira e devolve `true` só se tocaram em [acao].
/// Cancelar e Esc devolvem `false`; o foco volta para onde estava.
///
/// [arte] vai acima do título e traz a própria folga de baixo.
Future<bool> confirma(
  BuildContext context, {
  required Widget arte,
  required String titulo,
  String? detalhe,
  required String acao,
}) {
  final resposta = Completer<bool>();
  final antes = FocusManager.instance.primaryFocus;
  late final OverlayEntry entrada;
  void responde(bool sim) {
    if (resposta.isCompleted) return;
    resposta.complete(sim);
    if (antes?.context != null) antes!.requestFocus();
    entrada
      ..remove()
      ..dispose();
  }

  entrada = OverlayEntry(
    builder: (_) => _Pergunta(
      arte: arte,
      titulo: titulo,
      detalhe: detalhe,
      acao: acao,
      responde: responde,
      // a tela por baixo sumiu sem resposta
      some: () {
        if (!resposta.isCompleted) resposta.complete(false);
      },
    ),
  );
  Overlay.of(context).insert(entrada);
  return resposta.future;
}

class _Pergunta extends StatefulWidget {
  const _Pergunta({
    required this.arte,
    required this.titulo,
    required this.detalhe,
    required this.acao,
    required this.responde,
    required this.some,
  });
  final Widget arte;
  final String titulo, acao;
  final String? detalhe;
  final ValueChanged<bool> responde;
  final VoidCallback some;

  @override
  State<_Pergunta> createState() => _PerguntaState();
}

class _PerguntaState extends State<_Pergunta> with SingleTickerProviderStateMixin {
  static const _dura = 340.0, _duraVeu = 260.0;
  static const _nasce = Cubic(.34, 1.3, .64, 1);

  late final _t = AnimationController(vsync: this, duration: Duration(milliseconds: _dura.round()));
  final _foco = FocusScopeNode(debugLabel: 'confirma');

  double get _veu => curvaEase.transform((_t.value * _dura / _duraVeu).clamp(0.0, 1.0));
  double get _cartao => _nasce.transform(_t.value);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foco.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_t.isCompleted || _t.isAnimating) return;
    calmo(context) ? _t.value = 1 : unawaited(_t.forward());
  }

  @override
  void dispose() {
    widget.some();
    _t.dispose();
    _foco.dispose();
    super.dispose();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    widget.responde(false);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => BlockSemantics(
    child: FocusScope(
      node: _foco,
      onKeyEvent: _tecla,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // tocar fora não responde: só os botões e Esc
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () {},
            child: Vidro(
              raio: 0,
              cor: const Color.fromRGBO(226, 228, 236, .46),
              borda: null,
              sombras: const [],
              desfoque: 14,
              saturacao: 1,
              repinta: _t,
              opacidade: () => _veu,
              child: const SizedBox.expand(),
            ),
          ),
          Center(
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: widget.acao,
              child: SizedBox(
                width: 400,
                child: Vidro(
                  raio: 28,
                  cor: const Color.fromRGBO(255, 255, 255, .92),
                  borda: const Color(0xffffffff),
                  sombras: [sombraCss(24, 60, .2, const Color(0xff141832))],
                  desfoque: 0,
                  repinta: _t,
                  opacidade: () => _veu * _cartao,
                  transforma: (s) => _t.value == 1
                      ? null
                      : matrizCss(sx: .9 + .1 * _cartao, centro: s.center(Offset.zero)),
                  child: _corpo(),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _corpo() => Padding(
    // 26 de folga mais 1 de borda
    padding: const EdgeInsets.all(27),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        widget.arte,
        Semantics(
          header: true,
          child: Text(
            widget.titulo,
            textAlign: TextAlign.center,
            style: figtree(20, peso: 800, altura: 1.2, espaco: -.01),
          ),
        ),
        if (widget.detalhe case final d?)
          Text(d, textAlign: TextAlign.center, style: figtree(14, cor: Cores.apagado, altura: 1.2)),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: _Resposta(
                  'Cancelar',
                  fundo: const Color.fromRGBO(22, 24, 29, .07),
                  cor: Cores.tinta,
                  aoTocar: () => widget.responde(false),
                ),
              ),
              Expanded(
                child: _Resposta(
                  widget.acao,
                  fundo: const Color(0xffa5261e),
                  cor: const Color(0xffffffff),
                  aoTocar: () => widget.responde(true),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Botão `.pr` de 48: clareia 4% sob o ponteiro e afunda ao apertar.
class _Resposta extends StatelessWidget {
  const _Resposta(this.texto, {required this.fundo, required this.cor, required this.aoTocar});
  final String texto;
  final Color fundo, cor;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: texto,
    aoTocar: aoTocar,
    construtor: (_, c) => CustomPaint(
      painter: _Pilula(c, fundo),
      child: SizedBox(
        height: 48,
        child: Center(
          child: Text(texto, maxLines: 1, style: figtree(14, peso: 600, cor: cor)),
        ),
      ),
    ),
  );
}

class _Pilula extends CustomPainter {
  _Pilula(this.c, this.cor) : super(repaint: c.muda);
  final Clique c;
  final Color cor;

  @override
  void paint(Canvas canvas, Size s) {
    final f = 1 + .04 * c.sobre;
    double claro(double v) => (v * f).clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2)),
      Paint()..color = Color.from(alpha: cor.a, red: claro(cor.r), green: claro(cor.g), blue: claro(cor.b)),
    );
  }

  @override
  bool shouldRepaint(_Pilula v) => v.cor != cor;
}
