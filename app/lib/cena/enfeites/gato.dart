import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

class Gato extends EnfeiteVivo {
  Gato({super.calmo})
    : super(
        'gato',
        rotulo: 'Gato',
        tamanho: const Size(150, 172),
        peso: .55,
        limiar: .6,
      );

  final lift = MolaSolta(170, 15),
      onda = MolaSolta(60, 6),
      cx = MolaSolta(190, 13),
      cy = MolaSolta(260, 15),
      cr = MolaSolta(170, 11),
      esq = MolaSolta(240, 15),
      ore = MolaSolta(260, 16),
      oreR = MolaSolta(300, 15),
      pal = MolaSolta(420, 32, .1),
      pup = MolaSolta(150, 18, 1),
      torto = MolaSolta(120, 11),
      guizo = MolaSolta(130, 5),
      tonto = MolaSolta(60, 14),
      incl = MolaSolta(130, 12);

  @override
  late final molas = [
    lift,
    onda,
    cx,
    cy,
    cr,
    esq,
    ore,
    oreR,
    pal,
    pup,
    torto,
    guizo,
    tonto,
    incl,
  ];

  double _fase = 0, _sacode = 0, _foge = 0, _amassa = 0;
  int _vez = 0;

  @override
  void arDo(double v, double s) {
    final f = lim(s, 0, 1);
    boia = f;
    lift.alvo = mal ? f * .5 : f;
    ore.alvo = f * 20;
    esq.alvo = f * .05;
    cy.alvo = -f * 5;
    guizo.alvo = lim(-v * .02, -34, 34);
    if (!mal) {
      pup.alvo = 1 + f * .35;
      pal.alvo = f > .06 ? -.12 : .1;
    }
  }

  @override
  void pousaDo(double f) {
    esq.v -= f * 1.9;
    cy.v += 60 + f * 190;
    cr.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 60;
    ore.v += f * 260;
    lift.v += f * 1.5;
    guizo.v += 120 + 300 * f;
    if (!mal && f < .6) {
      pal.alvo = 1.02;
      depois(130 + f * 120, () {
        if (!mal) {
          pal.alvo = .1;
          pup.alvo = 1;
        }
      });
    }
  }

  @override
  void quebra(double f) {
    pal.alvo = -.12;
    tonto.alvo = 1;
    torto.alvo = 1;
    cr.v += 160;
  }

  /// Olhos fechados, sacode a cabeça, espirra as estrelas e abre os olhos.
  @override
  double consertaDo() {
    pal.alvo = 1.02;
    tonto.alvo = 0;
    _sacode = 1;
    vai(
      760,
      (t) {
        _sacode = t < 1
            ? math.sin(t * math.pi * 9) *
                  math.pow(1 - t, .8) *
                  math.min(1, t * 7)
            : 0;
        _foge = t;
      },
      90,
      () => _sacode = 0,
    );
    torto.alvo = 0;
    depois(860, () {
      pal.alvo = .1;
      pup.x = .6;
      pup.alvo = 1;
      cr.v += 50;
    });
    depois(1180, () => pal.alvo = 1.02);
    depois(1290, () => pal.alvo = .1);
    return 1350;
  }

  @override
  void toqueDo() {
    _vez = (_vez + 1) % 3;
    if (_vez == 1) {
      pal.alvo = 1.02;
      incl.alvo = 9;
      cy.alvo = 2;
      onda.v += 14;
      depois(560, () {
        pal.alvo = .1;
        incl.alvo = 0;
        cy.alvo = 0;
      });
    } else if (_vez == 2) {
      pal.alvo = 1.02;
      cy.alvo = 2.5;
      vai(
        1150,
        (t) => _amassa =
            math.sin(t * math.pi * 5) *
            math.min(1, math.min(t * 6, (1 - t) * 6)),
        60,
        () {
          _amassa = 0;
          cy.alvo = 0;
          pal.alvo = .1;
        },
      );
    } else {
      esq.v += 1.1;
      lift.v += 5;
      oreR.v += 260;
      pup.v += 5;
      cy.v -= 80;
      guizo.v += 260;
    }
  }

