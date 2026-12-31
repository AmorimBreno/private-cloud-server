import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../palco.dart';
import '../pele.dart';
import 'botoes.dart';
import 'generos.dart';

/// Que fileira o cartão veste.
enum TipoCartao { assistindo, descobrir, lista, terminados }

/// O que um cartão pede à página.
abstract interface class DonoDoCartao {
  void naLista(String id, PartidaState de);
  void deuNota(String id);

  /// Um cartão está a caminho deste lugar.
  bool chegando(TipoCartao fila, String id);
  Listenable get voos;
}

/// A imagem do cartão com tudo que é desenhado nela, sem os botões. A viagem
/// entre fileiras usa a mesma.
class RostoCartao extends StatelessWidget {
  const RostoCartao({
    super.key,
    required this.obra,
    required this.tipo,
    required this.largo,
    required this.w,
    this.zoom,
    this.aoDarNota,
    this.chaveTitulo,
  });
  final GlobalKey? chaveTitulo;
  final Titulo obra;
  final TipoCartao tipo;
  final bool largo;
  final double w;

  /// De 0 a 1: o quanto a cena cresce sob o ponteiro.
  final TransicoesCss? zoom;
  final VoidCallback? aoDarNota;

  @override
  Widget build(BuildContext context) {
    final o = obra, loja = Palco.de(context).loja;
    if (!largo) {
      return Stack(
        fit: StackFit.expand,
        children: [Capa(o, fonte: 18), ..._placas(loja)],
      );
    }
    final c = corDe(o.tom ?? o.cor), ass = tipo == TipoCartao.assistindo;
    return Stack(
      fit: StackFit.expand,
      children: [
        Movido(
          repinta: zoom,
          transforma: (s) => matrizCss(sx: 1 + .045 * (zoom?[2] ?? 0), centro: s.center(Offset.zero)),
          child: RepaintBoundary(child: Cena(o)),
        ),
        CustomPaint(painter: _Veus(c, ass)),
        if (ass)
          Positioned(left: 18, right: 18, bottom: 18, child: _Andamento(o, loja, _titulo(.78 * (w - 36)), aoDarNota))
        else
          Positioned(left: 18, bottom: 18, child: _titulo(.56 * w)),
        if (!ass) ..._placas(loja),
      ],
    );
  }

  static double fonteDoTitulo(double w) => (w * .074).clamp(17, 30);

  Widget _titulo(double max) => ConstrainedBox(
    key: chaveTitulo,
    constraints: BoxConstraints(maxWidth: max),
    child: ExcludeSemantics(
      child: TextoEquilibrado(
        obra.titulo,
        figtree(
          fonteDoTitulo(w),
          peso: 800,
          altura: 1.04,
          espaco: -.025,
          cor: const Color(0xffffffff),
        ),
        linhas: 3,
      ),
    ),
  );

  List<Widget> _placas(LojaEntretenimento loja) => [
    if (obra.media case final m? when m > 0 && !loja.breve(obra))
      Positioned(
        left: 0,
        top: 0,
        child: _Placa(virgula(m), estrela: true, raio: const BorderRadius.only(bottomRight: Radius.circular(10)), alta: largo),
      ),
    if (duraDe(obra) case final d?)
      Positioned(
        left: largo ? null : 0,
        right: largo ? 0 : null,
        bottom: 0,
        child: _Placa(
          d,
          raio: largo
              ? const BorderRadius.only(topLeft: Radius.circular(10))
              : const BorderRadius.only(topRight: Radius.circular(10)),
          alta: largo,
        ),
      ),
  ];
}

class _Placa extends StatelessWidget {
  const _Placa(this.texto, {required this.raio, required this.alta, this.estrela = false});
  final String texto;
  final BorderRadius raio;
  final bool alta;
  final bool estrela;
  @override
  Widget build(BuildContext context) => Container(
    height: alta ? 25 : 23,
    padding: const EdgeInsets.only(left: 8, right: 9),
    decoration: BoxDecoration(color: const Color.fromRGBO(14, 16, 24, .7), borderRadius: raio),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        if (estrela) const Icone(Icones.estrela, tamanho: 13, cor: Color(0xffffc94d), cor2: Color(0xffffc94d)),
        Text(texto, style: figtree(12, peso: 700, altura: 1, cor: const Color(0xffffffff), numerosIguais: true)),
      ],
    ),
  );
}

