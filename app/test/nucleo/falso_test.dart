import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';

// PNG de 1 por 1.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

ItemArquivo _item(String id, String nome, {TipoItem tipo = TipoItem.imagem, String pai = ''}) => ItemArquivo(
  fonte: Arquivos.servidor,
  id: id,
  pai: pai,
  nome: nome,
  tipo: tipo,
  mudadoEm: DateTime(2026),
);

void main() {
  test('a versão que o servidor vê é a do pubspec', () {
    final v = RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync());
    expect(v![1], versaoDoApp);
  });

  test('ids novos são UUID versão 7 e crescem', () async {
    final a = novoId();
    await Future<void>.delayed(const Duration(milliseconds: 3));
    final b = novoId();
    expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(a.compareTo(b), lessThan(0));
    final agora = DateTime.now().millisecondsSinceEpoch;
    expect(int.parse(a.replaceAll('-', '').substring(0, 12), radix: 16), closeTo(agora, 2000));
  });

  test('documentos: grava, avisa, busca sem acento, pagina', () async {
    final n = NucleoFalso();
    final avisos = <String>[];
    n.documentos.observa('notas').listen((a) => avisos.addAll(a.ids));
    for (var i = 0; i < 5; i++) {
      await n.documentos.grava('notas', 'n$i', {'titulo': 'Lição $i'});
    }
    expect((await n.documentos.busca('licao 3')).single.id, 'n3');
    final p1 = await n.documentos.lista('notas', limite: 2);
    final p2 = await n.documentos.lista('notas', limite: 2, depoisDe: p1.last.id);
    expect([...p1, ...p2].map((d) => d.id), ['n4', 'n3', 'n2', 'n1']);
    expect(avisos, ['n0', 'n1', 'n2', 'n3', 'n4']);
  });

  test('arquivos: ordem natural, mover para dentro de si falha, sem rede fica pendente', () async {
    final n = NucleoFalso()
      ..semeia([_item('a', 'Foto 10.jpg'), _item('b', 'Foto 2.jpg'), _item('p', 'Zebra', tipo: TipoItem.pasta)]);
    final l = await n.arquivos.lista(Arquivos.servidor, '');
    expect(l.itens.map((i) => i.id), ['p', 'b', 'a']);
    final r = await n.arquivos.move(Arquivos.servidor, ['p', 'a'], 'p');
    expect(r.falhas.keys, ['p']);
    expect((await n.arquivos.item(Arquivos.servidor, 'p')).itens, 1);
    await n.sincronia.ligaRede(false);
    await n.arquivos.renomeia(Arquivos.servidor, 'b', 'Mar.jpg');
    expect(n.sincronia.agora.pendentes, 1);
    await n.sincronia.ligaRede(true);
    expect(n.sincronia.agora.pendentes, 0);
  });

  testWidgets('miniatura que sai da tela antes de ficar pronta é cancelada', (t) async {
    final n = NucleoFalso()..seguraMiniaturas = true;
    n.miniaturasPorId['a'] = Miniatura(bytes: _png, largura: 1, altura: 1);
    Widget tela(bool mostra) => Directionality(
      textDirection: TextDirection.ltr,
      child: mostra
          ? Image(
              image: ImagemMiniatura(n, Arquivos.servidor, 'a', lado: 64),
              errorBuilder: (_, _, _) => const Text('sem'),
            )
          : const SizedBox(),
    );
    await t.pumpWidget(tela(true));
    expect(n.miniaturasCanceladas, isEmpty);
    await t.pumpWidget(tela(false));
    await t.pump();
    expect(n.miniaturasCanceladas, ['a']);

    // Voltou para a tela: pede de novo e aparece.
    n.seguraMiniaturas = false;
    await t.runAsync(() async {
      await t.pumpWidget(tela(true));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump();
    expect(t.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    expect(find.text('sem'), findsNothing);
  });

  testWidgets('arquivo sem miniatura cai no errorBuilder', (t) async {
    final n = NucleoFalso();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Image(
          image: ImagemMiniatura(n, Arquivos.servidor, 'x', lado: 64),
          errorBuilder: (_, _, _) => const Text('sem'),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text('sem'), findsOneWidget);
  });
}
