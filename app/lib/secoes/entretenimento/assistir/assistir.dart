import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../palco.dart';
import '../pele.dart';
import 'aviso.dart';
import 'cartao.dart';
import 'fileira.dart';
import 'generos.dart';
import 'novidades.dart';
import 'recomenda.dart';
import 'tira_generos.dart';
import 'voos.dart';

/// Filmes, séries e animes: novidades em cima, o que estou vendo, Descobrir,
/// a minha lista e os terminados.
class Assistir extends StatefulWidget {
  const Assistir({super.key, required this.tipos});
  final List<TipoObra> tipos;

  @override
  State<Assistir> createState() => AssistirState();
}

/// Uma obra que acabou de terminar: espera a nota antes de mudar de fileira.
class _Saindo {
  _Saindo(this.antes);
  final Foto antes;
  Timer? relogio;
}

class AssistirState extends State<Assistir> with TickerProviderStateMixin implements DonoDoCartao {
  final rolagem = ScrollController();
  final _novidades = GlobalKey<NovidadesState>();
  final _aviso = GlobalKey<AvisoEntState>();
  final _fileiras = {
    for (final k in ['ass', 'alta', 'novos', 'base', 'lista', 'vi']) k: GlobalKey<FileiraState>(),
  };
  @override
  final Voos voos = Voos();
  // 0 e 1: a barra de cima foge; 2 em diante: as partes entram em cadeia
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 300),
    Transicao(duracao: 200, curva: curvaEase),
    for (var i = 0; i < 9; i++) Transicao(duracao: 480, valor: 1),
  ]);

  LojaEntretenimento? _loja;
  VoidCallback? _solta;
  final _fotos = <String, Foto>{};
  final _recentes = <String>[];
  final _saindo = <String, _Saindo>{};
  final _escondidos = <String>{};
  String _genero = '';
  Size _area = Size.zero;
  bool _foge = false;
  double _s0 = 0;
  final _busca = GlobalKey();

  List<ItemFileira> _ass = const [], _alta = const [], _novos = const [], _base = const [], _lista = const [], _vi = const [];
  List<Genero> _generos = const [];
  String _nomeAlta = 'Em alta';

  @override
  void initState() {
    super.initState();
    rolagem.addListener(_rolou);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = Palco.de(context).loja;
    if (l == _loja) return;
    _solta?.call();
    _loja = l;
    final a = l.ouve(_mudou);
    l.addListener(_talvezLeu);
    _solta = () {
      a();
      l.removeListener(_talvezLeu);
    };
    _lembra();
    _conta();
  }

  @override
  void didUpdateWidget(Assistir oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tipos == widget.tipos) return;
    _genero = '';
    _aviso.currentState?.esconde();
    unawaited(rolaAte(rolagem, 0, seco: calmo(context)));
    for (final f in _fileiras.values) {
      f.currentState?.inicio(seco: true);
    }
    _conta();
  }

  void _lembra() {
    _fotos
      ..clear()
      ..addEntries(_loja!.lista(TipoObra.ver).map((o) => MapEntry(o.id, o.foto)));
  }

  // a coleção inteira foi relida
  int _lidas = -1;
  void _talvezLeu() {
    if (_loja!.obras.length == _lidas) return;
    if (_lidas <= 0) _lembra();
    _conta();
    if (mounted) setState(() {});
  }

  void _mudou(String id, Que que) {
    final o = _loja!.get(id);
    if (o != null && !TipoObra.ver.contains(o.tipo)) return;
    final antes = _fotos[id];
    if (o == null) {
      _fotos.remove(id);
      _esqueceSaindo(id);
    } else {
      if (o.estado != Estado.fim || !_saindo.containsKey(id)) _fotos[id] = o.foto;
      if (que == Que.fim && antes != null && antes.estado == Estado.andamento && _ass.any((x) => x.o.id == id)) {
        _esqueceSaindo(id);
        _saindo[id] = _Saindo(antes);
        _parteEm(id, 7000);
      } else if (o.estado != Estado.fim) {
        _esqueceSaindo(id);
      }
    }
    if (que == Que.novo || que == Que.status) {
      _recentes
        ..remove(id)
        ..add(id);
    }
    _conta();
    if (mounted) setState(() {});
  }

  void _esqueceSaindo(String id) => _saindo.remove(id)?.relogio?.cancel();

  // ---- o que vai em cada fileira
  List<Titulo> _porRecente(List<Titulo> l) {
    if (_recentes.isEmpty) return l;
    final p = {for (final (i, id) in _recentes.indexed) id: i};
    return [
      for (final id in _recentes.reversed) ...l.where((o) => o.id == id),
      for (final o in l) if (!p.containsKey(o.id)) o,
    ];
  }

  void _conta() {
    final loja = _loja!, t = widget.tipos, r = Recomenda(loja, t);
    List<ItemFileira> so(Iterable<Titulo> l) => [for (final o in l) (o: o, por: null)];
    _lidas = loja.obras.length;
    _generos = [
      for (final g in generos)
        if (g.id.isEmpty ? r.todos.isNotEmpty : r.todos.any((o) => g.tem(o.genero))) g,
    ];
    if (!_generos.any((g) => g.id == _genero)) _genero = '';
    final g = _generos.where((g) => g.id == _genero).firstOrNull ?? generos.first;
    final acervo = r.acervo(g), poucos = _genero.isNotEmpty && acervo.length <= 4;
    _nomeAlta = poucos
        ? '${g.nome} para você'
        : 'Em alta${_genero.isEmpty ? '' : ' em ${g.nome.toLowerCase()}'}';
    _alta = so(poucos ? acervo : r.emAlta(g));
    _novos = so(poucos ? const [] : r.novos(g));
    _base = poucos ? const [] : r.baseado(g);

    final velhos = _ass, ass = _porRecente(loja.lista(t, const [Estado.andamento]));
    for (final id in _saindo.keys) {
      final o = loja.get(id), i = velhos.indexWhere((x) => x.o.id == id);
      if (o != null && t.contains(o.tipo)) ass.insert(i < 0 ? ass.length : math.min(i, ass.length), o);
    }
    _ass = so(ass);
    _lista = so(_porRecente(loja.lista(t, const [Estado.fila])));
    final fim = [for (final o in loja.lista(t, const [Estado.fim])) if (!_saindo.containsKey(o.id)) o];
    final ordem = {for (final (i, o) in fim.indexed) o.id: i};
    fim.sort((a, b) {
      final d = (b.fim ?? DateTime(0)).compareTo(a.fim ?? DateTime(0));
      return d != 0 ? d : ordem[a.id]! - ordem[b.id]!;
    });
    _vi = so(_porRecente(fim));
  }

  // ---- terminou: fica um tempo no lugar para receber a nota e só então vai para Terminados
  void _parteEm(String id, int ms) {
    final s = _saindo[id];
    if (s == null) return;
    s.relogio?.cancel();
    s.relogio = Timer(Duration(milliseconds: ms), () {
      if (!mounted) return;
      TickerMode.valuesOf(context).enabled ? _parte(id) : _parteEm(id, 2400);
    });
  }

  @override
  void deuNota(String id) => _parteEm(id, 440);

  void _parte(String id) {
    final s = _saindo.remove(id), o = _loja!.get(id);
    if (s == null || o == null) return;
    final de = _fileiras['ass']!.currentState?.lugarDe(id);
    _escondidos.add(id);
    _recentes
      ..remove(id)
      ..add(id);
    setState(_conta);
    _viaja(o, de, TipoCartao.assistindo, 'vi', 'Em Terminados', _vi.length, () {
      final f = s.antes;
      final volta = _fileiras['vi']!.currentState?.lugarDe(id);
      _loja!.restaura(id, f);
      _voltaPara(o, volta, TipoCartao.terminados, 'ass');
    });
  }

  @override
  void naLista(String id, PartidaState de) {
    final loja = _loja!, o = loja.get(id)!, era = o.estado, poe = era != Estado.fila;
    final tipo = switch (de.cena) { true => TipoCartao.lista, _ => TipoCartao.descobrir };
    final lugar = poe ? de.lugar : null;
    if (poe) _escondidos.add(id);
    loja.estado(id, poe ? Estado.fila : Estado.sugestao);
    if (!poe) {
      voos.fim(id);
      _aviso.currentState?.mostra(
        Recado(
          obra: o,
          texto: 'Fora da Minha lista',
          conta: _lista.length,
          aoIr: () => _mostraFila('lista', null),
          aoDesfazer: () => loja.estado(id, Estado.fila),
        ),
      );
      return;
    }
    _viaja(o, lugar, tipo, 'lista', 'Na Minha lista', _lista.length, () => loja.estado(id, era));
  }

  static TipoCartao _tipoDa(String fila) => switch (fila) {
    'ass' => TipoCartao.assistindo,
    'lista' => TipoCartao.lista,
    'vi' => TipoCartao.terminados,
    _ => TipoCartao.descobrir,
  };
  static bool _larga(String fila) => const ['ass', 'novos', 'lista'].contains(fila);

  Widget _rosto(Titulo o, TipoCartao tipo, bool largo, double w) =>
      RostoCartao(obra: o, tipo: tipo, largo: largo, w: w);

  Rect? get _janela => retanguloGlobal(context);
  bool _avista(Rect? r, [double m = .45]) {
    final j = _janela;
    if (r == null || j == null) return false;
    return r.left + r.width * .4 < j.right &&
        r.left > j.left - r.width * .4 &&
        r.top + r.height * m < j.bottom &&
        r.top > j.top - r.height * .3;
  }

  /// Leva o cartão até a fileira [para]; se ela não está à vista, até o aviso.
  /// A página nunca rola sozinha.
  void _viaja(Titulo o, Rect? de, TipoCartao tipoDe, String para, String texto, int n, VoidCallback desfaz) {
    final seco = calmo(context), sai = !seco && _avista(de) ? de : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _escondidos.remove(o.id);
      final alvo = _fileiras[para]!.currentState?.lugarDe(o.id);
      final la = sai != null && _avista(alvo, .6);
      if (la) {
        voos.leva(_voo(o, sai, tipoDe, alvo!, para));
      } else {
        voos.fim(o.id);
      }
      if (la && tipoDe != TipoCartao.assistindo) return;
      final a = _aviso.currentState!;
      a.mostra(
        Recado(
          obra: o,
          texto: texto,
          conta: n,
          comCapa: sai != null && !la,
          aoIr: () => _mostraFila(para, o.id),
          aoDesfazer: desfaz,
        ),
      );
      if (sai == null || la) return;
      a.capaPronta = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = a.lugarDaCapa;
        if (!mounted || c == null) return a.pousou();
        voos.leva(
          Voo(
            o.id,
            de: sai,
            para: c,
            raio: (sai.width > sai.height ? 14 : 12, 5),
            fixo: true,
            sai: _rosto(o, tipoDe, sai.width > sai.height, sai.width),
            chega: Capa(o, raio: 5),
            aoFim: a.pousou,
          ),
        );
      });
      WidgetsBinding.instance.scheduleFrame();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Voo _voo(Titulo o, Rect de, TipoCartao tipoDe, Rect para, String fila) => Voo(
    o.id,
    de: de,
    para: para,
    fila: _tipoDa(fila),
    raio: (de.width > de.height ? 14 : 12, _larga(fila) ? 14 : 12),
    sai: _rosto(o, tipoDe, de.width > de.height, de.width),
    chega: _rosto(o, _tipoDa(fila), _larga(fila), para.width),
  );

  void _voltaPara(Titulo o, Rect? de, TipoCartao tipoDe, String fila) {
    if (calmo(context) || !_avista(de)) return;
    _escondidos.add(o.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _escondidos.remove(o.id);
      if (!mounted) return;
      final alvo = _fileiras[fila]!.currentState?.lugarDe(o.id);
      _avista(alvo) ? voos.leva(_voo(o, de!, tipoDe, alvo!, fila)) : voos.fim(o.id);
    });
  }

  @override
  bool chegando(TipoCartao fila, String id) {
    final v = voos[id];
    if (v?.fila != null && v!.fila == fila) return true;
    return _escondidos.contains(id) &&
        (fila == TipoCartao.lista || fila == TipoCartao.terminados || fila == TipoCartao.assistindo);
  }

  void _mostraFila(String k, String? id) {
    final f = _fileiras[k]!.currentState, r = retanguloGlobal(f?.context), j = _janela;
    if (f == null || r == null || j == null) return;
    f.inicio(seco: calmo(context));
    unawaited(rolaAte(rolagem, rolagem.offset + r.center.dy - j.center.dy, seco: calmo(context)));
  }

  /// Uma obra nova vai chegar voando: leva a página até a fileira dela, abre o
  /// lugar e devolve onde pousar. [pousa] a mostra.
  Future<Rect?> espera(String id) async {
    final o = _loja!.get(id);
    final k = switch (o?.estado) { Estado.andamento => 'ass', Estado.fim => 'vi', Estado.fila => 'lista', _ => null };
    if (k == null) return null;
    _aviso.currentState?.esconde();
    _escondidos.add(id);
    voos.fim(id);
    setState(() {});
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return null;
    final seco = calmo(context), f = _fileiras[k]!.currentState, r = retanguloGlobal(f?.context), j = _janela;
    if (f == null || r == null || j == null) return null;
    f.inicio(seco: seco);
    await rolaAte(rolagem, rolagem.offset + r.center.dy - j.center.dy, seco: seco);
    if (!mounted) return null;
    await WidgetsBinding.instance.endOfFrame;
    return mounted ? f.lugarDe(id) : null;
  }

  void pousa(String id) {
    _escondidos.remove(id);
    voos.fim(id);
    if (mounted) setState(() {});
  }

  /// Volta ao alto da página.
  void inicio() => rolagem.hasClients ? rolaAte(rolagem, 0, seco: calmo(context)) : null;

  /// A vista acabou de aparecer.
  void entra() {
    if (calmo(context)) return;
    _novidades.currentState?.entra();
    for (var i = 1; i < 9; i++) {
      _t.troca(i + 2, 1, duracao: 480, atraso: 120.0 + i * 60, curva: curvaTe, de: 0);
    }
  }

  void _rolou() {
    final s = rolagem.offset;
    if ((s - _s0).abs() <= 6) return;
    final foge = s > _s0 && s > Novidades.alturaPara(_area) - 60 && !_naBusca;
    _s0 = s;
    if (foge == _foge) return;
    _foge = foge;
    _t
      ..vai(0, foge ? 1 : 0, seco: calmo(context))
      ..vai(1, foge ? 1 : 0, seco: calmo(context));
  }

  bool get _naBusca {
    final f = FocusManager.instance.primaryFocus?.context, b = _busca.currentContext;
    if (f == null || b == null) return false;
    var dentro = false;
    f.visitAncestorElements((e) => !(dentro = e == b));
    return dentro;
  }

  @override
  void dispose() {
    _solta?.call();
    for (final s in _saindo.values) {
      s.relogio?.cancel();
    }
    _t.dispose();
    rolagem.dispose();
    voos.dispose();
    super.dispose();
  }

  Widget _fila(String k, String titulo, List<ItemFileira> itens, {bool conta = false, bool pequena = false}) => Fileira(
    key: _fileiras[k],
    titulo: titulo,
    itens: itens,
    tipo: _tipoDa(k),
    largo: _larga(k),
    largura: _area.width,
    dono: this,
    conta: conta,
    pequena: pequena,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _area = c.biggest;
      final partes = <(String, Widget)>[
        ('nov', Novidades(key: _novidades, tipos: widget.tipos, area: _area, rolagem: rolagem)),
        if (_ass.isNotEmpty) ('ass', _fila('ass', 'Assistindo', _ass, conta: true)),
        if (_generos.isNotEmpty) ...[
          (
            'des',
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 38, 28, 0),
              child: Semantics(
                header: true,
                child: Text('Descobrir', style: figtree(24, peso: 800, espaco: -.02, altura: 1.2)),
              ),
            ),
          ),
          (
            'gen',
            TiraGeneros(
              generos: _generos,
              escolhido: _genero,
              largura: _area.width,
              aoEscolher: (g) {
                if (g == _genero) return;
                for (final k in ['alta', 'novos', 'base']) {
                  _fileiras[k]!.currentState?.inicio(seco: true);
                }
                setState(() {
                  _genero = g;
                  _conta();
                });
              },
            ),
          ),
        ],
        if (_alta.isNotEmpty) ('alta', _fila('alta', _nomeAlta, _alta, pequena: true)),
        if (_novos.isNotEmpty) ('novos', _fila('novos', 'Novos', _novos, pequena: true)),
        if (_base.isNotEmpty) ('base', _fila('base', 'Baseado no que você viu', _base, pequena: true)),
        if (_lista.isNotEmpty) ('lista', _fila('lista', 'Minha lista', _lista)),
        if (_vi.isNotEmpty) ('vi', _fila('vi', 'Terminados', _vi)),
      ];
      const ordem = ['nov', 'ass', 'des', 'gen', 'alta', 'novos', 'base', 'lista', 'vi'];
      return Stack(
        fit: StackFit.expand,
        children: [
          Flip<(String, Widget)>(
            itens: partes,
            id: (p) => p.$1,
            versao: _genero,
            sobe: 0,
            cadeia: 0,
            item: (_, p) => p.$1 == 'nov'
                ? p.$2
                : Movido(
                    repinta: _t,
                    opacidade: () => _t[2 + ordem.indexOf(p.$1)].clamp(0, 1),
                    transforma: (_) => Matrix4.translationValues(0, 26 * (1 - _t[2 + ordem.indexOf(p.$1)]), 0),
                    child: p.$2,
                  ),
            monta: (_, filhos) => SingleChildScrollView(
              controller: rolagem,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [...filhos, const SizedBox(height: 40)],
              ),
            ),
          ),
          Positioned(
            right: 24,
            top: 18,
            child: Movido(
              repinta: _t,
              opacidade: () => 1 - _t[1].clamp(0, 1),
              transforma: (_) => Matrix4.translationValues(0, -70 * _t[0], 0),
              child: Row(
                key: _busca,
                spacing: 8,
                children: [
                  const _BotaoCalendario(),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Color.fromRGBO(255, 255, 255, .72),
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                      boxShadow: [BoxShadow(color: Color.fromRGBO(10, 12, 20, .2), offset: Offset(0, 2), blurRadius: 10)],
                    ),
                    child: BuscaEnt(palco: Palco.de(context)),
                  ),
                ],
              ),
            ),
          ),
          CamadaVoos(voos: voos, rolagem: rolagem),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Center(child: AvisoEnt(key: _aviso)),
          ),
        ],
      );
    },
  );
}

