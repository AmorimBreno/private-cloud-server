part of '../../../dados/anotacoes.dart';

enum TipoColuna {
  nome('Nome'),
  texto('Texto', 200),
  numero('Número'),
  selecao('Seleção única'),
  multi('Seleção múltipla', 220),
  status('Status'),
  data('Data'),
  evento('Tipo de evento'),
  caixa('Caixa de seleção', 120),
  link('Link', 190),
  foto('Foto', 110),
  nota('Avaliação', 140),
  email('E-mail'),
  fone('Telefone'),
  criada('Criada em');

  const TipoColuna(this.rotulo, [this.largura = 150]);
  final String rotulo;
  final double largura;

  bool get comOpcoes => this == selecao || this == multi || this == status;

  /// Edita escrevendo no lugar.
  bool get escrita => switch (this) {
    nome || texto || numero || link || email || fone => true,
    _ => false,
  };

  /// Os que a pessoa pode escolher, na ordem do menu.
  static final escolhas = values.where((t) => t != nome).toList();
}

enum Formato {
  num('Número'),
  real(r'Real (R$)'),
  pct('Porcentagem'),
  km('Quilômetros'),
  puro('Sem separador');

  const Formato(this.rotulo);
  final String rotulo;
}

enum Conta {
  soma('Soma'),
  media('Média'),
  min('Menor'),
  max('Maior'),
  cont('Quantidade'),
  cheio('Preenchidas');

  const Conta(this.rotulo);
  final String rotulo;
}

enum VistaTabela { tabela, galeria, quadro }

class Opcao {
  const Opcao(this.id, this.nome, this.cor);
  final String id, nome, cor;
  Opcao copia({String? nome, String? cor}) => Opcao(id, nome ?? this.nome, cor ?? this.cor);
}

class Coluna {
  const Coluna(this.id, this.nome, this.tipo, this.largura, {this.opcoes = const [], this.formato, this.some = false, this.resto = const {}});

  factory Coluna.le(Map m) {
    final t = TipoColuna.values.asNameMap()[m['tipo']] ?? TipoColuna.texto;
    return Coluna(
      '${m['id']}',
      m['nome'] as String? ?? t.rotulo,
      t,
      (m['w'] as num?)?.toDouble() ?? t.largura,
      opcoes: [
        if (m['opc'] case final List l)
          for (final o in l)
            if (o is Map) Opcao('${o['id']}', o['nome'] as String? ?? '', o['cor'] as String? ?? 'grafite'),
      ],
      formato: t == TipoColuna.numero ? Formato.values.asNameMap()[m['fmt']] ?? Formato.num : null,
      some: m['some'] == true,
      resto: {
        for (final e in m.entries)
          if (!const {'id', 'nome', 'tipo', 'w', 'opc', 'fmt', 'some'}.contains(e.key)) '${e.key}': e.value,
      },
    );
  }

  final String id, nome;
  final TipoColuna tipo;
  final double largura;
  final List<Opcao> opcoes;
  final Formato? formato;
  final bool some;
  final Mapa resto;

  Opcao? opcao(Object? id) {
    for (final o in opcoes) {
      if (o.id == id) return o;
    }
    return null;
  }

  Coluna copia({String? nome, double? largura, List<Opcao>? opcoes, Formato? formato, bool? some}) => Coluna(
    id, nome ?? this.nome, tipo, largura ?? this.largura, //
    opcoes: opcoes ?? this.opcoes, formato: formato ?? this.formato, some: some ?? this.some, resto: resto,
  );

  Mapa paraJson() => {
    ...resto,
    'id': id,
    'nome': nome,
    'tipo': tipo.name,
    'w': largura,
    if (tipo.comOpcoes) 'opc': [for (final o in opcoes) {'id': o.id, 'nome': o.nome, 'cor': o.cor}],
    if (formato != null) 'fmt': formato!.name,
    if (some) 'some': true,
  };
}

/// `op`: tem, sem, vazio, cheio, maior, menor, igual, depois, antes.
class Filtro {
  const Filtro(this.coluna, this.op, [this.valor]);
  final String coluna, op;
  final Object? valor;
}

