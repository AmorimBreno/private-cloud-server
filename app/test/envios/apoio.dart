import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/comum/icones_pe.dart';
import 'package:meu_drive/dados/arquivos.dart';
import 'package:meu_drive/dados/conexao.dart';
import 'package:meu_drive/dados/conflitos.dart';
import 'package:meu_drive/dados/envios.dart';
import 'package:meu_drive/envios/aviso.dart';
import 'package:meu_drive/envios/painel_envios.dart';
import 'package:meu_drive/envios/sem_conexao.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/arquivos/exemplos.dart';
import 'package:meu_drive/secoes/arquivos/quadro.dart';
import 'package:meu_drive/secoes/arquivos/secao.dart';

import '../casca/apoio.dart' show JanelaFalsa, SecaoFalsa, servidorExemplo;

export '../casca/apoio.dart' show carregaFonte;

final hoje = DateTime(2026, 12, 14, 15, 30);
const mb = 1000000;

/// Os dez envios do design: nome, MB, pasta e quanto já subiu.
const enviosDoDesign = [
  ('Fuji no lago.jpg', 4.8, 'Viagens', 1.0),
  ('Monte Fuji.jpg', 5.6, 'Viagens', 1.0),
  ('Nuvens.png', 3.8, 'Viagens', 1.0),
  ('Janela do avião.jpg', 5.1, 'Viagens', .9),
  ('Demo do app.mp4', 148.0, 'Projetos', .52),
  ('Skyline R34.jpg', 4.1, 'Viagens', .36),
  ('RX-7 amarelo.jpg', 3.2, 'Viagens', .0),
  ('370Z no outono.jpg', 1.8, 'Viagens', .0),
  ('RX-7 laranja.jpg', 6.2, 'Viagens', .0),
  ('Relatório TCC.docx', 2.6, 'Faculdade', .0),
];

/// O app em volta de Arquivos, com o que as telas de rede precisam.
class Mesa {
  Mesa(this.t, {NucleoFalso? nucleo}) : nucleo = nucleo ?? NucleoFalso();
  final WidgetTester t;
  final NucleoFalso nucleo;
  late final loja = LojaArquivos(nucleo, agora: () => hoje);
  late final envios = LojaEnvios(nucleo);
  late final conexao = LojaConexao(nucleo, agora: () => hoje);
  late final secao = SecaoArquivos(loja, envios: envios, conexao: conexao, conflitos: conflitos);
  late final conflitos = LojaConflitos(nucleo, agora: () => hoje);
  final servidor = ValueNotifier(servidorExemplo);
  late final notas = SecaoFalsa('anotacoes', 'Anotações', Icones.nota);
  late final casca = ControleCasca(
    secoes: [
      secao,
      notas,
      SecaoFalsa('entretenimento', 'Entretenimento', Icones.serie),
      SecaoFalsa('calendario', 'Calendário', Icones.evento),
    ],
    servidor: servidor,
    aviso: AcessoAviso(
      aviso: AvisoDaConexao(conexao, conflitos),
      rotulo: 'Conexão',
      largura: PainelSemConexao.largura,
      painel: (_) => PainelSemConexao(loja: conexao, servidor: servidor),
    ),
    envios: AcessoPainel(
      rotulo: 'Envios',
      icone: IconesPe.envios,
      largura: PainelEnvios.largura,
      painel: (_) => PainelEnvios(loja: envios),
      selo: envios.selo,
    ),
    extras: [
      SecaoFalsa('lixeira', 'Lixeira', IconesPe.lixeira),
      SecaoFalsa('ajustes', 'Ajustes', IconesPe.ajustes),
    ],
  );
  final chave = GlobalKey();

