import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../palco.dart';
import '../pele.dart';
import 'botoes.dart';
import 'embaco.dart';

/// Uma linha das novidades: episódio que saiu ou data que vem.
class Noticia {
  const Noticia(this.id, this.texto, this.dias, {this.data});
  final String id;
  final String texto;
  final int dias;

  /// Nulo: já saiu, é novo.
  final DateTime? data;

  static List<Noticia> da(LojaEntretenimento loja, List<TipoObra> tipos, int maximo) {
    final l = <Noticia>[], tem = <String>{};
    for (final o in loja.lista(tipos, const [Estado.andamento])) {
      final x = o.seguinte;
      if (x == null || o.temps[x.t - 1].saiu == null) continue;
      l.add(Noticia(o.id, 'Saiu o episódio ${x.e}', 0));
      tem.add(o.id);
    }
    for (final o in loja.lista(tipos)) {
      final p = o.prox;
      if (p == null || o.estado == Estado.fora || tem.contains(o.id)) continue;
      if (o.estado == Estado.sugestao && p.texto != 'Estreia') continue;
      final f = loja.faltam(p.data);
      if (f >= 0 && f <= 75) l.add(Noticia(o.id, p.texto, f, data: p.data));
    }
    // ordem estável, como a do design
    final i = {for (final (k, n) in l.indexed) n: k};
    l.sort((a, b) => a.dias != b.dias ? a.dias - b.dias : i[a]! - i[b]!);
    return l.take(maximo).toList();
  }

  String frase(Titulo o) {
    final p = o.onde.firstOrNull;
    final onde = p == null || p == 'Cinema'
        ? ''
        : '${const ['Netflix', 'Crunchyroll', 'Max'].contains(p) ? ' na ' : ' no '}$p';
    if (data == null) return '$texto$onde';
    final quando = switch (dias) { 0 => 'hoje', 1 => 'amanhã', _ => 'em $dias dias' };
    return texto == 'Estreia' ? 'Estreia $quando$onde' : '$texto, $quando';
  }
}

/// A câmera de um slide: lugar (0 no meio, ±100 fora), imagem e texto. Cada um
/// segue de onde está quando o destino muda.
class _Slide {
  final m = Mola([0], rigidez: const Rigidez(150, 24), eps: .05);
  final op = Mola([100], rigidez: Molas.lista);
  final tx = Mola([100], rigidez: Molas.pilula);

  void poe(double x, double o, double t) {
    for (final (q, v) in [(m, x), (op, o), (tx, t)]) {
      q.para();
      q.x[0] = q.visto[0] = v;
      q.v[0] = 0;
      q.alvo = [v];
    }
  }

  void dispose() {
    m.dispose();
    op.dispose();
    tx.dispose();
  }
}

/// A faixa de cima: o que saiu e o que vem, uma obra por vez.
class Novidades extends StatefulWidget {
  const Novidades({super.key, required this.tipos, required this.area, required this.rolagem});
  final List<TipoObra> tipos;

  /// Tamanho do painel inteiro.
  final Size area;
  final ScrollController rolagem;

  static double alturaPara(Size area) => (area.height * .53).clamp(350, 660).roundToDouble();

  @override
  State<Novidades> createState() => NovidadesState();
}

class NovidadesState extends State<Novidades> with TickerProviderStateMixin {
  static const _dura = 9000, _tique = 50;
  final _slides = <String, _Slide>{};
  var _pilha = <String>[];
  List<Noticia> _n = const [];
  String? _atual;

  final _mx = MolaSolta(60, 15), _my = MolaSolta(60, 15);
  final _paralaxe = ValueNotifier<int>(0);
  late final Ticker _anda = createTicker(_passo);
  Duration _antes = Duration.zero;

  final _conta = ValueNotifier<double>(0);
  late final _escoa = TransicoesCss(this, [Transicao(duracao: 340, curva: const Cubic(.4, 0, .2, 1), valor: 1)]);
  String? _deQuem;
  double _quanto = 0;
  bool _praTras = false;
  Timer? _relogio;
  bool _dentro = false, _foco = false;
  LojaEntretenimento? _loja;

