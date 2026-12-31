import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../comum/efeitos.dart';
import 'acessos.dart';
import 'controle.dart';
import 'css.dart';
import 'fundo.dart';
import 'janela.dart';
import 'lateral.dart';
import 'menu.dart';
import 'novo.dart';
import 'paginas.dart';
import 'painel_pe.dart';
import 'secao.dart';
import 'servidor_cartao.dart';
import 'topo.dart';
import 'troca.dart';

export 'aviso_servidor.dart';
export 'controle.dart';
export 'janela.dart';
export 'lateral.dart'
    show
        AtalhoLateral,
        BlocoLateral,
        ItemLista,
        ListaLateral,
        Recolhe,
        RiscoLateral,
        TituloLateral;
export 'secao.dart';
export 'servidor.dart';

/// A moldura do app de computador: abas, caminho, comandos, barra lateral e o
/// painel onde a seção à vista aparece.
class Casca extends StatefulWidget {
  const Casca({super.key, required this.controle, required this.janela});
  final ControleCasca controle;
  final Janela janela;

  @override
  State<Casca> createState() => _CascaState();
}

class _CascaState extends State<Casca> with TickerProviderStateMixin {
  // recolher a barra
  late final _lado = ValorCss(this, _c.recolhida ? 1 : 0);
  late final _rotulos = ValorCss(this, _c.recolhida ? 0 : 1);
  late final _blocos = ValorCss(this, _c.recolhida ? 0 : 1);
  late final _miudo = ValorCss(this, _c.recolhida ? 1 : 0);
  late final _canto = ValorCss(this, _c.recolhida ? 1 : 0);
  late final _cheia = ValorCss(this, _c.recolhida ? 0 : 1);

  // trocar de seção
  late final _tempo = LinhaTempo(this);
  Troca? _troca;
  ui.Image? _foto;
  Rect _lugarFoto = Rect.zero;
  Secao? _linhasSaindo;
  bool _linhasParadas = false;

  final _menu = ControleMenu();
  final _raiz = GlobalKey();
  final _paginas = <String, (GlobalKey, Widget)>{};

  /// O painel do pé da barra: do cartão do servidor ou de Envios.
  _Painel? _painel;
  bool _painelSaindo = false;

  ControleCasca get _c => widget.controle;

  @override
  void initState() {
    super.initState();
    _liga();
  }

  void _liga() {
    _c.addListener(_mudou);
    _c.paginas.addListener(_apara);
    _c.antesDeTrocar = _antes;
    _c.aoTrocarAba = _outraAba;
  }

  void _desliga(ControleCasca c) {
    c.removeListener(_mudou);
    c.paginas.removeListener(_apara);
    if (c.antesDeTrocar == _antes) c.antesDeTrocar = null;
    if (c.aoTrocarAba == _outraAba) c.aoTrocarAba = null;
  }

  @override
  void didUpdateWidget(Casca v) {
    super.didUpdateWidget(v);
    if (v.controle == widget.controle) return;
    _desliga(v.controle);
    _paginas.clear();
    _liga();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.calmo = semMovimento(context);
  }

  @override
  void dispose() {
    _desliga(_c);
    for (final v in [_lado, _rotulos, _blocos, _miudo, _canto, _cheia]) {
      v.dispose();
    }
    _tempo.dispose();
    _foto?.dispose();
    _menu.dispose();
    super.dispose();
  }

  void _mudou() {
    // O menu Novo sai com a animação dele; os outros somem com o contexto.
    if (_menu.aberto != 'novo') _menu.some();
    _recolhe();
    setState(() {});
  }

  void _apara() =>
      _paginas.removeWhere((chave, _) => !_c.paginas.montadas.contains(chave));

