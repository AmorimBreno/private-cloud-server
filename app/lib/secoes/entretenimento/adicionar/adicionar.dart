import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ficha/ficha.dart';
import '../palco.dart';
import '../pele.dart';
import 'formulario.dart';
import 'janela.dart';

/// Busca no centro da tela; escolher abre a ficha ali mesmo e "Adicionar" manda
/// a capa para o lugar dela. Com [editando], é só o formulário daquela obra.
class AdicionarEnt extends StatefulWidget {
  const AdicionarEnt({super.key, required this.loja, required this.aoSumir, required this.aoAbrir, required this.aoEntregar, this.tipo, this.origem, this.editando, this.escolheImagem});
  final LojaEntretenimento loja;
  final TipoObra? tipo;
  final Rect? origem;
  final String? editando;
  final VoidCallback aoSumir;

  /// Escolheram uma que já é minha.
  final ValueChanged<String> aoAbrir;

  /// Uma nova, já fora do catálogo; [capa] é onde ela está na janela do app.
  final void Function(Titulo o, Rect? capa) aoEntregar;
  final Future<String?> Function()? escolheImagem;

  @override
  State<AdicionarEnt> createState() => AdicionarEntState();
}

class _PalcoDoCatalogo extends Palco {
  _PalcoDoCatalogo(this.loja, this.ficha);
  @override
  final LojaEntretenimento loja;
  final GlobalKey<FichaEntState> ficha;
  @override
  void abre(String id, {PartidaState? de, Rect? lugar}) => ficha.currentState?.abre(id, de: de, lugar: lugar);
  @override
  void lancamentos({String? id, PartidaState? de}) {}
}

class AdicionarEntState extends State<AdicionarEnt> with SingleTickerProviderStateMixin {
  final _janela = GlobalKey<JanelaInteiraState>(), _ficha = GlobalKey<FichaEntState>();
  final _texto = TextEditingController(), _campo = FocusNode();
  final _rolagem = ScrollController();

