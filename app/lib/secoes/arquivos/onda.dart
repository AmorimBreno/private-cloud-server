import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// `waveA`: a cor nova sobe pela pasta como uma onda. As alturas (em % da
/// caixa) dos 17 pontos do recorte em cada quadro-chave do design.
const _onda = [
  (0, [114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114, 114]),
  (0.11, [112.1, 112.6, 112, 110.6, 108.8, 107.3, 106.4, 106.7, 107.8, 109.5, 111.2, 112.3, 112.5, 111.6, 110, 108.2, 106.9]),
  (0.22, [102.6, 100.4, 97.1, 94, 91.9, 91.7, 93.4, 96.4, 99.7, 102.3, 103.1, 102, 99.4, 96, 93.1, 91.6, 92.1]),
  (0.33, [80.9, 76.4, 73.1, 72, 73.5, 77.2, 81.7, 85.6, 87.5, 86.8, 83.7, 79.4, 75.1, 72.4, 72.2, 74.6, 78.7]),
  (0.44, [52.2, 50.2, 51, 54.6, 59.6, 64.4, 67.4, 67.5, 64.7, 60, 55, 51.2, 50.1, 52, 56.2, 61.3, 65.7]),
  (0.56, [28.5, 31.4, 36.1, 41.2, 44.8, 45.9, 43.9, 39.7, 34.5, 30.2, 28.2, 29.2, 32.8, 37.9, 42.6, 45.5, 45.5]),
  (0.67, [14, 18.6, 22.3, 24, 23.1, 19.8, 15.4, 11.2, 8.7, 8.8, 11.3, 15.5, 20, 23.1, 24, 22.2, 18.4]),
  (0.78, [2.5, 4.2, 4.1, 2.2, -0.9, -4.2, -6.5, -7.1, -5.7, -2.9, 0.5, 3.2, 4.4, 3.7, 1.2, -2.1, -5.1]),
  (0.89, [-10.4, -11.2, -12.7, -14.5, -15.9, -16.5, -16.1, -14.8, -13, -11.4, -10.5, -10.6, -11.6, -13.3, -15.1, -16.3, -16.5]),
  (1, [-18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18, -18]),
];

const _curva = Cubic(.45, .05, .35, 1);

/// O recorte no instante [t] (0 a 1) para uma caixa de tamanho [s].
Path recorteOnda(double t, Size s) {
  var k = 1;
  while (k < _onda.length - 1 && t > _onda[k].$1) {
    k++;
  }
  final (a, de) = _onda[k - 1];
  final (b, para) = _onda[k];
  final v = _curva.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
  final p = Path();
  for (var i = 0; i < 17; i++) {
    final x = (-12 + 7.75 * i) / 100 * s.width, y = (de[i] + (para[i] - de[i]) * v) / 100 * s.height;
    i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
  }
  return p
    ..lineTo(1.12 * s.width, 1.3 * s.height)
    ..lineTo(-.12 * s.width, 1.3 * s.height)
    ..close();
}

/// `wobA`: a pasta balança enquanto a cor muda. Giro em radianos e escala.
(double, double) balanco(double t) {
  const c = [
    (0.0, 0.0, 1.0), (.14, -4.0, 1.02), (.32, 3.4, 1.03), (.5, -2.4, 1.0), //
    (.68, 1.4, 1.0), (.84, -.6, 1.0), (1.0, 0.0, 1.0),
  ];
  for (var i = 1; i < c.length; i++) {
    final (b, gb, eb) = c[i];
    if (t > b) continue;
    final (a, ga, ea) = c[i - 1];
    final v = Curves.easeInOut.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
    return ((ga + (gb - ga) * v) * math.pi / 180, ea + (eb - ea) * v);
  }
  return (0, 1);
}
