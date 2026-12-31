import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'bloco.dart';
import 'desliza.dart';
import 'mao_tabela.dart';
import 'menus.dart';
import 'valores.dart';

/// Onde cada linha começa. Só mede de novo a célula que mudou.
class Alturas {
  final _cols = <String, (Coluna, Map<String, (Object?, double)>)>{};

  List<Nota>? _v;
  List<Coluna> _cs = const [];
  List<Coluna> get colunas => _cs;
  late Float64List _s;

  Float64List somas(List<Nota> v, List<Coluna> cs) {
    if (identical(v, _v) && listEquals(cs, _cs)) return _s;
    _v = v;
    _cs = cs;
    return _s = _soma(v, cs);
  }

  Float64List _soma(List<Nota> v, List<Coluna> cs) {
    final h = Float64List(v.length)..fillRange(0, v.length, 54);
    for (final c in cs) {
      switch (c.tipo) {
        case TipoColuna.nome || TipoColuna.texto || TipoColuna.numero || TipoColuna.data || TipoColuna.multi:
          break;
        case _:
          continue;
      }
      var g = _cols[c.id];
      if (g == null || g.$1.largura != c.largura || g.$1.tipo != c.tipo || g.$1.formato != c.formato || !identical(g.$1.opcoes, c.opcoes)) g = _cols[c.id] = (c, {});
      final m = g.$2;
      for (var i = 0; i < v.length; i++) {
        final n = v[i], x = c.tipo == TipoColuna.nome ? n.titulo : n.props[c.id];
        if (x == null) continue;
        var k = m[n.id];
        if (k == null || !identical(k.$1, x)) m[n.id] = k = (x, alturaDaCelula(n, c));
        if (k.$2 > h[i]) h[i] = k.$2;
      }
    }
    final s = Float64List(v.length + 1);
    for (var i = 0; i < v.length; i++) {
      s[i + 1] = s[i] + h[i];
    }
    return s;
  }
}

/// Lista de linhas de alturas conhecidas: chegar na linha 9.000 não passa
/// pelas outras.
class LinhasDaTabela extends SliverMultiBoxAdaptorWidget {
  const LinhasDaTabela({super.key, required super.delegate, required this.somas});
  final Float64List somas;
  @override
  RenderLinhasDaTabela createRenderObject(BuildContext context) => RenderLinhasDaTabela(childManager: context as SliverMultiBoxAdaptorElement, somas: somas);
  @override
  void updateRenderObject(BuildContext context, RenderLinhasDaTabela o) => o.somas = somas;
  @override
  double? estimateMaxScrollOffset(SliverConstraints? constraints, int firstIndex, int lastIndex, double leadingScrollOffset, double trailingScrollOffset) => somas.last;
}

class RenderLinhasDaTabela extends RenderSliverFixedExtentBoxAdaptor {
  RenderLinhasDaTabela({required super.childManager, required this._somas});
  Float64List _somas;
  Float64List get somas => _somas;
  set somas(Float64List v) {
    if (identical(v, _somas)) return;
    _somas = v;
    markNeedsLayout();
  }

  @override
  double? get itemExtent => null;
  @override
  ItemExtentBuilder get itemExtentBuilder => _altura;
  double? _altura(int i, SliverLayoutDimensions _) => i < 0 || i >= _somas.length - 1 ? null : _somas[i + 1] - _somas[i];

  int indiceEm(double y) {
    var a = 0, b = _somas.length - 2;
    while (a < b) {
      final m = (a + b + 1) >> 1;
      _somas[m] <= y ? a = m : b = m - 1;
    }
    return math.max(0, a);
  }

  @override
  // ignore: deprecated_member_use
  double indexToLayoutOffset(double itemExtent, int index) => _somas[index.clamp(0, _somas.length - 1)];
  @override
  // ignore: deprecated_member_use
  int getMinChildIndexForScrollOffset(double scrollOffset, double itemExtent) => indiceEm(scrollOffset);
  @override
  // ignore: deprecated_member_use
  int getMaxChildIndexForScrollOffset(double scrollOffset, double itemExtent) => indiceEm(math.max(0, scrollOffset - .001));
  @override
  // ignore: deprecated_member_use
  double computeMaxScrollOffset(SliverConstraints constraints, double itemExtent) => _somas.last;

