import 'dart:io';
import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/entretenimento/exemplos.dart';

final _quadro = GlobalKey();

/// Pasta das fotos: só escreve quando pedida, para comparar com o design.
final String? saidaDeFotos = Platform.environment['SAIDA_FOTOS'];
final double densidade = double.parse(Platform.environment['DENSIDADE'] ?? '1');

Future<void> carregaFonte() async {
  final b = await File('fontes/Figtree.ttf').readAsBytes();
  await (FontLoader('Figtree')..addFont(SynchronousFuture(ByteData.sublistView(b)))).load();
}

Future<LojaEntretenimento> lojaDeExemplo({NucleoFalso? nucleo, bool catalogo = true}) async {
  final n = nucleo ?? NucleoFalso();
  await gravaExemplos(n);
  final l = LojaEntretenimento(
    n,
    agora: () => hojeDosExemplos,
    catalogo: catalogo ? const CatalogoDeExemplo(demora: false) : null,
  );
  await l.carrega();
  return l;
}

/// Monta [filho] no lugar do painel (à direita da barra de 232 px).
Future<void> monta(
  WidgetTester t,
  Widget filho, {
  Size tela = const Size(1280, 880),
  bool calmo = false,
  bool painel = true,
}) async {
  t.view
    ..physicalSize = tela * densidade
    ..devicePixelRatio = densidade;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    WidgetsApp(
      color: Cores.fundo,
      debugShowCheckedModeBanner: false,
      textStyle: figtree(14),
      builder: (c, _) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
        child: RepaintBoundary(
          key: _quadro,
          child: Overlay.wrap(
            child: ColoredBox(
              color: Cores.fundo,
              child: !painel
                  ? filho
                  : Padding(
                      padding: const EdgeInsets.only(left: 232, top: 56),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.only(topLeft: Radius.circular(28)),
                        child: ColoredBox(color: Cores.painel, child: filho),
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

/// Passa [ms] em quadros de 16 ms.
Future<void> passa(WidgetTester t, double ms) async {
  for (var x = 0.0; x < ms; x += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> foto(WidgetTester t, String nome) async {
  final pasta = saidaDeFotos;
  if (pasta == null) return;
  await t.runAsync(() async {
    final b = _quadro.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final im = await b.toImage(pixelRatio: densidade);
    final d = await im.toByteData(format: ui.ImageByteFormat.png);
    File('$pasta/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
    im.dispose();
  });
}
