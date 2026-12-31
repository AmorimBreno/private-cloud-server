import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../pecas.dart';
import '../previa.dart';
import 'bloco.dart';
import 'desliza.dart';
import 'grade_tabela.dart';
import 'mao_tabela.dart';
import 'valores.dart';

/// Foto (ou o começo da página), nome e as propriedades preenchidas.
class CartaoDaTabela extends StatefulWidget {
  const CartaoDaTabela({super.key, required this.d, required this.n, this.grande = false, this.menos, this.copia = false});
  final TabelaNoTextoState d;
  final Nota n;
  final bool grande, copia;

  /// Coluna que já é dita pelo lugar do cartão.
  final String? menos;
  @override
  State<CartaoDaTabela> createState() => _CartaoDaTabelaState();
}

class _CartaoDaTabelaState extends State<CartaoDaTabela> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 300, curva: const Cubic(.25, 1.2, .4, 1))]);
  TabelaNoTextoState get d => widget.d;
  Nota get n => widget.n;
  bool _em = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.copia) d.linhas[n.id] = context;
  }

  @override
  void didUpdateWidget(CartaoDaTabela old) {
    super.didUpdateWidget(old);
    if (!widget.copia) d.linhas[n.id] = context;
  }

  @override
  void dispose() {
    if (d.linhas[n.id] == context) d.linhas.remove(n.id);
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = d.t!, g = widget.grande;
    final foto = t.colunas.where((c) => c.tipo == TipoColuna.foto && !vazio(n.props[c.id])).firstOrNull;
    final src = foto != null ? '${n.props[foto.id]}' : n.capa;
    final props = t.visiveis
        .where((c) => !const {TipoColuna.nome, TipoColuna.foto, TipoColuna.link, TipoColuna.criada}.contains(c.tipo) && c.id != widget.menos && !vazio(valorDe(n, c)))
        .take(g ? 5 : 4);
    final cara = src == null && !g
        ? null
        : AspectRatio(
            aspectRatio: g ? 1.6 : 1.8,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(g ? 22 : 12),
              child: src != null
                  ? FotoNota(src)
                  : ColoredBox(
                      color: tinta(.045),
                      child: LayoutBuilder(
                        builder: (_, l) => Padding(
                          padding: EdgeInsets.symmetric(vertical: l.maxWidth * .07, horizontal: l.maxWidth * .08),
                          child: Previa(n, loja: d.loja, letra: (w) => w / .84 * .05, maximo: l.maxHeight - l.maxWidth * .14),
                        ),
                      ),
                    ),
            ),
          );
    final corpo = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (cara != null) g ? Movido(repinta: _t, transforma: (_) => Matrix4.translationValues(0, -3 * _t[0], 0), child: cara) : cara,
        Padding(
          padding: EdgeInsets.only(top: g ? 14 : 12, left: g ? 0 : 5, right: g ? 0 : 5),
          child: Text(n.titulo.isEmpty ? 'Sem nome' : n.titulo, style: figtree(g ? 16 : 15, peso: 500, altura: 1.5)),
        ),
        if (props.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 8, left: g ? 0 : 5, right: g ? 0 : 5),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final c in props)
                  if (c.tipo == TipoColuna.caixa) Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [Valor(n, c, pequeno: true), Text(c.nome, style: figtree(14, altura: 1.45, cor: corValor))]) else Valor(n, c, pequeno: true),
              ],
            ),
          ),
      ],
    );
    final caixa = g
        ? corpo
        : DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xffffffff),
              borderRadius: BorderRadius.circular(18),
              boxShadow: widget.copia
                  ? const [BoxShadow(color: Color(0x3d141832), offset: Offset(0, 20), blurRadius: 40)]
                  : _em
                  ? const [BoxShadow(color: Color(0x0d161828), spreadRadius: 1), BoxShadow(color: Color(0x1a141832), offset: Offset(0, 6), blurRadius: 18)]
                  : const [BoxShadow(color: Color(0x0b161828), spreadRadius: 1), BoxShadow(color: Color(0x0d141832), offset: Offset(0, 1), blurRadius: 3)],
            ),
            child: Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 13), child: corpo),
          );
    if (widget.copia) return caixa;
    return MouseRegion(
      onEnter: (_) {
        _t.vai(0, 1, seco: calmo(context));
        setState(() => _em = true);
      },
      onExit: (_) {
        _t.vai(0, 0, seco: calmo(context));
        setState(() => _em = false);
      },
      child: GestureDetector(
        onSecondaryTapUp: (e) => d.menuLinha(n, pontoEm(e.globalPosition)),
        onLongPressStart: (e) => d.menuLinha(n, pontoEm(e.globalPosition)),
        child: Clicavel(rotulo: 'Abrir ${n.titulo.isEmpty ? 'página sem nome' : n.titulo}', escala: 1, raio: g ? 22 : 18, aoTocar: () => d.abre(n.id), construtor: (_, _) => ExcludeSemantics(child: caixa)),
      ),
    );
  }
}

