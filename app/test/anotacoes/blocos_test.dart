import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/secoes/anotacoes/editor/blocos.dart';
import 'package:meu_drive/secoes/anotacoes/exemplos.dart';

void main() {
  test('ler e gravar devolve o mesmo documento', () {
    var n = 0;
    for (final m in exemplos()) {
      if (m.colecao != 'notas') continue;
      final d = leDoc(m.corpo!['doc']);
      if (d.isEmpty) continue;
      expect(jsonDecode(jsonEncode(gravaBlocos(leBlocos(d)))), jsonDecode(jsonEncode(d)), reason: '${m.id}');
      n++;
    }
    expect(n, greaterThan(40));
  });

  test('lista dentro de lista, citação com lista e marcas', () {
    final p = {'type': 'paragraph', 'content': [{'type': 'text', 'text': 'ação ', 'marks': [{'type': 'bold'}, {'type': 'link', 'attrs': {'href': 'https://a.b'}}]}, {'type': 'hardBreak'}, {'type': 'text', 'text': 'é'}]};
    final d = <Mapa>[
      {'type': 'bulletList', 'content': [
        {'type': 'listItem', 'content': [p, p, {'type': 'orderedList', 'content': [{'type': 'listItem', 'content': [p]}]}, p]},
        {'type': 'listItem', 'content': [p]},
      ]},
      {'type': 'taskList', 'content': [{'type': 'taskItem', 'attrs': {'checked': true}, 'content': [p]}]},
      {'type': 'blockquote', 'content': [p, {'type': 'bulletList', 'content': [{'type': 'listItem', 'content': [p]}]}]},
      {'type': 'estranho', 'attrs': {'x': 1}},
      p,
    ];
    expect(gravaBlocos(leBlocos(d)), d);
  });

  test('números escritos e datas', () {
    expect(leNumero('R\$ 1.250,50'), 1250.5);
    expect(leNumero('90 mil'), 90000);
    expect(leNumero('3 milhões'), 3000000);
    expect(leNumero('1.250'), 1250);
    expect(numeroTexto(84990, Formato.real), 'R\$\u00a084.990');
    expect(numeroTexto(12.5, Formato.pct), '12,5%');
    expect(semAcento('Ação É'), 'acao e');
  });
}
