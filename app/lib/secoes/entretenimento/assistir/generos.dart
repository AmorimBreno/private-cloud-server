import '../../../comum/icones_dados.dart';

/// Um gênero de Descobrir: o que procura, o nome curto e o ícone.
class Genero {
  const Genero(this.id, this.nome, this.icone, [this.iguais = const []]);
  final String id;
  final String nome;
  final DadoIcone icone;

  /// Gêneros que contam como este.
  final List<String> iguais;

  bool tem(List<String> g) => id.isEmpty || g.contains(id) || iguais.any(g.contains);
}

const _claro = .42;
const _cor = Pintura(Papel.atual);

// dart format off
const generos = [
  Genero('', 'Tudo', DadoIcone(nome: 'Tudo', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M5.7 3.5h3.1a2.2 2.2 0 0 1 2.2 2.2v3.1a2.2 2.2 0 0 1 -2.2 2.2h-3.1a2.2 2.2 0 0 1 -2.2 -2.2v-3.1a2.2 2.2 0 0 1 2.2 -2.2z', preenchimento: _cor, opacidade: _claro),
      Forma('M15.2 13h3.1a2.2 2.2 0 0 1 2.2 2.2v3.1a2.2 2.2 0 0 1 -2.2 2.2h-3.1a2.2 2.2 0 0 1 -2.2 -2.2v-3.1a2.2 2.2 0 0 1 2.2 -2.2z', preenchimento: _cor, opacidade: _claro),
      Forma('M15.2 3.5h3.1a2.2 2.2 0 0 1 2.2 2.2v3.1a2.2 2.2 0 0 1 -2.2 2.2h-3.1a2.2 2.2 0 0 1 -2.2 -2.2v-3.1a2.2 2.2 0 0 1 2.2 -2.2z', preenchimento: _cor),
      Forma('M5.7 13h3.1a2.2 2.2 0 0 1 2.2 2.2v3.1a2.2 2.2 0 0 1 -2.2 2.2h-3.1a2.2 2.2 0 0 1 -2.2 -2.2v-3.1a2.2 2.2 0 0 1 2.2 -2.2z', preenchimento: _cor),
  ])),
  Genero('Ação', 'Ação', DadoIcone(nome: 'Ação', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M2.5 12a9.5 9.5 0 1 0 19 0a9.5 9.5 0 1 0 -19 0z', preenchimento: _cor, opacidade: _claro),
      Forma('M13.700 3.800 6.800 13.300h4.300l-1 7 7-9.600h-4.400z', preenchimento: _cor),
  ])),
  Genero('Aventura', 'Aventura', DadoIcone(nome: 'Aventura', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M2.5 12a9.5 9.5 0 1 0 19 0a9.5 9.5 0 1 0 -19 0z', preenchimento: _cor, opacidade: _claro),
      Forma('m16.800 7.200-3 6.600-6.600 3 3-6.600z', preenchimento: _cor),
  ]), ['Faroeste']),
  Genero('Comédia', 'Comédia', DadoIcone(nome: 'Comédia', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M4 4.500q8 3 16 0v7.500a8 8 0 0 1-16 0z', preenchimento: _cor, opacidade: _claro),
      Forma('M7 13h10a5 5 0 0 1-10 0zM6.800 10.500q1.700-2.400 3.500 0l-1 .5q-.8-1-1.600 0zM13.700 10.500q1.700-2.400 3.500 0l-1 .5q-.8-1-1.600 0z', preenchimento: _cor),
  ])),
  Genero('Drama', 'Drama', DadoIcone(nome: 'Drama', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M4 4.500q8 3 16 0v7.500a8 8 0 0 1-16 0z', preenchimento: _cor, opacidade: _claro),
      Forma('M8 17a4.200 4.200 0 0 1 8 0q-4-1.800-8 0zM7 9.300l3.400 1.200-.3 1.200L6.800 11zM17 9.300l-3.400 1.200.3 1.200 3.300-.7z', preenchimento: _cor),
  ]), ['Cotidiano']),
  Genero('Romance', 'Romance', DadoIcone(nome: 'Romance', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M10.500 20C5 15.800 2.500 13 2.500 9.600a4.300 4.300 0 0 1 8-2.200 4.300 4.300 0 0 1 8 2.200c0 3.400-2.500 6.200-8 10.400z', preenchimento: _cor, opacidade: _claro),
      Forma('M17.200 21c-3-2.300-4.500-3.900-4.500-5.800a2.400 2.400 0 0 1 4.500-1.200 2.400 2.400 0 0 1 4.500 1.200c0 1.900-1.500 3.500-4.500 5.800z', preenchimento: _cor),
  ])),
  Genero('Suspense', 'Suspense', DadoIcone(nome: 'Suspense', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M1.800 12S5.600 5 12 5s10.200 7 10.200 7S18.400 19 12 19 1.800 12 1.800 12z', preenchimento: _cor, opacidade: _claro),
      Forma('M7.8 12a4.2 4.2 0 1 0 8.4 0a4.2 4.2 0 1 0 -8.4 0z', preenchimento: _cor),
  ]), ['Mistério', 'Policial', 'Crime']),
  Genero('Terror', 'Terror', DadoIcone(nome: 'Terror', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M4.500 20.500V11a7.500 7.500 0 0 1 15 0v9.500l-2.500-2-2.500 2-2.500-2-2.500 2-2.500-2z', preenchimento: _cor, opacidade: _claro),
      Forma('M7.8 10.5a1.5 2 0 1 0 3 0a1.5 2 0 1 0 -3 0z', preenchimento: _cor),
      Forma('M13.2 10.5a1.5 2 0 1 0 3 0a1.5 2 0 1 0 -3 0z', preenchimento: _cor),
      Forma('M10.6 14.8a1.4 1.8 0 1 0 2.8 0a1.4 1.8 0 1 0 -2.8 0z', preenchimento: _cor),
  ])),
  Genero('Ficção científica', 'Ficção', DadoIcone(nome: 'Ficção', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M5.2 12a6.8 6.8 0 1 0 13.6 0a6.8 6.8 0 1 0 -13.6 0z', preenchimento: _cor, opacidade: _claro),
      Forma('M3.300 16.700c-1.300-1-.6-2.900 1.500-5.100l.8 1.200c-1 1.200-1.400 2-1.200 2.300.6.900 4.800-.4 9.300-3s7.500-5.300 7-6.200c-.2-.4-1.300-.4-3 .1l-.8-1.300c2.900-1 5-1 5.500.1 1 2-2.800 5.600-7.900 8.500s-10 4.700-11.200 3.400z', preenchimento: _cor),
  ]), ['Mecha']),
  Genero('Fantasia', 'Fantasia', DadoIcone(nome: 'Fantasia', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M14.500 20.800A9 9 0 1 1 13 3.200a7.300 7.300 0 0 0 1.500 17.600z', preenchimento: _cor, opacidade: _claro),
      Forma('m17.300 6 1.200 3.100 3.100 1.200-3.100 1.200-1.200 3.100-1.200-3.100-3.100-1.200 3.100-1.200z', preenchimento: _cor),
  ])),
  Genero('Música', 'Música', DadoIcone(nome: 'Música', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M9 5.500 20 3v3.600L9 9.100z', preenchimento: _cor, opacidade: _claro),
      Forma('M9 5.500h1.900v12.300a3.700 3.200 0 1 1-1.900-2.700zM18.100 3.400H20v11.900a3.700 3.200 0 1 1-1.900-2.700z', preenchimento: _cor),
  ])),
  Genero('Documentário', 'Documentário', DadoIcone(nome: 'Documentário', largura: 24, altura: 24, espessura: null, formas: [
      Forma('M5.2 6h7.6a3.2 3.2 0 0 1 3.2 3.2v6.1a3.2 3.2 0 0 1 -3.2 3.2h-7.6a3.2 3.2 0 0 1 -3.2 -3.2v-6.1a3.2 3.2 0 0 1 3.2 -3.2z', preenchimento: _cor, opacidade: _claro),
      Forma('m17 11 5-3v8.500l-5-3zM9 9.500a2.800 2.800 0 1 1 0 5.600 2.800 2.800 0 0 1 0-5.600z', preenchimento: _cor),
  ])),
];

/// O calendário com um "mais", de "Adicionar ao calendário".
const iconeLembrar = DadoIcone(nome: 'lembrar', largura: 24, altura: 24, espessura: 1.9, formas: [
  Forma('M7 5.500h10a3 3 0 0 1 3 3v8.500a3 3 0 0 1 -3 3h-10a3 3 0 0 1 -3 -3v-8.500a3 3 0 0 1 3 -3z', tracado: _cor),
  Forma('M4 10h16M8.500 3.500v4M15.500 3.500v4M12 12.500v5M9.500 15h5', tracado: _cor),
]);
