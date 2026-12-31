import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'barra.dart';
import 'cores.dart';
import 'livro.dart';
import 'luz.dart';
import 'partes.dart';
import 'pecas.dart';
import 'viagem.dart';

/// O que a página pede a quem a abriu.
abstract interface class DonoDaPagina {
  LojaEntretenimento get loja;
  void fecha();
  void vizinha(int d);
  void abreParecida(String id, GlobalKey capa);

  /// Nulo: esta ficha não mexe com o calendário.
  void Function(String id, Rect? capa)? get agenda;

  /// A ficha de quem ainda não está na coleção: só oferece adicionar.
  void Function(Titulo o, Rect capa)? get adiciona;
  void Function(String id)? get edita;
  void Function(String id)? get remove;

  /// Direita e alto dos botões do topo, para caber ao lado de outros.
  (double, double) get folga;
}

/// A ficha de uma obra. Filmes e séries mostram a cena no alto; livros, o
/// livro de pé ao lado.
class PaginaFicha extends StatefulWidget {
  const PaginaFicha({super.key, required this.id, required this.dono, this.vemDe = 0, this.fila, this.vizinhos});
  final String id;
  final DonoDaPagina dono;

  /// Entrou pelo lado: -1 ou 1. 0 é pela viagem.
  final int vemDe;

  /// Quantos lugares esta obra está do centro, enquanto a fila anda.
  final ({Listenable muda, double Function() d})? fila;

  /// As outras obras que ainda passam, e a distância de cada uma.
  final List<({Titulo o, double Function() d})> Function()? vizinhos;

  @override
  State<PaginaFicha> createState() => PaginaFichaState();
}

class PaginaFichaState extends State<PaginaFicha> with TickerProviderStateMixin {
  late final Viagem viagem = Viagem(this);
  late final GiroLivro giro = GiroLivro(this);
  final capa = GlobalKey(), _cena = GlobalKey(), titulo = GlobalKey(), _estrelas = GlobalKey<EstrelasState>();
  final _rolagem = ScrollController();

  static const _itens = 10;
  // opacidade e subida de cada texto; por fim o chão e o pôster que sobe
  late final _t = TransicoesCss(this, [
    for (var i = 0; i < _itens * 2; i++) Transicao(duracao: 300),
    Transicao(duracao: 240, valor: widget.vemDe == 0 ? 1 : 0),
    Transicao(duracao: 520, valor: 1),
  ]);
  bool _comTextos = false, saindo = false, coberta = false;
  double _dx = 0;

  late final Titulo o = widget.dono.loja.get(widget.id)!;
  late final TintaFicha tinta = TintaFicha(o);
  late final List<(Titulo, String)> _parecidos = _acha();
  VoidCallback? _solta;

  // o que está sendo mostrado enquanto se mexe, antes de gravar
  int? _previa;
  late int _temporada = o.serial ? (o.seguinte?.t ?? o.t) : 1;
  late int? _volume = o.vols == null ? null : o.v;
  Timer? _trocaTemp, _tDesfaz;
  Foto? _desfaz;
  int _vez = 0;

  LojaEntretenimento get loja => widget.dono.loja;
  bool get ver => !o.leitura;
  bool get naoSaiu => o.serial && o.temps.first.lancados == 0 && o.temps.first.eps > 0;

