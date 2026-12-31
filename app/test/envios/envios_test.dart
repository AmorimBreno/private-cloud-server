import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/envios.dart';

import 'apoio.dart';

EstadoTransferencia estado(Mesa m, int i) => m.envios.todos.firstWhere((e) => e.id == 'e$i').estado;

void main() {
  setUpAll(carregaFonte);

  testWidgets('mostra a conta, o que falta, a velocidade e a fila', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    expect(m.envios.selo.value, isFalse);
    await m.semeiaEnvios();
    expect(m.envios.selo.value, isTrue);
    await m.toca('Envios');
    await m.assenta();
    expect(find.text('3'), findsOneWidget);
    expect(find.text('/ 10'), findsOneWidget);
    expect(find.text('Faltam 88 MB'), findsOneWidget);
    expect(find.text('38 MB/s'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('RX-7 amarelo.jpg'), findsOneWidget);
    expect(find.text('3 de 8'), findsOneWidget);
    expect(find.text('0 de 1'), findsNWidgets(2));
    s.dispose();
  });

  testWidgets('cancela, tira da fila, pausa e continua tudo', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    await m.semeiaEnvios();
    await m.toca('Envios');
    await m.assenta();
    await m.toca('Cancelar envio de Demo do app.mp4');
    await m.toca('Tirar RX-7 laranja.jpg da fila');
    await m.assenta();
    expect(find.text('/ 8'), findsOneWidget);
    expect(m.rotulo('Cancelar envio de Demo do app.mp4'), findsNothing);
    expect(find.text('3 de 7'), findsOneWidget);
    await m.toca('Pausar tudo');
    await m.assenta();
    expect(find.text('Pausado'), findsOneWidget);
    expect(m.envios.selo.value, isFalse);
    expect((await m.nucleo.transferencias.lista()).where((x) => x.estado == EstadoTransferencia.pausada), hasLength(5));
    await m.toca('Continuar tudo');
    await m.assenta();
    expect(estado(m, 3), EstadoTransferencia.naFila);
    expect(m.envios.selo.value, isTrue);
    expect(m.rotulo('Pausar tudo'), findsOneWidget);
    s.dispose();
  });

  testWidgets('termina, apaga o selo e começa outra rodada', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    await m.semeiaEnvios();
    await m.toca('Envios');
    await m.assenta();
    for (var i = 3; i < 10; i++) {
      m.nucleo.anda('e$i', 1);
    }
    await m.assenta();
    expect(find.text('Tudo enviado'), findsNWidgets(2));
    expect(m.envios.selo.value, isFalse);
    expect(m.rotulo('Pausar tudo'), findsNothing);
    // A pasta mostra a conta de verdade e, depois de vista, volta ao normal.
    expect(find.text('13 itens'), findsOneWidget);
    expect(m.envios.daPasta('Viagens'), (8, 8));
    await m.assenta(7000);
    expect(m.envios.daPasta('Viagens'), isNull);
    expect(find.text('13 itens'), findsOneWidget);
    await m.nucleo.transferencias.envia('/pc/Boleto.pdf', pasta: 'Documentos');
    await m.assenta();
    expect(find.text('/ 1'), findsOneWidget);
    expect(find.text('0 de 1'), findsOneWidget);
    s.dispose();
  });

  testWidgets('falha não trava a fila e continua com um toque', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    m.nucleo.semeiaTransferencias([
      const Transferencia(
        id: 'x', sentido: SentidoTransferencia.envio, nome: 'a.pdf', item: 'Documentos/Currículo.pdf', //
        feito: 0, total: 10, estado: EstadoTransferencia.falhou,
      ),
    ]);
    await m.envios.rele();
    await m.toca('Envios');
    await m.assenta();
    expect(find.text('Falhou'), findsNWidgets(2));
    expect(m.envios.selo.value, isFalse);
    await m.toca('Continuar tudo');
    await m.assenta();
    expect(m.envios.todos.single.estado, EstadoTransferencia.naFila);
    s.dispose();
  });

  testWidgets('painel fechado: envio andando não pede quadro nenhum', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.semeiaEnvios();
    await m.assenta();
    expect(t.binding.hasScheduledFrame, isFalse);
    for (var k = 0; k < 200; k++) {
      m.nucleo.anda('e4', .52 + k * .002, porSegundo: 38 * mb);
      await t.idle();
    }
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('painel aberto: refaz no máximo quatro vezes por segundo e dorme parado', (t) async {
    final m = Mesa(t);
    await m.abre();
    await m.semeiaEnvios();
    await m.toca(RegExp('^Envios'));
    await m.assenta();
    var avisos = 0, estrutura = 0;
    m.envios.todos.elementAt(4).addListener(() => avisos++);
    m.envios.addListener(() => estrutura++);
    for (var k = 0; k < 100; k++) {
      m.nucleo.anda('e4', .52 + k * .002, porSegundo: 38 * mb);
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(avisos, lessThanOrEqualTo(9));
    expect(avisos, greaterThanOrEqualTo(6));
    expect(estrutura, 0);
    await m.assenta();
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('quinhentos na fila: só monta o que se vê', (t) async {
    final m = Mesa(t);
    await m.abre();
    m.nucleo.semeiaTransferencias([
      for (var i = 0; i < 499; i++)
        Transferencia(
          id: 'q$i', sentido: SentidoTransferencia.envio, nome: 'foto $i.jpg', item: 'nada$i', //
          feito: 0, total: 1000, estado: EstadoTransferencia.naFila,
        ),
    ]);
    await m.envios.rele();
    await m.toca(RegExp('^Envios'));
    await m.assenta();
    expect(find.text('/ 499'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^foto \d+\.jpg$')).evaluate().length, lessThan(30));
    expect(t.takeException(), isNull);
  });

  testWidgets('fotos de Envios', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre(densidade: 2);
    await m.semeiaEnvios();
    await m.toca('Envios');
    await m.assenta();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await m.assenta();
    await m.foto('Envios');
    for (var i = 3; i < 10; i++) {
      m.nucleo.anda('e$i', 1);
    }
    await m.assenta();
    await m.foto('EnviosPronto');
    await m.assenta(6000);
    s.dispose();
  });
}
