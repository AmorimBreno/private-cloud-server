import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/arquivos.dart';
import '../../movimento/pecas/pecas.dart';
import 'aberto.dart';
import 'camada.dart';
import 'folhas.dart';
import 'previa.dart';
import 'visualizador.dart';

const _branco = Color(0xffffffff);
const _vidro = Color.fromRGBO(255, 255, 255, .14);

/// Foto e vídeo na janela toda, com aproximar, arrastar e a fita embaixo.
class TelaCheia extends StatefulWidget {
  const TelaCheia({
    super.key,
    required this.loja,
    required this.pasta,
    required this.item,
    required this.aoMudar,
    required this.aoSair,
  });
  final LojaArquivos loja;
  final String pasta;
  final ItemArquivo item;
  final void Function(ItemArquivo) aoMudar;
  final VoidCallback aoSair;

  @override
  State<TelaCheia> createState() => _TelaCheiaState();
}

class _TelaCheiaState extends State<TelaCheia> with TickerProviderStateMixin {
  // 0: entrada, 1: saída, 2: escala, 3 e 4: deslocamento
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 320),
    Transicao(duracao: 200, curva: Curves.easeIn),
    Transicao(duracao: 280, valor: 1),
    Transicao(duracao: 280),
    Transicao(duracao: 280),
  ], aoParar: () {
    if (_saindo) widget.aoSair();
  });
  late final ListaArquivos _fita = widget.loja.midias(widget.pasta)..addListener(_muda);
  final _rolo = ScrollController();
  final _foco = FocusNode(debugLabel: 'tela cheia');
  late Aberto _a = _novo(widget.item);
  int _i = -1;
  double _k = 1;
  Offset _d = Offset.zero;
  bool _saindo = false, _montou = false;
  Size _vista = Size.zero;

  Aberto _novo(ItemArquivo i) => Aberto(widget.loja, i)..addListener(_muda);
  void _muda() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_acha());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foco.requestFocus();
    });
  }

  Future<void> _acha() async {
    await _fita.rele();
    final i = await _fita.procura(widget.item.id);
    if (!mounted) return;
    setState(() => _i = i);
    _mostraNaFita();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_montou) return;
    _montou = true;
    _t.vai(0, 1, seco: calmo(context));
  }

  @override
  void dispose() {
    _a
      ..removeListener(_muda)
      ..dispose();
    _fita
      ..removeListener(_muda)
      ..dispose();
    _t.dispose();
    _rolo.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _sai() {
    if (_saindo) return;
    _saindo = true;
    widget.aoMudar(_a.item);
    calmo(context) ? widget.aoSair() : _t.vai(1, 1);
  }

  Future<void> _vai(int j) async {
    if (_fita.total == 0 || _saindo) return;
    final k = j % _fita.total, x = (await _fita.faixa(k, k)).firstOrNull;
    if (x == null || !mounted || k == _i) return;
    _a
      ..removeListener(_muda)
      ..dispose();
    _escala(1);
    unawaited(widget.loja.usou(x));
    setState(() {
      _i = k;
      _a = _novo(x);
    });
    _mostraNaFita();
  }

  void _mostraNaFita() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_rolo.hasClients) return;
    final p = _rolo.position;
    final x = (_i * 82 + 36 - p.viewportDimension / 2).clamp(0.0, p.maxScrollExtent);
    calmo(context)
        ? _rolo.jumpTo(x)
        : unawaited(_rolo.animateTo(x, duration: const Duration(milliseconds: 280), curve: curvaPadrao));
  });

  // ---- aproximar
  void _escala(double k) {
    _k = k.clamp(1.0, 4.0);
    _d = _prende(_d);
    final seco = calmo(context);
    _t
      ..troca(2, _k, duracao: 280, seco: seco)
      ..troca(3, _d.dx, duracao: 280, seco: seco)
      ..troca(4, _d.dy, duracao: 280, seco: seco);
    setState(() {});
  }

  Offset _prende(Offset d) {
    final x = _vista.width * (_k - 1) / 2, y = _vista.height * (_k - 1) / 2;
    return Offset(d.dx.clamp(-x, x), d.dy.clamp(-y, y));
  }

  void _arrasta(DragUpdateDetails e) {
    if (_k == 1) return;
    _d = _prende(_d + e.delta);
    _t
      ..vai(3, _d.dx, seco: true)
      ..vai(4, _d.dy, seco: true);
  }

  KeyEventResult _tecla(KeyEvent e) {
    void mais() => _escala(_k * 1.5);
    void menos() => _escala(_k / 1.5);
    SingleActivator s(LogicalKeyboardKey k) => SingleActivator(k);
    return teclaDaCamada(e, {
      s(LogicalKeyboardKey.escape): _sai,
      s(LogicalKeyboardKey.space): _sai,
      s(LogicalKeyboardKey.arrowLeft): () => unawaited(_vai(_i - 1)),
      s(LogicalKeyboardKey.arrowRight): () => unawaited(_vai(_i + 1)),
      const CharacterActivator('+'): mais,
      const CharacterActivator('='): mais,
      s(LogicalKeyboardKey.numpadAdd): mais,
      const CharacterActivator('-'): menos,
      s(LogicalKeyboardKey.numpadSubtract): menos,
      s(LogicalKeyboardKey.digit0): () => _escala(1),
    });
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    onKeyEvent: (_, e) => _tecla(e),
    child: Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Tela cheia',
      child: Stack(
        fit: StackFit.expand,
        children: [
          Veu(
            repinta: _t,
            opacidade: _op,
            aoTocar: () {},
            cor: const Color.fromRGBO(13, 14, 18, .86),
            desfoque: 40,
            saturacao: 1.4,
          ),
          Movido(
            repinta: _t,
            opacidade: _op,
            transforma: (s) {
              final e = (.97 + .03 * _t[0]) * (1 - .02 * _t[1]);
              return e == 1 ? null : matrizCss(sx: e, centro: s.center(Offset.zero));
            },
            child: Column(
              children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14), child: _alto()),
                Expanded(child: _meio()),
                SizedBox(height: 82, child: _fitaDeCapas()),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  double _op() => _t[0] * (1 - _t[1]);

  Widget _botao(String rotulo, DadoIcone i, VoidCallback? f, {double lado = 38, double desenho = 18}) => Clicavel(
    rotulo: rotulo,
    aoTocar: f,
    escala: .94,
    construtor: (_, c) => CustomPaint(
      painter: _Bolha(c),
      child: SizedBox.square(
        dimension: lado,
        child: Center(child: Icone(i, tamanho: desenho, cor: _branco)),
      ),
    ),
  );

  Widget _alto() => Row(
    children: [
      Expanded(
        child: Text(
          _i < 0 ? '' : '${_i + 1} / ${_fita.total}',
          style: figtree(13, peso: 600, cor: const Color.fromRGBO(255, 255, 255, .82)),
        ),
      ),
      Flexible(
        child: Text(
          _a.item.nome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: figtree(14, peso: 700, cor: _branco),
        ),
      ),
      Expanded(
        flex: 2,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 8,
          children: [
            if (_a.ehImagem) ...[
              SeletorQualidade(escuro: true, original: _a.original, aoEscolher: (o) => _a.escolhe(original: o)),
              _botao('Afastar', Icones.afastar, _k > 1 ? () => _escala(_k / 1.5) : null),
              SizedBox(
                width: 44,
                child: Text(
                  '${(_k * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: figtree(12, peso: 600, cor: _branco, numerosIguais: true),
                ),
              ),
              _botao('Aproximar', Icones.aproximar, _k < 4 ? () => _escala(_k * 1.5) : null),
              _botao('Ajustar à tela', Icones.ajustarATela, () => _escala(1)),
            ],
            _botao('Baixar', Icones.baixar, () => unawaited(widget.loja.baixa(_a.item))),
            _botao('Sair da tela cheia', Icones.sairDaTelaCheia, _sai),
          ],
        ),
      ),
    ],
  );

  Widget _meio() {
    final t = _a.tocador;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onPanUpdate: _a.ehImagem ? _arrasta : null,
          onDoubleTap: _a.ehImagem ? () => _escala(_k > 1 ? 1 : 2.25) : null,
          child: LayoutBuilder(
            builder: (context, c) {
              _vista = c.biggest;
              final dpr = MediaQuery.devicePixelRatioOf(context);
              return ClipRect(
                child: Movido(
                  repinta: _t,
                  transforma: (s) => _t[2] == 1 && _t[3] == 0 && _t[4] == 0
                      ? null
                      : matrizCss(dx: _t[3], dy: _t[4], sx: _t[2], centro: s.center(Offset.zero)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 84),
                    child:
                        t?.imagem(BoxFit.contain) ??
                        CapaCheia(
                          nucleo: widget.loja.nucleo,
                          item: _a.item,
                          ajuste: BoxFit.contain,
                          original: _a.original ? _a.caminho : null,
                          lado: (_vista.longestSide * dpr * math.min(_k, 2)).round().clamp(1024, 4096),
                        ),
                  ),
                ),
              );
            },
          ),
        ),
        if (_a.buscando) const Center(child: Buscando(escuro: true)),
        if (t != null)
          Center(
            child: ValueListenableBuilder(
              valueListenable: t.tocando,
              builder: (_, toca, _) => Opacity(
                opacity: toca ? 0 : 1,
                child: _botao(toca ? 'Pausar' : 'Reproduzir', Icones.casca70, t.alterna, lado: 68, desenho: 26),
              ),
            ),
          ),
        if (_fita.total > 1) ...[
          Positioned(
            left: 18,
            top: 0,
            bottom: 0,
            child: Center(child: _botao('Anterior', Icones.anterior, () => unawaited(_vai(_i - 1)), lado: 44, desenho: 20)),
          ),
          Positioned(
            right: 18,
            top: 0,
            bottom: 0,
            child: Center(child: _botao('Próximo', Icones.proximo, () => unawaited(_vai(_i + 1)), lado: 44, desenho: 20)),
          ),
        ],
      ],
    );
  }

  Widget _fitaDeCapas() => LayoutBuilder(
    builder: (context, c) {
      final sobra = math.max(18.0, (c.maxWidth - (_fita.total * 82 - 10)) / 2);
      return ListView.builder(
        controller: _rolo,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(sobra, 10, sobra - 10, 18),
        itemExtent: 82,
        itemCount: _fita.total,
        itemBuilder: (_, i) {
          final x = _fita.em(i);
          if (x == null) {
            _fita.olha(i, i);
            return const SizedBox();
          }
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Clicavel(
              rotulo: x.nome,
              escolhido: i == _i,
              raio: 12,
              aoTocar: () => unawaited(_vai(i)),
              construtor: (_, _) => AnimatedOpacity(
                opacity: i == _i ? 1 : .5,
                duration: Duration(milliseconds: calmo(context) ? 0 : 200),
                child: Container(
                  foregroundDecoration: i == _i
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _branco, width: 2),
                        )
                      : null,
                  child: Previa(
                    nucleo: widget.loja.nucleo,
                    item: x,
                    tamanho: const Size(72, 54),
                    raio: 12,
                    sombra: null,
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _Bolha extends CustomPainter {
  _Bolha(this.c) : super(repaint: c.muda);
  final Clique c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = s.center(Offset.zero), r = s.width / 2;
    canvas
      ..drawCircle(p, r, Paint()..color = _vidro.withValues(alpha: .14 + .1 * c.sobre))
      ..drawCircle(
        p,
        r - .5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color.fromRGBO(255, 255, 255, .16),
      );
  }

  @override
  bool shouldRepaint(_Bolha v) => v.c != c;
}
