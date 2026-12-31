import 'datas.dart';

/// O que se achou no título escrito: "amanhã 15h dentista", "das 9h às 11h",
/// "5 a 12 de janeiro", "toda segunda 9h reunião".
class Entendido {
  String titulo = '';
  String? d, df, h, hf, tipo, rep;
  bool dia = false;

  /// Trechos do texto que viraram data (`d`) ou hora (`h`): início, fim, qual.
  final List<(int, int, String)> marcas = [];
}

const _de = 'áàâãéêíóôõúç', _para = 'aaaaeeiooouc';

/// Minúsculas sem acento, uma letra por uma letra: as posições não mudam.
String _limpo(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i].toLowerCase();
    final l = c.length == 1 ? c : s[i];
    final k = _de.indexOf(l);
    b.write(k < 0 ? l : _para[k]);
  }
  return b.toString();
}

const _dias = {
  'domingo': 0, 'dom': 0, 'segunda': 1, 'seg': 1, 'terca': 2, 'ter': 2, 'quarta': 3, 'qua': 3, //
  'quinta': 4, 'qui': 4, 'sexta': 5, 'sex': 5, 'sabado': 6, 'sab': 6,
};
const _numeros = {
  'um': 1, 'uma': 1, 'dois': 2, 'duas': 2, 'tres': 3, 'quatro': 4, 'cinco': 5, 'seis': 6, 'sete': 7, //
};
const _mesesRe =
    'janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro'
    '|jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez';
int _nMes(String t) => 'janfevmarabrmaijunjulagosetoutnovdez'.indexOf(t.substring(0, 3)) ~/ 3 + 1;

const _h = r'(meio[- ]dia|meia[- ]noite|\d{1,2}(?::[0-5]\d|\s?h(?:oras?)?(?:\s?[0-5]\d(?!\d))?))';
const _hs = r'(meio[- ]dia|meia[- ]noite|\d{1,2}(?::[0-5]\d|\s?h(?:oras?)?(?:\s?[0-5]\d(?!\d))?)?)';
const _antes = r'(^|[\s,;(])', _depois = r'(?=$|[\s,;.!?)])';

String? _hora(String? t) {
  if (t == null || t.isEmpty) return null;
  if (t.startsWith('meio')) return '12:00';
  if (t.startsWith('meia')) return '00:00';
  final m = RegExp(r'^(\d{1,2})(?:\D+(\d\d))?').firstMatch(t);
  if (m == null) return null;
  final a = int.parse(m[1]!), b = int.parse(m[2] ?? '0');
  if (a < 24 && b < 60) return '${z2(a)}:${z2(b)}';
  return a == 24 && b == 0 ? '00:00' : null;
}

/// Hora escrita num campo: `9`, `930`, `9h30`, `meio-dia`.
String? leHora(String? t) {
  final s = _limpo((t ?? '').trim());
  final m = RegExp(r'^(\d{1,2})([0-5]\d)$').firstMatch(s);
  if (m != null) return _hora('${m[1]}:${m[2]}');
  return RegExp(r'^\d|^mei').hasMatch(s) ? _hora(s) : null;
}

/// Sem ano: o mais perto, para a frente.
String? _data(int d, int m, int a) {
  final hoje = Agora.hoje;
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final y = a != 0 ? (a < 100 ? 2000 + a : a) : ano(hoje);
  final s = '${y.toString().padLeft(4, '0')}-${z2(m)}';
  if (d > diasNoMes(s)) return null;
  final r = '$s-${z2(d)}';
  return a == 0 && entreDias(r, hoje) > 45 ? '${y + 1}${r.substring(4)}' : r;
}

final _tipos = [
  ('consulta', r'dentista|medic[oa]|consulta|exame|terapia|psicolog[oa]|dermato\w*|oftalmo\w*|fisio\w*'),
  ('restaurante', 'jantar|almoco|almocar|restaurante|churrasco|pizza|brunch|happy hour'),
  ('reuniao', 'reuniao|alinhamento|daily|call|chamada|entrevista'),
  ('viagem', 'viagem|voo|viajar'),
  ('filme', 'filme|cinema'),
  ('show', 'show|festival|concerto'),
  ('aniversario', 'aniversario|niver'),
  ('treino', 'treino|corrida|correr|academia|natacao|musculacao|futebol|yoga|pilates'),
  ('compras', 'mercado|compras|feira|supermercado'),
  ('conta', 'boleto|fatura|aluguel|conta de|pagar|condominio|ipva|iptu'),
  ('prazo', 'entregar?|prazo|prova|trabalho de|tcc'),
  ('encomenda', 'encomenda|pacote'),
  ('lembrete', 'lembrar|ligar|comprar|buscar|mandar|responder|renovar'),
].map((x) => (x.$1, RegExp('$_antes(?:${x.$2})$_depois'))).toList();

