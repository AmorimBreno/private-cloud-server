import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/movimento/pecas/pecas.dart';

Widget app(Widget child) => WidgetsApp(
  color: const Color(0xffe8e9ed),
  debugShowCheckedModeBanner: false,
  builder: (_, _) => Overlay.wrap(
    // no app, o Navigator já deixa o foco dentro dos atalhos
    child: FocusScope(
      autofocus: true,
      // e sempre há um fundo que recebe o toque fora
      child: ColoredBox(
        color: const Color(0xffe8e9ed),
        child: Align(alignment: Alignment.topLeft, child: child),
      ),
    ),
  ),
);

Future<void> tecla(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyEvent(k);
  await t.pump();
}

/// Tira tudo da árvore e exige que nada continue rodando.
Future<void> some(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(milliseconds: 16));
  expect(SchedulerBinding.instance.transientCallbackCount, 0);
  expect(Relogio.instancia.vivos, 0);
}

Future<TestGesture> ponteiro(WidgetTester t) async {
  final g = await t.createGesture(kind: PointerDeviceKind.mouse);
  await g.addPointer(location: const Offset(790, 590));
  addTearDown(g.removePointer);
  return g;
}

void main() {
  setUp(() => Relogio.instancia.zera());

  testWidgets('botão: clique, Tab e Enter, rótulo e desligado', (t) async {
    final s = t.ensureSemantics();
    var a = 0, b = 0;
    await t.pumpWidget(
      app(
        Row(
          children: [
            Botao(rotulo: 'Salvar', texto: 'Salvar', aoTocar: () => a++),
            Botao(rotulo: 'Fechar', icone: const SizedBox.square(dimension: 16), aoTocar: () => b++),
            const Botao(rotulo: 'Parado', texto: 'Parado', aoTocar: null),
          ],
        ),
      ),
    );
    await t.tap(find.text('Salvar'));
    expect(a, 1);
    expect(t.getSize(find.byType(Botao).at(1)), const Size(36, 36));
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await tecla(t, LogicalKeyboardKey.tab);
    await tecla(t, LogicalKeyboardKey.enter);
    await tecla(t, LogicalKeyboardKey.tab);
    await tecla(t, LogicalKeyboardKey.space);
    expect((a, b), (2, 1));
    expect(find.bySemanticsLabel('Fechar'), findsOneWidget);
    await t.pumpAndSettle();
    s.dispose();
    await some(t);
  });

  testWidgets('dica: só depois de parado, some ao sair', (t) async {
    await t.pumpWidget(
      app(const Dica('Galeria', child: SizedBox.square(dimension: 40))),
    );
    final g = await ponteiro(t);
    await g.moveTo(const Offset(20, 20));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Galeria'), findsNothing);
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Galeria'), findsOneWidget);
    await g.moveTo(const Offset(300, 300));
    await t.pump();
    expect(find.text('Galeria'), findsNothing);
    await some(t);
  });

  Widget menu(List<String> log) => app(
    Padding(
      padding: const EdgeInsets.all(20),
      child: MenuAncorado(
        rotulo: 'Classificar',
        ancora: (_, aberto, alterna) =>
            Botao(rotulo: 'Ordem', texto: 'Ordem', aoTocar: alterna),
        itens: (_) => [
          for (final n in ['Nome', 'Data', 'Tamanho'])
            ItemMenu(n, marcado: n == 'Nome', aoTocar: () => log.add(n)),
        ],
      ),
    ),
  );

  testWidgets('menu: cascata, setas, Esc devolve o foco, clique fora', (t) async {
    final log = <String>[];
    await t.pumpWidget(menu(log));
    await t.tap(find.text('Ordem'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1));
    final estado = t.state<MenuAncoradoState>(find.byType(MenuAncorado));
    double opacidade(String n) {
      RenderObject? r = t.renderObject(find.text(n));
      while (r is! RenderMovido || r.opacidade == null) {
        r = r!.parent;
      }
      return r.opacidade!();
    }

    await t.pump(const Duration(milliseconds: 70));
    expect(opacidade('Nome'), greaterThan(opacidade('Data')));
    expect(opacidade('Data'), greaterThan(opacidade('Tamanho')));
    await t.pumpAndSettle();
    expect(opacidade('Tamanho'), 1);
    // abre com o foco no primeiro item; seta desce e Enter escolhe
    await tecla(t, LogicalKeyboardKey.arrowDown);
    await tecla(t, LogicalKeyboardKey.enter);
    expect(log, ['Data']);
    expect(estado.aberto, isFalse);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Nome'), findsOneWidget, reason: 'saindo');
    await t.pumpAndSettle();
    expect(find.text('Nome'), findsNothing);

    await t.tap(find.text('Ordem'));
    await t.pumpAndSettle();
    await tecla(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Nome'), findsNothing);

    await t.tap(find.text('Ordem'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(600, 400));
    await t.pumpAndSettle();
    expect(find.text('Nome'), findsNothing);

    // interromper a entrada: a saída parte de onde está
    await t.tap(find.text('Ordem'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final meio = opacidade('Nome');
    expect(meio, inExclusiveRange(0, 1));
    estado.fecha();
    await t.pump();
    expect(opacidade('Nome'), closeTo(meio, .05));
    await t.tap(find.text('Ordem'), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 30));
    await some(t);
  });

  testWidgets('janela: foco preso, Esc e véu pedem para fechar, some ao fim', (t) async {
    var aberta = false, pediu = 0;
    late StateSetter muda;
    final fora = FocusNode();
    addTearDown(fora.dispose);
    await t.pumpWidget(
      app(
        StatefulBuilder(
          builder: (_, s) {
            muda = s;
            return SizedBox(
              width: 800,
              height: 600,
              child: JanelaPorCima(
                aberta: aberta,
                aoFechar: () => pediu++,
                rotulo: 'Adicionar',
                largura: 400,
                altura: 300,
                fundo: Column(
                  children: [
                    Botao(rotulo: 'Fora', texto: 'Fora', focusNode: fora, aoTocar: () {}),
                    MenuAncorado(
                      rotulo: 'Menu',
                      ancora: (_, _, alterna) => Botao(rotulo: 'Menu', texto: 'Menu', aoTocar: alterna),
                      itens: (_) => [ItemMenu('No fundo', aoTocar: () {})],
                    ),
                  ],
                ),
                child: Center(child: Botao(rotulo: 'Dentro', texto: 'Dentro', aoTocar: () {})),
              ),
            );
          },
        ),
      ),
    );
    await t.tap(find.text('Menu'));
    await t.pumpAndSettle();
    fora.requestFocus();
    await t.pump();
    muda(() => aberta = true);
    await t.pumpAndSettle();
    expect(find.text('Dentro'), findsOneWidget);
    expect(find.text('No fundo'), findsNothing, reason: 'menu do fundo fecha');
    await tecla(t, LogicalKeyboardKey.tab);
    await tecla(t, LogicalKeyboardKey.tab);
    expect(fora.hasFocus, isFalse, reason: 'o foco não vaza para o fundo');
    await tecla(t, LogicalKeyboardKey.escape);
    await t.tapAt(const Offset(10, 10));
    expect(pediu, 2);
    muda(() => aberta = false);
    await t.pumpAndSettle();
    expect(find.text('Dentro'), findsNothing);
    expect(fora.hasFocus, isTrue);
    muda(() => aberta = true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await some(t);
  });

  testWidgets('busca: abre, filtra, setas, Enter, Esc e fecha vazia sem foco', (t) async {
    final escolhidos = <String>[];
    await t.pumpWidget(
      app(
        Padding(
          padding: const EdgeInsets.only(left: 400, top: 20),
          child: CampoBusca(
            rotulo: 'Buscar no Entretenimento',
            resultados: (q) => [
              for (final n in ['Alfa', 'Alface'])
                if (n.toLowerCase().contains(q.toLowerCase()))
                  ResultadoBusca(titulo: n, sub: 'Livro', aoEscolher: (_) => escolhidos.add(n)),
            ],
          ),
        ),
      ),
    );
    double largura() => t.getSize(find.byType(CampoBusca)).width;
    Future<void> abre() async {
      await t.tap(find.byType(Dica));
      await t.pumpAndSettle();
    }

    expect(largura(), 36);
    await abre();
    expect(largura(), 260);
    await t.enterText(find.byType(EditableText), 'alf');
    await t.pumpAndSettle();
    expect(find.text('Alface'), findsOneWidget);
    await tecla(t, LogicalKeyboardKey.arrowDown);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(escolhidos, ['Alface']);
    expect(largura(), 36);

    await abre();
    await t.enterText(find.byType(EditableText), 'zzz');
    await t.pumpAndSettle();
    expect(find.text('Nada encontrado'), findsOneWidget);
    await tecla(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect((largura(), find.text('Nada encontrado').evaluate().length), (36, 0));

    await abre();
    FocusManager.instance.primaryFocus!.unfocus();
    await t.pumpAndSettle();
    expect(largura(), 36);
    await abre();
    await some(t);
  });

  testWidgets('interruptor, caixa e estrelas: clique e teclado', (t) async {
    var ligado = false, marcada = false, nota = 0;
    await t.pumpWidget(
      app(
        StatefulBuilder(
          builder: (_, s) => Column(
            children: [
              Interruptor(rotulo: 'Etiqueta', ligado: ligado, aoMudar: (v) => s(() => ligado = v)),
              Caixa(rotulo: 'Nota', marcada: marcada, aoMudar: (v) => s(() => marcada = v)),
              Estrelas(nota: nota, aoMudar: (v) => s(() => nota = v)),
            ],
          ),
        ),
      ),
    );
    await t.tap(find.byType(Interruptor));
    await t.tap(find.byType(Caixa));
    expect((ligado, marcada), (true, true));
    final quarta = find.byType(Clicavel).at(5);
    await t.tap(quarta);
    await t.pumpAndSettle();
    expect(nota, 4);
    await t.tap(quarta);
    await t.pumpAndSettle();
    expect(nota, 0, reason: 'tocar a nota atual a retira');
    await tecla(t, LogicalKeyboardKey.tab);
    await tecla(t, LogicalKeyboardKey.space);
    expect(ligado, isFalse);
    final g = await ponteiro(t);
    await g.moveTo(t.getCenter(quarta));
    await t.pumpAndSettle();
    t.state<EstrelasState>(find.byType(Estrelas)).comemora();
    await t.pump(const Duration(milliseconds: 100));
    await some(t);
  });

  testWidgets('rolagem: barra fina quando há o que rolar', (t) async {
    await t.pumpWidget(
      app(
        ScrollConfiguration(
          behavior: const RolagemDoDesign(),
          child: ListView(children: const [SizedBox(height: 2000)]),
        ),
      ),
    );
    await t.pumpAndSettle();
    final b = t.widget<RawScrollbar>(find.byType(RawScrollbar));
    expect((b.thickness, b.thumbVisibility), (4, true));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
