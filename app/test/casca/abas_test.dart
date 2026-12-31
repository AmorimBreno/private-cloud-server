import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/troca.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/main.dart';
import 'package:meu_drive/montagem.dart';
import 'package:meu_drive/secoes/anotacoes/editor/controlador.dart';
import 'package:meu_drive/secoes/anotacoes/editor/editor.dart';
import 'package:meu_drive/secoes/calendario/vista/controle.dart' show Vista;
import 'package:meu_drive/secoes/entretenimento/secao.dart' show VistaEnt;

import 'apoio.dart';

Finder botao(String nome) => find.bySemanticsLabel(nome);

void main() {
  setUpAll(carregaFonte);

  void tela(WidgetTester t) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 880);
    addTearDown(t.view.reset);
  }

  testWidgets('cada aba fica na seção dela', (t) async {
    final s = t.ensureSemantics();
    tela(t);
    final b = Banca(), c = b.controle;
    await t.pumpWidget(b.app());
    await t.pumpAndSettle();
    final um = c.aba;
    await t.tap(botao('Nova aba'));
    await t.pumpAndSettle();
    final dois = c.aba;
    await t.tap(botao('Entretenimento').first);
    await t.pumpAndSettle();
    expect(um.secao, b.arquivos);

    // de volta à primeira: a outra continua em Entretenimento, na aba e dentro
    await t.tap(botao('Início').first);
    await t.pumpAndSettle();
    expect(c.aba, um);
    expect(c.secao, b.arquivos);
    expect(dois.secao, b.entretenimento);
    expect(botao('Fechar aba Entretenimento'), findsOneWidget);
    await t.tap(botao('Entretenimento').first);
    await t.pumpAndSettle();
    expect(c.aba, dois);
    expect(c.secao, b.entretenimento);

    // a primeira muda de seção sem levar a segunda
    c.escolheAba(um);
    await t.pumpAndSettle();
    await t.tap(botao('Calendário').first);
    await t.pumpAndSettle();
    expect((um.secao, dois.secao), (b.calendario, b.entretenimento));

    // fechar mostra a vizinha onde ela estava
    await t.tap(botao('Fechar aba Calendário'));
    await t.pumpAndSettle();
    expect(c.secao, b.entretenimento);
    expect(c.paginas.montadas.every((x) => x.endsWith('#${dois.numero}')), isTrue);
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('trocar de aba só faz aparecer: painel e barra já chegam no lugar', (t) async {
    final s = t.ensureSemantics();
    tela(t);
    final b = Banca(), c = b.controle;
    await t.pumpWidget(b.app());
    await t.pumpAndSettle();
    final um = c.aba;
    c.novaAba();
    await t.pumpAndSettle();
    c.vaiSecao('entretenimento');
    await t.pumpAndSettle();
    final dois = c.aba;

    PintorPainel painel() =>
        t.widgetList<CustomPaint>(find.byType(CustomPaint)).map((w) => w.painter).whereType<PintorPainel>().single;
    for (final a in [um, dois, um, dois]) {
      c.escolheAba(a);
      await t.pump();
      final alturas = <double>{}, opacos = <double>[];
      while (t.hasRunningAnimations) {
        await t.pump(const Duration(milliseconds: 16));
        final p = painel();
        expect(p.troca?.molda ?? false, isFalse);
        alturas.add(t.getTopLeft(botao('Calendário').first).dy);
        opacos.add(p.tempo.anda ? Troca.aparece(p.tempo.value) : 1);
      }
      expect(alturas.length, 1, reason: 'a barra lateral não anda');
      expect(opacos.length, inInclusiveRange(8, 18));
      expect(opacos, [...opacos]..sort());
      expect(opacos.last, 1);
    }
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    s.dispose();
  });

  testWidgets('duas abas na mesma seção não se misturam', (t) async {
    tela(t);
    final m = Montagem(await nucleoDeMostra()), c = m.controle;
    Future<void> passa([int ms = 1200]) async {
      for (var i = 0; i < ms; i += 16) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }

    await t.pumpWidget(MeuDrive(controle: c, janela: JanelaFalsa()));
    await passa();
    final um = c.aba;
    final notas = [for (final n in m.anotacoes.loja.notas) if (!n.rapida) n].take(2).toList();

    // notas
    m.abrePagina(notas[0].id);
    await passa();
    c.novaAba();
    await passa(400);
    final dois = c.aba;
    m.abrePagina(notas[1].id);
    await passa();
    expect(m.anotacoes.titulo(um), notas[0].nome);
    expect(m.anotacoes.titulo(dois), notas[1].nome);
    c.escolheAba(um);
    await passa(400);
    expect(m.anotacoes.navega.aberta, notas[0].id);

    // a mesma nota nas duas: o que uma escreve a outra mostra, e nada se perde
    EditorNotasState ed() => t.state<EditorNotasState>(find.byType(EditorNotas));
    Future<void> escreve(String x) async {
      final e = ed().ed;
      e.seleciona(const Pos(0, 0));
      e.escreve(x);
      await t.pump();
    }

    c.escolheAba(dois);
    await passa(400);
    m.abrePagina(notas[0].id);
    await passa();
    await escreve('DOIS ');
    c.escolheAba(um);
    await passa(400);
    await escreve('UM ');
    c.escolheAba(dois);
    await passa(400);
    await escreve('FIM ');
    await passa(2500);
    await m.anotacoes.loja.grava();
    final doc = (await m.nucleo.documentos.le('notas', notas[0].id))!.corpo['doc'];
    expect(textoDe(doc), startsWith('FIM UM DOIS '));

    // calendário
    c.vaiSecao('calendario');
    await passa();
    m.calendario.c.vai(vista: Vista.semana);
    await passa();
    c.escolheAba(um);
    c.vaiSecao('calendario');
    await passa();
    expect(m.calendario.c.vista, Vista.mes);

    // entretenimento
    c.vaiSecao('entretenimento');
    m.entretenimento.vista = VistaEnt.filmes;
    await passa();
    c.escolheAba(dois);
    await passa(400);
    expect(m.calendario.c.vista, Vista.semana);
    c.vaiSecao('entretenimento');
    await passa();
    expect(m.entretenimento.vista, VistaEnt.estante);
    c.escolheAba(um);
    await passa(400);
    expect(m.entretenimento.vista, VistaEnt.filmes);

    c.fechaAba(dois);
    await passa(400);
    expect(c.abas, [um]);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