class Ordem {
  const Ordem(this.coluna, this.sobe);
  final String coluna;
  final bool sobe;
}

class Tabela {
  Tabela(this.id, {this.nome = '', this.colunas = const [], this.linhas = const [], this.resto = const {}});

  factory Tabela.le(String id, Mapa m) {
    final t = Tabela(id, nome: m['nome'] as String? ?? '');
    final cols = [
      if (m['cols'] case final List l)
        for (final c in l)
          if (c is Map) Coluna.le(c),
    ];
    if (!cols.any((c) => c.tipo == TipoColuna.nome)) cols.insert(0, const Coluna('nome', 'Nome', TipoColuna.nome, 260));
    t.colunas = cols;
    t.linhas = [
      if (m['linhas'] case final List l)
        for (final i in l) '$i',
    ];
    t.vista = VistaTabela.values.asNameMap()[m['vista']] ?? VistaTabela.tabela;
    t.filtros = [
      if (m['filtros'] case final List l)
        for (final f in l)
          if (f is Map) Filtro('${f['c']}', '${f['op']}', f['v']),
    ];
    if (m['ordem'] case final Map o) t.ordem = Ordem('${o['c']}', o['d'] != -1);
    t.contas = {
      if (m['calc'] case final Map c)
        for (final e in c.entries)
          if (Conta.values.asNameMap()[e.value] case final q?) '${e.key}': q,
    };
    t.grupo = m['grupo'] as String?;
    t.resto = {
      for (final e in m.entries)
        if (!const {'nome', 'cols', 'linhas', 'vista', 'filtros', 'ordem', 'calc', 'grupo'}.contains(e.key)) e.key: e.value,
    };
    return t;
  }

  final String id;
  String nome;
  List<Coluna> colunas;
  List<String> linhas;
  VistaTabela vista = VistaTabela.tabela;
  List<Filtro> filtros = const [];
  Ordem? ordem;
  Map<String, Conta> contas = const {};
  String? grupo;
  Mapa resto;

  /// Linhas que nasceram com o filtro ligado aparecem até a página fechar.
  final novas = <String>{};
  List<Nota>? _vistas;

  List<Coluna> get visiveis => [for (final c in colunas) if (!c.some) c];
  Coluna get colunaNome => colunas.firstWhere((c) => c.tipo == TipoColuna.nome);
  Coluna? coluna(String? id) {
    for (final c in colunas) {
      if (c.id == id) return c;
    }
    return null;
  }

  Mapa paraJson() => {
    ...resto,
    'nome': nome,
    'cols': [for (final c in colunas) c.paraJson()],
    'linhas': linhas,
    'vista': vista.name,
    'filtros': [for (final f in filtros) {'c': f.coluna, 'op': f.op, 'v': f.valor}],
    'ordem': ordem == null ? null : {'c': ordem!.coluna, 'd': ordem!.sobe ? 1 : -1},
    'calc': {for (final e in contas.entries) e.key: e.value.name},
    'grupo': grupo,
  };
}

// ---- contas com os valores

bool vazio(Object? v) => v == null || v == '' || v == false || (v is List && v.isEmpty);

const _com = 'áàâãäéèêëíìîïóòôõöúùûüçñ', _sem = 'aaaaaeeeeiiiiooooouuuucn';
String semAcento(String t) {
  t = t.toLowerCase();
  StringBuffer? b;
  for (var i = 0; i < t.length; i++) {
    final c = t.codeUnitAt(i);
    final k = c < 0xe0 ? -1 : _com.indexOf(t[i]);
    if (k >= 0) (b ??= StringBuffer(t.substring(0, i))).write(_sem[k]);
    else b?.writeCharCode(c);
  }
  return b?.toString() ?? t;
}

