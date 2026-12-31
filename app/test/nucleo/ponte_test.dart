@TestOn('linux || windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

/// Precisa da biblioteca: `cargo build` em `nucleo/`. Vale a mais nova.
final _nome = Platform.isWindows ? 'nucleo.dll' : 'libnucleo.so';
final _lib =
    ([
            'release',
            'debug',
          ].map((p) => File('nucleo/target/$p/$_nome').absolute).where((f) => f.existsSync()).toList()
          ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync())))
        .firstOrNull
        ?.path;

final _servidor = Platform.environment['SERVIDOR_TESTE'];

void main() {
  if (_lib == null) {
    test('núcleo de verdade', () {}, skip: 'falta `cargo build` em nucleo/');
    return;
  }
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
    await File('${raiz.path}/Foto 10.png')
        .writeAsBytes(await File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png').readAsBytes());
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

  test('sem conta, o envio fica guardado e o arquivo já abre', () async {
    expect(n.conta.sessao, isNull);
    expect(n.sincronia.agora.conexao, Conexao.semConta);
    final f = File('${d.path}/a.txt')..writeAsStringSync('oi');
    final mudou = n.sincronia.observa().firstWhere((e) => e.pendentes == 1);
    final i = await n.transferencias.envia(f.path);
    await mudou.timeout(const Duration(seconds: 5));
    f.deleteSync();
    expect(i.estado, EstadoLocal.esperandoEnvio);
    expect(File(await n.arquivos.abre(Arquivos.servidor, i.id)).readAsStringSync(), 'oi');
    final t = (await n.transferencias.lista()).single;
    expect((t.item, t.estado), (i.id, EstadoTransferencia.esperandoRede));
    final p = (await n.sincronia.pendentes()).single;
    expect((p.descricao, p.acao, p.nome, p.onde), ('Enviar a.txt', AcaoPendente.envia, 'a.txt', ''));
    await n.cache.fixa(i.id, true);
    expect((await n.cache.fixados()).single.id, i.id);
    expect(((await n.cache.uso()).arquivos, (await n.cache.uso()).fixados), (0, 2));
    await n.transferencias.cancela(t.id);
    expect((await n.arquivos.lista(Arquivos.servidor, '')).total, 0);
    await n.cache.defineLimite(arquivos: 1000);
    expect((await n.cache.uso()).limite, 1000);
    await expectLater(
      n.conta.entra(servidor: 'http://127.0.0.1:9', usuario: 'x', senha: 'y', aparelho: 'z'),
      throwsA(isA<ErroNucleo>().having((e) => e.codigo, 'codigo', CodigoErro.semConexao)),
    );
  });

  test('sem conta: quem está no endereço, lixeira guardada, aparelhos', () async {
    Matcher erro(CodigoErro c) => throwsA(isA<ErroNucleo>().having((e) => e.codigo, 'codigo', c));
    final http = await HttpServer.bind('127.0.0.1', 0);
    var destes = true;
    http.listen((p) {
      p.response.write(destes ? '{"initialized":true,"server_name":"Casa","server_version":"0.7.0"}' : '<html>');
      unawaited(p.response.close());
    });
    final s = await n.conta.situacao('127.0.0.1:${http.port}/');
    expect((s.endereco, s.nome, s.versao, s.temDono), ('http://127.0.0.1:${http.port}', 'Casa', '0.7.0', true));
    destes = false;
    await expectLater(n.conta.situacao('127.0.0.1:${http.port}'), erro(CodigoErro.naoSuportado));
    await http.close(force: true);
    final l = await n.lixeira.lista();
    expect((l.itens.length, l.daRede), (0, false));
    await expectLater(n.aparelhos.lista(), erro(CodigoErro.semConta));
    await expectLater(
      n.atualizacoes.baixa(const VersaoNova(id: 'x', versao: '9', bytes: 1)).toList(),
      erro(CodigoErro.naoEncontrado),
    );
  });

  test('conta, envio e conflitos com o servidor de verdade', () async {
    final avisos = <EstadoTransferencia>[];
    final escuta = n.transferencias.observa().listen((t) => avisos.add(t.estado));
    Future<Sessao> entra(Function f) => Function.apply(f, const [], {
      #servidor: _servidor,
      #usuario: 'dono',
      #senha: 'uma senha de teste 1',
      #aparelho: 'Ponte',
    }) as Future<Sessao>;
    try {
      await entra(n.conta.entra);
    } on ErroNucleo {
      await entra(n.conta.cria);
    }
    expect(n.conta.sessao?.usuario, 'dono');
    final f = File('${d.path}/ponte.bin')..writeAsBytesSync(List.filled(3000000, 7));
    final i = await n.transferencias.envia(f.path, nome: '${novoId()}.bin');
    while ((await n.arquivos.item(Arquivos.servidor, i.id)).estado != EstadoLocal.noCache) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(avisos, containsAllInOrder([EstadoTransferencia.andando, EstadoTransferencia.pronta]));
    expect((await n.arquivos.espaco(Arquivos.servidor)).total, greaterThan(0));
    await n.arquivos.paraLixeira(Arquivos.servidor, [i.id]);
    while (n.sincronia.agora.pendentes > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(await n.sincronia.conflitos(), isEmpty);
    final lixo = (await n.lixeira.lista()).itens.where((x) => x.id == i.id).toList();
    expect((lixo.single.tipo, lixo.single.tamanho), (TipoLixo.arquivo, 3000000));
    final mudouLixo = n.lixeira.observa().first;
    final feito = await n.lixeira.excluiDeVez(lixo);
    expect((feito.feitos.single, feito.falhas.length), (i.id, 0));
    await mudouLixo.timeout(const Duration(seconds: 5));
    final este = (await n.aparelhos.lista()).first;
    expect((este.nome, este.este, este.versao), ('Ponte', true, versaoDoApp));
    expect((await n.aparelhos.renomeia(este.id, 'Ponte 2')).nome, 'Ponte 2');
    expect(n.conta.sessao?.aparelho, 'Ponte 2');
    await n.conta.sai();
    expect(n.conta.sessao, isNull);
    await escuta.cancel();
  }, skip: _servidor == null ? 'SERVIDOR_TESTE vazio' : false);
}
