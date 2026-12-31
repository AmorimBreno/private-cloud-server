import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/casca.dart';
import 'package:meu_drive/entrar/entrar.dart';
import 'package:meu_drive/entrar/pecas.dart';
import 'package:meu_drive/main.dart';
import 'package:meu_drive/montagem.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';

import '../casca/apoio.dart' show JanelaFalsa;
import 'apoio.dart';

/// Com as seções de verdade: sair e entrar de novo remonta a casca, e o que
/// foi escrito sem conta continua lá.
void main() {
  setUpAll(carregaFonte);

  testWidgets('entra, passeia, sai e entra de novo', (t) async {
    final s = t.ensureSemantics();
    await tela(t);
    final nucleo = NucleoFalso(conta: false);
    await nucleo.documentos.grava(Colecoes.notas, 'n1', {'titulo': 'Antes'});
    final m = Montagem(nucleo);
    final c = m.controle;
    await t.pumpWidget(
      MeuDrive(controle: c, janela: JanelaFalsa(), entrada: nucleo),
    );
    await t.pumpAndSettle();

    Future<void> entra() async {
      await escreve(t, 'Endereço do servidor', 'casa.exemplo.ts.net');
      await toca(t, 'Conectar');
      await escreve(t, 'Usuário', 'usuario');
      await escreve(t, 'Senha', 'segredo123');
      await t.tap(find.byType(BotaoPrincipal));
      await t.pumpAndSettle();
    }

    Future<void> passeia() async {
      for (final secao in c.secoes.reversed) {
        c.vaiSecao(secao.id);
        for (var i = 0; i < 90; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(c.secao, secao);
      }
    }

    await entra();
    expect(find.byType(Casca), findsOneWidget);
    await passeia();
    c.vaiSecao(m.anotacoes.id);
    await t.pumpAndSettle();
    await nucleo.conta.sai();
    await t.pumpAndSettle();
    expect(find.byType(Entrar), findsOneWidget);
    expect(find.byType(Casca), findsNothing);
    await entra();
    expect(find.byType(Casca), findsOneWidget);
    await passeia();
    expect(await nucleo.documentos.le(Colecoes.notas, 'n1'), isNotNull);
    expect(t.takeException(), isNull);
    s.dispose();
  });
}
