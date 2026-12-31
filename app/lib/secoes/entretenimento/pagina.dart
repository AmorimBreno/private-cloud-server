import '../../cena/enfeites/loja.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../casca/controle.dart' show Aba;
import '../../cena/arrumacao.dart' as arrumacao show Secao;
import '../../cena/obra.dart' as cena;
import 'adicionar/adicionar.dart';
import 'adicionar/entrega.dart';
import 'assistir/assistir.dart';
import 'estante/vista_estante.dart' show Arrumacao, ControleEstante, FiltroEstante, MemoriaEstante, VistaEstante;
import 'ficha/ficha.dart';
import 'lancamentos/lancamentos.dart';
import 'palco.dart';
import 'pele.dart';
import 'secao.dart';

class _PalcoDaSecao extends Palco {
  _PalcoDaSecao(this.t);
  final PaginaEntretenimentoState t;
  @override
  LojaEntretenimento get loja => t.loja;
  @override
  void abre(String id, {PartidaState? de, Rect? lugar}) => t.abre(id, de: de, lugar: lugar);
  @override
  void lancamentos({String? id, PartidaState? de}) => t.lancamentos(id: id, capa: de?.lugar);
}

/// O painel do Entretenimento: a estante e Assistir, a ficha por cima das duas,
/// o calendário de lançamentos e a janela de adicionar.
class PaginaEntretenimento extends StatefulWidget {
  const PaginaEntretenimento({super.key, required this.secao, required this.aba});
  final SecaoEntretenimento secao;
  final Aba aba;
  @override
  State<PaginaEntretenimento> createState() => PaginaEntretenimentoState();
}

/// Onde o calendário está: por baixo da ficha (dá para abrir uma obra dele) ou
/// por cima dela.
enum _Cal { fechado, baixo, alto }

class PaginaEntretenimentoState extends State<PaginaEntretenimento> with TickerProviderStateMixin {
  SecaoEntretenimento get s => widget.secao;
  LojaEntretenimento get loja => s.loja;
  late final _palco = _PalcoDaSecao(this);
  final _ficha = GlobalKey<FichaEntState>(), _assistir = GlobalKey<AssistirState>();
  final _janela = GlobalKey<AdicionarEntState>();
  final _estante = ControleEstante();
  final _porCima = OverlayPortalController();

  // a janela continua com o que tinha enquanto some
  _Cal _cal = _Cal.fechado, _ultimoCal = _Cal.fechado;
  ({String? id, Rect? capa}) _pedido = (id: null, capa: null);

  // o que está por cima do app inteiro
  ({TipoObra? tipo, Rect? origem, String? editando})? _aberto;
  ({Titulo o, Rect capa, bool ler})? _voando;
  ({Titulo o, String onde, VoidCallback desfaz})? _aviso;
  int _vezAviso = 0;

  late VistaEnt _vista = s.vistaDe(widget.aba);
  late bool _ler = _vista.ler;
  final _montadas = <bool>{};

