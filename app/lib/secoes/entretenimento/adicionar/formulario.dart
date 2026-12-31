import 'package:flutter/widgets.dart';

import '../pele.dart';

/// Os campos de uma obra escrita à mão, para adicionar e para editar.
class FormularioObra extends StatefulWidget {
  const FormularioObra({super.key, this.obra, this.tipo = TipoObra.livro, this.titulo = '', required this.aoGuardar, required this.aoVoltar, this.escolheImagem});

  /// Editando esta; nula, é uma nova.
  final Titulo? obra;
  final TipoObra tipo;
  final String titulo;
  final ValueChanged<Titulo> aoGuardar;
  final VoidCallback aoVoltar;
  final Future<String?> Function()? escolheImagem;

  @override
  State<FormularioObra> createState() => _FormularioObraState();
}

class _FormularioObraState extends State<FormularioObra> {
  late TipoObra _tipo = widget.obra?.tipo ?? widget.tipo;
  late final Titulo? _o = widget.obra;
  late final _titulo = TextEditingController(text: _o?.titulo ?? widget.titulo);
  late final _quem = TextEditingController(text: _o?.quem ?? '');
  late final _ano = _num(_o?.ano), _pag = _num(_o?.pag), _vols = _num(_o?.vols), _dur = _num(_o?.dur);
  late final _genero = TextEditingController(text: _o?.genero.join(', ') ?? '');
  late final _sinopse = TextEditingController(text: _o?.sinopse ?? '');
  late final _temps = TextEditingController(
    text: _o == null || !_o.serial ? '' : [for (final t in _o.temps) if (t.eps > 0) '${t.eps}'].join(', '),
  );
  late String? _capa = _o?.capa;
  late final _todos = [_titulo, _quem, _ano, _pag, _vols, _dur, _genero, _sinopse, _temps];

  static TextEditingController _num(int? n) => TextEditingController(text: n == null || n == 0 ? '' : '$n');

  @override
  void initState() {
    super.initState();
    for (final c in [_titulo, _quem]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _todos) {
      c.dispose();
    }
    super.dispose();
  }

  Titulo _monta(String id) {
    int? n(TextEditingController c) => int.tryParse(c.text.trim());
    final ler = _tipo == TipoObra.livro || _tipo == TipoObra.manga, serial = _tipo == TipoObra.serie || _tipo == TipoObra.anime;
    final quem = _quem.text.trim(), eps = [for (final s in _temps.text.split(RegExp('[^0-9]+'))) ?int.tryParse(s)];
    return Titulo(
      id: id,
      tipo: _tipo,
      titulo: _titulo.text.trim().replaceAll(RegExp(r'\s+'), ' '),
      autor: ler && quem.isNotEmpty ? quem : null,
      de: !ler && quem.isNotEmpty ? quem : null,
      ano: n(_ano),
      pag: ler ? n(_pag) ?? 0 : 0,
      vols: ler ? n(_vols) : null,
      dur: ler ? null : n(_dur),
      temps: serial ? [for (final (i, e) in eps.indexed) Temporada(i + 1, e)] : const [],
      genero: [for (final g in _genero.text.split(',')) if (g.trim().isNotEmpty) g.trim()],
      sinopse: _sinopse.text.trim(),
      capa: _capa,
      estado: Estado.fila,
      cor: _o?.cor,
    );
  }

  bool get _pode => _titulo.text.trim().isNotEmpty;

  void _guarda() {
    if (_pode) widget.aoGuardar(_monta(_o?.id ?? ''));
  }