  @override
  List<Habito> get habitos => [
    (
      2600,
      6200,
      () {
        pal.alvo = 1.02;
        depois(110, () => pal.alvo = .1);
      },
    ),
    (3800, 8000, () => onda.v += (sorte.nextDouble() < .5 ? -1 : 1) * 9),
    (5000, 12000, () => oreR.v += 190),
    (
      7000,
      15000,
      () {
        incl.alvo = (sorte.nextDouble() - .5) * 12;
        depois(1800, () {
          if (!mal) incl.alvo = 0;
        });
      },
    ),
  ];

  @override
  bool get manso =>
      pal.v.abs() < .2 &&
      pup.v.abs() < .2 &&
      cx.v.abs() < 6 &&
      cy.v.abs() < 6 &&
      cr.v.abs() < 6 &&
      incl.v.abs() < 8 &&
      ore.v.abs() < 15 &&
      oreR.v.abs() < 15 &&
      guizo.v.abs() < 20 &&
      onda.v.abs() < 8 &&
      lift.v.abs() < .1 &&
      esq.v.abs() < .05;

  @override
  bool quadro(double ms) {
    final tn0 = tonto.x, sac = _sacode;
    if (mal || tn0 > .01) _fase += ms / 1000 * 2 * math.pi * .62;
    final f = _fase;
    // corpo: pés presos no chão
    final e = esq.x, tt = torto.x;
    p('tudo').tr(
      af
        ..t(66, 172)
        ..skx(-tt * 5 + sac * 1.5)
        ..s(1 - e * .7, 1 + e - tt * .025)
        ..t(-66, -172),
    );
    final am = _amassa;
    p('pata2').tr(
      af
        ..t(math.max(0, -am) * 1.5, -math.max(0.0, -am) * 7)
        ..r(-tt * 9, 66, 122),
    );
    p('coxa').tr(af..t(tt * 4, tt));
    p('pata1').tr(
      af
        ..t(-math.max(0, am) * 1.5, -math.max(0.0, am) * 7)
        ..r(-tt * 7, 48, 116),
    );
    // cabeça
    final ox = math.cos(f) * 5 * tn0, oy = math.sin(f) * 2.4 * tn0;
    p('cabeca').tr(
      af
        ..t(62 + ox + cx.x + tt * 3 + sac * 4, 57 + oy + cy.x + tt * 3)
        ..r(
          cr.x +
              incl.x +
              am * 3 +
              tt * 7 +
              math.sin(f + .6) * 6 * tn0 +
              sac * 15,
        ),
    );
    final or = ore.x, rr = oreR.x;
    p('oreE').tr(af..r(-or - tt * 16 - sac * 14, -20, -18));
    p('oreD').tr(af..r(or + rr * .7 + tt * 8 - sac * 14, 20, -18));
    p('bigE').tr(af..r(or * .5 - sac * 9));
    p('bigD').tr(af..r(-or * .5 - sac * 9));
    // olhos
    final pl = lim(pal.x, -.2, 1.02), y = -10 + pl * 16.5;
    final fecha = pl > .72 ? 0.0 : 1.0, pu = lim(pup.x, .4, 1.5);
    final estrelado = tn0 > .5 && (mal || pl < .9);
    for (final k in const ['E', 'D']) {
      p('pal$k').tr(af..t(0, y));
      final fz = lim((pl - .74) * 5, 0, 1);
      p('orb$k').op(1 - fz);
      p('fec$k').op(fz);
      p('bri$k').op(estrelado ? 0 : fecha);
      p('pup$k').raio(4 * pu, 6.2 * math.min(1.1, .55 + pu * .45));
      p('ton$k').op(estrelado ? 1 : 0);
      if (estrelado) {
        p('esp$k').tr(
          af
            ..r(-f * 95 + (k == 'E' ? 0 : 140))
            ..s(k == 'E' ? 1 : .92),
        );
      }
    }
    final zonzo = tn0 > .5 && mal;
    p('lingua').op(zonzo ? 1 : 0);
    p('boca').d(zonzo, () => zonzo ? _bocaTorta() : _boca());
    p('guizo').tr(
      af
        ..t(61 + cx.x * .3, 92)
        ..r(guizo.x * .7 + sac * 24),
    );
    // estrelas e passarinhos em volta da cabeça, por trás e pela frente
    final fg = _foge > 0 && !mal ? _foge : 0.0;
    final vs = mal ? tn0 : (fg > 0 && fg < 1 ? 1 - fg : 0.0);
    for (var i = 0; i < 4; i++) {
      final a = f * 1.05 + i * math.pi / 2,
          r = 36 + fg * 34,
          z = math.sin(a),
          sz = (.86 + z * .24) * (.6 + .4 * tn0) * (i == 2 ? 1.05 : 1.3);
      final es = p('as$i');
      es.op(lim(vs * 1.3, 0, 1) * (z < -.25 ? .55 : 1));
      if (vs > 0) {
        final passaro = i.isOdd;
        final m = af
          ..t(
            66 + ox * .6 + math.cos(a) * r,
            13 + z * 6.5 - fg * 14 + math.sin(f * 2 + i) * 1.2,
          )
          ..s(sz * (passaro && math.sin(a) > 0 ? -1 : 1), sz);
        if (!passaro) m.r(f * 40);
        es.tr(m);
        if (passaro) {
          final b = math.sin(t / 52 + i) * .5;
          p('asa$i').tr(af..s(1, .55 + b));
          p('asb$i').tr(af..s(1, .55 + b));
        }
      }
    }
    if (mal) _foge = 0;
    _rabo(tt, sac);
    return mal;
  }