  // a que sai apaga parada; a que chega vem do lado da barra em que foi escolhida
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 110, curva: const Cubic(.32, 0, .67, 0)),
    Transicao(duracao: 200, atraso: 60, valor: 1),
  ], aoParar: () => mounted ? setState(() {}) : null);

  VoidCallback? _solta;
  final _naCena = <String, cena.Obra>{};
  List<cena.Obra> _obras = const [];

  // a estante só é montada depois de lida a arrumação guardada
  MemoriaEstante? _memoria;
  Arrumacao _arrumacao = const {};
  bool _lida = false;
  Future<void> _leEstante() async {
    MemoriaEstante? m;
    var a = const <arrumacao.Secao, List<String>>{};
    try {
      final x = await loja.leArrumacao();
      if (x != null) a = {for (final e in x.entries) arrumacao.Secao.values.byName(e.key): [...(e.value! as List).cast<String>()]};
      final c = await loja.leEstante();
      if (c != null) m = MemoriaEstante.json(c);
    } catch (_) {
      // guardada por outra versão: a estante se arruma sozinha
    }
    if (mounted) {
      // a altura da rolagem é de cada aba
      if (_memoria case final eu? when m != null) m = MemoriaEstante(m.seq, eu.s, m.pinos, m.enfeites);
      setState(() {
        if (_lida) _vez++;
        _memoria = m;
        _arrumacao = a;
        _lida = true;
        _guardado = loja.arrumada;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    s.telas[widget.aba] = this;
    _porCima.show();
    _montadas.add(_ler);
    s.addListener(_mudouVista);
    _solta = loja.ouve(_mudouObra);
    loja.addListener(_carregou);
    _todas();
    if (s.comEstante) unawaited(_leEstante());
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _assistir.currentState?.entra() : null);
  }

  // Outra aba arrumou a estante: esta aqui refaz a dela antes de aparecer.
  String? _guardado;
  int _vez = 0;
  bool _aqui = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final aqui = TickerMode.valuesOf(context).enabled;
    if (aqui == _aqui) return;
    _aqui = aqui;
    if (!aqui || !_lida) return;
    // a aba que sai guarda a dela neste mesmo quadro
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final la = loja.arrumada;
      if (mounted && la != null && la != _guardado) unawaited(_leEstante());
    });
  }

  void _carregou() {
    // depois de ler, a página pode ter ficado vazia ou deixado de estar
    if (_naCena.isEmpty) setState(_todas);
  }

  void _todas() {
    _naCena.clear();
    for (final o in loja.obras) {
      if (o.leitura && o.naLista) _naCena[o.id] = o.paraCena;
    }
    _obras = [..._naCena.values];
  }

  void _mudouObra(String id, Que que) {
    final o = loja.get(id);
    if (o != null && !o.leitura || o == null && !_naCena.containsKey(id)) return;
    if (o == null || !o.naLista) {
      _naCena.remove(id);
    } else {
      _naCena[id] = o.paraCena;
    }
    setState(() => _obras = [..._naCena.values]);
  }

  void _mudouVista() {
    final vista = s.vistaDe(widget.aba);
    if (vista == _vista) return;
    final troca = vista.ler != _ler;
    setState(() {
      _vista = vista;
      _ler = _vista.ler;
      if (!_ler) _tiposDeVer = _vista.tipos;
    });
    if (!troca) {
      if (!_ler) _assistir.currentState?.inicio();
      return;
    }
    final seco = calmo(context), nova = _montadas.add(_ler);
    _t
      ..troca(0, 1, duracao: 110, curva: const Cubic(.32, 0, .67, 0), de: 0, seco: seco)
      ..troca(1, 1, duracao: 200, atraso: 60, de: 0, seco: seco);
    if (nova && !_ler) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _assistir.currentState?.entra() : null);
    }
  }

  /// Quantos lugares de onde uma imagem pode partir estão montados.
  @visibleForTesting
  int get partidas => _palco.partidas.length;

  // ---- pedidos de fora
  void abre(String id, {PartidaState? de, Rect? lugar}) {
    if (_cal == _Cal.alto) {
      _fechaCal();
      if (_ficha.currentState?.aberta == id) return;
      de = null;
      lugar = null;
    }
    _ficha.currentState?.abre(id, de: de, lugar: lugar);
  }

  void lancamentos({String? id, Rect? capa}) {
    if (_cal != _Cal.fechado) {
      // da ficha aberta por cima dele: ela volta para a linha e o pôster vai para o dia
      _ficha.currentState?.fecha();
      final o = id == null ? null : loja.get(id);
      if (o != null) unawaited(_poeDepois(o));
      return;
    }
    setState(() {
      _calendario = GlobalKey();
      _pedido = (id: id, capa: capa);
      _cal = _ficha.currentState?.aberta == null ? _Cal.baixo : _Cal.alto;
      _ultimoCal = _cal;
    });
  }

  var _calendario = GlobalKey<LancamentosState>();
  Future<void> _poeDepois(Titulo o) async {
    for (var i = 0; i < 90 && (_ficha.currentState?.ocupada ?? false); i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) _calendario.currentState?.poe(o);
  }

  void _fechaCal() => setState(() => _cal = _Cal.fechado);

  void adiciona({TipoObra? tipo, Rect? origem}) => setState(() {
    if (_aberto == null && _voando == null) _aberto = (tipo: tipo, origem: origem, editando: null);
  });

  void decora() {
    fechaTudo();
    _estante.decora();
  }

  /// Fecha o que estiver por cima. `true` se havia algo.
  bool fechaTudo() {
    final f = _ficha.currentState, algo = f?.aberta != null || _cal != _Cal.fechado;
    f?.fecha();
    if (_cal != _Cal.fechado) _fechaCal();
    return algo;
  }

  void inicio() {
    if (!_ler) return _assistir.currentState?.inicio();
    if (!_estante.volta()) _estante.inicio();
  }

  // ---- adicionar
  /// Como a obra estava antes de entrar (era só uma sugestão), para desfazer.
  Titulo? _era;

  void _entrega(Titulo o, Rect? capa) {
    _era = loja.get(o.id)?.copia();
    fechaTudo();
    final ler = o.leitura;
    if (s.vista.ler != ler || s.vista.tipo != null && s.vista.tipo != o.tipo) {
      s.vista = ler ? VistaEnt.estante : VistaEnt.assistir;
    }
    if (capa == null || calmo(context)) {
      loja.entra(o);
      if (ler) _estante.mergulha(o.id);
      _avisa(o);
      return;
    }
    setState(() => _voando = (o: o, capa: capa, ler: ler));
  }

  Future<Rect?> _prepara(Titulo o) async {
    loja.entra(o);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return null;
    if (o.leitura) {
      _estante.mergulha(o.id);
      return null;
    }
    return _assistir.currentState?.espera(o.id);
  }

  void _pousou(Titulo o) {
    _assistir.currentState?.pousa(o.id);
    _avisa(o);
    Future.delayed(const Duration(milliseconds: 130), () {
      if (mounted) setState(() => _voando = null);
    });
  }

  void _avisa(Titulo o) {
    final onde = switch (o.estado) {
      Estado.andamento => o.leitura ? 'Lendo' : 'Assistindo',
      Estado.fim => 'Terminados',
      _ => o.leitura ? 'Na fila' : 'Minha lista',
    };
    final era = _era;
    _mostra(o, 'entrou em $onde', () => era == null ? loja.remove(o.id) : loja.volta(era));
  }

  void _mostra(Titulo o, String texto, VoidCallback desfaz) => setState(() {
    _vezAviso++;
    _aviso = (o: o, onde: texto, desfaz: desfaz);
  });

  void _remove(String id) {
    final o = loja.get(id)?.copia();
    if (o == null) return;
    _ficha.currentState?.fecha();
    loja.remove(id);
    _mostra(o, 'saiu da coleção', () => loja.volta(o, Que.novo));
  }

  @override
  void dispose() {
    s.removeListener(_mudouVista);
    if (s.telas[widget.aba] == this) s.telas.remove(widget.aba);
    loja.removeListener(_carregou);
    _solta?.call();
    // a estante acabou de guardar ao sair: grava já
    unawaited(loja.guardado());
    _estante.dispose();
    _t.dispose();
    super.dispose();
  }

  /// Nada para mostrar nesta vista: o centro oferece o primeiro passo.
  bool get _vazia =>
      loja.pronta && !loja.obras.any((o) => o.leitura == _ler && (_ler ? o.naLista : o.estado != Estado.fora));

  // ===================================================================== tela
  Widget _janelaDoCal(_Cal onde, Widget fundo) => JanelaPorCima(
    aberta: _cal == onde,
    aoFechar: _fechaCal,
    rotulo: 'Calendário',
    largura: 1000,
    altura: 620,
    margem: 20,
    cor: const Color.fromRGBO(252, 252, 254, .94),
    escala: escalaLancamentos,
    desce: desceLancamentos,
    entrada: 420,
    fundo: fundo,
    child: _ultimoCal != onde
        ? const SizedBox.shrink()
        : Lancamentos(
            key: _calendario,
            loja: loja,
            id: _pedido.id,
            capa: _pedido.capa,
            aoFechar: _fechaCal,
            aoAbrir: (id, de) => abre(id, de: de),
          ),
  );
  Widget _vistaDe(bool ler) {
    final vez = _vez;
    final aqui = ler == _ler, saindo = !aqui && _t[0] < 1 && _t.anda;
    return Offstage(
      key: ValueKey(ler),
      offstage: !aqui && !saindo,
      child: TickerMode(
        enabled: aqui,
        child: IgnorePointer(
          ignoring: !aqui,
          child: ExcludeFocus(
            excluding: !aqui,
            child: ExcludeSemantics(
              excluding: !aqui,
              child: Movido(
                repinta: _t,
                opacidade: () => aqui ? _t[1].clamp(0, 1) : 1 - _t[0].clamp(0, 1).toDouble(),
                transforma: (_) =>
                    aqui && _t[1] < 1 ? Matrix4.translationValues(0, (ler ? -10 : 10) * (1 - _t[1]), 0) : null,
                child: ler
                    ? (s.comEstante && _lida
                          ? VistaEstante(
                              key: ValueKey(vez),
                              controle: _estante,
                              enfeites: const LojaDosEnfeites(),
                              obras: _obras,
                              filtro: switch (_vista) {
                                VistaEnt.livros => FiltroEstante.livros,
                                VistaEnt.mangas => FiltroEstante.mangas,
                                _ => FiltroEstante.tudo,
                              },
                              arrumacao: _arrumacao,
                              memoria: _memoria,
                              aoGuardar: (m) {
                                if (vez != _vez) return;
                                _memoria = m;
                                loja.guardaEstante(m.json());
                                _guardado = loja.arrumada;
                              },
                              hoje: () => loja.hoje,
                              busca: BuscaEnt(palco: _palco),
                              aoMudar: (_, depois) => loja.daCena(depois),
                              aoAbrir: (o, _, capa) => abre(o.id, lugar: capa),
                            )
                          : const SizedBox.expand())
                    : Assistir(key: _assistir, tipos: _tiposDeVer),
              ),
            ),
          ),
        ),
      ),
    );
  }

  late List<TipoObra> _tiposDeVer = _ler ? TipoObra.ver : _vista.tipos;

  @override
  Widget build(BuildContext context) => PalcoEnt(
    palco: _palco,
    child: OverlayPortal(
      controller: _porCima,
      overlayChildBuilder: (_) => _sobreTudo(),
      child: ClipRect(
        child: _janelaDoCal(
          _Cal.alto,
          FichaEnt(
            key: _ficha,
            palco: _palco,
            agenda: (id, capa) => lancamentos(id: id, capa: capa),
            edita: (id) => setState(() => _aberto = (tipo: null, origem: null, editando: id)),
            remove: _remove,
            fundo: _janelaDoCal(
              _Cal.baixo,
              Stack(
                fit: StackFit.expand,
                children: [
                  for (final l in const [true, false])
                    if (_montadas.contains(l)) _vistaDe(l),
                  if (_vazia)
                    Center(
                      child: _BotaoVazio(
                        aoTocar: (de) => adiciona(tipo: _vista.tipo, origem: de),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _sobreTudo() {
    final a = _aberto, v = _voando, av = _aviso;
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (a != null)
            AdicionarEnt(
              key: _janela,
              loja: loja,
              tipo: a.tipo,
              origem: a.origem,
              editando: a.editando,
              escolheImagem: s.escolheImagem,
              aoSumir: () => setState(() => _aberto = null),
              aoAbrir: (id) {
                final o = loja.get(id)!;
                if (!s.vista.tipos.contains(o.tipo)) s.vista = o.leitura ? VistaEnt.estante : VistaEnt.assistir;
                abre(id);
              },
              aoEntregar: _entrega,
            ),
          if (v != null)
            Entrega(
              key: ObjectKey(v.o),
              obra: v.o,
              capa: v.capa,
              prepara: () => _prepara(v.o),
              aoFim: () => _pousou(v.o),
            ),
          if (av != null)
            AvisoEntrou(
              key: ValueKey(_vezAviso),
              obra: av.o,
              texto: av.onde,
              aoDesfazer: av.desfaz,
              aoSumir: () => setState(() => _aviso = null),
            ),
        ],
      ),
    );
  }
}

class _BotaoVazio extends StatelessWidget {
  const _BotaoVazio({required this.aoTocar});
  final ValueChanged<Rect?> aoTocar;
  @override
  Widget build(BuildContext context) => Botao(
    rotulo: 'Adicionar',
    texto: 'Adicionar',
    altura: 48,
    tipo: TipoBotao.escuro,
    icone: const Icone(Icones.mais, tamanho: 20, cor: Color(0xffffffff)),
    aoTocar: () => aoTocar(retanguloGlobal(context)),
  );
}
