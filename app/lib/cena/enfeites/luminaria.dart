import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Luminária de mesa: o toque apaga e acende.
class Luminaria extends EnfeiteVivo {
  Luminaria({super.calmo})
    : super(
        'luminaria',
        rotulo: 'Luminária',
        tamanho: const Size(126, 178),
        peso: .65,
        limiar: .6,
      );

  final _luz = MolaSolta(260, 30, 1),
      _ang = MolaSolta(46, 2.3),
      _bal = MolaSolta(30, 1.4),
      _gir = MolaSolta(40, 2.2),
      _cor = MolaSolta(90, 1.5),
      _bul = MolaSolta(60, 2.5),
      _desce = MolaSolta(220, 16);

  @override
  late final molas = [_luz, _ang, _bal, _gir, _cor, _bul, _desce];

  bool _acesa = true, _duro = false;

  /// Acesa ou apagada.
  bool get acesa => _acesa;

  @override
  void arDo(double v, double s) {
    _ang.alvo = mal ? 0 : lim(v * .004, -8, 8) + lim(s, 0, 1) * 5;
    if (mal) {
      _bal.alvo = lim(v * .01, -16, 16);
      _desce.alvo = 1 - lim(s, 0, 1) * .4;
    }
    _cor.alvo = lim(-v * .02, -45, 45);
  }

  @override
  void pousaDo(double f) {
    if (mal) {
      _bal.v += f * 120;
      _gir.v += f * 220;
      _desce.alvo = 1;
    } else {
      _ang.v -= f * 190;
    }
    _cor.v += 180 * f + 30;
    if (!mal && f > .25 && _acesa) _luz.x *= 1 - f * .7;
  }

  @override
  void quebra(double f) {
    _ang.alvo = 0;
    _desce
      ..alvo = 1
      ..v = 5;
    _bal.v = -95;
    _gir
      ..alvo = 27
      ..v = 150;
    _bul.alvo = 1;
  }

  @override
  double consertaDo() {
    _desce.alvo = 0;
    _bul.alvo = 0;
    _bal.alvo = 0;
    _gir.alvo = 0;
    _duro = true;
    _ang.alvo = 0;
    _luz.alvo = 0;
    _acesa = false;
    depois(620, () => _cor.v += 420);
    depois(760, () {
      _acesa = true;
      _luz
        ..alvo = 1
        ..v = 14;
    });
    return 1050;
  }

  @override
  void toqueDo() {
    _acesa = !_acesa;
    _cor.v += 260;
    _ang.v += 26;
    _luz.alvo = _acesa ? 1 : 0;
  }

  @override
  List<Habito> get habitos => [
    (4000, 9000, () => _cor.v += (sorte.nextDouble() - .5) * 40),
  ];

  @override
  bool get manso =>
      _ang.v.abs() < 4 &&
      (_ang.x - _ang.alvo).abs() < .6 &&
      _luz.v.abs() < .1 &&
      (_luz.x - _luz.alvo).abs() < .03 &&
      _cor.v.abs() < 45;

  @override
  bool quadro(double ms) {
    if (!mal && _duro) {
      final freio = math.exp(-ms / 1000 * 9);
      _ang.v *= freio;
      _bal.v *= freio;
      _gir.v *= freio;
      if (_ang.x.abs() < .5 &&
          _ang.v.abs() < 4 &&
          _gir.x.abs() < .5 &&
          _bal.x.abs() < .5) {
        _duro = false;
      }
    }
    var l = lim(_luz.x, 0, 1.25);
    if (mal) {
      // pisca como lâmpada com mau contato
      final k = (t / 55).floor();
      final r = (math.sin(k * 12.9898) * 43758.5453).abs() % 1,
          lento = math.sin(t / 730) + math.sin(t / 410 + 1);
      l = lento > .5
          ? (r < .5 ? .9 : .25)
          : lento > .1
          ? (r < .22 ? .6 : .05)
          : .1;
    }
    final ds = math.max(-.02, _desce.x),
        b = _bal.x * grau,
        cx = 88 + math.sin(b) * 38 * ds,
        cy = 37 + math.cos(b) * 38 * ds,
        ga = _ang.x - 7 + _gir.x + _bal.x;
    for (final k in const ['cup', 'feixe']) {
      p(k).tr(
        af
          ..t(cx, cy)
          ..r(ga),
      );
    }
    final caido = ds > .02;
    p('fio').ver(caido);
    if (caido) {
      p('fio').d(
        ((cx * 50).round(), (cy * 50).round(), (ga * 20).round()),
        () => Path()
          ..moveTo(88, 39)
          ..quadraticBezierTo(
            88 + 9 * ds,
            37 + (cy - 37) * .45,
            cx + math.sin(ga * grau) * 5,
            cy - math.cos(ga * grau) * 5,
          ),
      );
    }
    final fora = lim(_desce.x, 0, 1);
    p('feixe').op(l * (1 - fora * .45));
    p('dentro').op(l);
    p('lamp').op(l);
    p('halo').op(l * .8);
    p('reflexo').op(l * .55 * (1 - fora));
    p('cor').tr(af..r(-ga + lim(_cor.x, -60, 60), 22, 34));
    p('bulbo').tr(
      af
        ..t(0, _bul.x * 7)
        ..r(_bul.x * -18, 0, 32),
    );
    return mal;
  }
}
