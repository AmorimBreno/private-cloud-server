import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../movimento/pecas/pecas.dart';
import '../../vidro/pasta.dart';
import 'arte.dart';
import 'camada.dart';
import 'figurinhas.dart';
import 'onda.dart';
import 'peles.dart';

/// Abre "Nova pasta". [aoCriar] recebe o nome e o estilo quando a janela sai.
void abreNovaPasta(
  BuildContext context, {
  required FocusNode volta,
  required void Function(String nome, Map<String, Object?> estilo) aoCriar,
}) => abreCamada(
  context,
  rotulo: 'Nova pasta',
  volta: volta,
  monta: (_, remove) => NovaPasta(aoFechar: remove, aoCriar: aoCriar),
);

const _nomesCor = {
  'vidro': 'Vidro', 'azul': 'Azul', 'rosa': 'Rosa', 'amarelo': 'Amarelo', //
  'lilas': 'Lilás', 'turquesa': 'Turquesa', 'coral': 'Coral', 'verde': 'Verde',
};
const _max = 3;

class NovaPasta extends StatefulWidget {
  const NovaPasta({super.key, required this.aoFechar, required this.aoCriar});
  final VoidCallback aoFechar;
  final void Function(String nome, Map<String, Object?> estilo) aoCriar;

  @override
  State<NovaPasta> createState() => _NovaPastaState();
}

