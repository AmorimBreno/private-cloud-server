import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/arquivos.dart';
import '../../movimento/pecas/pecas.dart';
import 'aberto.dart';
import 'camada.dart';
import 'figurinhas.dart' show SombraFora;
import 'folhas.dart';
import 'tela_cheia.dart';
import 'textos.dart';

/// Abre [item] por cima da janela. As setas andam pelos arquivos da mesma
/// pasta, na ordem da tela.
void abreVisualizador(
  BuildContext context, {
  required LojaArquivos loja,
  required ItemArquivo item,
  required ListaArquivos lista,
  required FocusNode volta,
  Rect? de,
  bool Function(ItemArquivo)? fora,
  void Function(ItemArquivo)? aoFora,
}) => abreCamada(
  context,
  rotulo: 'Visualização de ${item.nome}',
  volta: volta,
  monta: (_, remove) => Visualizador(
    loja: loja,
    item: item,
    lista: lista.pasta == item.pai && lista.busca.isEmpty ? lista : null,
    de: de,
    aoFechar: remove,
    fora: fora,
    aoFora: (i) {
      remove();
      aoFora?.call(i);
    },
  ),
);

class Visualizador extends StatefulWidget {
  const Visualizador({super.key, required this.loja, required this.item, this.lista, this.de, required this.aoFechar, this.fora, this.aoFora});
  final LojaArquivos loja;
  final ItemArquivo item;
  final ListaArquivos? lista;
  final Rect? de;
  final VoidCallback aoFechar;

  /// O arquivo não está neste aparelho e não há conexão: outra tela cuida.
  final bool Function(ItemArquivo)? fora;
  final void Function(ItemArquivo)? aoFora;

  @override
  State<Visualizador> createState() => _VisualizadorState();
}

