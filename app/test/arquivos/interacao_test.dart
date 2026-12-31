import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/arquivos.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregaFonte);

  testWidgets('entrar, voltar, avançar, subir e trilha', (t) async {
    final m = Mesa(t);
    await m.abre();
    expect(m.nomes, ['Código', 'Documentos', 'Downloads', 'Faculdade', 'Imagens', 'Música', 'Projetos', 'Viagens']);
    expect(find.text('Hoje'), findsOneWidget);
    await m.toca('Downloads');
    expect(m.escolhidosNomes, {'Downloads'});
    expect(m.lugar, '');
    await m.toca('Downloads');
    await m.assenta();
    expect(m.lugar, 'Downloads');
    expect(m.nomes.first, 'Instaladores');
    expect(find.text('Hoje'), findsNothing);
    await m.entra('Stickers');
    expect(m.lugar, 'Downloads/Stickers');
    await m.tecla(LogicalKeyboardKey.backspace);
    await m.assenta();
    expect(m.lugar, 'Downloads');
    await m.tecla(LogicalKeyboardKey.arrowLeft, alt: true);
    await m.assenta();
    expect(m.lugar, 'Downloads/Stickers');
    await m.tecla(LogicalKeyboardKey.arrowRight, alt: true);
    await m.assenta();
    expect(m.lugar, 'Downloads');
    m.casca.vai(const []);
    await m.assenta();
    expect(m.lugar, '');
    expect(t.takeException(), isNull);
  });

  testWidgets('escolher com clique, Ctrl, Shift, laço e teclado', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    await m.toca('Briefing.pdf');
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await m.toca('Demo do app.mp4');
    await m.toca('Briefing.pdf');
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(m.escolhidosNomes, {'Demo do app.mp4'});
    await m.toca('Instaladores');
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await m.toca('Capa do relatório.pdf');
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(m.quadro.selecao.quantos, 4);
    // Vazio limpa; laço da ponta de baixo até a primeira linha.
    await t.tapAt(const Offset(700, 800), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(m.quadro.selecao.vazia, isTrue);
    final g = await t.startGesture(const Offset(1262, 800), kind: PointerDeviceKind.mouse);
    await g.moveTo(const Offset(1000, 600));
    await g.moveTo(const Offset(245, 400));
    await t.pump();
    expect(m.quadro.selecao.quantos, greaterThan(5));
    await g.up();
    await t.pump();
    expect(m.quadro.selecao.quantos, greaterThan(5));
    await m.tecla(LogicalKeyboardKey.escape);
    expect(m.quadro.selecao.vazia, isTrue);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    expect(m.escolhidosNomes, {'Instaladores'});
    await m.tecla(LogicalKeyboardKey.arrowDown);
    expect(m.quadro.selecao.cursor, m.quadro.medidas.colunas);
    await m.tecla(LogicalKeyboardKey.arrowLeft, shift: true);
    expect(m.quadro.selecao.quantos, 2);
    await m.tecla(LogicalKeyboardKey.end);
    expect(m.escolhidosNomes, {'Orçamento.xlsx'});
    await m.tecla(LogicalKeyboardKey.home, shift: true);
    expect(m.quadro.selecao.quantos, 11);
    await m.tecla(LogicalKeyboardKey.pageDown);
    await m.tecla(LogicalKeyboardKey.pageUp);
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    expect(m.quadro.selecao.quantos, 11);
    expect(find.textContaining('11 itens selecionados'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('copiar, recortar, colar, renomear e excluir', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Documentos');
    await m.toca('Carta.docx');
    await m.tocaRotulo('Copiar');
    await m.tocaRotulo('Colar');
    await m.assenta(400);
    expect(m.nomes.where((n) => n.startsWith('Carta')).length, 2);
    await m.toca('Gastos.xlsx');
    await m.tecla(LogicalKeyboardKey.keyX, ctrl: true);
    m.casca.vai(const [Passo('Imagens', 'Imagens')]);
    await m.assenta();
    await m.tecla(LogicalKeyboardKey.keyV, ctrl: true);
    await m.assenta(400);
    expect(m.nomes, contains('Gastos.xlsx'));
    expect(m.escolhidosNomes, {'Gastos.xlsx'});
    // F2: só o miolo do nome vem marcado.
    await m.tecla(LogicalKeyboardKey.f2);
    await m.assenta(200);
    final campo = t.widget<EditableText>(find.byType(EditableText));
    expect(campo.controller.selection, const TextSelection(baseOffset: 0, extentOffset: 6));
    await t.enterText(find.byType(EditableText), 'Contas.xlsx');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await m.assenta(400);
    expect(m.nomes, contains('Contas.xlsx'));
    expect(m.escolhidosNomes, {'Contas.xlsx'});
    // Esc desiste; clicar fora grava.
    await m.tocaRotulo('Renomear');
    await m.assenta(200);
    await t.enterText(find.byType(EditableText), 'x');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await m.assenta(300);
    expect(m.nomes, contains('Contas.xlsx'));
    await m.tecla(LogicalKeyboardKey.f2);
    await m.assenta(200);
    await t.enterText(find.byType(EditableText), 'Final.xlsx');
    await m.toca('Prints');
    await m.assenta(400);
    expect(m.nomes, contains('Final.xlsx'));
    await m.toca('Final.xlsx');
    await m.tecla(LogicalKeyboardKey.delete);
    await m.assenta(400);
    expect(m.nomes, isNot(contains('Final.xlsx')));
    expect(m.quadro.selecao.vazia, isTrue);
    await m.toca('Prints');
    await m.tocaRotulo('Excluir');
    await m.assenta(400);
    expect(m.nomes, isNot(contains('Prints')));
    expect(t.takeException(), isNull);
  });

  testWidgets('classificar, filtrar, buscar, grade e lista, propriedades', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    await m.tocaRotulo('Classificar');
    await m.assenta(500);
    await m.tocaTexto('Nome (Z–A)');
    await m.assenta(500);
    expect(m.nomes.take(3), ['Stickers', 'Instaladores', 'Orçamento.xlsx']);
    await m.tocaRotulo('Classificar');
    await m.assenta(500);
    await m.tocaTexto('Nome (A–Z)');
    await m.assenta(500);
    for (final (f, n) in [('Imagens', 4), ('Documentos', 3), ('Vídeos e áudio', 1), ('Pastas', 2), ('Tudo', 11)]) {
      await m.tocaRotulo('Filtrar');
      await m.assenta(500);
      await m.tocaTexto(f);
      await m.assenta(500);
      expect(m.quadro.lista.total, n, reason: f);
    }
    await m.tocaRotulo('Alternar grade e lista');
    await m.assenta();
    expect(m.loja.grade, isFalse);
    expect(find.text('Arquivo MP4'), findsOneWidget);
    await m.toca('Demo do app.mp4');
    await m.tocaRotulo('Propriedades');
    await m.assenta(300);
    expect(find.text('1920 × 1080'), findsOneWidget);
    expect(find.text('Início › Downloads'), findsOneWidget);
    await m.tocaRotulo('Propriedades');
    await m.tocaRotulo('Alternar grade e lista');
    m.secao.busca.texto.value = 'mural';
    await m.assenta(500);
    expect(m.quadro.lista.total, 3);
    m.secao.busca.texto.value = 'nada disso';
    await m.assenta(500);
    expect(find.text('Nada encontrado com esse nome.'), findsOneWidget);
    m.secao.busca.texto.value = '';
    await m.assenta(500);
    expect(m.quadro.lista.total, 11);
    expect(t.takeException(), isNull);
  });

  testWidgets('arrastar para uma pasta, soltar do sistema e enviar', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    final g = await t.startGesture(m.onde('Briefing.pdf'), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(-20, 0));
    await g.moveTo(m.onde('Stickers'));
    await t.pump();
    expect(m.quadro.alvo, 1);
    await g.up();
    await m.assenta(400);
    expect(m.nomes, isNot(contains('Briefing.pdf')));
    // Esc no meio do arraste desiste.
    final h = await t.startGesture(m.onde('Orçamento.xlsx'), kind: PointerDeviceKind.mouse);
    await h.moveBy(const Offset(-20, 0));
    await h.moveTo(m.onde('Stickers'));
    await t.pump();
    await m.tecla(LogicalKeyboardKey.escape);
    await h.up();
    await m.assenta(400);
    expect(m.nomes, contains('Orçamento.xlsx'));
    m.secao.sobrevoa(m.onde('Stickers'));
    expect(m.quadro.alvo, 1);
    await m.secao.soltaArquivos(['/pc/a.txt'], em: m.onde('Stickers'));
    expect(m.quadro.alvo, -1);
    await m.secao.soltaArquivos(['/pc/b.txt', '/pc/c.txt'], em: const Offset(700, 820));
    await m.assenta(400);
    expect(m.nomes, containsAll(['b.txt', 'c.txt']));
    expect(m.escolhidosNomes, {'b.txt', 'c.txt'});
    await m.entra('Stickers');
    expect(m.nomes, containsAll(['Briefing.pdf', 'a.txt']));
    await m.tocaRotulo('Novo');
    await m.assenta(500);
    await m.tocaRotulo('Arquivo');
    await m.assenta(600);
    expect(m.nomes, contains('Boleto.pdf'));
    expect(t.takeException(), isNull);
  });

  testWidgets('menu do botão direito, no item e no vazio', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Faculdade');
    await m.direito(m.onde('Horários.pdf'));
    for (final x in ['Visualizar', 'Baixar', 'Desafixar', 'Recortar', 'Copiar', 'Renomear', 'Excluir', 'Propriedades']) {
      expect(find.descendant(of: find.byType(ItemMenu), matching: find.text(x)), findsOneWidget, reason: x);
    }
    Future<void> escolhe(String x) async {
      await t.tap(find.descendant(of: find.byType(ItemMenu), matching: find.text(x)));
      await m.assenta(700);
    }

    await escolhe('Desafixar');
    expect(m.loja.fixados.length, 1);
    await m.direito(m.onde('Horários.pdf'));
    await escolhe('Fixar');
    expect(m.loja.fixados.length, 2);
    await m.direito(m.onde('Horários.pdf'));
    await escolhe('Baixar');
    expect(await m.nucleo.transferencias.lista(), isNotEmpty);
    await m.direito(m.onde('Horários.pdf'));
    await escolhe('Copiar');
    await m.direito(const Offset(700, 800));
    await escolhe('Colar');
    expect(m.nomes.length, 6);
    await m.direito(const Offset(700, 800));
    await escolhe('Selecionar tudo');
    expect(m.quadro.selecao.quantos, 6);
    await m.direito(m.onde('TCC'));
    expect(m.quadro.selecao.quantos, 6);
    await t.tapAt(const Offset(700, 800));
    await m.assenta(500);
    await m.direito(m.onde('TCC'));
    await escolhe('Abrir');
    await m.assenta();
    expect(m.lugar, 'Faculdade/TCC');
    // Pelo teclado, e fecha com Esc.
    await m.toca('Resumo.pdf');
    await m.tecla(LogicalKeyboardKey.f10, shift: true);
    await m.assenta(500);
    expect(find.byType(ItemMenu), findsWidgets);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    expect(find.byType(ItemMenu), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('toque: segurar abre o menu, segurar e andar arrasta', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.entra('Downloads');
    final g = await t.startGesture(m.onde('Figurinhas.zip'));
    await t.pump(const Duration(milliseconds: 600));
    await g.up();
    await m.assenta(500);
    expect(m.escolhidosNomes, {'Figurinhas.zip'});
    expect(find.byType(ItemMenu), findsWidgets);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    final h = await t.startGesture(m.onde('Figurinhas.zip'));
    await t.pump(const Duration(milliseconds: 600));
    await h.moveTo(m.onde('Stickers'));
    await t.pump();
    await h.up();
    await m.assenta(400);
    expect(m.nomes, isNot(contains('Figurinhas.zip')));
    expect(t.takeException(), isNull);
  });

  testWidgets('nova pasta: nome, cor, figurinhas por toque, arraste e teclado', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.tocaRotulo('Novo');
    await m.assenta(500);
    await m.tocaRotulo('Pasta');
    await m.assenta(600);
    expect(find.text('0 de 3'), findsOneWidget);
    await t.enterText(find.byType(EditableText).last, 'Férias');
    await m.tocaRotulo('Azul');
    await m.assenta(1100);
    await m.tocaRotulo('Colar Torii');
    await m.assenta(700);
    expect(find.text('1 de 3'), findsOneWidget);
    final livro = t.getCenter(find.bySemanticsLabel('Colar Livro'));
    final alvo = t.getCenter(find.bySemanticsLabel('Pasta, cor Azul'));
    final g = await t.startGesture(livro);
    await g.moveBy(const Offset(-40, -10));
    await g.moveTo(alvo + const Offset(40, 60));
    await t.pump();
    await g.up();
    await m.assenta(700);
    await m.tocaRotulo('Colar Mala');
    await m.assenta(700);
    await m.tocaRotulo('Colar Mala');
    await m.assenta(500);
    expect(find.text('3 de 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Máximo de 3 figurinhas.'), findsOneWidget);
    // Tocar na colada tira; arrastar para fora também.
    await m.tocaRotulo('Retirar Torii');
    await m.assenta(700);
    expect(find.text('2 de 3'), findsOneWidget);
    final h = await t.startGesture(t.getCenter(find.bySemanticsLabel('Retirar Mala')));
    await h.moveBy(const Offset(0, 40));
    await h.moveBy(const Offset(0, 300));
    await h.up();
    await m.assenta(700);
    expect(find.text('1 de 3'), findsOneWidget);
    await m.tocaRotulo('Criar pasta');
    await m.assenta(900);
    expect(find.text('Criar pasta'), findsNothing);
    expect(m.nomes, contains('Férias'));
    expect(m.escolhidosNomes, {'Férias'});
    final nova = m.quadro.selecao.unico!;
    expect(nova.estilo['color'], 'azul');
    expect((nova.estilo['stickers']! as List).single, containsPair('sticker_id', 'livro'));
    // Mesmo nome: ganha número. Cancelar, Fechar e Esc não criam nada.
    for (final sai in ['Cancelar', 'Fechar', 'Esc']) {
      m.secao.novaPasta();
      await m.assenta(600);
      sai == 'Esc' ? await m.tecla(LogicalKeyboardKey.escape) : await m.tocaRotulo(sai);
      await m.assenta(500);
      expect(find.text('Criar pasta'), findsNothing, reason: sai);
    }
    expect(m.nomes.length, 9);
    m.secao.novaPasta();
    await m.assenta(600);
    await t.enterText(find.byType(EditableText).last, 'Férias');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await m.assenta(900);
    expect(m.nomes, contains('Férias 2'));
    expect(t.takeException(), isNull);
  });

  testWidgets('abas guardam a pasta, a seleção e a rolagem', (t) async {
    final m = Mesa(t, itens: [
      for (var i = 0; i < 300; i++)
        ItemArquivo(fonte: 'servidor', id: 'a$i', pai: '', nome: 'n${'$i'.padLeft(3, '0')}.txt', tipo: TipoItem.texto, mudadoEm: hoje),
    ]);
    await m.abre(comRecentes: false);
    final a = m.casca.aba;
    await m.tecla(LogicalKeyboardKey.end);
    await m.assenta(300);
    expect(m.escolhidosNomes, {'n299.txt'});
    final y = m.quadro.rolagem;
    expect(y, greaterThan(5000));
    m.casca.novaAba();
    await m.assenta();
    expect(m.quadro.rolagem, 0);
    m.casca.escolheAba(a);
    await m.assenta();
    expect(m.quadro.rolagem, y);
    expect(m.escolhidosNomes, {'n299.txt'});
    m.casca.fechaAba(a);
    await m.assenta();
    expect(t.takeException(), isNull);
  });

  testWidgets('Início vazio diz que não há nada', (t) async {
    final m = Mesa(t, itens: const []);
    await m.abre(comRecentes: false);
    expect(find.text('Nada por aqui ainda.'), findsOneWidget);
    expect(find.textContaining('itens', findRichText: true), findsWidgets);
  });
}
