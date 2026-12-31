import '../../../dados/anotacoes.dart' show Doc, Mapa;
import 'rico.dart';

/// O que uma linha do documento é.
enum Tb { p, h, ul, ol, tarefa, codigo, risco, imagem, base, lousa, pdf, tabela, outro }

var _conta = 0;

/// Um bloco do documento, imutável. A lista é plana: o recuo diz de quem ele é
/// filho. O [id] segue o bloco enquanto ele muda.
class Bloco {
  Bloco(this.t, {this.r = Rico.vazio, this.nivel = 1, this.fundo = 0, this.feito = false, this.cita = false, this.no, int? id})
    : id = id ?? ++_conta;
  final int id;
  final Tb t;
  final Rico r;

  /// Do título: 1, 2 ou 3.
  final int nivel;

  /// Quantas listas por fora. Um parágrafo com recuo continua o item de cima.
  final int fundo;
  final bool feito, cita;

  /// O nó inteiro, para o que não é texto.
  final Mapa? no;

  bool get temTexto => t.index <= Tb.codigo.index;
  bool get lista => t == Tb.ul || t == Tb.ol || t == Tb.tarefa;
  Mapa get attrs => (no?['attrs'] as Map?)?.cast() ?? const {};

  Bloco com({Tb? t, Rico? r, int? nivel, int? fundo, bool? feito, bool? cita, Mapa? no, int? id}) => Bloco(
    t ?? this.t, r: r ?? this.r, nivel: nivel ?? this.nivel, fundo: fundo ?? this.fundo, //
    feito: feito ?? this.feito, cita: cita ?? this.cita, no: no ?? this.no, id: id ?? this.id,
  );

  /// O mesmo conteúdo, como outro bloco.
  Bloco get gemeo => com(id: ++_conta);
  Bloco comAttrs(Mapa a) => com(no: {...?no, 'attrs': {...attrs, ...a}});

  static Bloco atomo(Tb t, [Mapa attrs = const {}]) => Bloco(t, no: {'type': _nome[t]!, if (attrs.isNotEmpty) 'attrs': attrs});
}

const _nome = {
  Tb.risco: 'horizontalRule', Tb.imagem: 'image', Tb.base: 'base', Tb.lousa: 'lousa', Tb.pdf: 'pdf', Tb.tabela: 'table', //
};
const _listas = {'bulletList': Tb.ul, 'orderedList': Tb.ol, 'taskList': Tb.tarefa};

List<Bloco> leBlocos(Doc doc, {int limite = 1 << 30}) {
  final r = <Bloco>[];
  void le(Object? x, int fundo, bool cita) {
    if (x is! Map || r.length >= limite) return;
    final tipo = x['type'], filhos = x['content'];
    final a = x['attrs'] as Map? ?? const {};
    switch (tipo) {
      case 'paragraph':
        r.add(Bloco(Tb.p, r: Rico.le(filhos), fundo: fundo, cita: cita));
      case 'heading':
        r.add(Bloco(Tb.h, r: Rico.le(filhos), nivel: ((a['level'] as num?)?.toInt() ?? 1).clamp(1, 3), fundo: fundo, cita: cita));
      case 'codeBlock':
        r.add(Bloco(Tb.codigo, r: Rico(Rico.le(filhos).t), fundo: fundo, cita: cita, no: {'type': 'codeBlock', if (a.isNotEmpty) 'attrs': a.cast<String, Object?>()}));
      case 'blockquote':
        for (final f in filhos as List? ?? const []) {
          le(f, fundo, true);
        }
      case 'bulletList' || 'orderedList' || 'taskList':
        for (final item in filhos as List? ?? const []) {
          if (item is! Map) continue;
          final l = item['content'] as List? ?? const [];
          final cabeca = l.isNotEmpty && l.first is Map && (l.first as Map)['type'] == 'paragraph';
          r.add(Bloco(
            _listas[tipo]!,
            r: cabeca ? Rico.le((l.first as Map)['content']) : Rico.vazio,
            fundo: fundo,
            cita: cita,
            feito: (item['attrs'] as Map?)?['checked'] == true,
          ));
          for (final f in l.skip(cabeca ? 1 : 0)) {
            le(f, fundo + 1, cita);
          }
        }
      default:
        final t = _nome.entries.where((e) => e.value == tipo).firstOrNull?.key ?? Tb.outro;
        r.add(Bloco(t, no: x.cast<String, Object?>(), fundo: fundo, cita: cita));
    }
  }

  for (final x in doc) {
    le(x, 0, false);
  }
  return r;
}

Doc gravaBlocos(List<Bloco> bs) {
  // A linha vazia que o editor deixa no fim não conta.
  var fim = bs.length;
  while (fim > 1 && bs[fim - 1].t == Tb.p && bs[fim - 1].r.semNada && bs[fim - 1].fundo == 0 && !bs[fim - 1].cita) {
    fim--;
  }
  final doc = <Mapa>[];
  for (var i = 0; i < fim;) {
    var z = i + 1;
    while (z < fim && bs[z].cita == bs[i].cita) {
      z++;
    }
    final c = _corpo(bs, i, z, 0);
    bs[i].cita ? doc.add({'type': 'blockquote', 'content': c}) : doc.addAll(c);
    i = z;
  }
  return doc.isEmpty ? [{'type': 'paragraph'}] : doc;
}

Mapa _no(Bloco b) {
  final c = b.r.nos(cru: b.t == Tb.codigo);
  return switch (b.t) {
    Tb.h => {'type': 'heading', 'attrs': {'level': b.nivel}, if (c.isNotEmpty) 'content': c},
    Tb.codigo => {...?b.no, 'type': 'codeBlock', if (c.isNotEmpty) 'content': c},
    _ when b.no != null => b.no!,
    _ => {'type': 'paragraph', if (c.isNotEmpty) 'content': c},
  };
}

List<Mapa> _corpo(List<Bloco> bs, int i, int fim, int d) {
  final r = <Mapa>[];
  while (i < fim) {
    final b = bs[i];
    if (!b.lista) {
      r.add(_no(b));
      i++;
      continue;
    }
    final itens = <Mapa>[];
    while (i < fim && bs[i].t == b.t && (bs[i].fundo <= d || itens.isEmpty)) {
      var z = i + 1;
      while (z < fim && bs[z].fundo > d) {
        z++;
      }
      final c = bs[i].r.nos();
      itens.add({
        'type': b.t == Tb.tarefa ? 'taskItem' : 'listItem',
        if (b.t == Tb.tarefa) 'attrs': {'checked': bs[i].feito},
        'content': [{'type': 'paragraph', if (c.isNotEmpty) 'content': c}, ..._corpo(bs, i + 1, z, d + 1)],
      });
      i = z;
    }
    r.add({'type': _listas.entries.firstWhere((e) => e.value == b.t).key, 'content': itens});
  }
  return r;
}
