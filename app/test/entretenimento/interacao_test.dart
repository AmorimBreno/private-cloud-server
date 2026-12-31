import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/entretenimento/ficha/barra.dart';
import 'package:meu_drive/secoes/entretenimento/ficha/pecas.dart';
import 'package:meu_drive/secoes/entretenimento/secao.dart';

import 'app.dart';

void main() {
  setUpAll(carregaFonte);

  Future<void> toca(WidgetTester t, Finder f, {double ms = 700}) async {
    await t.tap(f.first);
    await passa(t, ms);
    expect(t.takeException(), isNull);
  }

  testWidgets('ficha de série: abre, muda, desfaz, anda e fecha', (t) async {
    final a = AppEnt(await lojaDeExemplo()), l = a.loja;
    await a.abre(t);
    a.tela.abre('frieren');
    await passa(t, 1200);
    final o = l.get('frieren')!;
    expect(o.e, 14);
    await toca(t, rotulo(RegExp('^Vi o ep')).last);
    expect(o.e, 15);
    await toca(t, rotulo(RegExp('^Desfazer')));
    expect(o.e, 14);
    await toca(t, rotulo('Temporada 2'));
    expect(t.widget<TiraPecas>(find.byType(TiraPecas)).cheio.length, o.temps[1].eps);
    await toca(t, rotulo('Terminei'));
    expect(o.estado, Estado.fim);
    expect(o.fim, hojeDosExemplosNoTeste);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await passa(t, 1200);
    expect(o.estado, Estado.andamento);
    await toca(t, rotulo('Quero ver'));
    expect(o.estado, Estado.fila);
    await toca(t, rotulo(RegExp('^4 estrelas')));
    expect(o.nota, 4);

    // vizinhos: botão, teclado e pedidos em cima do outro
    await toca(t, rotulo(RegExp('^próximo ')), ms: 1500);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await passa(t, 60);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await passa(t, 60);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await passa(t, 1600);
    expect(t.takeException(), isNull);
    expect(rotulo('Voltar'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await passa(t, 900);
    expect(rotulo('Voltar'), findsNothing);
    await a.fecha(t);
  });

  testWidgets('ficha de livro: página, volume, número digitado, barra', (t) async {
    final a = AppEnt(await lojaDeExemplo()), l = a.loja;
    await a.abre(t);
    a.tela.abre('berserk');
    await passa(t, 1200);
    final o = l.get('berserk')!;
    final p = o.p;
    await toca(t, rotulo('Uma página a mais'));
    expect(o.p, p + 1);
    await toca(t, rotulo('Uma página a menos'));
    expect(o.p, p);
    final barra = find.byType(BarraFicha), r = t.getRect(barra);
    await t.tapAt(Offset(r.left + r.width * .75, r.center.dy));
    await passa(t, 900);
    expect(o.p, closeTo(o.pag * .75, 8));
    final tira = t.getRect(find.byType(TiraPecas));
    await t.tapAt(Offset(tira.left + tira.width * 4.5 / 6, tira.center.dy));
    await passa(t, 1400);
    expect(o.v, 5);
    await toca(t, rotulo(RegExp('^Terminei o volume')), ms: 1400);
    expect(o.v, 6);
    await toca(t, rotulo('Voltar'), ms: 900);
    await a.fecha(t);
  });

  testWidgets('editar e remover, com desfazer', (t) async {
    final nucleo = NucleoFalso();
    final a = AppEnt(await lojaDeExemplo(nucleo: nucleo)), l = a.loja;
    await a.abre(t);
    a.tela.abre('orbita');
    await passa(t, 1200);
    await toca(t, rotulo('Mais opções'));
    await toca(t, find.text('Editar'), ms: 900);
    await t.enterText(find.byType(EditableText).first, 'Outra Órbita');
    await t.pump();
    await toca(t, rotulo('Guardar'), ms: 900);
    expect(l.get('orbita')!.titulo, 'Outra Órbita');
    expect(l.get('orbita')!.min, greaterThan(0));
    await toca(t, rotulo('Mais opções'));
    await toca(t, find.text('Remover'), ms: 1200);
    expect(l.get('orbita'), isNull);
    expect(rotulo('Voltar'), findsNothing);
    await toca(t, rotulo('Desfazer'), ms: 900);
    expect(l.get('orbita')!.titulo, 'Outra Órbita');
    await l.guardado();
    final outra = LojaEntretenimento(nucleo, agora: l.agora);
    await outra.carrega();
    expect(outra.get('orbita')!.titulo, 'Outra Órbita');
    outra.dispose();
    await a.fecha(t);
  });

  testWidgets('lançamentos: meses, dia, pôr, tirar, abrir e voltar', (t) async {
    final a = AppEnt(await lojaDeExemplo()), l = a.loja;
    await a.abre(t);
    await toca(t, find.text('Calendário'), ms: 900);
    expect(find.text('Meus lançamentos'), findsOneWidget);
    await toca(t, rotulo('Próximo mês'));
    await toca(t, rotulo('Próximo mês'), ms: 60);
    await toca(t, rotulo('Mês anterior'), ms: 60);
    await toca(t, rotulo('Mês anterior'), ms: 1200);
    expect(rotulo(RegExp('^Janeiro')), findsOneWidget);
    await toca(t, rotulo(RegExp('^sexta-feira, 15 de janeiro')), ms: 1200);
    expect(find.text('Também sai neste dia'), findsOneWidget);
    await toca(t, rotulo('Adicionar ao calendário: Nuvem de Papel'), ms: 1600);
    expect(l.get('nuvem')!.avisar, isTrue);
    await toca(t, rotulo('Tirar do calendário: Nuvem de Papel'), ms: 900);
    expect(l.get('nuvem')!.avisar, isFalse);
    // interromper: dia, outro dia, o mesmo dia
    await toca(t, rotulo(RegExp('^sexta-feira, 15 de janeiro')), ms: 80);
    await toca(t, rotulo(RegExp('^sábado, 9 de janeiro')), ms: 80);
    await toca(t, rotulo(RegExp('^sábado, 9 de janeiro')), ms: 1200);
    await toca(t, rotulo('Hoje'), ms: 1200);
    expect(rotulo(RegExp('^Dezembro')), findsOneWidget);
    await toca(t, rotulo('Abrir Boi de Vidro'), ms: 1200);
    expect(rotulo('Voltar'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await passa(t, 900);
    expect(find.text('Meus lançamentos'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await passa(t, 900);
    expect(find.text('Meus lançamentos'), findsNothing);

    // da ficha: o calendário abre por cima dela
    a.tela.abre('nuvem');
    await passa(t, 1200);
    await toca(t, rotulo('Adicionar ao calendário'), ms: 1800);
    expect(l.get('nuvem')!.avisar, isTrue);
    await toca(t, rotulo('Fechar calendário'), ms: 900);
    expect(rotulo('Voltar'), findsOneWidget);
    await a.fecha(t);
  });

  testWidgets('adicionar: busca, tipos, ficha, entrega e à mão', (t) async {
    final a = AppEnt(await lojaDeExemplo()), l = a.loja;
    await a.abre(t);
    a.tela.adiciona();
    await passa(t, 900);
    await toca(t, rotulo('Filmes').last);
    await t.enterText(find.byType(EditableText).last, 'domingo');
    await passa(t, 500);
    await toca(t, rotulo(RegExp('^Domingo sem Mar, filme')), ms: 1200);
    final d = l.obras.firstWhere((o) => o.titulo == 'Domingo sem Mar');
    expect(d.naLista, isFalse);
    await toca(t, rotulo('Adicionar').last, ms: 3200);
    expect(l.get(d.id)!.estado, Estado.fila);
    expect(find.textContaining('entrou em'), findsOneWidget);
    await toca(t, rotulo('Desfazer').last, ms: 900);
    expect(l.get(d.id)!.naLista, isFalse);

    a.tela.adiciona(tipo: TipoObra.serie);
    await passa(t, 900);
    await t.enterText(find.byType(EditableText).last, 'zzz');
    await passa(t, 500);
    expect(find.text('Nada encontrado'), findsOneWidget);
    await toca(t, rotulo('Adicionar à mão'));
    expect(t.widgetList<EditableText>(find.byType(EditableText)).where((e) => e.controller.text == 'zzz'), hasLength(1));
    await toca(t, rotulo('Adicionar').last, ms: 1500);
    final z = l.obras.firstWhere((o) => o.titulo == 'zzz');
    expect((z.tipo, z.estado), (TipoObra.serie, Estado.fila));

    // Esc em três tempos: limpa, depois fecha
    a.tela.adiciona();
    await passa(t, 900);
    await t.enterText(find.byType(EditableText).last, 'a');
    await passa(t, 300);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await passa(t, 300);
    expect(find.text('Adicionar ao Entretenimento'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await passa(t, 600);
    expect(find.text('Adicionar ao Entretenimento'), findsNothing);
    await a.fecha(t);
  });

  testWidgets('barra lateral: filtros, em andamento, menu Novo', (t) async {
    final a = AppEnt(await lojaDeExemplo()), l = a.loja;
    await a.abre(t);
    for (final v in [VistaEnt.filmes, VistaEnt.series, VistaEnt.animes, VistaEnt.assistir]) {
      await toca(t, rotulo(v.nome), ms: 500);
      expect(a.secao.vista, v);
    }
    await toca(t, rotulo(RegExp('^Vi o episódio 15 de Frieren')).first, ms: 900);
    expect(l.get('frieren')!.e, 15);
    await toca(t, find.text('Correio das Raposas').first, ms: 1200);
    expect(rotulo('Voltar'), findsOneWidget);
    await toca(t, rotulo('Voltar'), ms: 900);
    expect(rotulo('Voltar'), findsNothing);
    expect([for (final n in a.secao.acoesNovo) n.rotulo], ['Livro', 'Mangá', 'Filme', 'Série', 'Anime']);
    await a.fecha(t);
  });

  for (final (w, calmo) in [(900.0, false), (1100.0, true), (1440.0, false), (1920.0, false)]) {
    testWidgets('nada estoura em $w${calmo ? ' sem movimento' : ''}', (t) async {
      final a = AppEnt(await lojaDeExemplo());
      await a.abre(t, tela: Size(w, 700), calmo: calmo);
      for (final id in ['frieren', 'orbita', 'berserk', 'dracula', 'expresso', 'nuvem']) {
        a.tela.abre(id);
        await passa(t, 700);
        expect(t.takeException(), isNull, reason: id);
        a.tela.fechaTudo();
        await passa(t, 600);
      }
      a.tela.lancamentos();
      await passa(t, 700);
      expect(t.takeException(), isNull, reason: 'lançamentos');
      a.tela.fechaTudo();
      await passa(t, 400);
      a.tela.adiciona();
      await passa(t, 700);
      expect(t.takeException(), isNull, reason: 'adicionar');
      await toca(t, rotulo('Adicionar à mão'));
      await a.fecha(t);
    });
  }

  testWidgets('toque e mouse chegam ao cartão', (t) async {
    final a = AppEnt(await lojaDeExemplo());
    await a.abre(t);
    a.secao.vista = VistaEnt.series;
    await passa(t, 600);
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(700, 700));
    for (var x = 300.0; x < 1200; x += 30) {
      await g.moveTo(Offset(x, 760));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.takeException(), isNull);
    await g.removePointer();
    await a.fecha(t);
  });
}

final hojeDosExemplosNoTeste = DateTime.utc(2026, 12, 29);