class _Veus extends CustomPainter {
  const _Veus(this.c, this.assistindo);
  final Color c;
  final bool assistindo;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    void pinta(double graus, List<Color> cs, List<double> p) =>
        canvas.drawRect(r, Paint()..shader = gradienteCss(r, graus, cs, p));
    if (assistindo) {
      final l = veu(c, .34, .6), b = veu(c, .3, .8);
      pinta(90, [l, l.withValues(alpha: 0)], const [0, .6]);
      pinta(0, [veu(c, .26, .95), b, b.withValues(alpha: 0)], const [0, .26, .66]);
    } else {
      final m = veu(c, .34, .62);
      pinta(90, [veu(c, .38, .94), m, m.withValues(alpha: 0)], const [0, .34, .68]);
    }
  }

  @override
  bool shouldRepaint(_Veus old) => old.c != c || old.assistindo != assistindo;
}

/// Título, episódio, quanto falta e a barra; ou as estrelas, quando termina.
class _Andamento extends StatelessWidget {
  const _Andamento(this.o, this.loja, this.titulo, this.aoDarNota);
  final Titulo o;
  final LojaEntretenimento loja;
  final Widget titulo;
  final VoidCallback? aoDarNota;

  @override
  Widget build(BuildContext context) {
    const branco = Color(0xffffffff);
    final fim = o.estado == Estado.fim, x = o.seguinte, eps = o.serial ? o.temporada.eps : 0;
    final ep = o.serial ? '${o.temps.length > 1 ? 'T${o.t}, ' : ''}ep. ${o.e} de $eps' : 'Filme';
    final falta = o.serial && x == null
        ? (o.prox == null ? 'Em dia' : 'Volta ${loja.quando(o.prox!.data)}')
        : o.dur == null
        ? ''
        : 'faltam ${horas(o.serial ? math.max(1, eps - o.e) * o.dur! : math.max(0, o.dur! - o.min))}';
    final linha = fim
        ? SizedBox(
            key: const ValueKey('nota'),
            height: 38,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Que nota?', style: figtree(14, peso: 700, cor: branco)),
                Transform.translate(
                  offset: const Offset(7, 0),
                  child: Estrelas(
                    nota: o.nota,
                    estilo: EstiloEstrelas.cartaz,
                    tamanho: 24,
                    altura: 36,
                    vazia: const Color.fromRGBO(255, 255, 255, .34),
                    cheia: const Color(0xffffd45e),
                    aoMudar: (n) {
                      loja.nota(o.id, n);
                      aoDarNota?.call();
                    },
                  ),
                ),
              ],
            ),
          )
        : SizedBox(
            key: const ValueKey('ep'),
            height: 38,
            child: Row(
              spacing: 10,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(255, 255, 255, .17),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Rola(ep, estilo: figtree(13, peso: 600, altura: 1.12, cor: branco, numerosIguais: true)),
                ),
                Flexible(
                  child: TrocaMacia(
                    chave: falta,
                    alinha: Alignment.centerRight,
                    child: Text(
                      falta,
                      maxLines: 1,
                      style: figtree(13, peso: 600, altura: 1.12, cor: const Color.fromRGBO(255, 255, 255, .88), numerosIguais: true)
                          .copyWith(shadows: const [Shadow(color: Color.fromRGBO(0, 0, 0, .5), blurRadius: 6, offset: Offset(0, 1))]),
                    ),
                  ),
                ),
              ],
            ),
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titulo,
        const SizedBox(height: 4),
        TrocaMacia(chave: fim, ms: 200, cheia: true, alinha: Alignment.centerLeft, child: linha),
        const SizedBox(height: 6),
        BarraTe(o.pct, mistura(const Color(0xffffffff), corDe(o.cor), .58), fim ? 260 : 320),
      ],
    );
  }
}

