part of '../../../dados/anotacoes.dart';

/// Como a tabela estava antes de uma mudança. Listas e mapas são trocados
/// inteiros a cada mudança, então guardar é só guardar as referências.
class _Antes {
  _Antes(Tabela t, Iterable<Nota> notas)
    : colunas = t.colunas,
      linhas = t.linhas,
      filtros = t.filtros,
      ordem = t.ordem,
      contas = t.contas,
      grupo = t.grupo,
      notas = [for (final n in notas) (n, n.corpo['titulo'], n.props)];
  final List<Coluna> colunas;
  final List<String> linhas;
  final List<Filtro> filtros;
  final Ordem? ordem;
  final Map<String, Conta> contas;
  final String? grupo;
  final List<(Nota, Object?, Mapa)> notas;
}

/// O que uma coluna guardava em cada tipo que já teve.
class _Era {
  final por = <TipoColuna, (List<Opcao>, Formato?, Map<String, Object?>)>{};
  Map<String, Object?> saiu = const {};
}

final _passados = Expando<List<_Antes>>();
final _eras = <String, _Era>{};

const _coresOpcao = ['azul', 'verde', 'amarelo', 'lilas', 'coral', 'turquesa', 'rosa', 'grafite'];

extension TabelasDaLoja on LojaAnotacoes {
  void _guarda(Tabela t, [Iterable<Nota> notas = const []]) {
    final p = _passados[t] ??= [];
    p.add(_Antes(t, notas));
    if (p.length > 60) p.removeAt(0);
  }

  void _tabelaMudou(Tabela t, {Iterable<String> notas = const [], bool estrutura = true}) {
    t._vistas = null;
    if (estrutura) _suja(Colecoes.tabelas, t.id, ja: true);
    for (final n in notas) {
      _notas[n]?.corpo['mod'] = _agora;
      _suja(Colecoes.notas, n, ja: true);
    }
    sino(t.id).toca();
  }

  void _poeLinhas(Tabela t, List<String> l) {
    t.linhas = l;
    t._vistas = null;
    _suja(Colecoes.tabelas, t.id, ja: true);
  }

  bool podeDesfazer(Tabela t) => _passados[t]?.isNotEmpty ?? false;

  bool desfaz(Tabela t) {
    final p = _passados[t];
    if (p == null || p.isEmpty) return false;
    final a = p.removeLast();
    final sumiram = t.linhas.toSet().difference(a.linhas.toSet());
    t
      ..colunas = a.colunas
      ..linhas = a.linhas
      ..filtros = a.filtros
      ..ordem = a.ordem
      ..contas = a.contas
      ..grupo = a.grupo;
    for (final (n, titulo, props) in a.notas) {
      n.corpo['titulo'] = titulo;
      n.corpo['props'] = props;
      _notas[n.id] = n;
    }
    for (final id in sumiram) {
      _notas.remove(id);
      _suja(Colecoes.notas, id, ja: true);
    }
    _tabelaMudou(t, notas: [for (final x in a.notas) x.$1.id]);
    return true;
  }

  Tabela novaTabela({String nome = '', String? dono}) {
    final t = Tabela(
      novoId(),
      nome: nome,
      colunas: const [Coluna('nome', 'Nome', TipoColuna.nome, 260)],
      resto: {'nota': ?dono},
    );
    _tabelas[t.id] = t;
    _suja(Colecoes.tabelas, t.id, ja: true);
    return t;
  }

  List<Nota> linhasDe(Tabela t) => [for (final i in t.linhas) ?_notas[i]];

  /// As linhas filtradas e em ordem.
  List<Nota> vistasDe(Tabela t) {
    if (t._vistas case final v?) return v;
    var r = linhasDe(t);
    final fs = [for (final f in t.filtros) if (t.coluna(f.coluna) case final c?) (f, c)];
    if (fs.isNotEmpty) {
      r = [for (final n in r) if (t.novas.contains(n.id) || fs.every((x) => passaFiltro(n, x.$1, x.$2))) n];
    }
    if (t.ordem case final o? when t.coluna(o.coluna) != null) {
      final c = t.coluna(o.coluna)!;
      final k = [for (var i = 0; i < r.length; i++) (_chave(r[i], c), i, r[i])];
      k.sort((x, y) {
        final (a, i, _) = x;
        final (b, j, _) = y;
        if (a == null || b == null) return a == b ? i - j : (a == null ? 1 : -1);
        final q = a.runtimeType == b.runtimeType || (a is num && b is num) ? Comparable.compare(a, b) : '$a'.compareTo('$b');
        return q == 0 ? i - j : (o.sobe ? q : -q);
      });
      r = [for (final x in k) x.$3];
    }
    return t._vistas = r;
  }

  /// A página fechou: as linhas novas passam a obedecer aos filtros.
  void esqueceNovas(Tabela t) {
    if (t.novas.isEmpty) return;
    t.novas.clear();
    t._vistas = null;
  }

  Tabela? tabelaDe(Nota n) => _tabelas[n.base];

