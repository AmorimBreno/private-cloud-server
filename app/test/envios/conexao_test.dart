import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/dados/conexao.dart';
import 'package:meu_drive/envios/marca_item.dart';
import 'package:meu_drive/envios/sem_conexao.dart';
import 'package:meu_drive/secoes/arquivos/exemplos.dart';

import 'apoio.dart';

const _acoes = [
  (AcaoPendente.envia, 'Fuji no lago.jpg', 'Viagens'),
  (AcaoPendente.grava, 'Relatório TCC.docx', 'Faculdade'),
  (AcaoPendente.cria, 'Recibos', 'Documentos'),
  (AcaoPendente.move, 'Night Run.jpg', 'Imagens'),
  (AcaoPendente.apaga, 'Prints antigos', 'Lixeira'),
];

ItemArquivo com(ItemArquivo i, EstadoLocal e, {bool pendente = false}) => ItemArquivo(
  fonte: i.fonte,
  id: i.id,
  pai: i.pai,
  nome: i.nome,
  tipo: i.tipo,
  tamanho: i.tamanho,
  mudadoEm: i.mudadoEm,
  largura: i.largura,
  altura: i.altura,
  estado: e,
  pendente: pendente,
);

/// As cinco mudanças do design e o que está fora deste aparelho.
Future<void> cai(Mesa m, {bool marca = false}) async {
  final n = m.nucleo;
  for (final i in exemplos(hoje)) {
    if (i.ehPasta) continue;
    final fora = i.id.startsWith(RegExp('Projetos|Música|Código')) || i.nome == 'Demo do app.mp4';
    n.semeia([com(i, fora ? EstadoLocal.soNaNuvem : EstadoLocal.noCache, pendente: marca && i.nome == 'Relatório TCC.docx')]);
  }
  n.semeia([
    ItemArquivo(
      fonte: 'servidor', id: 'grande', pai: 'Viagens/Japão', nome: 'Filme.mkv', tipo: TipoItem.video, //
      tamanho: (18.2 * (1 << 30)).round(), mudadoEm: hoje, estado: EstadoLocal.noCache,
    ),
  ]);
  await n.cache.defineLimite(arquivos: 40 << 30);
  n.sincronia
    ..passoAPasso = true
    ..quando = DateTime(2026, 12, 14, 14, 2)
    ..guardadas.addAll([
      for (final (i, (a, nome, onde)) in _acoes.indexed)
        MudancaPendente(id: 'g$i', descricao: nome, em: hoje, tentativas: 0, acao: a, nome: nome, onde: onde),
    ]);
  n.arquivos.avisa('Downloads');
  await n.sincronia.ligaRede(false);
  await m.assenta();
}