  // as obras do catálogo vivem numa loja só delas: dá para marcar página,
  // episódio e nota antes de adicionar
  late final _cat = LojaEntretenimento.solta(const [], agora: widget.loja.agora);
  late final _palco = _PalcoDoCatalogo(_cat, _ficha);
  late TipoObra? _tipo = widget.tipo;
  List<Titulo>? _l;
  bool _espera = false, _manual = false, _fechando = false;
  int _vez = 0;
  String _antes = '';
  final _focos = <String, FocusNode>{};
  int _colunas = 1;
  late final AnimationController _pulso = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void initState() {
    super.initState();
    _texto.addListener(() {
      if (_texto.text == _antes) return;
      _antes = _texto.text;
      _busca();
    });
    if (widget.editando == null) _busca();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _l == null && !calmo(context) && widget.editando == null) _pulso.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _pulso.dispose();
    _texto.dispose();
    _campo.dispose();
    _rolagem.dispose();
    for (final f in _focos.values) {
      f.dispose();
    }
    _cat.dispose();
    super.dispose();
  }

  Titulo? _tenho(String id) {
    final o = widget.loja.get(id);
    return o != null && o.naLista ? o : null;
  }

  Future<void> _busca() async {
    final t = _texto.text.trim(), eu = ++_vez, filtro = _tipo;
    setState(() {});
    List<Titulo> achou;
    try {
      achou = await widget.loja.catalogo?.busca(t, filtro) ?? const [];
    } catch (_) {
      achou = const [];
    }
    if (eu != _vez || !mounted) return;
    final novas = [
      for (final o in achou)
        if (_tenho(o.id) == null) _cat.get(o.id) ?? _guarda(o),
    ];
    final minhas = [
      if (t.isNotEmpty)
        for (final o in widget.loja.obras)
          if (o.naLista && (filtro == null || o.tipo == filtro) && casaCom(o, t)) o,
    ];
    _pulso.stop();
    setState(() {
      _l = [...novas, ...minhas];
      _espera = false;
    });
  }

  Titulo _guarda(Titulo o) {
    _cat.entra(o.copia());
    return _cat.get(o.id)!;
  }

  void fecha() {
    if (_fechando) return;
    _fechando = true;
    _janela.currentState?.sai();
  }

  void _esc() {
    if (_ficha.currentState?.aberta != null) return _ficha.currentState!.fecha();
    if (_manual) return setState(() => _manual = false);
    if (_campo.hasFocus && _texto.text.isNotEmpty) return _texto.clear();
    fecha();
  }

  void _entrega(Titulo o, Rect? capa) {
    if (_fechando) return;
    _fechando = true;
    FocusManager.instance.primaryFocus?.unfocus();
    _janela.currentState?.sai(entrega: true);
    widget.aoEntregar(o.copia()..porque = null, capa);
  }

  void _escolhe(Titulo o, PartidaState? de) {
    if (_tenho(o.id) != null) {
      fecha();
      widget.aoAbrir(o.id);
    } else {
      _ficha.currentState?.abre(o.id, de: de);
    }
  }

  KeyEventResult _setas(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final l = _l ?? const <Titulo>[], k = e.logicalKey;
    if (_campo.hasFocus) {
      if (k != LogicalKeyboardKey.arrowDown || l.isEmpty) return KeyEventResult.ignored;
      _focos[l.first.id]?.requestFocus();
      return KeyEventResult.handled;
    }
    final i = l.indexWhere((o) => _focos[o.id]?.hasFocus ?? false);
    final d = switch (k) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowDown => _colunas,
      LogicalKeyboardKey.arrowUp => -_colunas,
      _ => 0,
    };
    if (i < 0 || d == 0) return KeyEventResult.ignored;
    if (i + d < 0) {
      _campo.requestFocus();
    } else if (i + d < l.length) {
      _focos[l[i + d].id]?.requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final ed = widget.editando == null ? null : widget.loja.get(widget.editando!);
    final nome = ed != null ? 'Editar' : 'Adicionar ao Entretenimento';
    return JanelaInteira(
      key: _janela,
      rotulo: nome,
      origem: widget.origem,
      aoSumir: widget.aoSumir,
      aoEsc: _esc,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ed != null)
            _comTitulo(
              'Editar',
              FormularioObra(
                obra: ed,
                escolheImagem: widget.escolheImagem,
                aoVoltar: fecha,
                aoGuardar: (n) {
                  widget.loja.edita(ed.id, (o) => o.recebeDados(n));
                  fecha();
                },
              ),
            )
          else if (_manual)
            _comTitulo(
              'Adicionar ao Entretenimento',
              FormularioObra(
                tipo: _tipo ?? TipoObra.livro,
                titulo: _texto.text.trim(),
                escolheImagem: widget.escolheImagem,
                aoVoltar: () => setState(() => _manual = false),
                aoGuardar: (n) => _entrega(n.comId('o${widget.loja.agora().microsecondsSinceEpoch.toRadixString(36)}'), null),
              ),
            )
          else
            PalcoEnt(
              palco: _palco,
              child: FichaEnt(
                key: _ficha,
                palco: _palco,
                folga: (80, 26),
                adiciona: _entrega,
                fundo: Focus(canRequestFocus: false, skipTraversal: true, onKeyEvent: _setas, child: _comTitulo(nome, _aBusca())),
              ),
            ),
          Positioned(right: 24, top: 24, child: FechaJanela(aoTocar: fecha)),
        ],
      ),
    );
  }

  Widget _comTitulo(String t, Widget w) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 80, 0),
        child: SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(header: true, child: Text(t, maxLines: 1, style: figtree(22, peso: 800, espaco: -.01))),
          ),
        ),
      ),
      Expanded(child: w),
    ],
  );

  Widget _aBusca() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(padding: const EdgeInsets.fromLTRB(24, 14, 24, 14), child: _CampoGrande(texto: _texto, foco: _campo)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: FichasDeTipo(
                escolhido: _tipo,
                aoEscolher: (t) {
                  _tipo = t;
                  _espera = true;
                  if (_rolagem.hasClients) _rolagem.jumpTo(0);
                  _busca();
                },
              ),
            ),
            Botao(
              rotulo: 'Adicionar à mão',
              texto: 'Adicionar à mão',
              tipo: TipoBotao.simples,
              icone: const Icone(Icones.renomear, tamanho: 18),
              aoTocar: () => setState(() => _manual = true),
            ),
          ],
        ),
      ),
      Expanded(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0x00000000), Color(0xff000000)],
            stops: [0, 14 / math.max(15, r.height)],
          ).createShader(r),
          child: LayoutBuilder(
            builder: (_, c) {
              final w = c.maxWidth - 32, min = MediaQuery.sizeOf(context).width <= 760 ? 134 : 165;
              _colunas = math.max(1, ((w + 8) / (min + 8)).floor());
              return _resultados(_colunas);
            },
          ),
        ),
      ),
    ],
  );

  Widget _resultados(int n) {
    final l = _l;
    const beira = EdgeInsets.fromLTRB(16, 14, 16, 28);
    if (l == null) {
      return ExcludeSemantics(
        child: Movido(
          repinta: _pulso,
          opacidade: () => 1 - .55 * Curves.easeInOut.transform(_pulso.value),
          child: ListView(
            padding: beira,
            children: [
              for (var i = 0; i < 10; i += n) _fila([for (var j = i; j < math.min(10, i + n); j++) const _Vazia()], n),
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: l.length == 1 ? '1 resultado' : '${l.length} resultados',
      child: Opacity(
        opacity: _espera ? .45 : 1,
        child: l.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(20, 78, 20, 64),
                child: Column(
                  spacing: 4,
                  children: [
                    Text('Nada encontrado', style: figtree(18, peso: 700)),
                    Text('Confira o título ou tente outro tipo.', style: figtree(15, cor: Cores.apagado)),
                  ],
                ),
              )
            : Flip<Titulo>(
                itens: l,
                id: (o) => o.id,
                versao: n,
                sobe: 0,
                cadeia: 12,
                item: (_, o) => _Celula(
                  o,
                  meu: _tenho(o.id) != null,
                  foco: _focos.putIfAbsent(o.id, FocusNode.new),
                  aoTocar: (de) => _escolhe(o, de),
                ),
                monta: (_, w) => ListView.builder(
                  controller: _rolagem,
                  padding: beira,
                  itemCount: (w.length / n).ceil(),
                  itemBuilder: (_, i) => _fila(w.sublist(i * n, math.min(w.length, i * n + n)), n),
                ),
              ),
      ),
    );
  }

  Widget _fila(List<Widget> w, int n) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [for (var i = 0; i < n; i++) Expanded(child: i < w.length ? w[i] : const SizedBox.shrink())],
    ),
  );
}