  /// Um ponto da janela, contado do começo da lista.
  double naLista(Offset g) => MatrixUtils.transformPoint(Matrix4.inverted(getTransformTo(null)), g).dy + constraints.scrollOffset;

  /// Rola [p] só o que falta para a linha [i] aparecer inteira.
  void mostra(int i, ScrollPosition p) {
    final v = RenderAbstractViewport.of(this), caixa = v as RenderBox;
    final y = MatrixUtils.transformPoint(getTransformTo(v), Offset(0, _somas[i] - constraints.scrollOffset)).dy, h = _somas[i + 1] - _somas[i];
    final d = y < 64 ? y - 64 : (y + h > caixa.size.height - 56 ? y + h - caixa.size.height + 56 : 0.0);
    if (d != 0) p.jumpTo((p.pixels + d).clamp(p.minScrollExtent, p.maxScrollExtent));
  }
}

const _risco = BorderSide(color: Color(0x1316181d));

List<Widget> faixasDaTabela(TabelaNoTextoState d, Tabela t, double lado) {
  final v = d.vistas, somas = d.alturas.somas(v, d.colunas), cs = d.alturas.colunas, total = d.total;
  return [
    SliverToBoxAdapter(
      child: FaixaDeLado(d: d, lado: lado, total: total, altura: 42, chave: d.cabecaKey, child: _Cabecalho(d: d, t: t, cs: cs)),
    ),
    if (v.isEmpty)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 12),
          child: Text(t.filtros.isNotEmpty ? 'Nenhuma linha passa por esse filtro.' : 'Nenhuma linha ainda.', textAlign: TextAlign.center, style: figtree(15, altura: 1.5, cor: cinzaNota)),
        ),
      )
    else
      LinhasDaTabela(
        key: d.corpoKey,
        somas: somas,
        delegate: SliverChildBuilderDelegate(
          (_, i) => _linha(d, v[i], i, cs, lado, total),
          childCount: v.length,
          addAutomaticKeepAlives: false,
        ),
      ),
    SliverToBoxAdapter(
      child: Column(
        children: [
          Padding(padding: EdgeInsets.symmetric(horizontal: lado), child: BotaoLinha('Nova linha', () => d.novaLinha(onde: t.linhas.length))),
          if (v.isNotEmpty) FaixaDeLado(d: d, lado: lado, total: total, altura: 40, child: _Contas(d: d, t: t, cs: cs, v: v)),
          _BarraDeLado(d: d, lado: lado),
        ],
      ),
    ),
  ];
}

/// A linha que não mudou é a mesma peça de antes, e não se refaz.
Widget _linha(TabelaNoTextoState d, Nota n, int i, List<Coluna> cs, double lado, double total) {
  final k = (n, n.corpo['props'], n.titulo, i, cs, lado, total, d.foco.hasFocus && d.celula?.$1 == n.id ? d.celula!.$2 : null, d.leva, d.levaCol, d.toque);
  if (d.prontas[n.id] case final p? when p.$1 == k) return p.$2;
  if (d.prontas.length > 400) d.prontas.clear();
  final w = LinhaDaTabela(key: ValueKey(n.id), d: d, n: n, indice: i, cs: cs, lado: lado, total: total);
  d.prontas[n.id] = (k, w);
  return w;
}

/// `.bs-ml`: "+ Nova linha".
class BotaoLinha extends StatelessWidget {
  const BotaoLinha(this.texto, this.f, {super.key});
  final String texto;
  final VoidCallback f;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: texto,
    escala: 1,
    raio: 10,
    aoTocar: f,
    construtor: (_, c) {
      final cor = c.apontado ? Cores.tinta : const Color(0xff6a6f7b);
      return CustomPaint(
        painter: FundoToque(c, cor: tinta(0), sobre: tinta(.04), raio: 10),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(spacing: 8, children: [Icone(Icones.mais, tamanho: 17, traco: 2, cor: cor), Text(texto, style: figtree(14, peso: 500, cor: cor))]),
        ),
      );
    },
  );
}

