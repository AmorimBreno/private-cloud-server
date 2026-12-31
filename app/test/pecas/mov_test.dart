// Compara as peças, quadro a quadro, com o bloco MOV original (ver gera_mov.js).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/movimento/pecas/pecas.dart';

final Map ref = jsonDecode(File('test/pecas/mov.json').readAsStringSync()) as Map;
final List<int> dt = (ref['dt'] as List).cast<int>();

Future<void> quadro(WidgetTester t, int i) =>
    t.pump(Duration(milliseconds: i == 0 ? 16 : dt[i % dt.length]));

Widget palco(Widget child, {bool calmo = false, bool ticker = true}) => MediaQuery(
  data: MediaQueryData(
    size: const Size(800, 600),
    disableAnimations: calmo,
  ),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: TickerMode(
      enabled: ticker,
      child: Align(alignment: Alignment.topLeft, child: child),
    ),
  ),
);

/// Some da árvore no meio do movimento: nenhum relógio pode sobrar.
Future<void> some(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(milliseconds: 16));
  expect(Relogio.instancia.vivos, 0, reason: 'mola viva depois de sumir');
  expect(SchedulerBinding.instance.transientCallbackCount, 0);
}

RenderMovido movidoDe(WidgetTester t, Finder f) {
  RenderObject? r = t.renderObject(f);
  while (r is! RenderMovido) {
    r = r!.parent;
  }
  return r;
}

/// Deslocamento do centro, escala e giro que o [RenderMovido] aplica.
({double dx, double dy, double sx, double sy, double graus}) mede(
  RenderMovido r,
) {
  final m = r.child!.getTransformTo(r);
  Offset p(Offset o) => MatrixUtils.transformPoint(m, o);
  final c = r.size.center(Offset.zero);
  final ex = p(const Offset(1, 0)) - p(Offset.zero);
  final ey = p(const Offset(0, 1)) - p(Offset.zero);
  return (
    dx: (p(c) - c).dx,
    dy: (p(c) - c).dy,
    sx: ex.distance,
    sy: ey.distance,
    graus: math.atan2(ex.dy, ex.dx) * 180 / math.pi,
  );
}

void perto(List<double> app, List js, double folga, String onde) {
  expect(app.length, js.length, reason: onde);
  for (var i = 0; i < app.length; i++) {
    expect(app[i], closeTo((js[i] as num).toDouble(), folga), reason: '$onde [$i]: $app x $js');
  }
}

