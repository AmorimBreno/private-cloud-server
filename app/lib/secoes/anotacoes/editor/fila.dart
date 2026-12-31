import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import '../tabela/bloco.dart';
import 'atomos.dart';
import 'blocos.dart';
import 'controlador.dart';
import 'editor.dart';
import 'linha.dart';

/// As larguras do documento numa tela de largura [w].
class MedidaPagina {
  MedidaPagina(double w, {bool rapida = false})
    : lado = rapida ? 28 : w <= 620 ? 20 : w <= 820 ? 32 : 72,
      total = rapida ? w : math.min(w, 804),
      janela = w,
      sai = rapida || w <= 820 ? (rapida || w > 620 ? 20 : 8) : 72;
  final double total, lado, janela;

  /// Quanto o quadro e o PDF passam do texto, de cada lado.
  final double sai;
  double get coluna => math.max(40, total - 2 * lado);
  double get esquerda => (janela - coluna) / 2;
  double get base => janela <= 820 ? math.min(janela - 24, coluna + 24) : math.min(1040, janela - 80);
  double de(Tb t) => switch (t) {
    Tb.lousa || Tb.pdf => math.min(janela, coluna + 2 * sai),
    Tb.base => base,
    _ => coluna,
  };
}

/// O documento como faixas de rolagem: só existe o que está à vista, até
/// dentro das tabelas.
class FilasDoEditor extends StatefulWidget {
  const FilasDoEditor(this.dono, {super.key});
  final EditorNotasState dono;
  @override
  State<FilasDoEditor> createState() => _FilasDoEditorState();
}

class _FilasDoEditorState extends State<FilasDoEditor> {
  EditorNotasState get e => widget.dono;
  late int _estrutura = e.ed.estrutura;
  Map<int, int>? _onde;

  @override
  void initState() {
    super.initState();
    e.ed.addListener(_mudou);
  }

  @override
  void dispose() {
    e.ed.removeListener(_mudou);
    super.dispose();
  }

  void _mudou() {
    if (_estrutura == e.ed.estrutura) return;
    setState(() {
      _estrutura = e.ed.estrutura;
      _onde = null;
    });
  }

  int? _acha(Key k, int a, int z) {
    final o = _onde ??= {for (final (i, b) in e.ed.blocos.indexed) b.id: i};
    final i = o[(k as ValueKey<int>).value];
    return i == null || i < a || i >= z ? null : i - a;
  }

  @override
  Widget build(BuildContext context) {
    final bs = e.ed.blocos, faixas = <Widget>[];
    var a = 0;
    void solta(int z) {
      if (z <= a) return;
      final de = a;
      faixas.add(SliverList(
        key: ValueKey('t${faixas.length}'),
        delegate: SliverChildBuilderDelegate(
          (_, i) => FilaEditor(key: ValueKey(bs[de + i].id), dono: e, indice: de + i),
          childCount: z - de,
          findChildIndexCallback: (k) => _acha(k, de, z),
        ),
      ));
    }

    for (final (i, b) in bs.indexed) {
      if (b.t != Tb.base) continue;
      solta(i);
      a = i + 1;
      faixas.add(TabelaNoTexto(key: ValueKey('b${b.id}'), dono: e, indice: i));
    }
    solta(bs.length);
    return SliverMainAxisGroup(slivers: faixas);
  }
}

/// Um bloco na tela.
class FilaEditor extends StatefulWidget {
  const FilaEditor({super.key, required this.dono, required this.indice, this.filho});
  final EditorNotasState dono;
  final int indice;

  /// Para a tabela, que tem corpo próprio.
  final Widget? filho;
  @override
  State<FilaEditor> createState() => FilaState();
}

