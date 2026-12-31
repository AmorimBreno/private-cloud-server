import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Busto de gesso.
class Estatua extends EnfeiteVivo {
  Estatua({super.calmo})
    : super(
        'estatua',
        rotulo: 'Busto de gesso',
        tamanho: const Size(124, 178),
        peso: .95,
        limiar: .7,
      ) {
    _cab = corpo(
      Corpo(
        x: 60,
        y: 52,
        e: .28,
        mu: .5,
        atrito: 3.2,
        esq: -10,
        dir: 134,
        leve: 12,
        pts: const [
          (-34, -4), (-33, -16), (-27, -30), (-13, -38), (0, -41), //
          (14, -38), (28, -30), (34, -16), (35, -4), (32, 8), (28, 19),
          (13, 45), (-13, 45), (-27, 19), (-31, 8),
        ],
      ),
    );
    _migas = [
      for (final (x, y) in const [(50.0, 94.0), (68.0, 92.0), (60.0, 90.0)])
        corpo(
          Corpo(
            x: x,
            y: y,
            e: .4,
            leve: 16,
            pts: const [(-2.5, -2), (2.5, -2), (2.5, 2), (-2.5, 2)],
          ),
        ),
    ];
  }

  final _solta = MolaSolta(260, 14),
      _ang = MolaSolta(150, 9),
      _pis = MolaSolta(500, 34),
      _sor = MolaSolta(160, 20);

  @override
  late final molas = [_solta, _ang, _pis, _sor];

  late final Corpo _cab;
  late final List<Corpo> _migas;

  @override
  void arDo(double v, double s) {
    final f = lim(s, 0, 1);
    boia = f;
    _solta.alvo = mal ? 0 : -f * 4.5;
    _ang.alvo = mal ? 0 : lim(v * .0016, -3, 3);
  }

  @override
  void pousaDo(double f) {
    _solta.v += f * 60;
    _ang.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 55;
  }

  @override
  void quebra(double f) {
    _solta.x = _solta.alvo = 0;
    solto(_cab, 105 + f * 45, -150, 3.6);
    for (var i = 0; i < 3; i++) {
      solto(_migas[i], const [-70.0, 90.0, 20.0][i], -120.0 - i * 40, 5);
    }
    poeira(60, 96, .9);
    depois(330, () {
      if (mal) poeira(_cab.x, tamanho.height - 4, 1.1);
    });
  }

  @override
  double consertaDo() {
    for (var i = 0; i < 3; i++) {
      junta(_migas[i], 460, 60.0 * i, 20);
    }
    junta(_cab, 720, 80, 44, () {
      _solta.v += 90;
      _ang.v += 60;
      poeira(60, 94, .8);
    });
    depois(940, () => _pis.alvo = 1);
    depois(1080, () => _pis.alvo = 0);
    return 1150;
  }

  @override
  void toqueDo() {
    _pis.alvo = 1;
    _sor.alvo = 1;
    _ang.alvo = -5;
    depois(190, () => _pis.alvo = 0);
    depois(900, () {
      _sor.alvo = 0;
      _ang.alvo = 0;
    });
  }

  @override
  List<Habito> get habitos => [
    (
      9000,
      20000,
      () {
        _pis.alvo = 1;
        depois(170, () => _pis.alvo = 0);
      },
    ),
  ];

  @override
  bool quadro(double ms) {
    final livre = _cab.livre;
    if (livre) {
      poe(p('cab'), _cab);
    } else {
      p('cab').tr(
        af
          ..t(60, 52 + math.min(1.5, _solta.x))
          ..r(_ang.x, 0, 36),
      );
    }
    final aberto = livre || _solta.x < -.8;
    p('toco').ver(aberto);
    p('liso').ver(!aberto);
    for (var i = 0; i < 3; i++) {
      final k = _migas[i];
      p('mig$i').ver(k.livre);
      if (k.livre) poe(p('mig$i'), k);
    }
    final pz = lim(_pis.x, 0, 1);
    p('palp0').op(pz);
    p('palp1').op(pz);
    final s = _sor.x;
    p('boca').d(
      (s * 100).round(),
      () => Path()
        ..moveTo(-8.3 - s, 17.2 - s * 1.6)
        ..cubicTo(-3.5, 18.6, 4, 18.4, 8.7 + s, 16.9 - s * 1.9),
    );
    return false;
  }
}