class _VisualizadorState extends State<Visualizador> with TickerProviderStateMixin {
  // 0: véu, 1: entrada, 2: saída, 3: troca de arquivo
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 260, curva: curvaEase),
    Transicao(duracao: 400),
    Transicao(duracao: 190, curva: Curves.easeIn),
    Transicao(duracao: 360, valor: 1),
  ], aoParar: () {
    if (_saindo) widget.aoFechar();
  });
  late final _zoom = TransicoesCss(this, [Transicao(duracao: 380)]);
  Offset _ponto = Offset.zero;

  late final ListaArquivos _lista = widget.lista ?? widget.loja.lista(widget.item.pai);
  late Aberto _a = _novo(widget.item);
  int _i = -1, _lado = 1;
  bool _saindo = false, _montou = false, _cheia = false;

  Aberto _novo(ItemArquivo i) => Aberto(widget.loja, i)..addListener(_muda);
  void _muda() => setState(() {});

  @override
  void initState() {
    super.initState();
    unawaited(_acha());
  }

  Future<void> _acha() async {
    if (!_lista.pronta) await _lista.rele();
    final i = await _lista.procura(widget.item.id);
    if (mounted) setState(() => _i = i);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_montou) return;
    _montou = true;
    _t
      ..vai(0, 1, seco: calmo(context))
      ..vai(1, 1, seco: calmo(context));
  }

  @override
  void dispose() {
    _a
      ..removeListener(_muda)
      ..dispose();
    if (widget.lista == null) _lista.dispose();
    _t.dispose();
    _zoom.dispose();
    super.dispose();
  }

  int get _quantos => _i < 0 ? 1 : _lista.total - _lista.pastas;
  int get _lugar => _i - _lista.pastas;

  void _fecha() {
    if (_saindo) return;
    _saindo = true;
    calmo(context) ? widget.aoFechar() : _t.vai(2, 1);
  }

  Future<void> _anda(int d) async {
    if (_quantos < 2 || _saindo) return;
    final p = _lista.pastas, j = p + (_lugar + d) % _quantos;
    final x = (await _lista.faixa(j, j)).firstOrNull;
    if (x == null || !mounted) return;
    if (widget.fora?.call(x) ?? false) return widget.aoFora?.call(x);
    _mostra(x, j, d);
  }

  void _mostra(ItemArquivo x, int j, int d) {
    if (x.id == _a.item.id) return;
    _a
      ..removeListener(_muda)
      ..dispose();
    _zoom.vai(0, 0, seco: true);
    unawaited(widget.loja.usou(x));
    setState(() {
      _i = j;
      _lado = d;
      _a = _novo(x);
    });
    _t.troca(3, 1, duracao: 360, de: 0, seco: calmo(context));
  }

  Future<void> _daCheia(ItemArquivo x) async {
    if (x.id != _a.item.id) {
      final j = await _lista.procura(x.id);
      if (!mounted) return;
      _mostra(x, j, 1);
    }
  }

  void _abreCheia() {
    if (_a.tocador case final t? when t.tocando.value) t.alterna();
    setState(() => _cheia = true);
  }

  // ---- tamanho da janela
  (Size, BoxFit) _caixa(Size r) {
    final i = _a.item;
    if (i.tipo != TipoItem.imagem && i.tipo != TipoItem.video) {
      return (Size(math.min(860, r.width * .88), math.min(620, r.height * .84)), BoxFit.cover);
    }
    final a = (i.largura ?? 0) > 0 && (i.altura ?? 0) > 0 ? i.largura! / i.altura! : 1.5;
    final aw = r.width * .9 - 20, ah = r.height * .88 - 20;
    var iw = math.min(aw, ah * a), ih = iw / a;
    var ajuste = BoxFit.cover;
    if (iw < 500) {
      iw = math.min(500, aw);
      ih = math.min(ah, iw / a);
      ajuste = BoxFit.contain;
    }
    return (Size((iw + 20).roundToDouble(), (ih + 20).roundToDouble()), ajuste);
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, e) => _cheia
        ? KeyEventResult.ignored
        : teclaDaCamada(e, {
            const SingleActivator(LogicalKeyboardKey.escape): _fecha,
            const SingleActivator(LogicalKeyboardKey.space): _fecha,
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => unawaited(_anda(-1)),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => unawaited(_anda(1)),
          }),
    child: LayoutBuilder(builder: (context, c) => _janela(c.biggest)),
  );

  Widget _janela(Size r) {
    final (tam, ajuste) = _caixa(r);
    final canto = Offset((r.width - tam.width) / 2, (r.height - tam.height) / 2);
    final de = widget.de == null ? tam.center(Offset.zero) : widget.de!.center - canto;
    return Stack(
      fit: StackFit.expand,
      children: [
        Veu(repinta: _t, opacidade: () => _t[0] * (1 - _t[2]), aoTocar: _fecha),
        Center(
          child: TweenAnimationBuilder<Size>(
            tween: Tween<Size>(end: tam),
            duration: Duration(milliseconds: calmo(context) ? 0 : 450),
            curve: curvaPadrao,
            builder: (_, s, filho) => SizedBox(width: s.width, height: s.height, child: filho),
            child: Vidro(
              raio: 28,
              cor: const Color.fromRGBO(252, 252, 254, .78),
              desfoque: 30,
              sombras: [sombraCss(24, 64, .22)],
              repinta: _t,
              opacidade: () => (_t[1] / .45).clamp(0.0, 1.0) * (1 - _t[2]),
              transforma: (s) => _t[2] > 0
                  ? matrizCss(dy: 16 * _t[2], sx: 1 - .06 * _t[2], centro: s.center(Offset.zero))
                  : _t[1] == 1
                  ? null
                  : matrizCss(sx: .3 + .7 * _t[1], centro: de),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ColoredBox(
                    color: const Color.fromRGBO(22, 24, 29, .045),
                    child: Stack(fit: StackFit.expand, children: _miolo(ajuste)),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_cheia)
          TelaCheia(
            loja: widget.loja,
            pasta: _a.item.pai,
            item: _a.item,
            aoMudar: _daCheia,
            aoSair: () => setState(() => _cheia = false),
          ),
      ],
    );
  }

  List<Widget> _miolo(BoxFit ajuste) {
    final a = _a, midia = a.ehImagem || a.ehVideo;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return [
      Positioned.fill(
        top: midia ? 0 : 64,
        child: Movido(
          repinta: _t,
          opacidade: () => _t[3],
          transforma: (_) => _t[3] == 1 ? null : matrizCss(dx: 30 * _lado * (1 - _t[3])),
          child: a.ehImagem
              ? _Foto(
                  zoom: _zoom,
                  ponto: () => _ponto,
                  aoTocar: a.original
                      ? (p) {
                          _ponto = p;
                          _zoom.vai(0, _zoom[0] == 0 ? 1 : 0, seco: calmo(context));
                        }
                      : null,
                  nome: a.item.nome,
                  child: CapaCheia(
                    nucleo: widget.loja.nucleo,
                    item: a.item,
                    ajuste: ajuste,
                    original: a.original ? a.caminho : null,
                    lado: (1800 * dpr).round().clamp(1024, 4096),
                  ),
                )
              : KeyedSubtree(key: ValueKey(a.item.id), child: Folha(aberto: a)),
        ),
      ),
      if (a.buscando) const Center(child: Buscando()),
      Positioned(left: 12, right: 12, top: 12, child: _alto(a)),
      if (_quantos > 1) ...[
        Positioned(left: 10, top: 0, bottom: 0, child: Center(child: _redondo('Arquivo anterior', Icones.esquerda, () => _anda(-1), 20))),
        Positioned(right: 10, top: 0, bottom: 0, child: Center(child: _redondo('Próximo arquivo', Icones.direita, () => _anda(1), 20))),
        Positioned(
          right: 14,
          bottom: 12,
          child: _Placa(
            dentro: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            raio: 999,
            child: Text('${_lugar + 1} de $_quantos', style: figtree(12, peso: 700, altura: 1.2)),
          ),
        ),
      ],
      if (a.erro.isNotEmpty && a.ehImagem)
        Positioned(
          left: 14,
          bottom: 12,
          child: _Placa(
            dentro: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            raio: 999,
            child: Semantics(liveRegion: true, child: Text(a.erro, style: figtree(12, altura: 1.2))),
          ),
        ),
    ];
  }

  Widget _redondo(String rotulo, DadoIcone i, VoidCallback f, [double lado = 18]) => Clicavel(
    rotulo: rotulo,
    aoTocar: f,
    escala: .94,
    construtor: (_, _) => CustomPaint(
      painter: const SombraFora(20, 2, 8, .1),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color.fromRGBO(255, 255, 255, .72),
          border: Border.all(color: const Color(0xffffffff)),
        ),
        child: Icone(i, tamanho: lado, cor: Cores.tinta),
      ),
    ),
  );

  String get _dados {
    final i = _a.item, n = _a.pdf?.pages.length;
    return [
      especieLonga(i),
      if (n != null) n == 1 ? '1 página' : '$n páginas',
      ?medidas(i),
      tamanho(i.tamanho),
    ].join(' · ');
  }

  Widget _alto(Aberto a) => Row(
    spacing: 10,
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: _Placa(
            dentro: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            raio: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                Text(a.item.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 800, altura: 1.2)),
                Text(
                  _dados,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: figtree(11, cor: Cores.apagado, altura: 1.2),
                ),
              ],
            ),
          ),
        ),
      ),
      if (a.ehImagem)
        SeletorQualidade(
          original: a.original,
          reduzida: a.tamanhoReduzida == null ? '' : tamanho(a.tamanhoReduzida!),
          inteira: tamanho(a.item.tamanho),
          aoEscolher: (o) {
            if (!o) _zoom.vai(0, 0, seco: calmo(context));
            a.escolhe(original: o);
          },
        ),
      Expanded(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 8,
          children: [
            if (a.ehImagem || a.ehVideo)
              _redondo('Abrir em tela cheia', Icones.abrirEmTelaCheia, _abreCheia),
            _redondo('Fechar visualização', Icones.fechar, _fecha),
          ],
        ),
      ),
    ],
  );
}

