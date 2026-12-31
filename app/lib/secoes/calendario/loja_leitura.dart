part of '../../dados/calendario.dart';

/// O que o calendário lê das páginas, sem mudar nada além de quais calendários
/// aparecem e com que cor.
abstract class LeituraCalendario extends ChangeNotifier {
  LeituraCalendario(this.nucleo, this.obras);

  final Nucleo nucleo;
  final LojaEntretenimento? obras;
  bool _morta = false;

  void _guarda(String colecao, String id);
  void _guardaTabela(Tabela b);

  final _paginas = <String, Pagina>{};
  final _tabelas = <String, Tabela>{};

  /// Eventos que o servidor criou sem tabela: aparecem na agenda.
  final _soltos = <String>{};
  final _ajustes = <String, Object?>{};

  /// O que não deu certo ao guardar, para a tela dizer.
  final recado = ValueNotifier<String>('');
  bool carregada = false;

  /// Oferta criada pela última mudança numa vez só.
  MudarTodos? ultima;

  /// Sobe a cada mudança; quem guarda conta feita compara.
  int versao = 0;

  Future<void> carrega() async {
    Future<List<Documento>> tudo(String c) async {
      final r = <Documento>[];
      while (true) {
        final p = await nucleo.documentos.lista(c, depoisDe: r.lastOrNull?.id);
        r.addAll(p);
        if (p.length < 500) return r;
      }
    }

    final t = await tudo(Colecoes.tabelas), n = await tudo(Colecoes.notas);
    final s = await tudo(Colecoes.eventos);
    final a = await nucleo.documentos.le(Colecoes.ajustes, _ajuste);
    if (_morta) return;
    _tabelas.clear();
    _paginas.clear();
    _soltos.clear();
    for (final d in t.reversed) {
      _tabelas[d.id] = Tabela(d.id, _copia(d.corpo));
    }
    for (final d in n) {
      if (d.corpo['base'] is String) _paginas[d.id] = Pagina(d.id, _copia(d.corpo));
    }
    for (final d in s) {
      _paginas[d.id] = Pagina(d.id, _copia(d.corpo));
      _soltos.add(d.id);
    }
    _ajustes
      ..clear()
      ..addAll(a?.corpo ?? const {});
    carregada = true;
    _mudaram();
  }


  void _mudaram() {
    if (_morta) return;
    versao++;
    _memo.clear();
    _fixos = null;
    _viagens = null;
    notifyListeners();
  }

  // ---- calendários

  /// Na ordem em que nasceram; sem registro, por nome.
  List<Tabela> get _bases {
    final b = [for (final t in _tabelas.values) if (t.data != null) t]
      ..sort((p, q) {
        final r = '${p.corpo['criada'] ?? ''}'.compareTo('${q.corpo['criada'] ?? ''}');
        return r != 0 ? r : p.nome.compareTo(q.nome);
      });
    return b.isEmpty ? [agenda] : b;
  }

  Tabela? _virtual;

  /// A tabela onde caem as coisas criadas aqui. Sem nenhuma, uma nova, que só
  /// é gravada quando o primeiro evento entra nela.
  Tabela get agenda =>
      _tabelas['agenda'] ??
      _tabelas.values.where((t) => t.data != null).firstOrNull ??
      (_virtual ??= Tabela('agenda', {
        'nome': 'Agenda',
        'cor': 'azul',
        'cols': [
          {'id': 'nome', 'nome': 'Nome', 'tipo': 'nome', 'w': 260},
          {'id': 'quando', 'nome': 'Quando', 'tipo': 'data', 'w': 210},
          {'id': 'tipo', 'nome': 'Tipo de evento', 'tipo': 'evento', 'w': 170},
        ],
        'linhas': <Object?>[],
        'vista': 'tabela',
        'filtros': <Object?>[],
        'calc': <String, Object?>{},
      }));

  bool _ligadoFora(String id) => _ajustes['$id.ligado'] != false;

  List<Calendario> get calendarios => [
    for (final (i, b) in _bases.indexed)
      Calendario(b.id, b.nome.isEmpty ? 'Sem nome' : b.nome, b.cor ?? _paleta[i % 6], b.visivel, Origem.base),
    if (obras != null)
      Calendario('ent', 'Entretenimento', _ajustes['ent.cor'] as String? ?? 'coral', _ligadoFora('ent'), Origem.entretenimento),
    Calendario('fer', 'Feriados', _ajustes['fer.cor'] as String? ?? 'grafite', _ligadoFora('fer'), Origem.feriado),
  ];
  Calendario? calendario(String id) => calendarios.where((c) => c.id == id).firstOrNull;

