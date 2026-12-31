import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import '../comum/icones.dart';

final Map<String, Path> _caminhos = {};

/// O caminho de um `d` de SVG, guardado, para os pintores da moldura.
Path caminhoSvg(String d) => _caminhos.putIfAbsent(d, () {
  final p = _Destino();
  writeSvgPathDataToPath(d, p);
  return p.path;
});

class _Destino extends PathProxy {
  final path = Path();
  @override
  void close() => path.close();
  @override
  void cubicTo(double a, double b, double c, double d, double e, double f) =>
      path.cubicTo(a, b, c, d, e, f);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

const _a = Pintura(Papel.atual);

/// Os ícones que só a moldura usa.
abstract final class IconesCasca {
  static const casa = Icones.casa;
  static const barra = DadoIcone(
    nome: 'barra lateral',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma(
        'M7 5H17A3.5 3.5 0 0 1 20.5 8.5V15.5A3.5 3.5 0 0 1 17 19H7A3.5 3.5 0 0 1 3.5 15.5V8.5A3.5 3.5 0 0 1 7 5Z',
        tracado: _a,
      ),
      Forma('M9.500 5v14', tracado: _a),
    ],
  );
  static const barraCheia = DadoIcone(
    nome: 'barra lateral aberta',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma(
        'M4.500 8.500q0-2.500 2.500-2.500h2v12H7q-2.500 0-2.500-2.500z',
        preenchimento: Pintura(Papel.clara),
      ),
    ],
  );
  static const pasta = DadoIcone(
    nome: 'pasta',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma(
        'M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
        tracado: _a,
      ),
    ],
  );
  // o × de texto do design
  static const xis = DadoIcone(
    nome: 'fechar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M6.6 6.6l10.800 10.800M17.4 6.6l-10.800 10.800', tracado: _a),
    ],
  );
  static const maximizar = DadoIcone(
    nome: 'maximizar',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma(
        'M8 6H16A2 2 0 0 1 18 8V16A2 2 0 0 1 16 18H8A2 2 0 0 1 6 16V8A2 2 0 0 1 8 6Z',
        tracado: _a,
      ),
    ],
  );
  static const restaurar = DadoIcone(
    nome: 'restaurar',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma(
        'M7 9H13A2 2 0 0 1 15 11V17A2 2 0 0 1 13 19H7A2 2 0 0 1 5 17V11A2 2 0 0 1 7 9Z',
        tracado: _a,
      ),
      Forma(
        'M9 9V7a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2h-2',
        tracado: _a,
      ),
    ],
  );
}
