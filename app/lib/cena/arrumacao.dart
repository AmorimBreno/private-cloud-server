import 'dart:math' as math;

import 'lente.dart';
import 'obra.dart';

/// Os trechos da estante, de cima para baixo.
enum Secao { andamento, fila, fim, vazia }

Secao secaoDe(Situacao s) => Secao.values[s.index];

/// A arrumação de cada trecho, no formato do design: cada texto é um grupo e
/// dentro dele os livros encostam. `*` = de capa, `@` = enfeite, `/` = muda de
/// prateleira, `>` = só em painel largo. Quem não está aqui entra sozinho, de
/// capa.
typedef Arrumacao = Map<Secao, List<String>>;

/// Lugar escolhido à mão para uma obra ou enfeite.
class Pino {
  Pino(this.secao, this.k, this.fr, {this.capa = false, this.cheia = false});
  Pino.json(Map<String, dynamic> j)
    : secao = Secao.values.byName(j['s'] as String),
      k = j['k'] as int,
      fr = (j['f'] as num).toDouble(),
      capa = j['c'] == true,
      cheia = false;
  final Secao secao;

  /// A prateleira dentro do trecho.
  final int k;

  /// Fração da largura do tampo.
  final double fr;
  final bool capa;

  /// Não coube: fica apontado, mas não entra.
  bool cheia;

  Map<String, dynamic> json() => {
    's': secao.name,
    'k': k,
    'f': fr,
    if (capa) 'c': true,
  };
}

/// Vão entre grupos.
const double vaoGrupos = 12;

/// Livros encostados, ou um enfeite: andam juntos na prateleira. [T] é quem
/// mora no grupo.
class Grupo<T> {
  Grupo(this.w, this.itens, this.donos, {this.enfeite = false});
  final double w;
  final List<T> itens;

  /// As obras (ou a chave do enfeite) do grupo.
  final List<String> donos;
  final bool enfeite;
  int quebra = 0;

  /// Lugar escolhido à mão, em fração do tampo.
  double? fr;
  int k = 0;
  double x = 0;
  double _d = 0, _ac = 0;
}

/// Parte a lista em [n] linhas o mais iguais possível.
List<int> reparte(List<double> ws, int n, double vao) {
  final total = ws.length, r = List.filled(total, 0);
  if (n <= 1 || total <= 1) return r;
  final ac = List.filled(total + 1, 0.0);
  for (var i = 0; i < total; i++) {
    ac[i + 1] = ac[i] + ws[i] + vao;
  }
  if (total * total * n > 400000) return _reparteMuitos(ac, n, r);
  final d = <List<double>>[], c = <List<int>>[];
  for (var k = 0; k < n; k++) {
    final dk = List.filled(total + 1, 1e9), ck = List.filled(total + 1, 0);
    for (var i = 0; i <= total; i++) {
      if (k == 0) {
        dk[i] = ac[i];
        continue;
      }
      for (var j = 0; j <= i; j++) {
        final v = math.max(d[k - 1][j], ac[i] - ac[j]);
        if (v < dk[i]) {
          dk[i] = v;
          ck[i] = j;
        }
      }
    }
    d.add(dk);
    c.add(ck);
  }
  var i = total;
  for (var k = n - 1; k >= 0; k--) {
    final j = c[k][i];
    for (var a = j; a < i; a++) {
      r[a] = k;
    }
    i = j;
  }
  return r;
}

/// A mesma divisão (menor largura máxima) por busca binária: o quadro do
/// design cresce com o quadrado do número de obras.
List<int> _reparteMuitos(List<double> ac, int n, List<int> r) {
  final total = r.length;
  int linhas(double teto, [List<int>? em]) {
    var k = 0, ini = 0;
    for (var i = 0; i < total; i++) {
      if (ac[i + 1] - ac[ini] > teto && i > ini) {
        k++;
        ini = i;
      }
      em?[i] = k;
    }
    return k + 1;
  }

  var a = 0.0, b = ac[total];
  for (var i = 0; i < 40; i++) {
    final m = (a + b) / 2;
    if (linhas(m) <= n) {
      b = m;
    } else {
      a = m;
    }
  }
  linhas(b, r);
  return r;
}

/// O menor número de linhas em que tudo cabe.
int menosLinhas(List<double> ws, double largura, double vao) {
  var n = 1, soma = 0.0;
  for (final w in ws) {
    if (soma > 0 && soma + w > largura + 1) {
      n++;
      soma = 0;
    }
    soma += w + vao;
  }
  return n;
}

/// Distribui os grupos entre [x0] e [x1] e abre espaço em volta dos que têm
/// lugar escolhido. Devolve da esquerda para a direita.
List<Grupo<T>> distribui<T>(
  List<Grupo<T>> gs,
  double x0,
  double x1, {
  required double margem,
  required double largura,
  required double u,
}) {
  var soma = 0.0, n = 0, somaAuto = 0.0;
  for (final g in gs) {
    soma += g.w;
    if (g.fr == null) {
      n++;
      somaAuto += g.w;
    }
  }
  final livre = math.max(0.0, x1 - x0 - soma);
  if (n > 0) {
    final vao = prende(livre / (n - 1 + .5), vaoGrupos, u * .36);
    final tot = somaAuto + vao * (n - 1);
    var x = math.max(x0, margem + (largura - tot) / 2);
    if (x + tot > x1) x = math.max(x0, x1 - tot);
    for (final g in gs) {
      if (g.fr != null) continue;
      g._d = x + g.w / 2;
      x += g.w + vao;
    }
  }
  for (final g in gs) {
    if (g.fr != null) {
      g._d = prende(margem + g.fr! * largura, x0 + g.w / 2, x1 - g.w / 2);
    }
  }
  final l = <Grupo<T>>[];
  for (final g in gs) {
    var i = l.length;
    while (i > 0 && l[i - 1]._d > g._d) {
      i--;
    }
    l.insert(i, g);
  }
  if (l.isEmpty) return l;
  // Blocos que se empurram até ninguém ficar por cima de ninguém.
  final blocos = <(double, double, List<Grupo<T>>)>[];
  var ac = 0.0;
  for (var i = 0; i < l.length; i++) {
    final g = l[i];
    if (i > 0) {
      final a = l[i - 1];
      final junto = !a.enfeite && !g.enfeite && (a.fr != null || g.fr != null);
      ac += (a.w + g.w) / 2 + (junto ? 2 : vaoGrupos);
    }
    g._ac = ac;
    final p = g.fr != null ? 60.0 : 1.0;
    var b = ((g._d - ac) * p, p, [g]);
    while (blocos.isNotEmpty && blocos.last.$1 / blocos.last.$2 > b.$1 / b.$2) {
      final o = blocos.removeLast();
      b = (o.$1 + b.$1, o.$2 + b.$2, [...o.$3, ...b.$3]);
    }
    blocos.add(b);
  }
  final lo = x0 + l.first.w / 2, hi = x1 - l.last.w / 2 - ac;
  for (final (s, p, membros) in blocos) {
    final m = math.max(lo, math.min(hi, s / p));
    for (final g in membros) {
      g.x = m + g._ac;
    }
  }
  return l;
}