/// A galeria: fileiras montadas só quando chegam à vista.
class FaixaGaleria extends StatelessWidget {
  const FaixaGaleria({super.key, required this.dono, required this.tabela, required this.lado});
  final TabelaNoTextoState dono;
  final Tabela tabela;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final v = dono.vistas, w = dono.largura, k = math.max(1, ((w + 22) / 250).floor());
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: lado),
      sliver: SliverList.builder(
        itemCount: (v.length + 1 + k - 1) ~/ k,
        itemBuilder: (_, f) => Padding(
          padding: EdgeInsets.only(top: f == 0 ? 0 : 30),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 22,
            children: [
              for (var i = f * k; i < f * k + k; i++)
                Expanded(
                  child: i < v.length
                      ? PecaQueDesliza(key: ValueKey(v[i].id), desliza: dono.desliza, id: v[i].id, child: CartaoDaTabela(d: dono, n: v[i], grande: true))
                      : i == v.length
                      ? PecaQueDesliza(key: const ValueKey('nova'), desliza: dono.desliza, id: 'nova', child: _nova())
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nova() => AspectRatio(
    aspectRatio: 1.6,
    child: Clicavel(
      rotulo: 'Nova página',
      raio: 22,
      escala: 1,
      aoTocar: () => dono.novaLinha(onde: tabela.linhas.length),
      construtor: (_, c) {
        final cor = c.apontado ? Cores.tinta : const Color(0xff6a6f7b);
        return CustomPaint(
          painter: FundoToque(c, cor: tinta(.03), sobre: tinta(.06), raio: 22),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [Icone(Icones.mais, tamanho: 20, traco: 2, cor: cor), Text('Nova página', style: figtree(14.5, peso: 500, cor: cor))]),
        );
      },
    ),
  );
}

/// O quadro: uma seção por opção. Arrastar um cartão muda o valor dele.
class QuadroDaTabela extends StatefulWidget {
  const QuadroDaTabela({super.key, required this.dono, required this.tabela, required this.lado});
  final TabelaNoTextoState dono;
  final Tabela tabela;
  final double lado;
  @override
  State<QuadroDaTabela> createState() => _QuadroDaTabelaState();
}

class _QuadroDaTabelaState extends State<QuadroDaTabela> {
  final _rola = ScrollController();
  final _secoes = <String, BuildContext>{};

  /// O cartão na mão, de onde saiu e onde está aberto o vão.
  Nota? _n;
  String _de = '', _em = '';
  Copia? _copia;
  double _alto = 0;
  Offset _pega = Offset.zero;
  Timer? _espera;
  String? _alvo;
  TabelaNoTextoState get d => widget.dono;

  /// Quantos cartões de cada seção estão montados.
  final _ate = <String, int>{};

  ScrollController? _pagina;

  @override
  void initState() {
    super.initState();
    _pagina = d.widget.dono.widget.rola..addListener(_cresce);
    WidgetsBinding.instance.addPostFrameCallback((_) => _cresce());
  }

  /// Monta mais cartões das seções cujo fim está chegando.
  void _cresce() {
    if (!mounted) return;
    final fim = MediaQuery.sizeOf(context).height + 900;
    final mais = [for (final e in _secoes.entries) if (_falta.contains(e.key) && e.value.mounted && lugarDe(e.value).bottom < fim) e.key];
    if (mais.isEmpty) return;
    setState(() {
      for (final s in mais) {
        _ate[s] = (_ate[s] ?? 40) + 40;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _cresce());
  }

  final _falta = <String>{};

  @override
  void dispose() {
    _pagina?.removeListener(_cresce);
    _espera?.cancel();
    _copia?.larga();
    _rola.dispose();
    super.dispose();
  }

  void _comeca(Nota n, String s, String menos, BuildContext c, Offset g) {
    final r = lugarDe(c);
    _pega = r.topLeft - g;
    _alto = r.height;
    _copia = Copia(context, r.topLeft, r.size, CartaoDaTabela(d: d, n: n, menos: menos, copia: true), inclina: true, aoCancelar: () => _solta(false));
    setState(() {
      _n = n;
      _de = _em = s;
      _alvo = s;
    });
  }

  void _leva(Offset g) {
    if (_n == null) return;
    _copia!.vai(g + _pega);
    final r = lugarDe(context);
    if (_rola.hasClients) {
      final p = _rola.position, k = g.dx > r.right - 60 ? 10.0 : (g.dx < r.left + 60 ? -10.0 : 0.0);
      if (k != 0) p.jumpTo((p.pixels + k).clamp(p.minScrollExtent, p.maxScrollExtent));
    }
    final a = _secoes.entries.where((e) {
      if (!e.value.mounted) return false;
      final q = lugarDe(e.value);
      return g.dx > q.left && g.dx < q.right;
    }).firstOrNull?.key;
    if (a == _alvo) return;
    _alvo = a;
    _espera?.cancel();
    if (a == null || a == _em) return;
    // De passagem não abre.
    _espera = Timer(const Duration(milliseconds: 50), _abre);
  }

  void _abre() {
    _espera?.cancel();
    _espera = null;
    if (!mounted || _alvo == null) return;
    d.desliza.antes(seco: calmo(context));
    setState(() => _em = _alvo!);
  }

  void _solta(bool vale) {
    final n = _n;
    if (n == null) return;
    if (_espera?.isActive ?? false) vale ? _abre() : _espera!.cancel();
    final para = _em, de = _de, c = d.grupo;
    d.soltaEm(n.id, _copia!.vista, () {
      if (vale && para != de && c != null) d.loja.poe(n, c, para.isEmpty ? null : para);
    });
    _copia!.larga();
    _copia = null;
    setState(() => _n = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = d.grupo, t = widget.tabela, v = d.vistas;
    Widget nada(String texto, String botao, VoidCallback f) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 12),
      child: Column(
        spacing: 14,
        children: [
          Text(texto, textAlign: TextAlign.center, style: figtree(15, altura: 1.5, cor: cinzaNota)),
          BotaoNota(botao, (_) => f()),
        ],
      ),
    );
    if (c == null) return nada('Para separar em colunas, a tabela precisa de um Status ou de uma Seleção única.', 'Criar coluna de Status', () => d.loja.novaColuna(t, TipoColuna.status));
    final por = <String, List<Nota>>{for (final o in c.opcoes) o.id: [], '': []};
    for (final n in v) {
      final o = n.props[c.id];
      (por[o is String && por.containsKey(o) ? o : ''])!.add(n);
    }
    final secs = [for (final o in c.opcoes) (o.id, o as Opcao?), if (por['']!.isNotEmpty || _de == '' && _n != null) ('', null)];
    if (secs.isEmpty) return nada('Nenhuma página ainda.', 'Nova página', () => d.novaLinha(onde: t.linhas.length));
    final fora = math.min(40.0, widget.lado), livre = d.largura - 16 * (secs.length - 1), larg = (livre / secs.length).clamp(236.0, 320.0);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.lado - fora),
      child: SingleChildScrollView(
        controller: _rola,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(fora, 2, fora, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [for (final (id, o) in secs) SizedBox(width: larg, child: _secao(id, o, por[id]!, c, v))],
        ),
      ),
    );
  }

  Widget _secao(String id, Opcao? o, List<Nota> l, Coluna c, List<Nota> v) {
    final recebe = _n != null && _em == id && id != _de;
    final cartoes = <Widget>[];
    final vao = _n == null || _em != id ? -1 : v.indexOf(_n!);
    var posto = vao < 0;
    void abreVao() {
      posto = true;
      cartoes.add(SizedBox(key: const ValueKey('vao'), height: _alto));
    }

    final ate = _ate[id] ?? 40;
    l.length > ate ? _falta.add(id) : _falta.remove(id);
    for (final n in l.take(ate)) {
      if (!posto && (n == _n || v.indexOf(n) > vao)) abreVao();
      final peca = PecaQueDesliza(
        key: ValueKey(n.id),
        desliza: d.desliza,
        id: n.id,
        child: Builder(
          builder: (x) => Pegavel(
            so: const {PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
            pega: (g) => _comeca(n, id, c.id, x, g),
            leva: _leva,
            solta: _solta,
            child: CartaoDaTabela(d: d, n: n, menos: c.id),
          ),
        ),
      );
      // O gesto precisa da peça viva enquanto o cartão anda.
      cartoes.add(Opacity(key: ValueKey(n.id), opacity: n == _n ? 0 : 1, child: Align(alignment: Alignment.topCenter, heightFactor: n == _n ? 0 : 1, child: peca)));
    }
    if (!posto) abreVao();
    return Builder(
      builder: (x) {
        _secoes[id] = x;
        return Container(
          key: ValueKey('s$id'),
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
          decoration: BoxDecoration(color: recebe ? const Color(0xffe9f0fc) : tinta(.035), borderRadius: BorderRadius.circular(24), border: Border.all(color: recebe ? const Color(0xffa8c5f5) : const Color(0x00a8c5f5), width: 2, strokeAlign: BorderSide.strokeAlignInside)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Row(
                  spacing: 9,
                  children: [
                    Flexible(child: o == null ? Text('Sem ${c.nome.toLowerCase()}', softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 500, altura: 1.5)) : Pilulinha(o.nome, corNota(o.cor), ponto: c.tipo == TipoColuna.status)),
                    Text('${l.length}', style: figtree(13.5, cor: const Color(0xff6a6f7b))),
                  ],
                ),
              ),
              for (final w in cartoes) Padding(key: w.key, padding: EdgeInsets.only(bottom: _n != null && w.key == ValueKey(_n!.id) ? 0 : 10), child: w),
              BotaoLinha('Nova', () => d.novaLinha(props: {if (o != null) c.id: o.id}, onde: widget.tabela.linhas.length)),
            ],
          ),
        );
      },
    );
  }
}