  void _liga(String id, bool on) {
    final b = _base(id);
    if (b != null) {
      if (b.visivel == on) return;
      b.corpo['noCalendario'] = on;
      _guardaTabela(b);
    } else {
      _ajustes['$id.ligado'] = on;
      _guarda(Colecoes.ajustes, _ajuste);
    }
  }

  void liga(String id, bool on) {
    _liga(id, on);
    _mudaram();
  }

  /// Só este; de novo, todos.
  void so(String id) {
    final t = calendarios, ja = t.every((c) => c.ligado == (c.id == id));
    for (final c in t) {
      _liga(c.id, ja || c.id == id);
    }
    _mudaram();
  }

  void pinta(String id, String cor) {
    final b = _base(id);
    if (b != null) {
      b.corpo['cor'] = cor;
      _guardaTabela(b);
      for (final p in _paginas.values) {
        p.guardadas = null;
      }
    } else {
      _ajustes['$id.cor'] = cor;
      _guarda(Colecoes.ajustes, _ajuste);
    }
    _mudaram();
  }

  Object? ajuste(String chave) => _ajustes[chave];
  void poeAjuste(String chave, Object? v) {
    if (_ajustes[chave] == v) return;
    _ajustes[chave] = v;
    _guarda(Colecoes.ajustes, _ajuste);
  }

  Tabela? _base(String? id) => _tabelas[id] ?? (id == _virtual?.id ? _virtual : null);
  Tabela _baseDe(Pagina n) => _base(n.base) ?? agenda;
  Tabela? tabelaDe(Evento e) => e.pagina == null ? null : _baseDe(e.pagina!);

  /// A foto da página do evento: a capa, ou a da coluna de fotos da tabela.
  String? foto(Evento e) {
    final p = e.pagina, capa = p?.corpo['capa'];
    if (p == null) return null;
    if (capa is String && capa.isNotEmpty) return capa;
    final c = tabelaDe(e)?.colunas.where((c) => c.tipo == 'foto').firstOrNull, v = c == null ? null : p.props[c.id];
    return v is String && v.isNotEmpty ? v : null;
  }

  // ---- leitura

  bool _solto(Pagina n) => _soltos.contains(n.id);
  Quando? _quando(Pagina n) => Quando.le(_solto(n) ? n.corpo['quando'] : n.props[_baseDe(n).data?.id]);
  String _tipo(Pagina n) {
    final t = _solto(n) ? n.corpo['evento'] : n.props[_baseDe(n).tipo?.id];
    return t is String && t.isNotEmpty ? t : 'evento';
  }

  Evento _monta(
    Pagina n,
    Tabela b,
    String tipo, {
    String? id,
    required String d,
    String? h,
    String? df,
    String? hf,
    String? perna,
    int? idade,
    String? ocor,
    String? rep,
    bool? feito,
  }) {
    final t = tipoEvento(tipo), ini = minutos(h);
    final dura = h == null
        ? 0
        : hf != null
        ? math.max(0, (df != null ? entreDias(d, df) * 1440 : 0) + minutos(hf) - ini)
        : t.dura ?? 60;
    return Evento(
      id: id ?? n.id,
      pagina: n,
      cal: b.id,
      tipo: tipo,
      titulo: n.titulo,
      d: d,
      h: h,
      df: df,
      hf: hf,
      ini: ini,
      dura: dura,
      cor: n.cor ?? (tipo == 'evento' ? _corBase[b.id] ?? 'azul' : t.cor),
      ev: n.ev,
      feito: feito ?? n.feito,
      perna: perna,
      idade: idade,
      ocor: ocor,
      rep: rep,
    );
  }

  Map<String, String>? _cores;
  Map<String, String> get _corBase => _cores ??= {for (final c in calendarios) c.id: c.cor};

  bool _variavel(Pagina n, String tipo) => tipo == 'aniversario' || (tipo != 'viagem' && n.repete != null);