/// A barra de progresso de 6 px.
class BarraTe extends StatefulWidget {
  const BarraTe(this.valor, this.cor, this.ms, {super.key});
  final double valor;
  final Color cor;
  final double ms;
  @override
  State<BarraTe> createState() => _BarraTeState();
}

class _BarraTeState extends State<BarraTe> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 320, valor: widget.valor)]);
  @override
  void didUpdateWidget(BarraTe old) {
    super.didUpdateWidget(old);
    if (old.valor != widget.valor) _t.troca(0, widget.valor, duracao: widget.ms, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 6),
    painter: _Barra(_t, widget.cor),
  );
}

class _Barra extends CustomPainter {
  _Barra(this.t, this.cor) : super(repaint: t);
  final TransicoesCss t;
  final Color cor;
  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(3));
    canvas
      ..drawRRect(rr, Paint()..color = const Color.fromRGBO(255, 255, 255, .26))
      ..clipRRect(rr)
      ..drawRRect(rr.shift(Offset(s.width * (t[0] - 1), 0)), Paint()..color = cor);
  }

  @override
  bool shouldRepaint(_Barra old) => old.cor != cor || old.t != t;
}

/// Um cartão de fileira: larga (cena 16:9 com o título) ou alta (pôster).
class CartaoObra extends StatefulWidget {
  const CartaoObra({
    super.key,
    required this.obra,
    required this.tipo,
    required this.largo,
    required this.w,
    required this.dono,
    this.porque,
  });
  final Titulo obra;
  final TipoCartao tipo;
  final bool largo;
  final double w;
  final DonoDoCartao dono;
  final String? porque;

  static double altura(TipoCartao tipo, bool largo, double w) =>
      (largo ? w * 9 / 16 : w * 1.5) + (tipo == TipoCartao.assistindo ? 0 : 46);

  @override
  State<CartaoObra> createState() => CartaoObraState();
}

