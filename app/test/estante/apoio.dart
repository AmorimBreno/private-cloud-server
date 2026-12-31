import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/enfeite_contrato.dart';
import 'package:meu_drive/cena/enfeites/loja.dart';
import 'package:meu_drive/comum/cores.dart';
import 'package:meu_drive/comum/tipo.dart';
import 'package:meu_drive/secoes/entretenimento/estante/vista_estante.dart';

Map<String, dynamic> json(String caminho) =>
    jsonDecode(File(caminho).readAsStringSync()) as Map<String, dynamic>;

/// As obras de exemplo do design.
List<Obra> obrasDeExemplo() => [
  for (final o in json('dados/estante.json')['obras'] as List)
    Obra.json(o as Map<String, dynamic>),
];

/// A arrumação de exemplo do design.
const Arrumacao arrumacaoDeExemplo = {
  Secao.andamento: [
    '@luminaria', 'noites*', 'dracula*', '>@xicara', 'leguas*', '@relogio', //
    'relojoeiro*', '/', 'berserk*', '>@retrato', 'lamina*', '@gato', 'cozinha*',
  ],
  Secao.fila: [
    'ilha bras orgulho moby*', 'tempo>', '@planta', 'trem>', //
    'alice gatos*', 'iracema maquina nuvens',
  ],
  Secao.fim: [
    'robo', '@estatua', 'quixote casmurro*', 'metamorfose cortico', //
    'sherlock>', '@moedas', 'guerra>', 'cartas alienista', '/',
    'bichos>', 'frank* corvo', '@globo', 'miseraveis>', '@baleia', 'cristo*',
  ],
};

/// O dia dos dados de exemplo.
final DateTime hojeDoExemplo = DateTime(2026, 7, 28);

final GlobalKey quadroDaFoto = GlobalKey();

/// Monta a estante com as obras de exemplo e espera o shader chegar.
Future<VistaMontada> montaVista(
  WidgetTester t, {
  Size tela = const Size(1280, 880),
  List<Obra>? obras,
  Arrumacao arrumacao = arrumacaoDeExemplo,
  bool calmo = false,
  LojaDeEnfeites? enfeites = const LojaDosEnfeites(),
  Widget? busca,
}) async {
  t.view
    ..physicalSize = tela
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.runAsync(() async {
    final b = await File('fontes/Figtree.ttf').readAsBytes();
    await (FontLoader(
      'Figtree',
    )..addFont(SynchronousFuture(ByteData.sublistView(b)))).load();
  });
  final v = VistaMontada(obras ?? obrasDeExemplo());
  await t.pumpWidget(
    WidgetsApp(
      color: Cores.fundo,
      debugShowCheckedModeBanner: false,
      textStyle: figtree(14),
      builder: (c, _) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
        child: RepaintBoundary(
          key: quadroDaFoto,
          child: Overlay.wrap(
            child: ColoredBox(
              color: Cores.fundo,
              child: ValueListenableBuilder(
                valueListenable: v.ligada,
                builder: (_, liga, filho) =>
                    TickerMode(enabled: liga, child: filho!),
                child: ValueListenableBuilder(
                  valueListenable: v.obras,
                  builder: (_, obras, _) => VistaEstante(
                    obras: obras,
                    arrumacao: arrumacao,
                    enfeites: enfeites,
                    controle: v.controle,
                    busca: busca,
                    hoje: () => hojeDoExemplo,
                    aoGuardar: (m) => v.guardada = m,
                    aoAbrir: (o, vol, r) => v.abertas.add((o.id, vol, r)),
                    aoMudar: (a, d) {
                      v.mudancas.add((a, d));
                      v.obras.value = [
                        for (final o in v.obras.value) o.id == d.id ? d : o,
                      ];
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  for (var k = 0; k < 160; k++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump(const Duration(milliseconds: 1));
    if (find.byType(RepaintBoundary).evaluate().length > 1 &&
        v.controle.memoria != null) {
      break;
    }
  }
  return v;
}

class VistaMontada {
  VistaMontada(List<Obra> o) : obras = ValueNotifier(o);
  final ValueNotifier<List<Obra>> obras;
  final ValueNotifier<bool> ligada = ValueNotifier(true);
  final ControleEstante controle = ControleEstante();
  final List<(String, int, Rect)> abertas = [];
  final List<(Obra, Obra)> mudancas = [];
  MemoriaEstante? guardada;

  Obra obra(String id) => obras.value.firstWhere((o) => o.id == id);
}

/// Avança [ms] em quadros de 16 ms.
Future<void> corre(WidgetTester t, int ms) async {
  for (var k = 0; k < ms; k += 16) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Quantos quadros até a cena parar de pedir outro; -1 se não para.
Future<int> quadrosAteParar(WidgetTester t, {int limite = 1200}) async {
  for (var k = 0; k < limite; k++) {
    if (!t.binding.hasScheduledFrame) return k;
    await t.pump(const Duration(milliseconds: 16));
  }
  return -1;
}

/// Fotos de conferência: só quando pedidas em SAIDA_FOTOS.
Future<void> foto(WidgetTester t, String nome) async {
  final saida = Platform.environment['SAIDA_FOTOS'];
  if (saida == null) return;
  await t.runAsync(() async {
    final r =
        quadroDaFoto.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final i = await r.toImage();
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    File('$saida/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
    i.dispose();
  });
}