class _Placa extends StatelessWidget {
  const _Placa({required this.dentro, required this.raio, required this.child});
  final EdgeInsets dentro;
  final double raio;
  final Widget child;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: SombraFora(math.min(raio, 20), 2, 8, .1),
    child: Container(
      padding: dentro,
      decoration: BoxDecoration(
        color: const Color.fromRGBO(255, 255, 255, .84),
        borderRadius: BorderRadius.circular(raio),
        border: Border.all(color: const Color.fromRGBO(255, 255, 255, .85)),
      ),
      child: child,
    ),
  );
}

/// Clicar aproxima 1,8× no ponto; clicar de novo volta.
class _Foto extends StatelessWidget {
  const _Foto({required this.zoom, required this.ponto, required this.aoTocar, required this.nome, required this.child});
  final TransicoesCss zoom;
  final Offset Function() ponto;
  final ValueChanged<Offset>? aoTocar;
  final String nome;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: nome,
    child: MouseRegion(
      cursor: aoTocar == null ? MouseCursor.defer : SystemMouseCursors.zoomIn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: aoTocar == null ? null : (d) => aoTocar!(d.localPosition),
        child: Movido(
          repinta: zoom,
          transforma: (_) => zoom[0] == 0 ? null : matrizCss(sx: 1 + .8 * zoom[0], centro: ponto()),
          child: child,
        ),
      ),
    ),
  );
}

