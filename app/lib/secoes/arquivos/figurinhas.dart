import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../movimento/pecas/pecas.dart';
import 'arte.dart';

/// Uma figurinha colada na pasta que está sendo criada.
class Colada {
  Colada(this.id, this.nome, this.x, this.y, this.giro);
  final int id;
  final String nome;
  double x, y;
  final double giro;

  /// Sobe a cada vez que ela é colada de novo.
  int vez = 0;
  bool saindo = false;
}

/// Onde a próxima cai: um dos três lugares, ou o ponto mais longe das outras.
(double, double, double) lugarLivre(Iterable<Colada> ja) {
  double d((double, double, double) s) =>
      ja.fold(999, (m, p) => math.min(m, math.sqrt(math.pow(p.x - s.$1, 2) + math.pow(p.y - s.$2, 2))));
  const lugares = [(62.0, 102.0, -8.0), (112.0, 134.0, 5.0), (164.0, 106.0, 9.0)];
  for (final l in lugares) {
    if (d(l) > 40) return l;
  }
  var melhor = lugares.first;
  for (var x = 42.0; x <= 178; x += 8) {
    for (var y = 78.0; y <= 148; y += 10) {
      if (d((x, y, 0)) > d(melhor)) melhor = (x, y, x > 110 ? 7 : -7);
    }
  }
  return melhor;
}

double _trecho(double t, List<(double, double)> chaves, Curve curva) {
  for (var i = 1; i < chaves.length; i++) {
    final (a, va) = chaves[i - 1];
    final (b, vb) = chaves[i];
    if (t <= b) return va + (vb - va) * curva.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
  }
  return chaves.last.$2;
}

/// A onda e a vaga se repetem a cada 5,2 s.
double _ciclo(double s, double atraso) => s < atraso ? 0 : ((s - atraso) / 5.2) % 1;

/// `perspective(260px) rotateX() translateY() rotate() scale()` em torno de [centro].
Matrix4 _vira(Offset centro, double grausX, double dy, double giro, double escala) =>
    Matrix4.translationValues(centro.dx, centro.dy, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 260))
      ..rotateX(grausX * math.pi / 180)
      ..translateByDouble(0, dy, 0, 1)
      ..rotateZ(giro * math.pi / 180)
      ..scaleByDouble(escala, escala, 1, 1)
      ..translateByDouble(-centro.dx, -centro.dy, 0, 1);

Matrix4 _cola(double t, Offset c) => _vira(
  c,
  _trecho(t, const [(0, -60), (.55, 14), (.78, -4), (1, 0)], Curves.easeOut),
  0,
  0,
  _trecho(t, const [(0, 1.35), (.55, .92), (.78, 1.04), (1, 1)], Curves.easeOut),
);

/// `peel`: vira para cima e some. Usada também pelo que é solto fora.
Matrix4 descola(double t, Offset c) => _vira(
  c,
  _trecho(t, const [(0, 0), (.45, 48), (1, 75)], Curves.easeIn),
  _trecho(t, const [(0, 0), (.45, -6), (1, -30)], Curves.easeIn),
  _trecho(t, const [(0, 0), (.45, 0), (1, 12)], Curves.easeIn),
  _trecho(t, const [(0, 1), (.45, 1.06), (1, 1.15)], Curves.easeIn),
);
double somePeel(double t) => _trecho(t, const [(0, 1), (.45, 1), (1, 0)], Curves.easeIn);

/// A figurinha na pasta: cola com um baque e um anel, sai descolando.
class FigurinhaColada extends StatefulWidget {
  const FigurinhaColada({
    super.key,
    required this.dado,
    required this.vez,
    required this.saindo,
    required this.escondida,
    required this.aoTocar,
    required this.aoSair,
  });
  final Colada dado;
  final int vez;
  final bool saindo, escondida;
  final VoidCallback aoTocar, aoSair;

  @override
  State<FigurinhaColada> createState() => _FigurinhaColadaState();
}

