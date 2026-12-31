import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

import 'apoio.dart';

const _sky = 'Skyline R34.jpg', _rascunho = 'Rascunho do relatório.docx';
const _prints = 'Prints antigos', _nuvens = 'Nuvens.png', _fuji = 'Monte Fuji.jpg';

void main() {
  setUpAll(carregaFonte);

  testWidgets('agrupa por dia, resume e apaga os comandos sem escolha', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    for (final x in ['Hoje', 'Ontem', '22 de dezembro', _sky, _fuji, '14:20', '4,1 MB', '7 itens · 322 MB']) {
      expect(find.text(x), findsOneWidget, reason: x);
    }
    expect(m.ligado('Restaurar'), isFalse);
    expect(m.ligado('Excluir de vez'), isFalse);
    expect(m.ligado('Esvaziar lixeira'), isTrue);
    expect(find.bySemanticsLabel(RegExp('^$_sky.*Some em 30 dias')), findsOneWidget);
    s.dispose();
  });

  testWidgets('clique, Ctrl, Shift, setas, Ctrl+A e Esc escolhem como em Arquivos', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.toca(_rascunho);
    expect(m.escolhidos, {_rascunho});
    expect(find.text('1 item selecionado · 1,2 MB'), findsOneWidget);
    expect(m.ligado('Restaurar'), isTrue);
    await m.toca(_nuvens);
    expect(m.escolhidos, {_nuvens});
    await m.comTecla(LogicalKeyboardKey.controlLeft, _sky);
    expect(m.escolhidos, {_nuvens, _sky});
    await m.comTecla(LogicalKeyboardKey.controlLeft, _sky);
    expect(m.escolhidos, {_nuvens});
    await m.toca(_rascunho);
    await m.comTecla(LogicalKeyboardKey.shiftLeft, _nuvens);
    expect(m.escolhidos, {_rascunho, _prints, _nuvens});

    await m.toca(_sky);
    await m.tecla(LogicalKeyboardKey.arrowDown);
    expect(m.escolhidos, {_rascunho});
    await m.tecla(LogicalKeyboardKey.arrowDown, shift: true);
    expect(m.escolhidos, {_rascunho, _prints});
    await m.tecla(LogicalKeyboardKey.arrowUp);
    expect(m.escolhidos, {_rascunho});
    await m.tecla(LogicalKeyboardKey.end);
    expect(m.escolhidos, {_fuji});
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    expect(m.escolhidos.length, 7);
    await m.tecla(LogicalKeyboardKey.escape);
    expect(m.escolhidos, isEmpty);
    await m.toca(_sky);
    await t.tapAt(const Offset(600, 700), kind: PointerDeviceKind.mouse);
    await t.pump();
    expect(m.escolhidos, isEmpty);
  });

  testWidgets('Restaurar avisa de onde voltou, e Desfazer devolve e reescolhe', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    await m.toca(_sky);
    await m.comando('Restaurar');
    expect(m.nomes, isNot(contains(_sky)));
    expect(find.text('De volta em Imagens'), findsOneWidget);
    await m.comando('Desfazer');
    expect(m.nomes, contains(_sky));
    expect(m.escolhidos, {_sky});
    expect(find.text('De volta em Imagens'), findsNothing);

    await m.toca(_sky);
    await m.comTecla(LogicalKeyboardKey.controlLeft, _rascunho);
    await m.comando('Restaurar');
    expect(find.text('2 itens de volta'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pump();
    expect(find.text('2 itens de volta'), findsNothing);
    s.dispose();
  });

  testWidgets('nota restaurada também se desfaz; caderno não', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre(itens: [
      ItemLixeira(
        id: 'n',
        tipo: TipoLixo.nota,
        nome: 'Ideias',
        item: TipoItem.texto,
        tamanho: 900,
        apagadoEm: hoje,
        somaEm: hoje.add(const Duration(days: 30)),
      ),
      ItemLixeira(
        id: 'c',
        tipo: TipoLixo.caderno,
        nome: 'Aulas',
        item: TipoItem.pasta,
        tamanho: 0,
        apagadoEm: hoje,
        somaEm: hoje.add(const Duration(days: 30)),
      ),
    ]);
    await m.toca('Ideias');
    await m.comando('Restaurar');
    expect(find.text('De volta em Início'), findsOneWidget);
    await m.comando('Desfazer');
    expect(m.escolhidos, {'Ideias'});
    await m.toca('Aulas');
    await m.comando('Restaurar');
    expect(find.text('Desfazer'), findsNothing);
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });

  testWidgets('excluir de vez pergunta antes, no botão e no Delete', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    await m.toca(_sky);
    await m.comando('Excluir de vez');
    expect(find.text('Excluir $_sky de vez?'), findsOneWidget);
    expect(find.text('Libera 4,1 MB. Não dá para desfazer.'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(300);
    expect(find.text('Excluir $_sky de vez?'), findsNothing);
    expect(m.nomes, contains(_sky));
    // o Esc ficou na pergunta e o foco voltou para a lista
    expect(m.escolhidos, {_sky});

    await m.comTecla(LogicalKeyboardKey.controlLeft, _nuvens);
    await m.tecla(LogicalKeyboardKey.delete);
    await m.assenta(500);
    expect(find.text('Excluir 2 itens de vez?'), findsOneWidget);
    await m.toca('Excluir');
    await m.assenta();
    expect(m.nomes.length, 5);
    expect(m.nomes, isNot(contains(_nuvens)));
    expect(find.text('5 itens · 314 MB'), findsOneWidget);
    s.dispose();
  });

  testWidgets('esvaziar pergunta e deixa a lixeira vazia, sem comandos', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    await m.comando('Esvaziar lixeira');
    expect(find.text('Excluir 7 itens de vez?'), findsOneWidget);
    expect(find.text('Libera 322 MB. Não dá para desfazer.'), findsOneWidget);
    await m.toca('Excluir');
    await m.assenta();
    expect(find.text('Lixeira vazia'), findsOneWidget);
    for (final c in ['Restaurar', 'Excluir de vez', 'Esvaziar lixeira']) {
      expect(m.ligado(c), isFalse, reason: c);
    }
    expect(t.binding.hasScheduledFrame, isFalse);
    s.dispose();
  });

  testWidgets('sem conexão a lista fica e os comandos apagam', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.toca(_sky);
    await m.nucleo.sincronia.ligaRede(false);
    await m.assenta();
    expect(find.text(_sky), findsOneWidget);
    for (final c in ['Restaurar', 'Excluir de vez', 'Esvaziar lixeira']) {
      expect(m.ligado(c), isFalse, reason: c);
    }
    await m.tecla(LogicalKeyboardKey.delete);
    await m.assenta(300);
    expect(find.textContaining('de vez?'), findsNothing);
    await m.nucleo.sincronia.ligaRede(true);
    await m.assenta();
    expect(m.ligado('Restaurar'), isTrue);
  });

  testWidgets('falha parcial: o que falhou fica na lista e o aviso conta', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    m.nucleo.lixeira.recusa.add('lixo-b');
    await m.toca(_sky);
    await m.comTecla(LogicalKeyboardKey.controlLeft, _rascunho);
    await m.comando('Restaurar');
    expect(m.nomes, contains(_rascunho));
    expect(m.nomes, isNot(contains(_sky)));
    expect(find.text('De volta em Imagens · 1 item não voltou'), findsOneWidget);
    expect(m.escolhidos, {_rascunho});
    await m.comando('Excluir de vez');
    await m.toca('Excluir');
    await m.assenta(500);
    expect(find.text('1 item não foi excluído'), findsOneWidget);
    expect(m.nomes, contains(_rascunho));
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });

  testWidgets('a busca filtra pelo nome, por aba, e cada aba escolhe por si', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.toca(_sky);
    m.secao.busca.texto.value = 'relatorio';
    await m.assenta(300);
    expect(find.text(_rascunho), findsOneWidget);
    expect(find.text(_sky), findsNothing);
    expect(find.text('Ontem'), findsNothing);
    expect(m.escolhidos, isEmpty);
    m.secao.busca.texto.value = 'zzz';
    await m.assenta(300);
    expect(find.text('Nada encontrado com esse nome.'), findsOneWidget);
    m.secao.busca.texto.value = '';
    await m.assenta(300);

    await m.toca(_sky);
    final primeira = m.casca.aba;
    m.casca.novaAba();
    m.casca.vaiSecao('lixeira');
    await m.assenta();
    expect(m.escolhidos, isEmpty);
    await m.toca(_nuvens);
    m.casca.escolheAba(primeira);
    await m.assenta();
    expect(m.escolhidos, {_sky});
  });

  testWidgets('os atalhos de Arquivos continuam na barra lateral', (t) async {
    final m = Mesa(t);
    await m.abre();
    expect(find.text('Fixados'), findsOneWidget);
    expect(find.text('Horários.pdf'), findsOneWidget);
  });

  testWidgets('fechar a aba no meio de uma ação não quebra', (t) async {
    final m = Mesa(t);
    await m.abre();
    final primeira = m.casca.aba;
    m.casca.novaAba();
    m.casca.vaiSecao('lixeira');
    await m.assenta();
    await m.toca(_sky);
    m.nucleo.demora = const Duration(milliseconds: 500);
    final espera = m.secao.restaura();
    m.casca.fechaAba(m.casca.aba);
    await m.assenta(2500);
    await espera;
    expect(m.casca.aba, primeira);
    expect(m.nomes, isNot(contains(_sky)));
    expect(t.takeException(), isNull);
  });
}
