import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/ajustes.dart';
import 'package:meu_drive/dados/atualizacao.dart';
import 'package:meu_drive/dados/central_avisos.dart';
import 'package:meu_drive/dados/fechamento.dart';
import 'package:meu_drive/dados/sistema.dart';
import 'package:meu_drive/montagem.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/ajustes/secao.dart';
import 'package:meu_drive/secoes/calendario/avisos.dart';
import 'package:meu_drive/secoes/calendario/datas.dart';
import 'package:meu_drive/secoes/entretenimento/exemplos.dart' show gravaExemplos;

Future<void> _respira() => Future<void>.delayed(const Duration(milliseconds: 5));

class _Fim {
  _Fim(this.n, {bool continua = true, Future<Future<void> Function()?> Function()? prepara}) {
    f = Fechamento(
      fila: FilaDeEnvios(n),
      continuaEnviando: () => continua,
      esconde: _faz('esconde'),
      mostra: _faz('mostra'),
      grava: _faz('grava'),
      guarda: _faz('guarda'),
      encerra: _faz('encerra'),
      prepara: prepara,
    );
  }
  final NucleoFalso n;
  final passos = <String>[];
  late final Fechamento f;
  Future<void> Function() _faz(String x) =>
      () async => passos.add(x);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fechar', () {
    test('sem envio, grava e termina', () async {
      final x = _Fim(NucleoFalso());
      await x.f.fecha();
      expect(x.passos, ['esconde', 'guarda', 'encerra']);
    });

    test('com envio, some e só termina quando a fila acaba', () async {
      final n = NucleoFalso(), x = _Fim(n);
      await n.transferencias.envia('/a/um.txt');
      await n.transferencias.envia('/a/dois.txt');
      final [a, b] = await n.transferencias.lista();
      final fim = x.f.fecha();
      await _respira();
      expect(x.passos, ['esconde', 'grava']);
      n.anda(a.id, 1);
      await _respira();
      expect(x.f.esperando, isTrue);
      n.anda(b.id, 1);
      await fim;
      expect(x.passos, ['esconde', 'grava', 'guarda', 'encerra']);
    });

    test('o que está pausado não segura o app', () async {
      final n = NucleoFalso(), x = _Fim(n);
      await n.transferencias.envia('/a/um.txt');
      await n.transferencias.pausa((await n.transferencias.lista()).single.id);
      await x.f.fecha();
      expect(x.passos.last, 'encerra');
    });

    test('opção desligada: termina na hora', () async {
      final n = NucleoFalso(), x = _Fim(n, continua: false);
      await n.transferencias.envia('/a/um.txt');
      await x.f.fecha();
      expect(x.passos, ['esconde', 'guarda', 'encerra']);
    });

    test('abrir de novo durante a espera traz a janela, e fechar vale outra vez', () async {
      final n = NucleoFalso(), x = _Fim(n);
      await n.transferencias.envia('/a/um.txt');
      final id = (await n.transferencias.lista()).single.id;
      final primeira = x.f.fecha();
      await _respira();
      await x.f.abre();
      await primeira;
      expect(x.passos, ['esconde', 'grava', 'mostra']);
      n.anda(id, 1);
      await _respira();
      expect(x.passos, isNot(contains('encerra')));
      await x.f.fecha();
      expect(x.passos.last, 'encerra');
    });

    test('já terminando, a janela não volta', () async {
      final x = _Fim(NucleoFalso());
      await x.f.fecha();
      await x.f.abre();
      expect(x.passos, isNot(contains('mostra')));
    });