class CartaoObraState extends State<CartaoObra> with SingleTickerProviderStateMixin {
  // 0 levanta, 1 sombra, 2 zoom, 3 ações, 4 sobem, 5 rótulo do botão
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 340, curva: const Cubic(.25, 1.2, .4, 1)),
    Transicao(duracao: 300, curva: curvaEase),
    Transicao(duracao: 600),
    Transicao(duracao: 160, curva: curvaEase),
    Transicao(duracao: 260),
    Transicao(duracao: 340),
  ]);
  final _partida = GlobalKey<PartidaState>(), _titulo = GlobalKey();
  bool _ponteiro = false, _foco = false, _toque = false;

  void _aponta() {
    final s = calmo(context);
    for (var i = 0; i < 3; i++) {
      _t.vai(i, _ponteiro ? 1 : 0, seco: s);
    }
    for (var i = 3; i < 6; i++) {
      _t.vai(i, _ponteiro || _foco || _toque ? 1 : 0, seco: s);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _toque = semPonteiro(context);
    if (!TickerMode.valuesOf(context).enabled) _ponteiro = false;
    _aponta();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.obra, w = widget.w, largo = widget.largo, raio = largo ? 14.0 : 12.0;
    final palco = Palco.de(context), loja = palco.loja, ass = widget.tipo == TipoCartao.assistindo;
    final alto = largo ? w * 9 / 16 : w * 1.5;
    final rotulo = ass && o.serial ? '${o.titulo}, episódio ${o.e} de ${o.temporada.eps}' : o.titulo;
    return MouseRegion(
      onEnter: (e) {
        _ponteiro = true;
        _aponta();
      },
      onExit: (_) {
        _ponteiro = false;
        _aponta();
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) {
          _foco = v;
          _aponta();
        },
        child: SizedBox(
          width: w,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Movido(
                repinta: _t,
                transforma: (_) => Matrix4.translationValues(0, -5 * _t[0], 0),
                child: Partida(
                  key: _partida,
                  id: o.id,
                  raio: raio,
                  cena: largo,
                  titulo: largo ? _titulo : null,
                  fonteTitulo: RostoCartao.fonteDoTitulo(w),
                  child: Movido(
                    repinta: widget.dono.voos,
                    opacidade: () => widget.dono.chegando(widget.tipo, o.id) ? 0 : 1,
                    child: CustomPaint(
                      painter: _Sombra(_t, raio),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(raio),
                        child: SizedBox(
                          height: alto,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Clicavel(
                                rotulo: rotulo,
                                aoTocar: () => palco.abre(o.id, de: _partida.currentState),
                                escala: 1,
                                anel: false,
                                construtor: (_, c) => Anel(
                                  aceso: c.foco,
                                  raio: raio,
                                  child: RostoCartao(
                                    obra: o,
                                    tipo: widget.tipo,
                                    largo: largo,
                                    w: w,
                                    zoom: _t,
                                    chaveTitulo: largo ? _titulo : null,
                                    aoDarNota: () => widget.dono.deuNota(o.id),
                                  ),
                                ),
                              ),
                              if (ass && o.estado != Estado.fim)
                                Positioned(right: 12, top: 12, child: _vi(o, loja, palco))
                              else if (!ass && widget.tipo != TipoCartao.terminados)
                                Positioned(right: 10, top: 10, child: _botoes(o, loja, palco)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!ass) ...[const SizedBox(height: 10), _legenda(o, loja)],
            ],
          ),
        ),
      ),
    );
  }

  Widget _legenda(Titulo o, LojaEntretenimento loja) {
    final texto = widget.tipo == TipoCartao.terminados
        ? '${o.nota > 0 ? '${'★' * o.nota} · ' : ''}${o.fim == null ? 'Terminado' : loja.dataCurta(o.fim!)}'
        : widget.porque ?? (loja.breve(o) ? 'Estreia ${loja.quando(o.prox!.data)}' : '${o.ano ?? ''}');
    return SizedBox(
      height: 36,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: widget.largo ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          if (!widget.largo)
            ExcludeSemantics(
              child: Text(o.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 700, altura: 1.3)),
            ),
          Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.clip,
            softWrap: false,
            style: figtree(13, peso: 500, altura: 1.36, cor: Cores.apagado, numerosIguais: true),
          ),
        ],
      ),
    );
  }

  Widget _botoes(Titulo o, LojaEntretenimento loja, Palco palco) {
    final na = o.estado == Estado.fila;
    return Movido(
      repinta: _t,
      opacidade: () => _t[3].clamp(0, 1),
      transforma: (_) => Matrix4.translationValues(0, -4 * (1 - _t[4]), 0),
      child: Row(
        spacing: 6,
        children: [
          _Redondo(
            rotulo: '${na ? 'Tirar da minha lista' : 'Pôr na minha lista'}: ${o.titulo}',
            icone: na ? Icones.certo : Icones.mais,
            traco: 2.2,
            ligado: na,
            aoTocar: () => widget.dono.naLista(o.id, _partida.currentState!),
          ),
          if (loja.breve(o))
            _Redondo(
              rotulo:
                  '${o.avisar ? 'No calendário, ${loja.dataCurta(o.prox!.data)}' : 'Adicionar ao calendário'}: ${o.titulo}',
              icone: iconeLembrar,
              traco: 1.9,
              ligado: o.avisar,
              aoTocar: () => o.avisar
                  ? loja.avisar(o.id, false)
                  : palco.lancamentos(id: o.id, de: _partida.currentState),
            ),
        ],
      ),
    );
  }

  /// "Vi o ep. N": o ícone, que abre no rótulo quando o ponteiro chega.
  Widget _vi(Titulo o, LojaEntretenimento loja, Palco palco) {
    final x = o.seguinte, espera = o.serial && x == null;
    final rotulo = x != null ? 'Vi o ep. ${x.e}' : (o.serial ? 'Ver no calendário' : 'Terminei');
    return Clicavel(
      rotulo: '$rotulo: ${o.titulo}',
      escala: .95,
      raio: 19,
      aoTocar: () {
        if (x != null) {
          loja.avanca(o.id);
        } else if (o.serial) {
          palco.lancamentos(id: o.id, de: _partida.currentState);
        } else {
          loja.termina(o.id);
        }
      },
      construtor: (_, c) {
        double abre(Size s) => 38 + (s.width - 38) * _t[5].clamp(0, 1);
        return Movido(
          repinta: _t,
          recorte: (s) => RRect.fromRectAndRadius(
            Rect.fromLTWH(s.width - abre(s), 0, abre(s), 38),
            const Radius.circular(19),
          ),
          child: CustomPaint(
            painter: _FundoVi(_t),
            child: Movido(
              repinta: _t,
              transforma: (s) => Matrix4.translationValues(s.width - abre(s), 0, 0),
              child: SizedBox(
                height: 38,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 38,
                      child: Center(
                        child: _Tinta(
                          _t,
                          (cor) => Icone(
                            espera ? Icones.calendario : Icones.certo,
                            tamanho: 18,
                            traco: espera ? 1.9 : 2.4,
                            cor: cor,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 15),
                      child: Rola(rotulo, estilo: figtree(13, peso: 700, altura: 1.12, numerosIguais: true)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// O ícone claro que escurece quando o botão fica branco.
class _Tinta extends StatelessWidget {
  const _Tinta(this.t, this.monta);
  final TransicoesCss t;
  final Widget Function(Color) monta;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Movido(repinta: t, opacidade: () => 1 - t[3].clamp(0, 1), child: monta(const Color(0xffffffff))),
      Movido(repinta: t, opacidade: () => t[3].clamp(0, 1), child: monta(Cores.tinta)),
    ],
  );
}

class _FundoVi extends CustomPainter {
  _FundoVi(this.t) : super(repaint: t);
  final TransicoesCss t;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawRect(
    Offset.zero & s,
    Paint()..color = mistura(const Color.fromRGBO(14, 16, 24, .5), const Color(0xffffffff), t[3].clamp(0, 1)),
  );
  @override
  bool shouldRepaint(_FundoVi old) => old.t != t;
}

class _Sombra extends CustomPainter {
  _Sombra(this.t, this.raio) : super(repaint: t);
  final TransicoesCss t;
  final double raio;
  @override
  void paint(Canvas canvas, Size s) {
    final k = t[1].clamp(0.0, 1.0);
    pintaSombraFora(canvas, RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(raio)), [
      BoxShadow(
        color: Color.fromRGBO(20, 24, 40, .14 + .1 * k),
        offset: Offset(0, 2 + 12 * k),
        blurRadius: 6 + 22 * k,
      ),
    ]);
  }

  @override
  bool shouldRepaint(_Sombra old) => old.t != t || old.raio != raio;
}

class _Redondo extends StatelessWidget {
  const _Redondo({required this.rotulo, required this.icone, required this.ligado, required this.aoTocar, required this.traco});
  final String rotulo;
  final DadoIcone icone;
  final bool ligado;
  final double traco;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    marcado: ligado,
    aoTocar: aoTocar,
    construtor: (_, c) => Movido(
      repinta: c.muda,
      transforma: (s) => matrizCss(sx: 1 + .08 * c.sobre, centro: s.center(Offset.zero)),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ligado ? Cores.tinta : const Color.fromRGBO(255, 255, 255, .94),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(10, 12, 20, .28), offset: Offset(0, 2), blurRadius: 8)],
        ),
        child: TrocaMacia(
          chave: icone.nome,
          ms: 160,
          child: Center(
            child: Icone(icone, tamanho: 19, traco: traco, cor: ligado ? const Color(0xffffffff) : Cores.tinta),
          ),
        ),
      ),
    ),
  );
}

/// Sem ponteiro que paire (toque), as ações ficam sempre à vista.
bool semPonteiro(BuildContext context) =>
    MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional ||
    !WidgetsBinding.instance.mouseTracker.mouseIsConnected;
