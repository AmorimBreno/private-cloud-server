import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/comum.dart';

/// Com SAIDA definida, grava uma prancha com as peças comuns abertas, para
/// comparar com o mesmo arranjo no navegador.
void main() {
  final saida = Platform.environment['SAIDA'];

  testWidgets('prancha das peças comuns', (t) async {
    await t.runAsync(() async {
      final dados = File('fontes/Figtree.ttf').readAsBytesSync();
      await (FontLoader(
        'Figtree',
      )..addFont(Future.value(ByteData.sublistView(dados)))).load();
    });
    // o aviso de fonte nova pede um quadro
    await t.pump();
    // os testes desligam o desfoque das sombras por padrão
    debugDisableShadows = false;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(700, 420);
    addTearDown(t.view.reset);
    final chave = GlobalKey();
    Widget em(double x, double y, Widget w) =>
        Positioned(left: x, top: y, child: w);
    var janela = false;
    late StateSetter muda;
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xffe8e9ed),
        debugShowCheckedModeBanner: false,
        textStyle: figtree(14),
        builder: (_, _) => RepaintBoundary(
          key: chave,
          child: Overlay.wrap(
            child: StatefulBuilder(
              builder: (_, s) {
                muda = s;
                return JanelaPorCima(
                  aberta: janela,
                  aoFechar: () {},
                  rotulo: 'Janela',
                  largura: 360,
                  altura: 200,
                  fundo: ColoredBox(
                    color: const Color(0xffe8e9ed),
                    child: Stack(
                      children: [
                        em(20, 20, Botao(rotulo: 'Claro', texto: 'Claro', aoTocar: () {})),
                        em(100, 20, Botao(rotulo: 'Escuro', texto: 'Escuro', tipo: TipoBotao.escuro, aoTocar: () {})),
                        em(200, 20, Botao(rotulo: 'Mais', icone: const SizedBox(), aoTocar: () {})),
                        em(
                          20,
                          80,
                          MenuAncorado(
                            rotulo: 'Ordem',
                            ancora: (_, _, alterna) => Botao(rotulo: 'Ordem', texto: 'Ordem', tipo: TipoBotao.simples, aoTocar: alterna),
                            itens: (_) => [
                              ItemMenu('Nome', marcado: true, aoTocar: () {}),
                              ItemMenu('Data', marcado: false, aoTocar: () {}),
                              const SeparadorMenu(),
                              ItemMenu('Apagar', perigo: true, aoTocar: () {}),
                            ],
                          ),
                        ),
                        em(
                          300,
                          20,
                          SizedBox(
                            width: 300,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: CampoBusca(
                                rotulo: 'Buscar',
                                resultados: (_) => [
                                  ResultadoBusca(titulo: 'Dom Casmurro', sub: 'Livro · página 40', aoEscolher: (_) {}, capa: const SizedBox(height: 46, child: ColoredBox(color: Color(0xff4f86de)))),
                                  ResultadoBusca(titulo: 'Dracula', sub: 'Livro · na fila', aoEscolher: (_) {}, capa: const SizedBox(height: 46, child: ColoredBox(color: Color(0xffe0634f)))),
                                ],
                              ),
                            ),
                          ),
                        ),
                        em(20, 300, Interruptor(rotulo: 'a', ligado: false, aoMudar: (_) {})),
                        em(75, 300, Interruptor(rotulo: 'b', ligado: true, aoMudar: (_) {})),
                        em(130, 301, Interruptor(rotulo: 'c', ligado: true, pequeno: true, aoMudar: (_) {})),
                        em(190, 303, Caixa(rotulo: 'd', marcada: false, aoMudar: (_) {})),
                        em(225, 303, Caixa(rotulo: 'e', marcada: true, aoMudar: (_) {})),
                        em(20, 350, Estrelas(nota: 3, aoMudar: (_) {})),
                      ],
                    ),
                  ),
                  child: Center(child: Botao(rotulo: 'Pronto', texto: 'Pronto', tipo: TipoBotao.escuro, aoTocar: () {})),
                );
              },
            ),
          ),
        ),
      ),
    );
    Future<void> foto(String nome) async {
      if (saida == null) return;
      await t.runAsync(() async {
        final b = chave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final im = await b.toImage();
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$saida/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }

    await t.tap(find.text('Ordem'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Dica).last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'd');
    await t.pumpAndSettle();
    // abrir a busca é um clique fora do menu; reabre para a foto
    t.state<MenuAncoradoState>(find.byType(MenuAncorado)).abre();
    await t.pumpAndSettle();
    await foto('app-pecas');
    muda(() => janela = true);
    await t.pumpAndSettle();
    await foto('app-janela');
    debugDisableShadows = true;
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 16));
  });
}
