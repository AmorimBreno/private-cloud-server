import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Globo terrestre num pé de latão.
class Globo extends EnfeiteVivo {
  Globo({super.calmo})
    : super(
        'globo',
        rotulo: 'Globo',
        tamanho: const Size(124, 154),
        peso: .6,
        limiar: .66,
      ) {
    _esfera = corpo(
      Corpo(
        x: 62,
        y: 62,
        a: 23 * grau,
        e: .42,
        mu: .5,
        atrito: 1.1,
        leve: 10,
        esq: -12,
        dir: 142,
        pts: [
          for (var i = 0; i < 24; i++)
            (
              math.cos(i / 12 * math.pi) * _ra,
              math.sin(i / 12 * math.pi) * _ra,
            ),
        ],
      ),
    );
  }

  static const _ra = 43.0;
  static final _sp = math.sin(14 * grau), _cp = math.cos(14 * grau);

  final _arm = MolaSolta(130, 5), _sol = MolaSolta(300, 13);

  @override
  late final molas = [_arm, _sol];

  late final Corpo _esfera;
  double _giro = 0, _angulo = 47 * grau;

  @override
  void arDo(double v, double s) {
    boia = lim(s, 0, 1);
    if (v.abs() > 40) _giro += lim(v * .0022, -3, 3) * .12;
    _giro = lim(_giro, -16, 16);
    _sol.alvo = mal ? 0 : -lim(s, 0, 1) * 2.2;
  }

  @override
  void pousaDo(double f) {
    _giro += (_giro < 0 ? -1 : 1) * f * 5;
    _arm.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 38;
    _sol.v += f * 45;
  }

  @override
  void quebra(double f) {
    _sol.x = _sol.alvo = 0;
    _giro += _giro < 0 ? -9 : 9;
    solto(_esfera, 92, -190, 1.6);
    _arm.v -= 90;
  }

  @override
  double consertaDo() {
    junta(_esfera, 680, 0, 26, () {
      _sol.v += 60;
      _arm.v += 40;
      _giro += 14;
    });
    return 1000;
  }

  @override
  void toqueDo() {
    _giro += (_giro < 0 ? -1 : 1) * 7;
    _arm.v += 14;
  }

  @override
  List<Habito> get habitos => [
    (
      4200,
      9000,
      () {
        if (_giro.abs() < .6) _giro += 1.5;
      },
    ),
  ];

  @override
  bool get manso =>
      _giro.abs() < .4 && _arm.v.abs() < 3 && _sol.v.abs() < 5;

  @override
  bool quadro(double ms) {
    _giro *= math.exp(-ms / 1000 * (mal ? .8 : 1.05));
    _angulo += _giro * ms / 1000;
    final anda = _giro.abs() > .025;
    if (!anda) _giro = 0;
    final passo = (_angulo * 400).round(), f = passo / 400;
    p('ter').d(passo, () => _terras(f));
    p('ter2').d(passo, () => _terras(f));
    p('gra').d(passo, () => _grade(f));
    p('arm').tr(af..r(_arm.x, 62, 152));
    if (_esfera.livre) {
      p('bola').tr(af..t(_esfera.x, _esfera.y - boia * 10));
      p('eixo').tr(af..r(_esfera.a / grau));
    } else {
      p('bola').tr(
        af
          ..r(_arm.x, 62, 152)
          ..t(62, 62 + math.max(-4, math.min(2, _sol.x))),
      );
      p('eixo').tr(af..r(23));
    }
    return anda;
  }

  static (double, double, double) _proj(double cl, double sl, double lo) {
    final x = cl * math.sin(lo), z = cl * math.cos(lo);
    return (x, -(sl * _cp - z * _sp), sl * _sp + z * _cp);
  }

