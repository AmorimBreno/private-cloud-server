import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import 'base.dart';

// ---- reunião: um quadro por pessoa. Encerrada, as câmeras apagam

class TelasDaChamada extends StatelessWidget {
  const TelasDaChamada(this.e, {super.key, this.bloco = false, required this.largura, this.altura = 0, this.vivo = false});
  final Evento e;
  final bool bloco, vivo;
  final double largura, altura;

  @override
  Widget build(BuildContext context) {
    final g = [for (final p in e.pessoas) if (p.isNotEmpty) p];
    if (g.isEmpty) return const SizedBox();
    final n = g.length > 4 ? 3 : g.length, t = g.length > 4 ? 4 : n;
    var cols = t == 1 || t == 3 ? t : 2;
    if (!bloco && t == 4 && largura >= 380) cols = 4;
    var mostra = t;
    if (bloco) {
      if (altura < 120 && t == 4) cols = 4;
      if (largura <= 140 && t == 3) cols = 2;
      if (altura < 120 && largura <= 140) {
        cols = t == 1 ? 1 : 2;
        mostra = math.min(t, 2);
      }
    }
    final h = t != 4 ? 84.0 : (largura >= 380 ? 88.0 : 68.0);
    Widget um(int i) {
      final mais = i >= n, k = mais ? null : corDaPessoa(g[i]);
      final fundo = e.feito && !mais ? const Color(0xff4a5260) : k?.meio ?? const Color(0xff2f3541);
      final tinta = e.feito && !mais ? const Color(0xffeef1f5) : k?.tinta ?? const Color(0xffe4e8ef);
      final d = bloco ? 26.0 : (t == 4 ? 34.0 : 42.0);
      final letra = mais && !bloco ? 18.0 : (bloco ? 12.5 : (t == 4 ? 14.0 : 16.0));
      return Anda(
        alvo: 1,
        de: vivo ? 0 : null,
        ms: 360,
        atraso: 160 + i * 80,
        curva: const Cubic(.3, 1.3, .45, 1),
        construtor: (_, v) => FadeTransition(
          opacity: v.drive(prende01),
          child: ScaleTransition(
            scale: v.drive(Tween(begin: .5, end: 1)),
            child: DecoratedBox(
              decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(bloco ? 8 : 15)),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(0, bloco || mais ? 0 : -5),
                    child: Container(
                      width: d,
                      height: d,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bloco || mais ? null : Color.fromRGBO(255, 255, 255, e.feito ? .08 : .62),
                      ),
                      child: Txt(mais ? '+${g.length - n}' : inicial(g[i]), letra, linha: letra, peso: 700, cor: tinta, espaco: -.01),
                    ),
                  ),
                  if (!bloco && !mais)
                    Positioned(
                      left: 9,
                      right: 6,
                      bottom: 6,
                      child: Txt(primeiroNome(g[i]), 13, linha: 16, peso: 600, cor: tinta, linhas: 1),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final vao = bloco ? 4.0 : 6.0;
    final linhas = [
      for (var a = 0; a < mostra; a += cols)
        Row(
          spacing: vao,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var k = a; k < a + cols; k++) Expanded(child: k < mostra ? um(k) : const SizedBox())],
        ),
    ];
    return Semantics(
      label: g.join(', '),
      image: true,
      excludeSemantics: true,
      child: bloco
          ? Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 84),
                child: Column(spacing: vao, children: [for (final l in linhas) Expanded(child: l)]),
              ),
            )
          : Column(spacing: vao, children: [for (final l in linhas) SizedBox(height: h, child: l)]),
    );
  }
}

// ---- restaurante: um prato por pessoa

String mesaPara(Evento e) {
  final n = e.numero('mesa');
  if (n != null && n != 0) return 'Mesa para ${n % 1 == 0 ? n.toInt() : n}';
  return e.pessoas.isNotEmpty ? 'Com ${juntaNomes(e.pessoas)}' : '';
}