  @override
  void initState() {
    super.initState();
    _solta = loja.ouve(_mudou);
    viagem.addListener(_vigia);
    if (widget.vemDe != 0) {
      viagem.u = 1;
      _dx = widget.vemDe * 18;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _t.troca(_itens * 2, 1, duracao: 240, curva: const Cubic(.37, 0, .63, 1), seco: calmo(context));
        textos(true, atraso: widget.vemDe < 0 ? 110 : 80, passo: 14, ms: 200, msSobe: 320);
      });
    }
  }

  void _vigia() {
    if (viagem.coberta && !_comTextos && !saindo) textos(true, atraso: 0);
  }

  /// Os textos entram em cadeia; saem juntos e depressa.
  void textos(bool entra, {double atraso = 0, double passo = 34, double ms = 300, double msSobe = 460}) {
    if (_comTextos == entra) return;
    _comTextos = entra;
    final s = calmo(context);
    for (var i = 0; i < _itens; i++) {
      final a = entra && !s ? atraso + i * passo : 0.0;
      _t
        ..troca(i, entra ? 1 : 0, duracao: entra ? ms : 130, atraso: a, seco: s)
        ..troca(
          _itens + i,
          entra ? 1 : 0,
          duracao: entra ? msSobe : 130,
          atraso: a,
          curva: const Cubic(.2, .9, .25, 1),
          seco: s,
        );
    }
  }

  /// O pôster sobe por conta própria quando quem viaja é a cena.
  void sobePoster() => _t.troca(
    _itens * 2 + 1,
    1,
    duracao: 520,
    atraso: 30,
    curva: const Cubic(.2, .9, .25, 1),
    de: 0,
    seco: calmo(context),
  );

  void _mudou(String id, Que que) {
    if (id != widget.id || !mounted || loja.get(id) == null) return;
    if (que == Que.fim && o.nota == 0) _estrelas.currentState?.comemora();
    if (o.serial && que != Que.nota && que != Que.aviso) _segueTemporada();
    if (o.vols != null && _volume != o.v) {
      calmo(context) || viagem.voa ? _volume = o.v : giro.vira(() => mounted ? setState(() => _volume = o.v) : null);
    }
    setState(() {});
  }

  void _segueTemporada() {
    _trocaTemp?.cancel();
    final x = o.seguinte;
    if (o.t != _temporada && x?.t != _temporada) _temporada = o.t;
    if (x != null && x.t != _temporada) {
      _trocaTemp = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _temporada = x.t);
      });
    }
  }

  // ---- mudar e desfazer
  void _muda(VoidCallback f) {
    final antes = o.foto;
    _previa = null;
    f();
    _tDesfaz?.cancel();
    _tDesfaz = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _desfaz = null);
    });
    setState(() {
      _desfaz = antes;
      _vez++;
    });
  }

  void desfaz() {
    final f = _desfaz;
    if (f == null) return;
    _tDesfaz?.cancel();
    setState(() => _desfaz = null);
    loja.restaura(o.id, f);
  }

  Rect? lugar(GlobalKey k) => retanguloGlobal(k.currentContext);
  Rect? lugarDa({required bool larga}) => lugar(larga ? _cena : capa);

  @override
  void dispose() {
    _solta?.call();
    _trocaTemp?.cancel();
    _tDesfaz?.cancel();
    viagem.dispose();
    giro.dispose();
    _t.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  List<(Titulo, String)> _acha() {
    final l = <(Titulo, List<String>)>[];
    String raiz(String s) => s.split(' ').first;
    for (final x in loja.obras) {
      if (x.id == o.id || x.estado == Estado.fora) continue;
      final g = <String>[
        for (final k in x.genero)
          if (o.genero.contains(k)) k else if (o.genero.any((j) => raiz(j) == raiz(k))) raiz(k),
      ];
      if (g.isNotEmpty) l.add((x, g));
    }
    final ordem = {for (final (i, x) in l.indexed) x: i};
    int peso(bool b) => b ? 1 : 0;
    double nota(Titulo t) => (t.media ?? 0) > 0 ? t.media! : t.nota.toDouble();
    l.sort((a, b) {
      final (x, y) = (a.$1, b.$1);
      for (final d in [
        peso(y.leitura == o.leitura) - peso(x.leitura == o.leitura),
        b.$2.length - a.$2.length,
        peso(y.tipo == o.tipo) - peso(x.tipo == o.tipo),
        nota(y).compareTo(nota(x)),
      ]) {
        if (d != 0) return d;
      }
      return ordem[a]! - ordem[b]!;
    });
    return [for (final (x, g) in l.take(4)) (x, g.join(', '))];
  }

  // =============================================================== desenho
  Widget _txt(int i, Widget child) => Movido(
    repinta: _t,
    opacidade: () => _t[i].clamp(0, 1),
    transforma: (_) {
      final k = 1 - _t[_itens + i];
      if (k == 0) return null;
      return _dx != 0 && !saindo ? Matrix4.translationValues(_dx * k, 0, 0) : Matrix4.translationValues(0, 10 * k, 0);
    },
    child: child,
  );

  double get _d => widget.fila?.d() ?? 0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final s = c.biggest;
      final anda = Listenable.merge([viagem, _t, ?widget.fila?.muda]);
      return Movido(
        repinta: viagem,
        opacidade: () => viagem.opacidadeSolta.clamp(0, 1),
        transforma: (z) => viagem.escalaSolta == 1
            ? null
            : matrizCss(sx: viagem.escalaSolta, centro: z.center(Offset.zero)),
        child: Listener(
          onPointerHover: o.leitura && !calmo(context)
              ? (e) => e.kind == PointerDeviceKind.touch || viagem.voa
                    ? null
                    : giro.olha(Offset(e.localPosition.dx / s.width, e.localPosition.dy / s.height))
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // o chão: a cor da obra e a luz dela
              Movido(
                repinta: anda,
                recorte: viagem.janela,
                opacidade: () => (viagem.opacidadeDoChao * _t[_itens * 2]).clamp(0, 1),
                child: ColoredBox(
                  color: tinta.base,
                  child: RepaintBoundary(child: LuzDaObra(obra: o, clara: !ver)),
                ),
              ),
              if (ver) _aCena(s, anda),
              if (o.leitura && widget.vizinhos != null) ..._livrosQuePassam(),
              Positioned.fill(child: _conteudo(s)),
              Positioned(left: 24, right: widget.dono.folga.$1, top: widget.dono.folga.$2, child: _topo()),
              if (ver) _tituloDoCartao(),
            ],
          ),
        ),
      );
    },
  );

  Widget _aCena(Size s, Listenable anda) {
    final h = math.max(s.width * 9 / 16, s.height * .66);
    double u() => viagem.u.clamp(0, 1);
    return Positioned(
      left: 0,
      top: 0,
      width: s.width,
      height: h,
      child: SizedBox.expand(
        key: _cena,
        child: Movido(
          repinta: anda,
          recorte: (z) => viagem.larga ? null : viagem.janela(z),
          opacidade: () => (viagem.opacidadeDoChao * _t[_itens * 2]).clamp(0, 1),
          child: Movido(
            repinta: anda,
            transforma: (z) {
              if (viagem.larga) return viagem.peca(z);
              final d = _d.clamp(-1.0, 1.0);
              return d == 0 ? null : matrizCss(dx: d * 28, sx: 1 + d.abs() * 60 / z.width);
            },
            recorte: (z) => viagem.larga && viagem.de != null ? viagem.recortePeca(z, 0) : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Movido(
                  repinta: viagem,
                  recorte: (z) => RRect.fromRectAndRadius(Offset.zero & z, Radius.zero),
                  transforma: (z) {
                    final q = viagem.de;
                    if (q == null) return null;
                    if (!viagem.larga) return matrizCss(sx: misto(1.14, 1, u()), centro: z.center(Offset.zero));
                    final w = misto(q.width, z.width, u()) / z.width, a = misto(q.height, z.height, u()) / z.height;
                    final m = math.max(w, a);
                    return matrizCss(sx: m / w, sy: m / a, centro: z.center(Offset.zero));
                  },
                  child: RepaintBoundary(child: Cena(o)),
                ),
                Movido(
                  repinta: viagem,
                  opacidade: () => viagem.larga ? u() : 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [tinta.base.withValues(alpha: .62), tinta.base.withValues(alpha: .3), tinta.base.withValues(alpha: 0)],
                        stops: const [0, .42, .74],
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [for (final a in const [0.0, .42, .8, .93, 1.0]) tinta.base.withValues(alpha: a)],
                          stops: const [.22, .42, .63, .84, .99],
                        ),
                      ),
                    ),
                  ),
                ),
                // o véu do cartão, que se apaga
                Movido(
                  repinta: viagem,
                  opacidade: () => viagem.larga ? viagem.resto : 0,
                  child: CustomPaint(painter: _VeuDoCartao(corDe(o.tom ?? o.cor))),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- o título sai do cartão e vira o cabeçalho, no mesmo progresso da imagem
  ({Rect lugar, double fonte})? _deTitulo;
  Offset _casaTitulo = Offset.zero;
  double _fonteTitulo = 60;
  void levaTitulo(({Rect lugar, double fonte})? de) {
    _deTitulo = de;
    final l = lugar(titulo), eu = retanguloGlobal(context);
    if (l != null && eu != null) _casaTitulo = l.bottomLeft - eu.topLeft;
  }

  bool get _levando => _deTitulo != null && viagem.larga && viagem.de != null;

  Matrix4? _transformaTitulo(Size z) {
    if (!_levando) return null;
    final q = _deTitulo!, u = viagem.titulo, f = misto(q.fonte, _fonteTitulo, u) / _fonteTitulo;
    final p = Offset.lerp(q.lugar.bottomLeft, _casaTitulo, u)! - _casaTitulo;
    return Matrix4.translationValues(p.dx, p.dy + z.height * (1 - f), 0)..scaleByDouble(f, f, 1, 1);
  }

  // quando o cartão quebra o título de outro jeito, o texto dele se desfaz no caminho
  Widget _tituloDoCartao() => Positioned(
    left: 0,
    top: 0,
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: ListenableBuilder(
          listenable: _temTitulo,
          builder: (context, _) {
            final q = _deTitulo;
            if (q == null) return const SizedBox.shrink();
            return Movido(
              repinta: viagem,
              opacidade: () => _levando ? 1 - (viagem.titulo / .34).clamp(0, 1) : 0,
              transforma: (z) {
                final u = viagem.titulo, f = misto(q.fonte, _fonteTitulo, u) / q.fonte;
                final p = Offset.lerp(q.lugar.bottomLeft, _casaTitulo, u)!;
                return Matrix4.translationValues(p.dx, p.dy - z.height * f, 0)..scaleByDouble(f, f, 1, 1);
              },
              child: SizedBox(
                width: q.lugar.width + 2,
                child: Text(o.titulo, style: figtree(q.fonte, peso: 800, altura: 1.04, espaco: -.025, cor: tinta.texto)),
              ),
            );
          },
        ),
      ),
    ),
  );
  late final _temTitulo = viagem;

  // ---- passar para o vizinho: os livros andam lado a lado
  List<Widget> _livrosQuePassam() => [
    for (final v in widget.vizinhos!())
      ListenableBuilder(
        listenable: widget.fila!.muda,
        builder: (context, _) {
          final l = lugar(capa), eu = retanguloGlobal(this.context);
          if (l == null || eu == null) return const SizedBox.shrink();
          return Positioned.fromRect(
            rect: l.shift(-eu.topLeft),
            child: IgnorePointer(child: ExcludeSemantics(child: _livroQueAnda(v.o, v.o.vols == null ? null : v.o.v, v.d))),
          );
        },
      ),
  ];

  Widget _livroQueAnda(Titulo x, int? volume, double Function() d) => Movido(
    repinta: widget.fila!.muda,
    transforma: (z) => Matrix4.translationValues(d() * 1.18 * z.width, 0, 0),
    opacidade: () {
      double macio(double x) {
        final k = x.clamp(0.0, 1.0);
        return k * k * (3 - 2 * k);
      }

      final v = d();
      return (v < 0 ? 1 - macio((-v - .65) / .35) : 1 - macio((v - .22) / .38)).clamp(0, 1);
    },
    child: Livro3D(obra: x, volume: volume, giro: giro, uu: () => 1, muda: widget.fila!.muda, pct: x.pct),
  );

  /// A capa parada no lugar dela, ou a caminho.
  Widget peca({bool solta = false}) {
    if (!solta && viagem.sopro && viagem.de != null) return const SizedBox.expand();
    if (o.leitura) {
      final uu = widget.fila?.muda;
      return Movido(
        repinta: Listenable.merge([viagem, ?uu]),
        transforma: (z) => viagem.peca(z),
        recorte: (z) => viagem.de != null && viagem.corte != null ? viagem.recortePeca(z, 3) : null,
        child: uu == null
            ? Livro3D(
                obra: o,
                volume: _volume,
                giro: giro,
                uu: () => viagem.de == null ? 1 : viagem.u * viagem.u,
                muda: viagem,
                pct: _pctDoLivro,
              )
            : _livroQueAnda(o, _volume, () => _d),
      );
    }
    double u() => viagem.de == null || viagem.larga ? 1 : viagem.u.clamp(0, 1);
    return Movido(
      repinta: Listenable.merge([viagem, _t]),
      opacidade: () => viagem.larga && viagem.de != null && saindo ? 0 : _t[_itens * 2 + 1].clamp(0, 1),
      transforma: (z) {
        if (!viagem.larga && viagem.de != null) return viagem.peca(z);
        final k = 1 - _t[_itens * 2 + 1];
        return k == 0 ? null : matrizCss(dy: 34 * k, sx: 1 - .05 * k, centro: Offset(z.width / 2, z.height));
      },
      child: CustomPaint(
        painter: _SombraPoster(viagem, u),
        child: Movido(
          repinta: viagem,
          recorte: (z) => viagem.larga ? RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(14)) : viagem.recortePeca(z, 14),
          child: widget.vizinhos == null
              ? Capa(o, fonte: 26)
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    for (final v in [...widget.vizinhos!(), (o: o, d: () => _d)])
                      Movido(
                        repinta: widget.fila!.muda,
                        transforma: (z) => Matrix4.translationValues(v.d() * z.width, 0, 0),
                        child: Capa(v.o, fonte: 26),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  double get _pctDoLivro => o.estado == Estado.fim ? 1 : (o.pag > 0 ? (_previa ?? o.p) / o.pag : 0);

  // =============================================================== conteúdo
  Widget _conteudo(Size s) {
    final estreito = s.width <= 820;
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _rolagem,
        clipBehavior: Clip.none,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ver ? 1700 : 1360),
            child: Padding(
              padding: ver
                  ? EdgeInsets.fromLTRB(estreito ? 32 : 40, math.max(104, s.height - 664), estreito ? 32 : 40, 48)
                  : EdgeInsets.fromLTRB(estreito ? 40 : 56, math.max(76, s.height / 2 - 330), estreito ? 40 : 56, 48),
              child: ver ? _deVer(s, estreito) : _deLer(s, estreito),
            ),
          ),
        ),
      ),
    );
  }

  Widget _deVer(Size s, bool estreito) {
    final margem = s.height <= 640 ? 22.0 : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: estreito ? 24 : 32,
          children: [
            SizedBox(key: capa, width: estreito ? 140 : 184, height: estreito ? 210 : 276, child: peca()),
            Expanded(child: _cabecalho(s, estreito)),
          ],
        ),
        SizedBox(height: margem ?? 30),
        _txt(4, _progresso(s, estreito)),
        SizedBox(height: margem ?? 28),
        _info(s, estreito),
        const SizedBox(height: 34),
        _baixo(s),
      ],
    );
  }

  Widget _deLer(Size s, bool estreito) {
    final col = (s.width * .27).clamp(200.0, 360.0), vao = (s.width * .07).clamp(40.0, 104.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: vao,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SizedBox(key: capa, width: col, height: col * 1.5, child: peca()),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _cabecalho(s, estreito),
                  _txt(4, _progresso(s, estreito)),
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: _txt(5, Wrap(spacing: 10, runSpacing: 10, children: [_principal(), _botaoDesfazer(estreito)])),
                  ),
                  if (o.sinopse.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 26), child: _txt(6, _sinopse(estreito))),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 30),
        _baixo(s),
      ],
    );
  }

  Widget _cabecalho(Size s, bool estreito) {
    final comprido = o.titulo.length > 24;
    final f = comprido
        ? (s.width * (ver ? .05 : .045)).clamp(32.0, 64.0)
        : (s.width * (ver ? .065 : .056)).clamp(ver ? 38.0 : 36.0, ver ? 84.0 : 76.0);
    _fonteTitulo = f;
    final pq = o.estado == Estado.sugestao && o.porque != null ? loja.get(o.porque!) : null;
    final dados = [
      ?o.autor,
      if (o.ano != null) '${o.ano}',
      if (o.genero.isNotEmpty) o.genero.join(', '),
      if (o.serial) _n(o.temps.length, 'temporada'),
      if (o.filme && o.dur != null) horas(o.dur!),
      if (ver && o.de != null)
        switch (o.tipo) {
          TipoObra.filme => 'Direção de ${o.de}',
          TipoObra.serie => 'Criação de ${o.de}',
          _ => o.de!,
        },
      if (o.vols != null) _n(o.vols!, 'volume'),
      ?o.original,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pq != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _txt(
              0,
              Text(
                pq.estado == Estado.fim ? 'Porque você terminou ${pq.titulo}' : 'Porque você está vendo ${pq.titulo}',
                style: figtree(15, peso: 600, cor: tinta.segundo),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(bottom: f * .06),
          child: SizedBox(
            key: titulo,
            child: Movido(
              repinta: Listenable.merge([viagem, _t]),
              opacidade: () => _levando ? (viagem.titulo / .34).clamp(0, 1) : _t[1].clamp(0, 1),
              transforma: (z) => _levando
                  ? _transformaTitulo(z)
                  : (_dx != 0 && !saindo
                        ? Matrix4.translationValues(_dx * (1 - _t[_itens + 1]), 0, 0)
                        : Matrix4.translationValues(0, 10 * (1 - _t[_itens + 1]), 0)),
              child: Semantics(
                header: true,
                child: TextoEquilibrado(o.titulo, figtree(f, peso: 800, altura: 1, espaco: -.028, cor: tinta.texto), linhas: 4),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: _txt(
            2,
            Wrap(
              spacing: 18,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (o.media case final m? when m > 0)
                  Semantics(
                    label: 'Média ${virgula(m)}',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        const Icone(Icones.estrela, tamanho: 17, cor: Color(0xffffc53d), cor2: Color(0xffffc53d)),
                        Text(virgula(m), style: figtree(15, peso: 700, altura: 1.4, cor: tinta.texto)),
                      ],
                    ),
                  ),
                for (final d in dados) Text(d, style: figtree(15, peso: 600, altura: 1.4, cor: tinta.segundo)),
              ],
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.only(top: 20), child: _txt(3, _situacao(estreito))),
      ],
    );
  }

  static String _n(int n, String s) => '$n $s${n == 1 ? '' : 's'}';

  Widget _situacao(bool estreito) {
    const st = [Estado.fila, Estado.andamento, Estado.fim];
    return Wrap(
      spacing: estreito ? 10 : 24,
      runSpacing: estreito ? 8 : 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Segmentos(
          rotulo: 'Situação',
          itens: [ver ? 'Quero ver' : 'Quero ler', ver ? 'Vendo' : 'Lendo', 'Terminei'],
          escolhido: st.indexOf(o.estado),
          tinta: tinta,
          apertado: estreito,
          aoTocar: (i) {
            if (o.estado != st[i]) _muda(() => loja.estado(o.id, st[i]));
          },
        ),
        Transform.translate(
          offset: const Offset(-5, 0),
          child: Estrelas(
            key: _estrelas,
            nota: o.nota,
            largura: estreito ? 32 : 36,
            vazia: tinta.pele2,
            cheia: ver ? const Color(0xffffc53d) : const Color(0xfff2ac17),
            aoMudar: (n) => _muda(() => loja.nota(o.id, n)),
          ),
        ),
      ],
    );
  }

  // ---- progresso
  Widget _botaoDesfazer(bool estreito) => widget.dono.adiciona != null
      ? const SizedBox.shrink()
      : BotaoDesfazer(aceso: _desfaz != null, vez: _vez, aoTocar: desfaz, tinta: tinta, curto: ver && estreito);

  Widget _principal() {
    final adiciona = widget.dono.adiciona;
    if (adiciona != null) {
      return BotaoGrande(
        icone: Icones.mais,
        texto: ver ? 'Adicionar' : 'Adicionar à estante',
        tinta: tinta,
        aoTocar: () => adiciona(o, lugar(capa) ?? Rect.zero),
      );
    }
    if (o.estado == Estado.fim) {
      return BotaoGrande(
        icone: Icones.certo,
        texto: 'Terminei${o.fim == null ? '' : ' em ${loja.dataCurta(o.fim!)}'}',
        tinta: tinta,
        calmo: true,
        aoTocar: null,
      );
    }
    if (o.serial) {
      final x = o.seguinte, ult = o.temps.length;
      if (x != null) {
        return BotaoGrande(
          icone: Icones.certo,
          texto: 'Vi o ep.',
          numero: x.e,
          tinta: tinta,
          aoTocar: () => _muda(() => loja.avanca(o.id)),
        );
      }
      if (o.t == ult && o.e >= o.temps.last.eps) {
        return BotaoGrande(icone: Icones.certo, texto: 'Terminei', tinta: tinta, aoTocar: () => _muda(() => loja.termina(o.id)));
      }
      return BotaoGrande(
        icone: Icones.sino,
        texto: o.avisar
            ? 'Aviso ligado'
            : naoSaiu
            ? 'Avisar na estreia'
            : 'Ep. ${o.e + 1} sai ${o.prox == null ? 'em breve' : loja.quando(o.prox!.data)}',
        tinta: tinta,
        calmo: !naoSaiu || o.avisar,
        marcado: o.avisar,
        aoTocar: () => loja.avisar(o.id, !o.avisar),
      );
    }
    if (o.leitura && o.vols != null && o.v < o.vols!) {
      return BotaoGrande(
        icone: Icones.certo,
        texto: 'Terminei o volume',
        numero: o.v,
        tinta: tinta,
        aoTocar: () => _muda(() => loja.pagina(o.id, math.max(1, o.pag))),
      );
    }
    return BotaoGrande(
      icone: Icones.certo,
      texto: o.filme ? 'Vi o filme' : 'Terminei',
      tinta: tinta,
      aoTocar: () => _muda(() => loja.termina(o.id)),
    );
  }

  /// O botão que põe a data no calendário, quando há uma por vir.
  Widget? _calendario(bool so) {
    final a = widget.dono.agenda;
    if (!ver || a == null || widget.dono.adiciona != null || !loja.vem(o)) return null;
    final p = o.prox!;
    return BotaoGrande(
      icone: o.avisar ? Icones.certo : Icones.calendario,
      texto: o.avisar ? 'No calendário, ${loja.dataCurta(p.data)}' : 'Adicionar ao calendário',
      tinta: tinta,
      calmo: o.avisar || !so,
      marcado: o.avisar,
      aoTocar: () => o.avisar ? loja.avisar(o.id, false) : a(o.id, lugar(capa)),
    );
  }

  Widget _acoes(bool estreito) {
    final sino = o.serial && o.estado != Estado.fim && o.seguinte == null && !(o.t == o.temps.length && o.e >= o.temps.last.eps);
    final so = naoSaiu || (o.filme && loja.breve(o)) || sino;
    final cal = _calendario(so);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [_botaoDesfazer(estreito), ?cal, if (cal == null || !so) _principal()],
    );
  }

  Widget _marcador(String n, String a, String b, bool estreito, {String? unidade}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      Rola(n, estilo: figtree(estreito ? 52 : 64, peso: 800, altura: 1.12, espaco: -.02, cor: tinta.texto, numerosIguais: true)),
      if (unidade != null)
        Transform.translate(
          offset: const Offset(-6, 12),
          child: Text(unidade, style: figtree(26, peso: 700, cor: tinta.texto)),
        ),
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a, style: figtree(17, peso: 700, altura: 1.3, cor: tinta.texto)),
          Text(b, style: figtree(14, peso: 500, altura: 1.3, cor: tinta.segundo)),
        ],
      ),
    ],
  );

  Widget _linha(Widget marcador, Widget? meio, bool estreito) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: estreito ? 16 : 28,
    runSpacing: 12,
    children: [
      Wrap(
        spacing: estreito ? 16 : 28,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [marcador, ?meio],
      ),
      _acoes(estreito),
    ],
  );

  Widget _progresso(Size s, bool estreito) => o.serial
      ? _deSerie(estreito)
      : o.filme
      ? _deFilme(estreito)
      : _deLivro(s, estreito);

  int _vistos(int t) => o.t > t ? o.temps[t - 1].eps : (o.t == t ? o.e : 0);

  Widget _deSerie(bool estreito) {
    final t = _temporada.clamp(1, o.temps.length), n = o.temps[t - 1].eps, v = _vistos(t), falta = n - v;
    final x = o.seguinte;
    final marcador = naoSaiu && o.prox != null
        ? _marcador('${math.max(0, loja.faltam(o.prox!.data))}', 'dias para a estreia', '$n episódios', estreito)
        : _marcador(
            '$v',
            'de ${_n(n, 'episódio')}',
            n == 0
                ? ''
                : falta > 0
                ? 'faltam $falta${o.dur == null ? '' : ' · ${horas(falta * o.dur!)}'}'
                : 'temporada completa',
            estreito,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _linha(
          marcador,
          o.temps.length < 2
              ? null
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Segmentos(
                      rotulo: 'Temporada',
                      itens: [for (final x in o.temps) 'Temporada ${x.n}'],
                      escolhido: t - 1,
                      tinta: tinta,
                      apertado: estreito,
                      aoTocar: (i) {
                        _trocaTemp?.cancel();
                        setState(() => _temporada = i + 1);
                      },
                    ),
                  ),
                ),
          estreito,
        ),
        const SizedBox(height: 16),
        ColunaAltura(
          children: [
            Altura(
              aberto: n > 0,
              child: TiraPecas(
                key: ValueKey(t),
                nome: 'Episódio',
                cheio: [for (var i = 0; i < n; i++) i < v ? 1 : 0],
                lancadas: o.temps[t - 1].lancados,
                proxima: x != null && x.t == t ? x.e : 0,
                tinta: tinta,
                altura: 42,
                futura: o.prox == null ? null : loja.quando(o.prox!.data),
                alvo: (i) => i == v && t == o.t ? i - 1 : i,
                aoTocar: (i) => _muda(() => loja.episodio(o.id, t, i == v && t == o.t ? i - 1 : i)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _deFilme(bool estreito) {
    final d = o.dur, m = _previa ?? o.min;
    if (loja.breve(o)) {
      final n = loja.faltam(o.prox!.data);
      return _linha(
        _marcador('$n', n == 1 ? 'dia para a estreia' : 'dias para a estreia', d == null ? '' : horas(d), estreito),
        null,
        estreito,
      );
    }
    if (d == null) return _linha(const SizedBox.shrink(), null, estreito);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _linha(
          _marcador(
            '$m',
            'de ${horas(d)}',
            m >= d
                ? 'até o fim'
                : m > 0
                ? 'faltam ${horas(d - m)}'
                : 'ainda não comecei',
            estreito,
            unidade: 'min',
          ),
          null,
          estreito,
        ),
        const SizedBox(height: 16),
        BarraFicha(
          rotulo: 'Parei em',
          valor: o.min,
          maximo: d,
          tinta: tinta,
          texto: (n) => '$n de $d minutos',
          aoMexer: (n) => setState(() => _previa = n),
          aoSoltar: (n) => _muda(() => loja.minuto(o.id, n)),
        ),
      ],
    );
  }

  void _gravaPagina(int v) {
    if (v == o.p) return setState(() => _previa = null);
    _muda(() => loja.pagina(o.id, v));
  }

  Widget _deLivro(Size s, bool estreito) {
    final total = o.pag, p = _previa ?? o.p, falta = total - p;
    final f = (s.width * .126).clamp(84.0, 168.0);
    void anda(int v) => setState(() => _previa = v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        if (total > 0) ...[
          Row(
            spacing: estreito ? 14 : 20,
            children: [
              NumeroDaPagina(pagina: p, total: total, tamanho: f, tinta: tinta, aoGravar: _gravaPagina),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'de $total${o.vols == null ? '' : ' · vol. ${o.v}'}',
                      maxLines: 1,
                      style: figtree(20, peso: 700, altura: 1.35),
                    ),
                    Text(
                      falta <= 0
                          ? 'até a última página'
                          : falta == 1
                          ? 'falta 1 página'
                          : 'faltam $falta páginas',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: figtree(16, peso: 500, altura: 1.35, cor: tinta.segundo),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (final (r, i, d) in const [
                    ('Uma página a menos', Icones.menos, -1),
                    ('Uma página a mais', Icones.mais, 1),
                  ])
                    BotaoSegura(
                      rotulo: r,
                      icone: i,
                      passo: d,
                      valor: o.p,
                      maximo: total,
                      aoAndar: anda,
                      aoSoltar: _gravaPagina,
                      aoSegurar: giro.folheia,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          BarraFicha(
            rotulo: 'Página',
            valor: o.p,
            maximo: total,
            tinta: tinta,
            folhas: o.cor,
            texto: (v) => 'página $v de $total',
            aoMexer: anda,
            aoSoltar: _gravaPagina,
            aoSegurar: giro.folheia,
          ),
        ],
        if (o.vols case final n?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TiraPecas(
              nome: 'Volume',
              cheio: [
                for (var v = 1; v <= n; v++)
                  o.estado == Estado.fim || v < o.v
                      ? 1
                      : v == o.v && total > 0
                      ? p / total
                      : 0,
              ],
              lancadas: n,
              proxima: o.estado == Estado.fim ? 0 : o.v,
              tinta: tinta,
              altura: 44,
              aoTocar: (v) {
                if (v != o.v || o.estado == Estado.fim) _muda(() => loja.volume(o.id, v));
              },
            ),
          ),
      ],
    );
  }

  // ---- apoio
  Widget _sinopse(bool estreito) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 560),
    child: Text(o.sinopse, style: figtree(estreito ? 16 : 17, peso: 500, altura: 1.5, cor: tinta.texto)),
  );

  Widget _info(Size s, bool estreito) {
    final p = o.prox, agenda = widget.dono.agenda != null && loja.vem(o);
    final direita = [
      if (o.onde.isNotEmpty)
        _txt(
          6,
          Semantics(
            container: true,
            label: naoSaiu ? 'Onde vai estar' : 'Onde assistir',
            child: Wrap(spacing: 8, runSpacing: 8, children: [for (final x in o.onde) Plataforma(x)]),
          ),
        ),
      if (p != null)
        _txt(
          7,
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              Column(
                children: [
                  Text('${p.data.day}', style: figtree(38, peso: 800, altura: .95, espaco: -.03, cor: tinta.texto)),
                  Text(loja.mesCurto(p.data), style: figtree(14, peso: 700, altura: 1.1, cor: tinta.segundo)),
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.texto, style: figtree(15, peso: 700, altura: 1.35, cor: tinta.texto)),
                    Text(loja.emDias(p.data), style: figtree(14, peso: 500, altura: 1.35, cor: tinta.segundo)),
                  ],
                ),
              ),
              if (!agenda && widget.dono.adiciona == null)
                Clicavel(
                  rotulo: '${o.avisar ? 'Não avisar mais: ' : 'Avisar: '}${p.texto}',
                  marcado: o.avisar,
                  escala: .92,
                  aoTocar: () => loja.avisar(o.id, !o.avisar),
                  construtor: (_, c) => Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: o.avisar ? tinta.texto : (c.apontado ? tinta.pele2 : tinta.pele),
                    ),
                    child: Center(
                      child: Icone(Icones.sino, tamanho: 21, cor: o.avisar ? const Color(0xff101218) : tinta.texto),
                    ),
                  ),
                ),
            ],
          ),
        ),
    ];
    final sin = _txt(5, _sinopse(estreito));
    if (s.width < 900) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 20,
        children: [sin, Wrap(spacing: 52, runSpacing: 20, children: direita)],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Align(alignment: Alignment.topLeft, child: Padding(padding: const EdgeInsets.only(right: 12), child: sin)),
        ),
        for (final d in direita) Padding(padding: const EdgeInsets.only(left: 52), child: d),
      ],
    );
  }

  Widget _baixo(Size s) {
    final h2 = figtree(18, peso: 700, espaco: -.01, cor: tinta.texto);
    final elenco = o.elenco.isEmpty
        ? null
        : _txt(
            8,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                Semantics(header: true, child: Text('Elenco', style: h2)),
                LayoutBuilder(
                  builder: (_, c) {
                    final n = math.max(1, ((c.maxWidth + 20) / 200).floor());
                    final w = (c.maxWidth - 20 * (n - 1)) / n;
                    return Wrap(
                      spacing: 20,
                      runSpacing: 14,
                      children: [
                        for (final (i, (a, b)) in o.elenco.indexed)
                          SizedBox(width: w, child: Pessoa(a, b, i, o.cor, tinta)),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
    final parecidos = _parecidos.isEmpty || widget.dono.adiciona != null
        ? null
        : _txt(
            9,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                Semantics(header: true, child: Text('Parecidos', style: h2)),
                Wrap(
                  spacing: 18,
                  runSpacing: 18,
                  children: [for (final (x, g) in _parecidos) _Parecido(x, g, tinta, widget.dono)],
                ),
              ],
            ),
          );
    final w = _parecidos.length * 122.0 - 18;
    if (elenco != null && parecidos != null && s.width - 112 - w - 56 >= 380) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 56,
        children: [Expanded(child: elenco), parecidos],
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 32, children: [?elenco, ?parecidos]);
  }

  Widget _topo() {
    final d = widget.dono, nome = o.tipo.nome.toLowerCase();
    Widget r(DadoIcone i, String t, VoidCallback f, [double lado = 0]) =>
        _Redondo(rotulo: t, icone: i, aoTocar: f, tinta: tinta, lado: lado);
    return _txt(
      0,
      Row(
        spacing: 8,
        children: [
          r(Icones.esquerda, 'Voltar', d.fecha, -2),
          const Spacer(),
          if (d.edita != null || d.remove != null)
            MenuAncorado(
              rotulo: 'Mais opções',
              aDireita: true,
              ancora: (_, aberto, alterna) => r(Icones.reticencias, 'Mais opções', alterna),
              itens: (_) => [
                if (d.edita != null)
                  ItemMenu('Editar', icone: const Icone(Icones.renomear, tamanho: 20), aoTocar: () => d.edita!(o.id)),
                if (d.remove != null)
                  ItemMenu(
                    'Remover',
                    perigo: true,
                    icone: const Icone(Icones.excluir, tamanho: 20),
                    aoTocar: () => d.remove!(o.id),
                  ),
              ],
            ),
          if (loja.lista([o.tipo]).length > 1) ...[
            r(Icones.esquerda, '$nome anterior', () => d.vizinha(-1), -2),
            r(Icones.direita, 'próximo $nome', () => d.vizinha(1), 2),
          ],
        ],
      ),
    );
  }
}

class _Redondo extends StatelessWidget {
  const _Redondo({required this.rotulo, required this.icone, required this.aoTocar, required this.tinta, required this.lado});
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback aoTocar;
  final TintaFicha tinta;
  final double lado;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    escala: .92,
    aoTocar: aoTocar,
    construtor: (_, c) => Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tinta.ver
            ? Color.fromRGBO(14, 16, 22, c.apontado ? .78 : .5)
            : Color.fromRGBO(255, 255, 255, c.apontado ? .85 : .55),
        border: tinta.ver ? Border.all(color: const Color.fromRGBO(255, 255, 255, .16)) : null,
      ),
      child: Movido(
        repinta: c.muda,
        transforma: (_) => Matrix4.translationValues(lado * c.sobre, 0, 0),
        child: Center(child: Icone(icone, tamanho: 22, traco: 2, cor: tinta.texto)),
      ),
    ),
  );
}

