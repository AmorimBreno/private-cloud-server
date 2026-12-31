/// As contas da grade de horas, sem tela: que pedaço de cada evento cai em cada
/// dia e em que coluna.
library;

import 'dart:math' as math;

import '../../../dados/calendario.dart';
import '../datas.dart';
import 'mes_conta.dart';

/// Um pedaço de evento num dia, em minutos e em frações da largura.
class Bloco {
  Bloco(this.e, this.k, this.ini, this.fim, {this.antes = false, this.depois = false});
  final Evento e;
  final String k;
  final int ini, fim;

  /// Vem do dia anterior; segue no seguinte.
  final bool antes, depois;
  int coluna = 0, de = 1;
}

/// Os que não couberam lado a lado, numa coluna só.
class Sobra {
  Sobra(this.ini, this.fim, this.l);
  final int ini, fim;
  final List<Bloco> l;
}

bool naFaixa(Evento e) => e.dia || (e.df != null && e.dura >= 1440 && e.perna == null);

/// Os blocos do dia [d], lado a lado sem sobrepor. [minimo] é a altura mínima
/// de um bloco em minutos.
List<Bloco> blocosDoDia(String d, List<Evento> eventos, int minimo) {
  final l = <Bloco>[];
  for (final e in eventos) {
    if (naFaixa(e)) continue;
    final n = entreDias(e.d, d), ini = e.ini - n * 1440, fim = ini + e.dura;
    if (n < 0 || ini >= 1440 || (n > 0 && fim <= 0)) continue;
    l.add(
      Bloco(
        e,
        n == 0 ? e.id : '${e.id}+$n',
        math.max(0, ini),
        math.min(1440, math.max(fim, math.max(0, ini))),
        antes: ini < 0,
        depois: fim > 1440,
      ),
    );
  }
  l.sort((a, b) => a.ini != b.ini ? a.ini - b.ini : (b.fim - b.ini) - (a.fim - a.ini));
  var grupo = <(Bloco, int)>[], ate = -1;
  void fecha() {
    final n = grupo.fold(0, (int m, x) => math.max(m, x.$1.coluna + 1));
    for (final x in grupo) {
      x.$1.de = n;
    }
    grupo = [];
  }

  for (final b in l) {
    final int z = b.ini + math.max(b.fim - b.ini, minimo);
    if (b.ini >= ate) {
      fecha();
      ate = -1;
    }
    final uso = {for (final x in grupo) if (x.$2 > b.ini) x.$1.coluna};
    while (uso.contains(b.coluna)) {
      b.coluna++;
    }
    grupo.add((b, z));
    ate = math.max(ate, z);
  }
  fecha();
  return l;
}

/// Junta numa sobra quem passa da coluna [cabem], grupo a grupo.
List<Sobra> sobras(List<Bloco> l, int cabem) {
  final r = <Sobra>[];
  for (final b in l.where((b) => b.de > cabem && b.coluna >= cabem - 1)) {
    if (r.isNotEmpty && r.last.fim > b.ini) {
      final u = r.removeLast();
      r.add(Sobra(u.ini, math.max(u.fim, b.fim), [...u.l, b]));
    } else {
      r.add(Sobra(b.ini, math.max(b.fim, b.ini + 30), [b]));
    }
  }
  return r;
}

/// A faixa do dia inteiro de uma semana.
List<NaSemana> faixaDaSemana(int w, List<Evento> eventos) =>
    pistas(w, [for (final e in eventos) if (naFaixa(e)) e], const []).$1;
