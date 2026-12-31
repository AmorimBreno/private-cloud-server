import 'dart:math' as math;

import '../../../dados/entretenimento.dart';
import 'fileira.dart';
import 'generos.dart';

/// Escolhe o que Descobrir mostra. Tudo sai da própria coleção.
class Recomenda {
  Recomenda(this.loja, this.tipos);
  final LojaEntretenimento loja;
  final List<TipoObra> tipos;

  /// Só o que ainda não foi visto nem começado.
  late final List<Titulo> todos = loja.lista(tipos, const [Estado.sugestao, Estado.fila]);
  List<Titulo> acervo(Genero g) => g.id.isEmpty ? todos : [for (final o in todos) if (g.tem(o.genero)) o];

  List<Titulo> emAlta(Genero g) {
    double peso(Titulo o) => (o.media ?? 0) + ((o.ano ?? 0) >= loja.hoje.year - 1 ? .5 : 0);
    return _primeiros(
      [
        for (final o in acervo(g))
          if (!loja.breve(o) && !(o.serial && o.temps.first.lancados == 0 && o.temps.first.eps > 0)) o,
      ],
      (a, b) => peso(b).compareTo(peso(a)),
      10,
    );
  }

  List<Titulo> novos(Genero g) => _primeiros(
    [for (final o in acervo(g)) if ((o.ano ?? 0) >= loja.hoje.year - 1) o],
    (a, b) => a.ano != b.ano ? b.ano! - a.ano! : b.id.compareTo(a.id),
    10,
  );

  /// "Parecido com ...": gêneros em comum, mesmo estúdio e a nota que dei.
  List<ItemFileira> baseado(Genero g) {
    final vi = [
      for (final o in loja.lista(tipos, const [Estado.fim])) if (o.nota == 0 || o.nota >= 4) o,
      ...loja.lista(tipos, const [Estado.andamento]),
    ];
    if (vi.isEmpty) return const [];
    // cada gênero vira um bit: comparar milhares de obras custa quase nada
    final bit = <String, int>{}, gosto = <String, double>{};
    int mapa(Titulo o) {
      var m = 0;
      for (final x in o.genero) {
        m |= 1 << (bit[x] ??= math.min(bit.length, 61));
      }
      return m;
    }

    for (final o in vi) {
      for (final x in o.genero) {
        gosto[x] = (gosto[x] ?? 0) + (o.nota == 0 ? 3 : o.nota);
      }
    }
    final mapas = [for (final o in vi) mapa(o)];
    final topo = g.id.isEmpty ? {for (final o in emAlta(g).take(4)) o.id} : const <String>{};
    final l = <(Titulo, double, Titulo)>[];
    for (final o in acervo(g)) {
      if (topo.contains(o.id) || o.genero.isEmpty) continue;
      final meu = mapa(o);
      Titulo? par;
      var melhor = -1.0;
      for (var i = 0; i < vi.length; i++) {
        final x = vi[i];
        final s = _bits(meu & mapas[i]) + (x.de != null && x.de == o.de ? 1.5 : 0) + x.nota * .05;
        if (s > melhor) {
          melhor = s;
          par = x;
        }
      }
      if (par == null || melhor < 1) continue;
      final media = o.genero.fold(0.0, (s, x) => s + (gosto[x] ?? 0)) / o.genero.length;
      l.add((o, media + melhor * 3, par));
    }
    return [
      for (final (o, _, par) in _primeiros(l, (a, b) => b.$2.compareTo(a.$2), 10))
        (o: o, por: 'Parecido com ${par.titulo}'),
    ];
  }

  static int _bits(int x) {
    var n = 0;
    while (x != 0) {
      x &= x - 1;
      n++;
    }
    return n;
  }

  /// Os [n] primeiros, mantendo a ordem original nos empates.
  static List<T> _primeiros<T>(List<T> l, int Function(T, T) compara, int n) {
    final i = [for (final (k, x) in l.indexed) (k, x)]
      ..sort((a, b) {
        final c = compara(a.$2, b.$2);
        return c != 0 ? c : a.$1 - b.$1;
      });
    return [for (final (_, x) in i.take(n)) x];
  }
}