  Widget _campo(String rotulo, TextEditingController c, {bool numero = false, bool foco = false, String filtro = '[0-9]'}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      ExcludeSemantics(child: Text(rotulo, style: figtree(13, peso: 600, cor: Cores.apagado))),
      _Caixa(rotulo: rotulo, texto: c, foco: foco, so: numero ? RegExp(filtro) : null, aoEnviar: _guarda),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final ler = _tipo == TipoObra.livro || _tipo == TipoObra.manga, serial = _tipo == TipoObra.serie || _tipo == TipoObra.anime;
    Widget par(Widget a, Widget b) => Row(spacing: 14, children: [Expanded(child: a), Expanded(child: b)]);
    final previa = _monta(_o?.id ?? 'novo');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 32,
        children: [
          Column(
            spacing: 14,
            children: [
              SizedBox(
                width: 184,
                height: 276,
                child: Capa(
                  previa,
                  raio: 10,
                  fonte: 24,
                  sombra: const [BoxShadow(color: Color.fromRGBO(20, 24, 40, .24), offset: Offset(0, 12), blurRadius: 22)],
                ),
              ),
              if (widget.escolheImagem case final f?)
                Botao(
                  rotulo: 'Escolher capa',
                  texto: 'Escolher capa',
                  aoTocar: () async {
                    final c = await f();
                    if (c != null && mounted) setState(() => _capa = c);
                  },
                ),
            ],
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                if (_o == null)
                  FichasDeTipo(
                    escolhido: _tipo,
                    comTudo: false,
                    aoEscolher: (t) => setState(() => _tipo = t ?? _tipo),
                  ),
                _campo('Título', _titulo, foco: true),
                par(
                  _campo(
                    ler
                        ? 'Autor'
                        : _tipo == TipoObra.filme
                        ? 'Direção'
                        : _tipo == TipoObra.serie
                        ? 'Criação'
                        : 'Estúdio',
                    _quem,
                  ),
                  _campo('Ano', _ano, numero: true),
                ),
                if (ler) par(_campo('Páginas', _pag, numero: true), _campo('Volumes', _vols, numero: true)),
                if (serial)
                  par(
                    _campo('Episódios de cada temporada', _temps, numero: true, filtro: '[0-9, ]'),
                    _campo('Minutos por episódio', _dur, numero: true),
                  ),
                if (_tipo == TipoObra.filme) _campo('Minutos', _dur, numero: true),
                _campo('Gêneros', _genero),
                _campo('Sinopse', _sinopse),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 10,
                  children: [
                    Botao(rotulo: 'Cancelar', texto: 'Cancelar', altura: 44, tipo: TipoBotao.simples, aoTocar: widget.aoVoltar),
                    Botao(
                      rotulo: _o == null ? 'Adicionar' : 'Guardar',
                      texto: _o == null ? 'Adicionar' : 'Guardar',
                      altura: 44,
                      tipo: TipoBotao.escuro,
                      aoTocar: _pode ? _guarda : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Caixa extends StatefulWidget {
  const _Caixa({required this.rotulo, required this.texto, required this.foco, required this.so, required this.aoEnviar});
  final String rotulo;
  final TextEditingController texto;
  final bool foco;
  final RegExp? so;
  final VoidCallback aoEnviar;
  @override
  State<_Caixa> createState() => _CaixaState();
}

class _CaixaState extends State<_Caixa> {
  final _foco = FocusNode();
  String _antes = '';
  @override
  void initState() {
    super.initState();
    _antes = widget.texto.text;
    _foco.addListener(() => setState(() {}));
    if (widget.so != null) widget.texto.addListener(_limpa);
  }

  void _limpa() {
    final t = widget.texto.text;
    if (t == _antes) return;
    final n = widget.so!.allMatches(t).map((m) => m[0]).join();
    _antes = n;
    if (n != t) widget.texto.value = TextEditingValue(text: n, selection: TextSelection.collapsed(offset: n.length));
  }

  @override
  void dispose() {
    widget.texto.removeListener(_limpa);
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: const Color(0xffffffff),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: _foco.hasFocus ? Cores.tinta : const Color.fromRGBO(22, 24, 29, .1),
        width: _foco.hasFocus ? 2 : 1,
        strokeAlign: BorderSide.strokeAlignInside,
      ),
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: CampoTexto(
        rotulo: widget.rotulo,
        controller: widget.texto,
        focusNode: _foco,
        autofocus: widget.foco,
        estilo: figtree(15, peso: 500),
        aoEnviar: (_) => widget.aoEnviar(),
      ),
    ),
  );
}

// quatro quadrados, dois claros e dois escuros
const _tudo = DadoIcone(
  nome: 'tudo',
  largura: 24,
  altura: 24,
  espessura: null,
  formas: [
    Forma(
      'M5.700 3.500h3.100A2.200 2.200 0 0 1 11 5.700v3.100A2.200 2.200 0 0 1 8.800 11H5.700A2.200 2.200 0 0 1 3.500 8.800V5.700A2.200 2.200 0 0 1 5.700 3.500Z'
      'M15.200 13h3.100A2.200 2.200 0 0 1 20.500 15.200v3.100A2.200 2.200 0 0 1 18.300 20.500H15.200A2.200 2.200 0 0 1 13 18.300V15.200A2.200 2.200 0 0 1 15.200 13Z',
      preenchimento: Pintura(Papel.clara),
    ),
    Forma(
      'M15.200 3.500h3.100A2.200 2.200 0 0 1 20.500 5.700v3.100A2.200 2.200 0 0 1 18.300 11H15.200A2.200 2.200 0 0 1 13 8.800V5.700A2.200 2.200 0 0 1 15.200 3.500Z'
      'M5.700 13h3.100A2.200 2.200 0 0 1 11 15.200v3.100A2.200 2.200 0 0 1 8.800 20.500H5.700A2.200 2.200 0 0 1 3.500 18.300V15.200A2.200 2.200 0 0 1 5.700 13Z',
      preenchimento: Pintura(Papel.escura),
    ),
  ],
);

/// Tudo, Livros, Mangás... A lista também serve de escolha única no formulário.
class FichasDeTipo extends StatelessWidget {
  const FichasDeTipo({super.key, required this.escolhido, required this.aoEscolher, this.comTudo = true});
  final TipoObra? escolhido;
  final ValueChanged<TipoObra?> aoEscolher;
  final bool comTudo;

  static const _todas = [
    (null, 'Tudo', 'Tudo', _tudo),
    (TipoObra.livro, 'Livros', 'Livro', Icones.livro),
    (TipoObra.manga, 'Mangás', 'Mangá', Icones.manga),
    (TipoObra.filme, 'Filmes', 'Filme', Icones.filme),
    (TipoObra.serie, 'Séries', 'Série', Icones.serie),
    (TipoObra.anime, 'Animes', 'Anime', Icones.anime),
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Tipo',
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (t, varios, um, icone) in _todas)
          if (t != null || comTudo)
            Clicavel(
              rotulo: comTudo ? varios : um,
              marcado: t == escolhido,
              escala: 1,
              aoTocar: () => aoEscolher(t),
              construtor: (_, c) {
                final cor = t == escolhido ? const Color(0xffffffff) : const Color(0xff454b57);
                return Container(
                  height: 36,
                  padding: const EdgeInsets.only(left: 12, right: 15),
                  decoration: BoxDecoration(
                    color: t == escolhido ? Cores.tinta : Color.fromRGBO(22, 24, 29, c.apontado ? .07 : 0),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Movido(
                        repinta: c.muda,
                        transforma: (z) => matrizCss(dy: -c.sobre, sx: 1 + .08 * c.sobre, centro: z.center(Offset.zero)),
                        child: Icone(icone, tamanho: 19, cor: cor, cor2: cor.withValues(alpha: .45)),
                      ),
                      Text(comTudo ? varios : um, style: figtree(14, peso: 600, cor: cor)),
                    ],
                  ),
                );
              },
            ),
      ],
    ),
  );
}