class _FigurinhaColadaState extends State<FigurinhaColada> with TickerProviderStateMixin {
  // O anel dura mais que a figurinha: 620 e 500 ms.
  late final _entra = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late final _sai = AnimationController(vsync: this, duration: const Duration(milliseconds: 420))
    ..addStatusListener((s) {
      if (s.isCompleted) widget.aoSair();
    });
  bool _armou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_armou) return;
    _armou = true;
    _cola2();
  }

  void _cola2() => calmo(context) ? _entra.value = 1 : _entra.forward(from: 0);

  @override
  void didUpdateWidget(FigurinhaColada v) {
    super.didUpdateWidget(v);
    if (v.vez != widget.vez) _cola2();
    if (widget.saindo && !v.saindo) calmo(context) ? _sai.value = 1 : _sai.forward();
  }

  @override
  void dispose() {
    _entra.dispose();
    _sai.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.dado, giro = f.giro * math.pi / 180;
    return Opacity(
      opacity: widget.escondida ? 0 : 1,
      child: Transform.rotate(
        angle: giro,
        child: Clicavel(
          rotulo: 'Retirar ${ArteArquivos.figurinhas[f.nome]}',
          raio: 16,
          escala: 1,
          aoTocar: widget.aoTocar,
          construtor: (_, _) => SizedBox.square(
            dimension: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Movido(
                  repinta: Listenable.merge([_entra, _sai]),
                  opacidade: () {
                    if (_sai.value > 0) return somePeel(_sai.value);
                    final t = (_entra.value * 620 / 500).clamp(0.0, 1.0);
                    return _trecho(t, const [(0, .4), (.55, 1), (1, 1)], Curves.easeOut);
                  },
                  transforma: (_) {
                    const topo = Offset(32, 0);
                    if (_sai.value > 0) return descola(_sai.value, topo);
                    final t = (_entra.value * 620 / 500).clamp(0.0, 1.0);
                    return t == 1 ? null : _cola(t, topo);
                  },
                  child: RepaintBoundary(
                    child: RawImage(
                      image: ArteArquivos.figurinha(f.nome),
                      width: 64,
                      height: 64,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Anel(_entra)))),
                Positioned(
                  right: -3,
                  top: -3,
                  child: Transform.rotate(angle: -giro, child: const _Xis()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Anel extends CustomPainter {
  const _Anel(this.t) : super(repaint: t);
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size s) {
    final v = t.value;
    final op = _trecho(v, const [(0, 0), (.4, 0), (.48, .55), (1, 0)], Curves.easeOut);
    if (op <= 0) return;
    final e = _trecho(v, const [(0, .5), (.4, .5), (1, 1.7)], Curves.easeOut);
    canvas.drawCircle(
      s.center(Offset.zero),
      (s.width / 2 - 1.5) * e,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * e
        ..color = const Color(0xfff6c445).withValues(alpha: op),
    );
  }

  @override
  bool shouldRepaint(_Anel v) => v.t != t;
}

class _Xis extends StatelessWidget {
  const _Xis();
  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color.fromRGBO(255, 255, 255, .92),
      boxShadow: [sombraCss(1, 5, .28)],
    ),
    child: const Icone(Icones.casca60, tamanho: 10, cor: Cores.tinta),
  );
}

/// O lugar vago na pasta, tracejado, que respira de vez em quando.
class Vaga extends StatelessWidget {
  const Vaga({super.key, required this.relogio, required this.giro});

  /// Segundos desde que o diálogo abriu.
  final ValueListenable<double> relogio;
  final double giro;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Movido(
      repinta: relogio,
      opacidade: () => _trecho(_ciclo(relogio.value, 1.2), const [(0, .55), (.7, .55), (.8, 1), (1, .55)], curvaEase),
      transforma: (s) {
        final e = _trecho(_ciclo(relogio.value, 1.2), const [(0, 1), (.7, 1), (.8, 1.07), (1, 1)], curvaEase);
        return e == 1 ? null : matrizCss(sx: e, centro: s.center(Offset.zero));
      },
      // O limite faz a opacidade virar camada já dentro da escala do palco.
      child: RepaintBoundary(
        child: Transform.rotate(
          angle: giro * math.pi / 180,
          child: const CustomPaint(size: Size(64, 64), painter: _Tracejado()),
        ),
      ),
    ),
  );
}

class _Tracejado extends CustomPainter {
  const _Tracejado();
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(const Rect.fromLTWH(9, 9, 46, 46), const Radius.circular(14));
    canvas.drawRRect(r, Paint()..color = const Color.fromRGBO(255, 255, 255, .35));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Cores.apagado;
    // Começa onde o SVG começa o retângulo: em cima, depois do canto.
    final m = (Path()
          ..moveTo(23, 9)
          ..lineTo(41, 9)
          ..arcToPoint(const Offset(55, 23), radius: const Radius.circular(14))
          ..lineTo(55, 41)
          ..arcToPoint(const Offset(41, 55), radius: const Radius.circular(14))
          ..lineTo(23, 55)
          ..arcToPoint(const Offset(9, 41), radius: const Radius.circular(14))
          ..lineTo(9, 23)
          ..arcToPoint(const Offset(23, 9), radius: const Radius.circular(14)))
        .computeMetrics()
        .first;
    for (var d = 0.0; d < m.length; d += 11) {
      canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
    }
    canvas
      ..drawLine(const Offset(32, 26), const Offset(32, 38), p)
      ..drawLine(const Offset(26, 32), const Offset(38, 32), p);
  }

  @override
  bool shouldRepaint(_Tracejado v) => false;
}

/// Um botão da bandeja. Os três primeiros se levantam em onda ([relogio]) para
/// mostrar que dá para pegar.
class BotaoFigurinha extends StatefulWidget {
  const BotaoFigurinha({super.key, required this.nome, required this.aoTocar, this.relogio, this.atraso = 0});
  final String nome;
  final VoidCallback aoTocar;
  final ValueListenable<double>? relogio;

  /// Em segundos.
  final double atraso;

  @override
  State<BotaoFigurinha> createState() => _BotaoFigurinhaState();
}

class _BotaoFigurinhaState extends State<BotaoFigurinha> with SingleTickerProviderStateMixin {
  late final _sobre = TransicoesCss(this, [Transicao(duracao: 200)]);

  @override
  void dispose() {
    _sobre.dispose();
    super.dispose();
  }

  Matrix4? _transforma(Size s) {
    final base = Offset(s.width / 2, s.height * .9), v = _sobre[0];
    if (v > 0) return matrizCss(dy: -4 * v, graus: -4 * v, centro: base);
    final r = widget.relogio;
    if (r == null) return null;
    final t = _ciclo(r.value, widget.atraso);
    if (t < .66) return null;
    const c = curvaEase;
    return matrizCss(
      dy: _trecho(t, const [(0, 0), (.66, 0), (.72, -9), (.8, -7), (.88, 0), (.92, -2), (1, 0)], c),
      graus: _trecho(t, const [(0, 0), (.66, 0), (.72, -7), (.8, 4), (.88, 0), (1, 0)], c),
      sx: _trecho(t, const [(0, 1), (.66, 1), (.72, 1.08), (.8, 1.06), (.88, 1), (1, 1)], c),
      centro: base,
    );
  }

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Colar ${ArteArquivos.figurinhas[widget.nome]}',
    raio: 16,
    escala: 1,
    aoTocar: widget.aoTocar,
    aoApontar: (s) => _sobre.vai(0, s ? 1 : 0, seco: calmo(context)),
    construtor: (_, _) => CustomPaint(
      painter: const SombraFora(16, 1, 4, .14),
      child: Container(
      height: 74,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color.fromRGBO(255, 255, 255, .6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color.fromRGBO(255, 255, 255, .95)),
      ),
      child: Movido(
        repinta: Listenable.merge([_sobre, widget.relogio]),
        transforma: _transforma,
        child: RawImage(
          image: ArteArquivos.figurinha(widget.nome),
          width: 58,
          height: 58,
          filterQuality: FilterQuality.medium,
        ),
      ),
    ),
    ),
  );
}

/// `box-shadow` atrás de um fundo translúcido: não aparece por baixo dele.
class SombraFora extends CustomPainter {
  const SombraFora(this.raio, this.y, this.desfoque, this.alfa, [this.cor = Cores.sombra]);
  final double raio, y, desfoque, alfa;
  final Color cor;
  @override
  void paint(Canvas canvas, Size size) => pintaSombraFora(
    canvas,
    RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio)),
    [sombraCss(y, desfoque, alfa, cor)],
  );
  @override
  bool shouldRepaint(SombraFora v) => v.raio != raio || v.alfa != alfa || v.cor != cor;
}
