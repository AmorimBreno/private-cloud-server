import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/icones.dart';
import 'package:meu_drive/comum/tipo.dart';

/// Seções de mentira com os exemplos do design, para provar a moldura.
class SecaoFalsa extends Secao {
  SecaoFalsa(
    this.id,
    this.nome,
    this.icone, {
    this.alta = true,
    this.novos = const [],
    this.lugarNoNovo = 0,
    this.cor = const Color(0xff9d7fdc),
  });
  @override
  final String id;
  @override
  final String nome;
  @override
  final DadoIcone icone;
  @override
  final bool alta;
  @override
  final int lugarNoNovo;
  final List<(String, DadoIcone)> novos;
  final Color cor;

  final feitos = <String>[];
  int paginas = 0;
  int pinturas = 0;
  bool selecionado = false;
  bool lista = false;
  bool? propriedades = false;
  String ordem = 'Classificar';
  Widget Function(BuildContext)? lado;
  final _busca = Busca('Buscar nesta pasta');

  @override
  Widget pagina(BuildContext context, Aba aba) {
    paginas++;
    return Padding(
      padding: const EdgeInsets.all(40),
      child: CustomPaint(painter: _Conta(this)),
    );
  }

  @override
  void denovo() => feitos.add('denovo');
  @override
  Widget? lateral(BuildContext context) => lado?.call(context);
  @override
  Busca? get busca => alta ? null : _busca;
  @override
  Map<ShortcutActivator, VoidCallback> get atalhos => {
    if (selecionado)
      const SingleActivator(LogicalKeyboardKey.space): _faz('espaço'),
  };

  VoidCallback _faz(String x) =>
      () => feitos.add(x);

  @override
  List<AcaoNovo> get acoesNovo => [
    for (final (n, i) in novos) AcaoNovo(n, i, (_) => feitos.add('novo $n')),
  ];

  @override
  List<List<Comando>> get comandos {
    if (alta) return const [];
    VoidCallback? se(String x) => selecionado ? _faz(x) : null;
    return [
      [
        Comando(
          rotulo: 'Recortar',
          icone: Icones.recortar,
          aoTocar: se('Recortar'),
        ),
        Comando(rotulo: 'Copiar', icone: Icones.copiar, aoTocar: se('Copiar')),
        const Comando(rotulo: 'Colar', icone: Icones.colar),
        Comando(
          rotulo: 'Renomear',
          icone: Icones.renomear,
          aoTocar: se('Renomear'),
        ),
        Comando(
          rotulo: 'Excluir',
          icone: Icones.excluir,
          perigo: true,
          aoTocar: se('Excluir'),
        ),
        Comando(
          rotulo: 'Visualizar (Espaço)',
          texto: 'Visualizar',
          icone: Icones.olho,
          aoTocar: se('Visualizar'),
        ),
      ],
      [
        Comando(
          rotulo: 'Classificar',
          texto: ordem,
          icone: Icones.classificar,
          opcoes: [
            for (final o in const ['Nome (A–Z)', 'Nome (Z–A)'])
              Opcao(o, () {
                ordem = o;
                notifyListeners();
              }, marcada: ordem == o),
          ],
        ),
        Comando(
          rotulo: 'Filtrar',
          icone: Icones.filtrar,
          opcoes: [Opcao('Tudo', _faz('Tudo'), marcada: true)],
        ),
        Comando(
          rotulo: 'Alternar grade e lista',
          texto: '',
          icone: Icones.grade,
          aoTocar: _faz('grade'),
        ),
      ],
    ];
  }

  @override
  List<Comando> get comandosDireita => alta
      ? const []
      : [
          Comando(
            rotulo: 'Propriedades',
            icone: Icones.propriedades,
            aceso: propriedades,
            aoTocar: () {
              propriedades = !propriedades!;
              notifyListeners();
            },
          ),
        ];

  void avisa() => notifyListeners();
}

class _Conta extends CustomPainter {
  _Conta(this.s);
  final SecaoFalsa s;
  @override
  void paint(Canvas canvas, Size size) {
    s.pinturas++;
    canvas.drawRect(Offset.zero & size, Paint()..color = s.cor);
  }

  @override
  bool shouldRepaint(_Conta v) => false;
}

class JanelaFalsa extends ChangeNotifier implements Janela {
  final pedidos = <String>[];
  @override
  bool maximizada = false;
  @override
  void minimiza() => pedidos.add('minimiza');
  @override
  void alterna() {
    maximizada = !maximizada;
    pedidos.add('alterna');
    notifyListeners();
  }

  @override
  void fecha() => pedidos.add('fecha');
  @override
  void arrasta() => pedidos.add('arrasta');
}

const servidorExemplo = EstadoServidor(
  sinal: 100,
  usadoGb: 246,
  totalGb: 512,
  arquivosGb: 135.3,
  anotacoesGb: 7.4,
  entretenimentoGb: 103.3,
  arquivos: 1248,
  anotacoes: 86,
  mangas: 34,
  animes: 12,
  filmes: 28,
  series: 9,
);

class Banca {
  Banca({EstadoServidor servidor = servidorExemplo, this.extras = const [], this.envios})
    : servidor = ValueNotifier(servidor);
  final ValueNotifier<EstadoServidor> servidor;
  final List<Secao> extras;
  final AcessoPainel? envios;
  final janela = JanelaFalsa();