  static Path _boca() => Path()
    ..moveTo(0, 10)
    ..lineTo(0, 13.2)
    ..moveTo(0, 13.2)
    ..cubicTo(-1.5, 16.5, -6, 17, -8.5, 14.2)
    ..moveTo(0, 13.2)
    ..cubicTo(1.5, 16.5, 6, 17, 8.5, 14.2);

  static Path _bocaTorta() => Path()
    ..moveTo(0, 10)
    ..lineTo(0, 12.5)
    ..moveTo(-8, 16.2)
    ..cubicTo(-6, 13.5, -4, 13.5, -2.3, 15.2)
    ..cubicTo(-.8, 16.7, 1, 16.7, 2.6, 15.2)
    ..cubicTo(4.2, 13.6, 6, 13.8, 8, 16);

  // ---- rabo: cadeia de ângulos (em repouso deita e enrola; no ar sobe e
  // arrepia)
  static const _rep = <double>[
    12, 7, 0, -16, -46, -80, -112, -132, -128, -104, //
  ];
  static const _sus = <double>[
    -20, -52, -74, -86, -84, -76, -70, -72, -82, -96, //
  ];
  static const _mol = <double>[10, 0, -22, -64, -84, -30, 44, 84, 104, 80];
  static final _rt = () {
    final r = Semente(5);
    return [for (var i = 0; i < 60; i++) r.nextDouble()];
  }();

  final _elos = Float64List(22);
  double _grosso = 0;

  void _rabo(double tt, double sac) {
    final l = lim(lift.x, -.3, 1.25), w = onda.x;
    var x = 105.0, y = 162.0;
    var mudou = false;
    void elo(int i, double px, double py) {
      if ((_elos[i * 2] - px).abs() > .01 ||
          (_elos[i * 2 + 1] - py).abs() > .01) {
        _elos[i * 2] = px;
        _elos[i * 2 + 1] = py;
        mudou = true;
      }
    }

    elo(0, x, y);
    for (var i = 0; i < 10; i++) {
      final a =
          (mix(mix(_rep[i], _mol[i], lim(tt, 0, 1)), _sus[i], l) +
              w * (i + 1) * 1.6 +
              (l > .05 ? math.sin(t / 90 - i * .7) * 7 * l : 0) +
              sac * i * 2) *
          grau;
      final passo = 7.2 + l * 1.1;
      x += math.cos(a) * passo;
      y += math.sin(a) * passo;
      elo(i + 1, x, math.min(y, 165.5));
    }
    final gr = 6.3 * (1 + math.max(0, l) * .55);
    if ((gr - _grosso).abs() > .005) {
      _grosso = gr;
      mudou = true;
    }
    if (mudou) _desenhaRabo(gr);
  }

