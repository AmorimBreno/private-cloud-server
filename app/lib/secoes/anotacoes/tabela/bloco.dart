import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';
import '../editor/controlador.dart';
import '../editor/editor.dart';
import '../editor/fila.dart';
import '../folha.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'cabeca.dart';
import 'cartoes_tabela.dart';
import 'desliza.dart';
import 'editores.dart';
import 'grade_tabela.dart';
import 'mao_tabela.dart';
import 'menus.dart';

/// Uma tabela de páginas dentro da nota, como faixas de rolagem: das milhares
/// de linhas só existem as que estão à vista.
class TabelaNoTexto extends StatefulWidget {
  const TabelaNoTexto({super.key, required this.dono, required this.indice});
  final EditorNotasState dono;
  final int indice;
  @override
  State<TabelaNoTexto> createState() => TabelaNoTextoState();
}

class TabelaNoTextoState extends State<TabelaNoTexto> {
  LojaAnotacoes? _loja;
  LojaAnotacoes get loja => _loja!;
  late final String id = '${widget.dono.ed.blocos[widget.indice].attrs['id']}';
  Sino? _sino;
  final foco = FocusNode(debugLabel: 'tabela');
  final desliza = Desliza();

  /// O quanto a tabela rolou para o lado.
  final x = ValueNotifier(0.0);
  double largura = 0;

  /// A célula com o foco: linha e coluna.
  (String, String)? celula;
  bool editando = false;

  /// O lugar das linhas e cartões à vista, para medir e para abrir a página.
  final linhas = <String, BuildContext>{};

  final alturas = Alturas();
  final prontas = <String, (Object, Widget)>{};
  LevaLinha? leva;
  LevaColuna? levaCol;

  /// O último toque foi com o dedo: os comandos da linha ficam à vista.
  bool toque = false;

  /// A coluna que está mudando de largura.
  (String, double)? medindo;
  final _colX = <String, Mola>{};
  Mola colX(String id) => _colX[id] ??= Mola([0]);

  List<Coluna> get colunas => [for (final c in t!.visiveis) c.id == medindo?.$1 ? c.copia(largura: medindo!.$2) : c];
  double get total => math.max(largura, colunas.fold(48, (a, c) => a + c.largura));
  double get maximo => math.max(0, total - largura);
  void rolaX(double d) => x.value = (x.value + d).clamp(0, maximo);

  void mede(String id, double w) => setState(() => medindo = (id, w));
  void medeu() {
    final m = medindo;
    medindo = null;
    if (m != null) _seco(() => loja.mudaColuna(t!, m.$1, (c) => c.copia(largura: m.$2)));
    redesenha();
  }

  void _seco(VoidCallback f) {
    _solto = true;
    f();
    _solto = false;
  }

