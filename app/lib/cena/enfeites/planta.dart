import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Vaso de planta.
class Planta extends EnfeiteVivo {
  Planta({super.calmo})
    : super(
        'planta',
        rotulo: 'Planta',
        tamanho: const Size(128, 178),
        peso: .4,
        limiar: .62,
      ) {
    // o desenho original já gastou estes números da mesma semente
    for (var i = 0; i < 352; i++) {
      _r.nextDouble();
    }
    _lasca = corpo(
      Corpo(
        x: 86,
        y: 120,
        e: .3,
        leve: 8,
        esq: -8,
        dir: 140,
        pts: const [(-11, -10), (10, -10), (8, 11), (-2, 13), (-10, 6)],
      ),
    );
    _graos = [
      for (var i = 0; i < 5; i++)
        corpo(
          Corpo(
            x: 82.0 + i * 2,
            y: 122,
            e: .35,
            leve: 16,
            esq: -12,
            dir: 144,
            atrito: 5,
            pts: const [(-2.2, 0), (0, -2), (2.2, 0), (0, 2)],
          ),
        ),
    ];
  }

  static const _x0 = 64.0, _y0 = 116.0;

  /// Ângulo do talo, comprimento, tamanho da folha, inclinação e tom.
  static const _folhas = <(double, double, double, double, int)>[
    (-31, 50, .84, -22, 0),
    (29, 54, .88, 20, 0),
    (2, 66, 1, 6, 0),
    (-50, 34, .84, -30, 1),
    (49, 36, .86, 28, 1),
    (-16, 58, 1.08, -14, 1),
    (17, 44, 1.02, 16, 2),
    (-38, 26, .8, -30, 2),
    (44, 21, .74, 40, 2),
  ];

  final _r = Semente(21);
  final _f = [for (var i = 0; i < 9; i++) MolaSolta(95.0 + i * 13, 5.2)];
  final _g = [for (var i = 0; i < 9; i++) MolaSolta(150.0 + i * 11, 6.5)];
  final _est = MolaSolta(150, 13),
      _cai = MolaSolta(60, 8),
      _tri = MolaSolta(200, 26),
      _monte = MolaSolta(90, 15),
      _some = MolaSolta(200, 22);

  @override
  late final molas = [
    for (var i = 0; i < 9; i++) ...[_f[i], _g[i]],
    _est,
    _cai,
    _tri,
    _monte,
    _some,
  ];

  late final Corpo _lasca;
  late final List<Corpo> _graos;

  /// A folha que se solta.
  double _flX = 0, _flY = 0, _flA = 0;
  bool _flLivre = false;
  final _angs = List<double>.filled(9, 0);
  bool _temAngs = false;

  static double _lado(double a) => a < 0 ? -1 : 1;

  @override
  void arDo(double v, double s) {
    boia = lim(s, 0, 1);
    _est.alvo = lim(s, -.25, 1);
    final k = lim(-v * .0035, -9, 9);
    for (var i = 0; i < 9; i++) {
      _g[i].alvo = k * _lado(_folhas[i].$1) * .6;
    }
  }

  @override
  void pousaDo(double f) {
    for (var i = 0; i < 9; i++) {
      final q = _folhas[i], s = _lado(q.$1);
      _f[i].v += s * f * (70 + q.$1.abs() * 2.4) * (.8 + _r.nextDouble() * .4);
      _g[i].v += s * f * (180 + _r.nextDouble() * 120);
    }
    _est.v -= f * 5;
  }

  /// Onde a folha está agora, em coordenadas do desenho.
  (double, double, double) _pos(int i) {
    final q = _folhas[i],
        a = _temAngs ? _angs[i] : q.$1,
        l = q.$2 * (1 + _est.x * .08),
        r = a * grau;
    final tx = l * .16 * (q.$1 < 0 ? 1 : -1);
    return (
      _x0 + math.cos(r) * tx + math.sin(r) * l,
      _y0 + math.sin(r) * tx - math.cos(r) * l,
      (a + q.$4) * grau,
    );
  }

  @override
  void quebra(double f) {
    _tri.alvo = 1;
    _cai.alvo = 1;
    _monte.alvo = 1;
    solto(_lasca, 95, -130, 4);
    for (var i = 0; i < 5; i++) {
      solto(_graos[i], 30.0 + i * 26 - (i == 4 ? 160 : 0), -120.0 - i * 53 % 90, 6);
    }
    final (cx, cy, ca) = _pos(3);
    _flX = cx;
    _flY = cy;
    _flLivre = true;
    final x0 = cx + math.sin(ca) * 20, y0 = cy - math.cos(ca) * 20;
    vai(1150, (t) {
      if (!mal) return;
      final e = math.pow(t, 1.5).toDouble(),
          w = math.sin(t * math.pi * 2.5) * (1 - t);
      _flX = mix(x0, 14, t) + w * 13;
      _flY = mix(y0, tamanho.height - 14, e);
      _flA = mix(ca, -1.64, t) + w * .7;
    }, 60);
  }