  Future<void> abre({double densidade = 1, bool calmo = false}) async {
    t.view
      ..physicalSize = const Size(1280, 880) * densidade
      ..devicePixelRatio = densidade;
    addTearDown(t.view.reset);
    final itens = exemplos(hoje);
    nucleo.semeia(itens);
    await usaExemplos(loja, itens);
    secao.liga(casca);
    await t.pumpWidget(
      RepaintBoundary(
        key: chave,
        child: WidgetsApp(
          color: const Color(0xffe8e9ed),
          debugShowCheckedModeBanner: false,
          textStyle: figtree(14),
          builder: (c, _) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
            child: ScrollConfiguration(
              behavior: const RolagemDoDesign(),
              child: Casca(controle: casca, janela: JanelaFalsa()),
            ),
          ),
        ),
      ),
    );
    await assenta();
  }

  /// Os envios do design já em curso.
  Future<void> semeiaEnvios({bool prontos = false}) async {
    final fotos = await t.runAsync(_fotos);
    for (final (i, (nome, tam, pasta, _)) in enviosDoDesign.indexed) {
      final doc = nome.endsWith('docx');
      nucleo.semeia([
        ItemArquivo(
          fonte: 'servidor',
          id: 'n$i',
          pai: pasta,
          nome: nome,
          tipo: doc
              ? TipoItem.texto
              : nome.endsWith('mp4')
              ? TipoItem.video
              : TipoItem.imagem,
          tamanho: (tam * mb).round(),
          mudadoEm: hoje,
          estado: EstadoLocal.esperandoEnvio,
          pendente: true,
        ),
      ]);
      if (!doc) nucleo.miniaturasPorId['n$i'] = fotos![i];
    }
    nucleo.semeiaTransferencias([
      for (final (i, (nome, tam, _, _)) in enviosDoDesign.indexed)
        Transferencia(
          id: 'e$i',
          sentido: SentidoTransferencia.envio,
          nome: nome,
          item: 'n$i',
          feito: 0,
          total: (tam * mb).round(),
          estado: EstadoTransferencia.naFila,
        ),
    ]);
    await envios.rele();
    for (final (i, (_, _, _, p)) in enviosDoDesign.indexed) {
      if (prontos || p > 0) nucleo.anda('e$i', prontos ? 1 : p, porSegundo: 12700000);
    }
    await t.pump();
  }

  Future<void> assenta([int ms = 1400]) async {
    for (var k = 0; k < ms; k += 50) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Finder rotulo(Pattern r) => find.bySemanticsLabel(r);
  Future<void> toca(Pattern r) async {
    await t.tap(rotulo(r).last, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 40));
  }

  QuadroArquivos get quadro => secao.quadroDe(casca.aba);

  /// Com SAIDA definida, grava a tela para comparar com a foto aprovada.
  Future<void> foto(String nome) async {
    final saida = Platform.environment['SAIDA'];
    expect(t.takeException(), isNull);
    if (saida == null) return;
    // Nos testes as sombras saem duras; na foto, como no app.
    debugDisableShadows = false;
    void repinta(RenderObject o) {
      o.markNeedsPaint();
      o.visitChildren(repinta);
    }

    repinta(chave.currentContext!.findRenderObject()!);
    await t.pump();
    debugDisableShadows = true;
    await t.runAsync(() async {
      final r = chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await r.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$saida/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  /// Miniaturas pequenas de verdade: céu, sol e serra.
  static Future<List<Miniatura>> _fotos() async => [
    for (var i = 0; i < 10; i++) await fotoDeTeste(i),
  ];
}

Future<Miniatura> fotoDeTeste(int i, {double w = 160, double h = 160}) async {
  final g = ui.PictureRecorder(), c = Canvas(g);
  final cor = HSVColor.fromAHSV(1, (i * 47) % 360, .6, .8).toColor();
  final area = Rect.fromLTWH(0, 0, w, h);
  c
    ..drawRect(area, Paint()..color = cor)
    ..drawRect(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0x99000000)],
        ).createShader(area),
    )
    ..drawCircle(Offset(w * .8, h * .3), h * .1, Paint()..color = const Color(0xaaffffff))
    ..drawPath(
      Path()..addPolygon([
        Offset(0, h * .8),
        Offset(w * .3, h * .55),
        Offset(w * .5, h * .75),
        Offset(w * .8, h * .5),
        Offset(w, h * .7),
        Offset(w, h),
        Offset(0, h),
      ], true),
      Paint()..color = const Color(0x55000000),
    );
  final im = await g.endRecording().toImage(w.round(), h.round());
  final d = await im.toByteData(format: ui.ImageByteFormat.png);
  return Miniatura(bytes: d!.buffer.asUint8List(), largura: w.round(), altura: h.round());
}
