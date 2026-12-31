import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/conflitos.dart';
import 'package:meu_drive/envios/conflito.dart';
import 'package:meu_drive/secoes/arquivos/visualizador.dart';

import 'apoio.dart';

final _tcc = Conflito(
  id: 'c1',
  colecao: 'arquivos',
  alvo: 'tcc',
  nome: 'Relatório TCC.docx',
  minha: const {'nome': 'Relatório TCC (versão deste aparelho).docx', 'tamanho': 2600000, 'hash': 'a'},
  doServidor: const {'nome': 'Relatório TCC.docx', 'tamanho': 2600000, 'hash': 'b'},
  em: hoje,
  copia: 'tcc2',
  minhaEm: DateTime(2026, 12, 14, 14, 20),
  doServidorEm: DateTime(2026, 12, 14, 14, 31),
  aparelho: 'Galaxy S23',
);

Object _p(String t) => {
  'type': 'paragraph',
  'content': [
    {'type': 'text', 'text': t},
  ],
};

final _nota = Conflito(
  id: 'c2',
  colecao: Colecoes.notas,
  alvo: 'n1',
  nome: 'Mala do Japão',
  minha: {
    'titulo': 'Mala do Japão',
    'doc': [_p('Passaporte e visto'), _p('Adaptador de tomada'), _p('Remédio para enjoo')],
  },
  doServidor: {
    'titulo': 'Mala do Japão',
    'doc': [_p('Passaporte e visto'), _p('Adaptador de tomada, dois'), _p('Casaco')],
  },
  em: hoje,
  copia: 'n2',
  minhaEm: DateTime(2026, 12, 13, 9, 5),
);

ItemArquivo _doc(String id, String nome) => ItemArquivo(
  fonte: 'servidor', id: id, pai: '', nome: nome, tipo: TipoItem.texto, //
  tamanho: 2600000, mudadoEm: hoje, estado: EstadoLocal.noCache,
);

Future<Mesa> com(WidgetTester t, List<Conflito> l, {double densidade = 1}) async {
  final m = Mesa(t);
  m.nucleo.semeia([_doc('tcc', _tcc.nome), _doc('tcc2', 'Relatório TCC (versão deste aparelho).docx')]);
  m.nucleo.aparelhos.semeados.add(
    Aparelho(id: 's23', nome: 'Galaxy S23', tipo: TipoAparelho.celular, vistoEm: hoje),
  );
  m.nucleo.sincronia.semeados.addAll(l);
  await m.abre(densidade: densidade);
  await t.runAsync(() => m.conflitos.le());
  await m.assenta();
  return m;
}

/// O isolate que lê o documento precisa de tempo de verdade.
Future<void> espera(Mesa m) async {
  for (var k = 0; k < 8; k++) {
    await m.assenta(200);
    await m.t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  }
  await m.assenta();
}

void main() {
  setUpAll(carregaFonte);

  testWidgets('pelo cartão, uma depois da outra', (t) async {
    final s = t.ensureSemantics();
    final m = await com(t, [_tcc, _nota]);
    await m.toca(RegExp('Duas versões, 2 para escolher'));
    await espera(m);
    expect(find.byType(EscolheVersao), findsOneWidget);
    expect(find.text('Mudou nos dois aparelhos'), findsOneWidget);
    expect(find.text('hoje, 14:20'), findsOneWidget);
    expect(find.text('hoje, 14:31'), findsOneWidget);
    expect(find.text('1 de 2'), findsOneWidget);
    await m.toca('Galaxy S23, hoje, 14:31');
    await m.toca('Pronto');
    await espera(m);
    expect(m.nucleo.sincronia.resolvidos, [('c1', EscolhaConflito.doServidor)]);

    // A nota: o texto de cada lado e o que só ele tem.
    expect(find.text('Mala do Japão'), findsNWidgets(3));
    expect(find.text('Remédio para enjoo'), findsOneWidget);
    expect(find.text('Casaco'), findsOneWidget);
    expect(find.text('ontem, 09:05'), findsOneWidget);
    expect(find.text('Servidor'), findsOneWidget);
    await m.toca('Guardar as duas');
    await m.toca('Pronto');
    await m.assenta();
    expect(m.nucleo.sincronia.resolvidos.last, ('c2', EscolhaConflito.ambas));
    expect(find.byType(EscolheVersao), findsNothing);
    expect(find.text('Duas versões'), findsNothing);
    expect(t.binding.hasScheduledFrame, isFalse);
    s.dispose();
  });

  testWidgets('pelo próprio item, só a dele; Esc não escolhe nada', (t) async {
    final s = t.ensureSemantics();
    final m = await com(t, [_nota, _tcc]);
    await m.secao.abre(_doc('tcc2', 'x.docx'));
    await espera(m);
    expect(find.text('Relatório TCC.docx'), findsWidgets);
    expect(find.text('1 de 2'), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await m.assenta();
    expect(find.byType(EscolheVersao), findsNothing);
    expect(m.nucleo.sincronia.resolvidos, isEmpty);
    await m.secao.abre(_doc('tcc', 'x.docx'));
    await espera(m);
    await m.toca('Pronto');
    await m.assenta();
    expect(m.nucleo.sincronia.resolvidos, [('c1', EscolhaConflito.minha)]);
    expect(m.conflitos.lista.length, 1);
    // Resolvido, o item volta a abrir como sempre.
    await m.secao.abre(_doc('tcc', 'x.docx'));
    await m.assenta();
    expect(find.byType(EscolheVersao), findsNothing);
    expect(find.byType(Visualizador), findsOneWidget);
    s.dispose();
  });

  testWidgets('sem conexão, o cartão fala da conexão', (t) async {
    final m = await com(t, [_tcc]);
    expect(find.text('Duas versões'), findsOneWidget);
    await m.nucleo.sincronia.ligaRede(false);
    await m.assenta();
    expect(find.text('Duas versões'), findsNothing);
    expect(find.text('Sem conexão'), findsOneWidget);
  });

  testWidgets('fotos do conflito', (t) async {
    final s = t.ensureSemantics();
    final m = await com(t, [_tcc, _nota], densidade: 2);
    await m.secao.abre(_doc('tcc', 'x.docx'));
    await espera(m);
    await m.foto('Conflito');
    await m.toca('Pronto');
    await m.assenta();
    await m.foto('ConflitoCartao');
    await m.toca(RegExp('Duas versões, 1'));
    await espera(m);
    await m.foto('ConflitoNota');
    s.dispose();
  });
}
