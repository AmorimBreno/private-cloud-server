import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Xícara de café, com a fumaça subindo.
class Xicara extends EnfeiteVivo {
  Xicara({super.calmo})
    : super(
        'xicara',
        rotulo: 'Xícara de café',
        tamanho: const Size(118, 98),
        peso: .3,
        limiar: .55,
      ) {
    _copo = corpo(
      Corpo(
        x: 60,
        y: 67,
        e: .3,
        mu: .4,
        atrito: 3.5,
        leve: 9,
        esq: -14,
        dir: 128,
        pts: const [
          (-29, -25), (0, -29), (29, -25), (27, 1), (23, 12), (15, 23), //
          (-15, 23), (-23, 12), (-27, 1), (44, -10), (43, 6),
        ],
      ),
    );
    _gotas = [
      for (var i = 0; i < 4; i++)
        corpo(
          Corpo(
            x: 36,
            y: 46,
            e: .1,
            mu: 1,
            atrito: 14,
            esq: -30,
            dir: 140,
            leve: 12,
            pts: const [(-1, 0), (0, -1), (1, 0), (0, 1.5)],
          ),
        ),
    ];
  }

  final _pires = MolaSolta(320, 7),
      _poca = MolaSolta(40, 11),
      _sobe = MolaSolta(330, 14),
      _gira = MolaSolta(260, 9),
      _nivel = MolaSolta(160, 5),
      _vz = MolaSolta(200, 24);

  @override
  late final molas = [_pires, _poca, _sobe, _gira, _nivel, _vz];

  late final Corpo _copo;
  late final List<Corpo> _gotas;

  /// Tempo da fumaça e se ela já começou (a miniatura não tem fumaça).
  double _tempo = 0;
  bool _fumega = false;

  /// A fumaça é lenta: 30 quadros por segundo bastam, e a estante dorme entre
  /// um e outro.
  static const _quadroDaFumaca = 1000 / 30;

  @override
  void arDo(double v, double s) {
    final f = lim(s, 0, 1);
    boia = f;
    _sobe.alvo = mal ? 0 : -f * 9;
    _gira.alvo = mal ? 0 : f * -5;
    _nivel.alvo = lim(v * .003, -6, 6);
  }

  @override
  void pousaDo(double f) {
    _pires.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 46;
    _sobe.v += f * 120;
    _gira.v += (sorte.nextDouble() < .5 ? -1 : 1) * f * 70;
    _nivel.v += f * 60;
  }

  @override
  void quebra(double f) {
    _sobe.x = _sobe.alvo = _gira.x = _gira.alvo = 0;
    solto(_copo, -26, -235, -7.2);
    for (var i = 0; i < 4; i++) {
      solto(
        _gotas[i],
        const [-120.0, -70.0, 60.0, -170.0][i],
        const [-210.0, -270.0, -250.0, -140.0][i],
        4,
      );
    }
    _vz.alvo = 1;
    depois(340, () {
      if (mal) _poca.alvo = 1;
    });
  }

  @override
  double consertaDo() {
    _poca.alvo = 0;
    for (var i = 0; i < 4; i++) {
      junta(_gotas[i], 380, 60.0 + i * 60, 30);
    }
    junta(_copo, 640, 120, 30, () {
      _pires.v += 26;
      _sobe.v += 40;
      _gira.v += 50;
      _vz.alvo = 0;
      _nivel.v += 40;
    });
    return 1050;
  }

  @override
  void toqueDo() {
    _sobe.v -= 95;
    _gira.v += 80;
    _pires.v += 12;
    _nivel.v += 40;
  }

  @override
  bool passo(double bruto) {
    if (ligado) {
      _fumega = true;
      _tempo += bruto;
    }
    return super.passo(bruto);
  }

  @override
  double? get proximoHabito =>
      ligado && 1 - _vz.x * 1.5 > 0 ? _quadroDaFumaca : null;

  @override
  bool quadro(double ms) {
    _fumaca();
    p('vapor').op(lim(1 - _vz.x * 1.5, 0, 1));
    p('pires').tr(af..r(_pires.x, 59, 96));
    if (_copo.livre) {
      poe(p('xic'), _copo);
    } else {
      p('xic').tr(
        af
          ..t(60, 67 + math.min(.6, _sobe.x))
          ..r(_gira.x * .6 + _pires.x, 0, 23),
      );
    }
    final a = lim(_nivel.x, -7, 7), vazio = lim(_vz.x, 0, 1);
    p('cafe').tr(
      af
        ..t(0, vazio * 3)
        ..r(a * .5, 0, -22)
        ..s(1 - vazio * .3, 1),
    );
    p('cafe').op(1 - _vz.x * 1.2); // abaixo de 0 não desenha
    p('fundo').op(vazio * .8);
    p('aoc').op(_copo.livre ? 0 : .45);
    final k = lim(_poca.x, 0, 1.1);
    p('poca').ver(k > .02);
    p('pocab').ver(k > .2);
    for (final n in const ['poca', 'pocab']) {
      p(n).tr(
        af
          ..t(10, 98)
          ..s(k * .9, math.min(1, .5 + k * .5)),
      );
    }
    for (var i = 0; i < 4; i++) {
      final g = _gotas[i];
      p('go$i').ver(g.livre);
      if (g.livre) poe(p('go$i'), g);
    }
    return false;
  }

  /// A animação de CSS da fumaça: sobe 18 unidades em 3,6 s, três fios
  /// defasados.
  void _fumaca() {
    const fios = [('vap49', 0.0), ('vap59', 1300.0), ('vap71', 2500.0)];
    for (final (nome, adiante) in fios) {
      if (!_fumega || calmo) {
        p(nome).op(0);
        continue;
      }
      final f = ((_tempo + adiante) / 3600) % 1;
      p(nome).op(
        f < .3
            ? .85 * f / .3
            : f < .7
            ? .85 - .35 * (f - .3) / .4
            : .5 * (1 - f) / .3,
      );
      p(nome).tr(af..t(0, 9 - 18 * f));
    }
  }
}
