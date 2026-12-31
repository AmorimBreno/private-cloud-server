import 'package:flutter/widgets.dart';

import 'base.dart';
import 'cheios.dart';
import 'desenhos.dart';
import 'linhas.dart' show xadrez;

/// O cartão que é uma coisa de verdade: a forma do material e a sombra dela,
/// que sobe com o ponteiro.
class _Objeto extends StatelessWidget {
  const _Objeto({required this.forma, required this.chave, required this.pinta, required this.child, this.vivo = false});
  final Path Function(Size) forma;
  final Object chave;
  final void Function(Canvas, Size, Path) pinta;
  final bool vivo;
  final Widget child;
  @override
  Widget build(BuildContext context) => Sobre(
    ms: 300,
    construtor: (_, s) => CustomPaint(
      painter: Pinta((c, z) {
        final p = forma(z), k = vivo ? 0.0 : s.value;
        sombraForma(c, p, [(.26, .7, 0)], const Color(0xff161828));
        sombraForma(c, p, [(.09 + .05 * k, 5 + 10 * k, 2 + 7 * k)]);
        pinta(c, z, p);
      }, (chave, vivo), repaint: s),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

// ---- conta: o recibo. Pagar carimba

class ContaCheia extends StatelessWidget {
  const ContaCheia(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;

  static Path _recibo(Size z) {
    final p = Path()..moveTo(0, 7);
    dentes(p, 0, z.width, 7, 14, -7);
    p.lineTo(z.width, z.height - 7);
    dentes(p, z.width, 0, z.height - 7, 14, 7);
    return p..close();
  }

  @override
  Widget build(BuildContext context) {
    const cinza = Color(0xff4f5561);
    final v = e.numero('valor'), cod = e.texto('codigo'), t = tonsCartao(e.cor);
    Widget linha(String r, String d) => Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 7,
      children: [
        Txt(r, 14, linha: 19, peso: 500, cor: cinza),
        Expanded(
          child: Baseline(
            baseline: 2,
            baselineType: TextBaseline.alphabetic,
            child: SizedBox(
              height: 2,
              child: CustomPaint(
                painter: Pinta((c, z) => pontilha(c, 0, z.width, 1, const Color(0xffa9afbb), passo: 6, raio: .9), 0),
                size: Size.infinite,
              ),
            ),
          ),
        ),
        Flexible(flex: 0, child: Txt(d, 14, linha: 19, peso: 600, cor: const Color(0xff24272f))),
      ],
    );
    Widget corte(double antes, double depois, Widget f) => Padding(
      padding: EdgeInsets.only(top: antes),
      child: CustomPaint(
        painter: Pinta((c, z) {
          final p = Paint()..color = const Color(0xffc9cdd6);
          for (final x in fileira(z.width, 7.5)) {
            c.drawRect(Rect.fromLTWH(x - 2.25, 0, 4.5, 1.5), p);
          }
        }, 0),
        child: Padding(padding: EdgeInsets.only(top: depois + 1.5), child: f),
      ),
    );
    final longeDaqui = longe(e.d), venceu = entreDias(Agora.hoje, e.d) < 0;
    return _Objeto(
      forma: _recibo,
      chave: e.feito,
      vivo: vivo,
      pinta: (c, z, p) => c.drawPath(p, Paint()..color = Color(e.feito ? 0xfffbfcfb : 0xffffffff)),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(e.titulo, textAlign: TextAlign.center, style: estiloTitulo(e)),
                corte(
                  13,
                  11,
                  Column(
                    spacing: 6,
                    children: [
                      linha(e.feito ? 'Vencimento' : '${venceu ? 'Venceu' : 'Vence'} $longeDaqui', curtaData(e.d)),
                      if (e.rep != null) linha('Repete', repeteTexto(e.rep!, e.d)),
                    ],
                  ),
                ),
                if (v != null)
                  corte(
                    11,
                    15,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Txt('Total', 14, linha: 19, peso: 500, cor: cinza),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ValorConta(
                              v,
                              tamanho: 40,
                              linha: 34,
                              centavos: 19,
                              cor: e.feito ? const Color(0xff5a606c) : tintaForte,
                              moeda: e.feito ? t.tinta : cinza,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (cod.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 17),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(child: Opacity(opacity: e.feito ? .4 : 1, child: Barras(cod, altura: 36))),
                        if (!e.feito)
                          BotaoCopia('Copiar o código', cod, fundo: const Color(0xffeef0f4), sobre: const Color(0xffe3e6ec)),
                      ],
                    ),
                  ),
                if (!e.feito)
                  Padding(
                    padding: const EdgeInsets.only(top: 17),
                    child: BotaoCartao(
                      'Pagar',
                      () => loja.conclui(e, true),
                      ligado: false,
                      altura: 42,
                      cheio: true,
                      fundo: tintaForte,
                      sobre: const Color(0xff2b2f39),
                    ),
                  ),
              ],
            ),
          ),
          if (e.feito) Positioned.fill(child: Center(child: _Carimbo(() => loja.conclui(e, false)))),
        ],
      ),
    );
  }
}

