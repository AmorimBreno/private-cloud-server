import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../cena/lente.dart';
import '../../../cena/obra.dart';

/// As duas medidas do livro deitado: embaixo de um livro da estante e no
/// controle da prateleira aberta.
class MedidaDasFolhas {
  const MedidaDasFolhas._({
    required this.capa,
    required this.folga,
    required this.y0,
    required this.y1,
    required this.passo,
    required this.traco,
    required this.sobra,
    required this.cantos,
    required this.lidas,
    required this.riscoLido,
    required this.riscoFalta,
    required this.forcaLido,
    required this.sombra,
  });

  static const estante = MedidaDasFolhas._(
    capa: 3,
    folga: 1,
    y0: 3,
    y1: 19,
    passo: 2.6,
    traco: .7,
    sobra: 2,
    cantos: (2, 0),
    lidas: .42,
    riscoLido: .25,
    riscoFalta: .36,
    forcaLido: .6,
    sombra: [
      (0, Color.fromRGBO(30, 20, 10, .2)),
      (.35, Color.fromRGBO(30, 20, 10, 0)),
      (1, Color.fromRGBO(30, 20, 10, .12)),
    ],
  );
  static const aberta = MedidaDasFolhas._(
    capa: 5,
    folga: 0,
    y0: 5,
    y1: 37,
    passo: 2.9,
    traco: .8,
    sobra: 3,
    cantos: (3, 1),
    lidas: .34,
    riscoLido: .3,
    riscoFalta: .34,
    forcaLido: .62,
    sombra: [
      (0, Color.fromRGBO(30, 20, 10, .16)),
      (.3, Color.fromRGBO(30, 20, 10, 0)),
      (.75, Color.fromRGBO(255, 255, 255, .1)),
      (1, Color.fromRGBO(30, 20, 10, .12)),
    ],
  );

  final double capa, folga, y0, y1, passo, traco, sobra;
  final (double, double) cantos;
  final double lidas, riscoLido, riscoFalta, forcaLido;
  final List<(double, Color)> sombra;

  /// Quanto as folhas se afastam da fita e até onde.
  double _afasta(double aberto) =>
      capa == 3 ? 1.5 + 6 * aberto : 3 + 8 * aberto;
  double _alcance(double aberto) =>
      capa == 3 ? 6 + 9 * aberto : 9 + 16 * aberto;

  /// Onde a fita fica numa régua de [largura], com [f] do livro lido.
  double fita(double largura, double f) =>
      capa + folga + (largura - 2 * capa - 2 * folga) * prende(f, 0, 1);
}

const int _papel = 0xf7f1e4;
Color _c(int c, [double a = 1]) => Color(0xff000000 | c).withValues(alpha: a);

/// O livro deitado: as folhas lidas de um lado, as que faltam do outro e a
/// fita entre elas.
class PintorDeFolhas extends CustomPainter {
  PintorDeFolhas({
    required this.medida,
    required this.cor,
    required this.lido,
    required this.aberto,
    required this.gira,
    required this.comFita,
    required Listenable repinta,
  }) : super(repaint: repinta);

  final MedidaDasFolhas medida;
  final int cor;

  /// Lidos na pintura: quanto do livro, quanto as folhas se abrem e a
  /// inclinação da fita, em graus.
  final double Function() lido, aberto, gira;

  /// A fita vai junto; na prateleira aberta ela é um botão à parte.
  final bool comFita;

