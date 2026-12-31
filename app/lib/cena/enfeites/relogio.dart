import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Relógio de mesa: marca a hora de verdade.
class Relogio extends EnfeiteVivo {
  Relogio({super.calmo})
    : super(
        'relogio',
        rotulo: 'Relógio de mesa',
        tamanho: const Size(112, 152),
        peso: .75,
        limiar: .65,
      ) {
    _certa();
    _ss.x = _ss.alvo = _hora().$3;
    _roda = corpo(
      Corpo(
        x: 92,
        y: 26,
        e: .45,
        mu: .8,
        atrito: 1.3,
        esq: -8,
        dir: 126,
        leve: 14,
        pts: [
          for (var i = 0; i < 12; i++)
            (math.cos(i / 6 * math.pi) * 9, math.sin(i / 6 * math.pi) * 9),
        ],
      ),
    );
    _cacos = [
      corpo(
        Corpo(
          x: 66,
          y: 32,
          e: .3,
          esq: -6,
          dir: 118,
          leve: 14,
          pts: const [(-6, 4), (0, -6), (6, 3)],
        ),
      ),
      corpo(
        Corpo(
          x: 74,
          y: 30,
          e: .3,
          leve: 16,
          esq: -6,
          dir: 118,
          pts: const [(-4, 3), (-1, -4), (5, 2)],
        ),
      ),
    ];
  }

  /// A hora mostrada; trocável nos testes.
  static DateTime Function() agora = DateTime.now;

  final _pen = MolaSolta(40, 1.1),
      _hh = MolaSolta(90, 13),
      _mm = MolaSolta(90, 13),
      _ss = MolaSolta(1100, 30),
      _sol = MolaSolta(26, 1.5),
      _mola = MolaSolta(210, 8),
      _molAng = MolaSolta(90, 4),
      _cai = MolaSolta(200, 15),
      _tri = MolaSolta(200, 26);

  @override
  late final molas = [
    _pen,
    _hh,
    _mm,
    _ss,
    _sol,
    _mola,
    _molAng,
    _cai,
    _tri,
  ];

  late final Corpo _roda;
  late final List<Corpo> _cacos;

  double _ang = 0, _angHora = 0, _gira = 0, _pulo = 0;
  bool _soltos = false, _levando = false;

  /// Graus dos ponteiros de horas, minutos e segundos.
  (double, double, double) _hora() {
    final d = agora();
    final s = d.second.toDouble(), m = d.minute + s / 60;
    final h = d.hour % 12 + m / 60;
    return (h * 30, m * 6, s * 6);
  }

  void _certa() {
    final h = _hora();
    _angHora = h.$1;
    _ang = h.$2;
  }

  /// Os ponteiros aceleram várias voltas até a hora certa.
  void _volta(double d, double extra) {
    final h = _hora(), a = _ang, c = _angHora;
    final da = voltaAng((h.$2 - a) * grau) / grau + extra * 360,
        dc = voltaAng((h.$1 - c) * grau) / grau + extra * 30;
    _levando = true;
    vai(
      d,
      (t) {
        final e = vaivem(t);
        _ang = a + da * e;
        _angHora = c + dc * e;
      },
      0,
      () {
        _levando = false;
        _certa();
      },
    );
  }

  @override
  void arDo(double v, double s) {
    boia = lim(s, 0, 1);
    if (v.abs() > 60) _pen.v += lim(v * .004, -14, 14);
    _gira = v.abs() > 2 ? v : 0;
    if (v.abs() < 2 && _soltos && !mal) {
      _soltos = false;
      _volta(700, 0);
    }
  }

  @override
  void pousaDo(double f) {
    _pen.v += (sorte.nextDouble() < .5 ? -1 : 1) * (30 + f * 150);
    _mola.v += f * 30;
    _molAng.v += f * 260;
    if (mal) _sol.v += f * 500;
  }

  @override
  void quebra(double f) {
    _soltos = false;
    _sol.x = voltaAng(_ang * grau) / grau;
    if (_sol.x < 0) _sol.x += 360;
    _sol
      ..alvo = 176
      ..v = 200;
    _cai.alvo = 1;
    _mola
      ..alvo = 1
      ..v = 9;
    _molAng
      ..alvo = 24
      ..v = 240;
    _tri.alvo = 1;
    solto(_roda, 60, -300, 6);
    solto(_cacos[0], -45, -90, -5);
    solto(_cacos[1], 55, -140, 7);
  }

