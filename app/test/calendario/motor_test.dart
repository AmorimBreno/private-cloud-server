// As repetições e os feriados contra as regras do servidor (calendar_engine.rs),
// refeitas aqui com DateTime, e os casos que o próprio servidor testa.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/secoes/calendario/datas.dart';

String _texto(DateTime d) => d.toIso8601String().substring(0, 10);
int _diasNoMes(int a, int m) => DateTime.utc(a, m + 1, 0).day;

DateTime _passo(String q, DateTime d0, int k) {
  if (q == 'semana') return d0.add(Duration(days: 7 * k));
  if (q != 'mes' && q != 'ano') return d0.add(Duration(days: k));
  final t = d0.year * 12 + d0.month - 1 + (q == 'ano' ? 12 * k : k);
  final a = t ~/ 12, m = t % 12 + 1;
  return DateTime.utc(a, m, min(d0.day, _diasNoMes(a, m)));
}

List<String> _expande(String q, DateTime d0, DateTime a, DateTime z) {
  if (d0.isAfter(z)) return [];
  final span = a.difference(d0).inDays;
  // em Rust a divisão corta para zero, como aqui
  final k0 = max(0, switch (q) { 'semana' => span ~/ 7, 'mes' => span ~/ 31, 'ano' => span ~/ 366, _ => span } - 1);
  final r = <String>[];
  for (var k = k0; k < k0 + 1500; k++) {
    final d = _passo(q, d0, k);
    if (d.isAfter(z)) break;
    if (!d.isBefore(a) && !(q == 'util' && d.weekday > 5)) r.add(_texto(d));
  }
  return r;
}

void main() {
  test('fim de mês cai no último dia, como no servidor', () {
    expect(vezes('mes', '2027-01-31', '2027-01-01', '2027-04-30'), [
      '2027-01-31', '2027-02-28', '2027-03-31', '2027-04-30', //
    ]);
  });

  test('feriados de 2027, como no servidor', () {
    final f = feriados(2027);
    expect(f, hasLength(13));
    expect(f.firstWhere((x) => x.$2 == 'Páscoa').$1, '2027-03-28');
    expect(f.firstWhere((x) => x.$2 == 'Carnaval').$1, '2027-02-09');
  });

  test('5.000 repetições sorteadas dão os mesmos dias', () {
    final s = Random(7);
    for (var i = 0; i < 5000; i++) {
      final q = const ['dia', 'util', 'semana', 'mes', 'ano'][i % 5];
      final d0 = DateTime.utc(2016, 1, 1).add(Duration(days: s.nextInt(5000)));
      final a = d0.add(Duration(days: s.nextInt(4200) - 200)), z = a.add(Duration(days: s.nextInt(400)));
      expect(vezes(q, _texto(d0), _texto(a), _texto(z)), _expande(q, d0, a, z), reason: '$q ${_texto(d0)}');
    }
  });
}