class FilaState extends State<FilaEditor> with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  EditorNotasState get e => widget.dono;
  int get indice => widget.indice;
  Bloco get b => e.ed.blocos[indice];
  late int _id;
  final _linha = GlobalKey();
  final foto = GlobalKey();
  RenderLinha? get linha => _linha.currentContext?.findRenderObject() as RenderLinha?;

  /// O átomo abre com Enter: ele se registra aqui.
  VoidCallback? abre;
  bool _sobre = false, _preso = false;
  AnimationController? _visto;
  Object? _era;
  EdgeDraggingAutoScroller? _rolador;
  Offset _ultimo = Offset.zero;

  @override
  void initState() {
    super.initState();
    _id = b.id;
    e.filas[_id] = this;
    _era = _assina();
    e.ed.addListener(confere);
  }

  @override
  void didUpdateWidget(FilaEditor old) {
    super.didUpdateWidget(old);
    if (_id != b.id) {
      if (e.filas[_id] == this) e.filas.remove(_id);
      _id = b.id;
      e.filas[_id] = this;
    }
    _era = _assina();
  }

  @override
  void dispose() {
    e.ed.removeListener(confere);
    if (e.filas[_id] == this) e.filas.remove(_id);
    _visto?.dispose();
    _rolador?.stopAutoScroll();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => _preso;

  bool get _aqui => e.ed.ponta?.b == indice;
  bool get _comCursor => _aqui && e.focado && e.ed.vazia;
  bool get _comDica => b.temTexto && b.t != Tb.codigo && b.r.semNada && (_comCursor || (e.ed.blocos.length == 1 && b.t == Tb.p));

  Object _assina() {
    final v = e.ed;
    return (identityHashCode(b), v.faixaEm(indice), _comCursor ? v.ponta!.o : -1, b.t == Tb.ol ? v.numero(indice) : 0, _aqui && e.focado ? e.compoe : TextRange.empty, _comDica, v.ponta != null && !v.vazia ? e.focado : null, _escolhido);
  }

  bool get _escolhido => !b.temTexto && e.ed.tocados.contains(indice);

  void confere({bool sempre = false}) {
    // Com blocos entrando ou saindo, quem refaz é a lista.
    if (!mounted || indice >= e.ed.blocos.length || b.id != _id) return;
    final n = _assina();
    if (n == _era && !sempre) return;
    setState(() => _era = n);
  }

  bool abreAtomo() {
    if (b.temTexto || abre == null) return false;
    abre!();
    return true;
  }

  void marcaTarefa() {
    final liga = !b.feito;
    e.ed.alternaFeito(indice);
    if (!liga || calmo(context)) return;
    final v = _visto ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    unawaited(v.forward(from: 0));
  }

  // ---- mouse e toque no texto
  bool _naCaixa(Offset g) {
    final l = linha;
    return l != null && b.t == Tb.tarefa && l.caixinha.inflate(6).contains(l.globalToLocal(g));
  }

  bool _caixa = false;
  void _desce(Offset g, int vezes) {
    _caixa = _naCaixa(g);
    if (_caixa) return;
    final l = linha!, p = Pos(indice, l.posEm(l.globalToLocal(g)));
    final sh = HardwareKeyboard.instance.isShiftPressed && e.ed.base != null;
    if (vezes >= 3) {
      e.ed.seleciona(Pos(indice), Pos(indice, b.r.n));
    } else if (vezes == 2) {
      final (a, z) = Editor.palavraEm(b.r.t, p.o);
      e.ed.seleciona(Pos(indice, a), Pos(indice, z));
    } else {
      e.ed.seleciona(sh ? e.ed.base! : p, p);
    }
    e.foco.requestFocus();
  }

  void _sobe(Offset g) {
    if (_caixa) return marcaTarefa();
    final t = HardwareKeyboard.instance, abre = Notas.de(context).apoio.abreLink;
    if (abre == null || !(t.isControlPressed || t.isMetaPressed)) return;
    if (linha?.linkEm(linha!.globalToLocal(g)) case final u?) abre(u);
  }

  void _arrasta(Offset g) {
    if (_caixa) return;
    _ultimo = g;
    if (!_preso) {
      _preso = true;
      updateKeepAlive();
      _rolador = EdgeDraggingAutoScroller(Scrollable.of(context), velocityScalar: 30, onScrollViewScrolled: () => _ate(_ultimo));
    }
    _ate(g);
    _rolador!.startAutoScrollIfNecessary(Rect.fromCenter(center: g, width: 1, height: 60));
  }

  void _ate(Offset g) {
    final p = e.posEm(g);
    if (p != null && p != e.ed.ponta) e.ed.seleciona(e.ed.base ?? p, p);
  }

  void _solta() {
    _rolador?.stopAutoScroll();
    if (!_preso) return;
    _preso = false;
    updateKeepAlive();
  }

  late final _gestos = <Type, GestureRecognizerFactory>{
    TapAndPanGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapAndPanGestureRecognizer>(
      () => TapAndPanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse, PointerDeviceKind.trackpad}),
      (g) => g
        ..dragStartBehavior = DragStartBehavior.down
        ..onTapDown = ((d) => _desce(d.globalPosition, d.consecutiveTapCount))
        ..onTapUp = ((d) => _sobe(d.globalPosition))
        ..onDragUpdate = ((d) => _arrasta(d.globalPosition))
        ..onDragEnd = ((_) => _solta())
        ..onCancel = _solta,
    ),
    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
      () => TapGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
      (g) => g.onTapUp = (d) {
        _desce(d.globalPosition, 1);
        _sobe(d.globalPosition);
      },
    ),
    LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
      () => LongPressGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
      (g) => g
        ..onLongPressStart = ((d) => _desce(d.globalPosition, 2))
        ..onLongPressMoveUpdate = ((d) => _arrasta(d.globalPosition))
        ..onLongPressEnd = ((d) {
          _solta();
          e.opcoes(pontoEm(d.globalPosition));
        }),
    ),
  };

  void _direito(PointerDownEvent p) {
    if (p.buttons != kSecondaryMouseButton) return;
    final q = e.posEm(p.position), v = e.ed;
    if (q != null && (v.ponta == null || v.vazia || q.compareTo(v.ini) < 0 || q.compareTo(v.fim) > 0)) v.seleciona(q);
    e.foco.requestFocus();
    e.opcoes(pontoEm(p.position));
  }

  /// Numa tabela a alça fica depois do nome dela.
  double get aoLadoDoNome {
    final t = Notas.de(context).loja.tabela('${b.attrs['id']}');
    if (t == null) return 0;
    final p = TextPainter(text: TextSpan(text: t.nome.isEmpty ? 'Tabela sem nome' : t.nome, style: figtree(21, peso: 500, altura: 1.3, espaco: -.014)), textDirection: TextDirection.ltr)..layout();
    final w = p.width;
    p.dispose();
    return w + (t.vista == VistaTabela.tabela ? 12 : 2) + 9;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final v = e.ed, est = e.widget.estilo, ant = indice == 0 ? null : v.blocos[indice - 1];
    final vao = est.entre(ant, b), abreCita = b.cita && !(ant?.cita ?? false);
    final Widget corpo;
    if (widget.filho != null) {
      corpo = widget.filho!;
    } else if (b.temTexto) {
      corpo = Listener(
        onPointerDown: _direito,
        child: MouseRegion(
          cursor: SystemMouseCursors.text,
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: _gestos,
            child: ListenableBuilder(
              listenable: _visto ?? const AlwaysStoppedAnimation(0),
              builder: (_, _) => LinhaTexto(
                key: _linha,
                bloco: b,
                estilo: est,
                numero: b.t == Tb.ol ? v.numero(indice) : 0,
                abreCita: abreCita,
                faixa: v.faixaEm(indice),
                cursor: _comCursor ? v.ponta!.o : null,
                pisca: _comCursor ? e.pisca : null,
                compoe: _aqui ? e.compoe : TextRange.empty,
                dica: _comDica ? (b.t == Tb.h ? 'Título' : e.widget.dica) : null,
                visto: b.feito && (_visto?.isAnimating ?? false) ? _visto : null,
                focado: e.focado,
              ),
            ),
          ),
        ),
      );
    } else {
      corpo = AtomoDoBloco(key: ValueKey(b.t), fila: this, bloco: b, escolhido: _escolhido);
    }
    return LayoutBuilder(
      builder: (_, l) {
        final m = MedidaPagina(l.maxWidth, rapida: est.rapida), w = m.de(b.t);
        return MouseRegion(
          opaque: false,
          onEnter: (_) => _sobre ? null : setState(() => _sobre = true),
          onExit: (_) => _sobre ? setState(() => _sobre = false) : null,
          child: Movido(
            repinta: e.passo,
            opacidade: () => (e.desvios[_id]?.isNaN ?? false) ? e.passo.valor.clamp(0, 1) : 1,
            transforma: (_) {
              final d = e.desvios[_id];
              return d == null || d.isNaN || d == 0 || e.passo.valor == 1 ? null : Matrix4.translationValues(0, d * (1 - e.passo.valor), 0);
            },
            child: Padding(
              padding: EdgeInsets.only(top: vao),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(padding: EdgeInsets.symmetric(horizontal: (l.maxWidth - w) / 2), child: RepaintBoundary(key: foto, child: corpo)),
                  if (e.widget.alca && l.maxWidth > 820)
                    Positioned(
                      left: b.t == Tb.base ? (l.maxWidth - w) / 2 + aoLadoDoNome : math.max(4, math.min(m.esquerda, (l.maxWidth - w) / 2) - 62),
                      top: b.t == Tb.base ? 3 : b.temTexto ? (b.t == Tb.codigo ? 24 : 0) + est.de(b).fontSize! * est.de(b).height! / 2 - 15 : 10,
                      child: AlcaBloco(fila: this, visivel: _sobre),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// O + e os pontinhos ao lado do bloco.
class AlcaBloco extends StatefulWidget {
  const AlcaBloco({super.key, required this.fila, required this.visivel});
  final FilaState fila;
  final bool visivel;
  @override
  State<AlcaBloco> createState() => _AlcaBlocoState();
}

class _AlcaBlocoState extends State<AlcaBloco> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 140)]);
  bool _foco = false, _menu = false, _leva = false;
  EdgeDraggingAutoScroller? _rolador;
  FilaState get f => widget.fila;
  EditorNotasState get e => f.e;

  void _veste() => _t.vai(0, widget.visivel || _foco || _menu || _leva ? 1 : 0, seco: calmo(context));

  @override
  void didUpdateWidget(AlcaBloco old) {
    super.didUpdateWidget(old);
    _veste();
  }

  @override
  void dispose() {
    _t.dispose();
    _rolador?.stopAutoScroll();
    super.dispose();
  }

  void _insere() {
    final ed = e.ed, i = f.indice, b = f.b;
    e.foco.requestFocus();
    if (b.t == Tb.p && b.r.semNada) {
      ed.seleciona(Pos(i));
    } else {
      e.passeia(() => ed.insereEm(ed.fimDe(i), Bloco(Tb.p)));
    }
    // O menu só nasce com o texto em foco.
    WidgetsBinding.instance.addPostFrameCallback((_) => e.mounted ? ed.escreve('/') : null);
    setState(() {});
  }

  void _opcoes(BuildContext c) {
    setState(() => _menu = true);
    _veste();
    abreMenu(c, lugarDe(c), aoFechar: () {
      if (!mounted) return;
      _menu = false;
      _veste();
    }, [
      Item('Duplicar bloco', () => e.passeia(() => e.ed.duplica(f.indice)), icone: IconesNotas.copia),
      Item('Apagar bloco', () => e.passeia(() => e.ed.remove(f.indice)), icone: IconesNotas.lixo, mal: true),
    ]);
  }

  Offset _pega = Offset.zero;
  void _comeca(DragStartDetails d) {
    final o = f.foto.currentContext!.findRenderObject()! as RenderRepaintBoundary, r = lugarDe(f.foto.currentContext!);
    _leva = true;
    _pega = r.topLeft - d.globalPosition;
    _rolador = EdgeDraggingAutoScroller(Scrollable.of(context), velocityScalar: 30, onScrollViewScrolled: () => _mira(_onde));
    e.barras.leva(r.width > 0 && r.height < 4000 ? o.toImageSync(pixelRatio: 1) : null, r.size, r.topLeft);
    _mira(d.globalPosition);
    _veste();
  }

  Offset _onde = Offset.zero;
  int? _para;
  void _mira(Offset g) {
    _onde = g;
    final q = e.filaEm(g);
    if (q == null || !q.mounted) return;
    final r = lugarDe(q.foto.currentContext!), depois = g.dy > r.center.dy;
    _para = depois ? e.ed.fimDe(q.indice) : q.indice;
    // Depois de um item com filhos só vale o fim deles.
    if (depois && _para != q.indice + 1) _para = q.indice + 1;
    e.barras.mira(g + _pega, Rect.fromLTWH(r.left, (depois ? r.bottom + 6 : r.top - 8), r.width, 3));
    _rolador?.startAutoScrollIfNecessary(Rect.fromCenter(center: g, width: 1, height: 80));
  }

  void _solta([DragEndDetails? d]) {
    _rolador?.stopAutoScroll();
    _leva = false;
    e.barras.larga();
    _veste();
    final para = _para, i = f.indice;
    _para = null;
    if (d == null || para == null) return;
    e.passeia(() => e.ed.move(i, para), solto: (f.b.id, (_onde + _pega).dy));
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (v) {
      _foco = v;
      _veste();
    },
    child: Movido(
      repinta: _t,
      opacidade: () => _t[0],
      child: Row(
        children: [
          Redondo('Inserir bloco', IconesNotas.mais, (_) => _insere(), lado: 27, tamanho: 18, raio: 9, cor: const Color(0xff7a7f8b)),
          GestureDetector(
            onPanStart: _comeca,
            onPanUpdate: (d) => _mira(d.globalPosition),
            onPanEnd: _solta,
            onPanCancel: _leva ? _solta : null,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Redondo('Mover bloco', IconesNotas.alca, _opcoes, lado: 27, tamanho: 18, raio: 9, cor: const Color(0xff7a7f8b)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Quem não vê a tabela inteira ainda sabe onde ela começa.
Color get azulEscolha => const Color(0xffa8c5f5);
