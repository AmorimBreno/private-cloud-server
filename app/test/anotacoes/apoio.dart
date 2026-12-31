import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/anotacoes/exemplos.dart';
import 'package:meu_drive/secoes/anotacoes/pecas.dart';
import 'package:meu_drive/secoes/anotacoes/secao.dart';
import 'package:meu_drive/secoes/calendario/datas.dart';
import 'package:meu_drive/secoes/calendario/exemplos.dart' show diaDosExemplos, minutoDosExemplos;

import '../casca/apoio.dart' show JanelaFalsa, servidorExemplo;

export '../casca/apoio.dart' show carregaFonte;

/// O app de verdade em volta das Anotações, com núcleo falso.
class Mesa {
  Mesa(this.t);
  final WidgetTester t;
  final nucleo = NucleoFalso();
  final links = <String>[];
  late final loja = LojaAnotacoes(nucleo, agora: () => DateTime.parse('$diaDosExemplos 11:20:00'));
  late final secao = SecaoAnotacoes(
    loja,
    apoio: ApoioNotas(
      escolheImagem: () async => 'exemplo:210',
      escolhePdf: () async => (nome: 'Aula 3.pdf', paginas: ['exemplo:20', 'exemplo:90', 'exemplo:300'], proporcoes: [1.4, 1.4, 1.4]),
      abreLink: links.add,
    ),
  );
  late final casca = ControleCasca(secoes: [secao], servidor: ValueNotifier(servidorExemplo));

  Future<void> abre({Size tamanho = const Size(1280, 880), double densidade = 1, bool calmo = false, bool exemplos = true}) async {
    Agora.diaFixo = diaDosExemplos;
    Agora.minutoFixo = minutoDosExemplos;
    t.view
      ..physicalSize = tamanho * densidade
      ..devicePixelRatio = densidade;
    addTearDown(t.view.reset);
    if (exemplos) await gravaExemplos(nucleo);
    secao.liga(casca);
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xffe8e9ed),
        debugShowCheckedModeBanner: false,
        textStyle: figtree(14),
        builder: (c, _) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: calmo),
          child: ScrollConfiguration(
            behavior: const RolagemDoDesign(),
            child: Overlay(initialEntries: [OverlayEntry(builder: (_) => Casca(controle: casca, janela: JanelaFalsa()))]),
          ),
        ),
      ),
    );
    await assenta();
  }

  /// Desmonta no fim: relógios e gravações param aqui, não no meio do teste.
  Future<void> fecha() async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  Future<void> assenta([int ms = 1400]) async {
    for (var k = 0; k < ms; k += 50) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tecla(LogicalKeyboardKey k, {bool ctrl = false, bool shift = false, bool alt = false}) async {
    final m = [if (ctrl) LogicalKeyboardKey.controlLeft, if (shift) LogicalKeyboardKey.shiftLeft, if (alt) LogicalKeyboardKey.altLeft];
    for (final x in m) {
      await t.sendKeyDownEvent(x);
    }
    await t.sendKeyEvent(k);
    for (final x in m.reversed) {
      await t.sendKeyUpEvent(x);
    }
    await t.pump(const Duration(milliseconds: 40));
    await t.pump();
  }

  TextEditingValue? meu;
  Object? visto;

  /// Escreve como o teclado do sistema: letra por letra, no que está com foco.
  Future<void> digita(String texto) async {
    for (final c in texto.characters) {
      if (c == '\n') {
        await tecla(LogicalKeyboardKey.enter);
        continue;
      }
      final e = t.testTextInput.editingState!;
      final v = meu != null && identical(e, visto) ? meu! : TextEditingValue.fromJSON(e);
      visto = e;
      final novo = v.text.replaceRange(v.selection.start, v.selection.end, c);
      final x = meu = TextEditingValue(text: novo, selection: TextSelection.collapsed(offset: v.selection.start + c.length));
      t.testTextInput.updateEditingValue(x);
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  /// O Enter de um campo de uma linha, que o sistema entrega como ação.
  Future<void> envia() async {
    await t.testTextInput.receiveAction(TextInputAction.done);
    await assenta(500);
  }

  /// Com `FOTOS=pasta` no ambiente, guarda a tela para comparar.
  Future<void> foto(String nome) async {
    final pasta = Platform.environment['FOTOS'];
    if (pasta == null) return;
    final v = t.binding.renderViews.first, c = v.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final i = await c.toImage(Offset.zero & t.view.physicalSize);
      final b = await i.toByteData(format: ui.ImageByteFormat.png);
      File('$pasta/$nome.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
  }

  Finder rotulo(Pattern r) => find.bySemanticsLabel(r);
  Future<void> tocaRotulo(Pattern r, {int espera = 40}) async {
    await t.tap(rotulo(r).last, kind: PointerDeviceKind.mouse);
    await assenta(espera);
  }

  Future<void> tocaTexto(String texto, {int espera = 40}) async {
    await t.tap(find.text(texto).last, kind: PointerDeviceKind.mouse);
    await assenta(espera);
  }

  Future<void> direito(Offset p) async {
    await t.tapAt(p, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await assenta(600);
  }

  /// Arrasta com o mouse em [passos], devagar o bastante para contar.
  Future<void> arrasta(Offset de, Offset para, {int passos = 8, bool solta = true}) async {
    final g = await t.startGesture(de, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 20));
    for (var i = 1; i <= passos; i++) {
      await g.moveTo(Offset.lerp(de, para, i / passos)!);
      await t.pump(const Duration(milliseconds: 20));
    }
    if (solta) await g.up();
    await assenta(1200);
  }
}