String numeroTexto(num? v, [Formato? f]) {
  if (v == null) return '';
  if (f == Formato.puro) {
    final n = v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    return n.replaceAll('.', ',');
  }
  final real = f == Formato.real;
  final c = (v.abs() * 100).round(), i = '${c ~/ 100}', d = c % 100;
  final b = StringBuffer(v < 0 && c > 0 ? '-' : '');
  if (real) b.write('R\$\u00a0');
  for (var k = 0; k < i.length; k++) {
    if (k > 0 && (i.length - k) % 3 == 0) b.write('.');
    b.write(i[k]);
  }
  if (d > 0) {
    final s = d.toString().padLeft(2, '0');
    b.write(',${real || !s.endsWith('0') ? s : s[0]}');
  }
  if (f == Formato.pct) b.write('%');
  if (f == Formato.km) b.write(' km');
  return b.toString();
}

/// Entende "1.250,50", "R$ 90 mil", "3 milhões".
num? leNumero(String t) {
  t = t.toLowerCase();
  final vez = RegExp(r'\d\s*(mil|k)\b').hasMatch(t)
      ? 1000
      : RegExp(r'\d\s*(mi|milh[aã]o|milh[oõ]es)(?![a-zà-ü])').hasMatch(t)
      ? 1000000
      : 1;
  t = t.replaceAll(RegExp('[^0-9.,-]'), '');
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceFirst(',', '.');
  } else if (RegExp(r'^-?\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  final n = double.tryParse(RegExp(r'^-?\d*\.?\d+|^-?\d+').stringMatch(t) ?? '');
  if (n == null) return null;
  final r = (n * vez * 1e6).round() / 1e6;
  return r == r.roundToDouble() ? r.toInt() : r;
}

const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// `5 jan, 14h às 15h30`, `5 jan 2027 a 8 jan 2027`.
String dataTexto(Object? v) {
  if (v is String && RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:').hasMatch(v)) v = v.substring(0, 10);
  final q = Quando.le(v);
  if (q == null) return '';
  String dia(String d) {
    final a = d.substring(0, 4);
    return '${diaDo(d)} ${_meses[mes(d) - 1]}${a == Agora.hoje.substring(0, 4) ? '' : ' $a'}';
  }

  final b = StringBuffer(dia(q.d));
  if (q.h != null) b.write(', ${horaTexto(q.h)}');
  if (q.df != null) {
    b.write(' a ${dia(q.df!)}');
    if (q.hf != null) b.write(', ${horaTexto(q.hf)}');
  } else if (q.hf != null) {
    b.write(' às ${horaTexto(q.hf)}');
  }
  return b.toString();
}

/// Quando mexeu por último: "Agora", "Hoje, 09:40", "Ontem", "26 dez".
String modTexto(String v) {
  if (v.length < 10 || !RegExp(r'^\d{4}-\d\d-\d\d').hasMatch(v)) return v;
  final d = v.substring(0, 10), n = entreDias(d, Agora.hoje);
  if (n == 0) {
    if (v.length < 16) return 'Hoje';
    final h = v.substring(11, 16);
    return Agora.minuto - minutos(h) < 1 ? 'Agora' : 'Hoje, $h';
  }
  return n == 1 ? 'Ontem' : dataTexto(d);
}

String linkCurto(String v) => v.replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');

/// Só endereços da internet; o resto não abre.
String? linkBom(String v) {
  final u = RegExp('^[a-z]+:', caseSensitive: false).hasMatch(v) ? v : 'https://$v';
  return RegExp('^https?://', caseSensitive: false).hasMatch(u) ? u : null;
}

Object? valorDe(Nota n, Coluna c) => switch (c.tipo) {
  TipoColuna.nome => n.titulo,
  TipoColuna.criada => n.criada.length > 10 ? n.criada.substring(0, 10) : n.criada,
  _ => n.props[c.id],
};

List<Object?> _lista(Object? v) => v is List ? v : [?v];

/// As opções escolhidas em [v], na ordem em que estão guardadas.
List<Opcao> opcoesDe(Object? v, Coluna c) => [for (final i in _lista(v)) ?c.opcao(i)];

String valorTexto(Object? v, Coluna c) {
  if (vazio(v)) return '';
  return switch (c.tipo) {
    TipoColuna.numero => v is num ? numeroTexto(v, c.formato) : '$v',
    TipoColuna.data || TipoColuna.criada => dataTexto(v),
    TipoColuna.evento => tipoEvento('$v').nome,
    TipoColuna.selecao || TipoColuna.multi || TipoColuna.status => opcoesDe(v, c).map((o) => o.nome).join(', '),
    TipoColuna.caixa => 'Sim',
    TipoColuna.nota => '★' * (v as num).round().clamp(0, 5),
    TipoColuna.link => linkCurto('$v'),
    _ => '$v',
  };
}

/// As condições que cada tipo de coluna aceita num filtro.
List<(String, String)> operacoes(TipoColuna t) => switch (t) {
  TipoColuna.multi => const [('tem', 'tem'), ('sem', 'não tem'), ('vazio', 'está vazia'), ('cheio', 'está preenchida')],
  TipoColuna.selecao || TipoColuna.status || TipoColuna.evento => const [
    ('tem', 'é'), ('sem', 'não é'), ('vazio', 'está vazia'), ('cheio', 'está preenchida'), //
  ],
  TipoColuna.numero || TipoColuna.nota => const [
    ('maior', 'a partir de'), ('menor', 'até'), ('igual', 'igual a'), ('vazio', 'está vazia'), ('cheio', 'está preenchida'), //
  ],
  TipoColuna.data => const [('depois', 'a partir de'), ('antes', 'até'), ('vazio', 'está vazia'), ('cheio', 'está preenchida')],
  TipoColuna.caixa => const [('cheio', 'está marcada'), ('vazio', 'não está marcada')],
  _ => const [('tem', 'contém'), ('sem', 'não contém'), ('vazio', 'está vazia'), ('cheio', 'está preenchida')],
};

bool passaFiltro(Nota n, Filtro f, Coluna c) {
  final v = valorDe(n, c), q = f.valor;
  if (f.op == 'vazio') return vazio(v);
  if (f.op == 'cheio') return !vazio(v);
  if (vazio(q)) return true;
  if (c.tipo.comOpcoes || c.tipo == TipoColuna.evento) {
    final a = _lista(v), t = _lista(q).any(a.contains);
    return f.op == 'tem' ? t : !t;
  }
  switch (f.op) {
    case 'maior' || 'menor' || 'igual':
      if (v is! num || q is! num) return false;
      return f.op == 'maior' ? v >= q : f.op == 'menor' ? v <= q : v == q;
    case 'depois':
      return v is String && v.compareTo('$q') >= 0;
    case 'antes':
      return v is String && v.length >= 10 && v.substring(0, 10).compareTo('$q') <= 0;
  }
  final t = semAcento('${v ?? ''}').contains(semAcento('$q'));
  return f.op == 'tem' ? t : !t;
}

Comparable? _chave(Nota n, Coluna c) {
  final v = valorDe(n, c);
  if (vazio(v)) return null;
  return switch (c.tipo) {
    TipoColuna.selecao || TipoColuna.status => c.opcoes.indexWhere((o) => o.id == v),
    TipoColuna.multi => opcoesDe(v, c).map((o) => o.nome).join(','),
    TipoColuna.evento => semAcento(tipoEvento('$v').nome),
    _ => v is num ? v : v is bool ? 1 : semAcento('$v'),
  };
}

String contaTexto(List<Nota> linhas, Coluna c, Conta q) {
  if (q == Conta.cont) return '${linhas.length}';
  final cheias = [for (final n in linhas) if (valorDe(n, c) case final v when !vazio(v)) v];
  if (q == Conta.cheio) return '${cheias.length} de ${linhas.length}';
  final nums = cheias.whereType<num>();
  if (nums.isEmpty) return '0';
  final num r = switch (q) {
    Conta.soma => nums.fold<num>(0, (a, b) => a + b),
    Conta.media => nums.fold<num>(0, (a, b) => a + b) / nums.length,
    Conta.min => nums.reduce((a, b) => a < b ? a : b),
    _ => nums.reduce((a, b) => a > b ? a : b),
  };
  final solto = c.tipo == TipoColuna.nota || (c.formato == Formato.puro && q == Conta.media);
  return numeroTexto((r * 100).round() / 100, solto ? Formato.num : c.formato);
}
