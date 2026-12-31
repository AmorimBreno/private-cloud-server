import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/enfeite_contrato.dart';
import '../../../cena/geral.dart';
import '../../../comum/botao.dart';
import '../../../comum/icones.dart';
import '../../../comum/interacao.dart';
import '../../../comum/superficie.dart';
import '../../../comum/tipo.dart';
import '../../../movimento/pecas/base.dart';
import '../../../movimento/transicao.dart';

/// A bandeja de enfeites: tocar põe na estante; arrastar leva na mão.
class Bandeja extends StatefulWidget {
  const Bandeja({
    super.key,
    required this.chave,
    required this.aberta,
    required this.geral,
    required this.foco,
    required this.naVista,
    this.loja,
  });
  final GlobalKey chave;
  final ValueNotifier<bool> aberta;
  final EstanteGeral geral;
  final FocusNode foco;

  /// Leva um ponto da janela para a estante.
  final Offset Function(Offset global) naVista;
  final LojaDeEnfeites? loja;

  @override
  State<Bandeja> createState() => _BandejaState();
}

class _BandejaState extends State<Bandeja> with SingleTickerProviderStateMixin {
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 180, curva: curvaEase),
    Transicao(duracao: 260),
  ], aoParar: () => setState(() {}));
  final Map<String, Enfeite> _minis = {};
  final FocusScopeNode _escopo = FocusScopeNode(debugLabel: 'enfeites');

  @override
  void initState() {
    super.initState();
    widget.aberta.addListener(_mudou);
  }

  @override
  void dispose() {
    widget.aberta.removeListener(_mudou);
    _t.dispose();
    _escopo.dispose();
    for (final e in _minis.values) {
      e.solta();
    }
    super.dispose();
  }

  void _mudou() {
    final v = widget.aberta.value, seco = calmo(context);
    setState(() {});
    _t.vai(0, v ? 1 : 0, seco: seco);
    _t.troca(1, v ? 1 : 0, duracao: seco ? 0 : (v ? 300 : 260));
    if (v) {
      _escopo.requestFocus();
    } else if (_escopo.hasFocus) {
      widget.foco.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loja = widget.loja, aberta = widget.aberta.value;
    // Com um enfeite na mão a miniatura continua viva: é ela que o segue.
    if (loja == null ||
        (!aberta && !_t.anda && _t[0] == 0 && !widget.geral.arrastando)) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: 18,
      right: 18,
      bottom: 18,
      child: Center(
        child: IgnorePointer(
          ignoring: !aberta,
          child: ConstrainedBox(
            key: widget.chave,
            constraints: BoxConstraints(
              maxWidth: 940,
              maxHeight: (widget.geral.alto * .6).clamp(0, 330),
            ),
            child: Vidro(
              cor: const Color.fromRGBO(255, 255, 255, .93),
              repinta: _t,
              opacidade: () => _t[0],
              transforma: (_) =>
                  Matrix4.translationValues(0, 28 * (1 - _t[1]), 0),
              child: FocusScope(
                node: _escopo,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      _cabeca(),
                      Flexible(child: _grade(loja)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cabeca() => SizedBox(
    height: 36,
    child: Row(
      children: [
        const SizedBox(width: 8),
        Semantics(
          header: true,
          child: Text('Decoração', style: figtree(16, peso: 700)),
        ),
        const Spacer(),
        Botao(
          rotulo: 'Fechar decoração',
          tipo: TipoBotao.simples,
          icone: const Icone(Icones.fechar, tamanho: 17),
          aoTocar: () => widget.aberta.value = false,
        ),
      ],
    ),
  );

  Widget _grade(LojaDeEnfeites loja) => LayoutBuilder(
    builder: (context, l) {
      final n = ((l.maxWidth + 4) / 88).floor().clamp(1, 99);
      final w = (l.maxWidth - (n - 1) * 4) / n;
      return SingleChildScrollView(
        child: Align(
          alignment: Alignment.topLeft,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final nome in loja.nomes)
                _Mini(
                  key: ValueKey(nome),
                  largura: w,
                  enfeite: _minis[nome] ??= loja.cria(nome, calmo: true)!,
                  geral: widget.geral,
                  naVista: widget.naVista,
                  aoPor: (p, h) => widget.geral.caiNoLivre(nome, p.dx, p.dy, h),
                  aoPegar: (p) {
                    if (!widget.geral.pegaDaBandeja(nome, p.dx, p.dy)) {
                      return false;
                    }
                    widget.aberta.value = false;
                    return true;
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Mini extends StatefulWidget {
  const _Mini({
    super.key,
    required this.largura,
    required this.enfeite,
    required this.geral,
    required this.naVista,
    required this.aoPor,
    required this.aoPegar,
  });
  final double largura;
  final Enfeite enfeite;
  final EstanteGeral geral;
  final Offset Function(Offset global) naVista;
  final void Function(Offset onde, double altura) aoPor;
  final bool Function(Offset onde) aoPegar;

  @override
  State<_Mini> createState() => _MiniState();
}

class _MiniState extends State<_Mini> {
  Offset? _de;
  bool _leva = false, _levou = false;
  final Stopwatch _t = Stopwatch()..start();

  double get _agora => _t.elapsedMicroseconds / 1000;

  void _fim(PointerEvent e, bool cancela) {
    _de = null;
    if (!_leva) return;
    _leva = false;
    widget.geral.solta(_agora, cancela: cancela);
    WidgetsBinding.instance.addPostFrameCallback((_) => _levou = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.enfeite.tamanho;
    final k = 64 / (t.width > t.height ? t.width : t.height);
    return Listener(
      onPointerDown: (e) {
        if (e.buttons & kPrimaryButton != 0) _de = e.position;
      },
      onPointerMove: (e) {
        final de = _de;
        if (de == null) return;
        final p = widget.naVista(e.position);
        if (!_leva && (e.position - de).distance > 5) {
          _leva = _levou = widget.aoPegar(p);
          if (!_leva) _de = null;
        }
        if (_leva) widget.geral.move(p.dx, p.dy, _agora);
      },
      onPointerUp: (e) => _fim(e, false),
      onPointerCancel: (e) => _fim(e, true),
      child: Clicavel(
        rotulo: 'Pôr ${widget.enfeite.rotulo.toLowerCase()}',
        raio: 14,
        escala: 1,
        aoTocar: () {
          if (_levou) return;
          final b = context.findRenderObject()! as RenderBox;
          final pe = b.localToGlobal(
            Offset(b.size.width / 2, b.size.height / 2 + t.height * k / 2),
          );
          widget.aoPor(widget.naVista(pe), t.height * k);
        },
        construtor: (_, c) => ListenableBuilder(
          listenable: c.muda,
          builder: (_, filho) => Container(
            width: widget.largura,
            height: 84,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Color.fromRGBO(22, 24, 29, .055 * c.sobre),
            ),
            child: filho,
          ),
          child: AnimatedSlide(
            offset: Offset(0, c.apontado ? -4 / (t.height * k) : 0),
            duration: Duration(milliseconds: calmo(context) ? 0 : 250),
            curve: curvaPadrao,
            child: CustomPaint(
              size: t * k,
              painter: _PintorMini(
                widget.enfeite,
                k,
                MediaQuery.devicePixelRatioOf(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorMini extends CustomPainter {
  _PintorMini(this.e, this.k, this.dens);
  final Enfeite e;
  final double k, dens;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(k);
    e.pinta(canvas, k * dens);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PintorMini v) => v.e != e || v.k != k || v.dens != dens;
}