class MesaPosta extends StatelessWidget {
  const MesaPosta(this.e, {super.key, this.max = 12, this.alturaMax, this.vivo = false});
  final Evento e;
  final int max;
  final double? alturaMax;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final p = [for (final x in e.pessoas) if (x.isNotEmpty) x], eu = e.texto('nomeReserva');
    final g = eu.isNotEmpty && !p.contains(eu) ? [eu, ...p] : p;
    final mesa = e.numero('mesa');
    final total = math.max(1, mesa != null && mesa != 0 ? mesa.round() : math.max(2, g.length));
    final n = math.min(total, max), larga = n <= 6, cw = larga ? 84.0 : 58.0, cols = n <= 3 ? n : (n / 2).ceil();
    const ch = 64.0;
    final z = Size(cols * cw, (n / cols).ceil() * ch);
    return Semantics(
      label: 'Mesa para $total',
      image: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: z.width, maxHeight: alturaMax ?? double.infinity),
        child: AspectRatio(
          aspectRatio: z.aspectRatio,
          child: Anda(
            alvo: 1,
            de: vivo ? 0 : null,
            ms: 120.0 + n * 60 + 320,
            curva: Curves.linear,
            construtor: (_, v) => CustomPaint(
              painter: Pinta((c, s) {
                c.scale(s.width / z.width);
                final agora = v.value * (120 + n * 60 + 320);
                for (var i = 0; i < n; i++) {
                  final l = i ~/ cols, q = l > 0 ? n - cols : cols;
                  final x = (z.width - q * cw) / 2 + (i % cols + .5) * cw, y = (l + .5) * ch;
                  final k = ((agora - 120 - i * 60) / 320).clamp(0.0, 1.0);
                  if (k == 0) continue;
                  final m = const Cubic(.3, 1.2, .4, 1).transform(k);
                  c
                    ..save()
                    ..translate(x, y)
                    ..scale(1.18 - .18 * m);
                  _lugar(c, larga, i < g.length ? g[i] : null, m.clamp(0, 1));
                  c.restore();
                }
              }, (e.pessoas.join('|'), eu, total), repaint: v),
            ),
          ),
        ),
      ),
    );
  }

  static void _lugar(Canvas c, bool talheres, String? quem, double a) {
    Color op(Color x) => x.withValues(alpha: x.a * a);
    if (talheres) {
      svg(c, 'M-36-17v8a4 4 0 0 0 8 0v-8M-32-17v35M34 18v-36c-5 2-6 9-6 15 0 3 2 4 6 4', op(const Color(0xff565d6b)), traco: 2.6);
    }
    final t = quem == null ? null : corDaPessoa(quem);
    c
      ..drawCircle(const Offset(0, 1.5), 23.5, Paint()..color = op(const Color.fromRGBO(70, 30, 24, .17)))
      ..drawCircle(Offset.zero, 23.5, Paint()..color = op(branco))
      ..drawCircle(
        Offset.zero,
        23.5,
        Paint()
          ..color = op(const Color.fromRGBO(70, 40, 34, .16))
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8,
      )
      ..drawCircle(Offset.zero, 15.5, Paint()..color = op(t?.meio ?? const Color(0xfff4f2ef)));
    if (t == null) return;
    final p = TextPainter(
      text: TextSpan(text: inicial(quem!), style: figtree(14, peso: 700, cor: op(t.tinta))),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(c, Offset(-p.width / 2, 4.8 - p.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
    p.dispose();
  }
}

// ---- aniversário: a idade é a própria vela, que acende e apaga

class VelaDoBolo extends StatefulWidget {
  const VelaDoBolo(this.e, {super.key, this.noBolo = false, this.vivo = false});
  final Evento e;
  final bool noBolo, vivo;

  static final _acesas = <String, bool>{};
  @override
  State<VelaDoBolo> createState() => _VelaDoBoloState();
}

class _VelaDoBoloState extends State<VelaDoBolo> with SingleTickerProviderStateMixin {
  late bool _on = VelaDoBolo._acesas[widget.e.id] ?? (widget.e.d == Agora.hoje || widget.vivo);
  late final _treme = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  bool _nasceu = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nasceu) return;
    _nasceu = true;
    if (widget.vivo) {
      VelaDoBolo._acesas[widget.e.id] = true;
      _on = true;
      if (!calmo(context)) _treme.forward();
    }
  }

  @override
  void dispose() {
    _treme.dispose();
    super.dispose();
  }

  /// `pa-treme`: a chama balança duas vezes e para.
  double _balanco(double t) {
    if (t <= 0 || t >= 1) return 0;
    const q = [(0.0, 0.0), (.25, -4.0), (.6, 3.0), (.82, -1.5), (1.0, 0.0)];
    final p = (t * 2) % 1;
    for (var i = 1; i < q.length; i++) {
      if (p <= q[i].$1) {
        final k = Curves.easeInOut.transform((p - q[i - 1].$1) / (q[i].$1 - q[i - 1].$1));
        return q[i - 1].$2 + (q[i].$2 - q[i - 1].$2) * k;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e, t = tonsCartao(e.cor), i = e.idade;
    final digitos = i == null || i < 0 ? null : '$i'.split('');
    final ap = mescla(t.cheia, t.tinta, .82), claro = mescla(ap, branco, .78);
    final fonte = widget.noBolo ? 74.0 : 84.0, alto = widget.noBolo ? 58.0 : 62.0;
    Widget chama(int k) => Anda(
      alvo: _on ? 1 : 0,
      de: widget.vivo ? 0 : null,
      ms: _on ? 500 : 160,
      atraso: _on ? k * 110 + (widget.vivo ? 320 : 0) : 0,
      curva: _on ? const Cubic(.3, 1.7, .5, 1) : Curves.easeIn,
      construtor: (_, v) => CustomPaint(
        size: const Size(17, 24),
        painter: Pinta((c, z) {
          final s = v.value;
          if (s <= 0) return;
          c
            ..translate(8.5, 24)
            ..rotate(_balanco(_treme.value) * math.pi / 180)
            ..scale(s)
            ..translate(-8.5, -24)
            ..scale(.85, 24 / 28);
          svg(c, 'M10 27C3.5 27 1 22.5 1 18 1 11 8 8 10 1c2 7 9 10 9 17 0 4.5-2.5 9-9 9z', const Color(0xfff4a43c));
          svg(c, 'M10 26c-3.5 0-5-2.3-5-4.8 0-3.6 3.7-5 5-9 1.3 4 5 5.4 5 9 0 2.5-1.5 4.8-5 4.8z', const Color(0xffffe59a));
        }, 0, repaint: Listenable.merge([v, _treme])),
      ),
    );
    ui.Shader listras(Rect r) {
      const g = 118 * math.pi / 180;
      final d = Offset(math.sin(g), -math.cos(g));
      return ui.Gradient.linear(
        r.topLeft,
        r.topLeft + d * 20,
        [ap, ap, claro, claro],
        const [0, .55, .55, 1],
        TileMode.repeated,
      );
    }

    final pecas = [
      for (final (k, d) in (digitos ?? [' ']).indexed)
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (digitos == null)
              Container(
                width: widget.noBolo ? 13 : 20,
                height: widget.noBolo ? 54 : 58,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: CustomPaint(
                  painter: Pinta(
                    (c, z) => c.drawRRect(
                      RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(6)),
                      Paint()..shader = listras(Offset.zero & z),
                    ),
                    t.cheia,
                  ),
                ),
              )
            else
              SizedBox(
                height: alto,
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: listras,
                  child: Text(
                    d,
                    textScaler: TextScaler.noScaling,
                    style: figtree(fonte, peso: 800, altura: alto / fonte, espaco: -.035),
                  ),
                ),
              ),
            Positioned.fill(
              child: Align(
                alignment: Alignment.topCenter,
                child: Transform.translate(
                  offset: const Offset(0, -8),
                  child: Container(width: 2.5, height: 9, decoration: BoxDecoration(color: t.tinta, borderRadius: BorderRadius.circular(2))),
                ),
              ),
            ),
            Positioned.fill(
              child: Align(alignment: Alignment.topCenter, child: Transform.translate(offset: const Offset(0, -29), child: chama(k))),
            ),
          ],
        ),
    ];
    return Controle(
      rotulo: 'Vela${digitos == null ? '' : ' de $i ${i == 1 ? 'ano' : 'anos'}'}',
      ligado: _on,
      raio: 8,
      escala: .97,
      aoTocar: () => setState(() => VelaDoBolo._acesas[e.id] = _on = !_on),
      construtor: (_, _) => Padding(
        padding: EdgeInsets.fromLTRB(2, widget.noBolo ? 28 : 30, 2, 0),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 1, children: pecas),
      ),
    );
  }
}

