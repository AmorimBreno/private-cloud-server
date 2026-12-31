import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../palco.dart';
import '../pele.dart';
import 'mes.dart';
import 'voos.dart';

/// Quanto a janela sobe ao entrar e de que tamanho parte.
const desceLancamentos = -14.0, escalaLancamentos = .9;

/// Os filmes e séries que eu escolhi acompanhar, no dia em que saem. Tocar num
/// dia solta os títulos dele na lista ao lado.
class Lancamentos extends StatefulWidget {
  const Lancamentos({super.key, required this.loja, required this.aoFechar, required this.aoAbrir, this.id, this.capa});
  final LojaEntretenimento loja;
  final VoidCallback aoFechar;
  final void Function(String id, PartidaState? de) aoAbrir;

  /// Abre no mês desta obra; se ela ainda não estava, entra voando de [capa].
  final String? id;
  final Rect? capa;

  @override
  State<Lancamentos> createState() => LancamentosState();
}

class _Folha {
  _Folha(this.mes, this.vez);
  final DateTime mes;
  final int vez;
  final chave = GlobalKey<MesState>();
}

class LancamentosState extends State<Lancamentos> with TickerProviderStateMixin {
  LojaEntretenimento get loja => widget.loja;
  final _ar = GlobalKey<CamadaDoArState>();
  final _porCima = OverlayPortalController();
  final _folhas = <_Folha>[];
  late DateTime _mes;
  DateTime? _sel;
  int _vez = 0, _dir = 0;
  late final _tira = Mola([0], rigidez: Molas.viaja, eps: .0005);
  // título do mês: o que sai e o que entra
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 140, curva: const Cubic(.32, 0, .67, 0), valor: 1),
    Transicao(duracao: 240, atraso: 100, valor: 1),
  ]);
  DateTime? _mesAntes;
  VoidCallback? _solta;

  /// Capas e ícones que estão no ar: o lugar deles fica vazio.
  final _capasFora = <String>{}, _iconesFora = <String>{};
  final _capas = <String, GlobalKey>{};

  // quando a lista troca, a velha apaga por baixo da nova
  Object _modo = 'todos';
  var _chaveLista = GlobalKey();
  Widget? _velha;
  bool _doDia = false;

  @override
  void initState() {
    super.initState();
    _porCima.show();
    _solta = loja.ouve((_, que) {
      if (que != Que.progresso && que != Que.nota && mounted) setState(() {});
    });
    final o = widget.id == null ? null : loja.get(widget.id!);
    final prim = o != null && loja.vem(o) ? o.prox!.data : (_meus().firstOrNull?.prox!.data ?? loja.hoje);
    _mes = DateTime.utc(prim.year, prim.month);
    _folhas.add(_Folha(_mes, 0));
    if (o != null && loja.vem(o)) {
      if (o.avisar) {
        _sel = _dia(prim);
        _modo = _sel!;
      } else {
        _capasFora.add(o.id);
        _iconesFora.add(o.id);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          loja.avisar(o.id, true);
          WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _chega(o) : null);
        });
      }
    }
  }

  static DateTime _dia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  void _chega(Titulo o) {
    final eu = _final(Offset.zero & (context.size ?? Size.zero)), r = widget.capa;
    final h = r == null ? 225.0 : math.min(345.0, math.min(r.height, r.width * 1.5));
    final c = r?.center ?? Offset(eu.left + eu.width * .7, eu.center.dy);
    _pousa(o, Rect.fromCenter(center: c, width: h / 1.5, height: h));
  }

  /// O mesmo lugar com a janela já parada, mesmo que ela ainda esteja entrando.
  Rect _final(Rect local) {
    final b = context.findRenderObject()! as RenderBox, g = retanguloGlobal(context)!, s = g.width / b.size.width;
    final k = ((s - escalaLancamentos) / (1 - escalaLancamentos)).clamp(0.0, 1.0);
    final c = g.center - Offset(0, desceLancamentos * (1 - k));
    return local.shift(c - b.size.center(Offset.zero));
  }

  Rect? _lugar(GlobalKey k) {
    final a = k.currentContext?.findRenderObject(), b = context.findRenderObject();
    if (a is! RenderBox || b is! RenderBox || !a.hasSize) return null;
    return _final(MatrixUtils.transformRect(a.getTransformTo(b), Offset.zero & a.size));
  }

  List<Titulo> _meus() => _ordem((o) => loja.vem(o) && o.avisar);
  List<Titulo> _ordem(bool Function(Titulo) f) {
    final l =
        [
          for (final (i, o) in loja.obras.indexed)
            if (f(o)) (i, o),
        ]..sort((a, b) {
          final d = a.$2.prox!.data.compareTo(b.$2.prox!.data);
          return d != 0 ? d : a.$1 - b.$1;
        });
    return [for (final (_, o) in l) o];
  }

  Map<DateTime, List<Titulo>> _dias() {
    final m = <DateTime, List<Titulo>>{};
    for (final o in _meus()) {
      (m[_dia(o.prox!.data)] ??= []).add(o);
    }
    return m;
  }

  void _paraVoos() => _ar.currentState?.para();

  // ---- o mês: uma tira que anda; cada clique só muda o destino
  void _vaiMes(DateTime m) {
    final d = (m.year - _mes.year) * 12 + m.month - _mes.month;
    if (d == 0) return;
    _paraVoos();
    _dir = d.sign;
    _vez += _dir;
    _mesAntes = _mes;
    _mes = DateTime.utc(m.year, m.month);
    _folhas.add(_Folha(_mes, _vez));
    final s = calmo(context);
    _t
      ..troca(0, 1, duracao: 140, curva: const Cubic(.32, 0, .67, 0), de: 0, seco: s)
      ..troca(1, 1, duracao: 240, atraso: 100, de: 0, seco: s);
    _tira.vai([_vez.toDouble()], semMovimento: s).then((b) {
      if (b && mounted) setState(() => _folhas.removeRange(0, _folhas.length - 1));
    });
  }

  void _anda(int d) {
    setState(() {
      _vaiMes(DateTime.utc(_mes.year, _mes.month + d));
      if (_sel != null) _escolhe(null);
    });
  }

  void _escolhe(DateTime? d) {
    _sel = d;
    final m = d ?? 'todos';
    if (m == _modo) return;
    _modo = m;
    _capasFora.clear();
    _velha = _ultima;
    _chaveLista = GlobalKey();
    _capas.clear();
  }

  void _toca(DateTime d) {
    _paraVoos();
    final s = calmo(context), folha = _folhas.last.chave.currentState!;
    if (_sel == d) {
      final v = [
        for (final o in (_dias()[d] ?? const <Titulo>[]).take(3))
          if (!s && _capas[o.id] != null) (o, _lugar(_capas[o.id]!)),
      ];
      final para = _lugar(folha.numero(d.day));
      setState(() => _escolhe(null));
      for (final (i, (o, r)) in v.indexed) {
        if (r == null || para == null) continue;
        _iconesFora.add(o.id);
        _ar.currentState?.leva(
          RecolheNoDia(o, de: r, para: para, i: i, n: v.length, aoFim: (_) => _volta(_iconesFora, o.id)),
        );
      }
      return;
    }
    final l = _dias()[d] ?? const <Titulo>[], de = _lugar(folha.numero(d.day));
    setState(() {
      _escolhe(d);
      _doDia = l.isNotEmpty && !s;
      if (_doDia) _capasFora.addAll(l.map((o) => o.id));
    });
    if (l.isEmpty || de == null) return;
    _ar.currentState?.anel(de);
    if (s) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final eu = retanguloGlobal(context);
      for (final (i, o) in l.indexed) {
        final k = _capas[o.id], r = k == null ? null : _lugar(k);
        if (r == null || eu == null || r.top > eu.bottom) {
          _volta(_capasFora, o.id);
          continue;
        }
        _ar.currentState?.leva(
          SoltaDoDia(o, de: de, para: r, i: i, n: l.length, aoFim: (_) => _volta(_capasFora, o.id)),
        );
      }
    });
  }

  void _volta(Set<String> l, String id) {
    if (l.remove(id) && mounted) setState(() {});
  }

  /// O pôster voa da linha até o dia e vira ícone; a linha muda de grupo.
  void poe(Titulo o) {
    if (!loja.vem(o) || o.avisar) return;
    _paraVoos();
    final k = _capas[o.id], r = k == null ? null : _lugar(k);
    final s = calmo(context) || r == null;
    setState(() {
      if (!s) {
        _capasFora.add(o.id);
        _iconesFora.add(o.id);
      }
      _vaiMes(o.prox!.data);
      _escolhe(null);
      if (!s) _capasFora.add(o.id);
    });
    loja.avisar(o.id, true);
    if (!s) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _pousa(o, r) : null);
  }

  void _pousa(Titulo o, Rect de) {
    final f = _folhas.last, d = o.prox!.data, no = f.chave.currentState?.numero(d.day);
    var q = no == null ? null : _lugar(no);
    if (calmo(context) || q == null) {
      _volta(_capasFora, o.id);
      _volta(_iconesFora, o.id);
      return;
    }
    // o mês pode estar entrando: mira onde o dia vai parar
    final w = f.chave.currentContext!.size!.width;
    q = q.translate((_tira.valor - f.vez) * w, 0);
    final alvo = Rect.fromCenter(center: q.center, width: 46, height: 46);
    _ar.currentState?.leva(
      PousaNoDia(
        o,
        de: de,
        para: alvo,
        aoFim: (chegou) {
          _volta(_capasFora, o.id);
          _volta(_iconesFora, o.id);
          if (chegou && mounted) _ar.currentState?.festa(alvo, [corDe(o.cor), const Color(0xffffc53d), Cores.tinta]);
        },
      ),
    );
  }

  @override
  void dispose() {
    _solta?.call();
    _tira.dispose();
    _t.dispose();
    super.dispose();
  }

  // ===================================================================== tela
  Widget? _ultima;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final miudo = c.maxWidth <= 820;
      final lista = _aLista(miudo);
      _ultima = lista;
      return OverlayPortal(
        controller: _porCima,
        overlayChildBuilder: (_) => Positioned.fill(child: CamadaDoAr(key: _ar)),
        // o foco nasce na janela, para o Esc valer antes de qualquer Tab
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          includeSemantics: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 12,
                child: Padding(
                  padding: miudo ? const EdgeInsets.fromLTRB(18, 18, 8, 14) : const EdgeInsets.fromLTRB(26, 22, 14, 18),
                  child: _oMes(miudo),
                ),
              ),
              Expanded(
                flex: 10,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Color.fromRGBO(22, 24, 29, .035),
                    border: Border(left: BorderSide(color: Color.fromRGBO(22, 24, 29, .07))),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _cabeca(miudo),
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (_velha case final v?)
                                    _Apaga(key: ObjectKey(v), aoFim: () => setState(() => _velha = null), child: v),
                                  lista,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 20,
                        top: 22,
                        child: _Redondo(
                          rotulo: 'Fechar calendário',
                          icone: Icones.fechar,
                          tamanho: 19,
                          lado: 44,
                          cor: const Color(0xffffffff),
                          aceso: const Color(0xffeef0f4),
                          sombra: const [
                            BoxShadow(color: Color.fromRGBO(30, 34, 50, .12), offset: Offset(0, 2), blurRadius: 8),
                          ],
                          aoTocar: widget.aoFechar,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _oMes(bool miudo) {
    final sai = _dias(), titulo = figtree(miudo ? 20 : 24, peso: 800, espaco: -.02);
    Widget nome(DateTime m) => Text.rich(
      TextSpan(
        text: '${meses[m.month - 1][0].toUpperCase()}${meses[m.month - 1].substring(1)}',
        children: [
          TextSpan(
            text: ' ${m.year}',
            style: titulo.copyWith(
              fontWeight: FontWeight.w500,
              fontVariations: const [FontVariation('wght', 500)],
              color: Cores.apagado,
            ),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      style: titulo,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: Row(
            spacing: 4,
            children: [
              const SizedBox(width: 0),
              Expanded(
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (_mesAntes case final m?)
                      ExcludeSemantics(
                        child: Movido(
                          repinta: _t,
                          opacidade: () => 1 - _t[0],
                          transforma: (_) => Matrix4.translationValues(-_dir * 12 * _t[0], 0, 0),
                          child: nome(m),
                        ),
                      ),
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Movido(
                        repinta: _t,
                        opacidade: () => _t[1].clamp(0, 1),
                        transforma: (_) => Matrix4.translationValues(_dir * 12 * (1 - _t[1]), 0, 0),
                        child: nome(_mes),
                      ),
                    ),
                  ],
                ),
              ),
              Clicavel(
                rotulo: 'Hoje',
                escala: 1,
                aoTocar: () => setState(() {
                  _paraVoos();
                  _escolhe(null);
                  _vaiMes(loja.hoje);
                }),
                construtor: (_, c) => Container(
                  height: 36,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: miudo ? 9 : 14),
                  decoration: BoxDecoration(
                    color: Color.fromRGBO(22, 24, 29, c.apontado ? .07 : 0),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Center(widthFactor: 1, child: Text('Hoje', style: figtree(14, peso: 600))),
                ),
              ),
              _Redondo(
                rotulo: 'Mês anterior',
                icone: Icones.esquerda,
                largura: miudo ? 34 : 40,
                aoTocar: () => _anda(-1),
              ),
              _Redondo(rotulo: 'Próximo mês', icone: Icones.direita, largura: miudo ? 34 : 40, aoTocar: () => _anda(1)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final d in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      d,
                      textAlign: TextAlign.center,
                      style: figtree(13, peso: 600, cor: Cores.apagado),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ClipRect(
            clipper: const _SoDosLados(),
            clipBehavior: _folhas.length > 1 ? Clip.hardEdge : Clip.none,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                for (final f in _folhas)
                  IgnorePointer(
                    key: ObjectKey(f),
                    ignoring: f != _folhas.last,
                    child: ExcludeFocus(
                      excluding: f != _folhas.last,
                      child: ExcludeSemantics(
                        excluding: f != _folhas.last,
                        child: Movido(
                          repinta: _tira,
                          transforma: (z) => Matrix4.translationValues((f.vez - _tira.valor) * z.width, 0, 0),
                          opacidade: () => (f.vez - _tira.valor).abs() >= 1 && f != _folhas.last ? 0 : 1,
                          child: Mes(
                            key: f.chave,
                            mes: f.mes,
                            hoje: _dia(loja.hoje),
                            sai: sai,
                            escolhido: _sel,
                            aoTocar: _toca,
                            ocultos: {..._iconesFora},
                            miudo: miudo,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _cabeca(bool miudo) {
    final d = _sel, n = d == null ? _meus().length : (_dias()[d]?.length ?? 0);
    String t, s;
    if (d == null) {
      t = 'Meus lançamentos';
      s = n > 0 ? 'O que você está esperando' : 'Adicione o que você está esperando';
    } else {
      final e = porExtenso(d), q = loja.faltam(d);
      t = e[0].toUpperCase() + e.substring(1);
      s = switch (q) {
        0 => 'Hoje',
        1 => 'Amanhã',
        -1 => 'Ontem',
        > 0 => 'Daqui a $q dias',
        _ => 'Há ${-q} dias',
      };
      if (n > 0) s += ', $n lançamento${n > 1 ? 's' : ''}';
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 74),
      padding: EdgeInsets.fromLTRB(miudo ? 18 : 24, 22, 76, 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          _TextoQueTroca(t, figtree(miudo ? 17 : 20, peso: 800, espaco: -.015), titulo: true),
          _TextoQueTroca(s, figtree(14, peso: 500, cor: Cores.apagado)),
        ],
      ),
    );
  }

  Widget _aLista(bool miudo) {
    final d = _sel, meus = d == null ? _meus() : (_dias()[d] ?? const <Titulo>[]);
    final faltam = _ordem((o) => loja.vem(o) && !o.avisar && (d == null || _dia(o.prox!.data) == d));
    final itens = <Object>[
      ...meus,
      if (d != null && meus.isEmpty && faltam.isEmpty) 'vz',
      if (faltam.isNotEmpty) ...['sb', ...faltam],
    ];
    return _Lista(
      key: _chaveLista,
      itens: itens,
      dia: d,
      miudo: miudo,
      doDia: _doDia && d != null ? meus.length : 0,
      dono: this,
    );
  }
}

/// Corta só dos lados, para o monte de um dia poder passar por cima.
class _SoDosLados extends CustomClipper<Rect> {
  const _SoDosLados();
  @override
  Rect getClip(Size s) => Rect.fromLTRB(0, -14, s.width, s.height + 14);
  @override
  bool shouldReclip(_SoDosLados old) => false;
}

class _Lista extends StatefulWidget {
  const _Lista({
    super.key,
    required this.itens,
    required this.dia,
    required this.miudo,
    required this.doDia,
    required this.dono,
  });
  final List<Object> itens;
  final DateTime? dia;
  final bool miudo;

  /// Quantas linhas recebem capas que vêm do dia.
  final int doDia;
  final LancamentosState dono;
  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> with SingleTickerProviderStateMixin {
  // sobem em cadeia só na chegada
  late final _t = TransicoesCss(this, [for (var i = 0; i < 9; i++) Transicao(duracao: 240)]);
  bool _entrou = false;
  late final Map<Object, int> _ordem = {for (final (i, x) in widget.itens.indexed) _chave(x): math.min(i, 8)};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrou) return;
    _entrou = true;
    final base = widget.doDia > 0 ? 230.0 : 50.0;
    for (var i = 0; i < 9; i++) {
      _t.troca(i, 1, duracao: 240, atraso: base + math.min(i, 6) * (widget.doDia > 0 ? 30 : 14), seco: calmo(context));
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  static Object _chave(Object x) => x is Titulo ? '${x.id}${x.avisar ? '*' : ''}' : x;

  @override
  Widget build(BuildContext context) => Flip<Object>(
    itens: widget.itens,
    id: _chave,
    sobe: 6,
    cadeia: 0,
    item: (_, x) {
      final i = _ordem[_chave(x)];
      final w = x is Titulo
          ? _Linha(key: ValueKey(x.id), o: x, dono: widget.dono, comData: widget.dia == null, miudo: widget.miudo)
          : x == 'sb'
          ? Padding(
              padding: EdgeInsets.fromLTRB(10, widget.itens.first == 'sb' ? 0 : 14, 10, 4),
              child: Text(widget.dia == null ? 'Vão lançar' : 'Também sai neste dia', style: figtree(14, peso: 700)),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 120, 20, 20),
              child: Text(
                'Nenhum lançamento neste dia.',
                textAlign: TextAlign.center,
                style: figtree(15, cor: Cores.apagado),
              ),
            );
      if (i == null) return w;
      return Movido(
        repinta: _t,
        opacidade: () => _t[i].clamp(0, 1),
        transforma: (_) => _t[i] >= 1 ? null : Matrix4.translationValues(0, 8 * (1 - _t[i]), 0),
        child: w,
      );
    },
    monta: (_, l) => ListView.separated(
      padding: widget.miudo ? const EdgeInsets.fromLTRB(8, 4, 8, 10) : const EdgeInsets.fromLTRB(14, 4, 14, 14),
      itemCount: l.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (_, i) => l[i],
    ),
  );
}

class _Linha extends StatefulWidget {
  const _Linha({super.key, required this.o, required this.dono, required this.comData, required this.miudo});
  final Titulo o;
  final LancamentosState dono;
  final bool comData, miudo;
  @override
  State<_Linha> createState() => _LinhaState();
}

class _LinhaState extends State<_Linha> {
  final _partida = GlobalKey<PartidaState>();

  @override
  void initState() {
    super.initState();
    widget.dono._capas[widget.o.id] = _partida;
  }

  @override
  void dispose() {
    final c = widget.dono._capas;
    if (c[widget.o.id] == _partida) c.remove(widget.o.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, d = widget.dono, p = o.prox;
    if (p == null) return const SizedBox.shrink();
    final w = widget.miudo ? 42.0 : 50.0;
    final abre = Clicavel(
      rotulo: 'Abrir ${o.titulo}',
      raio: 18,
      escala: 1,
      aoTocar: () {
        d._paraVoos();
        d.widget.aoAbrir(o.id, _partida.currentState);
      },
      construtor: (_, c) => Container(
        padding: EdgeInsets.symmetric(horizontal: widget.miudo ? 8 : 10, vertical: widget.miudo ? 6 : 8),
        decoration: BoxDecoration(
          color: Color.fromRGBO(22, 24, 29, c.apontado ? .05 : 0),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          spacing: widget.miudo ? 10 : 14,
          children: [
            if (widget.comData)
              SizedBox(
                width: widget.miudo ? 32 : 44,
                child: Column(
                  children: [
                    Text('${p.data.day}', style: figtree(24, peso: 800, altura: 1.1, espaco: -.03)),
                    Text(d.loja.mesCurto(p.data), style: figtree(12, peso: 600, altura: 1.1, cor: Cores.apagado)),
                  ],
                ),
              ),
            SizedBox(
              width: w,
              height: w * 1.5,
              child: Opacity(
                opacity: d._capasFora.contains(o.id) ? 0 : 1,
                child: Partida(
                  key: _partida,
                  id: o.id,
                  raio: 7,
                  child: Capa(
                    o,
                    raio: 7,
                    fonte: 8,
                    sombra: const [
                      BoxShadow(color: Color.fromRGBO(20, 24, 40, .22), offset: Offset(0, 3), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.titulo, style: figtree(15, peso: 700, altura: 1.25)),
                  Text(p.texto, style: figtree(13, peso: 500, altura: 1.4, cor: Cores.apagado)),
                ],
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        abre,
        Padding(
          padding: EdgeInsets.only(right: widget.miudo ? 8 : 10),
          child: _Redondo(
            rotulo: '${o.avisar ? 'Tirar do calendário' : 'Adicionar ao calendário'}: ${o.titulo}',
            icone: o.avisar ? Icones.fechar : Icones.mais,
            tamanho: o.avisar ? 16 : 20,
            cor: o.avisar ? null : Cores.tinta,
            aceso: o.avisar ? null : const Color(0xff2a2d36),
            tinta: o.avisar ? Cores.apagado : const Color(0xffffffff),
            aoTocar: () {
              if (o.avisar) {
                d._paraVoos();
                d.loja.avisar(o.id, false);
              } else {
                d.poe(o);
              }
            },
          ),
        ),
      ],
    );
  }
}

class _Redondo extends StatelessWidget {
  const _Redondo({
    required this.rotulo,
    required this.icone,
    required this.aoTocar,
    this.lado = 40,
    this.largura,
    this.tamanho = 20,
    this.cor,
    this.aceso,
    this.tinta = Cores.tinta,
    this.sombra,
  });
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback aoTocar;
  final double lado, tamanho;
  final double? largura;
  final Color? cor, aceso;
  final Color tinta;
  final List<BoxShadow>? sombra;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    escala: .94,
    aoTocar: aoTocar,
    construtor: (_, c) => Container(
      width: largura ?? lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: c.apontado
            ? (aceso ?? const Color.fromRGBO(22, 24, 29, .07))
            : (cor ?? const Color.fromRGBO(22, 24, 29, 0)),
        boxShadow: sombra,
      ),
      child: Icone(icone, tamanho: tamanho, traco: 2, cor: tinta),
    ),
  );
}

/// Um texto que aparece em 180 ms quando muda.
class _TextoQueTroca extends StatefulWidget {
  const _TextoQueTroca(this.texto, this.estilo, {this.titulo = false});
  final String texto;
  final TextStyle estilo;
  final bool titulo;
  @override
  State<_TextoQueTroca> createState() => _TextoQueTrocaState();
}

class _TextoQueTrocaState extends State<_TextoQueTroca> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 180, valor: 1)]);
  @override
  void didUpdateWidget(_TextoQueTroca old) {
    super.didUpdateWidget(old);
    if (old.texto != widget.texto) _t.troca(0, 1, duracao: 180, de: 0, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    header: widget.titulo,
    child: Movido(
      repinta: _t,
      opacidade: () => _t[0].clamp(0, 1),
      child: Text(widget.texto, maxLines: widget.titulo ? 2 : 1, style: widget.estilo),
    ),
  );
}

/// O que ficou para trás: apaga em 110 ms sem receber toque.
class _Apaga extends StatefulWidget {
  const _Apaga({super.key, required this.child, required this.aoFim});
  final Widget child;
  final VoidCallback aoFim;
  @override
  State<_Apaga> createState() => _ApagaState();
}

class _ApagaState extends State<_Apaga> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 110, curva: curvaEase),
  ], aoParar: () => mounted ? widget.aoFim() : null);
  @override
  void initState() {
    super.initState();
    _t.vai(0, 1);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: ExcludeFocus(
        child: Movido(repinta: _t, opacidade: () => 1 - _t[0], child: widget.child),
      ),
    ),
  );
}
