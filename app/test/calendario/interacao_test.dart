import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/secoes/calendario/cartoes/cartao.dart' show Tamanho;
import 'package:meu_drive/secoes/calendario/vista/fluxo.dart' show CartaoVivo;

import 'apoio.dart';

/// Percorre cada controle da seção dentro da casca, com o núcleo falso.
void main() {
  Finder cartao(String titulo, [Tamanho? t]) => find.byWidgetPredicate(
    (w) => w is CartaoVivo && w.e.titulo == titulo && !w.vaga && (t == null || w.tamanho == t),
  );
  Finder campo(String r) => find.byWidgetPredicate((w) => w is CampoTexto && w.rotulo == r);
  List<String> titulos(Palco p, String d) => [for (final e in p.loja.dia(d)) e.titulo];

  testWidgets('cabeçalho: vistas, setas, hoje e teclas', (t) async {
    final p = Palco(t);
    await p.monta();
    for (final v in [Vista.semana, Vista.dia, Vista.agenda, Vista.mes]) {
      await p.toca(rotulo(v.nome).last, espera: 900);
      expect(p.c.vista, v);
    }
    await p.toca(rotulo('Seguinte'));
    expect(p.c.d, '2027-01-01');
    expect(p.c.temHoje, isFalse);
    await p.toca(rotulo('Hoje'));
    expect(p.c.d, '2026-12-29');
    await p.toca(rotulo('Anterior'));
    expect(p.c.d, '2026-11-01');
    await p.tecla(LogicalKeyboardKey.keyT);
    await p.tecla(LogicalKeyboardKey.keyS);
    await p.tecla(LogicalKeyboardKey.arrowRight);
    expect(p.c.d, '2027-01-05');
    await p.tecla(LogicalKeyboardKey.keyD);
    await p.tecla(LogicalKeyboardKey.arrowLeft);
    expect(p.c.d, '2027-01-04');
    expect(t.takeException(), isNull);
  });

  testWidgets('mês: criar no dia vazio com texto livre, e desfazer ao apagar', (t) async {
    final p = Palco(t);
    await p.monta();
    final r = p.c.viva!.lugarDoDia('2026-12-09')!;
    await t.tapAt(r.center, kind: PointerDeviceKind.mouse);
    await p.passa();
    expect(p.c.janela.value, isA<PedeCria>());
    expect(p.c.rascunho.value!.d, '2026-12-09');
    await t.enterText(campo('Título'), 'Cinema com a Júlia 10/12 às 19h');
    await p.passa(200);
    expect(p.c.rascunho.value!.d, '2026-12-10');
    expect(p.c.rascunho.value!.h, '19:00');
    await p.toca(rotulo('Criar'));
    expect(p.c.janela.value, isNull);
    expect(p.c.rascunho.value, isNull);
    final e = p.loja.dia('2026-12-10').single;
    expect(e.h, '19:00');
    // foi para o disco
    await p.loja.guardado();
    expect((await p.nucleo.documentos.le('notas', e.nid!))?.corpo['titulo'], e.pagina!.tituloCru);
    // botão direito, apagar, desfazer
    await t.tap(cartao(e.titulo), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await p.passa(300);
    await p.toca(rotulo('Apagar'));
    expect(titulos(p, '2026-12-10'), isEmpty);
    await p.toca(rotulo('Desfazer'));
    expect(titulos(p, '2026-12-10'), [e.titulo]);
    expect(t.takeException(), isNull);
  });

  testWidgets('mês: arrastar no vazio escolhe dias; arrastar cartão muda o dia', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.arrasta(p.c.viva!.lugarDoDia('2026-12-07')!.center, p.c.viva!.lugarDoDia('2026-12-10')!.center);
    final q = p.c.janela.value! as PedeCria;
    expect((q.d, q.df), ('2026-12-07', '2026-12-10'));
    await p.tecla(LogicalKeyboardKey.escape);
    expect(p.c.janela.value, isNull);

    await p.arrasta(t.getCenter(cartao('Virada')), p.c.viva!.lugarDoDia('2026-12-23')!.center);
    expect(titulos(p, '2026-12-23'), ['Virada']);
    expect(find.text('Movido para 23 de dezembro'), findsOneWidget);
    await p.toca(rotulo('Desfazer'));
    expect(titulos(p, '2026-12-31'), contains('Virada'));

    // na borda o mês vira; Esc desiste
    await p.arrasta(
      t.getCenter(cartao('Virada')),
      const Offset(700, 875),
      antesDeSoltar: () async {
        await p.passa(700);
        expect(p.c.d.substring(0, 7), '2027-01');
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
      },
    );
    expect(titulos(p, '2026-12-31'), contains('Virada'));
    expect(t.takeException(), isNull);
  });

  testWidgets('mês: abrir o dia, espiar, editar, cor, tipo, data, repetição', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.toca(find.text('+2'));
    expect(cartao('Última Órbita'), findsOneWidget);
    await p.toca(cartao('Ligar para a oficina').last);
    expect(p.c.janela.value, isA<PedeEspia>());

    await p.toca(rotulo('Editar'));
    await t.enterText(campo('Nome'), 'Ligar para o dentista');
    await p.passa(200);
    expect(titulos(p, '2026-12-29'), contains('Ligar para o dentista'));
    Evento e() => p.loja.dia('2026-12-29').firstWhere((e) => e.titulo == 'Ligar para o dentista');
    await p.toca(rotulo('Papel rosa'));
    expect(e().texto('postit'), 'rosa');
    await p.toca(rotulo('Cor'));
    await p.toca(rotulo('Verde'));
    expect(e().cor, 'verde');
    await p.toca(rotulo('Lembrete').last);
    await p.toca(rotulo('Reunião').last);
    expect(e().tipo, 'reuniao');
    await p.toca(rotulo('Não repete'));
    await p.toca(rotulo('Toda terça'));
    expect(e().rep, 'semana');
    expect(titulos(p, '2027-01-05'), contains('Ligar para o dentista'));
    await p.toca(rotulo('terça, 29 de dezembro, 14h'));
    await p.toca(rotulo('Hora, meia hora depois'));
    expect(e().h, '14:30');
    await p.toca(rotulo('30 de dezembro').last);
    expect(titulos(p, '2026-12-30'), contains('Ligar para o dentista'));
    await p.tecla(LogicalKeyboardKey.escape);
    expect(p.c.folhas.value, isEmpty);
    expect(p.c.janela.value, isNotNull, reason: 'Esc fecha só a folha');
    await p.toca(rotulo('Abrir a página'));
    expect(p.paginas, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('mês: teclado e roda', (t) async {
    final p = Palco(t);
    await p.monta();
    p.c.viva!.foca();
    await p.passa(50);
    await p.tecla(LogicalKeyboardKey.arrowRight, espera: 100);
    expect(p.c.d, '2026-12-30');
    await p.tecla(LogicalKeyboardKey.pageDown);
    expect(p.c.d, '2027-01-30');
    await p.tecla(LogicalKeyboardKey.pageUp);
    await p.tecla(LogicalKeyboardKey.home, espera: 100);
    expect(p.c.d, '2026-12-27');
    await p.tecla(LogicalKeyboardKey.enter);
    expect(find.bySemanticsLabel(RegExp('domingo, 27 de dezembro')), findsWidgets);
    await p.tecla(LogicalKeyboardKey.escape);
    final rato = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(700, 500));
    await t.sendEventToBinding(rato.scroll(const Offset(0, 120)));
    await p.passa(1200);
    expect(p.c.d.substring(0, 7), '2027-01');
    expect(t.takeException(), isNull);
  });

  testWidgets('semana: criar arrastando, mover, esticar, dia inteiro', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.tecla(LogicalKeyboardKey.keyS, espera: 1000);
    final bloco = t.getRect(cartao('Alinhamento da semana', Tamanho.bloco));
    // 9h30 a 10h15 dá 45 px a 60 px por hora
    expect(bloco.height, closeTo(43, 1));

    // mover uma hora para baixo e um dia para o lado
    final dia = p.c.viva!.lugarDoDia('2026-12-31')!;
    final de = t.getCenter(cartao('Conversa sobre o app', Tamanho.bloco));
    await p.arrasta(de, Offset(dia.center.dx, de.dy + 60));
    var e = p.loja.dia('2026-12-31').firstWhere((e) => e.titulo == 'Conversa sobre o app');
    expect((e.h, e.hf), ('11:00', '12:00'));
    expect(find.text('Movido para 31 de dezembro, 11h'), findsOneWidget);
    await p.toca(rotulo('Desfazer'));
    e = p.loja.dia('2026-12-29').firstWhere((e) => e.titulo == 'Conversa sobre o app');
    expect(e.h, '10:00');

    // esticar pela borda
    final r = t.getRect(cartao('Conversa sobre o app', Tamanho.bloco));
    await p.arrasta(Offset(r.center.dx, r.bottom - 3), Offset(r.center.dx, r.bottom + 42));
    e = p.loja.evento(e.id)!;
    expect(e.hf, '11:45');
    expect(find.text('Termina às 11h45'), findsOneWidget);

    // para a faixa do dia inteiro
    final c = t.getCenter(cartao('Conversa sobre o app', Tamanho.bloco));
    final topo = t.getCenter(cartao('Mercado', Tamanho.linha));
    await p.arrasta(c, Offset(c.dx, topo.dy));
    expect(p.loja.evento(e.id)!.dia, isTrue);

    // criar arrastando
    final x = p.c.viva!.lugarDoDia('2026-12-31')!.center.dx;
    await p.arrasta(Offset(x, r.top + 120), Offset(x, r.top + 210));
    final q = p.c.janela.value! as PedeCria;
    expect(minutos(q.hf) - minutos(q.h), inInclusiveRange(75, 105));
    await t.enterText(campo('Título'), 'Ensaio');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await p.passa();
    expect(titulos(p, '2026-12-31'), contains('Ensaio'));

    // cabeçalho do dia leva ao dia
    await p.toca(rotulo('quinta, 31 de dezembro'));
    expect((p.c.vista, p.c.d), (Vista.dia, '2026-12-31'));
    expect(t.takeException(), isNull);
  });

  testWidgets('semana: teclado nos cartões', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.tecla(LogicalKeyboardKey.keyS, espera: 1000);
    p.c.viva!.foca();
    await p.passa(400);
    for (var i = 0; i < 2; i++) {
      await p.tecla(LogicalKeyboardKey.arrowDown, espera: 400);
    }
    await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await p.tecla(LogicalKeyboardKey.arrowDown);
    await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(p.loja.dia('2026-12-29').firstWhere((e) => e.titulo == 'Conversa sobre o app').h, '10:15');
    await p.tecla(LogicalKeyboardKey.enter);
    expect(p.c.janela.value, isA<PedeEspia>());
    await p.tecla(LogicalKeyboardKey.escape);
    await p.tecla(LogicalKeyboardKey.delete);
    expect(titulos(p, '2026-12-29'), isNot(contains('Conversa sobre o app')));
    expect(t.takeException(), isNull);
  });

  testWidgets('dia: marcar item, clicar na hora', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.tecla(LogicalKeyboardKey.keyD, espera: 1000);
    final mercado = p.loja.dia('2026-12-29').firstWhere((e) => e.titulo == 'Mercado');
    await p.toca(rotulo('Ovos'));
    expect(p.loja.tarefas(p.loja.evento(mercado.id)!)[1].feito, isTrue);
    final r = t.getRect(cartao('Conversa sobre o app', Tamanho.bloco));
    await t.tapAt(Offset(r.center.dx, r.bottom + 96 * 1.2), kind: PointerDeviceKind.mouse);
    await p.passa();
    expect((p.c.janela.value! as PedeCria).h, '12:00');
    await p.tecla(LogicalKeyboardKey.escape);
    expect(t.takeException(), isNull);
  });

  testWidgets('agenda: ficou para trás, vãos, andar', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.tecla(LogicalKeyboardKey.keyA, espera: 1000);
    await p.toca(rotulo('Trazer Renovar a carteirinha para hoje'));
    expect(titulos(p, '2026-12-29'), contains('Renovar a carteirinha'));
    await p.toca(rotulo('Desfazer'));
    await p.toca(rotulo('Concluir Renovar a carteirinha'));
    expect(p.loja.pendentes, isEmpty);
    await p.toca(rotulo('Seguinte'), espera: 1200);
    expect(p.c.d, '2027-01-01');
    await t.sendEventToBinding(
      (TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(700, 500))).scroll(const Offset(0, 3000)),
    );
    await p.passa(600);
    expect(p.c.d.compareTo('2027-01-05'), greaterThan(0), reason: p.c.d);
    await p.toca(rotulo(RegExp('^Novo evento, ')).hitTestable());
    expect(p.c.janela.value, isA<PedeCria>());
    await p.tecla(LogicalKeyboardKey.escape);
    await p.toca(rotulo('Hoje'), espera: 1500);
    expect(p.c.temHoje, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('busca: teclado e escolher leva ao dia', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.toca(rotulo('Buscar eventos'));
    await t.enterText(campo('Buscar eventos'), 'dentista');
    await p.passa(200);
    expect(rotulo('Dentista, 4 de janeiro'), findsOneWidget);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await p.passa(1500);
    expect(p.c.d, '2027-01-04');
    expect(p.c.janela.value, isA<PedeEspia>());
    await p.tecla(LogicalKeyboardKey.escape);
    await p.toca(rotulo('Buscar eventos'));
    await t.enterText(campo('Buscar eventos'), 'xyz');
    await p.passa(200);
    expect(find.textContaining('Nada com', findRichText: true), findsOneWidget);
    await p.tecla(LogicalKeyboardKey.escape);
    expect(p.c.buscando.value, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('lado: mês pequeno, próximo, calendários', (t) async {
    final p = Palco(t);
    await p.monta();
    await p.toca(rotulo('Mês seguinte'));
    await p.toca(rotulo('Ver o mês'));
    expect(p.c.d, '2027-01-01');
    await p.toca(rotulo(RegExp('^Próximo: Ligar para a oficina')));
    expect(p.c.d, '2026-12-29');
    expect(p.c.janela.value, isA<PedeEspia>());
    await p.tecla(LogicalKeyboardKey.escape);
    await p.toca(rotulo('Aniversários'));
    expect(p.loja.calendario('pessoas')!.ligado, isFalse);
    expect(cartao('Otávio'), findsNothing);
    await p.toca(rotulo('Aniversários'));
    await t.tap(rotulo('Agenda').first, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await p.passa();
    await p.toca(rotulo('Mostrar só este'));
    expect([for (final k in p.loja.calendarios) if (k.ligado) k.id], ['agenda']);
    await p.toca(rotulo('Opções de Agenda'));
    await p.toca(rotulo('Coral'));
    expect(p.loja.calendario('agenda')!.cor, 'coral');
    await p.toca(rotulo('Meus calendários'));
    expect(rotulo('Aniversários'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('criar cada tipo pela tecla n, com os campos dele', (t) async {
    final p = Palco(t);
    await p.monta();
    for (final (nome, tipo) in [
      ('Lembrete', 'lembrete'), ('Lista de compras', 'compras'), ('Reunião', 'reuniao'), ('Viagem', 'viagem'), //
      ('Filme', 'filme'), ('Show', 'show'), ('Restaurante', 'restaurante'), ('Aniversário', 'aniversario'),
      ('Treino', 'treino'), ('Prazo', 'prazo'), ('Conta', 'conta'), ('Consulta', 'consulta'), ('Encomenda', 'encomenda'),
    ]) {
      await p.tecla(LogicalKeyboardKey.keyN);
      expect(p.c.janela.value, isA<PedeCria>(), reason: nome);
      await t.ensureVisible(rotulo(nome).first);
      await p.toca(rotulo(nome));
      expect(p.c.rascunho.value!.tipo, tipo);
      await t.enterText(campo('Título'), 'Teste de $tipo');
      if (tipo == 'conta') await t.enterText(campo('Valor'), '12,50');
      if (tipo == 'compras') {
        await t.enterText(campo('Item da lista'), 'Arroz, feijão');
      }
      if (tipo == 'reuniao') {
        await t.enterText(campo('Pessoas'), 'Ana,');
        await p.passa(100);
      }
      await p.passa(100);
      await p.toca(rotulo('Criar'), espera: 900);
      expect(p.c.janela.value, isNull, reason: nome);
      final e = p.loja.busca('Teste de $tipo').first;
      expect(e.tipo, tipo);
      if (tipo == 'conta') expect(e.numero('valor'), 12.5);
      if (tipo == 'reuniao') expect(e.pessoas, ['Ana']);
      if (tipo == 'compras') expect([for (final x in p.loja.tarefas(e)) x.txt], ['Arroz', 'feijão']);
      expect(t.takeException(), isNull, reason: nome);
    }
  });

  testWidgets('sem nada guardado e sem as outras seções', (t) async {
    final p = Palco(t);
    await p.monta(exemplos: false, ligada: false);
    for (final k in [LogicalKeyboardKey.keyS, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyM]) {
      await p.tecla(k, espera: 900);
    }
    await p.tecla(LogicalKeyboardKey.keyN);
    expect(rotulo('Criar e abrir a página'), findsNothing);
    await t.enterText(campo('Título'), 'Primeiro');
    // clicar fora com texto cria
    await t.tapAt(const Offset(300, 90), kind: PointerDeviceKind.mouse);
    await p.passa();
    expect(p.loja.busca('Primeiro'), hasLength(1));
    expect(p.loja.calendarios.first.nome, 'Agenda');
    expect(t.takeException(), isNull);
  });

  testWidgets('sem movimento, tudo muda na hora', (t) async {
    final p = Palco(t);
    await p.monta(calmo: true);
    await p.tecla(LogicalKeyboardKey.keyS, espera: 64);
    await p.tecla(LogicalKeyboardKey.arrowRight, espera: 64);
    expect(p.c.d, '2027-01-05');
    expect(cartao('Planejamento de janeiro'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
