import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/comum/icones_pe.dart';
import 'package:meu_drive/dados/lixeira.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/lixeira/exemplos.dart';
import 'package:meu_drive/secoes/lixeira/quadro.dart';
import 'package:meu_drive/secoes/lixeira/secao.dart';

import '../casca/apoio.dart' show Banca, JanelaFalsa, SecaoFalsa, servidorExemplo;

export '../casca/apoio.dart' show carregaFonte;

final hoje = DateTime(2026, 12, 31, 16);

/// O app em volta da Lixeira: moldura, as quatro seções de mentira e os botões
/// do pé, como na tela aprovada.
class Mesa {
  Mesa(this.t);
  final WidgetTester t;
  final nucleo = NucleoFalso();
  late final loja = LojaLixeira(nucleo, agora: () => hoje);
  late final banca = Banca();
  late final secao = SecaoLixeira(loja, barra: banca.arquivos..lado = _lado);
  late final casca = ControleCasca(
    secoes: [banca.arquivos, banca.anotacoes, banca.entretenimento, banca.calendario],
    servidor: ValueNotifier(servidorExemplo),
    extras: [secao, SecaoFalsa('ajustes', 'Ajustes', IconesPe.ajustes)],
    envios: AcessoPainel(rotulo: 'Envios', icone: IconesPe.envios, largura: 300, painel: (_) => const SizedBox()),
  );
  final chave = GlobalKey();

  static Widget _lado(BuildContext context) {
    AtalhoLateral a(DadoIcone i, String n) => AtalhoLateral(icone: i, nome: n, aoTocar: () {});
    return BlocoLateral(
      child: Column(
        spacing: 2,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TituloLateral('Fixados'),
          a(Icones.pasta, 'Faculdade'),
          a(Icones.arquivo, 'Horários.pdf'),
          const TituloLateral('Recentes'),
          a(Icones.arquivo, 'Relatório TCC.docx'),
          a(Icones.nota, 'Ideias do app'),
          a(Icones.casca56, 'Fuji no lago.jpg'),
        ],
      ),
    );
  }

  Future<void> abre({
    List<ItemLixeira>? itens,
    double densidade = 1,
    bool calmo = false,
  }) async {
    t.view
      ..physicalSize = const Size(1280, 880) * densidade
      ..devicePixelRatio = densidade;
    addTearDown(t.view.reset);
    if (itens == null) {
      gravaExemplosDaLixeira(nucleo, hoje);
    } else {
      nucleo.lixeira.semeados.addAll(itens);
    }
    secao.liga(casca);
    addTearDown(() {
      secao.dispose();
      loja.dispose();
    });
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
    casca.vaiSecao(secao.id);
    await assenta();
  }

  /// Deixa respostas e animações terminarem.
  Future<void> assenta([int ms = 1000]) async {
    for (var k = 0; k < ms; k += 50) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  QuadroLixeira get quadro => secao.quadroDe(casca.aba);
  Set<String> get escolhidos => {for (final i in quadro.escolhidos) i.nome};
  Iterable<String> get nomes => loja.itens.map((i) => i.nome);

  Future<void> toca(String texto) async {
    await t.tap(find.text(texto).last, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 40));
  }

  Future<void> comando(String rotulo) async {
    await t.tap(find.bySemanticsLabel(rotulo).first);
    await assenta(500);
  }

  bool ligado(String rotulo) => secao.comandos.expand((g) => g).firstWhere((c) => c.rotulo == rotulo).ligado;

  Future<void> tecla(LogicalKeyboardKey k, {bool ctrl = false, bool shift = false}) async {
    final m = [if (ctrl) LogicalKeyboardKey.controlLeft, if (shift) LogicalKeyboardKey.shiftLeft];
    for (final x in m) {
      await t.sendKeyDownEvent(x);
    }
    await t.sendKeyEvent(k);
    for (final x in m.reversed) {
      await t.sendKeyUpEvent(x);
    }
    await t.pump(const Duration(milliseconds: 40));
  }

  Future<void> comTecla(LogicalKeyboardKey m, String texto) async {
    await t.sendKeyDownEvent(m);
    await toca(texto);
    await t.sendKeyUpEvent(m);
    await t.pump();
  }
}