class _CampoGrande extends StatefulWidget {
  const _CampoGrande({required this.texto, required this.foco});
  final TextEditingController texto;
  final FocusNode foco;
  @override
  State<_CampoGrande> createState() => _CampoGrandeState();
}

class _CampoGrandeState extends State<_CampoGrande> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.foco, widget.texto]),
    builder: (_, _) => Container(
      height: 52,
      padding: const EdgeInsets.only(left: 18, right: 8),
      decoration: BoxDecoration(
        color: const Color(0xffffffff),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: widget.foco.hasFocus ? Cores.tinta : const Color.fromRGBO(22, 24, 29, .1),
          width: widget.foco.hasFocus ? 2 : 1,
        ),
        boxShadow: const [BoxShadow(color: Color.fromRGBO(30, 34, 50, .07), offset: Offset(0, 2), blurRadius: 8)],
      ),
      child: Row(
        spacing: 12,
        children: [
          const Icone(Icones.busca, tamanho: 21),
          Expanded(
            child: CampoTexto(
              rotulo: 'Buscar por título, autor ou gênero',
              dica: 'Buscar por título, autor ou gênero',
              controller: widget.texto,
              focusNode: widget.foco,
              autofocus: true,
              estilo: figtree(17, peso: 500),
            ),
          ),
          if (widget.texto.text.isNotEmpty)
            Clicavel(
              rotulo: 'Limpar busca',
              escala: 1,
              aoTocar: () {
                widget.texto.clear();
                widget.foco.requestFocus();
              },
              construtor: (_, c) => Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(22, 24, 29, c.apontado ? .07 : 0)),
                child: const Icone(Icones.fechar, tamanho: 17, cor: Cores.apagado),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Celula extends StatefulWidget {
  const _Celula(this.o, {required this.meu, required this.foco, required this.aoTocar});
  final Titulo o;
  final bool meu;
  final FocusNode foco;
  final ValueChanged<PartidaState?> aoTocar;
  @override
  State<_Celula> createState() => _CelulaState();
}

class _CelulaState extends State<_Celula> {
  final _partida = GlobalKey<PartidaState>();
  @override
  Widget build(BuildContext context) {
    final o = widget.o, ano = o.ano == null ? '' : ', ${o.ano}';
    final raio = o.leitura
        ? const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(7))
        : BorderRadius.circular(7);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Clicavel(
        rotulo: '${o.titulo}, ${o.tipo.nome.toLowerCase()}$ano${widget.meu ? ', você já tem' : ''}',
        raio: 16,
        escala: .97,
        duracaoCor: 340,
        focusNode: widget.foco,
        aoTocar: () => widget.aoTocar(_partida.currentState),
        construtor: (_, c) => Container(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
          decoration: BoxDecoration(
            color: Color.fromRGBO(22, 24, 29, c.apontado ? .045 : 0),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Movido(
                repinta: c.muda,
                transforma: (_) => Matrix4.translationValues(0, -6 * c.sobre, 0),
                child: SizedBox(
                  width: 118,
                  height: 177,
                  child: Partida(
                    key: _partida,
                    id: o.id,
                    raio: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: raio,
                        boxShadow: [
                          c.apontado
                              ? const BoxShadow(color: Color.fromRGBO(20, 24, 40, .24), offset: Offset(0, 12), blurRadius: 22)
                              : const BoxShadow(color: Color.fromRGBO(20, 24, 40, .2), offset: Offset(0, 4), blurRadius: 10),
                          const BoxShadow(color: Color.fromRGBO(20, 24, 40, .16), offset: Offset(0, 1), blurRadius: 2),
                        ],
                      ),
                      child: ClipRRect(borderRadius: raio, child: Capa(o, fonte: 15)),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Center(
                    child: Text(o.titulo, textAlign: TextAlign.center, style: figtree(14, peso: 600, altura: 1.3)),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  if (widget.meu) const Icone(Icones.certo, tamanho: 13, traco: 2.6, cor: Cores.apagado),
                  Flexible(
                    child: Text(
                      widget.meu ? 'Você já tem' : '${o.tipo.nome}$ano',
                      style: figtree(12, peso: 500, altura: 1.3, cor: Cores.apagado),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Vazia extends StatelessWidget {
  const _Vazia();
  @override
  Widget build(BuildContext context) {
    Widget b(double w, double h, double r) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: const Color.fromRGBO(22, 24, 29, .07), borderRadius: BorderRadius.circular(r)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 24),
      child: Column(children: [b(118, 177, 7), const SizedBox(height: 12), b(104, 18, 9)]),
    );
  }
}