  @override
  double consertaDo() {
    final x0 = _flX, y0 = _flY, a0 = _flA;
    for (var i = 0; i < 5; i++) {
      junta(_graos[i], 420, i * 45.0, 34);
    }
    _monte.alvo = 0;
    junta(_lasca, 560, 160, 30, () {
      _tri.alvo = 0;
      for (var i = 0; i < 9; i++) {
        _f[i].v += _lado(_folhas[i].$1) * 60;
      }
    });
    _cai.alvo = 0;
    vai(
      720,
      (t) {
        final (cx, cy, ca) = _pos(3);
        final e = vaivem(t),
            tx = cx + math.sin(ca) * 20,
            ty = cy - math.cos(ca) * 20;
        _flX = mix(x0, tx, e);
        _flY = mix(y0, ty, e) - math.sin(math.pi * e) * 22;
        _flA = mix(a0, ca, e) + math.sin(math.pi * e) * .5;
        if (t == 1) _flLivre = false;
      },
      300,
      () {
        _flLivre = false;
        _f[3].v -= 120;
        _g[3].v -= 200;
      },
    );
    return 1120;
  }

  @override
  void toqueDo() {
    for (var i = 0; i < 9; i++) {
      _f[i].v += (i.isOdd ? 1 : -1) * (70 + _r.nextDouble() * 60);
      _g[i].v += (_r.nextDouble() - .5) * 420;
    }
    _est.v += 2.5;
  }

  @override
  List<Habito> get habitos => [
    (
      2200,
      5200,
      () {
        final i = (sorte.nextDouble() * 9).floor();
        final k = (sorte.nextDouble() < .5 ? -1 : 1) * 16.0;
        _f[i].v += k;
        _g[i].v += k * 1.8;
        _f[(i + 3) % 9].v += k * .5;
      },
    ),
  ];

  @override
  bool get manso =>
      _f.every((m) => m.v.abs() < 6) &&
      _g.every((m) => m.v.abs() < 14) &&
      _est.v.abs() < .2;

  @override
  bool quadro(double ms) {
    final e = _est.x, c = lim(_cai.x, -.2, 1.3);
    for (var i = 0; i < 9; i++) {
      final q = _folhas[i], s = _lado(q.$1);
      _angs[i] =
          q.$1 * (1 - math.max(0, e) * .5) +
          s * math.max(0.0, -e) * 6 +
          _f[i].x +
          c * (12 * s + 5 + q.$5 * 2);
    }
    _temAngs = true;
    for (var i = 0; i < 9; i++) {
      final q = _folhas[i];
      final l = q.$2 * (1 + e * .08), tx = l * .16 * (q.$1 < 0 ? 1 : -1);
      p('ta$i').tr(
        af
          ..t(_x0, _y0)
          ..r(_angs[i]),
      );
      final chave = (l * 50).round();
      Path talo() => Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-tx * .5, -l * .55, tx, -l);
      p('tl$i').d(chave, talo);
      p('tm$i').d(chave, talo);
      p('fo$i').tr(
        af
          ..t(tx, -l)
          ..r(
            q.$4 * (1 - math.max(0, e) * .5) +
                _g[i].x +
                c * 24 * _lado(q.$1),
          )
          ..s(q.$3 * (1 - math.max(0, e) * .1), q.$3 * (1 + e * .07)),
      );
    }
    p('fo3').ver(!_flLivre);
    p('solta').ver(_flLivre);
    if (_flLivre) {
      p('solta').tr(
        af
          ..t(_flX, _flY - boia * 14)
          ..r(_flA / grau)
          ..s(_folhas[3].$3),
      );
    }
    p('lasca').ver(_lasca.livre);
    p('furo').ver(_lasca.livre);
    if (_lasca.livre) poe(p('lasca'), _lasca);
    for (var i = 0; i < 5; i++) {
      final g = _graos[i];
      p('gr$i').ver(g.livre);
      if (g.livre) poe(p('gr$i'), g);
    }
    final t = lim(_tri.x, 0, 1);
    for (var i = 0; i < 3; i++) {
      final u = lim(t * 1.5 - i * .25, 0, 1);
      p('ra$i').traca(u);
      p('rc$i').traca(u);
    }
    final k = lim(_monte.x, 0, 1.1);
    p('monte').ver(k > .02);
    p('monte').tr(
      af
        ..t(97, 178)
        ..s(.3 + k * .72, k),
    );
    return false;
  }
}
