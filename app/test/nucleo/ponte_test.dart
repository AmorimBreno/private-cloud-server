@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

/// Precisa da biblioteca: `cargo build --release` em `nucleo/`.
final _lib = ['release', 'debug']
    .map((p) => File('nucleo/target/$p/libnucleo.so').absolute)
    .where((f) => f.existsSync())
    .firstOrNull
    ?.path;

void main() {
  late Directory d;
  late Nucleo n;
  setUp(() async {
    d = await Directory.systemTemp.createTemp('nucleo');
    n = await abreNucleo(pasta: '${d.path}/dados', biblioteca: _lib);
  });
  tearDown(() async {
    await n.fecha();
    await d.delete(recursive: true);
  });

  test('documentos atravessam a ponte e avisam', () async {
    final aviso = n.documentos.observa(Colecoes.notas).first;
    final g = await n.documentos.grava(Colecoes.notas, 'a', {
      'titulo': 'Café',
      'doc': [1, null, 2.5],
    });
    expect((g.versao, g.pendente), (1, true));
    expect((await aviso.timeout(const Duration(seconds: 5))).ids, ['a']);
    expect((await n.documentos.le(Colecoes.notas, 'a'))!.corpo, {
      'titulo': 'Café',
      'doc': [1, null, 2.5],
    });
    expect((await n.documentos.busca('caf')).single.id, 'a');
    await n.documentos.lote([
      const MudancaDocumento.apaga(Colecoes.notas, 'a'),
      const MudancaDocumento.grava(Colecoes.ajustes, 'b', {'x': 1}),
    ]);
    expect(await n.documentos.le(Colecoes.notas, 'a'), isNull);
  });

  test('pasta local: lista, erro tipado, miniatura e cancelamento', () async {
    final raiz = await Directory('${d.path}/r').create();
    await File('${raiz.path}/Foto 10.png').writeAsBytes(await File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png').readAsBytes());
    await File('${raiz.path}/Foto 2.txt').writeAsString('oi');
    final f = await n.arquivos.abrePasta(raiz.path);
    final p = await n.arquivos.lista(f.id, '');
    expect(p.itens.map((i) => i.nome), ['Foto 2.txt', 'Foto 10.png']);
    await expectLater(
      n.arquivos.abre(f.id, '../dados/dados.db', baixa: true),
      throwsA(isA<ErroNucleo>().having((e) => e.codigo, 'codigo', CodigoErro.foraDaRaiz)),
    );
    final m = await n.miniaturas.pede(f.id, 'Foto 10.png', lado: 64).pronta;
    expect((m!.largura, m.altura), (64, 64));
    final c = n.miniaturas.pede(f.id, 'Foto 10.png', lado: 96)..cancela();
    expect(await c.pronta, isNull);
    expect(await n.miniaturas.pede(f.id, 'Foto 2.txt', lado: 64).pronta, isNull);
    final t = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      await n.arquivos.lista(f.id, '');
    }
    // ignore: avoid_print
    print('ida e volta pela ponte: ${t.elapsedMicroseconds ~/ 100} µs');
  });
}
