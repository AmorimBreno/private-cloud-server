import '../../comum/icones_dados.dart';

const _traco = Pintura(Papel.atual);

/// Os traços dos comandos de `Lixeira.dc.html`.
abstract final class IconesLixeira {
  static const restaurar = DadoIcone(
    nome: 'Restaurar',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [Forma('M8.5 5L4.5 9l4 4M4.5 9H14a5.5 5.5 0 0 1 0 11h-3', tracado: _traco)],
  );
  static const excluir = DadoIcone(
    nome: 'Excluir de vez',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [Forma('M4.5 7h15M9.5 7V4.5h5V7M6.5 7l.8 12.5h9.4L17.5 7M10.2 10.5v5.5M13.8 10.5v5.5', tracado: _traco)],
  );
}
