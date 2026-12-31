import '../../dados/entretenimento.dart' show Titulo;
import 'datas.dart';
import 'tipos.dart';

typedef Mapa = Map<String, Object?>;

Mapa _mapa(Object? v) => v is Map ? v.cast<String, Object?>() : {};
List<String> _textos(Object? v) => v is List ? [for (final x in v) '$x'] : [];

/// Uma página das Anotações, vista pelo calendário. O corpo é o do documento;
/// só a loja escreve nele.
class Pagina {
  Pagina(this.id, this.corpo);
  final String id;
  Mapa corpo;

  /// As vezes que não dependem do período pedido, guardadas até a página mudar.
  List<Evento>? guardadas;

  String? get base => corpo['base'] as String?;
  String get tituloCru => corpo['titulo'] as String? ?? '';
  Mapa get props => _mapa(corpo['props']);
  Mapa get ev => _mapa(corpo['ev']);
  bool get feito => corpo['feito'] == true;
  String? get cor => corpo['cor'] as String?;
  Mapa? get rep => corpo['rep'] is Map ? _mapa(corpo['rep']) : null;
  String? get repete {
    final q = rep?['q'];
    return q is String && q.isNotEmpty ? q : null;
  }

  /// Os blocos do texto. O editor guarda a lista; o servidor, `{type: doc}`.
  List<Object?> get blocos => switch (corpo['doc']) {
    final List<Object?> l => l,
    {'content': final List<Object?> l} => l,
    _ => const [],
  };

  String get titulo {
    if (tituloCru.isNotEmpty) return tituloCru;
    final t = textoDoBloco({'content': blocos});
    return t.isEmpty ? 'Sem título' : t.substring(0, t.length < 48 ? t.length : 48);
  }
}

String textoDoBloco(Object? n) {
  if (n is! Map) return '';
  final t = n['text'];
  if (t is String && t.isNotEmpty) return t;
  final c = n['content'];
  return c is List ? c.map(textoDoBloco).join() : '';
}

class Coluna {
  Coluna(Object? m) : corpo = _mapa(m);
  final Mapa corpo;
  String get id => corpo['id'] as String? ?? '';
  String get nome => corpo['nome'] as String? ?? '';
  String get tipo => corpo['tipo'] as String? ?? 'texto';
}

/// Uma tabela das Anotações. Com coluna de data, ela é um calendário.
class Tabela {
  Tabela(this.id, this.corpo);
  final String id;
  Mapa corpo;

  String get nome => corpo['nome'] as String? ?? '';
  String? get cor => corpo['cor'] as String?;
  List<Coluna>? _cols;
  List<Coluna> get colunas => _cols ??= [for (final c in (corpo['cols'] as List? ?? const [])) Coluna(c)];
  void mudouColunas() => _cols = null;
  Coluna? get data {
    final d = colunas.where((c) => c.tipo == 'data');
    return d.where((c) => c.id == corpo['calData']).firstOrNull ?? d.firstOrNull;
  }

  Coluna? get tipo => colunas.where((c) => c.tipo == 'evento').firstOrNull;
  List<String> get linhas => _textos(corpo['linhas']);
  bool get visivel => corpo['noCalendario'] != false;
}

enum Origem { base, entretenimento, feriado }

/// Um calendário da barra lateral.
class Calendario {
  const Calendario(this.id, this.nome, this.cor, this.ligado, this.origem);
  final String id, nome, cor;
  final bool ligado;
  final Origem origem;
}

/// Uma vez de um evento na agenda. Não muda: a loja devolve outra.
class Evento {
  Evento({
    required this.id,
    this.pagina,
    required this.cal,
    required this.tipo,
    required this.titulo,
    required this.d,
    this.h,
    this.df,
    this.hf,
    this.ini = 0,
    this.dura = 0,
    required this.cor,
    this.ev = const {},
    this.feito = false,
    this.perna,
    this.idade,
    this.ocor,
    this.rep,
    this.obra,
    this.txt,
  });

