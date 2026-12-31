import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

Future<void> roda(WidgetTester t, Offset em, double dy) async {
  final p = TestPointer(9, PointerDeviceKind.mouse)..hover(em);
  await t.sendEventToBinding(p.scroll(Offset(0, dy)));
}

void main() {
  testWidgets('abre, para, rola, mergulha e volta', (t) async {
    final v = await montaVista(t, enfeites: null);
    await corre(t, 600);
    await foto(t, 'v1-abrindo');
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a abertura não para');
    await foto(t, 'v2-aberta');
    expect(v.controle.naFileira, isFalse);

    await roda(t, const Offset(600, 500), 400);
    await corre(t, 160);
    expect(v.controle.memoria!.s, greaterThan(20));
    expect(await quadrosAteParar(t), isNot(-1));
    await foto(t, 'v3-rolada');
    v.controle.inicio();
    expect(await quadrosAteParar(t), isNot(-1));

    v.controle.mergulha('dracula');
    await corre(t, 400);
    await foto(t, 'v4-voo');
    await corre(t, 1400);
    expect(v.controle.naFileira, isTrue);
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a fileira não para');
    await foto(t, 'v5-fileira');

    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(await quadrosAteParar(t), greaterThan(3));
    await foto(t, 'v6-fileira-seguinte');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(v.abertas, hasLength(1));
    final (_, _, r) = v.abertas.single;
    expect(const Rect.fromLTWH(0, 0, 1280, 880).contains(r.center), isTrue);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await corre(t, 1500);
    expect(v.controle.naFileira, isFalse);
    expect(await quadrosAteParar(t), isNot(-1), reason: 'a volta não para');
    await foto(t, 'v7-de-volta');
  });
}
