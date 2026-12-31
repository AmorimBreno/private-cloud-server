import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/movimento/mola.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/entretenimento/assistir/assistir.dart';
import 'package:meu_drive/secoes/entretenimento/estante/vista_estante.dart' show MemoriaEstante;
import 'package:meu_drive/secoes/entretenimento/ficha/pagina.dart';
import 'package:meu_drive/secoes/entretenimento/secao.dart';

import 'app.dart';

/// 2.000 obras em Assistir e mais 60 na estante.
Future<LojaEntretenimento> _muitas() async {
  final l = LojaEntretenimento(NucleoFalso(), agora: () => DateTime.utc(2026, 12, 29));
  await l.carrega();
  const generos = ['Aventura', 'Drama', 'Fantasia', 'Mistério', 'Comédia'];
  for (var i = 0; i < 2060; i++) {
    final ver = i < 2000, tipo = ver ? TipoObra.values[2 + i % 3] : TipoObra.values[i % 2];
    l.entra(
      Titulo(
        id: 'o$i',
        tipo: tipo,
        titulo: 'Obra número $i',
        genero: [generos[i % 5]],
        pag: ver ? 0 : 300,
        dur: ver ? 50 : null,
        ano: 2000 + i % 26,
        temps: tipo == TipoObra.serie || tipo == TipoObra.anime ? const [Temporada(1, 12), Temporada(2, 10)] : const [],
        estado: Estado.values[i % 4],
      ),
    );
  }
  await l.guardado();
  return l;
}

int _elementos(WidgetTester t) {
  var n = 0;
  void anda(Element e) {
    n++;
    e.visitChildren(anda);
  }

  anda(t.binding.rootElement!);
  return n;
}

void main() {
  setUpAll(carregaFonte);

  testWidgets('2.000 obras: rolar depressa, fileiras preguiçosas', (t) async {
    final a = AppEnt(await _muitas());
    final r = Stopwatch()..start();
    await a.abre(t);
    final abriu = r.elapsedMilliseconds;
    final n0 = _elementos(t);
    final rol = t.state<AssistirState>(find.byType(Assistir)).rolagem;
    final tempos = <int>[];
    for (var i = 0; i < 240; i++) {
      final fim = rol.position.maxScrollExtent, u = (i % 60) / 60;
      rol.jumpTo(fim * (i ~/ 60).isEven.conta(u, 1 - u));
      final s = Stopwatch()..start();
      await t.pump(const Duration(milliseconds: 16));
      tempos.add(s.elapsedMicroseconds);
    }
    tempos.sort();
    expect(t.takeException(), isNull);
    final n1 = _elementos(t);
    debugPrint(
      'CARGA abrir 0,9 s de tela em $abriu ms; quadro rolando: mediana ${tempos[120] / 1000} ms, p95 ${tempos[228] / 1000} ms, '
      'pior ${tempos.last / 1000} ms; elementos $n0 -> $n1',
    );
    expect(n1, lessThan(n0 * 3));
    await a.fecha(t);
  });

  testWidgets('50 idas e voltas entre Estante e Assistir', (t) async {
    late LojaEntretenimento l;
    l = await _muitas();
    final a = AppEnt(l, estante: true);
    await a.abre(t);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    final rol = t.state<AssistirState>(find.byType(Assistir)).rolagem;
    rol.jumpTo(640);
    await passa(t, 300);
    Future<void> vai(VistaEnt v) async {
      a.secao.vista = v;
      await passa(t, 420);
    }

    await vai(VistaEnt.estante);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await passa(t, 1500);
    await vai(VistaEnt.assistir);
    final n0 = _elementos(t), p0 = a.tela.partidas, m0 = ProcessInfo.currentRss;
    // LONGA=1 dá 150 voltas
    final serie = <int>[];
    for (var i = 0; i < (Platform.environment['LONGA'] == null ? 50 : 150); i++) {
      if (i % 25 == 0) serie.add(ProcessInfo.currentRss >> 20);
      await vai(VistaEnt.estante);
      await vai(VistaEnt.assistir);
      expect(rol.offset, 640, reason: 'volta $i');
    }
    await passa(t, 1000);
    expect(t.takeException(), isNull);
    final n1 = _elementos(t), m1 = ProcessInfo.currentRss;
    debugPrint(
      'CARGA 50 voltas: elementos $n0 -> $n1; partidas $p0 -> ${a.tela.partidas}; '
      'molas vivas ${Relogio.instancia.vivos}; memória ${m0 >> 20} -> ${m1 >> 20} MB $serie',
    );
    expect(n1, closeTo(n0, 40));
    expect(a.tela.partidas, p0);
    // sair da estante guarda a arrumação; ela volta inteira de um JSON de verdade
    await l.guardado();
    final m = jsonDecode(jsonEncode(await l.leEstante())) as Map<String, dynamic>;
    expect(MemoriaEstante.json(m).json(), m);
    await a.fecha(t);
  });

  testWidgets('abrir e fechar a ficha 60 vezes não deixa nada para trás', (t) async {
    final a = AppEnt(await lojaDeExemplo());
    await a.abre(t);
    final n0 = _elementos(t);
    for (var i = 0; i < 60; i++) {
      a.tela.abre(const ['frieren', 'orbita', 'berserk'][i % 3]);
      await passa(t, i.isEven ? 120 : 700);
      a.tela.fechaTudo();
      await passa(t, i % 5 == 0 ? 60 : 500);
    }
    await passa(t, 1500);
    expect(t.takeException(), isNull);
    expect(find.byType(PaginaFicha), findsNothing);
    // a novidade do alto troca sozinha e muda alguns botões
    expect(_elementos(t), closeTo(n0, 60));
    expect(Relogio.instancia.vivos, 0);
    await a.fecha(t);
  });
}

extension on bool {
  double conta(double sim, double nao) => this ? sim : nao;
}