void main() {
  setUpAll(carregaFonte);

  testWidgets('cai, guarda, volta e manda em ordem', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    expect(m.rotulo(RegExp('conectado, 246 de 512')), findsOneWidget);
    await cai(m);
    expect(find.text('Sem conexão'), findsOneWidget);
    expect(find.text('mudanças guardadas'), findsOneWidget);
    await m.toca(RegExp('Sem conexão, 5 mudanças guardadas'));
    await m.assenta();
    expect(find.text('desde 14:02'), findsOneWidget);
    expect(find.text('/ 40 GB'), findsOneWidget);
    expect(find.text('Prints antigos'), findsOneWidget);
    expect(m.rotulo(RegExp('esperando conexão')), findsNWidgets(5));

    // Sem rede, tentar de novo pede ao núcleo e nada mais muda.
    await m.toca('Tentar de novo');
    await m.assenta();
    expect(m.nucleo.sincronia.tentativas, 1);
    expect(find.text('Sem conexão'), findsNWidgets(2));

    await m.nucleo.sincronia.ligaRede(true);
    m.nucleo.sincronia
      ..sai()
      ..sai();
    for (var k = 0; k < 30; k++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Sincronizando'), findsNWidgets(2));
    expect(m.rotulo('Fuji no lago.jpg, Viagens, enviada'), findsOneWidget);
    expect(m.rotulo('Recibos, Documentos, enviando'), findsOneWidget);
    expect(m.rotulo('Prints antigos, Lixeira, esperando conexão'), findsOneWidget);
    expect(m.conexao.faltam, 3);

    for (var k = 0; k < 3; k++) {
      m.nucleo.sincronia.sai();
    }
    await m.assenta(3000);
    expect(find.text('Conectado'), findsOneWidget);
    expect(m.rotulo(RegExp('enviada')), findsNWidgets(5));
    expect(m.rotulo(RegExp('conectado, 246 de 512')), findsOneWidget);
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    // Fechado, o cartão volta a abrir o painel de sempre.
    await t.tapAt(const Offset(1200, 400));
    await m.assenta();
    await m.toca(RegExp('conectado, 246 de 512'));
    await m.assenta();
    expect(find.text('ARMAZENAMENTO'), findsOneWidget);
    expect(find.byType(PainelSemConexao), findsNothing);
    s.dispose();
  });

  testWidgets('sem conta não é sem conexão; sem mudanças diz desde quando', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.nucleo.conta.sai();
    await m.abre();
    await m.nucleo.sincronia.ligaRede(false);
    await m.assenta();
    expect(m.conexao.rede, Rede.ligada);
    expect(find.text('Sem conexão'), findsNothing);
    await m.nucleo.conta.entra(servidor: 'http://x', usuario: 'a', senha: 'b', aparelho: 'c').then<void>((_) {}, onError: (_) {});
    s.dispose();
  });

  testWidgets('nada guardado: painel estreito e cartão com a hora', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    m.nucleo.sincronia.quando = DateTime(2026, 12, 14, 14, 2);
    await m.nucleo.sincronia.ligaRede(false);
    await m.assenta();
    expect(find.text('desde 14:02'), findsOneWidget);
    await m.toca(RegExp('Sem conexão desde'));
    await m.assenta();
    expect(t.getSize(find.byType(PainelSemConexao)).width, 218);
    // só gira para quem pediu, e para sozinho
    expect(m.conexao.trabalhando, isFalse);
    expect(t.binding.hasScheduledFrame, isFalse);
    unawaited(m.conexao.tenta());
    expect(m.conexao.trabalhando, isTrue);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(seconds: 1));
    expect(m.conexao.trabalhando, isFalse);
    await m.nucleo.sincronia.ligaRede(true);
    await m.assenta();
    expect(m.conexao.rede, Rede.ligada);
    s.dispose();
  });

  testWidgets('Arquivos marca o que está fora e o que espera, só sem rede', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    expect(m.rotulo(RegExp('só no servidor|esperando conexão')), findsNothing);
    await cai(m);
    expect(m.rotulo(RegExp('Projetos, 5 itens, só no servidor')), findsWidgets);
    expect(m.rotulo(RegExp('Documentos, 5 itens, só')), findsNothing);
    expect(m.rotulo(RegExp('Demo do app.mp4, só no servidor')), findsWidgets);
    await m.nucleo.arquivos.renomeia('servidor', 'Documentos', 'Papéis');
    await m.assenta();
    expect(m.rotulo(RegExp('Papéis, 5 itens, esperando conexão')), findsWidgets);
    m.casca.vai(const [Passo('Downloads', 'Downloads')]);
    await m.assenta();
    expect(find.byType(MarcaItem), findsOneWidget);
    await m.foto('SemConexaoPasta');
    m.nucleo.sincronia.passoAPasso = false;
    await m.nucleo.sincronia.ligaRede(true);
    await m.assenta(6000);
    expect(m.rotulo(RegExp('só no servidor|esperando conexão')), findsNothing);
    s.dispose();
  });

  testWidgets('fotos de sem conexão', (t) async {
    final m = Mesa(t);
    await m.abre(densidade: 2);
    await cai(m, marca: true);
    await m.foto('SemConexaoCartao');
    m.nucleo.semeia([com((await m.nucleo.arquivos.item('servidor', 'Faculdade/Relatório TCC.docx')), EstadoLocal.noCache)]);
    m.nucleo.arquivos.avisa('Faculdade');
    await m.nucleo.sincronia.ligaRede(false);
    await m.assenta();
    final s = t.ensureSemantics();
    await m.toca(RegExp('Sem conexão, 5'));
    await m.assenta();
    await m.foto('SemConexao');
    await m.nucleo.sincronia.ligaRede(true);
    m.nucleo.sincronia
      ..sai()
      ..sai();
    await m.assenta(1800);
    await m.foto('SemConexaoVoltando');
    m.nucleo.sincronia.passoAPasso = false;
    await m.nucleo.sincronia.tenta();
    await m.assenta(4000);
    s.dispose();
  });
}