class _BotaoCalendario extends StatelessWidget {
  const _BotaoCalendario();
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Calendário',
    escala: .97,
    aoTocar: () => Palco.de(context).lancamentos(),
    construtor: (_, c) => Container(
      height: 36,
      padding: const EdgeInsets.only(left: 12, right: 15),
      decoration: BoxDecoration(
        color: Color.fromRGBO(255, 255, 255, c.apontado ? 1 : .72),
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [BoxShadow(color: Color.fromRGBO(10, 12, 20, .2), offset: Offset(0, 2), blurRadius: 10)],
      ),
      child: Row(
        spacing: 8,
        children: [
          const Icone(Icones.calendario, tamanho: 19, traco: 1.9, cor: Cores.tinta),
          Text('Calendário', style: figtree(14, peso: 600)),
        ],
      ),
    ),
  );
}

/// A busca comum às duas telas: o resultado abre a ficha.
class BuscaEnt extends StatelessWidget {
  const BuscaEnt({super.key, required this.palco});
  final Palco palco;

  @override
  Widget build(BuildContext context) => CampoBusca(
    rotulo: 'Buscar no Entretenimento',
    resultados: (q) => q.trim().isEmpty
        ? const []
        : [
            for (final o in palco.loja.obras.where((o) => o.estado != Estado.fora && casaCom(o, q)).take(6))
              ResultadoBusca(
                titulo: o.titulo,
                sub: '${o.tipo.nome} · ${o.parada}',
                capa: SizedBox(height: 48, child: Capa(o, raio: 5)),
                aoEscolher: (r) => palco.abre(o.id, lugar: r),
              ),
          ],
  );
}
