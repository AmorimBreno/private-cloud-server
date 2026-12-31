import 'package:flutter/widgets.dart';

/// Os efeitos escolhidos em Ajustes. Leves: sem o fundo colorido e sem o
/// desfoque do vidro, que são o que mais custa à placa de vídeo.
class Efeitos extends InheritedWidget {
  const Efeitos({super.key, required this.leves, required super.child});
  final bool leves;

  static bool saoLeves(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Efeitos>()?.leves ?? false;

  /// O branco do painel sem nada atrás.
  static const painel = Color(0xfffbfbfc);

  /// A cor de um vidro que perdeu o desfoque: opaca, para o que está atrás não
  /// se misturar ao texto. Um véu ralo continua deixando ver a página.
  static Color semVidro(Color c) => c.a < .6 ? c : Color.alphaBlend(c, painel);

  @override
  bool updateShouldNotify(Efeitos v) => v.leves != leves;
}