  /// As vezes de uma página entre [a] e [z].
  List<Evento> _de(Pagina n, String a, String z) {
    final v = _quando(n);
    if (v == null) return const [];
    final b = _baseDe(n), tipo = _tipo(n);
    bool cabe(Evento e) => e.d.compareTo(z) <= 0 && e.ultimoDia.compareTo(a) >= 0;
    if (!_variavel(n, tipo)) {
      return [for (final e in n.guardadas ??= _semRegra(n, b, tipo, v)) if (cabe(e)) e];
    }
    final s = <Evento>[];
    if (tipo == 'aniversario') {
      final nasceu = num.tryParse('${n.ev['nasceu'] ?? ''}')?.toInt() ?? 0;
      for (var y = ano(a); y <= ano(z); y++) {
        final d = '$y${v.d.substring(4)}';
        s.add(
          _monta(
            n,
            b,
            tipo,
            id: '${n.id}:$y',
            d: d.endsWith('02-29') && diasNoMes('$y-02') < 29 ? '$y-02-28' : d,
            idade: nasceu != 0 ? y - nasceu : null,
          ),
        );
      }
    } else {
      final r = n.rep!, q = n.repete!;
      final vao = v.df != null ? entreDias(v.d, v.df!) : 0;
      final muda = _mapaDe(r['muda']);
      final fora = _lista(r['fora']), feitos = _lista(r['feitos']);
      final dias = {...vezes(q, v.d, mais(a, -vao), z), ...muda.keys};
      for (final o in dias) {
        if (fora.contains(o)) continue;
        final m = muda[o];
        final x = m is Map
            ? Quando.deMapa(m)
            : Quando(o, h: v.h, hf: v.hf, df: vao != 0 ? mais(o, vao) : null);
        s.add(
          _monta(
            n,
            b,
            tipo,
            id: '${n.id}:$o',
            d: x.d,
            h: x.h,
            df: x.df,
            hf: x.hf,
            ocor: o,
            rep: q,
            feito: feitos.contains(o),
          ),
        );
      }
    }
    return [for (final e in s) if (cabe(e)) e];
  }

  List<Evento> _semRegra(Pagina n, Tabela b, String tipo, Quando v) {
    if (tipo != 'viagem') return [_monta(n, b, tipo, d: v.d, h: v.h, df: v.df, hf: v.hf)];
    String? x(String k) => n.ev[k] is String && n.ev[k] != '' ? n.ev[k]! as String : null;
    return [
      _monta(n, b, tipo, id: '${n.id}:ida', perna: 'ida', d: v.d, h: v.h, hf: v.h != null ? x('chega') : null),
      // só a hora: volta no mesmo dia
      if (v.df != null || v.hf != null)
        _monta(
          n,
          b,
          tipo,
          id: '${n.id}:volta',
          perna: 'volta',
          d: v.df ?? v.d,
          h: v.hf,
          hf: v.hf != null ? x('voltaChega') : null,
        ),
    ];
  }


  final _memo = <String, List<Evento>>{};

  /// O que não se repete, por dia de começo; o que se repete vai à parte.
  List<Evento>? _fixos;
  List<int> _numeros = const [];
  final _variaveis = <Pagina>[];
  int _maiorVao = 0;

  void _indexa() {
    _cores = null;
    _variaveis.clear();
    _maiorVao = 0;
    final ligados = {for (final c in calendarios) if (c.ligado) c.id};
    final r = <Evento>[];
    for (final n in _paginas.values) {
      if (!ligados.contains(_baseDe(n).id)) continue;
      final v = _quando(n);
      if (v == null) continue;
      final tipo = _tipo(n);
      if (_variavel(n, tipo)) {
        _variaveis.add(n);
      } else {
        r.addAll(n.guardadas ??= _semRegra(n, _baseDe(n), tipo, v));
      }
    }
    if (obras != null && ligados.contains('ent')) {
      for (final o in obras!.obras) {
        final e = _lancamento(o);
        if (e != null) r.add(e);
      }
    }
    r.sort(Evento.compara);
    for (final e in r) {
      if (e.df != null) _maiorVao = math.max(_maiorVao, entreDias(e.d, e.df!));
    }
    _fixos = r;
    _numeros = [for (final e in r) numeroDia(e.d)];
  }

