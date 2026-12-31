import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/mola.dart';
import '../../movimento/pecas/pecas.dart';
import 'abertura.dart';
import 'cabecalho.dart';
import 'cartoes.dart' show CampoLivre;
import 'editor/blocos.dart';
import 'editor/controlador.dart';
import 'editor/editor.dart';
import 'editor/fila.dart';
import 'icones_notas.dart';
import 'navega.dart';
import 'pagina.dart';
import 'pecas.dart';
import 'tabela/linha.dart';

/// Guarda o que se escreve: o editor entrega o documento na hora de gravar.
class EditorDaNota {
  EditorDaNota(this.loja, this.id, {this.aoTrocar, this.aoMudar}) {
    editor = _novo();
    loja
      ..addListener(_confere)
      ..acompanha(id, _entrega);
  }
  final LojaAnotacoes loja;
  final String id;

  /// A nota mudou por fora (outro aparelho): o editor é outro.
  final VoidCallback? aoTrocar, aoMudar;
  late Editor editor;
  Object? _meu;

  Editor _novo() {
    final n = loja.nota(id);
    _meu = n?.corpo['doc'];
    return Editor(n?.doc ?? const [], aoMudar: () {
      loja.muda(id, const {}, quieto: true);
      aoMudar?.call();
    });
  }

  Doc _entrega() => _meu = editor.doc;

  void _confere() {
    final n = loja.nota(id);
    if (n == null || identical(n.corpo['doc'], _meu)) return;
    editor = _novo();
    aoTrocar?.call();
  }

  /// A aba desta nota veio para a frente: pega o que outra aba escreveu nela e
  /// passa a ser quem entrega o documento.
  void aVista() {
    loja.colhe();
    final n = loja.nota(id);
    if (n == null) return;
    if (!identical(n.corpo['doc'], _meu)) editor = _novo();
    loja.acompanha(id, _entrega);
  }

  void dispose() {
    loja
      ..larga(id, _entrega)
      ..removeListener(_confere);
  }
}

/// A página de uma nota.
class FolhaAberta extends StatefulWidget {
  const FolhaAberta({super.key, required this.id, required this.dono, this.focaTitulo = false, this.parada = true});
  final String id;
  final PaginaNotasState dono;
  final bool focaTitulo;

  /// Nada a mover: a folha está no lugar.
  final bool parada;
  @override
  State<FolhaAberta> createState() => FolhaAbertaState();
}

class FolhaAbertaState extends State<FolhaAberta> with TickerProviderStateMixin {
  LojaAnotacoes get loja => widget.dono.loja;
  Nota? get _n => loja.nota(widget.id);
  late Nota _ultima = _n!;
  Nota get n => _ultima = _n ?? _ultima;
  late final _doc = EditorDaNota(loja, widget.id, aoTrocar: () => setState(() {}), aoMudar: _salvando);
  final rola = ScrollController(keepScrollOffset: false);
  final _editor = GlobalKey<EditorNotasState>();
  final _titulo = GlobalKey(), _capa = GlobalKey();
  late final _texto = TextEditingController(text: n.titulo);
  late final _focoTitulo = FocusNode(debugLabel: 'titulo', onKeyEvent: _teclaTitulo);
  final _foco = FocusNode(debugLabel: 'folha');
  final _rolado = ValueNotifier(false);
  final linhas = <String, BuildContext>{};
  double letraDoTitulo = 44;

  // A capa abre de cima para baixo e o texto desce preso na borda dela.
  late String? _foto = n.capa;
  late final _abre = Mola([n.capa == null ? 0 : 1], eps: .002, rigidez: Molas.altura);

