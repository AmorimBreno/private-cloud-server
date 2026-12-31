import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

/// Texto com marcas. Imutável: cada mudança devolve outro. As marcas ficam num
/// inteiro por unidade de texto, então trocar um pedaço é copiar uma faixa.
class Rico {
  const Rico(this.t, [this.m]);
  final String t;
  final Uint32List? m;

  static const vazio = Rico('');
  static const negrito = 1, italico = 2, riscado = 4, codigo = 8, marca = 16, sublinha = 32;
  static const _elo = 8; // daqui para cima, o número do link + 1
  static const _nomes = {
    'bold': negrito, 'italic': italico, 'strike': riscado, 'code': codigo, 'highlight': marca, 'underline': sublinha, //
  };
  static final _links = <String>[];
  static final _doLink = <String, int>{};
  static int linkPara(String u) => (_doLink.putIfAbsent(u, () => (_links..add(u)).length)) << _elo;
  static String? linkDe(int m) => m >> _elo == 0 ? null : _links[(m >> _elo) - 1];

  int get n => t.length;
  bool get semNada => t.isEmpty;
  int em(int i) => m == null || i < 0 || i >= n ? 0 : m![i];

  /// De nós `text`/`hardBreak` do documento.
  factory Rico.le(Object? nos) {
    if (nos is! List || nos.isEmpty) return vazio;
    final b = StringBuffer();
    final faixas = <(int, int, int)>[];
    for (final x in nos) {
      if (x is! Map) continue;
      final s = x['type'] == 'hardBreak' ? '\n' : '${x['text'] ?? ''}';
      var k = 0;
      for (final q in (x['marks'] as List? ?? const [])) {
        if (q is! Map) continue;
        if (q['type'] == 'link') {
          k |= linkPara('${(q['attrs'] as Map?)?['href'] ?? ''}');
        } else {
          k |= _nomes[q['type']] ?? 0;
        }
      }
      if (k != 0) faixas.add((b.length, b.length + s.length, k));
      b.write(s);
    }
    if (faixas.isEmpty) return Rico('$b');
    final m = Uint32List(b.length);
    for (final (a, z, k) in faixas) {
      m.fillRange(a, z, k);
    }
    return Rico('$b', m);
  }

  List<Map<String, Object?>> nos({bool cru = false}) {
    if (cru) return [if (t.isNotEmpty) {'type': 'text', 'text': t}];
    final r = <Map<String, Object?>>[];
    cada((a, z, k) {
      final marcas = [
        for (final e in _nomes.entries) if (k & e.value != 0) {'type': e.key},
        if (linkDe(k) case final u?) {'type': 'link', 'attrs': {'href': u}},
      ];
      final l = t.substring(a, z).split('\n');
      for (var i = 0; i < l.length; i++) {
        if (i > 0) r.add({'type': 'hardBreak'});
        if (l[i].isNotEmpty) r.add({'type': 'text', if (marcas.isNotEmpty) 'marks': marcas, 'text': l[i]});
      }
    });
    return r;
  }

  /// Uma chamada por faixa de marcas iguais.
  void cada(void Function(int a, int z, int marcas) f) {
    if (n == 0) return;
    if (m == null) return f(0, n, 0);
    for (var a = 0; a < n;) {
      var z = a + 1;
      while (z < n && m![z] == m![a]) {
        z++;
      }
      f(a, z, m![a]);
      a = z;
    }
  }

  Rico pedaco(int a, [int? z]) {
    z ??= n;
    if (a == 0 && z == n) return this;
    return Rico(t.substring(a, z), m == null ? null : m!.sublist(a, z));
  }

  Rico operator +(Rico o) => troca(n, n, o);

  Rico troca(int a, int z, Rico o) {
    final s = t.replaceRange(a, z, o.t);
    if (m == null && o.m == null) return Rico(s);
    final r = Uint32List(s.length);
    if (m != null) {
      r.setRange(0, a, m!);
      r.setRange(a + o.n, s.length, m!, z);
    }
    if (o.m != null) r.setRange(a, a + o.n, o.m!);
    return Rico(s, r);
  }

  /// Texto novo com as marcas [k] inteiras.
  static Rico com(String t, int k) => k == 0 ? Rico(t) : Rico(t, Uint32List(t.length)..fillRange(0, t.length, k));

  bool tem(int a, int z, int bit) {
    if (m == null || a >= z) return false;
    for (var i = a; i < z; i++) {
      if (m![i] & bit == 0) return false;
    }
    return true;
  }

  Rico poe(int a, int z, int bit, bool liga) {
    if (a >= z) return this;
    final r = m == null ? Uint32List(n) : Uint32List.fromList(m!);
    for (var i = a; i < z; i++) {
      r[i] = liga ? r[i] | bit : r[i] & ~bit;
    }
    return Rico(t, r);
  }

  Rico poeLink(int a, int z, String? u) {
    final r = m == null ? Uint32List(n) : Uint32List.fromList(m!);
    final k = u == null ? 0 : linkPara(u);
    for (var i = a; i < z; i++) {
      r[i] = (r[i] & ((1 << _elo) - 1)) | k;
    }
    return Rico(t, r);
  }

  /// O texto pronto para desenhar. [compoe] é a faixa que o teclado do sistema
  /// ainda está compondo.
  TextSpan span(TextStyle base, {Color forte = const Color(0xff16181d), bool feito = false, TextRange compoe = TextRange.empty}) {
    if (m == null && !compoe.isValid && !feito) return TextSpan(text: t, style: base);
    final f = <TextSpan>[];
    cada((a, z, k) {
      void poe(int a, int z, bool sub) {
        if (a >= z) return;
        final riscos = [
          if (k & riscado != 0 || feito) TextDecoration.lineThrough,
          if (k & sublinha != 0 || linkDe(k) != null || sub) TextDecoration.underline,
        ];
        f.add(TextSpan(
          text: t.substring(a, z),
          style: TextStyle(
            fontWeight: k & negrito != 0 ? FontWeight.w600 : null,
            fontVariations: k & negrito != 0 ? const [FontVariation.weight(600)] : null,
            fontStyle: k & italico != 0 ? FontStyle.italic : null,
            color: linkDe(k) != null
                ? const Color(0xff2f62b8)
                : k & negrito != 0 && !feito
                ? forte
                : null,
            fontFamily: k & codigo != 0 ? 'Menlo' : null,
            fontFamilyFallback: k & codigo != 0 ? monoespacadas : null,
            fontSize: k & codigo != 0 ? base.fontSize! * .88 : null,
            decoration: riscos.isEmpty ? null : TextDecoration.combine(riscos),
            decorationColor: feito && k & riscado == 0 ? const Color(0x5916181d) : null,
          ),
        ));
      }

      if (!compoe.isValid) return poe(a, z, false);
      final c = math.max(a, math.min(compoe.start, z)), d = math.min(z, math.max(compoe.end, a));
      poe(a, math.min(c, d), false);
      poe(c, d, true);
      poe(math.max(c, d), z, false);
    });
    return TextSpan(children: f, style: base);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Rico || other.t != t) return false;
    for (var i = 0; i < n; i++) {
      if (em(i) != other.em(i)) return false;
    }
    return true;
  }

  @override
  int get hashCode => t.hashCode;
}

const monoespacadas = ['Consolas', 'SF Mono', 'Roboto Mono', 'DejaVu Sans Mono', 'monospace'];