  Evento? _lancamento(Titulo o) {
    final p = o.prox;
    if (p == null || o.estado == Estado.fora || (o.estado == Estado.sugestao && !o.avisar)) return null;
    return Evento(
      id: 'ent:${o.id}',
      cal: 'ent',
      tipo: 'lancamento',
      titulo: o.titulo,
      txt: p.texto,
      obra: o,
      d: escreveDia(p.data),
      cor: _ajustes['ent.cor'] as String? ?? 'coral',
    );
  }

  /// Tudo que passa por algum dia de [a] até [z], em ordem.
  List<Evento> entre(String a, String z) {
    final k = '$a$z', g = _memo[k];
    if (g != null) return g;
    if (_fixos == null) _indexa();
    final r = <Evento>[];
    final na = numeroDia(a), nz = numeroDia(z);
    var i = _primeiro(na - _maiorVao);
    for (; i < _numeros.length && _numeros[i] <= nz; i++) {
      final e = _fixos![i];
      if (_numeros[i] >= na || e.ultimoDia.compareTo(a) >= 0) r.add(e);
    }
    for (final n in _variaveis) {
      r.addAll(_de(n, a, z));
    }
    if (_ligadoFora('fer')) {
      final cor = _ajustes['fer.cor'] as String? ?? 'grafite';
      for (var y = ano(a); y <= ano(z); y++) {
        for (final (d, t) in feriados(y)) {
          if (d.compareTo(a) >= 0 && d.compareTo(z) <= 0) {
            r.add(Evento(id: 'fer:$d', cal: 'fer', tipo: 'feriado', titulo: t, d: d, cor: cor));
          }
        }
      }
    }
    r.sort(Evento.compara);
    // as contas guardadas não crescem sem fim enquanto se rola o tempo
    if (_memo.length > 400) _memo.clear();
    return _memo[k] = r;
  }

  int _primeiro(int n) {
    var a = 0, b = _numeros.length;
    while (a < b) {
      final m = (a + b) >> 1;
      _numeros[m] < n ? a = m + 1 : b = m;
    }
    return a;
  }

  List<Evento> dia(String d) => entre(d, d);

  /// As viagens que ainda estão em curso entre [a] e [z].
  List<Estada> estadas(String a, String z) => [
    for (final e in _viagens ??= [
      for (final n in _paginas.values)
        if (_tipo(n) == 'viagem' && _baseDe(n).visivel)
          if (_quando(n) case Quando(:final d, df: final df?)) Estada(n.id, n.titulo, d, df, n.cor ?? 'azul'),
    ])
      if (e.d.compareTo(z) <= 0 && e.df.compareTo(a) >= 0) e,
  ];
  List<Estada>? _viagens;

  /// O evento de um id (de vez ou de página), ou nulo se não existe mais.
  Evento? evento(String? id) {
    if (id == null) return null;
    if (id.startsWith('fer:')) return dia(id.substring(4)).where((e) => e.id == id).firstOrNull;
    if (id.startsWith('ent:')) {
      final o = obras?.get(id.substring(4));
      return o == null ? null : _lancamento(o);
    }
    final i = id.indexOf(':'), nid = i < 0 ? id : id.substring(0, i), x = i < 0 ? null : id.substring(i + 1);
    final n = _paginas[nid];
    if (n == null) return null;
    _cores = null;
    final v = _quando(n);
    if (v == null) return null;
    final diaX = x != null && RegExp(r'^\d{4}-').hasMatch(x), hoje = Agora.hoje;
    if (n.repete != null && _variavel(n, _tipo(n)) && _tipo(n) != 'aniversario' && (x == null || diaX)) {
      final q = x ?? v.d;
      final m = _mapaDe(n.rep!['muda'])[q];
      final d = m is Map ? m['d']! as String : q;
      return _de(n, d, d).where((e) => e.id == '$nid:$q').firstOrNull ??
          (x != null ? null : _de(n, hoje, mais(hoje, 400)).firstOrNull);
    }
    if (diaX) return evento(nid); // deixou de repetir
    final y = x != null && RegExp(r'^\d{4}$').hasMatch(x) ? x : null;
    final s = _de(n, y != null ? '$y-01-01' : '${hoje.substring(0, 4)}-01-01', y != null ? '$y-12-31' : '2040-12-31');
    return s.where((e) => e.id == id).firstOrNull ??
        (x != null ? null : _de(n, hoje, '2040-12-31').firstOrNull) ??
        _de(n, '1900-01-01', '2100-12-31').where((e) => e.id == id || e.nid == id).firstOrNull;
  }