class _Carimbo extends StatelessWidget {
  const _Carimbo(this.aoTocar);
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) {
    const verde = Color(0xff1f7a4d);
    return Anda(
      alvo: 1,
      // só bate na hora de pagar, não quando o cartão nasce pago
      de: _JaPago.de(context) ? null : 0,
      ms: 340,
      curva: Curves.linear,
      construtor: (_, v) => AnimatedBuilder(
        animation: v,
        builder: (_, f) {
          const c = Cubic(.5, 0, .3, 1);
          final x = v.value, a = c.transform((x / .55).clamp(0, 1)), b = c.transform(((x - .55) / .45).clamp(0, 1));
          final s = x < .55 ? 1.9 + (.94 - 1.9) * a : .94 + .06 * b;
          return Opacity(
            opacity: a,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.translationValues(0, 8, 0)
                ..rotateZ((-3 - 8 * a) * 3.14159265 / 180)
                ..scaleByDouble(s, s, 1, 1),
              child: f,
            ),
          );
        },
        child: Controle(
          rotulo: 'Paga',
          ligado: true,
          raio: 10,
          aoTocar: aoTocar,
          construtor: (_, _) => Container(
            padding: const EdgeInsets.fromLTRB(18.5, 10.5, 18.5, 9.5),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(255, 255, 255, .72),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: verde, width: 3.5),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: verde, width: 1.2, strokeAlign: -5.5),
            ),
            child: const Txt('PAGA', 27, linha: 30, peso: 800, cor: verde, espaco: .05),
          ),
        ),
      ),
    );
  }
}

/// Diz ao carimbo que o cartão já nasceu pago.
class _JaPago extends InheritedWidget {
  const _JaPago({required this.pago, required super.child});
  final bool pago;
  static bool de(BuildContext c) => c.getInheritedWidgetOfExactType<_JaPago>()?.pago ?? true;
  @override
  bool updateShouldNotify(_JaPago v) => false;
}

class ContaComCarimbo extends StatefulWidget {
  const ContaComCarimbo(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  State<ContaComCarimbo> createState() => _ContaComCarimboState();
}

class _ContaComCarimboState extends State<ContaComCarimbo> {
  late bool _antes = widget.e.feito;
  @override
  void didUpdateWidget(ContaComCarimbo v) {
    super.didUpdateWidget(v);
    _antes = v.e.id != widget.e.id ? widget.e.feito : v.e.feito;
  }

