import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/secoes/calendario/vista/fluxo.dart';

void main() {
  testWidgets('o cartão que sai no meio de um movimento se apaga no tamanho natural', (t) async {
    final fluxo = Fluxo(), tem = ValueNotifier(true);
    // 100 de alto, sem sobra: montado menor, estouraria
    Widget cartao() => const Column(children: [SizedBox(width: 200, height: 60), SizedBox(height: 40)]);
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          key: fluxo.raiz,
          children: [
            Positioned(
              left: 40,
              top: 30,
              width: 200,
              child: ValueListenableBuilder(
                valueListenable: tem,
                builder: (_, v, _) => v
                    ? Transform.scale(
                        scale: .97,
                        child: Marcado(fluxo: fluxo, k: 'a', id: 'a', dado: cartao, child: cartao()),
                      )
                    : const SizedBox(),
              ),
            ),
            Positioned.fill(child: Fantasmas(fluxo)),
          ],
        ),
      ),
    );
    fluxo.mede();
    tem.value = false;
    await t.pump();
    await t.pump();
    final f = fluxo.fantasmas.value.single;
    expect(f.natural, const Size(200, 100));
    expect(f.escala, closeTo(.97, 1e-6));
    expect(f.onde.center, const Offset(140, 80));
    expect(t.takeException(), isNull);
    await t.pumpAndSettle();
    expect(fluxo.fantasmas.value, isEmpty);
    await t.pumpWidget(const SizedBox());
    fluxo.solta();
    tem.dispose();
  });
}
