// Gerado por app/ferramentas/extrai_icones.js a partir da pasta do design. Não edite à mão.

/// Papel de uma cor no ícone: a cor do design vira uma destas ou fica fixa.
enum Papel { atual, escura, clara }

/// Pintura de uma forma: um papel (cor vinda do widget) ou uma cor fixa do design.
final class Pintura {
  const Pintura(this.papel) : argb = 0;
  const Pintura.fixa(this.argb) : papel = null;

  final Papel? papel;
  final int argb;
}

/// Uma forma do ícone, já em caminho. espessura nula = a do ícone.
final class Forma {
  const Forma(
    this.d, {
    this.preenchimento,
    this.tracado,
    this.espessura,
    this.opacidade = 1,
    this.arredondado = true,
    this.juncaoArredondada = true,
    this.tracejado,
  });

  final String d;
  final Pintura? preenchimento;
  final Pintura? tracado;
  final double? espessura;
  final double opacidade;
  final bool arredondado;
  final bool juncaoArredondada;
  final List<double>? tracejado;
}

/// Um ícone: nome em português, tamanho do viewBox (origem 0 0), espessura do design e as formas.
final class DadoIcone {
  const DadoIcone({
    required this.nome,
    required this.largura,
    required this.altura,
    required this.espessura,
    required this.formas,
  });

  final String nome;
  final double largura;
  final double altura;
  final double? espessura;
  final List<Forma> formas;
}

const _atual = Pintura(Papel.atual);
const _escura = Pintura(Papel.escura);
const _clara = Pintura(Papel.clara);