  Nota novaLinha(Tabela t, {Mapa props = const {}, int? onde, String titulo = ''}) {
    final p = {...props};
    for (final f in t.filtros) {
      final c = t.coluna(f.coluna);
      if (c == null || f.op != 'tem' || vazio(f.valor)) continue;
      if (!c.tipo.comOpcoes && c.tipo != TipoColuna.evento) continue;
      final l = _lista(f.valor);
      p[c.id] = c.tipo == TipoColuna.multi ? l : l.first;
    }
    _guarda(t);
    final n = Nota(novoId(), {
      'tipo': 'nota',
      'titulo': titulo,
      'base': t.id,
      'criada': _agora,
      'mod': _agora,
      'props': p,
      'doc': const [_paragrafo],
    });
    _notas[n.id] = n;
    t.novas.add(n.id);
    t.linhas = [...t.linhas]..insert((onde ?? t.linhas.length).clamp(0, t.linhas.length), n.id);
    _tabelaMudou(t, notas: [n.id]);
    return n;
  }

  void apagaLinhas(Tabela t, Set<String> ids) {
    final foram = [for (final i in ids) ?_notas[i]];
    _guarda(t, foram);
    for (final n in foram) {
      _colheDe(n);
      _notas.remove(n.id);
    }
    t.linhas = [for (final i in t.linhas) if (!ids.contains(i)) i];
    _tabelaMudou(t, notas: ids);
  }

  /// Põe a linha [id] antes de [antes], ou no fim.
  void moveLinha(Tabela t, String id, String? antes, {Mapa props = const {}}) {
    final n = _notas[id]!;
    _guarda(t, [if (props.isNotEmpty) n]);
    final l = [...t.linhas]..remove(id);
    final i = antes == null ? -1 : l.indexOf(antes);
    l.insert(i < 0 ? l.length : i, id);
    t.linhas = l;
    if (props.isNotEmpty) n.corpo['props'] = {...n.props, ...props};
    _tabelaMudou(t, notas: [if (props.isNotEmpty) id]);
  }

  void poe(Nota n, Coluna c, Object? v) {
    final t = _tabelas[n.base];
    if (t == null || c.tipo == TipoColuna.criada) return;
    _guarda(t, [n]);
    if (c.tipo == TipoColuna.nome) {
      n.corpo['titulo'] = v ?? '';
    } else {
      n.corpo['props'] = {...n.props, c.id: v}..removeWhere((_, v) => v == null);
    }
    _tabelaMudou(t, notas: [n.id], estrutura: false);
  }

  /// Muda a forma da tabela (vista, filtros, ordem, contas, nome). Com
  /// [guarda], dá para desfazer.
  void mudaTabela(Tabela t, void Function(Tabela t) f, {bool guarda = true, bool avisa = true}) {
    if (guarda) _guarda(t);
    f(t);
    avisa ? _tabelaMudou(t) : _suja(Colecoes.tabelas, t.id);
  }

  void mudaColuna(Tabela t, String id, Coluna Function(Coluna c) f, {bool guarda = true}) => mudaTabela(t, guarda: guarda, (t) {
    t.colunas = [for (final c in t.colunas) c.id == id ? f(c) : c];
  });

  Coluna novaColuna(Tabela t, TipoColuna tipo, {int? onde, String? nome}) {
    final c = Coluna(
      novoId(),
      nome ?? tipo.rotulo,
      tipo,
      tipo.largura,
      formato: tipo == TipoColuna.numero ? Formato.num : null,
      opcoes: tipo == TipoColuna.status
          ? [Opcao(novoId(), 'A fazer', 'grafite'), Opcao(novoId(), 'Fazendo', 'azul'), Opcao(novoId(), 'Feito', 'verde')]
          : const [],
    );
    mudaTabela(t, (t) => t.colunas = [...t.colunas]..insert(onde ?? t.colunas.length, c));
    return c;
  }

  void apagaColuna(Tabela t, String id) => mudaTabela(t, (t) {
    t.colunas = [for (final c in t.colunas) if (c.id != id) c];
    t.filtros = [for (final f in t.filtros) if (f.coluna != id) f];
    t.contas = {...t.contas}..remove(id);
    if (t.ordem?.coluna == id) t.ordem = null;
    if (t.grupo == id) t.grupo = null;
  });

  Opcao novaOpcao(Tabela t, String coluna, String nome) {
    final c = t.coluna(coluna)!;
    final o = Opcao(novoId(), nome, _coresOpcao[c.opcoes.length % _coresOpcao.length]);
    mudaColuna(t, coluna, (c) => c.copia(opcoes: [...c.opcoes, o]));
    return o;
  }

  void mudaOpcao(Tabela t, String coluna, String opcao, {String? nome, String? cor}) => mudaColuna(
    t,
    coluna,
    guarda: false,
    (c) => c.copia(opcoes: [for (final o in c.opcoes) o.id == opcao ? o.copia(nome: nome, cor: cor) : o]),
  );