/// Uma faixa que rola para o lado junto com as outras, 40 px além da página.
class FaixaDeLado extends StatelessWidget {
  const FaixaDeLado({super.key, required this.d, required this.lado, required this.total, this.altura, this.chave, this.alca, required this.child});
  final TabelaNoTextoState d;
  final double lado, total;
  final double? altura;
  final Key? chave;

  /// Fica na margem da esquerda.
  final Widget? alca;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final fora = math.min(40.0, lado);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: lado - fora),
      child: RolaDeLado(
        x: d.x,
        maximo: () => d.maximo,
        child: SizedBox(
          height: altura,
          child: CustomPaint(
            foregroundPainter: _Beiras(d.x, d.maximo),
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: total + 2 * fora,
                maxWidth: total + 2 * fora,
                child: Movido(
                  repinta: d.x,
                  transforma: (_) => d.x.value == 0 ? null : Matrix4.translationValues(-d.x.value, 0, 0),
                  child: Stack(
                    children: [
                      Positioned(key: chave, left: fora, right: fora, top: 0, bottom: 0, child: child),
                      if (alca != null) Positioned(left: math.max(0, fora - 28), top: 0, bottom: 0, width: 24, child: Center(child: alca)),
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
}

/// O que passa da página some nas beiras.
class _Beiras extends CustomPainter {
  _Beiras(this.x, this.maximo) : super(repaint: x);
  final ValueNotifier<double> x;
  final double maximo;
  static const _cor = Color(0xfff6f7f8);
  @override
  void paint(Canvas canvas, Size s) {
    void pinta(Rect r, bool esq) => canvas.drawRect(r, Paint()..shader = LinearGradient(colors: esq ? [_cor, _cor.withValues(alpha: 0)] : [_cor.withValues(alpha: 0), _cor]).createShader(r));
    if (x.value > 0) pinta(Rect.fromLTWH(0, 0, math.min(40, 14 + x.value / 2), s.height), true);
    if (x.value < maximo) pinta(Rect.fromLTWH(s.width - 56, 0, 56, s.height), false);
  }

  @override
  bool shouldRepaint(_Beiras old) => old.maximo != maximo;
  @override
  bool? hitTest(Offset position) => false;
}

/// As células lado a lado; a coluna na mão pinta por cima.
Widget celulas(TabelaNoTextoState d, List<Coluna> cs, Widget Function(int i, Coluna c) faz, {List<Widget> mais = const []}) {
  var a = 0.0;
  final f = <Widget>[], mao = <Widget>[];
  for (final (i, c) in cs.indexed) {
    final m = d.colX(c.id);
    (d.levaCol?.id == c.id ? mao : f).add(
      Positioned(
        key: ValueKey(c.id),
        left: a,
        width: c.largura,
        top: 0,
        bottom: 0,
        child: Movido(repinta: m, transforma: (_) => m.valor == 0 ? null : Matrix4.translationValues(m.valor, 0, 0), child: faz(i, c)),
      ),
    );
    a += c.largura;
  }
  return Stack(clipBehavior: Clip.none, children: [...f, ...mais, ...mao]);
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.d, required this.t, required this.cs});
  final TabelaNoTextoState d;
  final Tabela t;
  final List<Coluna> cs;

  /// Por cima das células: a borda é das duas vizinhas.
  Iterable<Widget> _puxadores() sync* {
    var a = 0.0;
    for (final c in cs) {
      a += c.largura;
      yield Positioned(key: ValueKey('p${c.id}'), left: a - 5, top: 8, bottom: 8, width: 10, child: _Puxador(d: d, c: c));
    }
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(border: Border(bottom: _risco)),
    child: celulas(
      d,
      cs,
      (i, c) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Center(
              child: Builder(
                builder: (x) {
                  final b = Clicavel(
                    rotulo: 'Coluna ${c.nome}',
                    escala: 1,
                    raio: 9,
                    aoTocar: () => menuColuna(context, lugarDe(x), t, c.id),
                    construtor: (_, k) => CustomPaint(
                      painter: FundoToque(k, cor: d.levaCol?.id == c.id ? const Color(0xffffffff) : tinta(0), sobre: tinta(.05), raio: 9),
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          mainAxisAlignment: c.tipo == TipoColuna.numero ? MainAxisAlignment.end : MainAxisAlignment.start,
                          spacing: 7,
                          children: [
                            Icone(IconesNotas.tipo(c.tipo), tamanho: 16, cor: const Color(0xbf6a6f7b)),
                            Flexible(child: Text(c.nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(13.5, peso: 500, cor: const Color(0xff6a6f7b)))),
                          ],
                        ),
                      ),
                    ),
                  );
                  if (c.tipo == TipoColuna.nome) return b;
                  return Pegavel(
                    so: const {PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
                    segura: true,
                    pega: (g) => d.pegaColuna(c.id, g.dx),
                    leva: (g) => d.levaCol?.vai(g),
                    solta: (v) => d.levaCol?.solta(v),
                    child: b,
                  );
                },
              ),
            ),
          ),
        ],
      ),
      mais: [
        ..._puxadores(),
        Positioned(
          left: cs.fold<double>(8, (a, c) => a + c.largura),
          top: 5,
          child: Redondo('Nova coluna', Icones.mais, (x) => d.criaColunaEm(context, lugarDe(x)), lado: 32, tamanho: 17, traco: 2),
        ),
      ],
    ),
  );
}