class _Parecido extends StatefulWidget {
  const _Parecido(this.o, this.genero, this.tinta, this.dono);
  final Titulo o;
  final String genero;
  final TintaFicha tinta;
  final DonoDaPagina dono;
  @override
  State<_Parecido> createState() => _ParecidoState();
}

class _ParecidoState extends State<_Parecido> {
  final _capa = GlobalKey();
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: '${widget.o.titulo}, ${widget.genero}',
    escala: 1,
    raio: 10,
    duracaoCor: 300,
    aoTocar: () => widget.dono.abreParecida(widget.o.id, _capa),
    construtor: (_, c) => SizedBox(
      width: 104,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Movido(
            repinta: c.muda,
            transforma: (_) => Matrix4.translationValues(0, -6 * c.sobre, 0),
            child: SizedBox(
              key: _capa,
              width: 104,
              height: 156,
              child: Capa(
                widget.o,
                raio: 10,
                fonte: 13,
                sombra: const [BoxShadow(color: Color.fromRGBO(10, 12, 20, .22), offset: Offset(0, 6), blurRadius: 16)],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(widget.o.titulo, style: figtree(14, peso: 700, altura: 1.25, cor: widget.tinta.texto)),
          Text(widget.genero, style: figtree(14, peso: 500, cor: widget.tinta.segundo)),
        ],
      ),
    ),
  );
}

class _SombraPoster extends CustomPainter {
  _SombraPoster(this.v, this.u) : super(repaint: v);
  final Viagem v;
  final double Function() u;
  @override
  void paint(Canvas canvas, Size s) {
    final k = u(), rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(v.larga ? 14 : v.raio(s, 14)));
    pintaSombraFora(canvas, rr, [
      BoxShadow(color: Color.fromRGBO(0, 0, 0, .42 * k), offset: Offset(0, 18 * k), blurRadius: 44 * k),
      BoxShadow(color: Color.fromRGBO(0, 0, 0, .14 + .16 * k), offset: const Offset(0, 3), blurRadius: 10),
    ]);
  }

  @override
  bool shouldRepaint(_SombraPoster old) => old.v != v;
}

/// O mesmo escurecido que o cartão largo tinha.
class _VeuDoCartao extends CustomPainter {
  const _VeuDoCartao(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s, m = veu(c, .34, .62);
    canvas.drawRect(
      r,
      Paint()..shader = gradienteCss(r, 90, [veu(c, .38, .94), m, m.withValues(alpha: 0)], const [0, .34, .68]),
    );
  }

  @override
  bool shouldRepaint(_VeuDoCartao old) => old.c != c;
}
