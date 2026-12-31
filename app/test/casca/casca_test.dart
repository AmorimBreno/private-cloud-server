import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/casca/menu.dart';
import 'package:meu_drive/casca/servidor_cartao.dart';

import 'apoio.dart';

Finder botao(String nome) => find.bySemanticsLabel(nome);

void main() {
  setUpAll(carregaFonte);

  Future<Banca> abre(
    WidgetTester t, {
    Size tamanho = const Size(1280, 880),
    EstadoServidor servidor = servidorExemplo,
    bool calmo = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = tamanho;
    addTearDown(t.view.reset);
    final b = Banca(servidor: servidor);
    await t.pumpWidget(b.app(calmo: calmo));
    await t.pumpAndSettle();
    return b;
  }

  testWidgets('abre em Arquivos, parada e sem gastar quadros', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    expect(b.controle.secao, b.arquivos);
    expect(botao('Início'), findsWidgets);
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    s.dispose();
  });

  testWidgets('vai e volta por todas as seções sem refazer páginas', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    for (var volta = 0; volta < 2; volta++) {
      for (final x in [
        b.anotacoes,
        b.calendario,
        b.entretenimento,
        b.arquivos,
      ]) {
        await t.tap(botao(x.nome).first);
        await t.pumpAndSettle(const Duration(milliseconds: 16));
        expect(b.controle.secao, x);
      }
    }
    for (final x in b.controle.secoes.cast<SecaoFalsa>()) {
      expect(x.paginas, 1, reason: x.nome);
    }
    s.dispose();
  });

  testWidgets('a troca não repinta nem refaz a página que chega', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    final rato = await t.createGesture(kind: PointerDeviceKind.mouse);
    await rato.addPointer(location: const Offset(900, 500));
    await rato.moveTo(t.getCenter(botao('Anotações').first));
    await t.pump();
    expect(b.anotacoes.paginas, 1, reason: 'pousar já monta');
    await t.tap(botao('Anotações').first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 45; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(b.anotacoes.pinturas, lessThan(2), reason: 'pinta uma vez só');
    expect(b.anotacoes.paginas, 1);
    expect(t.hasRunningAnimations, isFalse);
    s.dispose();
  });

  testWidgets('trocas atropeladas terminam no lugar certo', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    for (final x in ['Anotações', 'Arquivos', 'Calendário', 'Anotações']) {
      await t.tap(botao(x).first, warnIfMissed: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
    }
    await t.pumpAndSettle();
    expect(b.controle.secao, b.anotacoes);
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('cada aba guarda o próprio histórico', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    final c = b.controle;
    await t.tap(botao('Faculdade'));
    await t.pumpAndSettle();
    expect(c.aba.lugar.single.nome, 'Faculdade');
    c.vai([...c.aba.lugar, const Passo('t', 'TCC')]);
    await t.pumpAndSettle();
    expect(botao('TCC'), findsWidgets);

    await t.tap(botao('Nova aba'));
    await t.pumpAndSettle();
    expect(c.abas.length, 2);
    expect(c.aba.lugar, isEmpty);
    expect(c.aba.podeVoltar, isFalse);

    await t.tap(botao('TCC').first);
    await t.pumpAndSettle();
    expect(c.aba.lugar.length, 2);
    await t.tap(botao('Voltar'));
    await t.pumpAndSettle();
    expect(c.aba.lugar.length, 1);
    await t.tap(botao('Avançar'));
    await t.pumpAndSettle();
    expect(c.aba.lugar.length, 2);
    // pelo caminho: a pasta do meio
    await t.tap(botao('Faculdade').first);
    await t.pumpAndSettle();
    expect(c.aba.lugar.length, 1);

    await t.tap(botao('Fechar aba Faculdade'));
    await t.pumpAndSettle();
    expect(c.abas.length, 1);
    expect(c.paginas.montadas, ['arquivos#2']);
    expect(find.bySemanticsLabel(RegExp('^Fechar aba')), findsNothing);
    s.dispose();
  });

  testWidgets('comandos: apagados não respondem, menus escolhem', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    await t.tap(botao('Copiar'));
    await t.pump();
    expect(b.arquivos.feitos, isEmpty);
    b.arquivos
      ..selecionado = true
      ..avisa();
    await t.pump();
    for (final x in ['Recortar', 'Copiar', 'Renomear', 'Excluir']) {
      await t.tap(botao(x));
      await t.pumpAndSettle();
    }
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    expect(b.arquivos.feitos, [
      'Recortar',
      'Copiar',
      'Renomear',
      'Excluir',
      'espaço',
    ]);
    await t.tap(botao('Classificar'));
    await t.pumpAndSettle();
    await t.tap(botao('Nome (Z–A)'));
    await t.pumpAndSettle();
    expect(b.arquivos.ordem, 'Nome (Z–A)');
    expect(find.byType(MenuCascata), findsNothing);
    await t.tap(botao('Filtrar'));
    await t.pumpAndSettle();
    expect(find.byType(MenuCascata), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(MenuCascata), findsNothing);
    await t.tap(botao('Propriedades'));
    await t.pumpAndSettle();
    expect(b.arquivos.propriedades, isTrue);
    s.dispose();
  });

  testWidgets('menu Novo: cada ação chega à sua seção, nos dois lugares', (
    t,
  ) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    for (final onde in [null, 'Anotações']) {
      if (onde != null) {
        await t.tap(botao(onde).first);
        await t.pumpAndSettle();
      }
      for (final x in b.controle.secoes.cast<SecaoFalsa>()) {
        x.feitos.clear();
        for (final (n, _) in x.novos) {
          await t.tap(botao('Novo'));
          await t.pumpAndSettle();
          await t.tap(
            find.descendant(of: find.byType(MenuNovo), matching: botao(n)),
          );
          await t.pumpAndSettle();
          expect(find.byType(MenuNovo), findsNothing);
          expect(x.feitos, ['novo $n']);
          x.feitos.clear();
        }
      }
    }
    // fora do menu fecha; no próprio botão também
    await t.tap(botao('Novo'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(900, 700));
    await t.pumpAndSettle();
    expect(find.byType(MenuNovo), findsNothing);
    await t.tap(botao('Novo'));
    await t.pumpAndSettle();
    await t.tap(botao('Novo'));
    await t.pumpAndSettle();
    expect(find.byType(MenuNovo), findsNothing);
    s.dispose();
  });

  testWidgets('busca abre, escreve, limpa e fecha com Esc', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    await t.tap(botao('Buscar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'tcc');
    expect(b.arquivos.busca!.texto.value, 'tcc');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(b.arquivos.busca!.texto.value, '');
    s.dispose();
  });

  testWidgets('barra recolhe e o servidor abre nos dois tamanhos', (t) async {
    final s = t.ensureSemantics();
    await abre(t);
    for (final x in ['Recolher barra lateral', 'Abrir barra lateral']) {
      await t.tap(find.bySemanticsLabel(RegExp('^Notebook de casa: con')));
      await t.pumpAndSettle();
      expect(find.byType(PainelServidor), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(PainelServidor), findsNothing);
      await t.tap(botao(x));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('botões, arraste e clique duplo da janela', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    for (final x in ['Minimizar', 'Maximizar', 'Restaurar', 'Fechar']) {
      await t.tap(botao(x));
      await t.pumpAndSettle();
    }
    expect(b.janela.pedidos, ['minimiza', 'alterna', 'alterna', 'fecha']);
    b.janela.pedidos.clear();
    await t.dragFrom(const Offset(400, 28), const Offset(60, 20));
    await t.pumpAndSettle();
    expect(b.janela.pedidos, ['arrasta']);
    b.janela.pedidos.clear();
    await t.tapAt(const Offset(400, 28));
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(const Offset(400, 28));
    await t.pumpAndSettle(const Duration(milliseconds: 50));
    expect(b.janela.pedidos, ['alterna']);
    s.dispose();
  });

  testWidgets('tudo pelo teclado: Tab chega ao item e Enter abre', (t) async {
    final b = await abre(t);
    var n = 0;
    while (n++ < 60 && b.controle.secao == b.arquivos) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final nome = FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<Semantics>()
          ?.properties
          .label;
      if (nome == 'Calendário') {
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
      }
    }
    expect(b.controle.secao, b.calendario);
  });

  testWidgets('sem servidor e em janelas de vários tamanhos', (t) async {
    final s = t.ensureSemantics();
    for (final w in [900.0, 960.0, 1366.0, 1920.0]) {
      final b = await abre(
        t,
        tamanho: Size(w, w == 960 ? 600 : 800),
        servidor: EstadoServidor.desligado,
        calmo: w == 960,
      );
      expect(botao('Notebook de casa: não conectado'), findsOneWidget);
      await t.tap(botao('Notebook de casa: não conectado'));
      await t.pumpAndSettle();
      expect(find.text('Não conectado'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      for (final x in ['Novo', 'Entretenimento', 'Novo']) {
        await t.tap(botao(x).first);
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
      }
      expect(b.controle.secao, b.entretenimento);
      expect(t.takeException(), isNull, reason: '$w');
      await t.pumpWidget(const SizedBox());
    }
    s.dispose();
  });

  test('casas do disco iguais às do design', () {
    expect(servidorExemplo.casas(9), [0, 0, 1, 2]);
    final c = servidorExemplo.casas(45);
    expect(
      [for (var i = 0; i < 3; i++) c.where((x) => x == i).length],
      [12, 1, 9],
    );
    expect(EstadoServidor.milhar(1248), '1.248');
    expect(EstadoServidor.gb(7.4), '7,4 GB');
  });
}
