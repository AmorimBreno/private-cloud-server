import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../pele.dart';

double luminancia(Color c) => c.computeLuminance();

Color _leva(Color de, Color para, bool Function(double) serve) {
  var c = de;
  for (var t = 0.0; t <= 1; t += .02) {
    c = mistura(de, para, t);
    if (serve(luminancia(c))) break;
  }
  return c;
}

/// A cor da obra levada até a luz pedida, para cima ou para baixo.
Color clara(int cor, double l) => _leva(corDe(cor), const Color(0xffffffff), (x) => x >= l);
Color escura(int cor, double l) => _leva(corDe(cor), const Color(0xff090a0f), (x) => x <= l);

double _luz(Color c) => c.r * .3 + c.g * .59 + c.b * .11;
const papel = Color(0xfff7f1e4);

/// A cor das folhas já lidas.
Color folhasLidas(int cor) {
  final c = corDe(cor);
  return mistura(papel, c, _luz(c) > .6 ? .75 : .5);
}

/// A cor da fita que marca a página.
Color fitaDe(int cor) {
  final c = corDe(cor), l = _luz(c);
  if (l > .6) return mistura(c, const Color(0xff281a12), .42);
  if (l < .15) return mistura(c, const Color(0xff96282e), .8);
  return mistura(c, const Color(0xff000000), .08);
}

/// As cores de uma ficha: escura para o que se vê, clara para o que se lê.
class TintaFicha {
  TintaFicha(Titulo o)
    : ver = !o.leitura,
      base = o.leitura ? clara(o.cor, .82) : escura(o.cor, .011),
      claro = clara(o.cor, .5),
      forte = escura(o.cor, .1),
      fita = clara(o.cor, .16),
      lida = folhasLidas(o.cor);
  final bool ver;
  final Color base, claro, forte, fita, lida;

  Color get texto => ver ? const Color(0xffffffff) : Cores.tinta;
  Color get segundo => ver ? const Color.fromRGBO(255, 255, 255, .76) : const Color(0xff3b404b);
  Color get pele => ver ? const Color.fromRGBO(255, 255, 255, .13) : const Color.fromRGBO(22, 24, 29, .075);
  Color get pele2 => ver ? const Color.fromRGBO(255, 255, 255, .22) : const Color.fromRGBO(22, 24, 29, .13);
  Color get cheio => ver ? claro : forte;
  Color get sobreCheio => ver ? const Color(0xff101218) : const Color(0xffffffff);
}

double misto(double a, double b, double t) => a + (b - a) * t;
double limita(double x, double a, double b) => math.max(a, math.min(b, x));