  void _desenhaRabo(double gr) {
    const n = 10, s = 5, k = n * s;
    final ax = Float64List(k + 1), ay = Float64List(k + 1);
    for (var i = 0; i <= k; i++) {
      final u = i / s, j = math.min(n - 1, u.floor()), t = u - j;
      double em(int e) {
        final a = _elos[math.max(0, j - 1) * 2 + e],
            b = _elos[j * 2 + e],
            c = _elos[(j + 1) * 2 + e],
            d = _elos[math.min(n, j + 2) * 2 + e];
        return .5 *
            (2 * b +
                (c - a) * t +
                (2 * a - 5 * b + 4 * c - d) * t * t +
                (3 * b - a - 3 * c + d) * t * t * t);
      }

      ax[i] = em(0);
      ay[i] = em(1);
    }
    // normal (nx, ny) e tangente (tx, ty) em cada ponto
    final nx = Float64List(k + 1), ny = Float64List(k + 1);
    final tx = Float64List(k + 1), ty = Float64List(k + 1);
    for (var i = 0; i <= k; i++) {
      final a = math.max(0, i - 1), b = math.min(k, i + 1);
      var c = math.sqrt(
        math.pow(ax[b] - ax[a], 2) + math.pow(ay[b] - ay[a], 2),
      );
      if (c == 0) c = 1;
      tx[i] = (ax[b] - ax[a]) / c;
      ty[i] = (ay[b] - ay[a]) / c;
      nx[i] = -ty[i];
      ny[i] = tx[i];
    }
    double lar(int i) =>
        gr *
        (.94 + .14 * math.sin(i / k * 3)) *
        (i > k - 9
            ? math.sqrt(math.max(0, 1 - math.pow((i - k + 9) / 9.2, 2)))
            : 1);
    final arr = gr > 6.8 ? (gr - 6.3) * .8 : 0.0;
    List<Offset> lado(int sinal) {
      final r = <Offset>[];
      for (var i = 0; i <= k; i++) {
        final w = lar(i),
            z = (i * 2 + (sinal > 0 ? 0 : 31)) % 60,
            fr = .5 + _rt[z] * .9 + arr * (.5 + _rt[z]);
        r.add(Offset(ax[i] + nx[i] * sinal * w, ay[i] + ny[i] * sinal * w));
        if (i < k && i > 1) {
          r.add(
            Offset(
              ax[i] + nx[i] * sinal * (w + fr) + tx[i] * 1.7,
              ay[i] + ny[i] * sinal * (w + fr) + ty[i] * 1.7,
            ),
          );
        }
      }
      return r;
    }

    p('rab1').novo(
      Path()..addPolygon([...lado(-1), ...lado(1).reversed], true),
    );
    Offset pt(int j, int sinal, double w) => Offset(
      ax[j] + nx[j] * sinal * lar(j) * w,
      ay[j] + ny[j] * sinal * lar(j) * w,
    );
    Path linha(int sinal, double f, int a, int b) => Path()
      ..addPolygon([for (var i = a; i < b; i++) pt(i, sinal, f)], false);
    p('rab2').novo(linha(1, .52, 0, k - 3));
    p('rab3').novo(linha(-1, .45, 6, k - 5));
    final an = Path();
    for (final (a, b) in const [(11, 14), (20, 23), (29, 32), (38, k)]) {
      final ini = pt(a, -1, 1), meio = pt(a + 3, 0, 0), fim = pt(a, 1, 1);
      an
        ..moveTo(ini.dx, ini.dy)
        ..quadraticBezierTo(meio.dx, meio.dy, fim.dx, fim.dy);
      for (var i = a; i <= b; i++) {
        final q = pt(i, 1, 1);
        an.lineTo(q.dx, q.dy);
      }
      if (b < k) {
        final c = pt(b + 3, 0, 0), q = pt(b, -1, 1);
        an.quadraticBezierTo(c.dx, c.dy, q.dx, q.dy);
      }
      for (var i = b; i >= a; i--) {
        final q = pt(i, -1, 1);
        an.lineTo(q.dx, q.dy);
      }
      an.close();
    }
    p('rab4').novo(an);
  }
}
