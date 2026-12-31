import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/secoes/entretenimento/assistir/assistir.dart';
import 'package:meu_drive/secoes/entretenimento/palco.dart';

import 'apoio.dart';

class _P extends Palco {
  _P(this.loja);
  @override
  final LojaEntretenimento loja;
  @override
  void abre(String id, {PartidaState? de, Rect? lugar}) {}
  @override
  void lancamentos({String? id, PartidaState? de}) {}
}

void main() {
  setUpAll(carregaFonte);
  testWidgets('assistir', (t) async {
    debugDisableShadows = false;
    final l = await lojaDeExemplo();
    final k = GlobalKey<AssistirState>();
    await monta(t, PalcoEnt(palco: _P(l), child: Assistir(key: k, tipos: TipoObra.ver)));
    await passa(t, 500);
    for (final y in [0.0, 480.0, 1100.0, 1700.0]) {
      k.currentState!.rolagem.jumpTo(y);
      await passa(t, 600);
      await foto(t, 'as${y.round()}');
    }
    await t.pumpWidget(const SizedBox());
    debugDisableShadows = true;
    l.dispose();
  });
}
