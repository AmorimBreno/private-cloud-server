/// As contas do mês, sem tela: que semana é de quem, e em que pista cada
/// evento fica.
library;

import '../../../dados/calendario.dart';
import '../cartoes/linhas.dart' show Pedaco;
import '../datas.dart';

export '../cartoes/linhas.dart' show Pedaco;

/// O domingo da semana 0.
const _zero = '1970-01-04';
int semanaNumero(String d) => (entreDias(_zero, d) / 7).floor();
String domingoDe(int w) => mais(_zero, w * 7);
int mesNumero(String d) => ano(d) * 12 + mes(d) - 1;
String mesTexto(int k) => '${(k ~/ 12).toString().padLeft(4, '0')}-${z2(k % 12 + 1)}';

/// Primeira semana e quantas semanas o mês [k] ocupa.
(int, int) medidaDoMes(int k) => _medidas[k] ??= () {
  final m = mesTexto(k), a = '$m-01';
  return (semanaNumero(a), ((diaSemana(a) + diasNoMes(m)) / 7).ceil());
}();
final _medidas = <int, (int, int)>{};

/// Quem atravessa a meia-noite mas dura menos de um dia mora só no primeiro.
String fimNoMes(Evento e) =>
    e.df != null && e.df!.compareTo(e.d) > 0 && !(e.h != null && e.dura < 1440) ? e.df! : e.d;

/// Um evento numa semana: colunas de [a] a [z], na pista [t].
class NaSemana {
  NaSemana(this.e, this.varios, this.a, this.z, this.p, this.k);
  final Evento e;
  final bool varios;
  final int a, z;
  final Pedaco p;
  final String k;
  int t = 0;
}

/// O pontilhado entre a ida e a volta.
class Fio {
  const Fio(this.cor, this.a, this.z, this.t, this.vem, this.vai);
  final String cor;
  final int a, z, t;
  final bool vem, vai;
}

/// Um evento sendo levado [n] dias.
class Levado {
  Levado(this.e, this.outra);
  final Evento e;

  /// A outra perna da viagem: ida e volta não se cruzam nem dividem o dia.
  final String? outra;
  int n = 0;

  Evento get novo {
    var d = mais(e.d, n);
    final o = outra;
    if (o != null) {
      final m = mais(o, e.perna == 'ida' ? -1 : 1);
      if (e.perna == 'ida' ? d.compareTo(m) > 0 : d.compareTo(m) < 0) d = m;
    }
    return comDia(e, d, e.df == null ? null : mais(e.df!, n));
  }
}

Evento comDia(Evento e, String d, String? df) => Evento(
  id: e.id,
  pagina: e.pagina,
  cal: e.cal,
  tipo: e.tipo,
  titulo: e.titulo,
  d: d,
  h: e.h,
  df: df,
  hf: e.hf,
  ini: e.ini,
  dura: e.dura,
  cor: e.cor,
  ev: e.ev,
  feito: e.feito,
  perna: e.perna,
  idade: e.idade,
  ocor: e.ocor,
  rep: e.rep,
  obra: e.obra,
  txt: e.txt,
);

/// Primeiro as faixas (quem vem de antes fica em cima e segue na mesma
/// altura), depois as pernas da viagem, que dividem a pista por causa do fio,
/// depois o resto na ordem do dia.
(List<NaSemana>, List<Fio>) pistas(int w, List<Evento> eventos, List<Estada> estadas) {
  final a = domingoDe(w), z = mais(a, 6), uso = <List<bool>>[];
  void poe(List<NaSemana> q) {
    var t = 0;
    bool bate() => q.any((i) {
      for (var c = i.a; c <= i.z; c++) {
        if (uso[t][c]) return true;
      }
      return false;
    });
    while (true) {
      if (t == uso.length) uso.add(List.filled(7, false));
      if (!bate()) break;
      t++;
    }
    for (final i in q) {
      i.t = t;
      uso[t].fillRange(i.a, i.z + 1, true);
    }
  }

  final l = <NaSemana>[
    for (final e in eventos)
      if (fimNoMes(e) case final f when e.d.compareTo(z) <= 0 && f.compareTo(a) >= 0)
        () {
          final v = f.compareTo(e.d) > 0, cor = e.d.compareTo(a) >= 0, sai = f.compareTo(z) > 0;
          return NaSemana(
            e,
            v,
            cor ? entreDias(a, e.d) : 0,
            sai ? 6 : entreDias(a, f),
            !v || cor && !sai
                ? Pedaco.so
                : cor
                ? Pedaco.ini
                : sai
                ? Pedaco.meio
                : Pedaco.fim,
            v ? '${e.id}|$w' : e.id,
          );
        }(),
  ];
  final faixas = [for (final i in l) if (i.varios) i];
  final ordem = {for (final (n, i) in faixas.indexed) i: n};
  faixas.sort((p, q) {
    var r = p.e.d.compareTo(q.e.d);
    if (r == 0) r = fimNoMes(q.e).compareTo(fimNoMes(p.e));
    return r != 0 ? r : ordem[p]! - ordem[q]!;
  });
  for (final i in faixas) {
    poe([i]);
  }
  final voos = <String, List<NaSemana>>{};
  for (final i in l) {
    if (i.e.perna != null) (voos[i.e.nid!] ??= []).add(i);
  }
  for (final q in voos.values) {
    if (q.length > 1 && q[0].a == q[1].a) {
      for (final i in q) {
        poe([i]);
      }
    } else {
      poe(q);
    }
  }
  for (final i in l) {
    if (!i.varios && i.e.perna == null) poe([i]);
  }

  // o fio só passa onde a pista está livre e no vão entre dois cartões
  final fios = <Fio>[];
  for (final s in estadas) {
    final fa = entreDias(a, s.d), fz = entreDias(a, s.df);
    if (fa >= 7 || fz < 0 || fz <= fa) continue;
    final t = l.where((q) => q.e.nid == s.nid).firstOrNull?.t ?? 0;
    bool cheio(int c) => l.any((i) => i.t == t && i.a <= c && i.z >= c);
    final trechos = <List<int>>[], de = fa < 0 ? 0 : fa, ate = fz > 6 ? 6 : fz;
    for (var c = de; c <= ate; c++) {
      if (cheio(c)) {
        if (c < ate && cheio(c + 1) && !l.any((i) => i.t == t && i.a <= c && i.z > c)) trechos.add([c + 1, c]);
      } else if (trechos.isNotEmpty && trechos.last[1] == c - 1 && trechos.last[0] < c) {
        trechos.last[1] = c;
      } else {
        trechos.add([c, c]);
      }
    }
    for (final q in trechos) {
      fios.add(Fio(s.cor, q[0], q[1], t, q[0] == 0 && fa < 0, q[1] == 6 && fz > 6));
    }
  }
  return (l, fios);
}