  late final arquivos = SecaoFalsa(
    'arquivos',
    'Arquivos',
    Icones.pasta,
    alta: false,
    novos: const [('Pasta', Icones.pasta), ('Arquivo', Icones.arquivo)],
  )..lado = _lado;
  late final anotacoes = SecaoFalsa(
    'anotacoes',
    'Anotações',
    Icones.nota,
    lugarNoNovo: 1,
    cor: const Color(0xff2cada8),
    novos: const [
      ('Nota', Icones.nota),
      ('Nota rápida', Icones.notaRapida),
      ('Caderno', Icones.caderno),
    ],
  );
  String filtro = 'ler';
  late final SecaoFalsa entretenimento = SecaoFalsa(
    'entretenimento',
    'Entretenimento',
    Icones.serie,
    lugarNoNovo: 3,
    cor: const Color(0xff2cada8),
    novos: const [
      ('Livro', Icones.livro),
      ('Mangá', Icones.manga),
      ('Filme', Icones.filme),
      ('Série', Icones.serie),
      ('Anime', Icones.anime),
      ('Decoração', Icones.decoracao),
    ],
  )..lado = _filtros;
  late final calendario = SecaoFalsa(
    'calendario',
    'Calendário',
    Icones.evento,
    lugarNoNovo: 2,
    cor: const Color(0xff5b97ee),
    novos: const [
      ('Evento', Icones.evento),
      ('Viagem', Icones.viagem),
      ('Lembrete', Icones.lembrete),
    ],
  );
  late final controle = ControleCasca(
    secoes: [arquivos, anotacoes, entretenimento, calendario],
    servidor: servidor,
    extras: extras,
    envios: envios,
  );

  Widget _lado(BuildContext context) {
    AtalhoLateral a(DadoIcone i, String n, [String? d]) => AtalhoLateral(
      icone: i,
      nome: n,
      detalhe: d,
      aoTocar: () => arquivos.feitos.add(n),
    );
    return BlocoLateral(
      child: Column(
        spacing: 2,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TituloLateral('Fixados'),
          AtalhoLateral(
            icone: _capelo,
            nome: 'Faculdade',
            aoTocar: () => controle.vai(const [Passo('f', 'Faculdade')]),
          ),
          a(Icones.arquivo, 'Horários.pdf'),
          a(Icones.anime, 'Frieren', 'ep. 14'),
          const TituloLateral('Recentes'),
          a(Icones.arquivo, 'Relatório TCC.docx'),
          a(Icones.nota, 'Ideias do app'),
          a(_foto, 'Foto da viagem.jpg'),
          a(Icones.livro, 'Berserk', 'pág. 88'),
        ],
      ),
    );
  }

  Widget _filtros(BuildContext context) {
    ItemLista i(String id, String n, DadoIcone ic, [bool sub = true]) =>
        ItemLista(
          id: id,
          nome: n,
          icone: ic,
          sub: sub,
          aoTocar: () {
            filtro = id;
            entretenimento.avisa();
          },
        );
    return ListaLateral(
      ativo: filtro,
      grupos: [
        [
          i('ler', 'Estante', Icones.ler, false),
          i('livro', 'Livros', Icones.livro),
          i('manga', 'Mangás', Icones.manga),
        ],
        [
          i('ver', 'Assistir', Icones.ver, false),
          i('filme', 'Filmes', Icones.filme),
          i('serie', 'Séries', Icones.serie),
          i('anime', 'Animes', Icones.anime),
        ],
      ],
      rodape: const TituloLateral('Em andamento'),
    );
  }

  Widget app({bool calmo = false}) => WidgetsApp(
    color: const Color(0xffe8e9ed),
    debugShowCheckedModeBanner: false,
    textStyle: figtree(14),
    builder: (c, _) => MediaQuery(
      data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
      child: Casca(controle: controle, janela: janela),
    ),
  );
}

Future<void> carregaFonte() async {
  final b = await File('fontes/Figtree.ttf').readAsBytes();
  await (FontLoader(
    'Figtree',
  )..addFont(SynchronousFuture(ByteData.sublistView(b)))).load();
}

const _c = Pintura(Papel.clara), _e = Pintura(Papel.escura);
const _capelo = DadoIcone(
  nome: 'faculdade',
  largura: 24,
  altura: 24,
  espessura: null,
  formas: [
    Forma('M6 11v5.200c3 2.600 9 2.600 12 0V11l-6 3z', preenchimento: _c),
    Forma('M2 9.300 12 5l10 4.300-10 4.700z', preenchimento: _e),
  ],
);
const _foto = DadoIcone(
  nome: 'foto',
  largura: 24,
  altura: 24,
  espessura: null,
  formas: [
    Forma(
      'M7 4H17A4 4 0 0 1 21 8V16A4 4 0 0 1 17 20H7A4 4 0 0 1 3 16V8A4 4 0 0 1 7 4Z',
      preenchimento: _c,
    ),
    Forma(
      'M13.6 9A1.9 1.9 0 1 0 17.4 9A1.9 1.9 0 1 0 13.6 9Z',
      preenchimento: _e,
    ),
    Forma(
      'M3.200 17 8.500 11l4 4.500 2.500-2.500 5.700 4.800A4 4 0 0 1 17 20H7a4 4 0 0 1-3.800-3z',
      preenchimento: _e,
    ),
  ],
);
