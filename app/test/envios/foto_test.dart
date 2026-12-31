import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/conexao.dart';
import 'package:meu_drive/envios/so_no_servidor.dart';
import 'package:meu_drive/secoes/arquivos/visualizador.dart';

import 'apoio.dart';

final _foto = ItemArquivo(
  fonte: 'servidor', id: 'aviao', pai: 'Viagens', nome: 'Janela do avião.jpg', tipo: TipoItem.imagem, //
  tamanho: 5100000, mudadoEm: hoje, estado: EstadoLocal.soNaNuvem, largura: 4032, altura: 3024,
);

Future<Mesa> comFoto(WidgetTester t, {double densidade = 1, bool rede = false}) async {
  final m = Mesa(t);
  m.nucleo.semeia([_foto]);
  m.nucleo.miniaturasPorId['aviao'] = (await t.runAsync(() => fotoDeTeste(4, w: 320, h: 240)))!;
  await m.abre(densidade: densidade);
  if (!rede) await m.nucleo.sincronia.ligaRede(false);
  await m.assenta();
  return m;
}

EstadoTransferencia? _estado(Mesa m, List<Transferencia> l) => l.where((x) => x.item == 'aviao').firstOrNull?.estado;

void main() {
  setUpAll(carregaFonte);

  testWidgets('sem conexão: pede, desiste, pede de novo e abre quando chega', (t) async {
    final s = t.ensureSemantics();
    final m = await comFoto(t);
    await m.secao.abre(_foto);
    await m.assenta();
    expect(find.byType(SoNoServidor), findsOneWidget);
    expect(find.text('Só no servidor'), findsOneWidget);
    expect(find.text('Viagens'), findsWidgets);
    await m.toca('Baixar 5,1 MB');
    await m.assenta();
    expect(find.text('Na fila'), findsOneWidget);
    expect(_estado(m, await m.nucleo.transferencias.lista()), EstadoTransferencia.esperandoRede);
    await m.toca('Na fila. Tirar da fila');
    await m.assenta();
    expect(find.text('Baixar'), findsOneWidget);
    expect(_estado(m, await m.nucleo.transferencias.lista()), isNull);

    // Fechar não tira da fila; ao abrir de novo, ela está lá.
    await m.toca('Baixar 5,1 MB');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await m.assenta();
    expect(find.byType(SoNoServidor), findsNothing);
    await m.secao.abre(_foto);
    await m.assenta();
    expect(find.text('Na fila'), findsOneWidget);

    await m.nucleo.sincronia.ligaRede(true);
    m.nucleo.anda('recebimento-aviao', .4);
    await m.assenta();
    expect(find.text('Baixando'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    m.nucleo.anda('recebimento-aviao', 1);
    await m.assenta();
    expect(find.byType(SoNoServidor), findsNothing);
    expect(find.byType(Visualizador), findsOneWidget);
    s.dispose();
  });

  testWidgets('com conexão abre direto no visualizador', (t) async {
    final m = await comFoto(t, rede: true);
    await m.secao.abre(_foto);
    await m.assenta();
    expect(find.byType(Visualizador), findsOneWidget);
    expect(find.byType(SoNoServidor), findsNothing);
  });

  testWidgets('foto de só no servidor', (t) async {
    final m = await comFoto(t, densidade: 2);
    await m.secao.abre(_foto);
    await m.assenta();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await m.assenta();
    await m.foto('SemConexaoFoto');
    final s = t.ensureSemantics();
    await m.toca('Baixar 5,1 MB');
    await m.assenta();
    await m.foto('SemConexaoFotoNaFila');
    expect(t.binding.hasScheduledFrame, isFalse);
    s.dispose();
  });
}