  List<Evento> busca(String q) {
    final k = _plano(q.trim());
    if (k.isEmpty) return const [];
    final hoje = Agora.hoje;
    return [
      for (final e in entre(mais(hoje, -400), mais(hoje, 400)))
        if (_plano('${e.titulo} ${e.t.nome} ${e.ev.values.map((v) => v is List ? v.join(',') : '$v').join(' ')}').contains(k)) e,
    ];
  }

  static const _com = 'áàâãäéèêëíìîïóòôõöúùûüçñ', _sem = 'aaaaaeeeeiiiiooooouuuucn';
  static String _plano(String s) => s
      .toLowerCase()
      .replaceAllMapped(RegExp('[$_com]'), (m) => _sem[_com.indexOf(m[0]!)]);

  /// O próximo com hora que ainda não acabou.
  Evento? get proximo {
    final hoje = Agora.hoje, m = Agora.minuto;
    return entre(hoje, mais(hoje, 30))
        .where((e) => !e.dia && !e.feito && (e.d.compareTo(hoje) > 0 || e.ini + e.dura > m))
        .firstOrNull;
  }

  /// O que passou sem ser feito e ainda espera. Do que se repete, só a última vez.
  List<Evento> get pendentes {
    final hoje = Agora.hoje, m = <String, Evento>{};
    for (final e in entre(mais(hoje, -45), mais(hoje, -1))) {
      if (!e.fixo && !e.feito && const {'conta', 'lembrete', 'prazo', 'compras', 'encomenda'}.contains(e.tipo)) {
        m[e.nid!] = e;
      }
    }
    return [...m.values];
  }

  /// O primeiro parágrafo da página.
  String texto(Evento e) {
    for (final q in e.pagina?.blocos ?? const []) {
      if (q is Map && q['type'] == 'paragraph' && textoDoBloco(q).trim().isNotEmpty) return textoDoBloco(q);
    }
    return '';
  }

  Titulo? obra(Evento e) => e.obra ?? (e.ev['obra'] is String ? obras?.get(e.ev['obra']! as String) : null);

  /// As outras colunas da tabela que têm valor, para eventos de tabelas da pessoa.
  List<({String nome, String txt, String tipo})> propriedades(Evento e) {
    final n = e.pagina;
    if (n == null || _solto(n)) return const [];
    final b = _baseDe(n);
    return [
      for (final c in b.colunas)
        if (c.id != b.data?.id && !const {'nome', 'foto', 'evento', 'criada'}.contains(c.tipo))
          if (_valor(n.props[c.id], c) case final t when t.isNotEmpty) (nome: c.nome, txt: t, tipo: c.tipo),
    ];
  }

  static String _valor(Object? v, Coluna c) {
    if (v == null || v == '' || v == false || (v is List && v.isEmpty)) return '';
    switch (c.tipo) {
      case 'numero':
        final n = num.tryParse('$v');
        if (n == null) return '$v';
        final f = c.corpo['fmt'];
        if (f == 'puro') return '$n'.replaceAll('.', ',');
        final t = reais(n).substring(3);
        if (f == 'real') return 'R\$\u00a0${n % 1 == 0 ? t.substring(0, t.length - 3) : t}';
        return '${t.replaceFirst(RegExp(r',?0+$'), '')}${f == 'pct'
            ? '%'
            : f == 'km'
            ? ' km'
            : ''}';
      case 'data':
        final q = Quando.le(v);
        return q == null ? '' : '${dataLonga(q.d)}${q.h != null ? ', ${horaTexto(q.h)}' : ''}';
      case 'selecao' || 'multi' || 'status':
        final o = [for (final x in _lista(c.corpo['opc'])) if (x is Map) x];
        return [
          for (final i in v is List ? v : [v]) ?o.where((x) => x['id'] == i).firstOrNull?['nome'],
        ].join(', ');
      case 'caixa':
        return 'Sim';
      case 'nota':
        return '★' * ((num.tryParse('$v') ?? 0).round());
      case 'link':
        return '$v'.replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
      default:
        return '$v';
    }
  }
}

Mapa _copia(Mapa m) => (jsonDecode(jsonEncode(m)) as Map).cast<String, Object?>();

Mapa _mapaDe(Object? v) => v is Map ? v.cast<String, Object?>() : {};

List<Object?> _lista(Object? v) => v is List ? v : const [];
