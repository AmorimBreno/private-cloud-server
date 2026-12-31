import 'package:flutter/rendering.dart' show BackdropFilterLayer;
import 'package:flutter/services.dart';

import 'apoio.dart';

const _gb = 1 << 30;

void main() {
  setUpAll(carregaFonte);

  testWidgets('Geral: cada opção muda o ajuste', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta();
    await p.foto('Ajustes');
    await t.tap(p.rotulo('Calendário').last);
    await t.pumpAndSettle();
    expect(p.ajustes.telaInicial, 'calendario');
    await p.toca('Abrir com o Windows');
    expect(p.abertura.ligada, isFalse);
    expect(p.ligado('Abrir com o Windows'), isFalse);
    // o sistema recusou: o interruptor mostra como ficou de verdade
    p.abertura.recusa = true;
    await p.toca('Abrir com o Windows');
    expect(p.ligado('Abrir com o Windows'), isFalse);
    await p.toca('Continuar enviando com a janela fechada');
    expect(p.ajustes.continuaEnviando, isFalse);
    await p.toca('Efeitos leves');
    expect(p.ajustes.leves, isTrue);
    await p.foto('AjustesLeves');
    s.dispose();
  });

  testWidgets('Efeitos leves tiram o desfoque do vidro e voltam', (t) async {
    final a = Ajustes();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListenableBuilder(
          listenable: a,
          builder: (_, f) => Efeitos(leves: a.leves, child: f!),
          child: const Center(child: Vidro(child: SizedBox(width: 100, height: 100))),
        ),
      ),
    );
    bool desfoca() => t.layers.whereType<BackdropFilterLayer>().isNotEmpty;
    expect(desfoca(), isTrue);
    a.leves = true;
    await t.pump();
    expect(desfoca(), isFalse);
    a.leves = false;
    await t.pump();
    expect(desfoca(), isTrue);
  });

  testWidgets('Neste PC: limpar, limite e pastas sempre aqui', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta(Subtela.nestePc);
    await p.toca('Documentos');
    expect((await p.nucleo.cache.fixados()).map((i) => i.nome), ['Faculdade', 'Viagens']);
    expect(find.text('18,4'), findsOneWidget);
    expect(find.text('11,2 GB'), findsOneWidget);
    expect(p.ligado('Documentos'), isFalse);
    await p.foto('AjustesNestePC');

    await p.toca('Limpar');
    expect((await p.nucleo.cache.uso()).arquivos, 0);
    expect(find.text('7,2'), findsOneWidget);

    final regua = p.rotulo('Limite em GB');
    await t.drag(regua, const Offset(900, 0));
    await t.pumpAndSettle();
    expect((await p.nucleo.cache.uso()).limite, 100 * _gb);
    await t.tapAt(t.getRect(regua).centerLeft + const Offset(2, 0));
    await t.pumpAndSettle();
    expect((await p.nucleo.cache.uso()).limite, 10 * _gb);
    // religar uma pasta desligada na mesma visita
    await p.toca('Documentos');
    expect((await p.nucleo.cache.fixados()).length, 3);
    s.dispose();
  });

  testWidgets('Neste PC: o limite anda pelo teclado', (t) async {
    final p = Palco(t);
    await p.monta(Subtela.nestePc);
    final foco = Focus.of(t.element(find.descendant(of: find.bySemanticsLabel('Limite em GB'), matching: find.byType(MouseRegion)).first));
    foco.requestFocus();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect((await p.nucleo.cache.uso()).limite, 41 * _gb);
  });

  testWidgets('Avisos: cada interruptor', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta(Subtela.avisos);
    await p.foto('AjustesAvisos');
    for (final (tipo, nome) in [
      (TipoAviso.eventos, 'Eventos e lembretes'),
      (TipoAviso.lancamentos, 'Lançamentos'),
      (TipoAviso.envios, 'Envios terminados'),
      (TipoAviso.atualizacoes, 'Atualizações'),
    ]) {
      final antes = p.ajustes.avisa(tipo);
      await p.toca(nome);
      expect(p.ajustes.avisa(tipo), !antes, reason: nome);
    }
    await p.toca('Silêncio');
    expect(p.ajustes.silencio, isFalse);
    s.dispose();
  });

  testWidgets('Aparelhos: desconecta só depois de confirmar', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta(Subtela.aparelhos);
    await p.foto('Dispositivos');
    expect(find.text('Há 3 minutos'), findsOneWidget);
    expect(find.text('Há 12 dias'), findsOneWidget);
    await p.toca('Desconectar Galaxy S23');
    expect(find.text('Desconectar Galaxy S23?'), findsOneWidget);
    await p.foto('DispositivosDesconectar');
    await p.toca('Cancelar');
    expect(p.nucleo.aparelhos.semeados, hasLength(3));
    await p.toca('Desconectar Galaxy S23');
    await p.toca('Desconectar');
    expect(p.nucleo.aparelhos.semeados.map((a) => a.nome), ['Galaxy Book3 360', 'PC da faculdade']);
    expect(find.text('Galaxy S23'), findsNothing);
    // este aparelho não se desconecta daqui
    expect(p.rotulo('Desconectar Galaxy Book3 360'), findsNothing);
    s.dispose();
  });

  testWidgets('Aparelhos: sem conexão, diz o que houve', (t) async {
    final p = Palco(t);
    p.nucleo.rede = false;
    await p.monta(Subtela.aparelhos);
    expect(find.textContaining('Sem conexão'), findsOneWidget);
  });

  testWidgets('Atualização: baixa com andamento, cancela, fica pronta e reinicia', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta(Subtela.atualizacao);
    expect(find.text('Versão 1.2'), findsOneWidget);
    expect(find.text('64 MB'), findsOneWidget);
    await p.foto('Atualizacao');
    await p.toca('Baixar');
    p.nucleo.atualizacoes.andamento!.add(.5);
    await t.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('32 de 64 MB'), findsOneWidget);
    await p.foto('AtualizacaoBaixando');
    await p.toca('Cancelar');
    expect(find.text('Baixar'), findsOneWidget);
    await p.toca('Baixar');
    p.nucleo.atualizacoes.andamento!.add(1);
    await t.pumpAndSettle();
    expect(find.text('Pronta para instalar'), findsOneWidget);
    await p.foto('AtualizacaoPronta');

    final ordem = <String>[];
    p.atualizacao.encerra = (depois) async {
      ordem.add('gravou e fechou');
      await depois();
    };
    await p.toca('Reiniciar');
    expect(ordem, ['gravou e fechou']);
    expect(p.instalador.rodados, [('instalador-falso.exe', true)]);
    expect(p.ajustes.instalada!.$1, '1.2');
    s.dispose();
  });

  testWidgets('Atualização: em dia, e sozinho', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    p.ajustes.poeInstalada('1.2', ['Pastas abrem mais rápido']);
    await p.monta(Subtela.atualizacao);
    final nova = p.nucleo.atualizacoes.nova;
    p.nucleo.atualizacoes.nova = null;
    await p.atualizacao.procura();
    await t.pumpAndSettle();
    expect(find.text('Tudo em dia'), findsOneWidget);
    expect(find.text('Pastas abrem mais rápido'), findsOneWidget);
    await p.foto('AtualizacaoEmDia');
    await p.toca('Atualizar sozinho');
    p.nucleo.atualizacoes.nova = nova;
    await p.toca('Procurar de novo');
    expect(p.atualizacao.fase, FaseAtualizacao.baixando);
    s.dispose();
  });

  testWidgets('Servidor: mostra a conta e só pergunta se falta enviar', (t) async {
    final s = t.ensureSemantics();
    final p = Palco(t);
    await p.monta(Subtela.servidor);
    expect(find.text('Notebook de casa'), findsWidgets);
    expect(find.text('246 de 512 GB'), findsOneWidget);
    await p.foto('AjustesServidor');
    p.nucleo.rede = false;
    await p.nucleo.documentos.grava('notas', 'a', {'titulo': 'Nova'});
    await p.toca('Sair deste PC');
    expect(find.text('1 mudança ainda não foi enviada.'), findsOneWidget);
    await p.foto('AjustesServidorSair');
    await p.toca('Cancelar');
    expect(p.nucleo.conta.sessao, isNotNull);
    await p.toca('Sair deste PC');
    await p.toca('Sair');
    expect(p.nucleo.conta.sessao, isNull);
    expect(p.rotulo('Sair deste PC'), findsNothing);
    s.dispose();
  });

  testWidgets('cada aba lembra a sua subtela', (t) async {
    final p = Palco(t);
    await p.monta(Subtela.avisos);
    final c = p.banca.controle, primeira = c.aba;
    c
      ..novaAba()
      ..vaiSecao('ajustes');
    await t.pumpAndSettle();
    expect(p.secao.tela(c.aba), Subtela.geral);
    expect(p.secao.tela(primeira), Subtela.avisos);
  });

  testWidgets('sem reduzir movimento, a troca de tela termina e para', (t) async {
    final p = Palco(t);
    await p.monta(Subtela.geral, false);
    p.secao.mostra(Subtela.aparelhos);
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('na janela menor nada estoura', (t) async {
    final p = Palco(t);
    await p.monta();
    t.view.physicalSize = const Size(1920, 1200);
    for (final x in Subtela.values) {
      p.secao.mostra(x);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: x.nome);
    }
  });
}