// ---- treino: a distância e o mapa visto de cima

class Distancia extends StatelessWidget {
  const Distancia(this.km, {super.key, required this.tamanho, required this.linha, required this.cor, required this.unidade, this.corUnidade});
  final num km;
  final double tamanho, linha, unidade;
  final Color cor;
  final Color? corUnidade;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: linha,
    child: OverflowBox(
      fit: OverflowBoxFit.deferToChild,
      maxHeight: double.infinity,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 6,
        children: [
          Txt('$km'.replaceAll('.', ',').replaceFirst(RegExp(r',0$'), ''), tamanho, linha: linha, peso: 700, espaco: -.045, cor: cor),
          Txt('km', unidade, linha: unidade, peso: 700, espaco: -.01, cor: corUnidade),
        ],
      ),
    ),
  );
}

const _voltas = [
  'M10 62C14 34 30 14 50 18s16 34 36 38 26-14 28-28 18-18 30-8',
  'M12 20c20-10 38-4 40 12s-20 18-16 30 30 8 44-6 14-34 32-38 30 8 30 24',
  'M10 44c8-20 22-30 34-22s6 32 22 40 26-10 26-24 14-24 28-18 22 18 26 34',
];
const _pista = 'M52 12h52a28 28 0 0 1 0 56H52a28 28 0 0 1 0-56z';