  void _recolhe() {
    final r = _c.recolhida, pula = _c.calmo;
    final v = r ? 1.0 : 0.0;
    if (_lado.destino == v) return;
    _menu.some();
    _lado.vai(v, ms: 360, curva: curvaLado, pula: pula);
    _canto.vai(v, ms: 360, curva: Curves.ease, pula: pula);
    _cheia.vai(1 - v, ms: 250, curva: Curves.ease, pula: pula);
    _rotulos.vai(
      1 - v,
      ms: 220,
      atraso: r ? 0 : 80,
      curva: Curves.ease,
      pula: pula,
    );
    _blocos.vai(
      1 - v,
      ms: r ? 140 : 200,
      atraso: r ? 0 : 100,
      curva: Curves.ease,
      pula: pula,
    );
    _miudo.vai(v, ms: 200, atraso: r ? 120 : 0, curva: Curves.ease, pula: pula);
  }

  // ---- troca de seção
  void _antes(Secao de, Secao para) {
    _tempo.termina();
    if (_c.calmo) return;
    if (!de.alta && !para.alta) {
      _troca = const Troca(Jeito.aba);
      _tempo.toca(Jeito.aba.dura, fim: _acaba);
      return;
    }
    final jeito = de.alta == para.alta
        ? Jeito.simples
        : para.alta
        ? Jeito.sobe
        : Jeito.desce;
    final caixa = _paginas[_c.paginas.atual]?.$1.currentContext
        ?.findRenderObject();
    final raiz = _raiz.currentContext?.findRenderObject();
    if (caixa is RenderFotografavel && raiz is RenderBox) {
      _foto = caixa.foto(View.of(context).devicePixelRatio);
      _lugarFoto =
          caixa.localToGlobal(Offset.zero, ancestor: raiz) & caixa.size;
    }
    _troca = Troca(jeito);
    _linhasSaindo = jeito == Jeito.sobe ? de : null;
    _tempo.toca(jeito.dura, fim: _acaba);
  }

  /// Outra aba: nada corre nem sobe, o conteúdo dela aparece no lugar.
  void _outraAba(Secao de, Secao para) {
    _tempo.termina();
    if (_c.calmo) return;
    _troca = const Troca(Jeito.aba);
    // Entre duas abas de Arquivos os comandos são os mesmos: ficam parados.
    _linhasParadas = de == para;
    _tempo.toca(Jeito.aba.dura, fim: _acaba);
  }

  void _acaba() {
    _foto?.dispose();
    _foto = null;
    _linhasSaindo = null;
    _linhasParadas = false;
    _troca = null;
    if (mounted) setState(() {});
  }

  Widget _monta(BuildContext context, String chave) =>
      (_paginas[chave] ??= _novaPagina(chave)).$2;

  /// O widget é guardado: trocar ou preparar página não reconstrói as outras.
  /// Cada página tem sempre a altura da sua seção, mesmo fora da vista, e por
  /// isso a troca também não refaz a conta de lugar de nenhuma.
  (GlobalKey, Widget) _novaPagina(String chave) {
    final (secao, aba) = _c.dono(chave);
    final foto = GlobalKey(debugLabel: chave);
    return (
      foto,
      Padding(
        padding: EdgeInsets.only(top: secao.alta ? 0 : Medidas.desce),
        child: Fotografavel(
          key: foto,
          child: Builder(builder: (c) => secao.pagina(c, aba)),
        ),
      ),
    );
  }