/// Arrasta a borda da coluna para mudar a largura.
class _Puxador extends StatefulWidget {
  const _Puxador({required this.d, required this.c});
  final TabelaNoTextoState d;
  final Coluna c;
  @override
  State<_Puxador> createState() => _PuxadorState();
}

class _PuxadorState extends State<_Puxador> {
  bool _em = false;
  double _x0 = 0, _w0 = 0;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    onEnter: (_) => setState(() => _em = true),
    onExit: (_) => setState(() => _em = false),
    child: Semantics(
      label: 'Largura da coluna ${widget.c.nome}',
      child: Pegavel(
        pega: (g) {
          _x0 = g.dx;
          _w0 = widget.c.largura;
        },
        leva: (g) => widget.d.mede(widget.c.id, (_w0 + g.dx - _x0).clamp(80.0, 560.0).roundToDouble()),
        solta: (_) => widget.d.medeu(),
        child: Center(
          child: SizedBox(
            width: 2,
            child: DecoratedBox(
              decoration: BoxDecoration(color: _em || widget.d.medindo?.$1 == widget.c.id ? const Color(0xff4f86de) : null, borderRadius: BorderRadius.circular(2)),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

class LinhaDaTabela extends StatefulWidget {
  const LinhaDaTabela({super.key, required this.d, required this.n, required this.indice, required this.cs, required this.lado, required this.total});
  final TabelaNoTextoState d;
  final Nota n;
  final int indice;
  final List<Coluna> cs;
  final double lado, total;
  @override
  State<LinhaDaTabela> createState() => _LinhaDaTabelaState();
}

class _LinhaDaTabelaState extends State<LinhaDaTabela> {
  final _base = GlobalKey();
  bool _em = false;
  TabelaNoTextoState get d => widget.d;
  Nota get n => widget.n;

  void _registra() {
    if (mounted && _base.currentContext != null) d.linhas[n.id] = _base.currentContext!;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _registra());
  }

  @override
  void dispose() {
    if (d.linhas[n.id] case final c? when !c.mounted || c == _base.currentContext) d.linhas.remove(n.id);
    super.dispose();
  }

  Coluna? _em1(double x) {
    var a = 0.0;
    for (final c in widget.cs) {
      if (x >= a && x < a + c.largura) return c;
      a += c.largura;
    }
    return null;
  }

  double _x(Offset g) => g.dx - lugarDe(_base.currentContext!).left + d.x.value;

  void _toca(Offset g) {
    final c = _em1(_x(g));
    if (c == null) return;
    d.celula = (n.id, c.id);
    d.foco.requestFocus();
    d.redesenha();
    d.edita();
  }

  @override
  Widget build(BuildContext context) {
    final leva = d.leva, naMao = leva?.id == n.id, m = leva?.mola(widget.indice);
    Widget linha = MouseRegion(
      onEnter: (e) => setState(() => _em = true),
      onExit: (_) => setState(() => _em = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (e) => d.toque = e.kind == PointerDeviceKind.touch,
        onTapUp: (e) => _toca(e.globalPosition),
        onSecondaryTapUp: (e) => d.menuLinha(n, pontoEm(e.globalPosition)),
        onLongPressStart: (e) => d.menuLinha(n, pontoEm(e.globalPosition)),
        child: FaixaDeLado(
          d: d,
          lado: widget.lado,
          total: widget.total,
          alca: Movido(repinta: null, opacidade: () => _em || d.toque ? 1 : 0, child: _alca()),
          child: ConteudoDaLinha(d: d, n: n, cs: widget.cs, em: _em || d.toque),
        ),
      ),
    );
    // Mede o lugar da linha sem a margem.
    linha = Stack(
      children: [
        Positioned(key: _base, left: widget.lado, right: widget.lado, top: 0, bottom: 0, child: const SizedBox.expand()),
        Positioned.fill(child: linha),
      ],
    );
    return Movido(
      repinta: m,
      opacidade: naMao ? () => 0 : null,
      transforma: m == null ? null : (_) => m.valor == 0 ? null : Matrix4.translationValues(0, m.valor, 0),
      child: PecaQueDesliza(desliza: d.desliza, id: n.id, child: linha),
    );
  }

  Widget _alca() => Builder(
    builder: (c) => Pegavel(
      pega: (g) => d.pegaLinha(n, _base.currentContext!, g, widget.cs, widget.total),
      leva: (g) => d.leva?.vai(g),
      solta: (v) => d.leva?.solta(v),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Clicavel(
          rotulo: 'Opções da linha',
          raio: 8,
          escala: 1,
          aoTocar: () => d.menuLinha(n, lugarDe(c)),
          construtor: (_, k) => CustomPaint(
            painter: FundoToque(k, cor: tinta(0), sobre: tinta(.07), raio: 8),
            child: SizedBox(width: 24, height: 30, child: Center(child: Icone(IconesNotas.alca, tamanho: 16, cor: k.apontado ? Cores.tinta : const Color(0xff8f94a1)))),
          ),
        ),
      ),
    ),
  );
}

/// O que se vê de uma linha, também na mão.
class ConteudoDaLinha extends StatelessWidget {
  const ConteudoDaLinha({super.key, required this.d, required this.n, required this.cs, this.em = false, this.naMao = false});
  final TabelaNoTextoState d;
  final Nota n;
  final List<Coluna> cs;
  final bool em, naMao;

  @override
  Widget build(BuildContext context) {
    final foco = d.foco.hasFocus && d.celula?.$1 == n.id ? d.celula!.$2 : null;
    return DecoratedBox(
      decoration: BoxDecoration(color: em ? tinta(.022) : null, border: const Border(bottom: _risco)),
      child: celulas(d, cs, (i, c) {
        final v = valorDe(n, c), f = foco == c.id, sem = vazio(v);
        return Semantics(
          container: true,
          label: sem ? '${c.nome}, vazio' : '${c.nome}: ${c.tipo == TipoColuna.foto ? 'foto' : valorTexto(v, c)}',
          excludeSemantics: c.tipo != TipoColuna.nome,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(border: f ? Border.all(color: const Color(0xff4f86de), width: 2) : null, borderRadius: BorderRadius.circular(10)),
            child: DecoratedBox(
              decoration: BoxDecoration(color: f || d.levaCol?.id == c.id ? const Color(0xffffffff) : null, borderRadius: BorderRadius.circular(f ? 10 : 0)),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: c.tipo == TipoColuna.foto ? 6 : 8),
                      child: Align(
                        alignment: c.tipo == TipoColuna.numero ? Alignment.centerRight : Alignment.centerLeft,
                        child: ExcludeSemantics(child: Valor(n, c, aoAvaliar: (k) => d.loja.poe(n, c, k == v ? null : k))),
                      ),
                    ),
                  ),
                  if (c.tipo == TipoColuna.nome && (em || f) && !naMao) Positioned(right: 8, top: 0, bottom: 0, child: Center(child: _Abrir(() => d.abre(n.id), n.titulo))),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _Abrir extends StatelessWidget {
  const _Abrir(this.f, this.titulo);
  final VoidCallback f;
  final String titulo;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Abrir ${titulo.isEmpty ? 'página' : titulo}',
    raio: 9,
    escala: 1,
    aoTocar: f,
    construtor: (_, k) => CustomPaint(
      painter: FundoToque(k, cor: const Color(0xffffffff), sobre: Cores.tinta, raio: 9, sombras: const [BoxShadow(color: Color(0x14161828), spreadRadius: 1), BoxShadow(color: Color(0x1a141832), offset: Offset(0, 2), blurRadius: 8)]),
      child: Container(height: 30, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 11), child: Text('Abrir', style: figtree(13, peso: 500, cor: k.apontado ? const Color(0xffffffff) : Cores.tinta))),
    ),
  );
}

/// A conta de cada coluna, no pé.
class _Contas extends StatefulWidget {
  const _Contas({required this.d, required this.t, required this.cs, required this.v});
  final TabelaNoTextoState d;
  final Tabela t;
  final List<Coluna> cs;
  final List<Nota> v;
  @override
  State<_Contas> createState() => _ContasState();
}

class _ContasState extends State<_Contas> {
  bool _em = false;
  final _valor = <String, String>{};

  @override
  void didUpdateWidget(_Contas old) {
    super.didUpdateWidget(old);
    _valor.clear();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _em = true),
    onExit: (_) => setState(() => _em = false),
    child: celulas(widget.d, widget.cs, (i, c) {
      final q = widget.t.contas[c.id], val = q == null ? '' : _valor[c.id] ??= contaTexto(widget.v, c, q);
      return Center(
        child: Builder(
          builder: (x) => Clicavel(
            rotulo: q == null ? 'Calcular ${c.nome}' : '${q.rotulo} de ${c.nome}: $val',
            escala: 1,
            raio: 9,
            aoTocar: () => menuConta(context, lugarDe(x), widget.t, c),
            construtor: (_, k) => CustomPaint(
              painter: FundoToque(k, cor: tinta(0), sobre: tinta(.045), raio: 9),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: c.tipo == TipoColuna.numero ? MainAxisAlignment.end : MainAxisAlignment.start,
                  spacing: 7,
                  children: [
                    if (q == null)
                      Text('Calcular', softWrap: false, style: figtree(13.5, cor: _em || k.apontado || widget.d.toque ? const Color(0xff8f94a1) : const Color(0x008f94a1)))
                    else ...[
                      Flexible(child: Text(q.rotulo, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(13, cor: const Color(0xff6a6f7b)))),
                      Text(val, softWrap: false, style: figtree(13.5, peso: 500).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }),
  );
}

/// A barra fina, só quando sobra tabela.
class _BarraDeLado extends StatelessWidget {
  const _BarraDeLado({required this.d, required this.lado});
  final TabelaNoTextoState d;
  final double lado;
  @override
  Widget build(BuildContext context) {
    if (d.maximo <= 0) return const SizedBox(height: 4);
    final w = d.largura, p = w * w / (w + d.maximo), livre = w - p;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: lado),
      child: SizedBox(
        height: 12,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Movido(
            repinta: d.x,
            transforma: (_) => Matrix4.translationValues(livre * d.x.value / d.maximo, 0, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (e) => d.rolaX(e.delta.dx / livre * d.maximo),
              child: SizedBox(width: p, height: 12, child: Center(child: Container(height: 5, decoration: BoxDecoration(color: tinta(.16), borderRadius: BorderRadius.circular(9))))),
            ),
          ),
        ),
      ),
    );
  }
}