  @override
  void initState() {
    super.initState();
    loja.addListener(_mudou);
    loja.texto.addListener(_mudou);
    rola.addListener(() => _rolado.value = rola.offset > 1);
    if (widget.focaTitulo) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focoTitulo.requestFocus() : null);
    if (!widget.focaTitulo) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _foco.requestFocus() : null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _doc.aVista();
  }

  @override
  void dispose() {
    _st?.cancel();
    loja.removeListener(_mudou);
    loja.texto.removeListener(_mudou);
    _doc.dispose();
    rola.dispose();
    _texto.dispose();
    _focoTitulo.dispose();
    _foco.dispose();
    _rolado.dispose();
    _salvo.dispose();
    _abre.dispose();
    super.dispose();
  }

  void _mudou() {
    if (!mounted || _n == null) return;
    if (_texto.text != n.titulo) _texto.text = n.titulo;
    final c = n.capa;
    if (c != null) _foto = c;
    if ((c != null ? 1.0 : 0.0) != _abre.alvo[0]) unawaited(_abre.vai([c != null ? 1 : 0], semMovimento: calmo(context)));
    setState(() {});
  }

  // ---- salvando
  final _salvo = ValueNotifier('');
  Timer? _st;
  void _salvando() {
    _salvo.value = 'Salvando…';
    _st?.cancel();
    void olha() {
      if (loja.porGravar) {
        _st = Timer(const Duration(milliseconds: 200), olha);
        return;
      }
      _salvo.value = 'Salvo';
      _st = Timer(const Duration(milliseconds: 1600), () => _salvo.value = '');
    }

    _st = Timer(const Duration(milliseconds: 500), olha);
  }

  // ---- de onde a folha cresce
  Rect? lugarDaCapa(BuildContext raiz) => _capa.currentContext == null ? null : lugarEm(_capa.currentContext!, raiz);
  Rect? lugarDoTitulo(BuildContext raiz) => _titulo.currentContext == null ? null : lugarEm(_titulo.currentContext!, raiz);

  /// Onde a linha [id] de uma tabela está nesta página.
  Origem? origemDaLinha(String id, BuildContext raiz) {
    final c = linhas[id], x = loja.nota(id);
    if (c == null || !c.mounted || x == null) return null;
    final r = lugarEm(c, raiz), h = raiz.size!;
    if (r.bottom < 60 || r.top > h.height - 20) return null;
    final v = Rect.fromLTRB(math.max(r.left, 20), r.top, math.min(r.right, h.width - 20), r.bottom);
    return Origem(r: v, raio: r.height > 80 ? 18 : 6, fundo: const Color(0xffffffff), copia: CopiaDaLinha(x, loja: loja));
  }

  void abreLinha(String id) => widget.dono.abreNota(id, de: origemDaLinha(id, widget.dono.raiz), focaTitulo: loja.nota(id)?.titulo.isEmpty ?? false, porCima: true);

  void voltou(String id) => (_editor.currentState?.foco ?? _foco).requestFocus();

  // ---- título
  KeyEventResult _teclaTitulo(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || _texto.value.composing.isValid && !_texto.value.composing.isCollapsed) return KeyEventResult.ignored;
    final ed = _doc.editor;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        _foco.requestFocus();
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        final b = ed.blocos.first;
        b.t == Tb.p && b.r.semNada ? ed.seleciona(const Pos(0)) : ed.insereEm(0, Bloco(Tb.p));
        _editor.currentState?.foco.requestFocus();
      case LogicalKeyboardKey.arrowDown:
        ed.seleciona(const Pos(0));
        _editor.currentState?.foco.requestFocus();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _escreveTitulo(String t) {
    if (t.contains('\n')) {
      t = t.replaceAll('\n', ' ');
      _texto.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    }
    loja.muda(widget.id, {'titulo': t}, quieto: true);
    _salvando();
  }

  String get _data {
    final m = modTexto(n.mod);
    var w = 0;
    for (final b in _doc.editor.blocos) {
      if (w > 4000) break;
      if (b.temTexto) w += RegExp(r'\S+').allMatches(b.r.t).length;
    }
    return '${m == 'Agora' ? 'Agora mesmo' : m}${w > 90 ? '  ·  ${math.max(1, (w / 190).round())} min de leitura' : ''}';
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    child: LayoutBuilder(
      builder: (_, l) {
        // O design guarda 8 px para a barra de rolar.
        final w = l.maxWidth - 8, m = MedidaPagina(w);
        letraDoTitulo = w <= 620 ? 31 : w <= 820 ? 37 : 44;
        return EditorNotas(
          key: _editor,
          editor: _doc.editor,
          rola: rola,
          aoSair: widget.dono.fecha,
          construtor: (_, e) => Stack(
            children: [
              Positioned.fill(
                child: AbreLinhas(
                  folha: this,
                  child: CustomScrollView(
                    controller: rola,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.only(right: 8),
                        sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.only(top: 68 + 56, left: m.esquerda, right: m.esquerda),
                        sliver: SliverToBoxAdapter(child: _cabeca()),
                      ),
                      SliverToBoxAdapter(child: _aCapa(w, l.maxHeight)),
                      FilasDoEditor(e),
                      SliverToBoxAdapter(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            final ed = _doc.editor, u = ed.blocos.length - 1;
                            ed.blocos[u].temTexto ? ed.seleciona(Pos(u, ed.blocos[u].r.n)) : ed.insereEm(u + 1, Bloco(Tb.p));
                            e.foco.requestFocus();
                          },
                          child: const SizedBox(height: 220),
                        ),
                      ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(left: 0, right: 0, top: 0, child: _topo()),
            ],
          ),
        );
      },
    ),
  );

  Widget _cabeca() {
    final st = figtree(letraDoTitulo, peso: 500, altura: 1.18, espaco: -.022), p = loja.pasta(n.pasta), t = loja.tabelaDe(n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 32,
          child: Transform.translate(
            offset: const Offset(-10, 0),
            child: Row(
              spacing: 4,
              children: [
                if (n.capa == null && EscolheFoto.tem(context)) _acao('Colocar capa', IconesNotas.foto, (c) => widget.dono.capaDe(n, lugarDe(c))),
                if (n.pasta == null && n.base == null) _acao('Guardar em um caderno', IconesNotas.caderno, (c) => widget.dono.paraOnde(n, lugarDe(c))),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            label: 'Título da nota',
            child: KeyedSubtree(
              key: _titulo,
              child: CampoLivre(controle: _texto, foco: _focoTitulo, estilo: st, dica: 'Sem título', corDica: const Color(0xff8a8f9c), aoMudar: _escreveTitulo),
            ),
          ),
        ),
        if (t == null) Container(
          constraints: const BoxConstraints(minHeight: 28),
          margin: const EdgeInsets.only(top: 20),
          child: Row(
            spacing: 14,
            children: [
              Text(_data, softWrap: false, style: figtree(14, cor: cinzaNota)),
              if (p != null) Flexible(child: _etiqueta(p)),
            ],
          ),
        ),
        if (t != null) PropsDaLinha(nota: n, tabela: t),
      ],
    );
  }

  Widget _acao(String t, DadoIcone i, void Function(BuildContext) f) => Builder(
    builder: (c) => Clicavel(
      rotulo: t,
      raio: 10,
      escala: 1,
      aoTocar: () => f(c),
      construtor: (_, k) => CustomPaint(
        painter: FundoToque(k, sobre: tinta(.05), raio: 10),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            spacing: 7,
            children: [
              Icone(i, tamanho: 17, cor: k.apontado ? Cores.tinta : cinzaNota),
              Text(t, style: figtree(13.5, peso: 500, cor: k.apontado ? Cores.tinta : cinzaNota)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _etiqueta(Pasta p) {
    final c = corNota(p.cor);
    return Builder(
      builder: (x) => Clicavel(
        rotulo: 'Mudar de caderno: ${p.nome}',
        raio: 9,
        escala: 1,
        aoTocar: () => widget.dono.paraOnde(n, lugarDe(x)),
        construtor: (_, k) => CustomPaint(
          painter: FundoToque(k, cor: mistura(c, .15, const Color(0xffffffff)), sobre: mistura(c, .26, const Color(0xffffffff)), raio: 9),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: Text(p.nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(13.5, peso: 500, cor: mistura(c, .52, Cores.tinta))),
          ),
        ),
      ),
    );
  }

  Widget _aCapa(double w, double h) {
    final lw = w <= 820 ? w - 48 : math.min(1040.0, w - 80), lh = (h - 490 + 24).clamp(230.0, 520.0), raio = w <= 820 ? 32.0 : 44.0;
    final sem = n.base != null ? 48.0 : 52.0;
    return ListenableBuilder(
      listenable: _abre,
      builder: (_, w) {
        final p = _abre.valor;
        if (p <= 0 || _foto == null) return SizedBox(height: sem);
        return SizedBox(
          height: entre(sem, 44 + lh + 64, p),
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: 44 * p.clamp(0, 1)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(raio),
                child: SizedBox(width: lw, height: math.max(0, lh * p), child: OverflowBox(alignment: Alignment.topCenter, minHeight: lh, maxHeight: lh, child: Opacity(opacity: faixa(p, 0, .12), child: w))),
              ),
            ),
          ),
        );
      },
      child: _foto == null
          ? null
          : KeyedSubtree(
              key: _capa,
              child: _Capa(foto: _foto!, aoTrocar: (c) => widget.dono.capaDe(n, lugarDe(c))),
            ),
    );
  }

  Widget _topo() {
    final t = loja.tabelaDe(n), dono = t == null ? null : _donoDa(t);
    final passos = <(String, VoidCallback)>[
      ('Anotações', () => widget.dono.vai(const Onde.casa())),
      for (final p in loja.caminho(dono?.pasta ?? n.pasta)) (p.nome, () => widget.dono.vai(p.pai != null ? Onde(Parte.pasta, p.pai, p.id) : Onde(Parte.pasta, p.id))),
      if (dono != null) (dono.nome, () => widget.dono.voltaPara(dono.id)),
    ];
    return SizedBox(
      height: 68,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 80,
            child: ValueListenableBuilder(valueListenable: _rolado, builder: (_, v, _) => v ? const VidroDoTopo(altura: 68, sobra: 12) : const SizedBox.shrink()),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 16, 0),
              child: Row(
                children: [
                  Redondo('Voltar', Icones.esquerda, (_) => widget.dono.fecha(), traco: 2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      children: [
                        for (final (i, x) in passos.indexed) ...[
                          if (i > 0) const Icone(Icones.direita, tamanho: 14, traco: 2, cor: Color(0xff9a9eaa)),
                          Flexible(
                            child: Clicavel(
                              rotulo: x.$1,
                              raio: 10,
                              escala: 1,
                              aoTocar: x.$2,
                              construtor: (_, k) => CustomPaint(
                                painter: FundoToque(k, sobre: tinta(.06), raio: 10),
                                child: Container(
                                  height: 32,
                                  padding: const EdgeInsets.symmetric(horizontal: 9),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(x.$1, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 500, cor: k.apontado ? Cores.tinta : Cores.apagado)))]),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ValueListenableBuilder(valueListenable: _salvo, builder: (_, v, _) => Text(v, style: figtree(13, cor: Cores.apagado))),
                  const SizedBox(width: 8),
                  Redondo('Opções da nota', IconesNotas.mais3, (c) => widget.dono.opcoesDaNota(n, lugarDe(c), null)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Nota? _donoDa(Tabela t) {
    for (final x in loja.todas) {
      if (x.id != n.id && x.doc.any((b) => b['type'] == 'base' && (b['attrs'] as Map?)?['id'] == t.id)) return x;
    }
    return null;
  }
}

/// Por onde as tabelas de uma página abrem as linhas delas.
class AbreLinhas extends InheritedWidget {
  const AbreLinhas({super.key, required this.folha, required super.child});
  final FolhaAbertaState folha;
  static FolhaAbertaState? de(BuildContext c) => c.getInheritedWidgetOfExactType<AbreLinhas>()?.folha;
  @override
  bool updateShouldNotify(AbreLinhas old) => false;
}

class _Capa extends StatefulWidget {
  const _Capa({required this.foto, required this.aoTrocar});
  final String foto;
  final void Function(BuildContext) aoTrocar;
  @override
  State<_Capa> createState() => _CapaState();
}

class _CapaState extends State<_Capa> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 180)]);
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _ve(bool v) => _t.vai(0, v ? 1 : 0, seco: calmo(context));

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _ve(true),
    onExit: (_) => _ve(false),
    child: Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: Duration(milliseconds: calmo(context) ? 0 : 240),
          layoutBuilder: (a, l) => Stack(fit: StackFit.expand, children: [...l, ?a]),
          child: FotoNota(widget.foto, key: ValueKey(widget.foto)),
        ),
        Positioned(
          right: 22,
          bottom: 22,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: _ve,
            child: Movido(
              repinta: _t,
              opacidade: () => _t[0],
              child: BotaoNota('Trocar capa', widget.aoTrocar, lados: 16, fundo: const Color(0xebffffff), sobre: const Color(0xffffffff)),
            ),
          ),
        ),
      ],
    ),
  );
}