    test('erro ao gravar não prende o app aberto', () async {
      final passos = <String>[];
      final f = Fechamento(
        fila: FilaDeEnvios(NucleoFalso()),
        continuaEnviando: () => true,
        esconde: () async {},
        mostra: () async {},
        grava: () async {},
        guarda: () async => throw StateError('disco cheio'),
        encerra: () async => passos.add('encerra'),
      );
      await f.fecha();
      expect(passos, ['encerra']);
    });
  });

  group('atualizar sozinho', () {
    test('baixa ao achar e instala ao fechar, sem reabrir', () async {
      final n = NucleoFalso(), a = Ajustes()..atualizaSozinho = true, i = InstaladorFalso(), avisos = AvisosFalsos();
      n.atualizacoes.nova = const VersaoNova(id: 'v', versao: '9.9', bytes: 10, novidades: ['Uma']);
      final l = LojaAtualizacao(n, a, instalador: i, avisos: avisos);
      await l.procura(avisa: true);
      expect(l.fase, FaseAtualizacao.baixando);
      n.atualizacoes.andamento!.add(1);
      await _respira();
      expect(l.fase, FaseAtualizacao.pronta);
      expect(avisos.mostrados.single.$2, 'Versão 9.9');
      final x = _Fim(n, prepara: l.aoFechar);
      await x.f.fecha();
      expect(x.passos, ['esconde', 'guarda', 'encerra']);
      expect(i.rodados, [('instalador-falso.exe', false)]);
      expect(a.instalada!.$1, '9.9');
      l.dispose();
    });

    test('desligado, fechar não instala; a mesma versão avisa uma vez', () async {
      final n = NucleoFalso(), a = Ajustes(), avisos = AvisosFalsos();
      n.atualizacoes.nova = const VersaoNova(id: 'v', versao: '9.9', bytes: 10);
      final l = LojaAtualizacao(n, a, instalador: InstaladorFalso(), avisos: avisos);
      await l.procura(avisa: true);
      await l.procura(avisa: true);
      expect(l.fase, FaseAtualizacao.nova);
      expect(avisos.mostrados, hasLength(1));
      l.baixa();
      n.atualizacoes.andamento!.add(1);
      await _respira();
      expect(await l.aoFechar(), isNull);
      l.dispose();
    });

    test('falha no meio volta a oferecer, com o motivo', () async {
      final n = NucleoFalso();
      n.atualizacoes.nova = const VersaoNova(id: 'v', versao: '9.9', bytes: 10);
      final l = LojaAtualizacao(n, Ajustes());
      await l.procura(avisa: true);
      l.baixa();
      n.atualizacoes.andamento!.addError(const ErroNucleo(CodigoErro.semConexao, 'Sem conexão.'));
      await _respira();
      expect((l.fase, l.erro), (FaseAtualizacao.nova, 'Sem conexão.'));
      l.dispose();
    });
  });

  group('avisos', () {
    late AvisosFalsos saida;
    late Ajustes a;
    late DateTime agora;
    late CentralDeAvisos c;
    setUp(() {
      saida = AvisosFalsos();
      a = Ajustes();
      agora = DateTime(2026, 12, 31, 15);
      c = CentralDeAvisos(saida, a, agora: () => agora);
    });
    tearDown(() => c.dispose());

    test('cada tipo respeita o seu interruptor e recebe o próprio toque', () async {
      final tocados = <String>[];
      var janela = 0;
      c.aoPedirJanela = () => janela++;
      for (final t in TipoAviso.values) {
        c.canal(t).aoTocar = (id) => tocados.add('${t.name}:$id');
        a.poeAviso(t, false);
        await c.canal(t).mostra('x', 'T', '');
      }
      expect(saida.mostrados, isEmpty);
      a.poeAviso(TipoAviso.eventos, true);
      await c.canal(TipoAviso.eventos).mostra('ev|1', 'T', '');
      saida.toca(saida.mostrados.single.$1);
      expect(tocados, ['eventos:ev|1']);
      expect(janela, 1);
    });

    test('no silêncio espera; desligar o silêncio solta', () async {
      for (final h in [22, 23, 0, 6]) {
        agora = DateTime(2026, 12, 31, h);
        await c.canal(TipoAviso.eventos).mostra('$h', 'T', '');
      }
      expect(saida.mostrados, isEmpty);
      a.silencio = false;
      expect(saida.mostrados, hasLength(4));
    });

    testWidgets('no silêncio, sai às 7h', (t) async {
      agora = DateTime(2026, 12, 31, 23);
      await c.canal(TipoAviso.eventos).mostra('a', 'T', '');
      agora = DateTime(2027, 1, 1, 7);
      await t.pump(const Duration(hours: 7, minutes: 59));
      expect(saida.mostrados, isEmpty);
      await t.pump(const Duration(minutes: 2));
      expect(saida.mostrados, hasLength(1));
    });

    test('envios: um aviso só, quando a fila acaba', () async {
      final n = NucleoFalso();
      a.poeAviso(TipoAviso.envios, true);
      final v = VigiaDeEnvios(n, c.canal(TipoAviso.envios));
      await n.transferencias.envia('/a/um.txt');
      await n.transferencias.envia('/a/dois.txt');
      final [x, y] = await n.transferencias.lista();
      n.anda(x.id, 1);
      await _respira();
      expect(saida.mostrados, isEmpty);
      n.anda(y.id, 1);
      await _respira();
      expect(saida.mostrados.single.$2, '2 envios terminados');
      v.dispose();
    });
  });

  testWidgets('montado: abre na tela escolhida, avisa o lançamento do dia uma vez e o toque leva ao lugar', (t) async {
    addTearDown(() {
      Agora.diaFixo = null;
      Agora.minutoFixo = null;
    });
    final n = NucleoFalso();
    await gravaExemplos(n);
    final saida = AvisosFalsos();
    final a = Ajustes()
      ..telaInicial = 'calendario'
      ..silencio = false;
    final m = Montagem(n, ajustes: a, avisos: saida, abertura: AberturaFalsa(), instalador: InstaladorFalso());
    expect(m.controle.secao.id, 'calendario');
    await m.entretenimento.loja.carrega();
    await m.calendario.loja.carrega();
    String? dia;
    for (var i = 0; i < 400 && dia == null; i++) {
      final d = DateTime(2026, 12, 1).add(Duration(days: i));
      final s = '${d.year}-${z2(d.month)}-${z2(d.day)}';
      if (m.calendario.loja.dia(s).any((e) => e.tipo == 'lancamento' && e.d == s)) dia = s;
    }
    expect(dia, isNotNull, reason: 'os exemplos têm estreia');
    Agora.diaFixo = dia;
    m.calendario.vigia!.tambem!();
    m.calendario.vigia!.tambem!();
    expect(saida.mostrados.map((x) => x.$1).toSet().length, saida.mostrados.length);
    expect(saida.mostrados, isNotEmpty);
    saida.toca(saida.mostrados.first.$1);
    expect(m.controle.secao.id, 'entretenimento');

    n.atualizacoes.nova = const VersaoNova(id: 'v', versao: '9.9', bytes: 10);
    await m.atualizacao.procura(avisa: true);
    saida.toca(saida.mostrados.last.$1);
    expect(m.controle.secao, m.secaoAjustes);
    expect(m.secaoAjustes.tela(m.controle.aba), Subtela.atualizacao);
    m.calendario.vigia!.dispose();
    m.vigiaEnvios!.dispose();
    m.central!.dispose();
    m.atualizacao.dispose();
    await t.pumpAndSettle();
    expect(debugDefaultTargetPlatformOverride, isNull);
  });
}
