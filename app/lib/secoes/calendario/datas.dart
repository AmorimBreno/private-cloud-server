/// Contas de data do calendário: dia é sempre `AAAA-MM-DD` e hora `HH:MM`, em
/// texto. A conta é feita em UTC, então horário de verão não muda dia nenhum.
library;

String z2(int n) => n.toString().padLeft(2, '0');

const meses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', //
  'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];
const diasSemana = ['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];

/// O dia de hoje e os minutos desde a meia-noite. Os testes fixam os dois.
abstract final class Agora {
  static String? diaFixo;
  static int? minutoFixo;

  static String get hoje {
    if (diaFixo != null) return diaFixo!;
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-${z2(d.month)}-${z2(d.day)}';
  }

  static int get minuto {
    if (minutoFixo != null) return minutoFixo!;
    final d = DateTime.now();
    return d.hour * 60 + d.minute;
  }
}

int ano(String d) => int.parse(d.substring(0, 4));
int mes(String d) => int.parse(d.substring(5, 7));
int diaDo(String d) => int.parse(d.substring(8, 10));

/// Dias desde 1970-01-01 (calendário gregoriano, sem passar por [DateTime]).
int numeroDia(String d) {
  var a = ano(d);
  final m = mes(d);
  if (m <= 2) a--;
  final era = (a >= 0 ? a : a - 399) ~/ 400;
  final ya = a - era * 400;
  final da = (153 * (m + (m > 2 ? -3 : 9)) + 2) ~/ 5 + diaDo(d) - 1;
  return era * 146097 + ya * 365 + ya ~/ 4 - ya ~/ 100 + da - 719468;
}

String diaNumero(int n) {
  final z = n + 719468;
  final era = (z >= 0 ? z : z - 146096) ~/ 146097;
  final de = z - era * 146097;
  final ya = (de - de ~/ 1460 + de ~/ 36524 - de ~/ 146096) ~/ 365;
  final da = de - (365 * ya + ya ~/ 4 - ya ~/ 100);
  final mp = (5 * da + 2) ~/ 153;
  final m = mp < 10 ? mp + 3 : mp - 9;
  final a = ya + era * 400 + (m <= 2 ? 1 : 0);
  return '${a.toString().padLeft(4, '0')}-${z2(m)}-${z2(da - (153 * mp + 2) ~/ 5 + 1)}';
}

String mais(String d, int n) => diaNumero(numeroDia(d) + n);
int entreDias(String a, String b) => numeroDia(b) - numeroDia(a);

/// 0 é domingo.
int diaSemana(String d) => (numeroDia(d) + 4) % 7;

/// De domingo a sábado.
List<String> semanaDe(String d) {
  final a = numeroDia(d) - diaSemana(d);
  return [for (var i = 0; i < 7; i++) diaNumero(a + i)];
}

/// Soma meses a `AAAA-MM`.
String mesMais(String m, int n) {
  final t = ano(m) * 12 + mes(m) - 1 + n;
  return '${(t / 12).floor()}-${z2(t % 12 + 1)}';
}

int diasNoMes(String m) {
  final a = ano(m), k = mes(m);
  if (k == 2) return (a % 4 == 0 && a % 100 != 0) || a % 400 == 0 ? 29 : 28;
  return const [4, 6, 9, 11].contains(k) ? 30 : 31;
}

/// As semanas inteiras que cobrem o mês.
List<String> gradeDoMes(String m) {
  final a = '$m-01', s = diaSemana(a);
  final n = ((s + diasNoMes(m)) / 7).ceil() * 7;
  return [for (var i = 0; i < n; i++) mais(a, i - s)];
}

int minutos(String? h) =>
    h == null || h.isEmpty ? 0 : int.parse(h.substring(0, 2)) * 60 + int.parse(h.substring(3));

String hora(num m) {
  final t = (m + .5).floor().clamp(0, 1439);
  return '${z2(t ~/ 60)}:${z2(t % 60)}';
}

/// `9h`, `9h30`.
String horaTexto(String? h) {
  if (h == null || h.isEmpty) return '';
  final m = h.substring(3);
  return '${int.parse(h.substring(0, 2))}h${m == '00' ? '' : m}';
}

String maiuscula(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

String nomeDoDia(String d) => switch (entreDias(Agora.hoje, d)) {
  0 => 'Hoje',
  1 => 'Amanhã',
  -1 => 'Ontem',
  _ => maiuscula(diasSemana[diaSemana(d)]),
};

String dataLonga(String d) {
  final hoje = Agora.hoje, n = entreDias(hoje, d);
  final perto = ano(d) == ano(hoje) || (n < 200 && n > -200);
  return '${diaDo(d)} de ${meses[mes(d) - 1]}${perto ? '' : ' de ${d.substring(0, 4)}'}';
}

String duracaoTexto(int m) => m < 60 ? '$m min' : '${m ~/ 60}h${m % 60 != 0 ? z2(m % 60) : ''}';

/// `R$ 1.450,00`.
String reais(num? v) {
  final c = ((v ?? 0).abs() * 100).round();
  final i = (c ~/ 100).toString();
  final b = StringBuffer();
  for (var k = 0; k < i.length; k++) {
    if (k > 0 && (i.length - k) % 3 == 0) b.write('.');
    b.write(i[k]);
  }
  return '${(v ?? 0) < 0 ? '-' : ''}R\$\u00a0$b,${z2(c % 100)}';
}

/// Data e hora guardadas num texto só: `AAAA-MM-DD[THH:MM][/AAAA-MM-DD[THH:MM]]`.
class Quando {
  const Quando(this.d, {this.h, this.df, this.hf});
  final String d;
  final String? h, df, hf;

  static final _parte = RegExp(r'^(\d{4}-\d\d-\d\d)(?:T(\d\d:\d\d))?$');

  static Quando? le(Object? v) {
    if (v is! String || v.isEmpty) return null;
    final p = v.split('/');
    final a = _parte.firstMatch(p[0]);
    if (a == null) return null;
    final b = p.length > 1 ? _parte.firstMatch(p[1]) : null;
    final d = a[1]!, df = b?[1];
    return Quando(d, h: a[2], df: df != d ? df : null, hf: b?[2]);
  }

  String escreve() {
    final f = df ?? (hf != null ? d : null);
    return '$d${h != null ? 'T$h' : ''}${f != null ? '/$f${hf != null ? 'T$hf' : ''}' : ''}';
  }

  Map<String, String?> get mapa => {'d': d, 'h': h, 'df': df, 'hf': hf};
  static Quando deMapa(Map<Object?, Object?> m) => Quando(
    m['d'] as String,
    h: m['h'] as String?,
    df: m['df'] as String?,
    hf: m['hf'] as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is Quando && other.d == d && other.h == h && other.df == df && other.hf == hf;
  @override
  int get hashCode => Object.hash(d, h, df, hf);
  @override
  String toString() => escreve();
}

// ---- feriados nacionais: os fixos e os que dependem da Páscoa

String pascoa(int a) {
  final b = a % 19, c = a ~/ 100, d = a % 100, e = c ~/ 4, f = c % 4;
  final g = (c + 8) ~/ 25, h = (c - g + 1) ~/ 3;
  final i = (19 * b + c - e - h + 15) % 30;
  final k = d ~/ 4, l = d % 4;
  final m = (32 + 2 * f + 2 * k - i - l) % 7;
  final n = (b + 11 * i + 22 * m) ~/ 451, t = i + m - 7 * n + 114;
  return '$a-${z2(t ~/ 31)}-${z2(t % 31 + 1)}';
}

final _feriados = <int, List<(String, String)>>{};
List<(String, String)> feriados(int a) => _feriados[a] ??= () {
  final p = pascoa(a);
  return [
    ('$a-01-01', 'Ano-novo'),
    (mais(p, -47), 'Carnaval'),
    (mais(p, -2), 'Sexta-feira Santa'),
    (p, 'Páscoa'),
    ('$a-04-21', 'Tiradentes'),
    ('$a-05-01', 'Dia do Trabalho'),
    (mais(p, 60), 'Corpus Christi'),
    ('$a-09-07', 'Independência'),
    ('$a-10-12', 'Nossa Senhora Aparecida'),
    ('$a-11-02', 'Finados'),
    ('$a-11-15', 'Proclamação da República'),
    ('$a-11-20', 'Consciência Negra'),
    ('$a-12-25', 'Natal'),
  ];
}();

// ---- repetição

/// As escolhas do menu, na ordem do menu. A chave vazia não repete.
List<(String, String)> repeticoes(String d) {
  final s = diaSemana(d);
  return [
    ('', 'Não repete'),
    ('dia', 'Todo dia'),
    ('util', 'Dias úteis'),
    ('semana', '${s == 0 || s == 6 ? 'Todo' : 'Toda'} ${diasSemana[s]}'),
    ('mes', 'Todo mês, dia ${diaDo(d)}'),
    ('ano', 'Todo ano, ${diaDo(d)} de ${meses[mes(d) - 1]}'),
  ];
}

String repeteTexto(String? q, String d) =>
    repeticoes(d).where((x) => x.$1 == (q ?? '')).firstOrNull?.$2 ?? '';

/// A vez número [k] da regra [q] que começa em [d0].
String passo(String q, String d0, int k) {
  if (q == 'semana') return mais(d0, 7 * k);
  if (q != 'mes' && q != 'ano') return mais(d0, k);
  final m = mesMais(d0.substring(0, 7), q == 'ano' ? 12 * k : k);
  final n = diasNoMes(m), d = diaDo(d0);
  return '$m-${z2(d < n ? d : n)}';
}

/// Os dias em que a regra cai, de [a] até [z].
List<String> vezes(String q, String d0, String a, String z) {
  final r = <String>[];
  final n = entreDias(d0, a);
  var k = (switch (q) {
        'semana' => (n / 7).floor(),
        'mes' => (n / 31).floor(),
        'ano' => (n / 366).floor(),
        _ => n,
      }) -
      1;
  if (k < 0) k = 0;
  for (var i = 0; i < 1500; i++, k++) {
    final d = passo(q, d0, k);
    if (d.compareTo(z) > 0) break;
    if (d.compareTo(a) >= 0 && !(q == 'util' && diaSemana(d) % 6 == 0)) r.add(d);
  }
  return r;
}