  static Path _terras(double f) {
    final d = Path();
    for (final c in _contornos) {
      var ok = false;
      final q = [
        for (final (cl, sl, lo) in c) _proj(cl, sl, lo + f),
      ];
      for (final v in q) {
        if (v.$3 > 0) ok = true;
      }
      if (!ok) continue;
      for (var i = 0; i < q.length; i++) {
        final v = q[i];
        var r = _ra;
        if (v.$3 < 0) {
          final h = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2);
          r = _ra / (h == 0 ? 1 : h);
        }
        i == 0 ? d.moveTo(v.$1 * r, v.$2 * r) : d.lineTo(v.$1 * r, v.$2 * r);
      }
      d.close();
    }
    return d;
  }

  static Path _grade(double f) {
    final d = Path();
    for (var k = 0; k < 6; k++) {
      final lo =
          f.remainder(math.pi / 6) + (k - 3) * math.pi / 6 + math.pi / 12;
      var ligada = false;
      for (var i = -9; i <= 9; i++) {
        final la = i * 9.5 * grau,
            v = _proj(math.cos(la), math.sin(la), lo);
        if (v.$3 < 0) {
          ligada = false;
          continue;
        }
        ligada
            ? d.lineTo(v.$1 * _ra, v.$2 * _ra)
            : d.moveTo(v.$1 * _ra, v.$2 * _ra);
        ligada = true;
      }
    }
    return d;
  }

  /// (cos da latitude, seno da latitude, longitude) de cada ponto.
  static final _contornos = [
    for (final c in [..._mapa, _sulDoMundo()]) _densa(c),
  ];

  static List<(double, double, double)> _densa(List<(double, double)> c) {
    final o = <(double, double, double)>[];
    for (var i = 0; i < c.length; i++) {
      final a = c[i], b = c[(i + 1) % c.length];
      final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
      final n = math.max(1, (math.sqrt(dx * dx + dy * dy) / 14).ceil());
      final k = dx.abs() > 180 ? 1 : n;
      for (var j = 0; j < k; j++) {
        final lo = mix(a.$1, b.$1, j / k) * grau,
            la = mix(a.$2, b.$2, j / k) * grau;
        o.add((math.cos(la), math.sin(la), lo));
      }
    }
    return o;
  }

  static List<(double, double)> _sulDoMundo() => [
    for (var i = 0; i < 24; i++) (-180.0 + i * 15, -72.0 - i * 37 % 7),
  ];

  /// Contornos simplificados (longitude, latitude).
  static const _mapa = <List<(double, double)>>[
    [
      (-168, 66), (-156, 71), (-128, 70), (-110, 68), (-95, 72), (-82, 68), //
      (-94, 60), (-82, 55), (-78, 62), (-65, 59), (-56, 52), (-66, 45),
      (-70, 42), (-76, 35), (-81, 30), (-81, 25), (-84, 30), (-92, 29),
      (-97, 26), (-97, 20), (-91, 18), (-87, 21), (-88, 16), (-83, 14),
      (-82, 9), (-78, 8), (-84, 9), (-92, 14), (-105, 20), (-112, 29),
      (-117, 33), (-124, 41), (-124, 48), (-133, 56), (-150, 60), (-164, 55),
      (-160, 60),
    ],
    [
      (-78, 8), (-72, 12), (-62, 10), (-51, 4), (-44, -2), (-35, -6), //
      (-39, -15), (-41, -22), (-48, -27), (-54, -34), (-62, -39), (-66, -46),
      (-68, -54), (-74, -50), (-73, -38), (-70, -19), (-76, -14), (-81, -5),
      (-79, 2),
    ],
    [
      (-17, 15), (-16, 22), (-10, 30), (-5, 36), (10, 37), (11, 33), //
      (20, 31), (32, 31), (36, 22), (43, 12), (51, 11), (46, 2), (40, -4),
      (40, -15), (35, -22), (32, -28), (26, -34), (18, -34), (14, -22),
      (12, -12), (9, 0), (8, 4), (-4, 5), (-10, 6),
    ],
    [
      (-9, 37), (-9, 43), (-1, 45), (-4, 48), (4, 52), (9, 55), (6, 60), //
      (14, 67), (26, 71), (42, 67), (60, 69), (72, 73), (90, 76), (110, 74),
      (140, 73), (170, 69), (178, 65), (163, 60), (156, 52), (155, 58),
      (140, 58), (135, 50), (128, 40), (126, 35), (121, 38), (122, 30),
      (114, 22), (107, 18), (108, 11), (103, 10), (101, 3), (98, 9),
      (95, 17), (88, 22), (80, 14), (77, 8), (72, 20), (66, 25), (57, 26),
      (58, 20), (44, 12), (38, 22), (34, 30), (36, 36), (27, 37), (23, 36),
      (18, 41), (13, 45), (16, 38), (8, 44), (2, 41), (-2, 37),
    ],
    [
      (114, -22), (122, -17), (130, -12), (136, -12), (138, -17), (142, -11), //
      (146, -19), (153, -27), (150, -37), (140, -38), (130, -32), (116, -34),
    ],
    [
      (-54, 60), (-44, 60), (-22, 70), (-20, 80), (-40, 83), (-60, 80), //
      (-68, 76), (-52, 69),
    ],
    [(-5, 50), (1, 52), (-2, 57), (-5, 58), (-4, 54)],
    [(131, 32), (140, 35), (142, 43), (138, 38)],
    [(44, -25), (50, -16), (48, -14), (44, -18)],
    [(110, 1), (117, 6), (118, 0), (115, -4), (110, -2)],
    [(96, 5), (104, -2), (106, -6), (100, -2)],
    [(132, -1), (146, -6), (150, -10), (140, -8)],
    [(167, -46), (174, -41), (178, -38), (173, -43)],
  ];
}
