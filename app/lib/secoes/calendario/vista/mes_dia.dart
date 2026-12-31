import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import 'fluxo.dart';
import 'mes_conta.dart';
import 'mes_semana.dart';

/// O dia aberto: a célula cresce no lugar. De 0 (igual à célula) a 1 (a lista
/// toda); fechar é o mesmo caminho de volta.
class DiaAberto extends StatefulWidget {
  const DiaAberto({
    super.key,
    required this.d,
    required this.cena,
    required this.regua,
    required this.itens,
    required this.versao,
    required this.foca,
    required this.aoFechar,
    required this.aoSumir,
    required this.aoCriar,
    required this.aoDuplo,
    this.levado,
  });
  final String d;
  final Cenario cena;
  final ReguaDoMes regua;
  final List<NaSemana> itens;
  final int versao;

  /// Veio do teclado: o foco vai para o primeiro cartão.
  final bool foca;
  final VoidCallback aoFechar, aoSumir, aoCriar, aoDuplo;
  final String? levado;
  @override
  State<DiaAberto> createState() => DiaAbertoState();
}

const _topo = 66.0, _passo = 30.0;

class DiaAbertoState extends State<DiaAberto> {
  late final _m = Mola([0, _tam], eps: .002);
  final _escopo = FocusNode(debugLabel: 'dia aberto', skipTraversal: true);
  final _mais = FocusNode(debugLabel: 'novo neste dia');
  bool _saindo = false;