  @override
  double consertaDo() {
    _ang = _sol.x;
    _mola.alvo = 0;
    _molAng.alvo = 0;
    _tri.alvo = 0;
    _cai.alvo = 0;
    junta(_roda, 520, 0, 34);
    for (var i = 0; i < 2; i++) {
      junta(_cacos[i], 460, 60.0 + i * 70, 30);
    }
    depois(200, () => _volta(980, 3));
    _lampejo(520, .75, 760);
    _pen.v += 80;
    return 1300;
  }

  void _lampejo(double d, double forca, [double atraso = 0]) => vai(d, (t) {
    p('lamb').op(t < 1 ? math.sin(t * math.pi) * forca : 0);
    p('lamb').tr(af..t(t * 60));
  }, atraso);

  @override
  void toqueDo() {
    _ss.v += 700;
    _pen.v += 110;
    vai(420, (t) => _pulo = math.sin(t * math.pi * 3) * (1 - t) * 9);
    _lampejo(300, .6);
  }

  @override
  List<Habito> get habitos => [
    (
      1000,
      1000,
      () {
        if (_levando || _soltos) return;
        final h = _hora();
        if (h.$3 != _ss.alvo % 360) {
          _ss.alvo += voltaAng((h.$3 - _ss.alvo) * grau) / grau;
        }
        _ang = h.$2;
        _angHora = h.$1;
        _pen.v += (_pen.v >= 0 ? 1 : -1) * 9;
      },
    ),
  ];

  @override
  bool get manso =>
      // o pêndulo balança devagar; o tique do ponteiro pede todos os quadros
      _ss.v.abs() < 4 && (_ss.x - _ss.alvo).abs() < .5;

  @override
  bool quadro(double ms) {
    if (_gira != 0 && !mal) {
      _soltos = true;
      final k = lim(_gira, -2600, 2600) * ms * .00045;
      _ang += k;
      _angHora += k / 12;
      _ss.alvo += k * 1.5;
      _ss.x = _ss.alvo;
    }
    if (!ligado && _pen.x.abs() < .4 && _pen.v.abs() < 3) _pen.x = _pen.v = 0;
    if (mal && (_sol.x - 176).abs() < .3 && _sol.v.abs() < 2) {
      _sol.x = 176;
      _sol.v = 0;
    }
    p('pen').tr(af..r(lim(_pen.x, -17, 17), 56, 78));
    final c = _cai.x;
    p('min').tr(
      af
        ..t(56 + c * .6, 55 + c * 3.2)
        ..r(mal ? _sol.x : _ang + _pulo),
    );
    p('hor').tr(
      af
        ..t(56, 55)
        ..r(_angHora + c * 14 - _pulo * .4),
    );
    p('seg').tr(
      af
        ..t(56, 55)
        ..r(_ss.x),
    );
    final torto = c > .02;
    p('segp').d(torto ? (c * 100).round() : 0, () {
      final d = Path()..moveTo(0, 8);
      return torto
          ? (d
              ..lineTo(0, -14)
              ..quadraticBezierTo(c, -21, c * 9, -29 + c * 5))
          : (d..lineTo(0, -29));
    });
    final l = _mola.x;
    p('mol').op(l > .04 ? 1 : 0);
    if (l > .04) {
      poeMola('mol', 84, 26, 26 + _molAng.x, math.max(2, l * 42), 6, 5);
    }
    final t = lim(_tri.x, 0, 1);
    for (var i = 0; i < 7; i++) {
      final u = lim(t * 1.6 - (i > 4 ? .55 : i * .04), 0, 1);
      p('ri$i').traca(u);
      p('rb$i').traca(u);
    }
    p('falta').op(lim(t * 2 - 1, 0, 1));
    p('roda').ver(_roda.livre);
    if (_roda.livre) poe(p('roda'), _roda);
    for (var i = 0; i < 2; i++) {
      final k = _cacos[i];
      p('caco$i').ver(k.livre);
      if (k.livre) poe(p('caco$i'), k);
    }
    return false;
  }
}