  // ---- teclado
  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    final foco = FocusManager.instance.primaryFocus?.context;
    if (foco?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    for (final MapEntry(key: atalho, value: f) in _c.secao.atalhos.entries) {
      if (atalho.accepts(e, HardwareKeyboard.instance)) {
        f();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// O que o cartão diz na hora do toque decide o painel; aberto, ele não troca.
  void _tocaServidor(BuildContext context) {
    if (_painel case final p? when p != _Painel.envios) return _abrePainel(p);
    final a = _c.aviso?.aviso.value;
    if (a?.aoTocar case final f?) return f(context);
    _abrePainel(a == null ? _Painel.servidor : _Painel.aviso);
  }

  void _abrePainel(_Painel p) {
    if (_painelSaindo) return;
    _menu.some();
    setState(() {
      if (_painel == p) {
        _painelSaindo = true;
      } else {
        _painel = p;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Fundo(
    child: Overlay.wrap(
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        onKeyEvent: _tecla,
        child: Recolhe(
          largura: _lado,
          rotulos: _rotulos,
          blocos: _blocos,
          child: LayoutBuilder(
            key: _raiz,
            builder: (context, cx) => _pecas(context, cx.biggest),
          ),
        ),
      ),
    ),
  );

  Widget _pecas(BuildContext context, Size s) {
    final secao = _c.secao, alta = secao.alta;
    final topo = alta ? Medidas.alto : Medidas.baixo;
    final linhas = alta ? _linhasSaindo : secao;
    final jeito = _troca?.jeito;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 12,
          right: 12,
          top: 8,
          child: LinhaAbas(
            controle: _c,
            janela: widget.janela,
            barraCheia: _cheia,
          ),
        ),
        _barra(topo),
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: PintorPainel(
                tempo: _tempo,
                lado: _lado,
                alta: alta,
                troca: _troca,
                leves: Efeitos.saoLeves(context),
              ),
            ),
          ),
        ),
        if (linhas != null) ...[
          _linha(0, 56, LinhaCaminho(
              key: ValueKey(_c.chave(linhas)),
              controle: _c,
              secao: linhas,
            )),
          _linha(
            1,
            100,
            LinhaComandos(
              secao: linhas,
              menu: _menu,
              recuo: linhas.temNovo ? BotaoNovo.largura : 0,
            ),
          ),
        ],
        if (jeito != Jeito.simples) _velha(),
        if (secao.temNovo)
          BotaoNovo(alta: alta, troca: _troca, tempo: _tempo, menu: _menu),
        ClipPath(
          clipper: CortePainel(
            tempo: _tempo,
            lado: _lado,
            alta: alta,
            troca: _troca,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedBuilder(
                animation: _lado,
                child: _corpo(),
                builder: (_, c) => Padding(
                  padding: EdgeInsets.only(
                    left: larguraLado(_lado.value) + 1,
                    top: Medidas.alto + 1,
                  ),
                  child: c,
                ),
              ),
              if (jeito == Jeito.simples) _velha(),
            ],
          ),
        ),
        if (_painel case final p?) ..._painelDoPe(p, topo, s.width),
        _menus(s),
      ],
    );
  }

  Widget _barra(double topo) => AnimatedBuilder(
    animation: _lado,
    builder: (_, c) => Positioned(
      left: 0,
      top: topo,
      bottom: 0,
      width: larguraLado(_lado.value),
      child: c!,
    ),
    child: Padding(
      padding: EdgeInsets.fromLTRB(12, _c.secao.alta ? 56 : 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedBuilder(
              animation: _tempo,
              child: RepaintBoundary(child: NavLateral(controle: _c, tempo: _tempo)),
              builder: (_, c) => Transform.translate(
                offset: Offset(0, _troca?.nav(_tempo.value) ?? 0),
                child: c,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (Acessos.temAlgum(_c)) ...[
            Acessos(
              controle: _c,
              aberto: _painel == _Painel.envios && !_painelSaindo,
              aoAbrir: () => _abrePainel(_Painel.envios),
            ),
            const SizedBox(height: 10),
          ],
          Builder(
            builder: (context) => CartaoServidor(
              fonte: _c.servidor,
              aviso: _c.aviso?.aviso,
              miudo: _miudo,
              canto: _canto,
              aberto: (_painel == _Painel.servidor || _painel == _Painel.aviso) && !_painelSaindo,
              aoTocar: () => _tocaServidor(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _linha(int i, double y, Widget linha) => Positioned(
    left: 12,
    right: 12,
    top: y,
    child: IgnorePointer(
      ignoring: _linhasSaindo != null,
      child: ExcludeSemantics(
        excluding: _linhasSaindo != null,
        child: AnimatedBuilder(
          animation: _tempo,
          child: RepaintBoundary(child: linha),
          builder: (_, c) {
            final (o, dy) = _tempo.anda && _troca != null && !_linhasParadas
                ? _troca!.linha(_tempo.value, i)
                : (1.0, 0.0);
            return Opacity(
              opacity: o,
              child: Transform.translate(offset: Offset(0, dy), child: c),
            );
          },
        ),
      ),
    ),
  );

  Widget _velha() {
    final foto = _foto;
    if (foto == null) return const SizedBox();
    return Positioned.fromRect(
      rect: _lugarFoto,
      child: IgnorePointer(
        child: CustomPaint(painter: _PintorFoto(foto, _troca!, _tempo)),
      ),
    );
  }

  /// A página que chega anima como camada: nada dela é refeito.
  Widget _corpo() => AnimatedBuilder(
    animation: _tempo,
    child: PilhaPaginas(controle: _c.paginas, monta: _monta),
    builder: (_, c) {
      final (o, dy) = _tempo.anda && _troca != null
          ? _troca!.chega(_tempo.value)
          : (1.0, 0.0);
      return Opacity(
        opacity: o,
        child: Transform.translate(offset: Offset(0, dy), child: c),
      );
    },
  );

  List<Widget> _painelDoPe(_Painel p, double topo, double largura) => [
    Positioned.fill(
      top: topo,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _abrePainel(p),
      ),
    ),
    Positioned(
      left: _c.recolhida ? 68 : 236,
      top: 0,
      bottom: 12,
      width: math.min(
        switch (p) {
          _Painel.envios => _c.envios!.largura,
          _Painel.aviso => _c.aviso!.largura,
          _Painel.servidor => 492,
        },
        largura - (_c.recolhida ? 68 : 236) - 12,
      ),
      child: PainelDoPe(
        key: ValueKey(p),
        rotulo: switch (p) {
          _Painel.envios => _c.envios!.rotulo,
          _Painel.aviso => _c.aviso!.rotulo,
          _Painel.servidor => _c.servidor.value.nome,
        },
        saindo: _painelSaindo,
        aoFechar: () => _abrePainel(p),
        aoSumir: () {
          if (!mounted) return;
          setState(() {
            _painel = null;
            _painelSaindo = false;
          });
        },
        child: switch (p) {
          _Painel.envios => Builder(builder: _c.envios!.painel),
          _Painel.aviso => Builder(builder: _c.aviso!.painel),
          _Painel.servidor => PainelServidor(fonte: _c.servidor),
        },
      ),
    ),
  ];

  Widget _menus(Size s) => ListenableBuilder(
    listenable: _menu,
    builder: (context, _) {
      final quem = _menu.aberto;
      if (quem == null) return const SizedBox();
      final raiz = _raiz.currentContext!.findRenderObject()! as RenderBox;
      final onde = raiz.globalToLocal(_menu.ancora.topLeft);
      final alto = _menu.ancora.height;
      final Widget menu;
      if (quem == 'novo') {
        menu = MenuNovo(secoes: _c.secoes, controle: _menu);
      } else {
        final c = [
          ..._c.secao.comandos.expand((g) => g),
          ..._c.secao.comandosDireita,
        ].where((c) => c.rotulo == quem && c.opcoes != null).firstOrNull;
        if (c == null) return const SizedBox();
        menu = MenuOpcoes(rotulo: c.rotulo, opcoes: c.opcoes!, controle: _menu);
      }
      final y = onde.dy + alto + (alto > 30 ? 6 : 8);
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.only(
            left: onde.dx.clamp(0, s.width - 200),
            top: y,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: s.height - y - 8),
            child: KeyedSubtree(key: ValueKey(quem), child: menu),
          ),
        ),
      );
    },
  );
}

enum _Painel { servidor, envios, aviso }

class _PintorFoto extends CustomPainter {
  _PintorFoto(this.foto, this.troca, this.tempo) : super(repaint: tempo);
  final ui.Image foto;
  final Troca troca;
  final LinhaTempo tempo;

  @override
  void paint(Canvas canvas, Size size) {
    final o = troca.velha(tempo.value);
    if (o <= 0) return;
    canvas.drawImageRect(
      foto,
      Offset.zero & Size(foto.width.toDouble(), foto.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, o),
    );
  }

  @override
  bool shouldRepaint(_PintorFoto v) => v.foto != foto;
}
