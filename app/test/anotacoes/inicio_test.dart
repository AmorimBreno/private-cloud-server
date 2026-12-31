import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/anotacoes.dart';
import 'package:meu_drive/secoes/anotacoes/cartoes.dart';
import 'package:meu_drive/secoes/anotacoes/navega.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregaFonte);

  testWidgets('cadernos: abrir com a animação, divisões, voltar e buscar', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    expect(find.text('Anotações'), findsWidgets);
    expect(find.byType(CartaoCaderno), findsWidgets);
    final p = m.loja.topo.firstWhere((p) => p.forma != FormaPasta.fichario && m.loja.de(p.id).isNotEmpty);
    final cartao = find.byWidgetPredicate((w) => w is CartaoCaderno && w.p.id == p.id);
    await t.ensureVisible(cartao);
    await t.pump();
    await t.tap(cartao, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 200));
    expect(m.secao.navega.onde, Onde(Parte.pasta, p.id));
    await m.assenta(2400);
    expect(t.takeException(), isNull);
    expect(find.byType(CartaoNota), findsNWidgets(m.loja.tudo(p.id).length));
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(2400);
    expect(m.secao.navega.onde, const Onde.casa());

    // Pedir outro lugar no meio da abertura vale no fim dela.
    await t.tap(cartao, kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 120));
    m.secao.vai(const Onde(Parte.rapidas));
    await m.assenta(3000);
    expect(m.secao.navega.onde, const Onde(Parte.rapidas));

    final f = m.loja.topo.firstWhere((p) => p.forma == FormaPasta.fichario);
    m.secao.vai(Onde(Parte.pasta, f.id));
    await m.assenta();
    final d = m.loja.divisorias(f.id).first;
    await m.tocaTexto(d.nome, espera: 800);
    expect(m.secao.navega.onde, Onde(Parte.pasta, f.id, d.id));

    m.secao.vai(const Onde.casa());
    await m.assenta(2400);
    await m.tocaRotulo('Buscar nas anotações');
    await m.digita('docker');
    await m.assenta(500);
    expect(find.text('Busca'), findsOneWidget);
    await m.tecla(LogicalKeyboardKey.escape);
    await m.assenta(500);
    expect(find.text('Busca'), findsNothing);
    await m.fecha();
    s.dispose();
  });

  testWidgets('criar, editar e apagar caderno; desfazer', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre();
    final n0 = m.loja.topo.length;
    m.secao.acoesNovo[2].aoTocar(Rect.zero);
    await m.assenta(500);
    await t.enterText(find.byType(EditableText).last, 'Receitas');
    await m.tocaRotulo('Espiral');
    await m.tocaRotulo('Criar caderno');
    await m.assenta();
    expect(m.loja.topo.length, n0 + 1);
    final p = m.loja.topo.firstWhere((p) => p.nome == 'Receitas');
    final cartao = find.byWidgetPredicate((w) => w is CartaoCaderno && w.p.id == p.id);
    await t.ensureVisible(cartao);
    await m.assenta(300);
    await m.direito(t.getCenter(cartao));
    await m.tocaTexto('Editar caderno', espera: 500);
    await t.enterText(find.byType(EditableText).last, 'Bolos');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await m.assenta(500);
    expect(m.loja.pasta(p.id)!.nome, 'Bolos');
    await m.direito(t.getCenter(cartao));
    await m.tocaTexto('Apagar caderno', espera: 500);
    expect(m.loja.pasta(p.id), isNull);
    await m.tocaTexto('Desfazer', espera: 500);
    expect(m.loja.pasta(p.id), isNotNull);
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });

  testWidgets('levar uma nota até um caderno, e menu da nota', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre(tamanho: const Size(1280, 1500));
    final cad = find.byType(CartaoCaderno).first, p = (t.widget(cad) as CartaoCaderno).p;
    final folha = find.byType(CartaoNota).first, n = (t.widget(folha) as CartaoNota).n;
    await m.arrasta(t.getCenter(folha), t.getCenter(cad));
    expect(m.loja.nota(n.id)!.pasta, p.id);

    final outra = find.byType(CartaoNota).first, n2 = (t.widget(outra) as CartaoNota).n;
    await m.direito(t.getCenter(outra));
    await m.tocaTexto('Guardar em um caderno', espera: 400);
    await m.tocaTexto(p.nome, espera: 1500);
    expect(m.loja.nota(n2.id)!.pasta, p.id);

    final r = m.loja.rapidas.first.id;
    await m.direito(t.getCenter(find.byType(CartaoRapida).first));
    await m.tocaTexto('Apagar', espera: 500);
    expect(m.loja.nota(r), isNull);
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });

  testWidgets('abrir nota, título, capa e gravar', (t) async {
    final s = t.ensureSemantics();
    final m = Mesa(t);
    await m.abre(tamanho: const Size(1280, 1500));
    final folha = find.byType(CartaoNota).first, n = (t.widget(folha) as CartaoNota).n;
    await t.tap(folha, kind: PointerDeviceKind.mouse);
    await m.assenta(1600);
    expect(m.secao.titulo(m.secao.moldura.aba), n.nome);
    expect(t.takeException(), isNull);
    await t.enterText(find.byWidgetPredicate((w) => w is EditableText && w.controller.text == n.titulo), 'Outro título');
    await m.assenta(2600);
    expect((await m.nucleo.documentos.le('notas', n.id))!.corpo['titulo'], 'Outro título');
    await m.tocaRotulo('Voltar', espera: 1600);
    expect(m.secao.navega.aberta, isNull);
    m.secao.acoesNovo[0].aoTocar(Rect.zero);
    await m.assenta(800);
    await m.digita('Nova ideia');
    await m.assenta(500);
    expect(m.loja.notas.first.titulo, 'Nova ideia');
    await m.tocaRotulo('Colocar capa', espera: 500);
    await m.tocaRotulo('Enviar foto', espera: 900);
    expect(m.loja.notas.first.capa, 'exemplo:210');
    await m.tecla(LogicalKeyboardKey.escape);
    expect(t.takeException(), isNull);
    await m.fecha();
    s.dispose();
  });

  testWidgets('sem nada: os vazios', (t) async {
    final m = Mesa(t);
    await m.abre(exemplos: false);
    expect(t.takeException(), isNull);
    m.secao.vai(const Onde(Parte.rapidas));
    await m.assenta(400);
    expect(t.takeException(), isNull);
    await m.fecha();
  });
}
