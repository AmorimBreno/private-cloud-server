import '../comum/icones.dart';

const _cor = Pintura(Papel.atual), _escura = Pintura(Papel.escura), _clara = Pintura(Papel.clara);

DadoIcone _traco(String nome, List<String> d, [double espessura = 1.9]) => DadoIcone(
  nome: nome,
  largura: 24,
  altura: 24,
  espessura: espessura,
  formas: [for (final x in d) Forma(x, tracado: _cor)],
);

/// Os ícones de Envios, sem conexão e conflito, como no gerador do design.
abstract final class IconesEnvios {
  static final fecha = _traco('Fechar', const ['M6.5 6.5l11 11M17.5 6.5l-11 11']);
  static final pausa = _traco('Pausar', const ['M9 6v12M15 6v12'], 2.6);
  static final toca = _traco('Continuar', const ['M8.5 5.5l9.5 6.5-9.5 6.5z'], 2);
  static final certo = _traco('Pronto', const ['M5 12.5l4.5 4.5L19 7.5'], 3);
  static final gira = _traco('Tentar de novo', const ['M19.5 12a7.5 7.5 0 1 1-2.3-5.4M19.5 4v4.5H15'], 2.1);
  static final sobe = _traco('Enviar', const ['M12 19V5.5M6 11.5l6-6 6 6']);
  static final desce = _traco('Baixar', const ['M12 5v13.5M6 12.5l6 6 6-6'], 2.1);
  static final nuvem = _traco('Só no servidor', const [
    'M7.5 18.5a4.3 4.3 0 0 1-.5-8.5 5.5 5.5 0 0 1 10.6 1.2 3.7 3.7 0 0 1-.6 7.3z',
  ]);
  static final relogio = _traco('Esperando conexão', const [
    'M4 12A8 8 0 1 0 20 12A8 8 0 1 0 4 12Z',
    'M12 7.5V12l3 2',
  ]);
  static final lapis = _traco('Mudou', const ['M5 19l1-4.2L15.8 5l3.2 3.2L9.2 18z']);
  static final pasta = _traco('Pasta', const [
    'M3.5 7a2 2 0 0 1 2-2h3.8l2 2.5h7.2a2 2 0 0 1 2 2v7.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z',
  ]);
  static final troca = _traco('Mudou de lugar', const [
    'M5 8.5h13M14.5 5L18 8.5 14.5 12M19 15.5H6M9.5 12L6 15.5 9.5 19',
  ]);
  static final copia = _traco('Copiou', const [
    'M10.5 8.5H17A2.5 2.5 0 0 1 19.5 11V17.5A2.5 2.5 0 0 1 17 20H10.5A2.5 2.5 0 0 1 8 17.5V11A2.5 2.5 0 0 1 10.5 8.500Z',
    'M5 15.5A2 2 0 0 1 4.500 14V7A2.5 2.5 0 0 1 7 4.500H14A2 2 0 0 1 15.500 5',
  ]);
  static final lixo = _traco('Apagou', const [
    'M4.5 7h15M9.5 7V4.5h5V7M6.5 7l.8 12.5h9.4L17.5 7M10.2 10.5v5.5M13.8 10.5v5.5',
  ]);

  static const celular = DadoIcone(
    nome: 'Celular',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma(
        'M9.4 2.5H14.6A3.4 3.4 0 0 1 18 5.9V18.1A3.4 3.4 0 0 1 14.6 21.5H9.4A3.4 3.4 0 0 1 6 18.1V5.9A3.4 3.4 0 0 1 9.4 2.5Z',
        preenchimento: _clara,
      ),
      Forma(
        'M10.65 17.6H13.35A.85 .85 0 0 1 14.2 18.45V18.45A.85 .85 0 0 1 13.35 19.3H10.65A.85 .85 0 0 1 9.8 18.45V18.45A.85 .85 0 0 1 10.65 17.6Z',
        preenchimento: _escura,
      ),
    ],
  );
}