  void pegaColuna(String id, double x0) => setState(() => levaCol = LevaColuna(this, id, x0));
  void pegaLinha(Nota n, BuildContext c, Offset g, List<Coluna> cs, double total) => setState(
    () => leva = LevaLinha(
      this,
      n.id,
      c,
      g,
      DecoratedBox(
        decoration: const BoxDecoration(color: Color(0xf0ffffff), boxShadow: [BoxShadow(color: Color(0x17141832), offset: Offset(0, 8), blurRadius: 16)]),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: total,
            maxWidth: total,
            child: Transform.translate(offset: Offset(-x.value, 0), child: ConteudoDaLinha(d: this, n: n, cs: cs, naMao: true)),
          ),
        ),
      ),
    ),
  );

  Tabela? get t => loja.tabela(id);
  List<Nota> get vistas => loja.vistasDe(t!);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loja != null) return;
    _loja = Notas.de(context).loja;
    _sino = loja.sino(id)..addListener(_mudou);
    foco.addListener(redesenha);
  }

  @override
  void dispose() {
    _sino?.removeListener(_mudou);
    if (t case final t?) loja.esqueceNovas(t);
    leva?.larga();
    levaCol?.larga();
    for (final m in _colX.values) {
      m.dispose();
    }
    foco.dispose();
    desliza.dispose();
    x.dispose();
    super.dispose();
  }

  void redesenha() {
    if (mounted) setState(() {});
  }

  void _mudou() {
    if (!mounted) return;
    desliza.antes(seco: calmo(context) || !TickerMode.valuesOf(context).enabled || _solto || leva != null);
    redesenha();
  }

  bool _solto = false;

  /// Faz [f] com a peça [quem] saindo de [onde] em vez do lugar dela.
  void soltaEm(Object quem, Offset onde, VoidCallback f) {
    desliza.antes(seco: calmo(context), solta: (quem, onde));
    _seco(f);
    redesenha();
  }

  // ---- linhas
  void abre(String nota) {
    final f = AbreLinhas.de(context);
    if (f == null) return;
    if (linhas[nota] case final c?) f.linhas[nota] = c;
    f.abreLinha(nota);
  }

  void novaLinha({int? onde, Map<String, Object?> props = const {}, bool pagina = false}) {
    final n = loja.novaLinha(t!, props: props, onde: onde);
    if (pagina || t!.vista != VistaTabela.tabela) return abre(n.id);
    celula = (n.id, t!.colunaNome.id);
    foco.requestFocus();
    aposQuadros(() => edita());
  }

  /// Dois quadros: um para a linha nascer, outro para a rolagem chegar nela.
  void aposQuadros(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    mostraCelula();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? f() : null);
    WidgetsBinding.instance.scheduleFrame();
  });

  void menuLinha(Nota n, Rect de) {
    final i = t!.linhas.indexOf(n.id), avisa = Notas.de(context).avisa;
    abreMenu(context, de, [
      Item('Abrir página', () => abre(n.id), icone: IconesNotas.amplia),
      Item('Duplicar', () {
        final m = loja.novaLinha(t!, props: {...n.props}, onde: i + 1, titulo: n.titulo.isEmpty ? '' : '${n.titulo} (cópia)');
        loja.muda(m.id, {'doc': n.doc, if (n.capa != null) 'capa': n.capa});
      }, icone: IconesNotas.copia),
      if (t!.vista == VistaTabela.tabela) Item('Nova linha abaixo', () => novaLinha(onde: i + 1), icone: Icones.mais),
      const Item.risco(),
      Item('Apagar', () {
        final tab = t!;
        loja.apagaLinhas(tab, {n.id});
        avisa('Linha apagada', () => loja.desfaz(tab));
      }, icone: IconesNotas.lixo, mal: true),
    ]);
  }

  // ---- células
  /// O lugar da célula na janela.
  Rect? ondeCelula(String linha, String coluna) {
    final c = linhas[linha];
    if (c == null || !c.mounted) return null;
    final r = lugarDe(c);
    var a = 0.0;
    for (final k in t!.visiveis) {
      if (k.id == coluna) return Rect.fromLTWH(r.left + a - x.value, r.top, k.largura, r.height);
      a += k.largura;
    }
    return null;
  }

  /// Traz a célula com foco para a vista, nos dois sentidos.
  void mostraCelula() {
    final q = celula, pos = widget.dono.widget.rola;
    if (q == null || !pos.hasClients || t == null) return;
    var a = 0.0;
    for (final k in t!.visiveis) {
      if (k.id == q.$2) {
        final livre = largura - 40;
        if (a < x.value) x.value = a;
        if (a + k.largura > x.value + livre) x.value = math.max(0, a + k.largura - livre);
        break;
      }
      a += k.largura;
    }
    final corpo = corpoKey.currentContext?.findRenderObject();
    if (corpo is! RenderLinhasDaTabela || !corpo.attached) return;
    final i = vistas.indexWhere((n) => n.id == q.$1);
    if (i < 0) return;
    corpo.mostra(i, pos.position);
  }

  final corpoKey = GlobalKey();

  void poeCelula(String linha, String coluna) {
    setState(() => celula = (linha, coluna));
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? mostraCelula() : null);
  }

  void edita({String? tecla}) {
    final q = celula, tab = t;
    if (q == null || tab == null) return;
    final n = loja.nota(q.$1), c = tab.coluna(q.$2), de = ondeCelula(q.$1, q.$2);
    if (n == null || c == null || de == null) return;
    editando = true;
    editaValor(context, de, n, c, tecla: tecla, rola: widget.dono.widget.rola, fim: (s) {
      editando = false;
      if (!mounted) return;
      if (s != null) foco.requestFocus();
      if (s == null || s == Saida.fica) return;
      final v = vistas;
      if (s == Saida.baixo && c.tipo == TipoColuna.nome && (loja.nota(n.id)?.titulo.isNotEmpty ?? false) && v.isNotEmpty && v.last.id == n.id) return novaLinha();
      passo(s);
    });
  }

  void passo(Saida s, {bool cima = false}) {
    final v = vistas, cs = t!.visiveis, q = celula;
    if (q == null || v.isEmpty) return;
    var l = v.indexWhere((n) => n.id == q.$1), k = cs.indexWhere((c) => c.id == q.$2);
    if (cima) {
      l--;
    } else {
      switch (s) {
        case Saida.baixo:
          l = math.min(l + 1, v.length - 1);
        case Saida.dir:
          if (++k >= cs.length) {
            k = 0;
            l++;
          }
        case Saida.esq:
          if (--k < 0) {
            k = cs.length - 1;
            l--;
          }
        case Saida.fica:
          break;
      }
    }
    if (l >= 0 && l < v.length) poeCelula(v[l].id, cs[k].id);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !foco.hasPrimaryFocus || t == null) return KeyEventResult.ignored;
    final h = HardwareKeyboard.instance, ctrl = h.isControlPressed || h.isMetaPressed;
    if (ctrl && e.logicalKey == LogicalKeyboardKey.keyZ) {
      loja.desfaz(t!);
      return KeyEventResult.handled;
    }
    final v = vistas, cs = t!.visiveis;
    celula ??= v.isEmpty ? null : (v.first.id, cs.first.id);
    final q = celula;
    if (q == null) return KeyEventResult.ignored;
    final n = loja.nota(q.$1), c = t!.coluna(q.$2);
    if (n == null || c == null) {
      celula = null;
      return KeyEventResult.ignored;
    }
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        passo(Saida.baixo);
      case LogicalKeyboardKey.arrowUp:
        passo(Saida.fica, cima: true);
      case LogicalKeyboardKey.arrowLeft:
        passo(Saida.esq);
      case LogicalKeyboardKey.arrowRight:
        passo(Saida.dir);
      case LogicalKeyboardKey.tab:
        final fim = h.isShiftPressed ? q == (v.first.id, cs.first.id) : q == (v.last.id, cs.last.id);
        if (fim) return KeyEventResult.ignored;
        passo(h.isShiftPressed ? Saida.esq : Saida.dir);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter when ctrl:
        abre(n.id);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.f2:
        edita();
      case LogicalKeyboardKey.space when c.tipo == TipoColuna.caixa:
        edita();
      case LogicalKeyboardKey.backspace || LogicalKeyboardKey.delete:
        loja.poe(n, c, c.tipo == TipoColuna.nome ? '' : null);
      case LogicalKeyboardKey.escape:
        setState(() => celula = null);
        widget.dono.foco.requestFocus();
      case LogicalKeyboardKey.contextMenu:
        if (ondeCelula(q.$1, q.$2) case final r?) menuLinha(n, r);
      case _:
        final k = e.character;
        if (k == null || k.trim().isEmpty || ctrl || h.isAltPressed) return KeyEventResult.ignored;
        if (!c.tipo.escrita && !c.tipo.comOpcoes && c.tipo != TipoColuna.nota) return KeyEventResult.ignored;
        edita(tecla: k);
    }
    return KeyEventResult.handled;
  }

  /// Por qual coluna o quadro separa.
  Coluna? get grupo {
    final c = t!.coluna(t!.grupo);
    if (c != null) return c;
    return t!.colunas.where((c) => c.tipo == TipoColuna.status).firstOrNull ?? t!.colunas.where((c) => c.tipo == TipoColuna.selecao).firstOrNull;
  }

  Rect? ondeColuna(String id) {
    final c = cabecaKey.currentContext;
    if (c == null) return null;
    final r = lugarDe(c);
    var a = 0.0;
    for (final k in t!.visiveis) {
      if (k.id == id) {
        final livre = largura - 60;
        if (a + k.largura > x.value + livre) x.value = math.max(0, a + k.largura - livre);
        return Rect.fromLTWH(r.left + a - x.value, r.top, k.largura, 42);
      }
      a += k.largura;
    }
    return null;
  }

  final cabecaKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final e = widget.dono, tab = t, sel = e.ed.tocados.contains(widget.indice) && e.focado;
    Widget? feito;
    var larg = 0.0;
    return Focus(
      focusNode: foco,
      includeSemantics: false,
      onKeyEvent: _tecla,
      child: SliverLayoutBuilder(
        builder: (_, l) {
          // Rolar muda o pedido a cada quadro; a tabela só muda com a largura.
          if (feito case final w? when larg == l.crossAxisExtent) return w;
          larg = l.crossAxisExtent;
          final m = MedidaPagina(l.crossAxisExtent), lado = (l.crossAxisExtent - m.base) / 2;
          largura = m.base;
          return feito = SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: FilaEditor(
                  dono: e,
                  indice: widget.indice,
                  filho: tab == null
                      ? SizedBox(height: 54, child: Center(child: Text('Esta tabela não existe mais.', style: figtree(15, cor: cinzaNota))))
                      : DecoratedBox(
                          decoration: BoxDecoration(color: sel ? const Color(0x33a8c5f5) : null, borderRadius: BorderRadius.circular(14)),
                          child: CabecaDaTabela(tabela: tab, dono: this),
                        ),
                ),
              ),
              if (tab != null)
                ...switch (tab.vista) {
                  VistaTabela.tabela => faixasDaTabela(this, tab, lado),
                  VistaTabela.galeria => [FaixaGaleria(dono: this, tabela: tab, lado: lado)],
                  VistaTabela.quadro => [SliverToBoxAdapter(child: QuadroDaTabela(dono: this, tabela: tab, lado: lado))],
                },
            ],
          );
        },
      ),
    );
  }

  void escolheBloco() {
    widget.dono.ed.seleciona(Pos(widget.indice));
    widget.dono.foco.requestFocus();
  }

  void criaColunaEm(BuildContext c, Rect de) => criaColuna(c, de, t!, onde: ondeColuna);
}
