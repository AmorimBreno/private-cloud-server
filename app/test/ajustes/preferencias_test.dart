import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/ajustes.dart';
import 'package:meu_drive/dados/sistema.dart';
import 'package:meu_drive/nucleo/nucleo.dart' show versaoDoApp;

void main() {
  late Directory pasta;
  setUp(() => pasta = Directory.systemTemp.createTempSync('ajustes'));
  tearDown(() => pasta.deleteSync(recursive: true));
  File arquivo() => File('${pasta.path}/ajustes.json');

  test('o que muda volta na próxima abertura', () async {
    final a = await Ajustes.abre(pasta.path);
    expect((a.telaInicial, a.continuaEnviando, a.leves, a.silencio, a.atualizaSozinho), ('arquivos', true, false, true, false));
    expect([for (final t in TipoAviso.values) a.avisa(t)], [true, true, false, true]);
    var avisos = 0;
    a.addListener(() => avisos++);
    a
      ..telaInicial = 'calendario'
      ..continuaEnviando = false
      ..leves = true
      ..leves = true
      ..silencio = false
      ..atualizaSozinho = true
      ..poeAviso(TipoAviso.envios, true)
      ..poeInstalada('1.2', ['Algo novo']);
    expect(avisos, 7);
    await a.guardado();
    final b = await Ajustes.abre(pasta.path);
    expect((b.telaInicial, b.continuaEnviando, b.leves, b.silencio, b.atualizaSozinho), ('calendario', false, true, false, true));
    expect(b.avisa(TipoAviso.envios), isTrue);
    expect(b.instalada!.$1, '1.2');
    expect(b.instalada!.$2, ['Algo novo']);
    expect(pasta.listSync(), hasLength(1), reason: 'sem arquivo pela metade');
  });

  test('arquivo ruim vale como o padrão e volta a funcionar', () async {
    for (final ruim in ['{"leves": tr', '[1,2]', '', '{"leves":"sim","telaInicial":3,"novidades":7}']) {
      arquivo().writeAsStringSync(ruim);
      final a = await Ajustes.abre(pasta.path);
      expect((a.leves, a.telaInicial), (false, 'arquivos'), reason: ruim);
      a.leves = true;
      await a.guardado();
      expect((await Ajustes.abre(pasta.path)).leves, isTrue);
    }
  });

  test('sem arquivo, nada vai ao disco', () async {
    final a = Ajustes()..leves = true;
    await a.guardado();
    expect(pasta.listSync(), isEmpty);
  });

  test('o lançamento é marcado uma vez por dia', () {
    final a = Ajustes();
    expect(a.marcaLancamento('2026-12-31', 'x'), isTrue);
    expect(a.marcaLancamento('2026-12-31', 'x'), isFalse);
    expect(a.marcaLancamento('2027-01-01', 'x'), isTrue);
  });

  test('a versão do app é a do pubspec', () {
    final v = RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(versaoDoApp, v);
  });

  test('o instalador roda calado e só reabre se pedirem', () {
    expect(InstaladorDoWindows.argumentos(reabre: true), containsAll(['/SILENT', '/REABRE=1']));
    expect(InstaladorDoWindows.argumentos(reabre: false), isNot(contains('/REABRE=1')));
    expect(File('instalador/meu_drive.iss').readAsStringSync(), contains('param:REABRE'));
  });
}