  double get _alto => _topo + widget.itens.length * _passo + 8;
  double get _tam => _alto.clamp(widget.regua.h + 8, max(widget.regua.h + 8, widget.regua.alto + 22));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _m.vai([1, _tam], semMovimento: calmo(context));
      final f = widget.itens.isEmpty ? _mais : widget.cena.focos[_k(widget.itens.first)];
      widget.foca ? f?.requestFocus() : _escopo.requestFocus();
    });
  }

  String _k(NaSemana i) => 'dia|${i.e.id}';

  @override
  void didUpdateWidget(DiaAberto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_saindo || oldWidget.itens.length == widget.itens.length) return;
    if (widget.itens.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.aoFechar());
    } else {
      _m.vai([1, _tam], semMovimento: calmo(context));
    }
  }

  void fecha() {
    if (_saindo) return;
    setState(() => _saindo = true);
    _m.vai([0, _m.x[1]], rigidez: const Rigidez(340, 36), semMovimento: calmo(context)).then((b) {
      if (b && mounted) widget.aoSumir();
    });
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      widget.aoFechar();
      return KeyEventResult.handled;
    }
    final s = k == LogicalKeyboardKey.arrowDown ? 1 : (k == LogicalKeyboardKey.arrowUp ? -1 : 0);
    if (s == 0) return KeyEventResult.ignored;
    final l = [for (final i in widget.itens) ?widget.cena.focos[_k(i)], _mais];
    final i = l.indexWhere((f) => f.hasPrimaryFocus);
    l[i < 0 ? (s > 0 ? 0 : l.length - 1) : (i + s) % l.length].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _m.dispose();
    _escopo.dispose();
    _mais.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d, l = widget.itens, r = widget.regua, rola = _alto > _tam + 1;
    final junto = Listenable.merge([_m, r]);
    double q() => _m.visto[0];
    Widget lista = SingleChildScrollView(
      physics: rola && !_saindo ? null : const NeverScrollableScrollPhysics(),
      child: CustomMultiChildLayout(
        delegate: _Lista(this, junto, l, rola ? _alto : null),
        children: [
          for (final i in l)
            LayoutId(
              id: i.e.id,
              child: Movido(
                repinta: junto,
                opacidade: () => i.varios || i.t >= r.cabe ? (q() * 2.4 - .25).clamp(0, 1) : 1,
                child: CartaoVivo(cena: widget.cena, e: i.e, k: _k(i), vaga: i.e.id == widget.levado),
              ),
            ),
        ],
      ),
    );
    if (rola) {
      lista = ShaderMask(
        shaderCallback: (z) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, 1 - 34 / z.height, 1],
          colors: const [branco, branco, Color(0x26ffffff)],
        ).createShader(z),
        child: lista,
      );
    }
    return CustomSingleChildLayout(
      delegate: _Janela(this, junto),
      child: IgnorePointer(
        ignoring: _saindo,
        child: Focus(
          focusNode: _escopo,
          onKeyEvent: _tecla,
          child: Semantics(
            container: true,
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: '${diasSemana[diaSemana(d)]}, ${dataLonga(d)}',
            child: Listener(
              behavior: HitTestBehavior.opaque,

              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(
                    painter: Pinta((c, z) {
                      final rr = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(22));
                      final a = (q() * 5).clamp(0.0, 1.0), s = q().clamp(0.0, 1.0);
                      if (a == 0) return;
                      pintaSombraFora(c, rr, [sombraCss(18, 48, .2 * s), sombraCss(3, 10, .07 * s)]);
                      c
                        ..drawRRect(rr.inflate(1), Paint()..color = Color.fromRGBO(22, 24, 29, .05 * a))
                        ..drawRRect(rr, Paint()..color = branco.withValues(alpha: a));
                    }, d, repaint: junto),
                  ),
                  ClipRRect(borderRadius: BorderRadius.circular(22), child: lista),
                  CustomMultiChildLayout(
                    delegate: _Topo(this, junto),
                    children: [
                      LayoutId(
                        id: 'n',
                        child: Movido(
                          repinta: junto,
                          transforma: (s) => matrizCss(sx: 1 + .5 * q(), centro: Offset(0, s.height / 2)),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => DuploToque.toca(widget.aoFechar, widget.aoDuplo),
                            child: NumeroDoDia(d),
                          ),
                        ),
                      ),
                      LayoutId(
                        id: 'qual',
                        child: Movido(
                          repinta: junto,
                          opacidade: () => (q() * 2.2 - 1.2).clamp(0, 1),
                          child: Txt(
                            diasSemana[diaSemana(d)],
                            14,
                            linha: 26,
                            peso: 500,
                            cor: Cores.apagado,
                            linhas: 1,
                          ),
                        ),
                      ),
                      LayoutId(
                        id: 'mais',
                        child: Movido(
                          repinta: junto,
                          opacidade: () => (q() * 2.2 - 1.2).clamp(0, 1),
                          transforma: (s) =>
                              matrizCss(sx: .6 + .4 * q().clamp(0, 1), centro: s.center(Offset.zero)),
                          child: BotaoMais('Novo evento neste dia', widget.aoCriar, foco: _mais),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A célula de onde ele sai, na régua da vista.
  Rect _celula(Size z) {
    final r = widget.regua, u = r.w / 7, c = diaSemana(widget.d);
    return Rect.fromLTWH(24 + c * u, 30 + r.y(semanaNumero(widget.d)), u, r.h);
  }

  Rect _rect(Size z) {
    final a = _celula(z), q = _m.visto[0], h1 = _m.visto[1], r = widget.regua;
    final w1 = min(r.w, max(r.w / 7 + 40, 268.0));
    final double x1 = (a.center.dx - w1 / 2).clamp(8.0, max(8.0, z.width - w1 - 8));
    final double y1 = (a.top - 10).clamp(4.0, max(4.0, 30 + r.alto - 4 - h1));
    double m(num a, num b) => a + (b - a) * q.toDouble();
    return Rect.fromLTWH(m(a.left, x1), m(a.top, y1), m(a.width, w1), max<double>(20, m(a.height, h1)));
  }
}

class _Janela extends SingleChildLayoutDelegate {
  _Janela(this.s, Listenable l) : super(relayout: l);
  final DiaAbertoState s;
  Rect _r = Rect.zero;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints.tight((_r = s._rect(c.biggest)).size);
  @override
  Offset getPositionForChild(Size size, Size childSize) => _r.topLeft;
  @override
  bool shouldRelayout(_Janela o) => true;
}

class _Lista extends MultiChildLayoutDelegate {
  _Lista(this.s, Listenable l, this.itens, this.alto) : super(relayout: l);
  final DiaAbertoState s;
  final List<NaSemana> itens;
  final double? alto;

  @override
  Size getSize(BoxConstraints c) => Size(c.maxWidth, alto ?? max(20.0, s._m.visto[1]));

  @override
  void performLayout(Size z) {
    final q = s._m.visto[0], r = s.widget.regua, pad = 4 + 10 * q;
    for (final (j, i) in itens.indexed) {
      final y0 = r.topo + min(i.t * passoDaPista, r.cabe * passoDaPista - altoDaLinha + 3);
      layoutChild(i.e.id, BoxConstraints.tight(Size(max(0.0, z.width - 2 * pad), altoDaLinha)));
      positionChild(i.e.id, Offset(pad, y0 + (_topo + j * _passo - y0) * q));
    }
  }

  @override
  bool shouldRelayout(_Lista o) => true;
}

class _Topo extends MultiChildLayoutDelegate {
  _Topo(this.s, Listenable l) : super(relayout: l);
  final DiaAbertoState s;
  @override
  void performLayout(Size z) {
    final q = s._m.visto[0], t = s.widget.regua.topo / 2 - 12;
    final n = layoutChild('n', const BoxConstraints());
    positionChild('n', Offset(4 + 9 * q, t + (19 - t) * q));
    layoutChild('qual', const BoxConstraints());
    positionChild('qual', Offset(13 + n.width * 1.5 + 8, 20));
    layoutChild('mais', const BoxConstraints());
    positionChild('mais', Offset(z.width - 45, 17));
  }

  @override
  bool shouldRelayout(_Topo o) => true;
}

/// O "+" redondo dos dias.
class BotaoMais extends StatelessWidget {
  const BotaoMais(this.rotulo, this.aoTocar, {super.key, this.foco, this.casa = 32});
  final String rotulo;
  final VoidCallback aoTocar;
  final FocusNode? foco;
  final double casa;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    focusNode: foco,
    construtor: (_, c) => AnimatedBuilder(
      animation: c.muda,
      builder: (_, _) => Container(
        width: casa,
        height: casa,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(const Color.fromRGBO(22, 24, 29, .06), tintaForte, c.sobre),
        ),
        child: Icone(Icones.mais, tamanho: 18, cor: Color.lerp(tintaForte, branco, c.sobre)),
      ),
    ),
  );
}
