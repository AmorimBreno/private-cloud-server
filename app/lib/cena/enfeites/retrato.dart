import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Porta-retrato com uma paisagem de farol.
class Retrato extends EnfeiteVivo {
  Retrato({super.calmo})
    : super(
        'retrato',
        rotulo: 'Porta-retrato',
        tamanho: const Size(108, 134),
        peso: .5,
        limiar: .58,
      ) {
    _cacos = [
      for (final (x, y, pts) in const [
        (52.0, 60.0, [(-8.0, 5.0), (2.0, -7.0), (7.0, 5.0)]),
        (62.0, 58.0, [(-6.0, 4.0), (-3.0, -5.0), (7.0, 4.0)]),
        (57.0, 66.0, [(-4.0, 3.0), (1.0, -4.0), (5.0, 3.0)]),
      ])
        corpo(Corpo(x: x, y: y, e: .3, leve: 16, esq: 4, dir: 120, pts: pts)),
    ];
  }

  final _inc = MolaSolta(70, 5),
      _tri = MolaSolta(220, 26),
      _bar = MolaSolta(24, 2),
      _desl = MolaSolta(160, 10);

  @override
  late final molas = [_inc, _tri, _bar, _desl];

  late final List<Corpo> _cacos;

  /// Quanto o facho do farol está aceso.
  double _facho = 0;

  @override
  void arDo(double v, double s) {
    boia = lim(s, 0, 1);
    _bar.alvo = lim(v * .008, -16, 16);
    _desl.alvo = mal ? 0 : -lim(s, 0, 1) * 1.5;
  }

  @override
  void pousaDo(double f) {
    _bar.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 90;
    if (mal) _inc.v += f * 40;
  }

  @override
  void quebra(double f) {
    _inc
      ..alvo = 8.5
      ..v = 30;
    _tri.alvo = 1;
    for (var i = 0; i < 3; i++) {
      solto(
        _cacos[i],
        const [-70.0, 110.0, 30.0][i],
        -90.0 - i * 50,
        const [-5.0, 6.0, 3.0][i],
      );
    }
  }

  @override
  double consertaDo() {
    for (var i = 0; i < 3; i++) {
      junta(_cacos[i], 440, i * 70.0, 26);
    }
    _inc.alvo = 0;
    depois(460, () => _tri.alvo = 0);
    _brilho(640, 620, .85);
    return 1240;
  }

  void _brilho(double d, double atraso, double f) => vai(d, (t) {
    p('lam').op(t < 1 ? math.sin(math.pi * t) * f * .7 : 0);
    p('lam').tr(af..t(vaivem(t) * 112));
  }, atraso);

  @override
  void toqueDo() {
    _brilho(620, 0, .7);
    _bar.v += 60;
    vai(1100, (t) => _facho = math.sin(math.pi * t));
  }

  @override
  List<Habito> get habitos => [
    (3000, 6000, () => _bar.v += (sorte.nextDouble() < .5 ? -1 : 1) * 16),
    (4500, 8000, () => vai(1500, (t) => _facho = math.sin(math.pi * t))),
  ];

  @override
  bool get manso => _bar.v.abs() < 40 && _inc.v.abs() < .5;

  /// Duas casas, como o `N` do design.
  static double _n(double v) => (v * 100).round() / 100;

  @override
  bool quadro(double ms) {
    final a = math.max(0.0, _inc.x);
    p('q').tr(af..r(-a, 4, 134));
    p('pe').tr(
      af
        ..t(-a * .1)
        ..r(-a * 1.2, 100, 134),
    );
    p('barco').tr(
      af
        ..t(34 + _bar.x * .15, 97 + _bar.x.abs() * .05)
        ..r(_bar.x)
        ..s(1.15),
    );
    final f = _facho;
    p('faixo').op(f * .9);
    if (f > 0) {
      p('faixo').tr(
        af
          ..t(77, 42)
          ..s(_n(.55 + f * .45), _n(.4 + f * .6))
          ..t(-77, -42),
      );
    }
    final t = lim(_tri.x, 0, 1);
    for (var i = 0; i < 8; i++) {
      final u = lim(t * 1.6 - (i > 4 ? .55 : i * .05), 0, 1);
      p('ra$i').traca(u);
      p('rb$i').traca(u);
    }
    p('buraco').op(lim(t * 2 - 1, 0, 1));
    for (var i = 0; i < 3; i++) {
      final k = _cacos[i];
      p('ca$i').ver(k.livre);
      if (k.livre) poe(p('ca$i'), k);
    }
    return false;
  }
}
