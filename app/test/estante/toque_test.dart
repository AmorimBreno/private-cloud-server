import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/comum/estrelas.dart';
import 'package:meu_drive/comum/icones.dart';
import 'package:meu_drive/secoes/entretenimento/estante/vista_estante.dart';

import 'apoio.dart';

const _tela = Size(1047, 823);

Future<VistaMontada> _abre(WidgetTester t, {bool enfeites = false}) async {
  final v = await montaVista(
    t,
    tela: _tela,
    enfeites: enfeites ? const LojaDosEnfeites() : null,
  );
  await corre(t, 2500);
  return v;
}

Future<VistaMontada> _naFileira(WidgetTester t, String id) async {
  final v = await _abre(t);
  v.controle.mergulha(id);
  await corre(t, 2600);
  expect(v.controle.naFileira, isTrue);
  return v;
}

Future<void> _toca(WidgetTester t, String rotulo) async {
  final f = find.bySemanticsLabel(rotulo);
  expect(f, findsWidgets, reason: rotulo);
  await t.tapAt(t.getCenter(f.first), kind: PointerDeviceKind.mouse);
  await corre(t, 900);
}

Obra v120() => Obra.json({
  ...(json('dados/estante.json')['obras'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((o) => o['id'] == 'berserk'),
  'id': 'longa',
  'titulo': 'Coleção Longa',
  'vols': 120,
  'em': {'v': 60, 'p': 10},
});

void main() {
  testWidgets('arrastar com o mouse muda de prateleira e de situação', (
    t,
  ) async {
    final v = await _abre(t);
    final g = await t.startGesture(
      const Offset(512, 242),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 1; i <= 30; i++) {
      await g.moveTo(Offset(512 + i * 6, 242 + i * 9));
      await t.pump(const Duration(milliseconds: 16));
    }
    await foto(t, 't-leva');
    // Espera na beirada de baixo até a prateleira da fila subir.
    await g.moveTo(const Offset(690, 780));
    await corre(t, 1500);
    await foto(t, 't-leva-fila');
    await g.moveTo(const Offset(690, 640));
    await corre(t, 300);
    await g.up();
    await corre(t, 1500);
    await foto(t, 't-solta');
    expect(v.mudancas, isNotEmpty);
    expect(v.obra('dracula').situacao, isNot(Situacao.andamento));
    expect(v.controle.memoria!.pinos, contains('dracula'));
    expect(await quadrosAteParar(t), isNot(-1));
  });

  testWidgets('clique mergulha; clique na vizinha anda; clique na capa abre', (
    t,
  ) async {
    final v = await _abre(t);
    await t.tapAt(const Offset(512, 242), kind: PointerDeviceKind.mouse);
    await corre(t, 2600);
    expect(v.controle.naFileira, isTrue);
    await t.tapAt(const Offset(730, 380), kind: PointerDeviceKind.mouse);
    await corre(t, 1500);
    expect(v.abertas, isEmpty);
    await t.tapAt(const Offset(500, 380), kind: PointerDeviceKind.mouse);
    await corre(t, 100);
    expect(v.abertas.single.$1, 'leguas');
    await _toca(t, 'Voltar para a estante');
    await corre(t, 1200);
    expect(v.controle.naFileira, isFalse);
  });

  testWidgets('folhear: botões, arrastar as folhas, número e terminar', (
    t,
  ) async {
    final v = await _naFileira(t, 'dracula');
    await _toca(t, 'Uma página a mais');
    expect(v.obra('dracula').pagina, 213);
    await _toca(t, 'Uma página a menos');
    expect(v.obra('dracula').pagina, 212);
    final f = t.getRect(find.bySemanticsLabel('Página em que estou').first);
    final g = await t.startGesture(
      f.center, // a fita, que se puxa pela régua
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(8, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await foto(t, 't-folheia');
    await g.up();
    await corre(t, 900);
    expect(v.obra('dracula').pagina, greaterThan(280));
    await _toca(t, 'Digitar a página');
    await t.enterText(find.byType(EditableText), '100');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await corre(t, 900);
    expect(v.obra('dracula').pagina, 100);
    await t.tap(find.text('Terminei'));
    await corre(t, 2600);
    await foto(t, 't-terminou');
    expect(v.obra('dracula').situacao, Situacao.fim);
    final e = t.getRect(find.byType(Estrelas));
    await t.tapAt(
      Offset(e.left + e.width * .7, e.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await corre(t, 900);
    expect(v.obra('dracula').nota, 4);
    await foto(t, 't-nota');
    await _toca(t, 'Voltar a ler');
    await corre(t, 1500);
    expect(v.obra('dracula').situacao, Situacao.andamento);
    expect(await quadrosAteParar(t), isNot(-1));
  });

  testWidgets('volumes: anterior e próximo', (t) async {
    final v = await _naFileira(t, 'berserk');
    final n = v.obra('berserk').volumeAtual;
    await _toca(t, 'Próximo volume');
    expect(v.obra('berserk').volumeAtual, n + 1);
    await foto(t, 't-volume');
    await _toca(t, 'Volume anterior');
    expect(v.obra('berserk').volumeAtual, n);
  });

  testWidgets('na fila: começar', (t) async {
    final v = await _naFileira(t, 'moby');
    await foto(t, 't-fila');
    await _toca(t, 'Começar ${v.obra('moby').titulo}');
    await corre(t, 1500);
    expect(v.obra('moby').situacao, Situacao.andamento);
  });

  testWidgets('decorar: pôr um enfeite, arrastar para a lixeira', (t) async {
    final v = await _abre(t, enfeites: true);
    final antes = v.controle.memoria!.enfeites.length;
    v.controle.decora();
    await corre(t, 600);
    await foto(t, 't-bandeja');
    await _toca(t, 'Pôr gato');
    expect(v.controle.memoria!.enfeites.length, antes + 1);

    // O relógio da primeira prateleira vai para a lixeira.
    v.controle.inicio();
    await corre(t, 1500);
    await _toca(t, 'Fechar decoração');
    final g = await t.startGesture(
      const Offset(808, 250),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(const Offset(4, -8));
      await t.pump(const Duration(milliseconds: 16));
    }
    await corre(t, 400);
    await foto(t, 't-lixeira');
    final lixo = find.byWidgetPredicate(
      (w) => w is Icone && w.rotulo == 'Lixeira',
    );
    expect(lixo, findsOneWidget);
    await g.moveTo(t.getCenter(lixo));
    await corre(t, 300);
    await foto(t, 't-lixeira2');
    await g.up();
    await corre(t, 900);
    expect(v.controle.memoria!.enfeites.length, antes);
  });

  testWidgets('coleção maior que a prateleira', (t) async {
    final o = v120();
    final v = await montaVista(
      t,
      tela: _tela,
      enfeites: null,
      obras: [o, ...obrasDeExemplo()],
      arrumacao: const {},
    );
    await corre(t, 2500);
    await foto(t, 't-longa');
    v.controle.mergulha('longa', 60);
    await corre(t, 2600);
    await foto(t, 't-longa-fileira');
    for (var i = 0; i < 3; i++) {
      await _toca(t, 'Próximo volume');
    }
    expect(v.obra('longa').volumeAtual, 63);
    v.controle.volta();
    await corre(t, 1600);
    await foto(t, 't-longa-volta');
    expect(v.controle.naFileira, isFalse);
  });

  testWidgets('roda por cima dos botões e menos movimento', (t) async {
    final v = await montaVista(t, tela: _tela, enfeites: null, calmo: true);
    await corre(t, 200);
    final p = TestPointer(3, PointerDeviceKind.mouse)
      ..hover(const Offset(60, 30));
    await t.sendEventToBinding(p.scroll(const Offset(0, 300)));
    await corre(t, 100);
    expect(v.controle.memoria!.s, greaterThan(100));
    v.controle.mergulha('dracula');
    await corre(t, 64);
    expect(v.controle.naFileira, isTrue);
    expect(await quadrosAteParar(t, limite: 120), isNot(-1));
  });

  testWidgets('fora da vista não gasta quadro', (t) async {
    final v = await _abre(t, enfeites: true);
    v.ligada.value = false;
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pump(const Duration(seconds: 20));
    expect(t.binding.hasScheduledFrame, isFalse);
    v.ligada.value = true;
    await corre(t, 100);
    expect(t.binding.hasScheduledFrame, isTrue, reason: 'o relógio volta');
  });
}