void main() {
  setUp(() => Relogio.instancia.zera());

  testWidgets('pílula: recorte igual, com troca no meio do caminho', (t) async {
    const lugares = [
      Rect.fromLTWH(4, 4, 80, 32),
      Rect.fromLTWH(90, 4, 120, 32),
      Rect.fromLTWH(300, 4, 96, 32),
    ];
    Widget grupo(int ativo) => palco(
      SizedBox(
        width: 400,
        height: 40,
        child: Pilula(
          ativo: ativo,
          child: Stack(
            children: [
              for (var i = 0; i < 3; i++)
                Positioned.fromRect(
                  rect: lugares[i],
                  child: PilulaAlvo(id: i, child: Toque(child: const SizedBox.expand())),
                ),
            ],
          ),
        ),
      ),
    );
    await t.pumpWidget(grupo(0));
    final estado = t.state<PilulaState>(find.byType(Pilula));
    expect(estado.retangulo, lugares[0]);
    expect(Relogio.instancia.vivos, 0, reason: 'a primeira posição não anima');
    await t.pumpWidget(grupo(2));
    final js = ref['pilula'] as List;
    for (var i = 0; i < js.length; i++) {
      await quadro(t, i);
      final r = recortePilula(
        estado.retangulo,
        Offset(estado.mola.v[0], estado.mola.v[1]),
        const Size(400, 40),
      );
      perto([r.top, 400 - r.right, 40 - r.bottom, r.left], js[i] as List, .006, 'quadro $i');
      if (i == 5) await t.pumpWidget(grupo(1));
    }
    await t.pumpAndSettle();
    expect(estado.retangulo, lugares[1]);
    await t.pumpWidget(grupo(0));
    await quadro(t, 0);
    await some(t);
  });

  for (final modo in ['estica', 'janela', 'topo']) {
    testWidgets('viaja ($modo): mesmo caminho e recorte, redirecionado no meio', (t) async {
      final c = ViajaControle();
      await t.pumpWidget(
        palco(
          SizedBox(
            width: 800,
            height: 600,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 400,
                  top: 200,
                  width: 200,
                  height: 300,
                  child: Viaja(controle: c, child: const SizedBox.expand(key: Key('v'))),
                ),
              ],
            ),
          ),
        ),
      );
      final r = movidoDe(t, find.byKey(const Key('v')));
      var fim = 0;
      c.vai(
        de: const Rect.fromLTWH(40, 500, 90, 130),
        modo: modo == 'estica' ? ModoViagem.estica : ModoViagem.janela,
        topo: modo == 'topo',
        raio: (12, 28),
        inclina: 6,
      ).then((b) => fim = b ? 1 : -1);
      await t.pump();
      final js = ref['viaja_$modo'] as List;
      for (var i = 0; i < js.length; i++) {
        await quadro(t, i);
        final m = mede(r);
        final q = r.recorte?.call(r.size);
        final app = [
          m.dx, m.dy, m.sx, m.sy, m.graus,
          if (modo != 'estica') ...[
            q!.top, 200 - q.right, 300 - q.bottom, q.left, q.tlRadiusX,
          ],
        ];
        final l = js[i] as List;
        perto(app.sublist(0, 2), l.sublist(0, 2), .006, 'quadro $i posição');
        perto(app.sublist(2, 4), l.sublist(2, 4), 6e-5, 'quadro $i escala');
        perto(app.sublist(4), l.sublist(4), .006, 'quadro $i giro/recorte');
        if (i == 7) {
          c.vai(para: const Rect.fromLTWH(100, 80, 500, 250)).ignore();
          await t.pump();
          expect(fim, -1, reason: 'a primeira viagem foi interrompida');
        }
      }
      await t.pumpAndSettle();
      // chegou em outro lugar: fica lá até soltar
      expect(c.estado, isNotNull);
      expect(mede(r).dx, closeTo(350 - 500, .01));
      c.solta();
      await t.pump();
      expect(mede(r).dx, 0);
      // volta para casa e solta sozinho
      final volta = c.vai(de: const Rect.fromLTWH(0, 0, 50, 50));
      await t.pumpAndSettle();
      expect(await volta, isTrue);
      expect(c.estado, isNull);
      c.vai(de: const Rect.fromLTWH(0, 0, 50, 50)).ignore();
      await t.pump();
      await quadro(t, 0);
      await some(t);
    });
  }

  for (final (nome, largura) in [('toque_largo', 560.0), ('toque_pequeno', 80.0)]) {
    testWidgets('$nome: afunda, solta e reaperta igual', (t) async {
      await t.pumpWidget(
        palco(Toque(child: SizedBox(width: largura, height: 40))),
      );
      final s = t.state<ToqueState>(find.byType(Toque));
      final centro = Offset(largura / 2, 20);
      var g = await t.startGesture(centro, kind: PointerDeviceKind.mouse);
      final js = ref[nome] as List;
      for (var i = 0; i < js.length; i++) {
        await quadro(t, i);
        expect(s.escala, closeTo(((js[i] as List)[0] as num).toDouble(), 6e-5), reason: 'quadro $i');
        if (i == 6 || i == 11) await g.up();
        if (i == 9) g = await t.startGesture(centro, kind: PointerDeviceKind.mouse);
      }
      await t.pumpAndSettle();
      expect(s.escala, 1);
      expect(Relogio.instancia.vivos, 0);
    });
  }

  test('toque nunca afunda mais que 14 px', () {
    expect(fundoDoToque(80), .96);
    expect(fundoDoToque(560), 1 - 14 / 560);
    expect((1 - fundoDoToque(2000)) * 2000, closeTo(14, 1e-9));
  });

  testWidgets('toque: botão direito não afunda; arrasto de dedo solta', (t) async {
    await t.pumpWidget(palco(const Toque(child: SizedBox(width: 100, height: 40))));
    final s = t.state<ToqueState>(find.byType(Toque));
    final d = await t.startGesture(const Offset(50, 20), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await quadro(t, 0);
    expect(s.escala, 1);
    await d.up();
    final g = await t.startGesture(const Offset(50, 20));
    await quadro(t, 0);
    await quadro(t, 1);
    expect(s.escala, lessThan(1));
    await g.moveBy(const Offset(0, 30));
    await t.pumpAndSettle();
    expect(s.escala, 1);
    await g.up();
  });

  testWidgets('rola: só o trecho que mudou, igual, com troca no meio', (t) async {
    Widget n(String s) => palco(Rola(s, estilo: const TextStyle(fontSize: 20)));
    await t.pumpWidget(n('120'));
    final r = t.renderObject<RenderRola>(find.byElementPredicate((e) => e.renderObject is RenderRola).first);
    expect(r.size.width, 60);
    await t.pumpWidget(n('134'));
    final js = ref['rola'] as List;
    for (var i = 0; i < js.length; i++) {
      await quadro(t, i);
      final l = js[i] as Map?;
      if (l == null) {
        expect(r.anda, isFalse, reason: 'quadro $i');
        continue;
      }
      final f = l['faixas'] as List;
      if (!r.anda) {
        // o original só troca o texto num passo seguinte; a faixa já parou
        expect((f.last[1] as num).abs(), lessThan(.1), reason: 'quadro $i');
        continue;
      }
      expect(r.faixas.map((x) => x.$1), f.map((x) => x[0]), reason: 'quadro $i');
      for (var k = 0; k < f.length; k++) {
        final q = r.faixas[k].$2;
        perto(
          [q * .7, (1 - q.abs() / 19 * 1.15).clamp(0, 1).toDouble()],
          [f[k][1], f[k][2]],
          .006,
          'quadro $i faixa $k',
        );
      }
      perto([r.sobraDoFim], [l['sobra']], .006, 'quadro $i');
      if (i == 4) await t.pumpWidget(n('98'));
    }
    await t.pumpAndSettle();
    expect(r.anda, isFalse);
    expect(r.size.width, 40);
    await t.pumpWidget(n('2000'));
    await quadro(t, 0);
    await some(t);
  });

  testWidgets('rola: movimento reduzido troca seco', (t) async {
    Widget n(String s) => palco(Rola(s, estilo: const TextStyle(fontSize: 20)), calmo: true);
    await t.pumpWidget(n('1'));
    await t.pumpWidget(n('2'));
    expect(Relogio.instancia.vivos, 0);
  });

  testWidgets('altura: abre, fecha no meio e reabre igual; layout muda uma vez', (t) async {
    var layouts = 0;
    Widget col(bool aberto, {bool calmo = false}) => palco(
      SizedBox(
        width: 300,
        child: ColunaAltura(
          children: [
            Altura(aberto: aberto, child: const SizedBox(width: 300, height: 200, key: Key('bloco'))),
            _Conta(() => layouts++, const SizedBox(width: 300, height: 50, key: Key('depois'))),
          ],
        ),
      ),
      calmo: calmo,
    );
    await t.pumpWidget(col(false));
    expect(find.byKey(const Key('bloco')), findsNothing);
    await t.pumpWidget(col(true));
    final r = t.renderObject<RenderBlocoAltura>(find.byElementPredicate((e) => e.renderObject is RenderBlocoAltura).first);
    final depois = t.renderObject<RenderBox>(find.byKey(const Key('depois')));
    final base = layouts;
    final js = ref['altura'] as List;
    for (var i = 0; i < js.length; i++) {
      await quadro(t, i);
      final l = js[i] as List?;
      if (l != null) {
        final h = r.altura;
        perto([h, (h / 200 * 1.6 - .1).clamp(0, 1).toDouble(), r.deslocamento], l, .006, 'quadro $i');
        expect(depois.localToGlobal(Offset.zero).dy, closeTo(h, .006));
      }
      if (i == 5) await t.pumpWidget(col(false));
      if (i == 9) await t.pumpWidget(col(true));
    }
    await t.pumpAndSettle();
    expect(layouts, base, reason: 'o que vem depois não refaz layout por quadro');
    expect(r.anda, isFalse);
    await t.pumpWidget(col(false));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('bloco')), findsNothing);
    expect(depois.localToGlobal(Offset.zero).dy, 0);
    await t.pumpWidget(col(true, calmo: true));
    expect(Relogio.instancia.vivos, 0);
    expect(depois.localToGlobal(Offset.zero).dy, 200);
    await t.pumpWidget(col(false));
    await quadro(t, 0);
    await some(t);
  });

  Widget lista(List<String> ids, {bool calmo = false, bool ticker = true}) => palco(
    SizedBox(
      width: 300,
      height: 600,
      child: Flip<String>(
        itens: ids,
        id: (s) => s,
        item: (_, s) => SizedBox.expand(key: Key(s)),
        monta: (_, filhos) => SizedBox(
          width: 300,
          height: 600,
          child: Stack(
            children: [
              for (var i = 0; i < ids.length; i++)
                Positioned(key: ValueKey(('p', ids[i])), left: 10, top: 10.0 + i * 60, width: 200, height: 50, child: filhos[i]),
            ],
          ),
        ),
      ),
    ),
    calmo: calmo,
    ticker: ticker,
  );

  testWidgets('flip: troca, entrada e saída iguais, com nova ordem no meio', (t) async {
    await t.pumpWidget(lista(['a', 'b', 'c']));
    expect(Relogio.instancia.vivos, 0, reason: 'a primeira montagem não anima');
    await t.pumpWidget(lista(['c', 'a', 'd']));
    final js = ref['flip'] as List;
    for (var i = 0; i < js.length; i++) {
      await quadro(t, i);
      final itens = (js[i] as Map)['itens'] as Map;
      for (final MapEntry(key: id, value: v) in itens.entries) {
        final r = movidoDe(t, find.byKey(Key(id as String)));
        final m = mede(r);
        final l = v as List;
        // o original arredonda a 2 casas e remede em cima do arredondado
        perto([m.dx, m.dy], l.sublist(0, 2), .02, 'quadro $i $id posição');
        perto([m.sx, m.sy, r.opacidade!()], l.sublist(2), 6e-4, 'quadro $i $id');
      }
      final sai = (js[i] as Map)['sai'] as List?;
      if (sai != null && find.byKey(const Key('b')).evaluate().isNotEmpty) {
        final r = movidoDe(t, find.byKey(const Key('b')));
        perto([r.opacidade!(), mede(r).sx], sai, 1e-6, 'quadro $i saindo');
      }
      if (i == 4) await t.pumpWidget(lista(['a', 'd', 'c']));
    }
    await t.pumpAndSettle();
    expect(find.byKey(const Key('b')), findsNothing);
    expect(t.state<FlipState<String>>(find.byType(Flip<String>)).emMovimento, 0);
    await t.pumpWidget(lista(['c', 'd']));
    await quadro(t, 0);
    await some(t);
  });

  testWidgets('flip: movimento reduzido e página fora da vista não animam', (t) async {
    await t.pumpWidget(lista(['a', 'b'], calmo: true));
    await t.pumpWidget(lista(['b', 'c'], calmo: true));
    expect(Relogio.instancia.vivos, 0);
    expect(find.byKey(const Key('a')), findsNothing);
    await t.pumpWidget(lista(['a', 'b']));
    await quadro(t, 0);
    await t.pumpWidget(lista(['a', 'b'], ticker: false));
    await t.pump(const Duration(milliseconds: 16));
    expect(Relogio.instancia.vivos, 0);
    expect(mede(movidoDe(t, find.byKey(const Key('a')))).dy, 0);
  });
}

class _Conta extends SingleChildRenderObjectWidget {
  const _Conta(this.conta, Widget child) : super(child: child);
  final VoidCallback conta;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderConta(conta);
}

class _RenderConta extends RenderProxyBox {
  _RenderConta(this.conta);
  final VoidCallback conta;
  @override
  void performLayout() {
    conta();
    super.performLayout();
  }
}