final _guardados = <String, RegExp>{};
RegExp _re(String r) => _guardados[r] ??= RegExp('$_antes$r$_depois');

Entendido entende(String txt, [String? base]) {
  final s = _limpo(txt), r = Entendido(), hoje = Agora.hoje;

  bool acha(String re, bool Function(List<String?>) faz, String q) {
    final m = _re(re).firstMatch(s);
    if (m == null) return false;
    final i = m.start + m[1]!.length, f = m.end;
    if (r.marcas.any((x) => i < x.$2 && f > x.$1)) return false;
    if (!faz([for (var g = 2; g <= m.groupCount; g++) m[g]])) return false;
    r.marcas.add((i, f, q));
    return true;
  }

  int n(String? t) => int.tryParse(t ?? '') ?? 0;
  bool poe(String? d, [String? df]) {
    if (d == null) return false;
    r.d = d;
    if (df != null && df.compareTo(d) > 0) r.df = df;
    return true;
  }

  /// O próximo dia [d] do mês, a partir de hoje.
  String? proximoDia(int d) {
    var m = hoje.substring(0, 7);
    for (var i = 0; i < 3; i++, m = mesMais(m, 1)) {
      final x = '$m-${z2(d)}';
      if (d > 0 && d <= diasNoMes(m) && x.compareTo(hoje) >= 0) return x;
    }
    return null;
  }

  int ate(String? g) => (_dias[g]! - diaSemana(hoje) + 7) % 7;

  // o que se repete
  final _ =
      acha(r'(?:tod[ao]s?\s+(?:as\s+|os\s+)?)(domingo|segunda|terca|quarta|quinta|sexta|sabado)s?(?:-feiras?)?', (g) {
        r.rep = 'semana';
        return poe(mais(hoje, ate(g[0])));
      }, 'd') ||
      acha(r'(todo mes|mensal|mensalmente|por mes)(?:\s+(?:no\s+)?dia\s+(\d{1,2}))?', (g) {
        r.rep = 'mes';
        final x = proximoDia(n(g[1]));
        if (x != null) poe(x);
        return true;
      }, 'd') ||
      acha(
        r'(todo dia|todos os dias|diario|diariamente|dias uteis|todo ano|anual|toda semana|semanal|semanalmente)(?!\s+\d)',
        (g) {
          final k = g[0]!;
          r.rep = k.contains('uteis')
              ? 'util'
              : k.contains('an') && !k.contains('seman')
              ? 'ano'
              : k.contains('seman')
              ? 'semana'
              : 'dia';
          return true;
        },
        'd',
      );

  // dias: do mais específico ao mais solto
  if (r.d == null) {
    final _ =
        acha(
          r'(?:de\s+|do dia\s+|dia\s+)?(\d{1,2})(?:\s+de\s+('
          '$_mesesRe'
          r')|/(\d{1,2}))?\s*(?:a|ate|-)\s*(?:o dia\s+|dia\s+)?(\d{1,2})(?:\s+(?:de\s+)?('
          '$_mesesRe'
          r')|/(\d{1,2}))(?:(?:/|\s+de\s+)(\d{4}|\d\d))?',
          (g) {
            final m2 = g[4] != null ? _nMes(g[4]!) : n(g[5]);
            final m1 = g[1] != null
                ? _nMes(g[1]!)
                : g[2] != null
                ? n(g[2])
                : m2;
            final z = _data(n(g[3]), m2, n(g[6]));
            var a = _data(n(g[0]), m1, n(g[6]));
            if (a != null && z != null && a.compareTo(z) > 0) a = '${ano(a) - 1}${a.substring(4)}';
            return z != null && a != null && poe(a, z);
          },
          'd',
        ) ||
        acha(r'(?:no\s+)?(?:dia\s+)?(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d\d))?', (g) => poe(_data(n(g[0]), n(g[1]), n(g[2]))), 'd') ||
        acha(
          r'(?:no\s+)?(?:dia\s+)?(\d{1,2})o?\s+(?:de\s+)?('
          '$_mesesRe'
          r')(?:\s+(?:de\s+)?(\d{4}))?',
          (g) => poe(_data(n(g[0]), _nMes(g[1]!), n(g[2]))),
          'd',
        ) ||
        acha(
          '(depois de amanha|hoje|amanha)',
          (g) => poe(mais(hoje, switch (g[0]) { 'hoje' => 0, 'amanha' => 1, _ => 2 })),
          'd',
        ) ||
        acha(
          r'(?:daqui a|em)\s+(\d{1,2}|'
          '${_numeros.keys.join('|')}'
          r')\s+(dias?|semanas?)',
          (g) => poe(mais(hoje, (_numeros[g[0]] ?? n(g[0])) * (g[1]!.startsWith('s') ? 7 : 1))),
          'd',
        ) ||
        acha(
          r'(?:(?:na|no|nesta|neste|essa|esse|proxim[ao])\s+)?(domingo|segunda|terca|quarta|quinta|sexta|sabado|seg|ter|qua|qui|sex|sab|dom)(?:-feira)?(\s+que vem)?',
          (g) {
            final k = ate(g[0]);
            return poe(mais(hoje, k == 0 ? 7 : k));
          },
          'd',
        ) ||
        acha(r'(?:no\s+)?dia\s+(\d{1,2})', (g) => poe(proximoDia(n(g[0]))), 'd');
  }

  // horas
  if (!acha(r'(?:o\s+)?dia\s+(inteiro|todo)', (_) => r.dia = true, 'h')) {
    bool faixa(List<String?> g) {
      final a = _hora(g[0]), z = _hora(g[1]);
      if (a == null || z == null) return false;
      r
        ..h = a
        ..hf = z;
      return true;
    }

    bool uma(List<String?> g) => (r.h = _hora(g[0])) != null;
    final _ =
        acha(
          r'das\s+'
          '$_hs'
          r'\s*(?:as|ate as|ate|a|-)\s*(?:as\s+)?'
          '$_hs',
          faixa,
          'h',
        ) ||
        acha(
          r'(?:as\s+)?'
          '$_h'
          r'\s*(?:as|ate as|ate|a|-)\s*'
          '$_h',
          faixa,
          'h',
        ) ||
        acha(
          r'(\d{1,2})\s*-\s*'
          '$_h',
          faixa,
          'h',
        ) ||
        acha(
          r'(?:as|a partir das)\s+'
          '$_hs',
          uma,
          'h',
        ) ||
        acha(
          r'(?:ao\s+|a\s+)?'
          '$_h',
          uma,
          'h',
        );
    if (r.h != null && r.hf == null) {
      acha(r'por\s+(\d{1,2})\s?(h|horas?|min|minutos?)(?:\s?(\d\d))?', (g) {
        final m = g[1]!.startsWith('h') ? n(g[0]) * 60 + n(g[2]) : n(g[0]);
        if (m == 0) return false;
        final t = minutos(r.h) + m;
        r.hf = hora(t % 1440);
        if (t >= 1440) r.df = mais(r.d ?? base ?? hoje, 1);
        return true;
      }, 'h');
    }
    if (r.h != null && r.hf != null && r.hf!.compareTo(r.h!) <= 0) {
      r.df ??= mais(r.d ?? base ?? hoje, 1);
    }
  }

  r.marcas.sort((a, b) => a.$1 - b.$1);
  final b = StringBuffer();
  var i = 0;
  for (final m in r.marcas) {
    b
      ..write(txt.substring(i, m.$1))
      ..write(' ');
    i = m.$2;
  }
  b.write(txt.substring(i));
  r.titulo = maiuscula(
    b
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,;.-]+|[\s,;-]+$'), '')
        .replaceFirst(RegExp(r'\s+(as|às|em|no|na|de|dia)$', caseSensitive: false), ''),
  );
  r.tipo = _tipos.where((t) => t.$2.hasMatch(s)).firstOrNull?.$1;
  return r;
}