/// Todos os ícones de interface do design, sem repetidos. Nomes em português.
abstract final class Icones {
  /// busca (base-pc TR)
  static const busca = DadoIcone(
    nome: 'busca',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M4.5 11A6.5 6.5 0 1 0 17.5 11A6.5 6.5 0 1 0 4.5 11Z', tracado: _atual),
      Forma('M16 16l4 4', tracado: _atual),
    ],
  );

  /// mais (base-pc TR)
  static const mais = DadoIcone(
    nome: 'mais',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M12 5v14M5 12h14', tracado: _atual),
    ],
  );

  /// menos (base-pc TR)
  static const menos = DadoIcone(
    nome: 'menos',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5 12h14', tracado: _atual),
    ],
  );

  /// certo (base-pc TR)
  static const certo = DadoIcone(
    nome: 'certo',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5 12.500l4.500 4.500L19 7.500', tracado: _atual),
    ],
  );

  /// fechar (base-pc TR)
  static const fechar = DadoIcone(
    nome: 'fechar',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M6 6l12 12M18 6 6 18', tracado: _atual),
    ],
  );

  /// esquerda (base-pc TR)
  static const esquerda = DadoIcone(
    nome: 'esquerda',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M14.500 5 7.500 12l7 7', tracado: _atual),
    ],
  );

  /// direita (base-pc TR)
  static const direita = DadoIcone(
    nome: 'direita',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M9.500 5l7 7-7 7', tracado: _atual),
    ],
  );

  /// baixo (base-pc TR)
  static const baixo = DadoIcone(
    nome: 'baixo',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5 9l7 7 7-7', tracado: _atual),
    ],
  );

  /// cima (base-pc TR)
  static const cima = DadoIcone(
    nome: 'cima',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5 15l7-7 7 7', tracado: _atual),
    ],
  );

  /// relógio (base-pc TR)
  static const relogio = DadoIcone(
    nome: 'relógio',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M3.5 12A8.5 8.5 0 1 0 20.5 12A8.5 8.5 0 1 0 3.5 12Z', tracado: _atual),
      Forma('M12 7.500V12l3 2', tracado: _atual),
    ],
  );

  /// calendário (base-pc TR)
  static const calendario = DadoIcone(
    nome: 'calendário',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M7 5.5H17A3 3 0 0 1 20 8.5V17A3 3 0 0 1 17 20H7A3 3 0 0 1 4 17V8.5A3 3 0 0 1 7 5.5Z', tracado: _atual),
      Forma('M4 10h16M8.500 3.500v4M15.500 3.500v4', tracado: _atual),
    ],
  );

  /// sino (base-pc TR)
  static const sino = DadoIcone(
    nome: 'sino',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M6.500 16.500V11a5.500 5.500 0 0 1 11 0v5.500l1.500 1.500H5zM10 20.500h4', tracado: _atual),
    ],
  );

  /// marca (base-pc TR)
  static const marca = DadoIcone(
    nome: 'marca',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M7 4.500h10v15.500l-5-4-5 4z', tracado: _atual),
    ],
  );

  /// olho (base-pc TR)
  static const olho = DadoIcone(
    nome: 'olho',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M2.500 12S6 5.500 12 5.500 21.500 12 21.500 12 18 18.500 12 18.500 2.500 12 2.500 12z', tracado: _atual),
      Forma('M9 12A3 3 0 1 0 15 12A3 3 0 1 0 9 12Z', tracado: _atual),
    ],
  );

  /// voltar (base-pc TR)
  static const voltar = DadoIcone(
    nome: 'voltar',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M9 7 4.500 11.500 9 16M5 11.500h9a5 5 0 0 1 0 10h-2', tracado: _atual),
    ],
  );

  /// grade (base-pc TR)
  static const grade = DadoIcone(
    nome: 'grade',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5.5 4H9.5A1.5 1.5 0 0 1 11 5.5V9.5A1.5 1.5 0 0 1 9.5 11H5.5A1.5 1.5 0 0 1 4 9.5V5.5A1.5 1.5 0 0 1 5.5 4Z', tracado: _atual),
      Forma('M14.5 4H18.5A1.5 1.5 0 0 1 20 5.5V9.5A1.5 1.5 0 0 1 18.5 11H14.5A1.5 1.5 0 0 1 13 9.5V5.5A1.5 1.5 0 0 1 14.5 4Z', tracado: _atual),
      Forma('M5.5 13H9.5A1.5 1.5 0 0 1 11 14.5V18.5A1.5 1.5 0 0 1 9.5 20H5.5A1.5 1.5 0 0 1 4 18.5V14.5A1.5 1.5 0 0 1 5.5 13Z', tracado: _atual),
      Forma('M14.5 13H18.5A1.5 1.5 0 0 1 20 14.5V18.5A1.5 1.5 0 0 1 18.5 20H14.5A1.5 1.5 0 0 1 13 18.5V14.5A1.5 1.5 0 0 1 14.5 13Z', tracado: _atual),
    ],
  );

  /// reticências (base-pc TR)
  static const reticencias = DadoIcone(
    nome: 'reticências',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M6 12h.01M12 12h.01M18 12h.01', tracado: _atual),
    ],
  );

  /// filtro (base-pc TR)
  static const filtro = DadoIcone(
    nome: 'filtro',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M4 7h16M7 12h10M10 17h4', tracado: _atual),
    ],
  );

  /// estrela (base-pc CH)
  static const estrela = DadoIcone(
    nome: 'estrela',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M12 3.200l2.600 5.600 6.100.7-4.500 4.200 1.200 6L12 16.700l-5.400 3 1.200-6L3.300 9.500l6.100-.7z', preenchimento: _atual),
    ],
  );

  /// tocar (base-pc CH)
  static const tocar = DadoIcone(
    nome: 'tocar',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M8 5.500v13l10.500-6.500z', preenchimento: _atual),
    ],
  );

  /// livro (base-pc CH)
  static const livro = DadoIcone(
    nome: 'livro',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M11.400 6.500C9.400 5 6.500 4.500 3 5.400V18.500c3.500-.9 6.400-.4 8.400 1.100z', preenchimento: _clara),
      Forma('M12.600 6.500c2-1.500 4.900-2 8.400-1.100v13.100c-3.500-.9-6.400-.4-8.400 1.100z', preenchimento: _escura),
    ],
  );

  /// mangá (base-pc CH)
  static const manga = DadoIcone(
    nome: 'mangá',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7.7 3H16.3A3.2 3.2 0 0 1 19.5 6.2V17.8A3.2 3.2 0 0 1 16.3 21H7.7A3.2 3.2 0 0 1 4.5 17.8V6.2A3.2 3.2 0 0 1 7.7 3Z', preenchimento: _clara),
      Forma('M4.500 10.400h15v1.700h-15zM11.200 3h1.700v7.500h-1.700zM9 12h1.900l3 9H12z', preenchimento: _escura),
    ],
  );

  /// filme (base-pc CH)
  static const filme = DadoIcone(
    nome: 'filme',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M6 4H18A3 3 0 0 1 21 7V17A3 3 0 0 1 18 20H6A3 3 0 0 1 3 17V7A3 3 0 0 1 6 4Z', preenchimento: _clara),
      Forma('M7 4h2.500v16H7zM14.500 4H17v16h-2.500z', preenchimento: _escura),
    ],
  );

  /// série (base-pc CH)
  static const serie = DadoIcone(
    nome: 'série',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7 4.5H17A4.5 4.5 0 0 1 21.5 9V15A4.5 4.5 0 0 1 17 19.5H7A4.5 4.5 0 0 1 2.5 15V9A4.5 4.5 0 0 1 7 4.5Z', preenchimento: _clara),
      Forma('M10 8.800v6.400l5.600-3.200z', preenchimento: _escura),
    ],
  );

  /// anime (base-pc CH)
  static const anime = DadoIcone(
    nome: 'anime',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M10.500 3.500l2 5.500 5.500 2-5.500 2-2 5.500-2-5.500-5.500-2 5.500-2z', preenchimento: _clara),
      Forma('M17.500 13.500l1 2.800 2.800 1-2.800 1-1 2.800-1-2.800-2.800-1 2.800-1z', preenchimento: _escura),
    ],
  );

  /// ler (base-pc CH)
  static const ler = DadoIcone(
    nome: 'ler',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4.5 5H6.1A1.5 1.5 0 0 1 7.6 6.5V17.5A1.5 1.5 0 0 1 6.1 19H4.5A1.5 1.5 0 0 1 3 17.5V6.5A1.5 1.5 0 0 1 4.5 5Z', preenchimento: _clara),
      Forma('M10.1 3.5H11.7A1.5 1.5 0 0 1 13.2 5V17.5A1.5 1.5 0 0 1 11.7 19H10.1A1.5 1.5 0 0 1 8.6 17.5V5A1.5 1.5 0 0 1 10.1 3.5Z', preenchimento: _escura),
      Forma('M14.400 6.600a1.400 1.400 0 0 1 1-1.700l1.700-.5a1.400 1.400 0 0 1 1.700 1l3 11.300a1.400 1.400 0 0 1-1 1.700l-1.700.5a1.400 1.400 0 0 1-1.700-1z', preenchimento: _clara),
      Forma('M3.35 20H20.65A0.85 0.85 0 0 1 21.5 20.85V20.85A0.85 0.85 0 0 1 20.65 21.7H3.35A0.85 0.85 0 0 1 2.5 20.85V20.85A0.85 0.85 0 0 1 3.35 20Z', preenchimento: _escura),
    ],
  );

  /// ver (base-pc CH)
  static const ver = DadoIcone(
    nome: 'ver',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7.5 3H16.5A1 1 0 0 1 17.5 4V4A1 1 0 0 1 16.5 5H7.5A1 1 0 0 1 6.5 4V4A1 1 0 0 1 7.5 3Z', preenchimento: _clara),
      Forma('M5.5 6H18.5A1 1 0 0 1 19.5 7V7A1 1 0 0 1 18.5 8H5.5A1 1 0 0 1 4.5 7V7A1 1 0 0 1 5.5 6Z', preenchimento: _clara),
      Forma('M5.5 9H18.5A3 3 0 0 1 21.5 12V18A3 3 0 0 1 18.5 21H5.5A3 3 0 0 1 2.5 18V12A3 3 0 0 1 5.5 9Z', preenchimento: _escura),
      Forma('M10.200 12.200v5.600l4.800-2.800z', preenchimento: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// casca 27 (casca)
  static const casca27 = DadoIcone(
    nome: 'casca 27',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M4 10.5 12 4l8 6.5V19a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 19z', tracado: _atual),
      Forma('M9.5 20.5v-6h5v6', tracado: _atual),
    ],
  );

  /// casca 28 (casca)
  static const casca28 = DadoIcone(
    nome: 'casca 28',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z', tracado: _atual),
    ],
  );

  /// Minimizar (casca)
  static const minimizar = DadoIcone(
    nome: 'Minimizar',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma('M6 12h12', tracado: _atual),
    ],
  );

  /// casca 30 (casca)
  static const casca30 = DadoIcone(
    nome: 'casca 30',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma('M8 6H16A2 2 0 0 1 18 8V16A2 2 0 0 1 16 18H8A2 2 0 0 1 6 16V8A2 2 0 0 1 8 6Z', tracado: _atual),
    ],
  );

  /// casca 31 (casca)
  static const casca31 = DadoIcone(
    nome: 'casca 31',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma('M7 9H13A2 2 0 0 1 15 11V17A2 2 0 0 1 13 19H7A2 2 0 0 1 5 17V11A2 2 0 0 1 7 9Z', tracado: _atual),
      Forma('M9 9V7a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2h-2', tracado: _atual),
    ],
  );

  /// Fechar 2 (casca)
  static const fechar2 = DadoIcone(
    nome: 'Fechar 2',
    largura: 24,
    altura: 24,
    espessura: 1.6,
    formas: [
      Forma('M6.5 6.5l11 11M17.5 6.5l-11 11', tracado: _atual),
    ],
  );

  /// Pasta (casca)
  static const pasta = DadoIcone(
    nome: 'Pasta',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M3 6a2 2 0 0 1 2-2h4.500l2 2.500H19a2 2 0 0 1 2 2V12H3z', preenchimento: _escura),
      Forma('M5.8 9.5H18.2A2.8 2.8 0 0 1 21 12.3V17.2A2.8 2.8 0 0 1 18.2 20H5.8A2.8 2.8 0 0 1 3 17.2V12.3A2.8 2.8 0 0 1 5.8 9.5Z', preenchimento: _clara),
    ],
  );

  /// Arquivo (casca)
  static const arquivo = DadoIcone(
    nome: 'Arquivo',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7 2.500h7l5.500 5.500v11a2.500 2.500 0 0 1-2.500 2.500H7A2.500 2.500 0 0 1 4.500 19V5A2.500 2.500 0 0 1 7 2.500z', preenchimento: _clara),
      Forma('M14 2.500 19.500 8H16a2 2 0 0 1-2-2z', preenchimento: _escura),
      Forma('M8.9 12H15.1A0.9 0.9 0 0 1 16 12.9V12.9A0.9 0.9 0 0 1 15.1 13.8H8.9A0.9 0.9 0 0 1 8 12.9V12.9A0.9 0.9 0 0 1 8.9 12Z', preenchimento: _escura),
      Forma('M8.9 16H12.6A0.9 0.9 0 0 1 13.5 16.9V16.9A0.9 0.9 0 0 1 12.6 17.8H8.9A0.9 0.9 0 0 1 8 16.9V16.9A0.9 0.9 0 0 1 8.9 16Z', preenchimento: _escura),
    ],
  );

  /// Nota (casca)
  static const nota = DadoIcone(
    nome: 'Nota',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M6.7 3H14.3A3.2 3.2 0 0 1 17.5 6.2V17.8A3.2 3.2 0 0 1 14.3 21H6.7A3.2 3.2 0 0 1 3.5 17.8V6.2A3.2 3.2 0 0 1 6.7 3Z', preenchimento: _clara),
      Forma('M18 6.400a1.800 1.800 0 0 1 2.600 2.600l-7.700 7.700-3.600 1 1-3.600z', preenchimento: _escura),
    ],
  );

  /// Nota rápida (casca)
  static const notaRapida = DadoIcone(
    nome: 'Nota rápida',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4 6.500A3.500 3.500 0 0 1 7.500 3h9A3.500 3.500 0 0 1 20 6.500V14h-3.500a2.500 2.500 0 0 0-2.500 2.500V21H7.500A3.500 3.500 0 0 1 4 17.500z', preenchimento: _clara),
      Forma('M20 14.500 14.500 21v-4.200a2.300 2.300 0 0 1 2.300-2.300z', preenchimento: _escura),
    ],
  );

  /// Caderno (casca)
  static const caderno = DadoIcone(
    nome: 'Caderno',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7.5 3H17A3 3 0 0 1 20 6V18A3 3 0 0 1 17 21H7.5A3 3 0 0 1 4.5 18V6A3 3 0 0 1 7.5 3Z', preenchimento: _clara),
      Forma('M4.500 6a3 3 0 0 1 3-3H9v18H7.500a3 3 0 0 1-3-3zM16 3h1.700v18H16z', preenchimento: _escura),
    ],
  );

  /// Evento (casca)
  static const evento = DadoIcone(
    nome: 'Evento',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7.5 4.5H16.5A4 4 0 0 1 20.5 8.5V16.5A4 4 0 0 1 16.5 20.5H7.5A4 4 0 0 1 3.5 16.5V8.5A4 4 0 0 1 7.5 4.5Z', preenchimento: _clara),
      Forma('M7.500 4.500h9a4 4 0 0 1 4 4V10h-17V8.500a4 4 0 0 1 4-4z', preenchimento: _escura),
      Forma('M8.2 2.6H8.2A1 1 0 0 1 9.2 3.6V5.6A1 1 0 0 1 8.2 6.6H8.2A1 1 0 0 1 7.2 5.6V3.6A1 1 0 0 1 8.2 2.6Z', preenchimento: _escura),
      Forma('M15.8 2.6H15.8A1 1 0 0 1 16.8 3.6V5.6A1 1 0 0 1 15.8 6.6H15.8A1 1 0 0 1 14.8 5.6V3.6A1 1 0 0 1 15.8 2.6Z', preenchimento: _escura),
      Forma('M14 13H15.6A1.4 1.4 0 0 1 17 14.4V15.8A1.4 1.4 0 0 1 15.6 17.2H14A1.4 1.4 0 0 1 12.6 15.8V14.4A1.4 1.4 0 0 1 14 13Z', preenchimento: _escura),
    ],
  );

  /// Viagem (casca)
  static const viagem = DadoIcone(
    nome: 'Viagem',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4 15.500A2.500 2.500 0 0 0 6.500 18h11a2.500 2.500 0 0 0 2.500-2.500v-1.400a2.100 2.100 0 0 1 0-4.200V8.500A2.500 2.500 0 0 0 17.500 6h-11A2.500 2.500 0 0 0 4 8.500v1.400a2.100 2.100 0 0 1 0 4.200z', preenchimento: _clara),
      Forma('M7.500 12.300 16.500 8.300 14 16l-2-3z', preenchimento: _escura),
    ],
  );

  /// Lembrete (casca)
  static const lembrete = DadoIcone(
    nome: 'Lembrete',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4 6.500A2.500 2.500 0 0 1 6.500 4h11A2.500 2.500 0 0 1 20 6.500V14h-3.500a2.500 2.500 0 0 0-2.500 2.500V20H6.500A2.500 2.500 0 0 1 4 17.500z', preenchimento: _clara),
      Forma('M7.200 8.200h9.600v1.800H7.200zM7.200 11.900h5.600v1.800H7.200z', preenchimento: _escura),
    ],
  );

  /// Decoração (casca)
  static const decoracao = DadoIcone(
    nome: 'Decoração',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7.200 13h9.600l-1.200 6.700a1.600 1.600 0 0 1-1.600 1.300h-4a1.600 1.600 0 0 1-1.600-1.300z', preenchimento: _escura),
      Forma('M11.300 13V8.200C8 8.700 5.300 7 5 3.400c3.600-.3 6 1.100 7 3.700 1-2 3.200-3 6.600-2.600.1 3.300-2 5-5.600 4.800V13z', preenchimento: _clara),
    ],
  );

  /// Recortar (casca)
  static const recortar = DadoIcone(
    nome: 'Recortar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M3.5 6.5A2.5 2.5 0 1 0 8.5 6.5A2.5 2.5 0 1 0 3.5 6.5Z', tracado: _atual),
      Forma('M3.5 17.5A2.5 2.5 0 1 0 8.5 17.5A2.5 2.5 0 1 0 3.5 17.5Z', tracado: _atual),
      Forma('M8.200 8 20 17M8.200 16 20 7', tracado: _atual),
    ],
  );

  /// Copiar (casca)
  static const copiar = DadoIcone(
    nome: 'Copiar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M11 9H18A2 2 0 0 1 20 11V18A2 2 0 0 1 18 20H11A2 2 0 0 1 9 18V11A2 2 0 0 1 11 9Z', tracado: _atual),
      Forma('M5 15V6a2 2 0 0 1 2-2h8', tracado: _atual),
    ],
  );

  /// Colar (casca)
  static const colar = DadoIcone(
    nome: 'Colar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M9 5H7a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-2', tracado: _atual),
      Forma('M10 3.5H14A1 1 0 0 1 15 4.5V6A1 1 0 0 1 14 7H10A1 1 0 0 1 9 6V4.5A1 1 0 0 1 10 3.5Z', tracado: _atual),
    ],
  );

  /// Renomear (casca)
  static const renomear = DadoIcone(
    nome: 'Renomear',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M4 8h9M4 16h9M4 8v8M17 4v16M15 4h4M15 20h4M20 8v8h-1', tracado: _atual),
    ],
  );

  /// Excluir (casca)
  static const excluir = DadoIcone(
    nome: 'Excluir',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M4 7h16M9 7V4.500h6V7M6.500 7l1 13h9l1-13M10 11v5M14 11v5', tracado: Pintura.fixa(0xffA5261E)),
    ],
  );

  /// Classificar (casca)
  static const classificar = DadoIcone(
    nome: 'Classificar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M8 5v14M4.500 15.500 8 19l3.500-3.500M16 19V5M12.500 8.500 16 5l3.500 3.500', tracado: _atual),
    ],
  );

  /// Filtrar (casca)
  static const filtrar = DadoIcone(
    nome: 'Filtrar',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M4 6h16M7 12h10M10 18h4', tracado: _atual),
    ],
  );

  /// Galeria (casca)
  static const galeria = DadoIcone(
    nome: 'Galeria',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M5 4H6.5A1.5 1.5 0 0 1 8 5.5V11.5A1.5 1.5 0 0 1 6.5 13H5A1.5 1.5 0 0 1 3.5 11.5V5.5A1.5 1.5 0 0 1 5 4Z', tracado: _atual),
      Forma('M5 16H6.5A1.5 1.5 0 0 1 8 17.5V18.5A1.5 1.5 0 0 1 6.5 20H5A1.5 1.5 0 0 1 3.5 18.5V17.5A1.5 1.5 0 0 1 5 16Z', tracado: _atual),
      Forma('M12.5 4H19A1.5 1.5 0 0 1 20.5 5.5V7.5A1.5 1.5 0 0 1 19 9H12.5A1.5 1.5 0 0 1 11 7.5V5.5A1.5 1.5 0 0 1 12.5 4Z', tracado: _atual),
      Forma('M12.5 12H19A1.5 1.5 0 0 1 20.5 13.5V18.5A1.5 1.5 0 0 1 19 20H12.5A1.5 1.5 0 0 1 11 18.5V13.5A1.5 1.5 0 0 1 12.5 12Z', tracado: _atual),
    ],
  );

  /// casca 50 (casca)
  static const casca50 = DadoIcone(
    nome: 'casca 50',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01', tracado: _atual),
    ],
  );

  /// Propriedades (casca)
  static const propriedades = DadoIcone(
    nome: 'Propriedades',
    largura: 24,
    altura: 24,
    espessura: 1.7,
    formas: [
      Forma('M6 4.5H18A3 3 0 0 1 21 7.5V16.5A3 3 0 0 1 18 19.5H6A3 3 0 0 1 3 16.5V7.5A3 3 0 0 1 6 4.5Z', tracado: _atual),
      Forma('M14.500 4.500v15', tracado: _atual),
    ],
  );

  /// casca 52 (casca)
  static const casca52 = DadoIcone(
    nome: 'casca 52',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M3 6a2 2 0 0 1 2-2h4.500l2 2.500H19a2 2 0 0 1 2 2V12H3z', preenchimento: Pintura.fixa(0xff2F63C6)),
      Forma('M5.8 9.5H18.2A2.8 2.8 0 0 1 21 12.3V17.2A2.8 2.8 0 0 1 18.2 20H5.8A2.8 2.8 0 0 1 3 17.2V12.3A2.8 2.8 0 0 1 5.8 9.5Z', preenchimento: Pintura.fixa(0xff8FB7F3)),
    ],
  );

  /// casca 53 (casca)
  static const casca53 = DadoIcone(
    nome: 'casca 53',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M6.7 3H14.3A3.2 3.2 0 0 1 17.5 6.2V17.8A3.2 3.2 0 0 1 14.3 21H6.7A3.2 3.2 0 0 1 3.5 17.8V6.2A3.2 3.2 0 0 1 6.7 3Z', preenchimento: Pintura.fixa(0xffBBA6EC)),
      Forma('M18 6.400a1.800 1.800 0 0 1 2.600 2.600l-7.700 7.700-3.600 1 1-3.600z', preenchimento: Pintura.fixa(0xff6446B8)),
    ],
  );

  /// casca 54 (casca)
  static const casca54 = DadoIcone(
    nome: 'casca 54',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7 4.5H17A4.5 4.5 0 0 1 21.5 9V15A4.5 4.5 0 0 1 17 19.5H7A4.5 4.5 0 0 1 2.5 15V9A4.5 4.5 0 0 1 7 4.5Z', preenchimento: Pintura.fixa(0xffF5A3C1)),
      Forma('M10 8.800v6.400l5.600-3.200z', preenchimento: Pintura.fixa(0xffC2356D)),
    ],
  );

  /// casca 55 (casca)
  static const casca55 = DadoIcone(
    nome: 'casca 55',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M6 11v5.200c3 2.600 9 2.600 12 0V11l-6 3z', preenchimento: _clara),
      Forma('M2 9.300 12 5l10 4.300-10 4.700z', preenchimento: _escura),
    ],
  );

  /// casca 56 (casca)
  static const casca56 = DadoIcone(
    nome: 'casca 56',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M7 4H17A4 4 0 0 1 21 8V16A4 4 0 0 1 17 20H7A4 4 0 0 1 3 16V8A4 4 0 0 1 7 4Z', preenchimento: _clara),
      Forma('M13.6 9A1.9 1.9 0 1 0 17.4 9A1.9 1.9 0 1 0 13.6 9Z', preenchimento: _escura),
      Forma('M3.200 17 8.500 11l4 4.500 2.500-2.500 5.700 4.800A4 4 0 0 1 17 20H7a4 4 0 0 1-3.800-3z', preenchimento: _escura),
    ],
  );

  /// casca 57 (casca)
  static const casca57 = DadoIcone(
    nome: 'casca 57',
    largura: 184,
    altura: 120,
    espessura: 1,
    formas: [
      Forma('M0 14Q0 0 14 0H72C88 0 90 20 108 20H170Q184 20 184 34V106Q184 120 170 120H14Q0 120 0 106Z', tracado: Pintura.fixa(0x33788094), arredondado: false, juncaoArredondada: false),
    ],
  );

  /// casca 58 (casca)
  static const casca58 = DadoIcone(
    nome: 'casca 58',
    largura: 16,
    altura: 8,
    espessura: 1.5,
    formas: [
      Forma('M2 2.500V5.500H14V2.500', tracado: _atual),
    ],
  );

  /// casca 59 (casca)
  static const casca59 = DadoIcone(
    nome: 'casca 59',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M2.500 12S6 5.500 12 5.500 21.500 12 21.500 12 18 18.500 12 18.500 2.500 12 2.500 12Z', tracado: _atual),
      Forma('M9 12A3 3 0 1 0 15 12A3 3 0 1 0 9 12Z', tracado: _atual),
    ],
  );

  /// casca 60 (casca)
  static const casca60 = DadoIcone(
    nome: 'casca 60',
    largura: 10,
    altura: 10,
    espessura: 1.7,
    formas: [
      Forma('M2 2l6 6M8 2 2 8', preenchimento: Pintura.fixa(0xff000000), tracado: _atual, juncaoArredondada: false),
    ],
  );

  /// casca 61 (casca)
  static const casca61 = DadoIcone(
    nome: 'casca 61',
    largura: 24,
    altura: 24,
    espessura: 2.4,
    formas: [
      Forma('M9 6v12M15 6v12', tracado: _atual),
    ],
  );

  /// casca 62 (casca)
  static const casca62 = DadoIcone(
    nome: 'casca 62',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M8 5.500v13l11-6.500z', preenchimento: _atual),
    ],
  );

  /// Abrir em tela cheia (casca)
  static const abrirEmTelaCheia = DadoIcone(
    nome: 'Abrir em tela cheia',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9 4H5v4M15 4h4v4M9 20H5v-4M15 20h4v-4', tracado: _atual),
    ],
  );

  /// casca 64 (casca)
  static const casca64 = DadoIcone(
    nome: 'casca 64',
    largura: 44,
    altura: 44,
    espessura: 1,
    formas: [
      Forma('M5 22A17 17 0 1 0 39 22A17 17 0 1 0 5 22Z', tracado: Pintura.fixa(0xffD6D9E3), espessura: 4, arredondado: false, juncaoArredondada: false),
      Forma('M22 5a17 17 0 0 1 17 17', tracado: _atual, espessura: 4, juncaoArredondada: false),
    ],
  );

  /// Afastar (casca)
  static const afastar = DadoIcone(
    nome: 'Afastar',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4.5 11A6.5 6.5 0 1 0 17.5 11A6.5 6.5 0 1 0 4.5 11Z', tracado: Pintura.fixa(0xffFFFFFF)),
      Forma('M20 20l-4.200-4.200M8 11h6', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// Aproximar (casca)
  static const aproximar = DadoIcone(
    nome: 'Aproximar',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4.5 11A6.5 6.5 0 1 0 17.5 11A6.5 6.5 0 1 0 4.5 11Z', tracado: Pintura.fixa(0xffFFFFFF)),
      Forma('M20 20l-4.200-4.200M11 8v6M8 11h6', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// Ajustar à tela (casca)
  static const ajustarATela = DadoIcone(
    nome: 'Ajustar à tela',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 12h14M9 8l-4 4 4 4M15 8l4 4-4 4', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// Baixar (casca)
  static const baixar = DadoIcone(
    nome: 'Baixar',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M12 4v11M7.500 11 12 15.500 16.500 11M5 20h14', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// Sair da tela cheia (casca)
  static const sairDaTelaCheia = DadoIcone(
    nome: 'Sair da tela cheia',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 6l12 12M18 6 6 18', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// casca 70 (casca)
  static const casca70 = DadoIcone(
    nome: 'casca 70',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M8 5.500v13l11-6.500z', preenchimento: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// casca 71 (casca)
  static const casca71 = DadoIcone(
    nome: 'casca 71',
    largura: 44,
    altura: 44,
    espessura: 1,
    formas: [
      Forma('M5 22A17 17 0 1 0 39 22A17 17 0 1 0 5 22Z', tracado: Pintura.fixa(0x40FFFFFF), espessura: 4, arredondado: false, juncaoArredondada: false),
      Forma('M22 5a17 17 0 0 1 17 17', tracado: Pintura.fixa(0xffFFFFFF), espessura: 4, juncaoArredondada: false),
    ],
  );

  /// Anterior (casca)
  static const anterior = DadoIcone(
    nome: 'Anterior',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M14.500 5 7.500 12l7 7', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// Próximo (casca)
  static const proximo = DadoIcone(
    nome: 'Próximo',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9.500 5l7 7-7 7', tracado: Pintura.fixa(0xffFFFFFF)),
    ],
  );

  /// lixo (base-pc.html)
  static const lixo = DadoIcone(
    nome: 'lixo',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M5 7h14M10 7V4.500h4V7M7 7l.8 12.500h8.400L17 7M10.500 11v5M13.500 11v5', tracado: _atual),
    ],
  );

  /// calendárioMês (base-pc.html)
  static const calendarioMes = DadoIcone(
    nome: 'calendárioMês',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M7 5.5H17A3 3 0 0 1 20 8.5V17A3 3 0 0 1 17 20H7A3 3 0 0 1 4 17V8.5A3 3 0 0 1 7 5.5Z', tracado: _atual),
      Forma('M4 10h16M8.500 3.500v4M15.500 3.500v4M12 12.500v5M9.500 15h5', tracado: _atual),
    ],
  );

  /// casa (base-pc.html)
  static const casa = DadoIcone(
    nome: 'casa',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M4 10.5 12 4l8 6.5V19a1.5 1.5 0 0 1-1.500 1.500h-13A1.500 1.500 0 0 1 4 19z', tracado: _atual),
      Forma('M9.500 20.500v-6h5v6', tracado: _atual),
    ],
  );

  /// trêsPontos (base-pc.html)
  static const tresPontos = DadoIcone(
    nome: 'trêsPontos',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4.3 12A1.7 1.7 0 1 0 7.7 12A1.7 1.7 0 1 0 4.3 12Z', preenchimento: _atual),
      Forma('M10.3 12A1.7 1.7 0 1 0 13.7 12A1.7 1.7 0 1 0 10.3 12Z', preenchimento: _atual),
      Forma('M16.3 12A1.7 1.7 0 1 0 19.7 12A1.7 1.7 0 1 0 16.3 12Z', preenchimento: _atual),
    ],
  );

  /// tudo (base-pc.html)
  static const tudo = DadoIcone(
    nome: 'tudo',
    largura: 24,
    altura: 24,
    espessura: 1.8,
    formas: [
      Forma('M6.7 3H14.3A3.2 3.2 0 0 1 17.5 6.2V17.8A3.2 3.2 0 0 1 14.3 21H6.7A3.2 3.2 0 0 1 3.5 17.8V6.2A3.2 3.2 0 0 1 6.7 3Z', preenchimento: _clara, tracado: _atual),
      Forma('M18 6.400a1.800 1.800 0 0 1 2.600 2.600l-7.700 7.700-3.600 1 1-3.600z', preenchimento: _escura, tracado: _atual),
    ],
  );

  /// copiar 2 (src/cal/comum/7-campos.js)
  static const copiar2 = DadoIcone(
    nome: 'copiar 2',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M11 8.5H17A2.5 2.5 0 0 1 19.5 11V17A2.5 2.5 0 0 1 17 19.5H11A2.5 2.5 0 0 1 8.5 17V11A2.5 2.5 0 0 1 11 8.5Z', tracado: _atual),
      Forma('M15.500 8.500V7A2.500 2.500 0 0 0 13 4.500H7A2.500 2.500 0 0 0 4.500 7v6A2.500 2.500 0 0 0 7 15.500h1.500', tracado: _atual),
    ],
  );

  /// lixo 2 (src/cal/pc/5-vista.js)
  static const lixo2 = DadoIcone(
    nome: 'lixo 2',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 7h14M9.500 7V4.500h5V7M7 7l.8 12.500h8.400L17 7', tracado: _atual),
    ],
  );

  /// trazerParaHoje (src/cal/comum/8c-atras.js)
  static const trazerParaHoje = DadoIcone(
    nome: 'trazerParaHoje',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 7v4.500A4.500 4.500 0 0 0 8.500 16H20M15.500 11.500 20 16l-4.500 4.500', tracado: _atual),
    ],
  );

  /// concluir (src/cal/comum/8c-atras.js)
  static const concluir = DadoIcone(
    nome: 'concluir',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5.500 12.500l4.300 4.300 8.700-9.300', tracado: _atual),
    ],
  );

  /// avião (src/cal/comum/8a-bilhetes.js)
  static const aviao = DadoIcone(
    nome: 'avião',
    largura: 48,
    altura: 31,
    espessura: null,
    formas: [
      Forma('M5.600 12.200 2.300 3.900C2 3.100 2.500 2.300 3.400 2.300h1.900c.9 0 1.700.4 2.300 1.100l6.300 7.200H31.500c6.700 0 12.300 2.400 14.100 5.600.8 1.600-.8 3.100-4.600 3.100H13.300c-3.600 0-6.300-2.500-7.700-7.100z', preenchimento: _atual),
      Forma('M30.500 15.400 20.800 27.300c-.6.8-1.500 1.200-2.500 1.200h-1.900c-.9 0-1.400-.8-1.200-1.600l3.300-11.500z', preenchimento: _atual),
      Forma('M27.800 10.600 20.900 4.300c-.6-.5-1.300-.8-2.100-.8h-1.200c-.8 0-1.200.7-1 1.400l1.900 5.700z', preenchimento: _atual, opacidade: 0.55),
    ],
  );

  /// seta (src/cal/comum/8a-bilhetes.js)
  static const seta = DadoIcone(
    nome: 'seta',
    largura: 13,
    altura: 10,
    espessura: 1.8,
    formas: [
      Forma('M1 5h11M8.500 1.500 12 5 8.500 8.500', tracado: _atual),
    ],
  );

  /// sol (src/cal/cel/2-dia.js)
  static const sol = DadoIcone(
    nome: 'sol',
    largura: 26,
    altura: 26,
    espessura: 1,
    formas: [
      Forma('M7.5 13A5.5 5.5 0 1 0 18.5 13A5.5 5.5 0 1 0 7.5 13Z', preenchimento: Pintura.fixa(0xffF3C04B)),
      Forma('M13 2.500v2.500M13 21v2.500M2.500 13H5M21 13h2.500M5.600 5.600l1.700 1.700M18.700 18.700l1.700 1.700M5.600 20.400l1.700-1.700M18.700 7.300l1.700-1.700', tracado: Pintura.fixa(0xffF3C04B), espessura: 2, juncaoArredondada: false),
    ],
  );

  /// tipo evento (cal tipo)
  static const tipoEvento = DadoIcone(
    nome: 'tipo evento',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M7.5 5.5H16.5A3.5 3.5 0 0 1 20 9V16.5A3.5 3.5 0 0 1 16.5 20H7.5A3.5 3.5 0 0 1 4 16.5V9A3.5 3.5 0 0 1 7.5 5.5Z', tracado: _atual),
      Forma('M4 10h16M8.500 3.500v4M15.500 3.500v4', tracado: _atual),
    ],
  );

  /// tipo reuniao (cal tipo)
  static const tipoReuniao = DadoIcone(
    nome: 'tipo reuniao',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 6.5H12.5A3 3 0 0 1 15.5 9.5V14.5A3 3 0 0 1 12.5 17.5H6A3 3 0 0 1 3 14.5V9.5A3 3 0 0 1 6 6.5Z', tracado: _atual),
      Forma('M15.500 11l5-3v8l-5-3', tracado: _atual),
    ],
  );

  /// tipo viagem (cal tipo)
  static const tipoViagem = DadoIcone(
    nome: 'tipo viagem',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M3.500 12.500 20.500 4.500 15.500 20l-3.800-6.200z', tracado: _atual),
      Forma('M11.700 13.800 20.500 4.500', tracado: _atual),
    ],
  );

  /// tipo filme (cal tipo)
  static const tipoFilme = DadoIcone(
    nome: 'tipo filme',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 8.500A2.500 2.500 0 0 1 6.500 6h11A2.500 2.500 0 0 1 20 8.500v1.700a1.900 1.900 0 0 0 0 3.600v1.700a2.500 2.500 0 0 1-2.500 2.500h-11A2.500 2.500 0 0 1 4 15.500v-1.700a1.900 1.900 0 0 0 0-3.600z', tracado: _atual),
      Forma('M14.500 6v12', tracado: _atual, tracejado: [1.5, 2.5]),
    ],
  );

  /// tipo show (cal tipo)
  static const tipoShow = DadoIcone(
    nome: 'tipo show',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9 17.500V6l10-2v11.500', tracado: _atual),
      Forma('M4 17.5A2.5 2.5 0 1 0 9 17.5A2.5 2.5 0 1 0 4 17.5Z', tracado: _atual),
      Forma('M14 15.5A2.5 2.5 0 1 0 19 15.5A2.5 2.5 0 1 0 14 15.5Z', tracado: _atual),
    ],
  );

  /// tipo aniversario (cal tipo)
  static const tipoAniversario = DadoIcone(
    nome: 'tipo aniversario',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 20v-6.500A2.500 2.500 0 0 1 7.500 11h9a2.500 2.500 0 0 1 2.500 2.500V20M3.500 20h17M5 15.500c1.500 1.300 2.900 1.300 4.500 0 1.600 1.300 3.400 1.300 5 0 1.600 1.300 3 1.300 4.500 0M12 11V8.500', tracado: _atual),
      Forma('M12 6.200c1-.9 1-1.900 0-3-1 1.100-1 2.100 0 3z', preenchimento: _atual, tracado: _atual),
    ],
  );

  /// tipo restaurante (cal tipo)
  static const tipoRestaurante = DadoIcone(
    nome: 'tipo restaurante',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M7 3.500V9a2.500 2.500 0 0 0 5 0V3.500M9.500 11.500v9M9.500 3.500V8M16.500 20.500v-7H14V8c0-2.500 1-4 2.500-4.500z', tracado: _atual),
    ],
  );

  /// tipo treino (cal tipo)
  static const tipoTreino = DadoIcone(
    nome: 'tipo treino',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M3 12h3l2.500-6 4 12 3-8 1.500 2h4', tracado: _atual),
    ],
  );

  /// tipo conta (cal tipo)
  static const tipoConta = DadoIcone(
    nome: 'tipo conta',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 3.500h12v17l-3-1.800-3 1.800-3-1.800-3 1.800z', tracado: _atual),
      Forma('M9.500 8.500h5M9.500 12.500h5', tracado: _atual),
    ],
  );

  /// tipo prazo (cal tipo)
  static const tipoPrazo = DadoIcone(
    nome: 'tipo prazo',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 20.500v-16M6 5h10.500l-2 3.500 2 3.500H6', tracado: _atual),
    ],
  );

  /// tipo encomenda (cal tipo)
  static const tipoEncomenda = DadoIcone(
    nome: 'tipo encomenda',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 8l8-4 8 4v8.500l-8 4-8-4z', tracado: _atual),
      Forma('M4 8l8 4 8-4M12 12v8.500M8 6l8 4', tracado: _atual),
    ],
  );

  /// tipo consulta (cal tipo)
  static const tipoConsulta = DadoIcone(
    nome: 'tipo consulta',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 3.500v5a4 4 0 0 0 8 0v-5M10 12.500V15a4.500 4.500 0 0 0 9 0v-1.500', tracado: _atual),
      Forma('M17 11.5A2 2 0 1 0 21 11.5A2 2 0 1 0 17 11.5Z', tracado: _atual),
    ],
  );

  /// tipo lembrete (cal tipo)
  static const tipoLembrete = DadoIcone(
    nome: 'tipo lembrete',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 7.500A3.500 3.500 0 0 1 7.500 4h9A3.500 3.500 0 0 1 20 7.500V14l-6 6H7.500A3.500 3.500 0 0 1 4 16.500z', tracado: _atual),
      Forma('M20 14h-3.500a2.500 2.500 0 0 0-2.500 2.500V20', tracado: _atual),
    ],
  );

  /// tipo compras (cal tipo)
  static const tipoCompras = DadoIcone(
    nome: 'tipo compras',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 5h2l2 10.500h9.500L19.500 8H7', tracado: _atual),
      Forma('M8.2 19A1.3 1.3 0 1 0 10.8 19A1.3 1.3 0 1 0 8.2 19Z', tracado: _atual),
      Forma('M15.2 19A1.3 1.3 0 1 0 17.8 19A1.3 1.3 0 1 0 15.2 19Z', tracado: _atual),
    ],
  );

  /// tipo lancamento (cal tipo)
  static const tipoLancamento = DadoIcone(
    nome: 'tipo lancamento',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M7 5H17A4 4 0 0 1 21 9V15A4 4 0 0 1 17 19H7A4 4 0 0 1 3 15V9A4 4 0 0 1 7 5Z', tracado: _atual),
      Forma('M10 9.200v5.600l4.800-2.800z', tracado: _atual),
    ],
  );

  /// tipo feriado (cal tipo)
  static const tipoFeriado = DadoIcone(
    nome: 'tipo feriado',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M8 12A4 4 0 1 0 16 12A4 4 0 1 0 8 12Z', tracado: _atual),
      Forma('M12 3.500v2M12 18.500v2M3.500 12h2M18.500 12h2M6 6l1.400 1.400M16.600 16.600 18 18M6 18l1.400-1.400M16.600 7.400 18 6', tracado: _atual),
    ],
  );

  /// campo local (cal campo)
  static const campoLocal = DadoIcone(
    nome: 'campo local',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M12 21s-6.500-6-6.500-11a6.500 6.500 0 0 1 13 0c0 5-6.500 11-6.500 11z', tracado: _atual),
      Forma('M9.7 10A2.3 2.3 0 1 0 14.3 10A2.3 2.3 0 1 0 9.7 10Z', tracado: _atual),
    ],
  );

  /// campo pessoas (cal campo)
  static const campoPessoas = DadoIcone(
    nome: 'campo pessoas',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5.7 8.5A3.3 3.3 0 1 0 12.3 8.5A3.3 3.3 0 1 0 5.7 8.5Z', tracado: _atual),
      Forma('M3 19c.6-3.500 2.800-5.300 6-5.300s5.400 1.800 6 5.300M15.500 5.600a3.200 3.200 0 0 1 0 5.900M17.500 14.200c2 .7 3.200 2.300 3.500 4.800', tracado: _atual),
    ],
  );

  /// campo link (cal campo)
  static const campoLink = DadoIcone(
    nome: 'campo link',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M10 14a4 4 0 0 0 5.700 0l3-3A4 4 0 0 0 13 5.300l-1 1M14 10a4 4 0 0 0-5.700 0l-3 3A4 4 0 0 0 11 18.700l1-1', tracado: _atual),
    ],
  );

  /// campo hora (cal campo)
  static const campoHora = DadoIcone(
    nome: 'campo hora',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 12A8 8 0 1 0 20 12A8 8 0 1 0 4 12Z', tracado: _atual),
      Forma('M12 7.500V12l3 2', tracado: _atual),
    ],
  );

  /// campo numero (cal campo)
  static const campoNumero = DadoIcone(
    nome: 'campo numero',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9.500 4.500 8 19.500M16 4.500l-1.500 15M5 9.500h15M4 14.500h15', tracado: _atual),
    ],
  );

  /// campo real (cal campo)
  static const campoReal = DadoIcone(
    nome: 'campo real',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M15.500 8.500c-.6-1.300-1.800-2-3.500-2-2 0-3.500 1-3.500 2.700 0 3.800 7.200 1.800 7.200 5.600 0 1.700-1.600 2.700-3.700 2.700-1.900 0-3.300-.8-3.900-2.300M12 4v2.500M12 17.500V20', tracado: _atual),
    ],
  );

  /// campo texto (cal campo)
  static const campoTexto = DadoIcone(
    nome: 'campo texto',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 6.500h14M5 11.500h14M5 16.500h8', tracado: _atual),
    ],
  );

  /// campo caixa (cal campo)
  static const campoCaixa = DadoIcone(
    nome: 'campo caixa',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M8.5 4.5H15.5A4 4 0 0 1 19.5 8.5V15.5A4 4 0 0 1 15.5 19.5H8.5A4 4 0 0 1 4.5 15.5V8.5A4 4 0 0 1 8.5 4.5Z', tracado: _atual),
      Forma('M8.500 12.200l2.500 2.500 4.500-5', tracado: _atual),
    ],
  );

  /// campo de (cal campo)
  static const campoDe = DadoIcone(
    nome: 'campo de',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9 12A3 3 0 1 0 15 12A3 3 0 1 0 9 12Z', tracado: _atual),
      Forma('M4 12A8 8 0 1 0 20 12A8 8 0 1 0 4 12Z', tracado: _atual),
    ],
  );

  /// campo etapa (cal campo)
  static const campoEtapa = DadoIcone(
    nome: 'campo etapa',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M3.500 6.500h10v9.500h-10zM13.500 10h3.700l3.300 3v3h-7', tracado: _atual),
      Forma('M5.7 17A1.8 1.8 0 1 0 9.3 17A1.8 1.8 0 1 0 5.7 17Z', tracado: _atual),
      Forma('M14.7 17A1.8 1.8 0 1 0 18.3 17A1.8 1.8 0 1 0 14.7 17Z', tracado: _atual),
    ],
  );

  /// campo lugar (cal campo)
  static const campoLugar = DadoIcone(
    nome: 'campo lugar',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M7 4.500v8.500h9.500a2 2 0 0 1 2 2v1.500H7M7 13H5.500v3.500H7M8 16.500v3M17 16.500v3', tracado: _atual),
    ],
  );

  /// campo presente (cal campo)
  static const campoPresente = DadoIcone(
    nome: 'campo presente',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6.5 9H17.5A2.5 2.5 0 0 1 20 11.5V17.5A2.5 2.5 0 0 1 17.5 20H6.5A2.5 2.5 0 0 1 4 17.5V11.5A2.5 2.5 0 0 1 6.5 9Z', tracado: _atual),
      Forma('M12 9v11M4 13.500h16M12 9C9 9 7.500 7.800 7.500 6.300S9 4 10 4.700 12 9 12 9s1-3.600 2-4.300 2.500.1 2.500 1.600S15 9 12 9z', tracado: _atual),
    ],
  );

  /// campo codigo (cal campo)
  static const campoCodigo = DadoIcone(
    nome: 'campo codigo',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 6v12M8.500 6v12M11.500 6v12M15.500 6v12M19 6v12', tracado: _atual),
    ],
  );

  /// agenda baixo (cal agenda)
  static const agendaBaixo = DadoIcone(
    nome: 'agenda baixo',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M6 9.500l6 6 6-6', tracado: _atual),
    ],
  );

  /// agenda dir (cal agenda)
  static const agendaDir = DadoIcone(
    nome: 'agenda dir',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9.500 6l6 6-6 6', tracado: _atual),
    ],
  );

  /// agenda esq (cal agenda)
  static const agendaEsq = DadoIcone(
    nome: 'agenda esq',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M14.500 6l-6 6 6 6', tracado: _atual),
    ],
  );

  /// agenda cresce (cal agenda)
  static const agendaCresce = DadoIcone(
    nome: 'agenda cresce',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M13.500 4.500h6v6M10.500 19.500h-6v-6M19 5l-6.500 6.500M5 19l6.500-6.500', tracado: _atual),
    ],
  );

  /// agenda x (cal agenda)
  static const agendaX = DadoIcone(
    nome: 'agenda x',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M7 7l10 10M17 7 7 17', tracado: _atual),
    ],
  );

  /// agenda nome (cal agenda)
  static const agendaNome = DadoIcone(
    nome: 'agenda nome',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 7V5.500h14V7M12 5.500v13M9.500 18.500h5', tracado: _atual),
    ],
  );

  /// agenda cor (cal agenda)
  static const agendaCor = DadoIcone(
    nome: 'agenda cor',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M12 4c3 3.700 5.500 6.300 5.500 9.500a5.500 5.500 0 0 1-11 0C6.500 10.300 9 7.700 12 4z', tracado: _atual),
    ],
  );

  /// agenda cal (cal agenda)
  static const agendaCal = DadoIcone(
    nome: 'agenda cal',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M9 4H15A5 5 0 0 1 20 9V15A5 5 0 0 1 15 20H9A5 5 0 0 1 4 15V9A5 5 0 0 1 9 4Z', tracado: _atual),
      Forma('M8.500 12.200l2.500 2.500 4.500-5', tracado: _atual),
    ],
  );

  /// agenda lapis (cal agenda)
  static const agendaLapis = DadoIcone(
    nome: 'agenda lapis',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M5 19l1-4L16 5l3 3L9 18z', tracado: _atual),
    ],
  );

  /// agenda so (cal agenda)
  static const agendaSo = DadoIcone(
    nome: 'agenda so',
    largura: 24,
    altura: 24,
    espessura: 1.9,
    formas: [
      Forma('M4 12A8 8 0 1 0 20 12A8 8 0 1 0 4 12Z', tracado: _atual),
      Forma('M9 12A3 3 0 1 0 15 12A3 3 0 1 0 9 12Z', preenchimento: _atual, tracado: _atual),
    ],
  );

  static const todos = <DadoIcone>[
    busca,
    mais,
    menos,
    certo,
    fechar,
    esquerda,
    direita,
    baixo,
    cima,
    relogio,
    calendario,
    sino,
    marca,
    olho,
    voltar,
    grade,
    reticencias,
    filtro,
    estrela,
    tocar,
    livro,
    manga,
    filme,
    serie,
    anime,
    ler,
    ver,
    casca27,
    casca28,
    minimizar,
    casca30,
    casca31,
    fechar2,
    pasta,
    arquivo,
    nota,
    notaRapida,
    caderno,
    evento,
    viagem,
    lembrete,
    decoracao,
    recortar,
    copiar,
    colar,
    renomear,
    excluir,
    classificar,
    filtrar,
    galeria,
    casca50,
    propriedades,
    casca52,
    casca53,
    casca54,
    casca55,
    casca56,
    casca57,
    casca58,
    casca59,
    casca60,
    casca61,
    casca62,
    abrirEmTelaCheia,
    casca64,
    afastar,
    aproximar,
    ajustarATela,
    baixar,
    sairDaTelaCheia,
    casca70,
    casca71,
    anterior,
    proximo,
    lixo,
    calendarioMes,
    casa,
    tresPontos,
    tudo,
    copiar2,
    lixo2,
    trazerParaHoje,
    concluir,
    aviao,
    seta,
    sol,
    tipoEvento,
    tipoReuniao,
    tipoViagem,
    tipoFilme,
    tipoShow,
    tipoAniversario,
    tipoRestaurante,
    tipoTreino,
    tipoConta,
    tipoPrazo,
    tipoEncomenda,
    tipoConsulta,
    tipoLembrete,
    tipoCompras,
    tipoLancamento,
    tipoFeriado,
    campoLocal,
    campoPessoas,
    campoLink,
    campoHora,
    campoNumero,
    campoReal,
    campoTexto,
    campoCaixa,
    campoDe,
    campoEtapa,
    campoLugar,
    campoPresente,
    campoCodigo,
    agendaBaixo,
    agendaDir,
    agendaEsq,
    agendaCresce,
    agendaX,
    agendaNome,
    agendaCor,
    agendaCal,
    agendaLapis,
    agendaSo,
  ];
}