  @override
  Widget build(BuildContext context) =>
      _JaPago(pago: _antes, child: ContaCheia(widget.e, widget.loja, vivo: widget.vivo));
}

// ---- restaurante: a toalha, um prato por pessoa e a reserva num cartão branco

class RestauranteCheio extends StatelessWidget {
  const RestauranteCheio(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;

  static Path _toalha(Size z) {
    var p = Path()..addRect((Offset.zero & z).deflate(7));
    final o = Path();
    for (final x in fileira(z.width, 14)) {
      o
        ..addOval(Rect.fromCircle(center: Offset(x, 7), radius: 7))
        ..addOval(Rect.fromCircle(center: Offset(x, z.height - 7), radius: 7));
    }
    for (final y in fileira(z.height, 14)) {
      o
        ..addOval(Rect.fromCircle(center: Offset(7, y), radius: 7))
        ..addOval(Rect.fromCircle(center: Offset(z.width - 7, y), radius: 7));
    }
    return Path.combine(PathOperation.union, p, o);
  }

  @override
  Widget build(BuildContext context) {
    final t = tonsCartao(e.cor), m = mesaPara(e), nome = e.texto('nomeReserva');
    final quem = '$m${nome.isEmpty ? '' : '${m.isEmpty ? 'Em nome de ' : ', em nome de '}$nome'}';
    final l = [
      if (e.texto('local').isNotEmpty) LinhaIcone(iconeLugar, e.texto('local')),
      if (quem.isNotEmpty) LinhaIcone(iconeGente, quem),
    ];
    final reserva = Container(
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 16),
      decoration: BoxDecoration(
        color: branco,
        borderRadius: BorderRadius.circular(5),
        boxShadow: [
          sombraCss(1, 1, .14, const Color(0xff3c1e18)),
          sombraCss(5, 12, .13, const Color(0xff3c1e18)),
        ],
      ),
      child: Tinta(
        t.tinta,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Cabeca(e, quandoCurto(e)),
            if (l.isNotEmpty) ...[const SizedBox(height: 14), Column(spacing: 7, children: l)],
          ],
        ),
      ),
    );
    return _Objeto(
      forma: _toalha,
      chave: (e.cor, e.feito),
      vivo: vivo,
      pinta: (c, z, p) {
        c
          ..drawPath(p, Paint()..color = branco)
          ..save()
          ..clipPath(p);
        xadrez(c, z, t.cheia.withValues(alpha: .29), 12);
        c.restore();
      },
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (_, c) {
            final mesa = MesaPosta(e, vivo: vivo);
            return c.maxWidth + 36 <= 419
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [reserva, const SizedBox(height: 12), Center(child: mesa)],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      Expanded(child: reserva),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: (c.maxWidth - 202).clamp(0, double.infinity)),
                        child: mesa,
                      ),
                    ],
                  );
          },
        ),
      ),
    );
  }
}

// ---- aniversário: o bolo inteiro

const _glace =
    'M0 0h96v22c-5 0-6 3-6 7 0 5-3 8-7 8s-7-3-7-8c0-4-1-7-5-7s-5 2-5 5c0 4-3 7-7 7s-7-3-7-7c0-3-1-5-5-5s-5 3-5 8v4c0 5-3 8-7 8s-7-3-7-8v-5c0-5-1-7-5-7s-5 2-5 4c0 4-3 6-6 6s-6-2-6-6c0-2-2-4-5-4z';

