import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/casca/paginas.dart';

void main() {
  testWidgets('voltar encontra a página como estava e parada fora da vista', (
    t,
  ) async {
    final c = ControlePaginas('a');
    var montagens = 0;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PilhaPaginas(
          controle: c,
          monta: (_, id) => _Pagina(id, () => montagens++),
        ),
      ),
    );
    await t.drag(find.byType(ListView), const Offset(0, -900));
    await t.pumpAndSettle();
    double rolagem() =>
        t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    final onde = rolagem();
    expect(onde, greaterThan(500));

    c.vai('b');
    await t.pump();
    expect(find.text('a 0', skipOffstage: false), findsNothing);
    c.vai('a');
    await t.pump();
    expect(rolagem(), onde);
    expect(montagens, 2, reason: 'a volta não monta de novo');

    // passa do limite: a página sai da árvore e a rolagem volta do guardado
    c
      ..vai('b')
      ..vai('c')
      ..vai('d');
    await t.pump();
    expect(c.montadas, ['b', 'c', 'd']);
    c.vai('a');
    await t.pump();
    expect(rolagem(), onde);
  });

  test('preparar não troca a página nem passa do limite', () {
    final c = ControlePaginas('a')..prepara('b');
    expect(c.atual, 'a');
    expect(c.montadas, ['b', 'a']);
    c
      ..prepara('c')
      ..prepara('d');
    expect(c.montadas.length, 3);
    expect(c.montadas.last, 'a');
  });
}

class _Pagina extends StatefulWidget {
  const _Pagina(this.id, this.montou);
  final String id;
  final VoidCallback montou;
  @override
  State<_Pagina> createState() => _PaginaState();
}

class _PaginaState extends State<_Pagina> {
  @override
  void initState() {
    super.initState();
    widget.montou();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    itemExtent: 50,
    itemCount: 200,
    itemBuilder: (_, i) => Text('${widget.id} $i'),
  );
}