  void apagaOpcao(Tabela t, String coluna, String opcao) {
    final com = [for (final n in linhasDe(t)) if (_lista(n.props[coluna]).contains(opcao)) n];
    _guarda(t, com);
    t.colunas = [
      for (final c in t.colunas)
        c.id == coluna ? c.copia(opcoes: [for (final o in c.opcoes) if (o.id != opcao) o]) : c,
    ];
    for (final n in com) {
      final v = n.props[coluna];
      n.corpo['props'] = {...n.props, coluna: v is List ? [for (final x in v) if (x != opcao) x] : null};
    }
    _tabelaMudou(t, notas: [for (final n in com) n.id]);
  }

  /// Troca o tipo aproveitando o que der. Voltando a um tipo que a coluna já
  /// teve, os valores de antes voltam junto; o que mudou no meio vale mais.
  void trocaTipo(Tabela t, String id, TipoColuna para) {
    final c = t.coluna(id)!, linhas = linhasDe(t);
    if (c.tipo == para || c.tipo == TipoColuna.nome) return;
    _guarda(t, linhas);
    final era = _eras['${t.id}/$id'] ??= _Era();
    final antes = {for (final n in linhas) n.id: n.props[id]};
    era.por[c.tipo] = (c.opcoes, c.formato, antes);

    var opcoes = para.comOpcoes ? [...c.opcoes] : <Opcao>[];
    Opcao acha(String nome) => opcoes.firstWhere(
      (o) => o.nome.toLowerCase() == nome.toLowerCase(),
      orElse: () {
        final o = Opcao(novoId(), nome, _coresOpcao[opcoes.length % _coresOpcao.length]);
        opcoes.add(o);
        return o;
      },
    );
    String emTexto(Nota n) {
      final v = valorDe(n, c);
      if (vazio(v)) return '';
      return switch (c.tipo) {
        TipoColuna.numero => numeroTexto(v as num?, Formato.puro),
        TipoColuna.evento || TipoColuna.caixa => valorTexto(v, c),
        _ when c.tipo.comOpcoes => valorTexto(v, c),
        _ => '$v',
      };
    }

    Object? converte(String s) {
      if (s.isEmpty) return null;
      if (para.comOpcoes) {
        final partes = para == TipoColuna.multi || c.tipo.comOpcoes ? s.split(RegExp(r'\s*,\s*')) : [s];
        final l = [for (final p in partes) if (p.isNotEmpty) acha(p).id];
        return para == TipoColuna.multi ? l : l.firstOrNull;
      }
      return switch (para) {
        TipoColuna.numero => leNumero(s),
        TipoColuna.nota => switch ((leNumero(s) ?? 0).round().clamp(0, 5)) {
          0 => null,
          final k => k,
        },
        TipoColuna.data => Quando.le(s) == null ? null : s,
        TipoColuna.evento => tiposEvento.values.where((e) => !e.fora && semAcento(e.nome) == semAcento(s)).firstOrNull?.chave,
        TipoColuna.caixa => RegExp(r'^(sim|true|x|1)$', caseSensitive: false).hasMatch(s) ? true : null,
        TipoColuna.foto => RegExp(r'^(/_blob|blob:|https?:|arquivo:|exemplo:)').hasMatch(s) ? s : null,
        TipoColuna.criada => null,
        _ => s,
      };
    }

    final novos = {for (final n in linhas) n.id: converte(emTexto(n))};
    var formato = para == TipoColuna.numero ? Formato.num : null;
    if (era.por[para] case (final ops, final fmt, final vs)?) {
      if (para.comOpcoes) {
        final troca = <String, String>{};
        final novas = <Opcao>[];
        for (final o in opcoes) {
          final x = ops.where((p) => p.id == o.id || p.nome.toLowerCase() == o.nome.toLowerCase()).firstOrNull;
          x == null ? novas.add(o) : troca[o.id] = x.id;
        }
        novos.updateAll((_, v) => v is List ? [for (final i in v) troca[i] ?? i] : troca[v] ?? v);
        opcoes = [...ops, ...novas];
      }
      formato = fmt ?? formato;
      for (final n in linhas) {
        if (vs.containsKey(n.id) && _igual(era.saiu[n.id], antes[n.id])) novos[n.id] = vs[n.id];
      }
    }
    era.saiu = novos;
    t.colunas = [
      for (final x in t.colunas)
        x.id == id
            ? Coluna(id, x.nome == x.tipo.rotulo ? para.rotulo : x.nome, para, x.largura, opcoes: opcoes, formato: formato, some: x.some, resto: x.resto)
            : x,
    ];
    t.filtros = [for (final f in t.filtros) if (f.coluna != id) f];
    t.contas = {...t.contas}..remove(id);
    for (final n in linhas) {
      n.corpo['props'] = {...n.props, id: novos[n.id]}..removeWhere((_, v) => v == null);
    }
    _tabelaMudou(t, notas: t.linhas);
  }
}

bool _igual(Object? a, Object? b) => a is List && b is List ? listEquals(a, b) : a == b;