class AniversarioCheio extends StatelessWidget {
  const AniversarioCheio(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final t = tonsCartao(e.cor), tinta = mescla(t.tinta, tintaForte, .86), p = e.texto('presente');
    return Tinta(
      tinta,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            Transform.translate(offset: const Offset(0, 3), child: VelaDoBolo(e, noBolo: true, vivo: vivo)),
            _Objeto(
              forma: (z) => Path()
                ..addPath(caixaPath(Rect.fromLTWH(0, 0, z.width, z.height - 9), tl: 14, tr: 14, br: 7, bl: 7), Offset.zero)
                ..addPath(caixaPath(Rect.fromLTWH(-14, z.height - 9, z.width + 28, 9), tl: 4, tr: 4, br: 9, bl: 9), Offset.zero),
              chave: e.cor,
              vivo: vivo,
              pinta: (c, z, _) {
                final h = z.height - 9, massa = caixaPath(Rect.fromLTWH(0, 0, z.width, h), tl: 14, tr: 14, br: 7, bl: 7);
                c
                  ..drawPath(massa, Paint()..color = t.meio)
                  ..save()
                  ..clipPath(massa)
                  ..drawRect(Rect.fromLTWH(0, h - 20, z.width, 7), Paint()..color = const Color(0xfffff8ec));
                final n = max(1, (z.width / 96).round()), lar = z.width / n, g = Path();
                for (var i = 0; i < n; i++) {
                  g.addPath(
                    caminhoSvg(_glace).transform((Matrix4.translationValues(i * lar, 0, 0)..scaleByDouble(lar / 96, 1, 1, 1)).storage),
                    Offset.zero,
                  );
                }
                c
                  ..clipPath(g)
                  ..drawRect(Offset.zero & z, Paint()..color = const Color(0xfffffdfb));
                for (final (cor, dx, dy, px, py) in [
                  (t.cheia, 20.0, -3.0, 41.0, 25.0),
                  (const Color(0xfff0a83a), 31.0, 9.0, 53.0, 27.0),
                  (const Color(0xff5b9bea), 9.0, 3.0, 47.0, 23.0),
                ]) {
                  for (var x = dx - px / 2; x < z.width + 4; x += px) {
                    for (var y = dy - py / 2; y < 46; y += py) {
                      c.drawCircle(Offset(x, y), 1.9, Paint()..color = cor);
                    }
                  }
                }
                c
                  ..restore()
                  ..drawPath(
                    caixaPath(Rect.fromLTWH(-14, h, z.width + 28, 9), tl: 4, tr: 4, br: 9, bl: 9),
                    Paint()..color = branco,
                  );
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 50, 20, 41),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Cabeca(e, maiuscula(longe(e.d))),
                    if (p.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: LinhaIcone(iconePresente, p)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- prazo: a folhinha de arrancar

class PrazoCheio extends StatefulWidget {
  const PrazoCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  State<PrazoCheio> createState() => _PrazoCheioState();
}

class _PrazoCheioState extends State<PrazoCheio> with SingleTickerProviderStateMixin {
  /// A próxima tarefa se risca primeiro; só depois dá lugar à seguinte.
  late final _some = AnimationController(vsync: this, duration: const Duration(milliseconds: 300))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _marca();
    });
  int? _indo;

  @override
  void dispose() {
    _some.dispose();
    super.dispose();
  }

  void _marca() {
    final i = _indo;
    if (i == null) return;
    setState(() => _indo = null);
    widget.loja.marca(widget.e, i);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e, t = tonsCartao(e.cor), ts = widget.loja.tarefas(e);
    final i = ts.indexWhere((x) => !x.feito), f = ts.where((x) => x.feito).length;
    return LayoutBuilder(
      builder: (_, c) {
        final aperta = c.maxWidth <= 329;
        return _Objeto(
          vivo: widget.vivo,
          chave: (e.cor, e.feito),
          forma: (z) => Path()
            ..addRRect(RRect.fromLTRBR(30, 20, z.width, z.height - 14, const Radius.circular(16)))
            ..addRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(0, (z.height - (aperta ? 116 : 128)) / 2 - .5, aperta ? 88 : 108, aperta ? 116 : 128),
                const Radius.circular(9),
              ),
            ),
          pinta: (c, z, _) => c.drawRRect(
            RRect.fromLTRBR(30, 20, z.width, z.height - 14, const Radius.circular(16)),
            Paint()..color = t.fundo,
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 9),
            child: Row(
              children: [
                Folhinha(e, aperta: aperta),
                Expanded(
                  child: Padding(
                    padding: aperta ? const EdgeInsets.fromLTRB(13, 24, 13, 20) : const EdgeInsets.fromLTRB(17, 26, 18, 22),
                    child: Tinta(
                      t.tinta,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Cabeca(e, e.feito ? 'Entregue' : 'Até ${curtaData(e.df ?? e.d)}', loja: widget.loja, vao: aperta ? 9 : 12),
                          if (ts.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 13),
                              child: Row(
                                spacing: 12,
                                children: [
                                  Expanded(child: Bolinhas(ts, tons: t)),
                                  Txt('$f de ${ts.length}', 13, linha: 18, peso: 600, iguais: true),
                                ],
                              ),
                            ),
                          if (i >= 0 && !e.feito)
                            Padding(
                              padding: const EdgeInsets.only(top: 9),
                              child: Transform.translate(
                                offset: const Offset(0, 0),
                                child: SizedBox(
                                  child: Anda(
                                    key: ValueKey('prox$i'),
                                    alvo: 1,
                                    de: _jaVi(i) ? null : 0,
                                    ms: 300,
                                    curva: const Cubic(.25, 1, .5, 1),
                                    construtor: (_, v) => FadeTransition(
                                      opacity: v,
                                      child: MatrixTransition(
                                        animation: v,
                                        onTransform: (k) => Matrix4.translationValues(0, 12 * (1 - k), 0),
                                        child: LinhaMarcar(
                                          (txt: ts[i].txt, feito: _indo == i),
                                          () {
                                            if (_indo != null) return;
                                            _visto = i;
                                            if (calmo(context)) {
                                              widget.loja.marca(e, i);
                                              return;
                                            }
                                            setState(() => _indo = i);
                                            _some.forward(from: 0);
                                          },
                                          altura: 36,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A última marcada aqui: a que vem depois dela sobe; a primeira já está lá.
  int? _visto;
  bool _jaVi(int i) => _visto == null || _visto == i;
}

class Folhinha extends StatelessWidget {
  const Folhinha(this.e, {super.key, this.aperta = false});
  final Evento e;
  final bool aperta;
  @override
  Widget build(BuildContext context) {
    final n = entreDias(Agora.hoje, e.df ?? e.d), m = n.abs();
    final (a, b, c) = e.feito
        ? ('feito', '', curtaData(e.d))
        : n == 0
        ? ('é', 'hoje', curtaData(e.d))
        : (
            n < 0
                ? 'passou'
                : m == 1
                ? 'falta'
                : 'faltam',
            '$m',
            m == 1 ? 'dia' : 'dias',
          );
    final w = aperta ? 88.0 : 108.0, h = aperta ? 116.0 : 128.0, tam = b.length > 2 ? 34.0 : (aperta ? 50.0 : 62.0);
    return ExcludeSemantics(
      child: CustomPaint(
        painter: Pinta((c, z) {
          final r = Offset.zero & z;
          Path folha(double y, double e) => caixaPath(r.shift(Offset(0, y)).deflate(e), tl: 11 - e, tr: 11 - e, br: 5 - e, bl: 5 - e);
          final cinza = Paint()..color = const Color(0xffc9ccd4), alvo = Paint()..color = branco;
          c
            ..drawPath(folha(6.7, 2), cinza)
            ..drawPath(folha(6, 2), alvo)
            ..drawPath(folha(3.7, 1), cinza)
            ..drawPath(folha(3, 1), alvo)
            ..drawPath(caixaPath(r, tl: 11, tr: 11, br: 5, bl: 5), alvo)
            ..drawPath(
              caixaPath(Rect.fromLTWH(0, 0, z.width, 34), tl: 11, tr: 11),
              Paint()..color = Color(e.feito ? 0xff5d6471 : 0xffc9432f),
            );
          for (final x in [aperta ? 20.0 : 26.0, z.width - (aperta ? 27 : 33)]) {
            final p = RRect.fromRectAndRadius(Rect.fromLTWH(x, -7, 7, 15), const Radius.circular(3.5));
            c
              ..drawRRect(p, Paint()..color = const Color(0xff747b89))
              ..save()
              ..clipRRect(p)
              ..drawRRect(p.shift(const Offset(1.5, 0)), Paint()..color = const Color(0xff3b404b))
              ..restore();
          }
        }, (e.feito, aperta)),
        child: SizedBox(
          width: w,
          height: h,
          child: Column(
            children: [
              Padding(padding: const EdgeInsets.only(top: 11, bottom: 6), child: Txt(a, 14, linha: 17, peso: 700, cor: branco)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Center(
                    child: Anda(
                      key: ValueKey(e.feito),
                      alvo: 1,
                      ms: 340,
                      curva: const Cubic(.3, 1.5, .5, 1),
                      construtor: (_, v) => ScaleTransition(
                        scale: v.drive(Tween(begin: .5, end: 1)),
                        child: e.feito
                            ? Icone(iconeCerto, tamanho: 56, traco: 2.2, cor: const Color(0xff2f8a5b))
                            : Txt(b, tam, linha: 52, peso: 800, espaco: b.length > 2 ? -.035 : -.05, cor: tintaForte, iguais: true),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 10),
                child: Txt(c, 14, linha: 16, peso: 600, cor: const Color(0xff4f5561)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- encomenda: a caixa de papelão

const _cima =
    'M2 28h24M8 22V5M3.5 9.5 8 5l4.5 4.5M20 22V5M15.5 9.5 20 5l4.5 4.5M40 4h14l-1.5 9a5.6 5.6 0 0 1-11 0zM47 18v9M42 28h10';

class EncomendaCheia extends StatelessWidget {
  const EncomendaCheia(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;

  String get _chega => etapaEntrega(e) == 4
      ? 'Entregue'
      : '${entreDias(Agora.hoje, e.d) < 0 ? 'Esperada' : 'Chega'} ${longe(e.d)}';

  @override
  Widget build(BuildContext context) {
    final t = tonsCartao(e.cor), lj = e.texto('loja'), ras = e.texto('rastreio');
    final sub = lj.isEmpty ? _chega : '$lj, ${_chega[0].toLowerCase()}${_chega.substring(1)}';
    return LayoutBuilder(
      builder: (_, cx) => _Objeto(
        vivo: vivo,
        chave: (e.cor, e.feito),
        forma: (z) => Path()
          ..addRRect(RRect.fromLTRBR(0, 10, z.width, z.height, const Radius.circular(5)))
          ..addRect(Rect.fromLTRB(6, 0, z.width - 6, 11)),
        pinta: (c, z, _) {
          final p = Paint(), corpo = RRect.fromLTRBR(0, 10, z.width, z.height, const Radius.circular(5));
          final aba = Paint()..color = mescla(t.cheia, const Color(0xff4a3210), .88), meio = z.width / 2;
          for (final lado in [1.0, -1.0]) {
            c
              ..save()
              ..translate(meio, 0)
              ..scale(lado, 1);
            final w = meio - 3;
            final a = e.feito
                ? [Offset(-w - 2, 0), Offset(-w * .18 - 2, 0), const Offset(-2, 10), Offset(-w + 1, 10)]
                : [Offset(-w + 5, 0), Offset.zero, const Offset(0, 10), Offset(-w, 10)];
            c
              ..drawPath(Path()..addPolygon(a, true), aba)
              ..restore();
          }
          c
            ..drawRRect(corpo, p..color = mescla(t.cheia, branco, .74))
            ..save()
            ..clipRRect(corpo);
          final risca = Paint()..color = const Color.fromRGBO(94, 64, 24, .07);
          for (var x = 0.0; x < z.width; x += 6) {
            c.drawRect(Rect.fromLTWH(x, 10, 1.5, z.height), risca);
          }
          final sob = Rect.fromLTWH(0, 10, z.width, e.feito ? 7 : 5);
          c.drawRect(
            sob,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.fromRGBO(94, 64, 24, e.feito ? .34 : .2), const Color.fromRGBO(94, 64, 24, 0)],
              ).createShader(sob),
          );
          c.restore();
          if (!e.feito) {
            c.drawRect(Rect.fromLTWH(meio - 29, 0, 58, z.height), Paint()..color = const Color.fromRGBO(255, 250, 236, .5));
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(17, 14, 15, 8),
                decoration: BoxDecoration(
                  color: branco,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [sombraCss(1, 2, .24, const Color(0xff503410))],
                ),
                child: Tinta(
                  const Color(0xff4d4436),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Expanded(child: Cabeca(e, sub)),
                          if (ras.isNotEmpty)
                            BotaoCopia('Copiar o rastreio', ras, fundo: const Color(0xfff3efe7), sobre: const Color(0xffeae4d8)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      CaminhoEntrega(
                        e,
                        tons: t,
                        vivo: vivo,
                        aoEscolher: (i) {
                          if (i != etapaEntrega(e)) loja.muda(e, ev: {'etapa': i}, feito: i == 4);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              ExcludeSemantics(
                child: SizedBox(
                  height: 54,
                  child: Row(
                    spacing: 10,
                    children: [
                      CustomPaint(
                        size: const Size(58, 30),
                        painter: Pinta((c, z) => svg(c, _cima, const Color.fromRGBO(90, 64, 20, .72), traco: 2.6), 0),
                      ),
                      const Spacer(),
                      if (ras.isNotEmpty) ...[
                        if (cx.maxWidth > 399)
                          SizedBox(width: 92, child: Barras(ras, altura: 22, cor: const Color.fromRGBO(90, 64, 20, .8))),
                        Flexible(
                          flex: 0,
                          child: Txt(ras, 13, linha: 18, peso: 600, iguais: true, linhas: 1, cor: const Color(0xff5a4014)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- consulta: a prancheta

class ConsultaCheia extends StatelessWidget {
  const ConsultaCheia(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;
  @override
  Widget build(BuildContext context) {
    final t = tonsCartao(e.cor), escuro = mescla(t.cheia, t.tinta, .48);
    final l = [for (final (r, k) in const [('Com', 'quem'), ('Onde', 'local'), ('Levar', 'levar')]) if (e.texto(k).isNotEmpty) (r, e.texto(k))];
    return _Objeto(
      vivo: vivo,
      chave: e.cor,
      forma: (z) => Path()
        ..addRRect(RRect.fromLTRBR(0, 9, z.width, z.height, const Radius.circular(17)))
        ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(z.width / 2 - 49, 0, 98, 20), const Radius.circular(12))),
      pinta: (c, z, _) => c.drawRRect(RRect.fromLTRBR(0, 9, z.width, z.height, const Radius.circular(17)), Paint()..color = escuro),
      child: CustomPaint(
        foregroundPainter: Pinta((c, z) {
          final r = Rect.fromLTWH(z.width / 2 - 49, 0, 98, 35), p = caixaPath(r, tl: 12, tr: 12, br: 6, bl: 6);
          sombraForma(c, p, [(.24, 1.5, 2)], const Color(0xff0a1e1e));
          c
            ..drawPath(
              p,
              Paint()
                ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xffe4e7ec), Color(0xffb3b9c4)],
                ).createShader(r),
            )
            ..drawRect(Rect.fromLTWH(r.left, 23, 98, 1.5), Paint()..color = const Color.fromRGBO(40, 46, 60, .2))
            ..drawCircle(Offset(r.center.dx, 11), 4.3, Paint()..color = escuro);
        }, e.cor),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 27, 11, 11),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 27, 18, 15),
            decoration: BoxDecoration(
              color: branco,
              borderRadius: BorderRadius.circular(7),
              boxShadow: [sombraCss(1, 3, .24, const Color(0xff0a2828))],
            ),
            child: Tinta(
              const Color(0xff4f5561),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Cabeca(e, quandoCurto(e)),
                  if (l.isNotEmpty) const SizedBox(height: 12),
                  for (final (r, v) in l)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xffdfe3e9)))),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          SizedBox(width: 46, child: Txt(r, 14.5, linha: 20, peso: 500)),
                          Expanded(child: Txt(v, 14.5, linha: 20, peso: 600, cor: const Color(0xff24272f))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
