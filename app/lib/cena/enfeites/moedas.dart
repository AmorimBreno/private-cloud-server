import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import 'base.dart';

/// Pilha de moedas.
class Moedas extends EnfeiteVivo {
  Moedas({super.calmo})
    : super(
        'moedas',
        rotulo: 'Pilha de moedas',
        tamanho: const Size(132, 96),
        peso: .8,
        limiar: .5,
      ) {
    // as seis de cima desabam: três para cada lado, cada uma no seu andar
    var esq = 0, dir = 0;
    _soltas = [
      for (var i = 5; i < _n; i++)
        () {
          final (x, y) = _casa(i);
          final l = i.isOdd ? 1 : -1, q = l < 0 ? esq++ : dir++;
          return corpo(
            Corpo(
              x: x,
              y: y,
              e: .26,
              mu: .5,
              atrito: 5,
              leve: 8.0 + q * 4,
              chao: 96 - 1.2 - q * _a,
              esq: l < 0 ? -12 : 58,
              dir: l < 0 ? 74 : 144,
              pts: const [
                (-_w, -_a / 2),
                (_w, -_a / 2),
                (_w, _a / 2),
                (-_w, _a / 2),
              ],
            ),
          );
        }(),
    ];
  }

  static const _n = 11, _a = 7.6, _w = 23.5;

  final _r = Semente(17);
  late final List<double> _desvio = [
    for (var i = 0; i < _n; i++) (_r.nextDouble() - .5) * 5.5,
  ];
  final _y = [
    for (var i = 0; i < _n; i++) MolaSolta(260.0 - i * 9, 13 - i * .35),
  ];
  final _x = [for (var i = 0; i < _n; i++) MolaSolta(150.0 - i * 7, 8)];

  @override
  late final molas = [
    for (var i = 0; i < _n; i++) ...[_y[i], _x[i]],
  ];

  late final List<Corpo> _soltas;

  (double, double) _casa(int i) =>
      (66 + _desvio[i], 96 - 1.2 - _a / 2 - i * _a);

  @override
  void arDo(double v, double s) {
    final f = lim(s, 0, 1);
    boia = f;
    for (var i = 0; i < _n; i++) {
      final fora = mal && i > 4;
      _y[i].alvo = fora ? 0 : -f * i * 2.7;
      _x[i].alvo = fora
          ? 0
          : lim(v * .0011, -2.5, 2.5) * math.sin(i * 1.3 + 1) * f * 1.5;
    }
  }

  @override
  void pousaDo(double f) {
    for (var i = 0; i < _n; i++) {
      _x[i].v += (_r.nextDouble() - .5) * f * 90 * (.3 + i / _n);
      if (_y[i].x > -1) _y[i].v -= f * i * 9;
    }
  }

  @override
  void quebra(double f) {
    for (var u = 0; u < _soltas.length; u++) {
      final k = _soltas[u], l = (u + 5).isOdd ? 1 : -1;
      depois((5 - u) * 26, () {
        if (!mal) return;
        solto(
          k,
          l *
              (132 -
                  u * 8 +
                  const [9, -10, -14, 12, 16, -4][u] +
                  sorte.nextDouble() * 14),
          -80.0 - u * 20,
          l * (1.5 + u * .3),
        );
      });
    }
  }

  @override
  double consertaDo() {
    for (var u = 0; u < _soltas.length; u++) {
      final i = u + 5;
      junta(_soltas[u], 400, u * 105.0, 30.0 + u * 5, () {
        for (var j = 0; j <= i; j++) {
          _y[j].v += 26;
        }
        if (i == _n - 1) _brilho();
      });
    }
    return 400 + 5 * 105 + 380;
  }

  void _brilho() {
    final (x, y) = _casa(_n - 1);
    vai(460, (t) {
      p('bri').op(t < 1 ? math.sin(math.pi * t) : 0);
      p('bri').tr(
        af
          ..t(x - 15, y - 5)
          ..r(t * 70)
          ..s(.3 + math.sin(math.pi * t) * 1.1),
      );
    });
  }

  @override
  void toqueDo() {
    for (var i = 1; i < _n; i++) {
      depois(i * 16.0, () {
        _y[i].v -= 34 + i * 11;
        _x[i].v += (_r.nextDouble() - .5) * 40;
      });
    }
    _brilho();
  }

  @override
  List<Habito> get habitos => [(6000, 14000, _brilho)];

  @override
  bool quadro(double ms) {
    var ant = 99.0;
    for (var i = 0; i < _n; i++) {
      final k = i > 4 ? _soltas[i - 5] : null;
      if (k != null && k.livre) {
        // moeda é simétrica: meia volta é o mesmo desenho
        final a = k.a;
        k.a = a - math.pi * (a / math.pi).round();
        poe(p('m$i'), k);
        k.a = a;
        continue;
      }
      final (x, y) = _casa(i);
      final sobe = math.min(_y[i].x, ant);
      ant = sobe;
      p('m$i').tr(af..t(x + _x[i].x, y + math.min(0, sobe)));
    }
    return false;
  }
}
