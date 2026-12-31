import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/secoes/anotacoes/editor/editor.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/bloco.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/cartoes_tabela.dart';
import 'package:meu_drive/secoes/anotacoes/tabela/linha.dart';

import 'apoio.dart';

const hb = 'nxixauyr', argo = 'ndc27g3f', civic = 'n4n26gc0', corolla = 'ndkkdivu', tcross = 'nyvvwovt', pulse = 'ns9mqnep';

void main() {
  setUpAll(carregaFonte);
  late Mesa m;
  late WidgetTester t;
  TabelaNoTextoState d() => t.state(find.byType(TabelaNoTexto).last);
  Tabela tab() => m.loja.tabela('carros')!;
  Nota n(String id) => m.loja.nota(id)!;
  Offset cel(String l, String c) => d().ondeCelula(l, c)!.center;
  List<String> vis() => [for (final x in d().vistas) x.id];

  Future<void> abre(WidgetTester w) async {
    t = w;
    m = Mesa(w);
    await m.abre();
    m.secao.abre('compra');
    await m.assenta(1500);
  }

  Future<void> toca(Offset p, [int ms = 600]) async {
    await t.tapAt(p, kind: PointerDeviceKind.mouse);
    await m.assenta(ms);
  }

  testWidgets('tabela: edita cada tipo de célula, teclado, desfaz', (w) async {
    final s = w.ensureSemantics();
    await abre(w);
    await m.foto('t-tabela');
    await toca(cel(hb, 'nome'));
    await t.tapAt(cel(hb, 'nome'), kind: PointerDeviceKind.mouse);
    await m.tecla(LogicalKeyboardKey.end);
    await m.digita(' 1.0\n');
    await m.assenta(300);
    expect(n(hb).titulo, 'HB20 Comfort 1.0');
    expect(d().celula, (argo, 'nome'));
    await m.tecla(LogicalKeyboardKey.arrowUp);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    await m.tecla(LogicalKeyboardKey.arrowRight);
    expect(d().celula, (hb, 'preco'));
    // Digitar começa a editar; Tab grava e anda.
    await m.tecla(LogicalKeyboardKey.digit6);
    await m.assenta(300);
    await m.digita('9900');
    await m.tecla(LogicalKeyboardKey.tab);
    await m.assenta(300);
    expect(n(hb).props['preco'], 69900);
    expect(d().celula, (hb, 'ano'));
    await m.tecla(LogicalKeyboardKey.tab, shift: true);
    await m.tecla(LogicalKeyboardKey.delete);
    expect(n(hb).props['preco'], isNull);
    await m.tecla(LogicalKeyboardKey.keyZ, ctrl: true);
    expect(n(hb).props['preco'], 69900);

    // Seleção: busca, cria opção.
    await toca(cel(hb, 'marca'));
    await m.digita('toy');
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(500);
    expect(n(hb).props['marca'], 'toy');
    await toca(cel(hb, 'marca'));
    await m.digita('Renault');
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(500);
    expect(tab().coluna('marca')!.opcoes.last.nome, 'Renault');
    expect(n(hb).props['marca'], tab().coluna('marca')!.opcoes.last.id);
    // Múltipla: liga duas e sai.
    d().poeCelula(hb, 'tem');
    await m.assenta(300);
    await toca(cel(hb, 'tem'));
    await m.tocaTexto('Teto solar', espera: 300);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    expect(n(hb).props['tem'], ['re', 'teto']);
    // Data, caixa, avaliação.
    d().poeCelula(hb, 'vis');
    await m.assenta(300);
    await toca(cel(hb, 'vis'));
    await m.tocaTexto('Limpar', espera: 500);
    expect(n(hb).props['vis'], isNull);
    d().poeCelula(hb, 'gost');
    await m.assenta(300);
    final antes = n(hb).props['rev'];
    await toca(cel(hb, 'rev'));
    expect(n(hb).props['rev'] == true, antes != true);
    d().poeCelula(hb, 'gost');
    d().foco.requestFocus();
    await m.assenta(200);
    await t.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
    await m.assenta(300);
    expect(n(hb).props['gost'], 2);
    await toca(d().ondeCelula(hb, 'gost')!.centerLeft + const Offset(12 + 18 * 4 + 6, 0));
    expect(n(hb).props['gost'], 5);
    // Link abre fora.
    d().poeCelula(hb, 'foto');
    await m.assenta(300);
    await toca(cel(hb, 'foto'));
    await m.tocaRotulo('Tirar a foto', espera: 500);
    expect(n(hb).props['foto'], isNull);
    // Enter no último nome cria outra linha.
    d().poeCelula(pulse, 'nome');
    d().foco.requestFocus();
    await m.assenta(300);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(400);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(600);
    expect(tab().linhas.length, 7);
    await m.digita('Kwid');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(400);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.fecha();
    final g = await m.nucleo.documentos.le('notas', hb);
    expect((g!.corpo['props'] as Map)['gost'], 5);
    s.dispose();
  });

  testWidgets('tabela: linhas — abrir, duplicar, nova abaixo, apagar, arrastar, contas', (w) async {
    final s = w.ensureSemantics();
    await abre(w);
    await m.direito(cel(argo, 'nome'));
    await m.tocaTexto('Duplicar', espera: 700);
    expect(n(tab().linhas[2]).titulo, 'Argo Drive (cópia)');
    await m.direito(cel(argo, 'nome'));
    await m.tocaTexto('Nova linha abaixo', espera: 800);
    await m.digita('Meio');
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(400);
    expect(n(tab().linhas[2]).titulo, 'Meio');
    final meio = tab().linhas[2];
    await m.direito(cel(meio, 'nome'));
    await m.tocaTexto('Apagar', espera: 700);
    expect(tab().linhas.contains(meio), isFalse);
    await m.tocaTexto('Desfazer', espera: 700);
    expect(tab().linhas[2], meio);
    // Arrasta a primeira para depois da terceira.
    final r = d().ondeCelula(hb, 'nome')!;
    await m.arrasta(Offset(r.left - 16, r.center.dy), Offset(r.left - 16, r.center.dy + 54 * 2 + 12));
    expect(tab().linhas.indexOf(hb), 2);
    // Esc no meio não muda nada.
    final q = d().ondeCelula(hb, 'nome')!, h = await t.startGesture(Offset(q.left - 16, q.center.dy), kind: PointerDeviceKind.mouse);
    for (var i = 1; i < 6; i++) {
      await h.moveBy(const Offset(0, 25));
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(d().leva, isNotNull);
    await m.tecla(LogicalKeyboardKey.escape);
    await h.up();
    await m.assenta(600);
    expect(d().leva, isNull);
    expect(tab().linhas.indexOf(hb), 2);
    // Contas no pé.
    d().widget.dono.widget.rola.jumpTo(300);
    await m.assenta(300);
    await m.tocaRotulo(RegExp('^Média de Preço'), espera: 500);
    await m.tocaTexto('Soma', espera: 500);
    expect(tab().contas['preco'], Conta.soma);
    await m.tocaRotulo(RegExp('^Soma de Preço'), espera: 500);
    await m.tocaTexto('Tirar o cálculo', espera: 500);
    expect(tab().contas['preco'], isNull);
    // Abrir a página da linha, editar uma propriedade e voltar.
    await m.direito(cel(argo, 'nome'));
    await m.tocaTexto('Abrir página', espera: 1500);
    expect(find.byType(PropsDaLinha), findsOneWidget);
    await m.tocaRotulo(RegExp('^Situação: '), espera: 600);
    await m.tocaTexto('Favorito', espera: 700);
    expect(n(argo).props['st'], 'fav');
    await m.foto('t-linha');
    await m.tocaRotulo('Propriedade Ano', espera: 600);
    await m.tocaTexto('Esconder', espera: 600);
    expect(tab().coluna('ano')!.some, isTrue);
    await m.tocaRotulo('Nova propriedade', espera: 600);
    await m.tocaTexto('Texto', espera: 900);
    await m.digita('Observação');
    await m.envia();
    expect(tab().colunas.last.nome, 'Observação');
    await m.fecha();
    s.dispose();
  });

  testWidgets('tabela: ordem, filtro, colunas, largura, arrastar coluna', (w) async {
    final s = w.ensureSemantics();
    await abre(w);
    await m.tocaRotulo('Ordenar', espera: 500);
    await m.tocaTexto('Preço', espera: 900);
    // o menu fecha e a ordem vale
    expect(tab().ordem?.coluna, 'preco');
    expect(vis().first, argo);
    await m.tocaRotulo('Preço: inverter a ordem', espera: 700);
    expect(vis().first, civic);
    await m.tocaRotulo('Tirar a ordem', espera: 700);
    expect(vis().first, hb);

    await m.tocaRotulo('Filtrar', espera: 500);
    await m.tocaTexto('Situação', espera: 700);
    await m.tocaRotulo('Visita marcada', espera: 500);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(700);
    expect(vis(), [argo, corolla]);
    // Linha nova nasce passando pelo filtro.
    await m.tocaRotulo('Nova linha', espera: 900);
    await m.digita('Outro');
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    expect(vis().length, 3);
    expect(d().vistas.last.props['st'], 'marc');
    await m.tocaRotulo('Tirar o filtro', espera: 700);
    expect(vis().length, 7);

    // Largura, com o mouse na borda.
    final r = d().ondeCelula(hb, 'marca')!, topo = d().ondeColuna('marca')!;
    await m.arrasta(Offset(r.right, topo.center.dy), Offset(r.right + 60, topo.center.dy));
    expect(tab().coluna('marca')!.largura, 200);
    // Coluna arrastada para a direita e de volta.
    final a = d().ondeColuna('marca')!;
    await m.arrasta(a.center, a.center + const Offset(170, 0));
    expect([for (final c in tab().colunas.take(3)) c.id], ['nome', 'preco', 'marca']);
    final b = d().ondeColuna('marca')!;
    await m.arrasta(b.center, b.center - const Offset(400, 0));
    expect([for (final c in tab().colunas.take(3)) c.id], ['nome', 'marca', 'preco']);

    // Menu da coluna: nome, tipo, formato, ordenar, antes, apagar.
    await m.tocaRotulo('Coluna Montadora', espera: 500);
    await m.foto('t-menucol');
    await m.digita('Marca');
    await m.envia();
    expect(tab().coluna('marca')!.nome, 'Marca');
    await m.tocaRotulo('Coluna Marca', espera: 500);
    await m.tocaTexto('Tipo', espera: 700);
    await m.tocaTexto('Texto', espera: 700);
    expect(n(hb).props['marca'], 'Hyundai');
    await m.tocaRotulo('Coluna Preço', espera: 500);
    await m.tocaTexto('Formato', espera: 700);
    await m.tocaTexto('Quilômetros', espera: 700);
    expect(tab().coluna('preco')!.formato, Formato.km);
    await m.tocaRotulo('Coluna Marca', espera: 500);
    await m.tocaTexto('Ordenar do maior para o menor', espera: 700);
    expect(tab().ordem?.sobe, isFalse);
    await m.tocaRotulo('Coluna Marca', espera: 500);
    await m.tocaTexto('Nova coluna antes', espera: 700);
    expect(tab().colunas[2].id, 'marca');
    await m.tocaRotulo('Coluna Marca', espera: 500);
    await m.tocaTexto('Apagar coluna', espera: 700);
    expect(tab().coluna('marca'), isNull);
    await m.tocaTexto('Desfazer', espera: 700);
    expect(tab().coluna('marca'), isNotNull);
    await m.tocaRotulo('Colunas', espera: 600);
    await m.tocaRotulo('Rodados', espera: 500);
    expect(tab().coluna('km')!.some, isTrue);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    // Nome da tabela.
    await m.tocaRotulo('Nome da tabela', espera: 300);
    await m.tecla(LogicalKeyboardKey.keyA, ctrl: true);
    await m.digita('Garagem');
    expect(tab().nome, 'Garagem');
    await m.fecha();
    s.dispose();
  });

  testWidgets('tabela: galeria e quadro, arrastar cartão, nova, sem coluna de grupo', (w) async {
    final s = w.ensureSemantics();
    await abre(w);
    await m.tocaRotulo('Galeria', espera: 900);
    expect(tab().vista, VistaTabela.galeria);
    expect(find.byType(CartaoDaTabela), findsWidgets);
    await m.foto('t-galeria');
    await m.tocaRotulo('Abrir HB20 Comfort', espera: 1500);
    expect(find.byType(PropsDaLinha), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape); await m.assenta(1500);
    m.secao.abre('compra');
    await m.assenta(1500);
    d().widget.dono.widget.rola.jumpTo(0);
    await m.assenta(300);
    await m.tocaRotulo('Quadro', espera: 900);
    await m.foto('t-quadro');
    expect(tab().vista, VistaTabela.quadro);
    Offset cartao(String id) => t.getCenter(find.byWidgetPredicate((x) => x is CartaoDaTabela && x.n.id == id && !x.copia));
    await m.arrasta(cartao(hb), cartao(civic), passos: 14);
    expect(n(hb).props['st'], 'ver');
    // Esc devolve.
    final h = await t.startGesture(cartao(hb), kind: PointerDeviceKind.mouse);
    for (var i = 1; i < 12; i++) {
      await h.moveBy(const Offset(25, 0));
      await t.pump(const Duration(milliseconds: 20));
    }
    await m.tecla(LogicalKeyboardKey.escape);
    await h.up();
    await m.assenta(800);
    expect(n(hb).props['st'], 'ver');
    await m.tocaRotulo('Colunas', espera: 600);
    await m.tocaRotulo('Agrupar por situação', espera: 700);
    await m.tocaTexto('Montadora', espera: 900);
    expect(d().grupo!.id, 'marca');
    await m.direito(cartao(argo));
    await m.tocaTexto('Apagar', espera: 700);
    expect(tab().linhas.contains(argo), isFalse);
    final antes = tab().linhas.length;
    await t.tap(m.rotulo('Nova').hitTestable().last, kind: PointerDeviceKind.mouse);
    await m.assenta(1500);
    expect(tab().linhas.length, antes + 1);
    expect(find.byType(PropsDaLinha), findsOneWidget);
    await m.fecha();
    s.dispose();
  });

  testWidgets('tabela: nasce pelo "/", só com nome; quadro pede Status', (w) async {
    final s = w.ensureSemantics();
    t = w;
    m = Mesa(w);
    await m.abre(exemplos: false);
    final p = m.loja.nova(titulo: 'Vazia', doc: [{'type': 'paragraph'}]);
    await m.assenta(200);
    m.secao.abre(p.id);
    await m.assenta(1500);
    w.state<EditorNotasState>(find.byType(EditorNotas).last).foco.requestFocus();
    await m.assenta(100);
    await m.digita('/tabela');
    await m.assenta(300);
    await m.tecla(LogicalKeyboardKey.enter);
    await m.assenta(1200);
    expect(find.byType(TabelaNoTexto), findsOneWidget);
    final b = d().t!;
    await m.tocaRotulo('Quadro', espera: 700);
    await m.foto('t-vazia');
    expect(find.text('Sem tipo'), findsOneWidget);
    m.loja.apagaColuna(b, b.colunas.firstWhere((c) => c.tipo == TipoColuna.selecao).id);
    await m.assenta(300);
    await m.tocaTexto('Criar coluna de Status', espera: 700);
    expect(b.colunas.any((c) => c.tipo == TipoColuna.status), isTrue);
    await m.tocaRotulo('Tabela', espera: 700);
    await m.tocaRotulo('Nova coluna', espera: 700);
    await m.tocaTexto('Data', espera: 900);
    await m.envia();
    expect(b.colunas.last.tipo, TipoColuna.data);
    await m.fecha();
    s.dispose();
  });
}