  double get _nh => Novidades.alturaPara(widget.area);
  double get _fh => widget.area.height < 700 ? 74 : 88;
  int get _maximo => widget.area.width > 1400 ? 5 : widget.area.width < 820 ? 3 : 4;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = Palco.de(context).loja;
    if (l != _loja) {
      _loja?.removeListener(_refaz);
      _loja = l..addListener(_refaz);
      _refaz();
    }
    if (!TickerMode.valuesOf(context).enabled) _dentro = false;
    _pausa();
  }

  @override
  void initState() {
    super.initState();
    widget.rolagem.addListener(_pausa);
  }

  @override
  void didUpdateWidget(Novidades oldWidget) {
    super.didUpdateWidget(oldWidget);
    _refaz();
  }

  void _refaz() {
    final antes = _n, pos = antes.indexWhere((n) => n.id == _atual);
    _n = Noticia.da(_loja!, widget.tipos, _maximo);
    if (_n.isEmpty) {
      _atual = null;
      _pilha = [];
    } else if (!_n.any((n) => n.id == _atual)) {
      _mostra(_n[pos < 0 ? 0 : math.min(pos, _n.length - 1)].id, antes.isEmpty ? 0 : 1);
    }
    if (mounted) setState(() {});
    _pausa();
  }

  // ---- contagem: só anda à vista, sem ponteiro nem foco em cima
  bool get _corre =>
      _n.length > 1 &&
      !_dentro &&
      !_foco &&
      TickerMode.valuesOf(context).enabled &&
      !calmo(context) &&
      (!widget.rolagem.hasClients || widget.rolagem.offset < _nh * .75);

  void _pausa() {
    if (!mounted) return;
    if (!_corre) {
      _relogio?.cancel();
      _relogio = null;
    } else {
      _relogio ??= Timer.periodic(const Duration(milliseconds: _tique), (_) {
        final v = _conta.value + _tique / _dura;
        if (v < 1) {
          _conta.value = v;
        } else {
          _conta.value = 1;
          final i = _n.indexWhere((n) => n.id == _atual);
          _mostra(_n[(i + 1) % _n.length].id, 1);
        }
      });
    }
  }

  void _passo(Duration t) {
    final ms = math.min(48.0, (t - _antes).inMicroseconds / 1000);
    _antes = t;
    final a = _mx.passo(ms), b = _my.passo(ms);
    _paralaxe.value++;
    if (!a && !b) _anda.stop();
  }

  void _olha(double x, double y) {
    if (calmo(context)) return;
    _mx.alvo = x;
    _my.alvo = y;
    if (!_anda.isActive) {
      _antes = Duration.zero;
      _anda.start();
    }
  }

  /// O slide novo cobre o antigo, e os dois andam para o mesmo lado.
  void _mostra(String id, int dir) {
    final velho = _atual;
    if (id == velho) return;
    final seco = calmo(context) || dir == 0, d = dir == 0 ? 1 : dir;
    final s = _slides[id] ??= _Slide(), sozinho = velho == null;
    if (!_pilha.contains(id)) {
      _pilha = [..._pilha, id];
      s.poe(seco ? 0 : (sozinho ? d * 45 : d * 100), seco || sozinho ? 100 : 0, seco ? 100 : 0);
    }
    final meu = _pilha.indexOf(id);
    for (final (k, x) in _pilha.indexed) {
      if (x == id || seco) continue;
      final e = _slides[x]!;
      e.m.vai([-d * 100]);
      e.tx.vai([0], rigidez: Molas.toque);
      if (k > meu) e.op.vai([0]);
    }
    void limpa() {
      if (mounted && _atual == id) setState(() => _pilha = [id]);
    }

    _deQuem = velho;
    _quanto = _conta.value;
    _praTras = dir < 0;
    _conta.value = 0;
    if (velho != null && !seco) {
      _escoa.troca(0, 1, duracao: 340, curva: const Cubic(.4, 0, .2, 1), de: 0);
    }
    setState(() => _atual = id);
    if (seco) {
      s.poe(0, 100, 100);
      scheduleMicrotask(limpa);
    } else {
      s.m.vai([0]);
      s.tx.vai([100], rigidez: Molas.pilula, espera: s.tx.x[0] > 1 ? 0 : 90);
      s.op.vai([100]).then((b) => b ? limpa() : null);
    }
  }

  void _toca(String id) {
    int ix(String? x) => _n.indexWhere((n) => n.id == x);
    _mostra(id, ix(id) < ix(_atual) ? -1 : 1);
  }

  /// A página acabou de aparecer: o slide chega de lado.
  void entra() {
    final a = _atual;
    if (a == null || calmo(context)) return;
    _slides[a]!
      ..poe(45, 100, 0)
      ..m.vai([0])
      ..tx.vai([100], espera: 90);
  }

  @override
  void dispose() {
    _relogio?.cancel();
    widget.rolagem.removeListener(_pausa);
    _loja?.removeListener(_refaz);
    for (final s in _slides.values) {
      s.dispose();
    }
    _anda.dispose();
    _escoa.dispose();
    _conta.dispose();
    _paralaxe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_n.isEmpty) return const SizedBox.shrink();
    final loja = _loja!, lg = widget.area.width, nh = _nh, fh = _fh;
    final w = math.max(lg * 1.05, nh * 1.05 * 16 / 9), h = w * 9 / 16;
    final x0 = lg - w + (w - lg) * .4, y0 = -(h - nh) * .35;
    final pilha = [for (final id in _pilha) if (loja.get(id) != null) id];
    Noticia? de(String id) => _n.where((n) => n.id == id).firstOrNull;
    final tom = tomDe(loja.get(_atual!)!);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Novidades',
      child: MouseRegion(
        onEnter: (_) {
          _dentro = true;
          _pausa();
        },
        onHover: (e) => _olha(e.localPosition.dx / lg * 2 - 1, e.localPosition.dy / nh * 2 - 1),
        onExit: (_) {
          _dentro = false;
          _olha(0, 0);
          _pausa();
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (v) {
            _foco = v;
            _pausa();
          },
          child: ClipRect(
            child: SizedBox(
              height: nh,
              child: ColoredBox(
                color: const Color(0xff14151c),
                child: Stack(
                  children: [
                    for (final id in pilha)
                      Positioned.fill(
                        key: ValueKey('i$id'),
                        child: ExcludeSemantics(child: _imagem(id, w, h, x0, y0)),
                      ),
                    for (final id in pilha)
                      Positioned(
                        key: ValueKey('t$id'),
                        left: 28,
                        bottom: fh + (nh < 390 ? 14 : 24),
                        width: math.min(560, lg * .58),
                        child: _texto(id, de(id), lg, nh, id == _atual),
                      ),
                    Positioned(left: 0, right: 0, bottom: 0, height: fh, child: _faixa(tom, pilha, w, h, x0, y0)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _imagem(String id, double w, double h, double x0, double y0, {bool embacada = false}) {
    final s = _slides[id]!, o = _loja!.get(id)!;
    final tom = embacada ? saturada(tomDe(o)) : tomDe(o);
    return Movido(
      repinta: s.op,
      opacidade: () => (s.op.valor / 100).clamp(0, 1),
      child: Stack(
        children: [
          Positioned.fill(
            child: Movido(
              repinta: Listenable.merge([s.m, _paralaxe, widget.rolagem]),
              transforma: (z) {
                final r = widget.rolagem;
                final y = calmo(context) || !r.hasClients ? 0.0 : r.offset.clamp(0, _nh + 40);
                return Matrix4.translationValues(
                  s.m.valor / 100 * .04 * z.width + x0 - 7 * _mx.x,
                  y0 - 4 * _my.x + y * .34,
                  0,
                );
              },
              child: RepaintBoundary(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: w,
                  maxWidth: w,
                  minHeight: h,
                  maxHeight: h,
                  child: embacada ? CenaEmbacada(o, Size(w, h)) : Cena(o),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tom, tom.withValues(alpha: .82), tom.withValues(alpha: .3), tom.withValues(alpha: 0)],
                  stops: const [0, .26, .52, .72],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _texto(String id, Noticia? n, double lg, double nh, bool vale) {
    final s = _slides[id]!, o = _loja!.get(id)!;
    final fs = math.min(lg * .066, nh * (o.titulo.length > 15 ? .136 : .158)).clamp(38.0, 104.0).roundToDouble();
    const branco = Color(0xffffffff);
    return IgnorePointer(
      ignoring: !vale,
      child: ExcludeFocus(
        excluding: !vale,
        child: ExcludeSemantics(
          excluding: !vale,
          child: Movido(
            repinta: Listenable.merge([s.tx, s.m, _paralaxe]),
            opacidade: () => (s.tx.valor / 100).clamp(0, 1),
            transforma: (_) => Matrix4.translationValues(-12 * _mx.x + s.m.valor / 100 * lg * .03, 0, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (n != null)
                  Text(n.frase(o), style: figtree(16, peso: 600, altura: 1.3, cor: branco)),
                Padding(
                  padding: const EdgeInsets.only(top: 5, bottom: 13),
                  child: Transform.translate(
                    offset: const Offset(-3, 0),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: (lg * .5).roundToDouble()),
                      child: Semantics(
                        header: true,
                        child: TextoEquilibrado(
                          o.titulo,
                          figtree(fs, peso: 800, altura: .98, espaco: -.035, cor: branco),
                          linhas: 3,
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (o.media case final m? when m > 0) ...[
                      const Icone(Icones.estrela, tamanho: 14, cor: Color(0xfff4c75a), cor2: Color(0xfff4c75a)),
                      const SizedBox(width: 6),
                      Text(virgula(m), style: figtree(14, peso: 700, cor: const Color.fromRGBO(255, 255, 255, .86))),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        dadosDe(o),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figtree(14, peso: 500, cor: const Color.fromRGBO(255, 255, 255, .86)),
                      ),
                    ),
                  ],
                ),
                if (nh >= 390 && o.sinopse.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Text(
                        o.sinopse,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: figtree(15, altura: 1.45, cor: const Color.fromRGBO(255, 255, 255, .88)),
                      ),
                    ),
                  ),
                Padding(padding: const EdgeInsets.only(top: 16), child: _acoes(o)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _acoes(Titulo o) {
    final loja = _loja!, palco = Palco.de(context);
    final x = o.serial && o.estado == Estado.andamento ? o.seguinte : null;
    final fila = o.estado == Estado.fila;
    final lista = <(String, Widget)>[
      if (x != null)
        ('a', BotaoTe(rotulo: 'Vi o ep. ${x.e}', texto: 'Vi o ep. ${x.e}', icone: Icones.certo, aoTocar: () => loja.avanca(o.id)))
      else
        (
          'a',
          BotaoTe(
            rotulo: o.avisar ? 'No calendário' : 'Adicionar ao calendário',
            texto: o.avisar ? 'No calendário' : 'Adicionar ao calendário',
            icone: o.avisar ? Icones.certo : Icones.calendario,
            tom: o.avisar ? TomBotao.vidro : TomBotao.claro,
            aoTocar: () => o.avisar ? loja.avisar(o.id, false) : palco.lancamentos(id: o.id),
          ),
        ),
      if (fila || o.estado == Estado.sugestao)
        (
          'b',
          BotaoTe(
            rotulo: fila ? 'Na fila' : 'Quero ver',
            texto: fila ? 'Na fila' : 'Quero ver',
            icone: fila ? Icones.certo : Icones.marca,
            tom: TomBotao.vidro,
            aoTocar: () => loja.estado(o.id, fila ? Estado.sugestao : Estado.fila),
          ),
        ),
      (
        'c',
        BotaoTe(
          rotulo: 'Ficha de ${o.titulo}',
          icone: Icones.reticencias,
          tom: TomBotao.vidro,
          aoTocar: () => palco.abre(o.id),
        ),
      ),
    ];
    return Flip<(String, Widget)>(
      itens: lista,
      id: (q) => q.$1,
      item: (_, q) => q.$2,
      entra: false,
      versao: '${o.estado}${o.avisar}',
      monta: (_, filhos) => Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: filhos),
    );
  }

  /// A faixa cobre a cena com a mesma cena embaçada, que anda junto.
  Widget _faixa(Color tom, List<String> pilha, double w, double h, double x0, double y0) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xff14151c)),
        for (final id in pilha)
          Positioned(
            key: ValueKey('e$id'),
            left: 0,
            right: 0,
            bottom: 0,
            height: _nh,
            child: ExcludeSemantics(child: _imagem(id, w, h, x0, y0, embacada: true)),
          ),
        AnimatedContainer(
          duration: Duration(milliseconds: calmo(context) ? 0 : 500),
          color: tom.withValues(alpha: .58),
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Flip<Noticia>(
            itens: _n,
            id: (n) => n.id,
            sobe: 0,
            cadeia: 0,
            item: (_, n) => _Aba(
              noticia: n,
              obra: _loja!.get(n.id)!,
              loja: _loja!,
              ligada: n.id == _atual,
              conta: _conta,
              cheia: _n.length < 2 || calmo(context),
              escoa: _escoa,
              resto: () => n.id == _deQuem && n.id != _atual ? (_quanto, _praTras) : (0, false),
              aoTocar: () => _toca(n.id),
            ),
            monta: (_, filhos) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [for (final f in filhos) Expanded(child: f)],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Aba extends StatefulWidget {
  const _Aba({
    required this.noticia,
    required this.obra,
    required this.loja,
    required this.ligada,
    required this.conta,
    required this.cheia,
    required this.escoa,
    required this.resto,
    required this.aoTocar,
  });
  final Noticia noticia;
  final Titulo obra;
  final LojaEntretenimento loja;
  final bool ligada;
  final ValueNotifier<double> conta;
  final bool cheia;
  final TransicoesCss escoa;
  final (double, bool) Function() resto;
  final VoidCallback aoTocar;

  @override
  State<_Aba> createState() => _AbaState();
}

class _AbaState extends State<_Aba> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 300, valor: widget.ligada ? 1 : 0)]);

  @override
  void didUpdateWidget(_Aba old) {
    super.didUpdateWidget(old);
    _t.vai(0, widget.ligada ? 1 : 0, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.noticia, d = n.data;
    return Clicavel(
      rotulo: '${widget.obra.titulo}, ${n.texto}${d == null ? '' : ', ${widget.loja.quando(d)}'}',
      escolhido: widget.ligada,
      escala: 1,
      raio: 6,
      aoTocar: widget.aoTocar,
      construtor: (context, c) {
        final cor = Color.fromRGBO(255, 255, 255, widget.ligada || c.apontado ? 1 : .8);
        final t2 = cor.withValues(alpha: cor.a * .86);
        return CustomPaint(
          painter: _Linhas(widget, _t),
          child: Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Row(
              spacing: 14,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 38),
                  child: d == null
                      ? Text('Novo', style: figtree(17, peso: 800, altura: 1, espaco: -.01, cor: cor))
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text('${d.day}', style: figtree(27, peso: 800, altura: 1, espaco: -.03, cor: cor, numerosIguais: true)),
                            Text(
                              widget.loja.mesCurto(d),
                              style: figtree(13, peso: 600, altura: 1, cor: cor.withValues(alpha: cor.a * .85)),
                            ),
                          ],
                        ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.obra.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 700, altura: 1.3, cor: cor)),
                      Text(n.texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(14, altura: 1.3, cor: t2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Linhas extends CustomPainter {
  _Linhas(this.w, this.t) : super(repaint: Listenable.merge([t, w.conta, w.escoa]));
  final _Aba w;
  final TransicoesCss t;

  @override
  void paint(Canvas canvas, Size s) {
    final b = Paint()..color = const Color(0xffffffff);
    void faixa(double x, double l) => canvas.drawRect(Rect.fromLTWH(x, 0, l, 2), b);
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 2), Paint()..color = const Color.fromRGBO(255, 255, 255, .22));
    faixa(0, 22 * t[0]);
    if (w.ligada) faixa(0, s.width * (w.cheia ? 1 : w.conta.value));
    final (q, tras) = w.resto();
    final e = w.escoa[0];
    if (q <= .004 || e >= 1) return;
    // o recorte é da caixa inteira: a linha escoa para o lado da próxima
    final fim = s.width * q;
    tras ? faixa(0, math.min(fim, s.width * (1 - e))) : faixa(s.width * e, math.max(0, fim - s.width * e));
  }

  @override
  bool shouldRepaint(_Linhas old) => old.w != w;
}
