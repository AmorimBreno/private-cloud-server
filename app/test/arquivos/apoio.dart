import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/arquivos.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/arquivos/exemplos.dart';
import 'package:meu_drive/secoes/arquivos/quadro.dart';
import 'package:meu_drive/secoes/arquivos/secao.dart';

import '../casca/apoio.dart' show JanelaFalsa, servidorExemplo;

export '../casca/apoio.dart' show carregaFonte;

final hoje = DateTime(2026, 12, 14, 11);

/// Núcleo falso que abre arquivos de verdade quando o teste os cria.
class NucleoComArquivos extends NucleoFalso {
  final caminhos = <String, String>{};
  @override
  // ignore: overridden_fields
  late final ArquivosFalsos arquivos = _Reais(this);
}

class _Reais extends ArquivosFalsos {
  _Reais(this.n) : super(n);
  final NucleoComArquivos n;
  @override
  Future<String> abre(String fonte, String id, {bool baixa = false}) async =>
      n.caminhos[id] ?? await super.abre(fonte, id, baixa: baixa);
}

/// O app de verdade em volta da seção: moldura, núcleo falso e exemplos.
class Mesa {
  Mesa(this.t, {List<ItemArquivo>? itens}) : itens = itens ?? exemplos(hoje);
  final WidgetTester t;
  final List<ItemArquivo> itens;
  final nucleo = NucleoComArquivos();
  late final loja = LojaArquivos(nucleo, agora: () => hoje);
  late final secao = SecaoArquivos(loja, escolheArquivos: () async => escolhidos);
  late final casca = ControleCasca(secoes: [secao], servidor: ValueNotifier(servidorExemplo));
  List<String> escolhidos = const ['/pc/Boleto.pdf'];

  Future<void> abre({
    Size tamanho = const Size(1280, 880),
    double densidade = 1,
    bool calmo = false,
    bool comRecentes = true,
  }) async {
    t.view
      ..physicalSize = tamanho * densidade
      ..devicePixelRatio = densidade;
    addTearDown(t.view.reset);
    nucleo.semeia(itens);
    if (comRecentes) await usaExemplos(loja, itens);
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
            child: Casca(controle: casca, janela: JanelaFalsa()),
          ),
        ),
      ),
    );
    await assenta();
  }

  /// Deixa respostas e animações terminarem.
  Future<void> assenta([int ms = 1400]) async {
    for (var k = 0; k < ms; k += 50) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  QuadroArquivos get quadro => secao.quadroDe(casca.aba);
  List<String> get nomes => [
    for (var i = 0; i < quadro.lista.total; i++) quadro.lista.em(i)?.nome ?? '?',
  ];
  Set<String> get escolhidosNomes => {for (final i in quadro.selecao.itens) i.nome};
  String get lugar => casca.aba.lugar.map((p) => p.nome).join('/');

  /// Onde o item está na janela.
  Offset onde(String nome) {
    final tela = secao.telas[casca.aba]!;
    for (var i = 0; i < quadro.quantos; i++) {
      if (quadro.em(i)?.$2.nome == nome) return tela.caixaDe(i)!.center;
    }
    throw StateError('não está na pasta: $nome');
  }

  Future<void> toca(String nome) async {
    await t.tapAt(onde(nome), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 40));
  }

  Future<void> entra(String nome) async {
    await toca(nome);
    await toca(nome);
    await assenta();
  }

  Future<void> tecla(LogicalKeyboardKey k, {bool ctrl = false, bool shift = false, bool alt = false}) async {
    final m = [
      if (ctrl) LogicalKeyboardKey.controlLeft,
      if (shift) LogicalKeyboardKey.shiftLeft,
      if (alt) LogicalKeyboardKey.altLeft,
    ];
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

  Future<void> tocaRotulo(String rotulo) async {
    await t.tap(find.bySemanticsLabel(rotulo).last, warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 40));
  }

  Future<void> tocaTexto(String texto) async {
    await t.tap(find.text(texto).last, warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 40));
  }

  Future<void> direito(Offset p) async {
    await t.tapAt(p, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await assenta(600);
  }
}
