import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/entrar/entrar.dart';
import 'package:meu_drive/entrar/pecas.dart';
import 'package:meu_drive/main.dart';
import 'package:meu_drive/nucleo/nucleo.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregaFonte);

  testWidgets('com sessão guardada abre direto na casca', (t) async {
    await tela(t);
    final m = Mesa(conta: true, demora: const Duration(days: 1));
    await t.pumpWidget(m.app());
    // no primeiro quadro, sem esperar nada
    expect(find.byType(Casca), findsOneWidget);
    expect(find.byType(Entrar), findsNothing);
    await t.pumpAndSettle();
  });

  testWidgets('sem a porta (mostra e pasta) a casca vem sem sessão', (t) async {
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(MeuDrive(controle: m.banca.controle, janela: m.janela));
    await t.pumpAndSettle();
    expect(find.byType(Casca), findsOneWidget);
    expect(find.byType(Entrar), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      MeuDrive(controle: m.banca.controle, janela: m.janela, entrada: m.nucleo),
    );
    await t.pumpAndSettle();
    expect(find.byType(Entrar), findsOneWidget);
    expect(find.byType(Casca), findsNothing);
  });

  testWidgets('conta: entra, mostra o visto e passa para a casca', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    expect(find.text('Meu drive'), findsOneWidget);
    expect(find.text('Notebook de casa'), findsOneWidget);
    expect(find.text('casa.exemplo.ts.net'), findsOneWidget);
    expect(find.text('Galaxy Book3 360'), findsOneWidget);
    expect(campo('Repita a senha'), findsNothing);

    await escreve(t, 'Usuário', ' usuario ');
    await escreve(t, 'Senha', 'segredo123');
    await t.tap(find.bySemanticsLabel('Entrar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final sessao = m.nucleo.conta.sessao!;
    expect(sessao.servidor, 'https://casa.exemplo.ts.net');
    expect(sessao.usuario, 'usuario');
    expect(sessao.aparelho, 'Galaxy Book3 360');
    // o visto ainda está na tela
    expect(find.byType(Casca), findsNothing);
    await t.pumpAndSettle();
    expect(find.byType(Casca), findsOneWidget);
    expect(find.byType(Entrar), findsNothing);
    // o teclado passou para a casca
    final foco = FocusManager.instance.primaryFocus!.context!;
    expect(foco.findAncestorWidgetOfExactType<Casca>(), isNotNull);

    // sair da conta volta, com o endereço lembrado
    await m.nucleo.conta.sai();
    await t.pumpAndSettle();
    expect(find.byType(Casca), findsNothing);
    expect(
      editavel(t, 'Endereço do servidor').controller.text,
      'casa.exemplo.ts.net',
    );
    // e dá para entrar de novo
    await toca(t, 'Conectar');
    expect(editavel(t, 'Senha').controller.text, isEmpty);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'segredo123');
    await toca(t, 'Entrar');
    expect(find.byType(Casca), findsOneWidget);
    expect(t.takeException(), isNull);
    s.dispose();
  });

  testWidgets('o endereço fica só neste aparelho; a senha, em lugar nenhum', (
    t,
  ) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'segredo123');
    await toca(t, 'Entrar');
    final d = (await m.nucleo.documentos.le(colecaoEntrada, idServidor))!;
    expect(d.corpo, {'endereco': 'casa.exemplo.ts.net'});
    expect((await m.nucleo.documentos.busca('segredo123')), isEmpty);
    s.dispose();
  });

  testWidgets('senha errada: mensagem, tremida e não reenvia a mesma', (
    t,
  ) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()..nucleo.conta.senhaCerta = 'certa1234';
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'errada123');
    final antes = t.getTopLeft(campo('Senha')).dx;
    await t.tap(find.bySemanticsLabel('Entrar'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 76));
    expect(t.getTopLeft(campo('Senha')).dx, closeTo(antes - 6, .5));
    await t.pumpAndSettle();
    expect(t.getTopLeft(campo('Senha')).dx, antes);
    expect(find.text('Senha incorreta'), findsOneWidget);

    // mesmo com a senha "certa" agora, sem editar ela não vai de novo
    m.nucleo.conta.senhaCerta = 'errada123';
    await toca(t, 'Entrar');
    expect(m.nucleo.conta.sessao, isNull);
    expect(find.text('Senha incorreta'), findsOneWidget);
    await escreve(t, 'Senha', 'errada1234');
    expect(find.text('Senha incorreta'), findsNothing);
    s.dispose();
  });

  testWidgets('sem conexão no endereço e na conta, e dá para tentar de novo', (
    t,
  ) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()..nucleo.rede = false;
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    expect(find.text('Sem conexão com o servidor'), findsOneWidget);
    expect(campo('Usuário'), findsNothing);
    m.nucleo.rede = true;
    await toca(t, 'Conectar');
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'segredo123');
    m.nucleo.rede = false;
    await toca(t, 'Entrar');
    expect(find.text('Sem conexão com o servidor'), findsOneWidget);
    m.nucleo.rede = true;
    await toca(t, 'Entrar');
    expect(find.byType(Casca), findsOneWidget);
    s.dispose();
  });

  testWidgets('os outros erros têm texto curto', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await escreve(t, 'Endereço do servidor', 'x');
    for (final (codigo, mensagem, texto) in const [
      (CodigoErro.naoEncontrado, 'x', 'Servidor não encontrado'),
      (CodigoErro.semEspaco, 'x', 'Sem espaço no servidor'),
      (CodigoErro.semPermissao, 'x', 'Sem permissão'),
      (CodigoErro.recusado, 'Endereço estranho.', 'Endereço estranho'),
      (CodigoErro.semConta, 'x', 'Algo deu errado'),
    ]) {
      m.nucleo.proximoErro = ErroNucleo(codigo, mensagem);
      await toca(t, 'Conectar');
      expect(find.text(texto), findsOneWidget);
    }
    // vazio: só treme
    await escreve(t, 'Endereço do servidor', '  ');
    await toca(t, 'Conectar');
    expect(campo('Usuário'), findsNothing);
    s.dispose();
  });

  testWidgets('servidor sem dono: criar conta confere o que o servidor exige', (
    t,
  ) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()
      ..nucleo.conta.servidor = const SituacaoServidor(
        endereco: 'https://novo.exemplo',
        nome: 'Servidor novo',
        versao: '0.7.0',
        temDono: false,
      );
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t, 'novo.exemplo');
    expect(find.text('Criar conta'), findsNWidgets(2));
    Future<void> tenta(String u, String a, String b, String? erro) async {
      await escreve(t, 'Usuário', u);
      await escreve(t, 'Senha', a);
      await escreve(t, 'Repita a senha', b);
      await t.tap(find.byType(BotaoPrincipal));
      await t.pumpAndSettle();
      if (erro != null) {
        expect(find.text(erro), findsOneWidget, reason: erro);
        expect(m.nucleo.conta.sessao, isNull);
      }
    }

    await tenta('ab', '12345678', '12345678', 'Usuário curto demais');
    await tenta('a' * 41, '12345678', '12345678', 'Usuário longo demais');
    await tenta('a b c', '12345678', '12345678', 'Usuário com espaço ou @');
    await tenta('a@b', '12345678', '12345678', 'Usuário com espaço ou @');
    await tenta('usuario', '1234567', '1234567', 'Senha curta demais');
    await tenta('usuario', 'x' * 257, 'x' * 257, 'Senha longa demais');
    await tenta('usuario', '12345678', '12345679', 'As senhas não são iguais');
    await tenta('usuario', '12345678', '12345678', null);
    expect(find.byType(Casca), findsOneWidget);
    s.dispose();
  });

  testWidgets('outro criou o dono antes: passa a pedir a senha dele', (
    t,
  ) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()
      ..nucleo.conta.servidor = const SituacaoServidor(
        endereco: 'https://novo.exemplo',
        nome: 'Servidor novo',
        versao: '0.7.0',
        temDono: false,
      );
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t, 'novo.exemplo');
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', '12345678');
    await escreve(t, 'Repita a senha', '12345678');
    m.nucleo.proximoErro = const ErroNucleo(CodigoErro.conflito, 'x');
    await t.tap(find.byType(BotaoPrincipal));
    await t.pumpAndSettle();
    expect(find.text('Este servidor já tem dono'), findsOneWidget);
    expect(find.text('Meu drive'), findsOneWidget);
    expect(campo('Repita a senha'), findsNothing);
    s.dispose();
  });

  testWidgets('ocupado: sem clique duplo, campos parados e roda', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa(demora: const Duration(seconds: 2));
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await escreve(t, 'Endereço do servidor', 'casa.exemplo.ts.net');
    await t.tap(find.bySemanticsLabel('Conectar'));
    await t.pump();
    expect(editavel(t, 'Endereço do servidor').readOnly, isTrue);
    expect(t.binding.hasScheduledFrame, isTrue);
    // um segundo pedido reiniciaria a espera
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.bySemanticsLabel('Conectar'));
    await t.pump(const Duration(milliseconds: 1100));
    await t.pumpAndSettle();
    expect(campo('Usuário'), findsOneWidget);

    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'segredo123');
    await t.tap(find.bySemanticsLabel('Entrar'));
    await t.pump();
    // trocar de servidor não vale no meio do pedido
    await t.tap(find.bySemanticsLabel('Trocar de servidor'));
    await t.pump();
    expect(campo('Senha'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.byType(Casca), findsOneWidget);
    s.dispose();
  });

  testWidgets('voltar mantém o que foi digitado; mostrar senha', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'segredo123');
    expect(editavel(t, 'Senha').obscureText, isTrue);
    await toca(t, 'Mostrar senha');
    expect(editavel(t, 'Senha').obscureText, isFalse);
    await toca(t, 'Trocar de servidor');
    expect(
      editavel(t, 'Endereço do servidor').controller.text,
      'casa.exemplo.ts.net',
    );
    await toca(t, 'Conectar');
    expect(editavel(t, 'Usuário').controller.text, 'usuario');
    expect(editavel(t, 'Senha').controller.text, 'segredo123');
    expect(editavel(t, 'Senha').obscureText, isTrue);
    s.dispose();
  });

  testWidgets('só com o teclado: Enter avança e Tab vai em ordem', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await m.nucleo.documentos.grava(colecaoEntrada, idServidor, {
      'endereco': 'casa.exemplo.ts.net',
    });
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    // Enter com nada focado conecta
    await tecla(t, LogicalKeyboardKey.enter);
    bool focado(String r) => editavel(t, r).focusNode.hasFocus;
    expect(focado('Usuário'), isTrue);
    await escreve(t, 'Usuário', 'usuario');
    await enter(t);
    expect(focado('Senha'), isTrue);
    await tecla(t, LogicalKeyboardKey.tab);
    expect(focado('Senha'), isFalse); // no olho
    await tecla(t, LogicalKeyboardKey.space);
    expect(editavel(t, 'Senha').obscureText, isFalse);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tecla(t, LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(focado('Senha'), isTrue);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tecla(t, LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(focado('Usuário'), isTrue);
    await tecla(t, LogicalKeyboardKey.tab);
    await escreve(t, 'Senha', 'segredo123');
    await enter(t);
    expect(find.byType(Casca), findsOneWidget);
    s.dispose();
  });

  testWidgets('barra da janela: botões, arrasto e clique duplo', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa();
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await toca(t, 'Minimizar');
    await toca(t, 'Maximizar');
    await toca(t, 'Restaurar');
    await toca(t, 'Fechar');
    await t.dragFrom(const Offset(300, 28), const Offset(80, 0));
    await t.tapAt(const Offset(300, 28));
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(const Offset(300, 28));
    await t.pumpAndSettle();
    expect(m.janela.pedidos, [
      'minimiza',
      'alterna',
      'alterna',
      'fecha',
      'arrasta',
      'alterna',
    ]);
    s.dispose();
  });

  testWidgets('reduzir movimento: tudo troca na hora', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()..nucleo.conta.senhaCerta = 'certa1234';
    await t.pumpWidget(m.app(calmo: true));
    await t.pump();
    await escreve(t, 'Endereço do servidor', 'casa.exemplo.ts.net');
    await t.tap(find.bySemanticsLabel('Conectar'));
    await t.pump();
    await t.pump();
    expect(campo('Usuário'), findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'errada123');
    final antes = t.getTopLeft(campo('Senha'));
    await t.tap(find.bySemanticsLabel('Entrar'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 76));
    expect(t.getTopLeft(campo('Senha')).dx, antes.dx);
    await escreve(t, 'Senha', 'certa1234');
    await t.tap(find.bySemanticsLabel('Entrar'));
    await t.pump();
    await t.pump();
    expect(find.byType(Casca), findsOneWidget);
    expect(find.byType(Entrar), findsNothing);
    s.dispose();
  });

  testWidgets('parada, a tela não pede quadros', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final m = Mesa()..nucleo.conta.senhaCerta = 'certa1234';
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    await conecta(t);
    expect(t.binding.hasScheduledFrame, isFalse);
    await escreve(t, 'Usuário', 'usuario');
    await escreve(t, 'Senha', 'errada123');
    await toca(t, 'Entrar');
    expect(t.binding.hasScheduledFrame, isFalse);
    s.dispose();
  });

  testWidgets('janela pequena: nada estoura e o botão alcança', (t) async {
    final s = t.ensureSemantics();
    await tela(t, const Size(960, 600));
    final m = Mesa()
      ..nucleo.conta.servidor = const SituacaoServidor(
        endereco: 'https://um-endereco-bem-comprido.exemplo.ts.net:8443/nuvem',
        nome: 'Um servidor com um nome muito comprido para caber no cartão',
        versao: '0.7.0',
        temDono: false,
      );
    await t.pumpWidget(m.app());
    await t.pumpAndSettle();
    await conecta(t);
    await t.ensureVisible(find.byType(BotaoPrincipal));
    await t.pumpAndSettle();
    await t.tap(find.byType(BotaoPrincipal));
    await t.pumpAndSettle();
    expect(find.text('Usuário curto demais'), findsOneWidget);
    // os botões da janela não rolam junto
    expect(t.getTopLeft(find.bySemanticsLabel('Fechar')).dy, 10);
    expect(t.takeException(), isNull);
    s.dispose();
  });
}