/// Ruas, um lago e as praças; o percurso é a única coisa forte. Feito, ele
/// fica cheio; por fazer, pontilhado.
class MapaDoTreino extends StatelessWidget {
  const MapaDoTreino(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;

  @override
  Widget build(BuildContext context) => Anda(
    alvo: e.feito ? 1 : 0,
    de: vivo && e.feito ? 0 : null,
    ms: !e.feito
        ? 0
        : vivo
        ? 1100
        : 420,
    atraso: vivo ? 150 : 0,
    curva: const Cubic(.45, 0, .2, 1),
    construtor: (_, v) => RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: Pinta((c, z) => _pinta(c, z, v.value), (e.id, e.titulo, e.texto('local'), e.feito), repaint: v),
      ),
    ),
  );

  void _pinta(Canvas c, Size z, double feito) {
    final pista = RegExp('pista|400|tiro', caseSensitive: false).hasMatch('${e.texto('local')} ${e.titulo}');
    final s = sorte(e.nid ?? e.titulo), h = s % 3, qual = pista ? _pista : _voltas[s % 3];
    c
      ..save()
      ..clipRect(Offset.zero & z)
      ..drawRect(Offset.zero & z, Paint()..color = const Color(0xffe7eddc));
    final k = math.max(z.width / 400, z.height / 150);
    c
      ..translate((z.width - 400 * k) / 2, (z.height - 150 * k) / 2)
      ..scale(k);
    const claro = Color.fromRGBO(255, 255, 255, .8);
    if (pista) {
      svg(c, 'M-10 26 410 4M-10 146 410 132', branco, traco: 9, redondo: false);
      RRect r(double x, double y, double w, double h) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(h / 2));
      final linha = Paint()
        ..color = claro
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      c
        ..drawRRect(r(92, 9, 216, 132), Paint()..color = const Color(0xffd9785c))
        ..drawRRect(r(99, 16, 202, 118), linha)
        ..drawRRect(r(106, 23, 188, 104), linha)
        ..drawRRect(r(123, 40, 154, 70), Paint()..color = const Color(0xffbcdca6))
        ..drawRRect(r(123, 40, 154, 70), linha)
        ..drawLine(const Offset(200, 40), const Offset(200, 110), linha)
        ..drawCircle(const Offset(200, 75), 13, linha);
    } else {
      c.save();
      if (h == 1) {
        c
          ..translate(400, 0)
          ..scale(-1, 1);
      } else if (h == 2) {
        c
          ..translate(0, 150)
          ..scale(1, -1);
      }
      svg(c, 'M-10-10H92L70 60-10 74zM300-10h120v66l-104 14zM250 96l160-16v80H232z', const Color(0xffcbe3b9));
      svg(c, 'M150 96c14-16 52-14 62 2s-6 34-34 34-42-20-28-36z', const Color(0xffaed6ee));
      svg(c, 'M-10 84 410 62M92-10 58 160M286-10l-54 170M322-10l22 170M-10 128l250-14', branco, traco: 9, redondo: false);
      svg(c, 'M-10 32 296 14M140-10l-22 170', branco, traco: 5, redondo: false);
      c.restore();
    }
    if (pista) {
      c
        ..translate(76.8, 11.8)
        ..scale(1.58);
    } else {
      c
        ..translate(98, 23)
        ..scale(1.3);
    }
    svg(c, qual, branco, traco: 9);
    final (cheio, pontos) = _trechos(qual);
    final tinta = Paint()
      ..color = const Color(0xffe8542f)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (e.feito) {
      c.drawPath(feito >= 1 ? caminhoSvg(qual) : cheio.extractPath(0, cheio.length * feito), tinta);
    } else {
      c.drawPath(pontos, tinta);
    }
    final a = cheio.getTangentForOffset(0)!.position, b = cheio.getTangentForOffset(cheio.length)!.position;
    final aro = Paint()
      ..color = tintaForte
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6;
    c
      ..drawCircle(a, 5, Paint()..color = branco)
      ..drawCircle(a, 5, aro);
    if (!pista) {
      c
        ..drawCircle(b, 5, Paint()..color = tintaForte)
        ..drawCircle(b, 5, aro);
    }
    c.restore();
  }

  static final _guarda = <String, (ui.PathMetric, Path)>{};
  static (ui.PathMetric, Path) _trechos(String d) => _guarda[d] ??= () {
    final m = caminhoSvg(d).computeMetrics().first, p = Path();
    for (var x = 0.0; x < 1; x += .044) {
      p.addPath(m.extractPath(x * m.length, math.min(1, x + .018) * m.length), Offset.zero);
    }
    return (m, p);
  }();
}

