import 'package:flutter/widgets.dart';

import 'cores.dart';

/// Texto em Figtree com o peso exato do design. O peso vai também no eixo da
/// fonte variável; só `fontWeight` cairia no peso mais próximo.
TextStyle figtree(
  double tamanho, {
  double peso = 400,
  Color cor = Cores.tinta,
  double? altura,
  double espaco = 0,
  bool numerosIguais = false,
}) => TextStyle(
  fontFamily: 'Figtree',
  fontSize: tamanho,
  fontWeight: FontWeight.values[((peso / 100).round() - 1).clamp(0, 8)],
  fontVariations: [FontVariation.weight(peso)],
  color: cor,
  height: altura,
  letterSpacing: espaco * tamanho, // no design é em `em`
  leadingDistribution: TextLeadingDistribution.even,
  fontFeatures: numerosIguais ? const [FontFeature.tabularFigures()] : null,
  decoration: TextDecoration.none,
);
