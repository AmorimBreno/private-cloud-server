import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/montagem.dart';

import 'apoio.dart' show carregaFonte;

void main() {
  setUpAll(carregaFonte);

  test('a montagem liga a Lixeira como extra, com os dados de mostra', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final n = await nucleoDeMostra();
    final m = Montagem(n);
    expect(m.controle.extras, contains(m.lixeira));
    expect(m.lixeira.barra, m.arquivos);
    await m.lixeira.loja.carrega();
    expect(m.lixeira.loja.itens, hasLength(7));
  });
}
