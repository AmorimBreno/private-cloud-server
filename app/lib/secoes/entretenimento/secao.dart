import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../casca/controle.dart';
import '../../casca/lateral.dart';
import '../../casca/secao.dart';
import '../../comum/icones.dart';
import '../../dados/entretenimento.dart';
import 'lateral.dart';
import 'pagina.dart';

/// O que se vê: a estante (livros e mangás) ou Assistir, inteira ou só um tipo.
enum VistaEnt {
  estante('Estante', Icones.ler, true),
  livros('Livros', Icones.livro, true, TipoObra.livro),
  mangas('Mangás', Icones.manga, true, TipoObra.manga),
  assistir('Assistir', Icones.ver, false),
  filmes('Filmes', Icones.filme, false, TipoObra.filme),
  series('Séries', Icones.serie, false, TipoObra.serie),
  animes('Animes', Icones.anime, false, TipoObra.anime);

  const VistaEnt(this.nome, this.icone, this.ler, [this.tipo]);
  final String nome;
  final DadoIcone icone;

  /// Vive na estante.
  final bool ler;
  final TipoObra? tipo;
  List<TipoObra> get tipos => tipo != null ? [tipo!] : (ler ? TipoObra.ler : TipoObra.ver);
}

/// A seção Entretenimento.
class SecaoEntretenimento extends Secao {
  SecaoEntretenimento(this.loja, {this.escolheImagem, this.comEstante = true}) {
    if (!loja.pronta) unawaited(loja.carrega());
  }
  final LojaEntretenimento loja;

  /// Abre o seletor de imagens do sistema e devolve o caminho. Sem ele, o
  /// formulário não oferece trocar a capa.
  final Future<String?> Function()? escolheImagem;

  /// A estante 3D; falso só em teste que não a carrega.
  final bool comEstante;

  /// As páginas montadas, por aba. Elas entram e saem sozinhas.
  final telas = <Aba, PaginaEntretenimentoState>{};
  final _vistas = <Aba, VistaEnt>{};

  /// A página e a vista da aba à vista.
  PaginaEntretenimentoState? get tela => telas[moldura.aba];
  VistaEnt get vista => vistaDe(moldura.aba);
  VistaEnt vistaDe(Aba a) => _vistas[a] ?? VistaEnt.estante;
  set vista(VistaEnt v) {
    tela?.fechaTudo();
    if (v == vista) return tela?.inicio();
    _vistas[moldura.aba] = v;
    notifyListeners();
  }

  @override
  String get id => 'entretenimento';
  @override
  String get nome => 'Entretenimento';
  @override
  DadoIcone get icone => Icones.serie;

  @override
  void denovo() {
    if (!(tela?.fechaTudo() ?? true)) tela?.inicio();
  }

  @override
  Widget pagina(BuildContext context, Aba aba) => PaginaEntretenimento(secao: this, aba: aba);

  @override
  void fechouAba(Aba aba) => _vistas.remove(aba);

  @override
  bool get lateralRola => false;

  @override
  Widget lateral(BuildContext context) {
    ItemLista i(VistaEnt v) =>
        ItemLista(id: v, nome: v.nome, icone: v.icone, sub: v.tipo != null, aoTocar: () => vista = v);
    return ListaLateral(
      grupos: [
        [
          for (final v in VistaEnt.values)
            if (v.ler) i(v),
        ],
        [
          for (final v in VistaEnt.values)
            if (!v.ler) i(v),
        ],
      ],
      ativo: vista,
      rodape: EmAndamento(
        loja: loja,
        ler: vista.ler,
        aoAbrir: (id, r) => tela?.abre(id, lugar: r),
      ),
    );
  }

  /// O menu Novo vale de qualquer seção: a página pode ainda não existir.
  Future<void> _naTela(void Function(PaginaEntretenimentoState) f) async {
    for (var i = 0; tela == null && i < 30; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    final t = tela;
    if (t != null) f(t);
  }

  @override
  int get lugarNoNovo => 3;

  @override
  List<AcaoNovo> get acoesNovo => [
    for (final t in TipoObra.values)
      AcaoNovo(t.nome, switch (t) {
        TipoObra.livro => Icones.livro,
        TipoObra.manga => Icones.manga,
        TipoObra.filme => Icones.filme,
        TipoObra.serie => Icones.serie,
        TipoObra.anime => Icones.anime,
      }, (de) => unawaited(_naTela((p) => p.adiciona(tipo: t, origem: de)))),
    if (comEstante)
      AcaoNovo('Decoração', Icones.decoracao, (_) {
        if (!vista.ler) vista = VistaEnt.estante;
        unawaited(_naTela((p) => p.decora()));
      }),
  ];
}