class _NovaPastaState extends State<NovaPasta> with TickerProviderStateMixin {
  // 0: véu, 1: entrada do painel, 2: saída do painel, 3: saída de tudo
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 260, curva: curvaEase),
    Transicao(duracao: 440),
    Transicao(duracao: 200, curva: curvaSaida),
    Transicao(duracao: 200, curva: Curves.easeIn),
  ], aoParar: _parou);
  late final _onda = AnimationController(vsync: this, duration: const Duration(seconds: 1), value: 1);
  late final _nega = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final _solta = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))
    ..addStatusListener((s) {
      if (s.isCompleted) setState(() => _levando = null);
    });
  final _segundos = ValueNotifier<double>(0);
  late final Ticker _volta = createTicker((d) => _segundos.value = d.inMicroseconds / 1e6);
  final _nome = TextEditingController();
  final _palco = GlobalKey();
  final _raiz = GlobalKey();

  CorPasta _cor = CorPasta.vidro, _antes = CorPasta.vidro;
  final List<Colada> _coladas = [];
  int _proximo = 1;
  bool _saindo = false, _montou = false;
  String _aviso = '';

  // O que está na mão: a figurinha e, se veio da pasta, qual era.
  String? _levando;
  int? _levandoId;
  final _mao = ValueNotifier<Offset>(Offset.zero);
  Offset _pegou = Offset.zero;

  bool get _calmo => calmo(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_montou) return;
    _montou = true;
    _t
      ..vai(0, 1, seco: _calmo)
      ..vai(1, 1, seco: _calmo);
    if (!_calmo) unawaited(_volta.start());
  }

  @override
  void dispose() {
    _t.dispose();
    _onda.dispose();
    _nega.dispose();
    _solta.dispose();
    _volta.dispose();
    _segundos.dispose();
    _nome.dispose();
    _mao.dispose();
    super.dispose();
  }

  void _parou() {
    if (_saindo) widget.aoFechar();
  }

  void _fecha() {
    if (_saindo) return;
    _saindo = true;
    if (_calmo) return widget.aoFechar();
    _t
      ..vai(2, 1)
      ..vai(3, 1);
  }

  void _cria() {
    if (_saindo) return;
    widget.aoCriar(
      _nome.text,
      estiloPasta(_cor, [
        for (final c in _coladas)
          if (!c.saindo) (c.nome, c.x, c.y, c.giro),
      ]),
    );
    _fecha();
  }

  void _pinta(CorPasta c) {
    if (c == _cor) return;
    setState(() {
      _antes = _cor;
      _cor = c;
    });
    _calmo ? _onda.value = 1 : unawaited(_onda.forward(from: 0));
  }

  // ---- figurinhas
  int get _usadas => _coladas.where((c) => !c.saindo).length;

  void _cola(String nome, [Offset? em]) {
    if (_usadas >= _max) {
      setState(() => _aviso = 'Máximo de $_max figurinhas.');
      if (!_calmo) unawaited(_nega.forward(from: 0));
      return;
    }
    final l = lugarLivre(_coladas), p = em == null ? null : _dentro(em);
    setState(() {
      _aviso = '';
      _coladas.add(Colada(_proximo++, nome, p?.dx ?? l.$1, p?.dy ?? l.$2, l.$3));
    });
  }

  static Offset _dentro(Offset p) => Offset(p.dx.clamp(42.0, 178.0), p.dy.clamp(78.0, 148.0));

  void _pega(Offset global, String nome, int? id) {
    _solta.stop();
    _pegou = global;
    _mao.value = _naRaiz(global);
    setState(() {
      _levando = nome;
      _levandoId = id;
      _solta.value = 0;
    });
  }

  Offset _naRaiz(Offset g) => (_raiz.currentContext!.findRenderObject()! as RenderBox).globalToLocal(g);

  void _largou(Offset global) {
    final nome = _levando, id = _levandoId;
    if (nome == null) return;
    final peca = _coladas.where((c) => c.id == id).firstOrNull;
    // Mal saiu do lugar: foi um toque.
    if ((global - _pegou).distance < 6) {
      setState(() => _levando = null);
      peca == null ? _cola(nome) : setState(() => peca.saindo = true);
      return;
    }
    final p = (_palco.currentContext!.findRenderObject()! as RenderBox).globalToLocal(global);
    if (p.dx > 14 && p.dx < 206 && p.dy > 40 && p.dy < 176) {
      setState(() {
        _levando = null;
        if (peca != null) {
          final d = _dentro(p);
          peca
            ..x = d.dx
            ..y = d.dy
            ..vez += 1;
        }
      });
      if (peca == null) _cola(nome, p);
    } else {
      setState(() => _coladas.remove(peca));
      if (_calmo) {
        setState(() => _levando = null);
      } else {
        unawaited(_solta.forward(from: 0));
      }
    }
  }

  Widget _arrasta(String nome, int? id, Widget child) => GestureDetector(
    excludeFromSemantics: true,
    onPanStart: (d) => _pega(d.globalPosition, nome, id),
    onPanUpdate: (d) => _mao.value = _naRaiz(d.globalPosition),
    onPanEnd: (d) => _largou(d.globalPosition),
    onPanCancel: () {
      if (_levando != null && !_solta.isAnimating) setState(() => _levando = null);
    },
    child: child,
  );

  // ---- montagem
  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (_, e) => teclaDaCamada(e, {const SingleActivator(LogicalKeyboardKey.escape): _fecha}),
    child: Stack(
      key: _raiz,
      fit: StackFit.expand,
      children: [
        Veu(repinta: _t, opacidade: () => _t[0] * (1 - _t[3]), aoTocar: _fecha),
        LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - 48)),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () {},
                    child: Vidro(
                      raio: 28,
                      cor: const Color.fromRGBO(252, 252, 254, .86),
                      desfoque: 30,
                      sombras: [sombraCss(24, 64, .22)],
                      repinta: _t,
                      opacidade: () => (_t[1] / .45).clamp(0.0, 1.0) * (1 - _t[3]),
                      transforma: (_) => matrizCss(sx: (.6 + .4 * _t[1]) * (1 - .08 * _t[2])),
                      child: Padding(padding: const EdgeInsets.all(25), child: _conteudo()),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_levando case final n?)
          Positioned(
            left: 0,
            top: 0,
            child: IgnorePointer(
              child: Movido(
                repinta: Listenable.merge([_mao, _solta]),
                opacidade: () => _solta.value == 0 ? 1 : somePeel(_solta.value),
                transforma: (_) {
                  final m = Matrix4.translationValues(_mao.value.dx - 50, _mao.value.dy - 50, 0)
                    ..multiply(matrizCss(graus: -7, centro: const Offset(50, 50)));
                  return _solta.value == 0 ? m : (m..multiply(descola(_solta.value, const Offset(50, 50))));
                },
                child: RawImage(
                  image: ArteArquivos.figurinha(n),
                  width: 100,
                  height: 100,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  static final _rotulo = figtree(13, peso: 600, cor: Cores.apagado);

  Widget _conteudo() => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 18,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(header: true, child: Text('Nova pasta', style: figtree(22, peso: 800, espaco: -.01))),
          _BotaoVidro(
            rotulo: 'Fechar',
            aoTocar: _fecha,
            largura: 44,
            child: const Icone(Icones.fechar, tamanho: 18, cor: Cores.tinta),
          ),
        ],
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _pasta(),
                const SizedBox(height: 14),
                Text('Nome', style: _rotulo),
                const SizedBox(height: 6),
                _campo(),
                const SizedBox(height: 14),
                Semantics(header: true, child: Text('Cor', style: _rotulo)),
                Wrap(spacing: 4, runSpacing: 4, children: [for (final c in CorPasta.todas) _amostra(c)]),
              ],
            ),
          ),
          SizedBox(width: 250.18, child: _bandeja()),
        ],
      ),
      Row(
        spacing: 10,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Semantics(
            liveRegion: true,
            label: _aviso,
            child: const SizedBox.shrink(),
          ),
          _BotaoVidro(
            rotulo: 'Cancelar',
            aoTocar: _fecha,
            lado: 20,
            child: Text('Cancelar', style: figtree(14, peso: 600)),
          ),
          _BotaoVidro(
            rotulo: 'Criar pasta',
            aoTocar: _cria,
            lado: 24,
            cor: const Color.fromRGBO(203, 188, 243, .62),
            borda: const Color.fromRGBO(255, 255, 255, .7),
            sombra: const SombraFora(999, 2, 8, .22, Color.fromRGBO(120, 90, 200, 1)),
            child: Text('Criar pasta', style: figtree(14, peso: 700)),
          ),
        ],
      ),
    ],
  );

  Widget _campo() => CustomPaint(
    painter: const _FundoNome(),
    child: SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        child: CampoTexto(
          rotulo: 'Nome',
          controller: _nome,
          dica: 'Nova pasta',
          autofocus: true,
          estilo: figtree(15, peso: 500),
          aoEnviar: (_) => _cria(),
        ),
      ),
    ),
  );

  Widget _amostra(CorPasta c) => Clicavel(
    rotulo: _nomesCor[c.id]!,
    escolhido: c == _cor,
    escala: 1,
    aoTocar: () => _pinta(c),
    construtor: (_, _) => CustomPaint(size: const Size(44, 44), painter: _Amostra(c, c == _cor)),
  );

  Widget _pasta() => Container(
    height: 290,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color.fromRGBO(22, 24, 29, .045),
      borderRadius: BorderRadius.circular(20),
    ),
    child: SizedBox(
      width: 341,
      height: 273,
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: 220,
        maxWidth: 220,
        minHeight: 176,
        maxHeight: 176,
        child: Transform.scale(
          scale: 1.55,
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: _palco,
            width: 220,
            height: 176,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Semantics(
                    image: true,
                    label: 'Pasta, cor ${_nomesCor[_cor.id]}',
                    child: Movido(
                      repinta: _onda,
                      transforma: (_) {
                        if (_onda.value == 1) return null;
                        final (g, e) = balanco(_onda.value);
                        return matrizCss(graus: g * 180 / math.pi, sx: e, centro: const Offset(110, 176 * .95));
                      },
                      child: CustomPaint(
                        painter: _Troca(
                          _onda,
                          _antes,
                          _cor,
                          MediaQuery.devicePixelRatioOf(context) * 1.55,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_usadas < _max) _vaga(),
                for (final c in _coladas)
                  Positioned(
                    key: ValueKey(c.id),
                    left: c.x - 32,
                    top: c.y - 32,
                    child: _arrasta(
                      c.nome,
                      c.id,
                      FigurinhaColada(
                        dado: c,
                        vez: c.vez,
                        saindo: c.saindo,
                        escondida: _levando != null && _levandoId == c.id,
                        aoTocar: () => setState(() => c.saindo = true),
                        aoSair: () => setState(() => _coladas.remove(c)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _vaga() {
    final (x, y, g) = lugarLivre(_coladas);
    return Positioned(
      left: x - 32,
      top: y - 32,
      width: 64,
      height: 64,
      child: Vaga(relogio: _segundos, giro: g),
    );
  }

  Widget _bandeja() {
    final cheia = _usadas >= _max;
    final nomes = ArteArquivos.figurinhas.keys.toList();
    Widget botao(int i) => _arrasta(
      nomes[i],
      null,
      BotaoFigurinha(
        nome: nomes[i],
        aoTocar: () => _cola(nomes[i]),
        relogio: i < 3 && !cheia ? _segundos : null,
        atraso: 1.2 + i * .1,
      ),
    );
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(header: true, child: Text('Figurinhas', style: _rotulo)),
            Movido(
              repinta: _nega,
              transforma: (_) {
                final t = _nega.value;
                if (t == 0 || t == 1) return null;
                // 20% e 60% à esquerda, 40% e 80% à direita.
                const x = [0.0, -5.0, 5.0, -5.0, 5.0, 0.0];
                final k = (t * 5).floor().clamp(0, 4);
                return matrizCss(dx: x[k] + (x[k + 1] - x[k]) * curvaEase.transform(t * 5 - k));
              },
              child: Text('$_usadas de $_max', style: _rotulo),
            ),
          ],
        ),
        AnimatedOpacity(
          opacity: cheia ? .38 : 1,
          duration: _calmo ? Duration.zero : const Duration(milliseconds: 250),
          curve: curvaEase,
          child: Column(
            spacing: 8,
            children: [
              for (var l = 0; l < nomes.length; l += 3)
                Row(
                  spacing: 8,
                  children: [
                    for (var i = l; i < l + 3; i++)
                      Expanded(child: i < nomes.length ? botao(i) : const SizedBox()),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A pasta velha inteira e a nova por cima, recortada pela onda.
class _Troca extends CustomPainter {
  _Troca(this.t, this.de, this.para, this.densidade)
    : _velha = _pintor(de, densidade),
      _nova = _pintor(para, densidade),
      super(repaint: t);
  final Animation<double> t;
  final CorPasta de, para;
  final double densidade;
  final PintorPasta _velha, _nova;

  static PintorPasta _pintor(CorPasta c, double densidade) => PintorPasta(
    pele: PelePasta(
      cor: c,
      papel1: ArteArquivos.papel('azul'),
      papel2: ArteArquivos.papel('por'),
      papel3: ArteArquivos.papel('mar'),
    ),
    abertura: () => Abertura.fechada,
    densidade: densidade,
    repaint: null,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (t.value < 1) {
      _velha.paint(canvas, size);
      canvas
        ..save()
        ..clipPath(recorteOnda(t.value, size));
      _nova.paint(canvas, size);
      canvas.restore();
    } else {
      _nova.paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(_Troca v) => v.de != de || v.para != para || v.densidade != densidade;
}

class _Amostra extends CustomPainter {
  const _Amostra(this.cor, this.escolhida);
  final CorPasta cor;
  final bool escolhida;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = Rect.fromCircle(center: c, radius: 14);
    if (escolhida) {
      canvas
        ..drawCircle(c, 19, Paint()..color = Cores.tinta)
        ..drawCircle(c, 17, Paint()..color = const Color(0xffffffff));
    }
    final p = Paint();
    if (cor.id == 'vidro') {
      p.shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffffffff), Color(0xffd5d8e0)],
      ).createShader(r);
    } else {
      p.color = cor.fundo;
    }
    canvas.drawCircle(c, 14, p);
    if (!escolhida) {
      canvas.drawCircle(
        c,
        13.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color.fromRGBO(0, 0, 0, .14),
      );
    }
  }

  @override
  bool shouldRepaint(_Amostra v) => v.cor.id != cor.id || v.escolhida != escolhida;
}

class _FundoNome extends CustomPainter {
  const _FundoNome();
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(16));
    void traco(double d, Color c) => canvas.drawRRect(
      r.deflate(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = c,
    );
    canvas.drawRRect(r, Paint()..color = const Color.fromRGBO(255, 255, 255, .7));
    traco(1.5, const Color.fromRGBO(22, 24, 29, .1));
    traco(.5, const Color.fromRGBO(255, 255, 255, .95));
  }

  @override
  bool shouldRepaint(_FundoNome v) => false;
}

class _BotaoVidro extends StatelessWidget {
  const _BotaoVidro({
    required this.rotulo,
    required this.aoTocar,
    required this.child,
    this.lado = 0,
    this.largura,
    this.cor = const Color.fromRGBO(255, 255, 255, .62),
    this.borda = const Color.fromRGBO(255, 255, 255, .9),
    this.sombra = const SombraFora(999, 2, 8, .1),
  });
  final String rotulo;
  final VoidCallback aoTocar;
  final Widget child;
  final double lado;
  final double? largura;
  final Color cor, borda;
  final SombraFora sombra;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    construtor: (_, _) => CustomPaint(
      painter: sombra,
      child: Container(
        height: 44,
        width: largura,
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: lado),
        decoration: BoxDecoration(
          color: cor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: borda),
        ),
        child: child,
      ),
    ),
  );
}