// ---- conta

class ValorConta extends StatelessWidget {
  const ValorConta(this.v, {super.key, required this.tamanho, required this.linha, required this.centavos, required this.cor, required this.moeda});
  final num v;
  final double tamanho, linha, centavos;
  final Color cor, moeda;
  @override
  Widget build(BuildContext context) {
    final p = reais(v).split('\u00a0').last.split(',');
    return Semantics(
      label: reais(v),
      excludeSemantics: true,
      child: SizedBox(
        height: linha,
        child: OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          maxHeight: double.infinity,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Txt('R\$', centavos, linha: centavos, peso: 700, espaco: -.02, cor: moeda),
              const SizedBox(width: 6),
              Txt(p[0], tamanho, linha: linha, peso: 700, espaco: -.035, cor: cor, linhas: 1),
              Txt(',${p[1]}', centavos, linha: centavos, peso: 700, espaco: -.02, cor: cor),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- prazo: uma bolinha por tarefa

class Bolinhas extends StatelessWidget {
  const Bolinhas(this.tarefas, {super.key, this.tamanho = 16, required this.tons});
  final List<Tarefa> tarefas;
  final double tamanho;
  final Tons tons;
  @override
  Widget build(BuildContext context) {
    final f = tarefas.where((t) => t.feito).length, n = math.min(tarefas.length, 14);
    final k = tarefas.length > 14 ? (f / tarefas.length * 14).round() : f;
    return Semantics(
      label: '$f de ${tarefas.length} tarefas prontas',
      image: true,
      child: Wrap(
        spacing: 3,
        runSpacing: 3,
        children: [
          for (var i = 0; i < n; i++)
            Anda(
              alvo: i < k ? 1 : 0,
              ms: 360,
              curva: Curves.easeOut,
              construtor: (_, v) => CustomPaint(
                size: Size.square(tamanho),
                painter: Pinta((c, z) {
                  final x = v.value, pulo = i < k && x < 1 ? (x < .55 ? .55 + .67 * x / .55 : 1.22 - .22 * (x - .55) / .45) : 1.0;
                  c.drawCircle(
                    z.center(Offset.zero),
                    z.width / 2 * pulo,
                    Paint()..color = Color.lerp(tons.meio, tons.cheia, x)!,
                  );
                }, (tons, i < k), repaint: v),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- encomenda: a caixa anda pelo caminho

const etapasEntrega = ['Postado', 'A caminho', 'Saiu para entrega', 'Entregue'];
int etapaEntrega(Evento e) => e.feito ? 4 : (e.numero('etapa') ?? 1).round().clamp(1, 4);

void pintaCaixote(Canvas c, Size z, Tons t) {
  c
    ..save()
    ..scale(z.width / 64);
  svg(c, 'M32 7 55 18v28L32 57 9 46V18z', t.cheia);
  svg(c, 'M32 7 55 18 32 29 9 18z', t.meio);
  svg(c, 'M32 29v28l23-11V18z', t.tinta.withValues(alpha: .28));
  svg(c, 'M20 12.7 43 23.8v9l-5.5 2.6v-9L14.7 15.3z', branco);
  c.restore();
}

class CaminhoEntrega extends StatelessWidget {
  const CaminhoEntrega(this.e, {super.key, required this.tons, this.aoEscolher, this.vivo = false});
  final Evento e;
  final Tons tons;

  /// Com ele, cada etapa vira um botão que leva a caixa até lá.
  final ValueChanged<int>? aoEscolher;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final n = etapaEntrega(e), botoes = aoEscolher != null;
    return Anda(
      alvo: (n - 1) / 3,
      de: vivo ? 0 : null,
      ms: vivo ? 900 : 600,
      atraso: vivo ? 200 : 0,
      curva: const Cubic(.4, .1, .2, 1),
      construtor: (_, v) => SizedBox(
        height: botoes ? 66 : 37,
        child: LayoutBuilder(
          builder: (_, c) {
            final w = c.maxWidth, curso = w - 34, y = botoes ? 29.5 : 18.5;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: Pinta((c, z) {
                      final r = Rect.fromLTWH(17, y - 2.5, curso, 5);
                      c
                        ..drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = tons.meio)
                        ..drawRRect(
                          RRect.fromRectAndRadius(Rect.fromLTWH(17, y - 2.5, curso * v.value, 5), const Radius.circular(3)),
                          Paint()..color = tons.cheia,
                        );
                    }, (tons, botoes), repaint: v),
                  ),
                ),
                if (botoes)
                  for (var i = 0; i < 4; i++) _etapa(i, n, w),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: Pinta((c, z) {
                        c
                          ..save()
                          ..translate(curso * v.value, botoes ? 10 : 0);
                        pintaCaixote(c, const Size.square(34), tons);
                        c.restore();
                      }, (tons, botoes), repaint: v),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _etapa(int i, int n, double w) {
    final x = 17 + (w - 34) * i / 3, atual = i + 1 == n;
    final nome = Txt(etapasEntrega[i], 13, linha: 17, peso: atual ? 700 : 500, cor: atual ? tintaForte : null, linhas: 1);
    final largo = w < 440 - 63 ? 44.0 : 130.0;
    final esq = i == 0
        ? 0.0
        : i == 3
        ? w - largo
        : x - largo / 2;
    return Positioned(
      left: esq,
      top: 0,
      bottom: 0,
      width: largo,
      child: Controle(
        rotulo: etapasEntrega[i],
        ligado: atual,
        raio: 8,
        aoTocar: () => aoEscolher!(i + 1),
        construtor: (_, c) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: Pinta((k, z) {
                  final m = Offset(x - esq, 29.5), r = 6.5 * (1 + .25 * c.sobre);
                  k
                    ..drawCircle(m, r, Paint()..color = branco)
                    ..drawCircle(
                      m,
                      r - 1.75,
                      Paint()
                        ..color = i + 1 < n ? tons.cheia : tons.meio
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 3.5,
                    );
                }, (n, tons), repaint: c.muda),
              ),
            ),
            // estreito, só o nome da etapa atual aparece
            if (w >= 440 - 63 || atual)
              Positioned(
                top: 48,
                left: 0,
                right: 0,
                child: OverflowBox(
                  fit: OverflowBoxFit.deferToChild,
                  maxWidth: 200,
                  alignment: i == 0
                      ? Alignment.topLeft
                      : i == 3
                      ? Alignment.topRight
                      : Alignment.topCenter,
                  child: nome,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
