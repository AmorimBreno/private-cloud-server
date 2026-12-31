import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

/// Fotos para comparar com o design, na medida do painel dele. Só escreve com
/// SAIDA_FOTOS; sem ela confere que cada parada da fileira se desenha sem erro.
void main() {
  testWidgets('as paradas da fileira', (t) async {
    final v = await montaVista(t, tela: const Size(1047, 823));
    await corre(t, 4000);
    await foto(t, 'm-aberta');
    v.controle.mergulha('dracula');
    await corre(t, 3000);
    await foto(t, 'm-fileira');
    Future<void> anda(LogicalKeyboardKey k, [int vezes = 1]) async {
      for (var i = 0; i < vezes; i++) {
        await t.sendKeyEvent(k);
        await corre(t, 160);
      }
      await corre(t, 2400);
    }

    await anda(LogicalKeyboardKey.arrowRight, 4);
    await foto(t, 'm-lamina');
    await anda(LogicalKeyboardKey.end);
    await foto(t, 'm-fim');
    await anda(LogicalKeyboardKey.home);
    await anda(LogicalKeyboardKey.arrowRight, 9);
    await foto(t, 'm-fila');
  });
}