  /// Única por vez, e estável.
  final String id;
  final Pagina? pagina;
  final String cal, tipo, titulo;
  final String d;
  final String? h, df, hf;

  /// Minutos desde a meia-noite, e quanto dura.
  final int ini, dura;

  /// Chave da cor.
  final String cor;
  final Mapa ev;
  final bool feito;

  /// `ida` ou `volta`, só em viagem.
  final String? perna;

  /// Só em aniversário, quando se sabe o ano.
  final int? idade;

  /// O dia da regra, no que se repete (pode ter sido mudado de lugar).
  final String? ocor, rep;

  /// Só em lançamento.
  final Titulo? obra;
  final String? txt;

  bool get dia => h == null;

  /// Não se arrasta nem se edita.
  bool get fixo => pagina == null;
  String? get nid => pagina?.id;
  String get ultimoDia => df ?? d;
  TipoEvento get t => tipoEvento(tipo);
  Tons get tons => tonsDaCor(cor);

  String texto(String chave) => ev[chave] == null ? '' : '${ev[chave]}';
  num? numero(String chave) => switch (ev[chave]) {
    final num n => n,
    final String s => num.tryParse(s.replaceAll(',', '.')),
    _ => null,
  };
  List<String> get pessoas => _textos(ev['pessoas']);

  int get _peso => tipo == 'feriado'
      ? 0
      : df != null
      ? 1
      : dia
      ? 2
      : 3;

  static int compara(Evento p, Evento q) {
    var r = p.d.compareTo(q.d);
    if (r == 0) r = p._peso - q._peso;
    if (r == 0) r = p.ini - q.ini;
    if (r == 0) r = q.dura - p.dura;
    return r != 0 ? r : p.id.compareTo(q.id);
  }

  /// `9h às 10h30`, `O dia inteiro`, `5 a 12 de janeiro`.
  String get quando {
    if (!dia) {
      return dura > 0 ? '${horaTexto(h)} às ${horaTexto(hf ?? hora(ini + dura))}' : horaTexto(h);
    }
    final f = df;
    if (f == null || f == d) return 'O dia inteiro';
    final mesmo = d.substring(0, 7) == f.substring(0, 7);
    return '${diaDo(d)}${mesmo ? '' : ' de ${meses[mes(d) - 1]}'} a ${diaDo(f)} de ${meses[mes(f) - 1]}';
  }
}

/// Uma viagem entre a ida e a volta.
class Estada {
  const Estada(this.nid, this.titulo, this.d, this.df, this.cor);
  final String nid, titulo, d, df, cor;
}

/// Uma tarefa da página, para mostrar no cartão.
typedef Tarefa = ({String txt, bool feito});

/// Coluna de cada evento com hora do mesmo dia, sem sobrepor: (coluna, de quantas).
Map<String, (int, int)> colunasDoDia(List<Evento> evs, [int minimo = 30]) {
  final s = [...evs]
    ..sort((a, b) {
      final r = a.ini - b.ini;
      if (r != 0) return r;
      return b.dura != a.dura ? b.dura - a.dura : evs.indexOf(a) - evs.indexOf(b);
    });
  final r = <String, (int, int)>{};
  var g = <(Evento, int, int)>[];
  var fim = -1;
  void fecha() {
    var n = 0;
    for (final x in g) {
      if (x.$3 + 1 > n) n = x.$3 + 1;
    }
    for (final x in g) {
      r[x.$1.id] = (x.$3, n);
    }
    g = [];
  }

  for (final e in s) {
    final z = e.ini + (e.dura > minimo ? e.dura : minimo);
    if (e.ini >= fim) {
      fecha();
      fim = -1;
    }
    final uso = {for (final x in g) if (x.$2 > e.ini) x.$3};
    var c = 0;
    while (uso.contains(c)) {
      c++;
    }
    g.add((e, z, c));
    if (z > fim) fim = z;
  }
  fecha();
  return r;
}
