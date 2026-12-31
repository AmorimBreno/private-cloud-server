import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/calendario.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/calendario/cartoes/bilhetes.dart' show avioes;
import 'package:meu_drive/secoes/calendario/datas.dart';
import 'package:meu_drive/secoes/calendario/exemplos.dart';
import 'package:meu_drive/secoes/calendario/secao.dart';
import 'package:meu_drive/secoes/calendario/vista/controle.dart';
import 'package:meu_drive/secoes/entretenimento/exemplos.dart' show gravaExemplos, hojeDosExemplos;

import '../casca/apoio.dart' show JanelaFalsa, carregaFonte, servidorExemplo;

export 'package:meu_drive/dados/calendario.dart';
export 'package:meu_drive/secoes/calendario/datas.dart';
export 'package:meu_drive/secoes/calendario/vista/controle.dart';

final _quadro = GlobalKey();
final double densidade = double.parse(Platform.environment['DENSIDADE'] ?? '1');

/// O calendário dentro da casca do app, com os exemplos do design.
class Palco {
  Palco(this.t);
  final WidgetTester t;
  final nucleo = NucleoFalso();
  late final SecaoCalendario secao;
  late final LojaEntretenimento obras;
  final paginas = <String>[], abertas = <String>[], links = <String>[];

  ControleCalendario get c => secao.c;
  LojaCalendario get loja => secao.loja;

  Future<void> monta({
    Size tela = const Size(1280, 880),
    bool calmo = false,
    bool exemplos = true,
    bool ligada = true,
    Future<void> Function(NucleoFalso)? mais,
  }) async {
    Agora.diaFixo = diaDosExemplos;
    Agora.minutoFixo = minutoDosExemplos;
    avioes = {
      false: FileImage(File('lib/secoes/calendario/arte/aviao_ida.webp')),
      true: FileImage(File('lib/secoes/calendario/arte/aviao_volta.webp')),
    };
    await t.runAsync(carregaFonte);
    t.view
      ..physicalSize = tela * densidade
      ..devicePixelRatio = densidade;
    addTearDown(t.view.reset);
    if (exemplos) {
      await gravaExemplos(nucleo);
      await gravaExemplosDaAgenda(nucleo);
    }
    await mais?.call(nucleo);
    obras = LojaEntretenimento(nucleo, agora: () => hojeDosExemplos);
    await obras.carrega();
    secao = SecaoCalendario(
      nucleo,
      obras: obras,
      aoAbrirPagina: ligada ? paginas.add : null,
      aoAbrirObra: ligada ? abertas.add : null,
      aoAbrirLink: ligada ? links.add : null,
    );
    await secao.loja.carrega();
    final controle = ControleCasca(secoes: [secao], servidor: ValueNotifier(servidorExemplo));
    await t.pumpWidget(
      WidgetsApp(
        color: Cores.fundo,
        debugShowCheckedModeBanner: false,
        textStyle: figtree(14),
        builder: (c, _) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
          child: RepaintBoundary(
            key: _quadro,
            child: Overlay.wrap(child: Casca(controle: controle, janela: JanelaFalsa())),
          ),
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await passa(600);
  }

  Future<void> passa([double ms = 700]) async {
    for (var x = 0.0; x < ms; x += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> toca(Finder f, {double espera = 700}) async {
    await t.tap(f.first, kind: PointerDeviceKind.mouse);
    await passa(espera);
  }

  Future<void> tecla(LogicalKeyboardKey k, {double espera = 700}) async {
    await t.sendKeyEvent(k);
    await passa(espera);
  }

  /// Arrasta com o mouse em passos, como a mão faz.
  Future<void> arrasta(Offset de, Offset para, {Future<void> Function()? antesDeSoltar}) async {
    final g = await t.startGesture(de, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 8; i++) {
      await g.moveTo(Offset.lerp(de, para, i / 8)!);
      await t.pump(const Duration(milliseconds: 16));
    }
    await antesDeSoltar?.call();
    await g.up();
    await passa();
  }

  Future<void> foto(String nome) async {
    final pasta = Platform.environment['SAIDA_FOTOS'];
    if (pasta == null) return;
    await t.runAsync(() async {
      final b = _quadro.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final im = await b.toImage(pixelRatio: densidade);
      final d = await im.toByteData(format: ui.ImageByteFormat.png);
      File('$pasta/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
      im.dispose();
    });
  }
}

/// Um botão, linha ou cartão pelo nome que o leitor de tela diz.
Finder rotulo(Pattern p) => find.byWidgetPredicate(
  (w) => w is Clicavel && (p is String ? w.rotulo == p : p.allMatches(w.rotulo).isNotEmpty),
);
