import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Baleia de corda, sobre rodas.
class Baleia extends EnfeiteVivo {
  Baleia({super.calmo})
    : super(
        'baleia',
        rotulo: 'Baleia de corda',
        tamanho: const Size(146, 100),
        peso: .45,
        limiar: .58,
      ) {
    _chave = corpo(
      Corpo(
        x: 75,
        y: 10,
        e: .38,
        leve: 14,
        esq: -6,
        dir: 154,
        pts: const [
          (-14, -8), (-9, -11), (9, -11), (14, -8), (13, 1), (2, 12), //
          (-2, 12), (-13, 1),
        ],
      ),
    );
    _solta = corpo(
      Corpo(
        x: 90,
        y: 90.5,
        e: .35,
        mu: .7,
        atrito: .8,
        leve: 12,
        esq: -6,
        dir: 156,
        pts: [
          for (var i = 0; i < 14; i++)
            (
              math.cos(i / 7 * math.pi) * 9.5,
              math.sin(i / 7 * math.pi) * 9.5,
            ),
        ],
      ),
    );
  }

  final _cau = MolaSolta(120, 5),
      _anda = MolaSolta(60, 9),
      _inc = MolaSolta(160, 9),
      _mola = MolaSolta(200, 7),
      _molA = MolaSolta(80, 3.5),
      _nad = MolaSolta(110, 6),
      _pal = MolaSolta(300, 26),
      _sus = MolaSolta(240, 13);

  @override
  late final molas = [_cau, _anda, _inc, _mola, _molA, _nad, _pal, _sus];

  late final Corpo _chave, _solta;

  /// Ângulo da chave de dar corda e a velocidade dela.
  double _corda = 0, _kv = 0;

  @override
  void arDo(double v, double s) {
    final f = lim(s, 0, 1);
    boia = f;
    if (!mal) _kv += v.abs() * .0009;
    _cau.alvo = lim(-v * .014, -20, 20);
    _nad.alvo = f * -26;
    _sus.alvo = mal ? 0 : -f * 3;
    if (!mal) _pal.alvo = 0;
  }

  @override
  void pousaDo(double f) {
    _cau.v += f * 260;
    _nad.v += f * 240;
    _sus.v += f * 110;
    _mola.v += f * 12;
    _molA.v += f * 200;
  }

  @override
  void quebra(double f) {
    _kv = 0;
    _inc
      ..alvo = 8.3
      ..v = 60;
    _mola
      ..alvo = 1
      ..v = 10;
    _molA
      ..alvo = -16
      ..v = -260;
    _pal.alvo = .62;
    _sus.alvo = 0;
    solto(_chave, -75, -300, -7);
    solto(_solta, 85, -120, 5);
  }

  @override
  double consertaDo() {
    junta(_solta, 520, 0, 8, () {
      _inc.alvo = 0;
      _sus.v -= 70;
    });
    _mola.alvo = 0;
    _molA.alvo = 0;
    junta(_chave, 620, 200, 26, () {
      _kv += 22;
      _pal.alvo = 0;
      _cau.v += 260;
    });
    depois(980, () => _anda.v -= 60);
    return 1320;
  }

  @override
  void toqueDo() {
    _kv += 13;
    _anda.v -= 95;
    _cau.v += 220;
    _nad.v -= 180;
    _sus.v -= 34;
  }

  @override
  List<Habito> get habitos => [
    (
      2800,
      6500,
      () {
        _pal.alvo = 1;
        depois(120, () => _pal.alvo = 0);
      },
    ),
    (
      4000,
      9000,
      () {
        _cau.v += 60;
        _nad.v -= 40;
      },
    ),
  ];

  @override
  bool quadro(double ms) {
    if (_inc.x > 8.3) {
      _inc.x = 8.3;
      if (_inc.v > 0) _inc.v *= -.32;
    } else if (_inc.x < 0 && !mal) {
      _inc.x = 0;
      _inc.v *= -.3;
    }
    _kv *= math.exp(-ms / 1000 * 1.7);
    double reta() => (_corda / math.pi).round() * math.pi;
    if (_kv < .15) {
      final al = reta();
      _kv = 0;
      _corda += (al - _corda) * math.min(1, ms / 90);
      if ((al - _corda).abs() < .01) _corda = al;
    }
    _corda += _kv * ms / 1000;
    final an = _anda.x, chaveFora = _chave.livre, rodaFora = _solta.livre;
    p('carro').tr(
      af
        ..t(an, _sus.x)
        ..r(_inc.x, 42, 100),
    );
    p('chave').tr(
      af
        ..t(75, 21)
        ..r(4),
    );
    p('chave').ver(!chaveFora);
    p('chs').ver(chaveFora);
    final c = math.cos(_corda);
    p('asas').tr(af..s(c.abs() < .12 ? .12 * (c < 0 ? -1 : 1) : c, 1));
    if (chaveFora) poe(p('chs'), _chave);
    p('r1').tr(af..r(an * 6));
    if (rodaFora) {
      poe(p('r2p'), _solta);
    } else {
      p('r2p').tr(
        af
          ..t(90 + an, 90.5 + math.min(0, _sus.x))
          ..r(an * 6),
      );
    }
    p('toco').ver(rodaFora);
    p('cauda').tr(af..r(_cau.x, 122, 44));
    p('nada').tr(af..r(_nad.x, 54, 63));
    final l = _mola.x;
    p('mol').op(l > .04 ? 1 : 0);
    if (l > .04) {
      poeMola('mol', 75, 21, _molA.x, math.max(2, l * 32), 5.5, 4);
    }
    final q = lim(_pal.x, 0, 1);
    p('palp').op(q > .04 ? 1 : 0);
    p('palp').d((q * 100).round(), () {
      final y = -6 + q * 12;
      return Path()
        ..moveTo(-6.3, 0)
        ..arcToPoint(const Offset(6.3, 0), radius: const Radius.circular(6.3))
        ..cubicTo(4, y, -4, y, -6.3, 0)
        ..close();
    });
    p('boca').d(
      mal,
      () => mal
          ? (Path()
              ..moveTo(12, 59)
              ..cubicTo(15.5, 56, 20.5, 55.8, 25, 58.5))
          : (Path()
              ..moveTo(11.5, 56.8)
              ..cubicTo(16, 60, 21, 60, 25, 57)),
    );
    p('iris').tr(af..t(0, mal ? 2 : 0));
    return _kv > 0 || (reta() - _corda).abs() > .01;
  }
}