  @override
  void paint(Canvas canvas, Size size) {
    final m = medida, r = size.width, a = m.capa, z = r - a, l = z - a;
    if (l <= 4) return;
    final ab = aberto(), xm = m.fita(r, lido());
    final forca = m._afasta(ab), alcance = m._alcance(ab);
    double des(double x, double f) {
      final d = x - xm;
      return prende(
        x + (d < 0 ? -1 : 1) * forca * f * math.exp(-d.abs() / alcance),
        a,
        z,
      );
    }

    final p = Paint();
    void poligono(double x0, double x1, double x2, double x3, int cor) =>
        canvas.drawPath(
          Path()
            ..moveTo(x0, m.y0)
            ..lineTo(x1, m.y0)
            ..lineTo(x2, m.y1)
            ..lineTo(x3, m.y1)
            ..close(),
          p..color = _c(cor),
        );
    canvas.drawRect(
      Rect.fromLTRB(a, m.y0, z, m.y1),
      p..color = _c(misturaCor(cor, 0, .5)),
    );
    final claro = luzDaCor(cor) > .6;
    final comeco = m.folga > 0 || xm > a + .5, fim = m.folga > 0 || xm < z - .5;
    poligono(
      a,
      comeco ? des(xm - .01, .25) : a,
      comeco ? des(xm - .01, 1) : a,
      a,
      misturaCor(_papel, cor, claro ? .75 : m.lidas),
    );
    poligono(
      fim ? des(xm + .01, .25) : z,
      z,
      z,
      fim ? des(xm + .01, 1) : z,
      _papel,
    );
    final n = (l / m.passo).round();
    final riscos = [Path(), Path()];
    for (var i = 1; i < n; i++) {
      final x = a + l * i / n;
      riscos[x > xm ? 1 : 0]
        ..moveTo(des(x, .25), m.y0)
        ..lineTo(des(x, 1), m.y1);
    }
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = m.traco;
    canvas
      ..drawPath(
        riscos[0],
        p..color = _c(misturaCor(cor, _papel, m.riscoLido), m.forcaLido),
      )
      ..drawPath(
        riscos[1],
        p..color = Color.fromRGBO(112, 90, 58, m.riscoFalta),
      )
      ..drawRect(
        Rect.fromLTRB(a, m.y0, z, m.y1),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, m.y0),
            Offset(0, m.y1),
            [for (final s in m.sombra) s.$2],
            [for (final s in m.sombra) s.$1],
          ),
      );
    final (g, k) = m.cantos;
    final capa = Paint()..color = _c(misturaCor(cor, 0, .1));
    for (final esq in const [true, false]) {
      final e = Radius.circular(esq ? g : k), d = Radius.circular(esq ? k : g);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            esq ? 0 : z,
            m.y0 - m.sobra,
            esq ? a : r,
            m.y1 + m.sobra,
          ),
          topLeft: e,
          bottomLeft: e,
          topRight: d,
          bottomRight: d,
        ),
        capa,
      );
    }
    if (!comFita) return;
    final w = 8 + 2 * ab, alto = 29 + 3 * ab;
    canvas
      ..save()
      ..translate(prende(xm, w / 2, r - w / 2), 0)
      ..rotate(prende(gira(), -16, 16) * math.pi / 180);
    pintaFita(canvas, Rect.fromLTRB(-w / 2, 0, w / 2, alto), cor, 4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorDeFolhas v) =>
      v.cor != cor || v.medida != medida || v.comFita != comFita;
}

/// A fita que marca a página, com a ponta em V de [dente] pixels.
void pintaFita(Canvas c, Rect r, int cor, double dente) {
  final p = Path()
    ..moveTo(r.left, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom)
    ..lineTo(r.center.dx, r.bottom - dente)
    ..lineTo(r.left, r.bottom)
    ..close();
  if (dente < 5) {
    c.drawPath(
      p.shift(const Offset(0, 1)),
      Paint()
        ..color = const Color.fromRGBO(20, 16, 30, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
  }
  c
    ..drawPath(p, Paint()..color = _c(corDaFita(cor)))
    ..drawPath(
      p,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topLeft,
          r.topRight,
          const [
            Color.fromRGBO(0, 0, 0, .16),
            Color.fromRGBO(255, 255, 255, .21),
            Color.fromRGBO(0, 0, 0, .14),
          ],
          const [0, .5, 1],
        ),
    );
}