/// Reduzida ou Original, com o tamanho de cada uma. [escuro]: na tela cheia.
class SeletorQualidade extends StatelessWidget {
  const SeletorQualidade({
    super.key,
    required this.original,
    required this.aoEscolher,
    this.reduzida = '',
    this.inteira = '',
    this.escuro = false,
  });
  final bool original, escuro;
  final String reduzida, inteira;
  final ValueChanged<bool> aoEscolher;

  @override
  Widget build(BuildContext context) => Container(
    width: escuro ? 196 : 232,
    height: escuro ? 38 : 46,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      color: escuro ? const Color.fromRGBO(255, 255, 255, .14) : const Color.fromRGBO(255, 255, 255, .72),
      border: Border.all(color: Color.fromRGBO(255, 255, 255, escuro ? .16 : .85)),
    ),
    child: Pilula(
      ativo: original,
      raio: 20,
      sombra: [sombraCss(2, 8, .1)],
      child: Row(
        children: [
          for (final (o, nome, t) in [(false, 'Reduzida', reduzida), (true, 'Original', inteira)])
            Expanded(
              child: PilulaAlvo(
                id: o,
                child: Clicavel(
                  rotulo: nome,
                  marcado: o == original,
                  escala: 1,
                  aoTocar: () => aoEscolher(o),
                  construtor: (_, _) => SizedBox.expand(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          nome,
                          style: figtree(
                            13,
                            peso: 700,
                            altura: 1.15,
                            cor: escuro && o != original ? const Color.fromRGBO(255, 255, 255, .72) : Cores.tinta,
                          ),
                        ),
                        if (t.isNotEmpty && !escuro)
                          Text(t, style: figtree(11, cor: Cores.apagado, altura: 1.15)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// O girador e o aviso enquanto o arquivo inteiro vem do servidor.
class Buscando extends StatefulWidget {
  const Buscando({super.key, this.escuro = false});
  final bool escuro;
  @override
  State<Buscando> createState() => _BuscandoState();
}

class _BuscandoState extends State<Buscando> with SingleTickerProviderStateMixin {
  late final _gira = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!calmo(context) && !_gira.isAnimating) unawaited(_gira.repeat());
  }

  @override
  void dispose() {
    _gira.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        RotationTransition(
          turns: _gira,
          child: Icone(widget.escuro ? Icones.casca71 : Icones.casca64, tamanho: 44),
        ),
        _Placa(
          dentro: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          raio: 999,
          child: Text('Buscando o original no notebook…', style: figtree(12, peso: 600, altura: 1.2)),
        ),
      ],
    ),
  );
}
