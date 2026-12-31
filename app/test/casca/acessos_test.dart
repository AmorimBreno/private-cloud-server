import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/casca/menu.dart';
import 'package:meu_drive/comum/icones_pe.dart';

import 'apoio.dart';

Finder botao(String nome) => find.bySemanticsLabel(nome);

class _Lixo extends SecaoFalsa {
  _Lixo() : super('lixeira', 'Lixeira', IconesPe.lixeira, lugarNoNovo: 0, cor: const Color(0xffcccccc), alta: false);
  @override
  bool get temNovo => false;
}

void main() {
  setUpAll(carregaFonte);
  final selo = ValueNotifier(false);

  Future<Banca> abre(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 880);
    addTearDown(t.view.reset);
    final b = Banca(
      extras: [_Lixo(), SecaoFalsa('ajustes', 'Ajustes', IconesPe.ajustes, lugarNoNovo: 0, cor: const Color(0xffdddddd))],
      envios: AcessoPainel(
        rotulo: 'Envios',
        icone: IconesPe.envios,
        largura: 560,
        selo: selo,
        painel: (_) => const SizedBox(width: 560, height: 378, child: Text('fila')),
      ),
    );
    await t.pumpWidget(b.app());
    await t.pumpAndSettle();
    return b;
  }

  testWidgets('Lixeira e Ajustes abrem pelo pé da barra e voltar desfaz', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t), c = b.controle;
    c.vaiSecao('anotacoes');
    await t.pumpAndSettle();
    await t.tap(botao('Lixeira'));
    await t.pumpAndSettle();
    expect(c.secao.id, 'lixeira');
    expect(find.byType(MenuNovo), findsNothing);
    expect(botao('Novo'), findsNothing);
    expect(t.getTopLeft(botao('Recortar')).dx, 12);
    expect(c.podeAvancar, isFalse);
    await t.tap(botao('Ajustes'));
    await t.pumpAndSettle();
    expect(c.secao.id, 'ajustes');
    expect(botao('Novo'), findsOneWidget);
    c.voltar();
    await t.pumpAndSettle();
    expect(c.secao, b.anotacoes);
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('Envios abre um painel no pé e fecha com o mesmo botão ou fora', (t) async {
    final s = t.ensureSemantics();
    await abre(t);
    expect(t.getSize(botao('Lixeira')).width, closeTo((208 - 8) / 3, .1));
    await t.tap(botao('Envios'));
    await t.pumpAndSettle();
    final r = t.getRect(find.text('fila'));
    expect(r.left, 236);
    expect(t.getBottomLeft(find.byType(Vidro)).dy, 868);
    expect(t.getSize(find.byType(Vidro)).width, 560);
    await t.tapAt(const Offset(1200, 300));
    await t.pumpAndSettle();
    expect(find.text('fila'), findsNothing);
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('com a barra recolhida ficam um embaixo do outro', (t) async {
    final s = t.ensureSemantics();
    final b = await abre(t);
    b.controle.recolhe();
    await t.pumpAndSettle();
    final e = t.getTopLeft(botao('Envios')), l = t.getTopLeft(botao('Lixeira'));
    expect((l - e), const Offset(0, 44));
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(t.takeException(), isNull);
    s.dispose();
  });
}
